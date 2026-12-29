import AVFoundation
import Foundation

/// The sound of one meeting. The file has no name on disk, so it disappears with
/// this object or the app, however the app ends. The
/// library keeps an encrypted copy, and an export a readable one.
final class Recording {
    private let file: FileHandle
    /// Also wakes the feeder that is waiting for more.
    private let lock = NSCondition()
    private var written = 0
    private var broken = false
    private var ended = false

    init?() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let file = try? FileHandle(forUpdating: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        self.file = file
    }

    /// Samples kept so far, at 16 kHz.
    var samples: Int { lock.withLock { written } }
    var milliseconds: Int { samples / 16 }
    /// The disk filled up. Everything before that can still be exported.
    var incomplete: Bool { lock.withLock { broken } }

    /// Takes the same Float32 samples the engine gets and keeps them as 16 bit.
    @discardableResult
    func append(_ pcm: Data) -> Bool {
        let small = pcm.withUnsafeBytes { raw in
            raw.bindMemory(to: Float.self).map { Int16((max(-1, min(1, $0.isFinite ? $0 : 0)) * 32767).rounded()) }
        }
        return lock.withLock {
            guard !broken, !ended else { return false }
            let done = small.withUnsafeBytes { raw -> Bool in
                var sent = 0
                while sent < raw.count {
                    let n = pwrite(file.fileDescriptor, raw.baseAddress! + sent, raw.count - sent, off_t(written * 2 + sent))
                    if n <= 0 { return false }
                    sent += n
                }
                return true
            }
            if done { written += small.count } else { broken = true }
            lock.broadcast()
            return done
        }
    }

    /// Nothing more will come. Whoever reads along can stop at the end.
    func finish() {
        lock.withLock {
            ended = true
            lock.broadcast()
        }
    }

    func wait(past at: Int, timeout: TimeInterval) -> (available: Int, ended: Bool) {
        lock.withLock {
            if written <= at && !ended { _ = lock.wait(until: Date(timeIntervalSinceNow: timeout)) }
            return (written, ended)
        }
    }

    /// 16 bit samples as they are on disk.
    func raw(at: Int, count: Int) -> Data? {
        var data = Data(count: count * 2)
        let read = data.withUnsafeMutableBytes { pread(file.fileDescriptor, $0.baseAddress!, count * 2, off_t(at * 2)) }
        return read == count * 2 ? data : nil
    }

    func floats(at: Int, count: Int) -> Data? {
        raw(at: at, count: count).map { data in
            data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32767 } }.withUnsafeBytes { Data($0) }
        }
    }

    /// Adds back what `raw` returned earlier.
    func append(raw data: Data) {
        data.withUnsafeBytes { bytes in
            _ = append(bytes.bindMemory(to: Int16.self).map { Float($0) / 32767 }.withUnsafeBytes { Data($0) })
        }
    }

    /// An unencrypted copy, for the user to keep elsewhere.
    func export(to url: URL) throws { try m4a().write(to: url, options: .atomic) }

    /// AAC in an M4A container, made in memory so no readable copy touches the disk.
    func m4a() throws -> Data {
        let total = samples
        let gain = try loudness(total)
        let memory = Memory()
        var pcm = AudioStreamBasicDescription(
            mSampleRate: 16000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        var aac = AudioStreamBasicDescription(
            mSampleRate: 16000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
        var container: AudioFileID?
        try check(AudioFileInitializeWithCallbacks(Unmanaged.passUnretained(memory).toOpaque(), Memory.read, Memory.write,
                                                   Memory.size, Memory.resize, kAudioFileM4AType, &aac, [], &container))
        var closed = false
        var output: ExtAudioFileRef?
        defer {
            if let output { ExtAudioFileDispose(output) }
            if !closed, let container { AudioFileClose(container) }
        }
        try check(ExtAudioFileWrapAudioFileID(container!, true, &output))
        try check(ExtAudioFileSetProperty(output!, kExtAudioFileProperty_ClientDataFormat,
                                          UInt32(MemoryLayout.size(ofValue: pcm)), &pcm))
        var converter: AudioConverterRef?
        var size = UInt32(MemoryLayout<AudioConverterRef>.size)
        try check(ExtAudioFileGetProperty(output!, kExtAudioFileProperty_AudioConverter, &size, &converter))
        var rate: UInt32 = 48000
        try check(AudioConverterSetProperty(converter!, kAudioConverterEncodeBitRate, 4, &rate))
        // An empty value makes the file take over the new bit rate.
        var changed: UnsafeRawPointer?
        try check(ExtAudioFileSetProperty(output!, kExtAudioFileProperty_ConverterConfig,
                                          UInt32(MemoryLayout<UnsafeRawPointer?>.size), &changed))
        var block = [Int16](repeating: 0, count: 16384)
        var at = 0
        while at < total {
            let n = min(block.count, total - at)
            try block.withUnsafeMutableBytes { raw in
                guard pread(file.fileDescriptor, raw.baseAddress!, n * 2, off_t(at * 2)) == n * 2 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                if gain > 1 {
                    let samples = raw.bindMemory(to: Int16.self)
                    for i in 0..<n { samples[i] = Self.louder(samples[i], gain) }
                }
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
                    mNumberChannels: 1, mDataByteSize: UInt32(n * 2), mData: raw.baseAddress))
                try check(ExtAudioFileWrite(output!, UInt32(n), &list))
            }
            at += n
        }
        // Both have to close before the container is complete.
        let last = ExtAudioFileDispose(output!)
        output = nil
        closed = true
        try check(last)
        try check(AudioFileClose(container!))
        return withExtendedLifetime(memory) { memory.data }
    }

    /// Voices across a table arrive 40 dB below full scale, too quiet to listen
    /// to. One factor for the whole meeting keeps near and far, loud and soft as
    /// they were. Recognition gets the original, where this made no difference.
    private func loudness(_ total: Int) throws -> Float {
        var levels: [Float] = []
        var at = 0
        while at + 1600 <= total {
            let n = min(160_000, (total - at) / 1600 * 1600)
            guard let data = raw(at: at, count: n) else { throw CocoaError(.fileReadCorruptFile) }
            data.withUnsafeBytes { bytes in
                let samples = bytes.bindMemory(to: Int16.self)
                for start in stride(from: 0, to: n, by: 1600) {
                    var energy: Float = 0
                    for i in start..<(start + 1600) { energy += Float(samples[i]) * Float(samples[i]) }
                    levels.append((energy / 1600).squareRoot() / 32767)
                }
            }
            at += n
        }
        return Self.gain(levels)
    }

    /// From the loudest 2 %, so a meeting with long pauses is not judged by them.
    static func gain(_ levels: [Float]) -> Float {
        guard !levels.isEmpty else { return 1 }
        let speech = levels.sorted()[min(levels.count - 1, levels.count * 98 / 100)]
        return speech < 0.0005 ? 1 : max(1, min(16, 0.126 / speech))
    }

    /// Peaks bend near full scale instead of being cut off.
    static func louder(_ sample: Int16, _ gain: Float) -> Int16 {
        let x = Float(sample) / 32767 * gain, size = abs(x)
        guard size > 0.7 else { return Int16((x * 32767).rounded()) }
        return Int16(((0.7 + 0.3 * tanh((size - 0.7) / 0.3)) * (x < 0 ? -1 : 1) * 32767).rounded())
    }

    private func check(_ status: OSStatus) throws {
        if status != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    /// A growing file that exists only in memory.
    private final class Memory {
        var data = Data()

        static func at(_ pointer: UnsafeMutableRawPointer) -> Memory { Unmanaged<Memory>.fromOpaque(pointer).takeUnretainedValue() }

        static let read: AudioFile_ReadProc = { me, position, count, buffer, done in
            let memory = Memory.at(me)
            let start = min(Int(position), memory.data.count)
            let n = min(Int(count), memory.data.count - start)
            memory.data.withUnsafeBytes { if n > 0 { memcpy(buffer, $0.baseAddress! + start, n) } }
            done.pointee = UInt32(n)
            return noErr
        }
        static let write: AudioFile_WriteProc = { me, position, count, buffer, done in
            let memory = Memory.at(me)
            let end = Int(position) + Int(count)
            if memory.data.count < end { memory.data.count = end }
            memory.data.withUnsafeMutableBytes { if count > 0 { memcpy($0.baseAddress! + Int(position), buffer, Int(count)) } }
            done.pointee = count
            return noErr
        }
        static let size: AudioFile_GetSizeProc = { Int64(Memory.at($0).data.count) }
        static let resize: AudioFile_SetSizeProc = { Memory.at($0).data.count = Int($1); return noErr }
    }
}
