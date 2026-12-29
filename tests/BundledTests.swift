import AVFoundation
import Foundation

// Read only the public, built-in macOS voice previews if present. Neither the
// source files nor the test signal belong in the application or archive.
@main
enum BundledTests {
    static func previewAudio() throws -> Data? {
        let root = URL(fileURLWithPath: "/System/Library/AssetsV2/com_apple_MobileAsset_TTSAXResourceModelAssets")
        let files = FileManager.default
        guard let candidates = try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil),
              let directory = candidates.map({ $0.appendingPathComponent("AssetData/Contents") })
                  .first(where: { files.isReadableFile(atPath: $0.appendingPathComponent("com.apple.voice.enhanced.ko-KR.Minsu.caf").path) })
        else { return nil }
        var pieces = [Data]()
        for name in ["Minsu", "Jina", "Yuna"] {
            let url = directory.appendingPathComponent("com.apple.voice.enhanced.ko-KR.\(name).caf")
            guard files.isReadableFile(atPath: url.path) else { return nil }
            let file = try AVAudioFile(forReading: url)
            let convert = try Resampler(file.processingFormat)
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
            var pcm = Data()
            while file.framePosition < file.length {
                try file.read(into: buffer)
                guard buffer.frameLength > 0 else { break }
                pcm.append(try convert.convert(buffer).0)
            }
            pcm.append(try convert.convert(nil).0)
            let length = 5 * 16000 * 4
            guard pcm.count <= length && pcm.count >= length * 4 / 5 else { return nil }
            pcm.append(Data(count: length - pcm.count))
            pieces.append(pcm)
        }
        return [0, 1, 2, 1, 0, 2].reduce(into: Data()) { $0.append(pieces[$1]) }
    }

    @MainActor static func pump(seconds: Double, until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
        }
        precondition(done(), "Timed out waiting for the bundled child")
    }

    /// Same people in another order, at another level, with echo and noise.
    @MainActor static func nextMeeting(_ runtime: Runtime, _ file: URL, _ first: Data) {
        let clean = first.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let clip = 5 * 16000
        var speech = [Float]()
        for i in [2, 0, 1] { speech += clean[(i * clip)..<((i + 1) * clip)].map { $0 * 0.45 } }
        var room = speech
        for (delay, gain) in [(193, Float(0.16)), (390, 0.07), (832, 0.043), (1601, 0.026)] {
            for i in delay..<room.count { room[i] += gain * speech[i - delay] }
        }
        var seed = SystemRandomNumberGenerator()
        for i in room.indices { room[i] += Float.random(in: -0.004...0.004, using: &seed) }
        let pcm = room.withUnsafeBytes { Data($0) }
        let session = Session(runtime, book: VoiceBook(file: file))
        precondition(session.book.people.map(\.name).sorted() == ["참가자1", "참가자2", "참가자3"])
        var finished = false
        var engine: Engine!
        engine = Engine(runtime) { report in
            session.receive(report)
            switch report.event {
            case "ready":
                session.phase = .live
                let stream = engine.writer!
                DispatchQueue.global(qos: .userInitiated).async {
                    try! stream.write(contentsOf: pcm)
                    try! stream.close()
                }
            case "final", "error": finished = true
            default: break
            }
        }
        engine.start(language: "ko")
        pump(seconds: 90) { finished }
        precondition(session.error.isEmpty, session.error)
        let names = session.meeting.rows.map { session.meeting.name($0.speaker) }
        print("Next meeting, names from stored voices \(names)")
        precondition(names == ["참가자3", "참가자1", "참가자2"] && session.meeting.names.isEmpty)
    }

    @MainActor static func main() throws {
        Language.korean = true
        signal(SIGPIPE, SIG_IGN)
        let runtime = Runtime(home: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        let store = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: store) }
        let file = store.appendingPathComponent("voices.json")
        var book = VoiceBook(file: file)
        book.setEnabled(true)
        let session = Session(runtime, book: book)
        precondition(session.phase == .idle && session.installed)
        session.phase = .setup
        session.checkModels()
        pump(seconds: 90) { session.phase != .checking }
        precondition(session.verified && session.error.isEmpty, session.error)
        print("Bundled models verified from Swift, no microphone permission needed")
        session.reset()
        let preview = try previewAudio()
        let pcm = preview ?? Data(count: 3 * 16000 * 4)
        let hop = 3 * 16000 * 4
        var position = 0
        var events = [String]()
        var finished = false
        var failure = ""
        var engine: Engine!
        var updates = [Int]()
        func sendNext() {
            if position == pcm.count {
                session.elapsed = pcm.count / 64
                session.stop()
                try! engine.writer!.close()
                return
            }
            let slice = pcm.subdata(in: position..<(position + hop))
            position += hop
            let stream = engine.writer!
            DispatchQueue.global(qos: .userInitiated).async {
                try! stream.write(contentsOf: slice)
            }
        }
        engine = Engine(runtime) { report in
            events.append(report.event)
            switch report.event {
            case "ready":
                // Replay a file through the same pipe used by the microphone.
                session.phase = .live
                sendNext()
            case "transcript":
                session.receive(report)
                updates.append(report.through!)
                if preview != nil {
                    let participants = session.meeting.participants
                    for (i, id) in participants.enumerated() where session.meeting.names[id] == nil {
                        session.rename(id, to: "참가자\(i + 1)")
                    }
                    precondition(session.meeting.rows.last?.pending == true)
                }
                sendNext()
            case "progress": session.receive(report)
            case "final":
                session.receive(report)
                finished = true
            case "error":
                failure = report.message ?? "Bundled engine failed"
                finished = true
            default: break
            }
        }
        engine.start(language: "ko")
        pump(seconds: 150) { finished }
        precondition(failure.isEmpty, failure)
        precondition(session.phase == .finished)
        // The final pass reports how far it is, and ends at the end of the sound.
        let ending = Array(events.drop { $0 != "finishing" })
        precondition(ending.first == "finishing" && ending.last == "final")
        precondition(ending.count > 2 && ending.dropFirst().dropLast().allSatisfy { $0 == "progress" })
        precondition(session.progress == 1, "Progress stopped at \(session.progress)")
        precondition(session.meeting.rows.allSatisfy { !$0.pending })
        precondition(updates == Array(stride(from: 3000, through: pcm.count / 64, by: 3000)))
        print("Live updates (ms) \(updates)")
        guard preview != nil else {
            precondition(session.meeting.rows.isEmpty)
            print("No local Korean voice previews on this machine, silent pipe test passed")
            return
        }
        let expected = ["s1", "s2", "s3", "s2", "s1", "s3"]
        let rows = session.meeting.rows
        print("Korean voice sequence \(rows.map(\.speaker))")
        precondition(rows.map(\.speaker) == expected)
        for (i, row) in rows.enumerated() {
            precondition(abs(row.start - i * 5000) < 250)
            precondition(row.text.contains("한국어"))
            precondition(session.meeting.name(row.speaker) == "참가자" + String(row.speaker.dropFirst()))
        }
        nextMeeting(runtime, file, preview!)
        session.rename("s1", to: "이한결")
        let txt = session.meeting.plainText
        precondition(txt.components(separatedBy: "이한결").count == 3)
        precondition(txt.split(separator: "\n").count == 6)
        precondition(txt.hasPrefix("[00:00:00] 이한결  "))
        precondition(!txt.contains("잠정") && !txt.contains("겹침"))
        let saved = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: saved) }
        try txt.write(to: saved, atomically: true, encoding: .utf8)
        let read = try String(contentsOf: saved, encoding: .utf8)
        precondition(read == txt)
        print("Real Korean speech, single-channel capture path, 3 voices, 6 turns and UTF-8 TXT OK")
    }
}
