import CoreAudio
import Foundation

/// A microphone the Mac can record from.
struct InputDevice: Identifiable, Equatable {
    var device: AudioDeviceID
    var id: String
    var name: String
    /// A headset microphone sends narrow, compressed sound and hears one person.
    var bluetooth: Bool
    /// The input volume in System Settings, if this device has one.
    var volume: Float?

    static func all() -> [InputDevice] {
        list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices).compactMap(read)
    }

    /// The input chosen in System Settings.
    static func standard() -> InputDevice? {
        var device = AudioDeviceID(0)
        guard get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, &device), device != 0 else { return nil }
        return read(device)
    }

    private static func read(_ device: AudioDeviceID) -> InputDevice? {
        guard !list(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty,
              let uid = text(device, kAudioDevicePropertyDeviceUID), let name = text(device, kAudioObjectPropertyName) else { return nil }
        var transport = UInt32(0), hidden = UInt32(0), volume = Float32(0)
        _ = get(device, kAudioDevicePropertyTransportType, &transport)
        _ = get(device, kAudioDevicePropertyIsHidden, &hidden)
        // macOS makes private aggregates for itself. They are not a choice.
        guard hidden == 0, !uid.hasPrefix("CADefaultDeviceAggregate") else { return nil }
        let known = get(device, kAudioDevicePropertyVolumeScalar, &volume, kAudioObjectPropertyScopeInput)
        return InputDevice(device: device, id: uid, name: name,
                           bluetooth: [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(transport),
                           volume: known ? volume : nil)
    }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Bool {
        var where_ = address(selector, scope), size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &where_, 0, nil, &size, &value) == noErr
    }

    private static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var value: Unmanaged<CFString>?
        return get(object, selector, &value) ? value?.takeRetainedValue() as String? : nil
    }

    private static func list(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                             _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var where_ = address(selector, scope), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(object, &where_, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(object, &where_, 0, nil, &size, &ids) == noErr ? ids : []
    }
}

/// Decides which microphone a meeting records from when one disappears or returns.
struct InputChoice {
    enum Step: Equatable { case wait, system, device(String) }

    /// Chosen for this app. Nil follows the input in System Settings.
    let wanted: String?
    /// The microphone the meeting belongs to.
    private(set) var home: String?
    /// Another microphone stands in, because that one is missing or does not start.
    private(set) var away = false
    private var gone = false

    init(wanted: String?) { self.wanted = wanted }

    /// What to open now. Attempts are half a second apart.
    func step(_ attempt: Int, present: [String], standard: String?) -> Step {
        guard let home, present.contains(home) else {
            // Give a cable that slipped a moment before another microphone takes over.
            return wanted != nil && !away && attempt < 5 ? .wait : .system
        }
        // One that is back but does not start must not end the recording.
        if attempt >= 5 { return .system }
        if wanted == nil && (!away || standard == home) { return .system }
        return .device(home)
    }

    mutating func opened(_ id: String?, present: [String]) {
        let missing = home.map { !present.contains($0) } ?? false
        // Another input picked in System Settings during the meeting is a choice, not a failure.
        let picked = wanted == nil && !away && !missing
        if home == nil || picked { home = id }
        away = id != home
        gone = away && missing
    }

    /// Asked every second. True once each time the missing microphone is connected again.
    mutating func returns(present: [String]) -> Bool {
        guard away, let home else { return false }
        guard present.contains(home) else {
            gone = true
            return false
        }
        defer { gone = false }
        return gone
    }
}

/// Judges the sound itself. Bad placement cannot be repaired after the meeting.
struct SoundCheck {
    enum Verdict: Equatable { case listening, clipped, silent }

    private var samples = 0
    /// Loudness of the last ten seconds, one value per buffer.
    private var recent: [(at: Int, clipped: Bool, peak: Float)] = []
    /// Loudness in decibels of each tenth of a second in the last minute.
    private var minute: [Float] = []
    private var energy: Float = 0, gathered = 0

    /// `clipped` is judged before the inputs are mixed, see `Resampler`.
    mutating func add(_ pcm: UnsafeBufferPointer<Float>, clipped: Bool) {
        guard !pcm.isEmpty else { return }
        var peak: Float = 0
        for x in pcm {
            peak = max(peak, abs(x))
            energy += x * x
            gathered += 1
            if gathered == 1600 {
                minute.append(10 * log10(energy / 1600 + 1e-14))
                if minute.count > 600 { minute.removeFirst() }
                energy = 0
                gathered = 0
            }
        }
        samples += pcm.count
        recent.append((samples, clipped, peak))
        recent.removeAll { $0.at < samples - 160_000 }
    }

    /// While recording. Quiet speech looks like a pause, so it is not judged here.
    var live: Verdict {
        if recent.filter(\.clipped).count >= 3 { return .clipped }
        if samples >= 80_000, recent.allSatisfy({ $0.peak < 0.0003 }) { return .silent }
        return .listening
    }

    /// How far the loud moments of the last minute rise above the background.
    var contrast: Float? {
        guard minute.count == 600 else { return nil }
        let sorted = minute.sorted()
        return sorted[570] - sorted[60]
    }

    /// In far-field meetings, minutes with speech measured 9 dB or more. With
    /// noise added, words were lost quickly below 8. A pause has little contrast
    /// too, so this only counts when `spoken` ms of the last minute were speech.
    static func noisy(_ contrast: Float?, spoken: Int, already: Bool) -> Bool {
        guard let contrast, spoken >= 12_000 else { return false }
        return contrast < (already ? 9 : 8)
    }
}
