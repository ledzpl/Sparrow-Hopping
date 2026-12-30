import AVFoundation
import Accelerate
import Foundation

enum MicError: LocalizedError {
    case noDevice, convert, backlog, disconnected, full

    var errorDescription: String? {
        switch self {
        case .noDevice: return L("시스템 설정에서 입력 마이크를 선택한 뒤 다시 시도해 주세요.", "Choose an input microphone in System Settings, then try again.")
        case .convert: return L("마이크 신호를 변환하지 못했습니다. 입력 장치를 확인해 주세요.", "Couldn't convert the microphone signal. Check the input device.")
        case .backlog: return L("오디오 처리가 지연되어 녹음을 멈췄습니다.", "Recording stopped because audio processing fell behind.")
        case .disconnected: return L("마이크 연결이 끊겨 녹음을 멈췄습니다.", "Recording stopped because the microphone was disconnected.")
        case .full: return L("저장 공간이 부족해 녹음을 멈췄습니다. 지금까지의 녹음은 그대로 있습니다.", "Recording stopped because storage is full. The recording up to this point is safe.")
        }
    }
}

final class Resampler {
    static let mono = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
    private let converter: AVAudioConverter
    /// For each input: the energy of its background, how far it lately rose above
    /// that, and its part of the mix.
    private var background: [Float], voice: [Float], share: [Float]
    private var heard = Set<Int>(), decided = false
    /// An input in use reached full scale in the last buffer. A mix or a lower
    /// sample rate no longer shows that.
    private(set) var clipped = false

    init(_ format: AVAudioFormat) throws {
        // Several inputs are mixed here first. The converter would average two, and turn
        // three or more into silence unless it knows where each one is placed.
        let count = Int(format.channelCount), mixes = count > 1 && format.commonFormat == .pcmFormatFloat32
        guard format.sampleRate > 0, count > 0, mixes || count < 3,
              let source = mixes ? AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1) : format,
              let converter = AVAudioConverter(from: source, to: Self.mono) else {
            throw MicError.noDevice
        }
        self.converter = converter
        background = Array(repeating: .infinity, count: count)
        voice = Array(repeating: 0, count: count)
        share = Array(repeating: 1 / Float(count), count: count)
        converter.downmix = true
        converter.primeMethod = .none
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
    }

    /// Each input counts by its energy above its own background, so the one nearest to
    /// whoever speaks leads, and people talking at once are all heard. One that only
    /// hisses or hums adds nothing. Taking just the loudest input would lose the
    /// meeting to a humming cable.
    private func mix(_ source: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        guard let mono = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: max(1, source.frameLength)),
              let from = source.floatChannelData, let to = mono.floatChannelData?.pointee else { throw MicError.convert }
        mono.frameLength = source.frameLength
        guard source.frameLength > 0 else { return mono }
        let n = vDSP_Length(source.frameLength), step = vDSP_Stride(source.stride)
        let seconds = Float(Double(source.frameLength) / source.format.sampleRate)
        for channel in share.indices {
            var energy: Float = 0
            vDSP_measqv(from[channel], step, &energy, n)
            // Fades within half a second: gaps between words change little, and the next
            // person is soon at full level.
            voice[channel] *= exp(-seconds / 0.2)
            // Below -80 dB nothing is connected, or the device has not started yet.
            guard energy.isFinite, energy > 1e-8 else { continue }
            heard.insert(channel)
            // Follows a quieter background at once, and a louder one by 3 dB a second.
            background[channel] = min(energy, background[channel] * pow(2, seconds))
            voice[channel] = max(voice[channel], energy - 2 * background[channel])
        }
        var parts = voice
        if parts.max()! > 1e-8 { decided = true } else {
            // A pause changes nothing. Before anyone has spoken, all inputs with sound are equal.
            parts = decided || heard.isEmpty ? share : share.indices.map { heard.contains($0) ? 1 : 0 }
        }
        let total = parts.reduce(0, +)
        vDSP_vclr(to, 1, n)
        for channel in share.indices {
            var start = share[channel]
            share[channel] = parts[channel] / total
            var slope = (share[channel] - start) / Float(n)
            vDSP_vrampmuladd(from[channel], step, &start, &slope, to, 1, n)
        }
        return mono
    }

    /// As long as three samples at 16 kHz, so a single peak does not count.
    private func reachesFullScale(_ source: AVAudioPCMBuffer) -> Bool {
        guard let from = source.floatChannelData else { return false }
        let step = source.stride, count = Int(source.frameLength)
        let enough = Int((source.format.sampleRate * 3 / 16000).rounded(.up))
        return share.indices.contains { channel in
            var peak: Float = 0
            vDSP_maxmgv(from[channel], step, &peak, vDSP_Length(count))
            // Loud pieces are rare. Only those are worth counting.
            guard peak >= 0.985, share[channel] > 0.02 else { return false }
            var full = 0
            for i in 0..<count where abs(from[channel][i * step]) >= 0.985 { full += 1 }
            return full >= enough
        }
    }

    func convert(_ original: AVAudioPCMBuffer?) throws -> (Data, Double) {
        let source = try original.map { $0.format.channelCount > converter.inputFormat.channelCount ? try mix($0) : $0 }
        clipped = original.map(reachesFullScale) ?? false
        let frames = source.map { ceil(Double($0.frameLength) * 16000 / $0.format.sampleRate) } ?? 0
        guard let buffer = AVAudioPCMBuffer(pcmFormat: Self.mono, frameCapacity: UInt32(frames) + 512)
        else { throw MicError.convert }
        var offered = false
        var error: NSError?
        let status = converter.convert(to: buffer, error: &error) { _, flag in
            guard let source else {
                flag.pointee = .endOfStream
                return nil
            }
            if offered {
                flag.pointee = .noDataNow
                return nil
            }
            offered = true
            flag.pointee = .haveData
            return source
        }
        guard status != .error, let p = buffer.floatChannelData?.pointee else {
            throw error ?? MicError.convert as Error
        }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return (Data(), 0) }
        var rms: Float = 0
        vDSP_rmsqv(p, 1, &rms, vDSP_Length(n))
        let level = min(1, max(0, (20 * log10(max(Double(rms), 0.000001)) + 60) / 56))
        return (Data(bytes: p, count: n * MemoryLayout<Float>.size), level)
    }
}

/// Records one meeting. A device that disappears or falls silent is replaced
/// while the recording goes on, with silence for the time in between.
final class Microphone {
    private var engine = AVAudioEngine()
    private let work = DispatchQueue(label: "watson.sparrow.hopping.pcm", qos: .userInitiated)
    private let space = DispatchSemaphore(value: 160)
    private var tapInstalled = false
    private var configurationObserver: NSObjectProtocol?
    private let recording: Recording
    private var converter: Resampler?
    private var failed = false
    private var stopped = false
    private var recovering = false
    private var choice = InputChoice(wanted: nil)
    private var watch: Timer?
    private var check = SoundCheck()
    /// When sound last arrived. The clock stands still while the Mac sleeps.
    private let clock = NSLock()
    private var heard = ProcessInfo.processInfo.systemUptime
    private var gapSince: TimeInterval?
    static let longestGap = 60.0
    private let onMeter: (Int, Double, SoundCheck) -> Void
    /// The microphone in use now, and whether it only stands in for a missing one.
    private let onChange: (InputDevice?, Bool) -> Void
    private let onError: (String) -> Void

    init(recording: Recording, onMeter: @escaping (Int, Double, SoundCheck) -> Void,
         onChange: @escaping (InputDevice?, Bool) -> Void, onError: @escaping (String) -> Void) {
        self.recording = recording
        self.onMeter = onMeter
        self.onChange = onChange
        self.onError = onError
    }

    /// Without a device, the input chosen in System Settings.
    func start(_ device: InputDevice? = nil) throws {
        choice = InputChoice(wanted: device?.id)
        try open(device)
        choice.opened((device ?? InputDevice.standard())?.id, present: InputDevice.all().map(\.id))
        clock.withLock { heard = ProcessInfo.processInfo.systemUptime }
        let watch = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, !self.recovering else { return }
            let last = self.clock.withLock { self.heard }
            if ProcessInfo.processInfo.systemUptime - last > 5 { return self.interrupted() }
            // Only while another microphone stands in, so this is rarely asked.
            if self.choice.away, self.choice.returns(present: InputDevice.all().map(\.id)) { self.interrupted() }
        }
        RunLoop.main.add(watch, forMode: .common)
        self.watch = watch
    }

    private func open(_ device: InputDevice?) throws {
        engine = AVAudioEngine()
        let input = engine.inputNode
        // Choose the device before anything asks for a format. The node remembers the first one.
        if let device {
            var id = device.device
            guard let unit = input.audioUnit,
                  AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                       &id, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr else { throw MicError.noDevice }
        }
        let format = input.outputFormat(forBus: 0)
        // A tap in any other format would crash the app instead of reporting an error.
        guard format.sampleRate > 0, format.sampleRate == input.inputFormat(forBus: 0).sampleRate else { throw MicError.noDevice }
        let converter = try Resampler(format)
        work.async { self.converter = converter }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            clock.withLock { self.heard = ProcessInfo.processInfo.systemUptime }
            // Never wait for disk I/O on the Core Audio thread.
            guard space.wait(timeout: .now()) == .success else {
                work.async { self.fail(MicError.backlog) }
                return
            }
            let copy = buffer.copy() as! AVAudioPCMBuffer
            work.async {
                defer { self.space.signal() }
                self.consume(copy)
            }
        }
        tapInstalled = true
        engine.prepare()
        do { try engine.start() } catch {
            close()
            throw error
        }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            // Choosing a device also reports a change, but recording goes on.
            guard let self, self.tapInstalled, !self.engine.isRunning else { return }
            self.interrupted()
        }
    }

    private func close() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine.stop()
    }

    private func interrupted() {
        guard !recovering, !stopped else { return }
        recovering = true
        Diagnostics.shared.note("microphone interrupted")
        close()
        let last = clock.withLock { heard }
        work.async {
            self.consume(nil)  // What the old converter still holds.
            self.converter = nil
            self.gapSince = self.gapSince ?? last
        }
        reopen(1)
    }

    private func reopen(_ attempt: Int) {
        guard !stopped else { return }
        do {
            let all = InputDevice.all(), standard = InputDevice.standard()
            var chosen: InputDevice?
            switch choice.step(attempt, present: all.map(\.id), standard: standard?.id) {
            case .wait: throw MicError.noDevice
            case .system: break
            case .device(let id): chosen = all.first { $0.id == id }
            }
            try open(chosen)
            let used = chosen ?? standard
            choice.opened(used?.id, present: all.map(\.id))
            clock.withLock { heard = ProcessInfo.processInfo.systemUptime }
            recovering = false
            Diagnostics.shared.note("microphone back after \(attempt) attempts\(choice.away ? ", another one stands in" : "")")
            onChange(used, choice.away)
        } catch {
            guard attempt < 40 else { return fail(MicError.disconnected) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.reopen(attempt + 1) }
        }
    }

    private func fail(_ error: Error) {
        DispatchQueue.main.async {
            guard !self.failed, !self.stopped else { return }
            self.failed = true
            Diagnostics.shared.note("microphone stopped: \(Diagnostics.reason(error))")
            self.onError(error.localizedDescription)
        }
    }

    /// Silence that keeps later remarks at their real time, in samples.
    static func gap(from: TimeInterval, to: TimeInterval) -> Int { Int(max(0, min(longestGap, to - from)) * 16000) }

    private func consume(_ buffer: AVAudioPCMBuffer?) {
        do {
            guard let converter else { return }
            if buffer != nil, let since = gapSince {
                gapSince = nil
                let silence = Self.gap(from: since, to: ProcessInfo.processInfo.systemUptime)
                guard recording.append(Data(count: silence * 4)) else { throw MicError.full }
            }
            let (pcm, level) = try converter.convert(buffer)
            guard !pcm.isEmpty else { return }
            guard recording.append(pcm) else { throw MicError.full }
            let ms = recording.milliseconds
            pcm.withUnsafeBytes { self.check.add($0.bindMemory(to: Float.self), clipped: converter.clipped) }
            let check = self.check
            DispatchQueue.main.async { self.onMeter(ms, level, check) }
        } catch { fail(error) }
    }

    /// `done` runs on the main thread once the last sound is in the recording.
    func stop(_ done: @escaping () -> Void = {}) {
        stopped = true
        watch?.invalidate()
        close()
        work.async {
            self.consume(nil)
            self.converter = nil
            self.recording.finish()
            DispatchQueue.main.async(execute: done)
        }
    }

    /// For an app about to quit. Returns once the last sound is in the recording.
    func stopAndWait() {
        stop()
        work.sync {}
    }
}
