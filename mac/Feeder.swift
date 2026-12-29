import Foundation

/// Sends one recording to one engine, from its beginning. The microphone only
/// writes to the recording, so an engine that is slow, stuck or gone can never
/// stop it, and a new engine hears everything again.
final class Feeder {
    private let recording: Recording
    private let writer: FileHandle
    private let lock = NSLock()
    private var stopped = false

    init(_ recording: Recording, to writer: FileHandle) {
        self.recording = recording
        self.writer = writer
    }

    func start() {
        let thread = Thread { [self] in
            var at = 0
            while !lock.withLock({ stopped }) {
                let (available, ended) = recording.wait(past: at, timeout: 0.25)
                if available > at {
                    guard let pcm = recording.floats(at: at, count: min(16384, available - at)),
                          (try? writer.write(contentsOf: pcm)) != nil else { break }
                    at += pcm.count / 4
                } else if ended { break }
            }
            try? writer.close()  // EOF requests the final whole-meeting pass.
        }
        thread.name = "Feeder"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// A write that is still blocked ends when the engine's process does.
    func stop() { lock.withLock { stopped = true } }
}
