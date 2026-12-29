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
    /// Channels that have carried sound. Unused inputs would only make speech quieter.
    private var heard = Set<Int>()

    init(_ format: AVAudioFormat) throws {
        // The converter turns three or more channels into silence unless it knows
        // where each one is placed. Those are mixed here first.
        let many = format.channelCount > 2
        guard format.sampleRate > 0, format.channelCount > 0, !many || format.commonFormat == .pcmFormatFloat32,
              let source = many ? AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1) : format,
              let converter = AVAudioConverter(from: source, to: Self.mono) else {
            throw MicError.noDevice
        }
        self.converter = converter
        converter.downmix = true
        converter.primeMethod = .none
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
    }

    private func mix(_ source: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        guard let mono = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: max(1, source.frameLength)),
              let from = source.floatChannelData, let to = mono.floatChannelData?.pointee else { throw MicError.convert }
        mono.frameLength = source.frameLength
        let n = vDSP_Length(source.frameLength), step = vDSP_Stride(source.stride)
        vDSP_vclr(to, 1, n)
        for channel in 0..<Int(source.format.channelCount) {
            var peak: Float = 0
            vDSP_maxmgv(from[channel], step, &peak, n)
            if peak > 0.0003 { heard.insert(channel) }
            if heard.contains(channel) { vDSP_vadd(from[channel], step, to, 1, to, 1, n) }
        }
        var share = 1 / Float(max(1, heard.count))
        vDSP_vsmul(to, 1, &share, to, 1, n)
        return mono
    }

    func convert(_ original: AVAudioPCMBuffer?) throws -> (Data, Double) {
        let source = try original.map { $0.format.channelCount > 2 ? try mix($0) : $0 }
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
            Diagnostics.shared.note("microphone stopped: \((error as? MicError).map { "\($0)" } ?? "\((error as NSError).domain) \((error as NSError).code)")")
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
            pcm.withUnsafeBytes { self.check.add($0.bindMemory(to: Float.self)) }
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
}
