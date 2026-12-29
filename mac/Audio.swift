import AVFoundation
import Accelerate
import Foundation

enum MicError: LocalizedError {
    case noDevice, convert, backlog, disconnected

    var errorDescription: String? {
        switch self {
        case .noDevice: return L("시스템 설정에서 입력 마이크를 선택한 뒤 다시 시도해 주세요.", "Choose an input microphone in System Settings, then try again.")
        case .convert: return L("마이크 신호를 변환하지 못했습니다. 입력 장치를 확인해 주세요.", "Couldn't convert the microphone signal. Check the input device.")
        case .backlog: return L("오디오 처리가 지연되어 녹음을 멈췄습니다.", "Recording stopped because audio processing fell behind.")
        case .disconnected: return L("입력 장치가 변경되어 녹음을 멈췄습니다.", "Recording stopped because the input device changed.")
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

final class Microphone {
    private let engine = AVAudioEngine()
    private let work = DispatchQueue(label: "kr.hanjari.pcm", qos: .userInitiated)
    private let space = DispatchSemaphore(value: 160)
    private var tapInstalled = false
    private var configurationObserver: NSObjectProtocol?
    private let writer: FileHandle
    private let recording: Recording?
    private var converter: Resampler?
    private var failed = false
    private var samples = 0
    private var check = SoundCheck()
    private let onMeter: (Int, Double, SoundCheck) -> Void
    private let onError: (String) -> Void

    init(writer: FileHandle, recording: Recording? = nil, onMeter: @escaping (Int, Double, SoundCheck) -> Void,
         onError: @escaping (String) -> Void) {
        self.writer = writer
        self.recording = recording
        self.onMeter = onMeter
        self.onError = onError
    }

    /// Without a device, the input chosen in System Settings.
    func start(_ device: InputDevice? = nil) throws {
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
        converter = try Resampler(format)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            // Never wait for Python or disk I/O on the Core Audio thread.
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
        try engine.start()
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            // Choosing a device also reports a change, but recording goes on.
            guard let self, self.tapInstalled, !self.engine.isRunning else { return }
            self.onError(MicError.disconnected.localizedDescription)
        }
    }

    private func fail(_ error: Error) {
        guard !failed else { return }
        failed = true
        DispatchQueue.main.async { self.onError(error.localizedDescription) }
    }

    private func consume(_ buffer: AVAudioPCMBuffer?) {
        guard !failed else { return }
        do {
            guard let converter else { return }
            let (pcm, level) = try converter.convert(buffer)
            guard !pcm.isEmpty else { return }
            // Keep the sound first. It must survive an engine that stops.
            recording?.append(pcm)
            try writer.write(contentsOf: pcm)
            samples += pcm.count / 4
            let ms = samples / 16
            pcm.withUnsafeBytes { check.add($0.bindMemory(to: Float.self)) }
            let check = check
            DispatchQueue.main.async { self.onMeter(ms, level, check) }
        } catch { fail(error) }
    }

    func stop() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine.stop()
        work.async {
            self.consume(nil)
            self.converter = nil
            try? self.writer.close()  // EOF requests the final whole-meeting pass.
        }
    }
}
