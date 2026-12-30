import AVFoundation
import Foundation

/// Plays a decrypted recording straight from memory.
final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published private(set) var time = 0.0
    @Published private(set) var length = 0.0
    private var sound: AVAudioPlayer?
    private var timer: Timer?
    private var request = UUID()

    /// `load` runs in the background, only the first time.
    func play(from start: Double? = nil, load: @escaping () throws -> Data, failed: @escaping () -> Void) {
        if sound != nil { return begin(start) }
        guard !loading else { return }
        loading = true
        let id = UUID()
        request = id
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ready = try? AVAudioPlayer(data: load())
            DispatchQueue.main.async {
                guard let self, self.request == id else { return }
                self.loading = false
                guard let ready else { return failed() }
                ready.delegate = self
                self.sound = ready
                self.length = ready.duration
                self.begin(start ?? self.time)
            }
        }
    }

    private func begin(_ start: Double?) {
        guard let sound else { return }
        if let start { seek(start) }
        playing = sound.play()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let sound = self.sound, self.playing else { return }
            self.time = sound.currentTime
        }
    }

    func pause() {
        sound?.pause()
        timer?.invalidate()
        playing = false
    }

    /// Let the user cue a position before Play without reading or decrypting
    /// a recording. An explicit timestamp always wins over the queued position.
    func seek(_ to: Double) {
        guard to.isFinite else { return }
        guard let sound else {
            time = max(0, to)
            return
        }
        sound.currentTime = max(0, min(to, sound.duration - 0.05))
        time = sound.currentTime
    }

    /// Forget the decrypted sound.
    func clear() {
        request = UUID()
        sound?.stop()
        sound = nil
        timer?.invalidate()
        playing = false
        loading = false
        time = 0
        length = 0
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        timer?.invalidate()
        playing = false
        time = 0
    }
}
