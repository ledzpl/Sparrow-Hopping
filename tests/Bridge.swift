import AVFoundation
import Foundation

@main
enum BridgeTests {
    /// In order, so the end cannot overtake sound that is still on its way.
    static let sender = DispatchQueue(label: "sender", qos: .userInitiated)

    static func sendAudio(_ stream: FileHandle) {
        sender.async {
            let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
            buffer.frameLength = 4800
            for i in 0..<4800 {
                buffer.floatChannelData![0][i] = Float(sin(2 * Double.pi * 250 * Double(i) / 48000) * 0.16)
            }
            let convert = try! Resampler(format)
            for _ in 0..<33 { try! stream.write(contentsOf: convert.convert(buffer).0) }
            try! stream.write(contentsOf: convert.convert(nil).0)
        }
    }

    static func main() throws {
        Language.korean = true
        signal(SIGPIPE, SIG_IGN)
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let runtime = Runtime(home: home, resources: root.appendingPathComponent("tests/bridge"))
        try FileManager.default.createDirectory(at: runtime.python.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: runtime.python,
                                                  withDestinationURL: URL(fileURLWithPath: CommandLine.arguments[1]))
        var engine: Engine!
        var events = [String]()
        var finished = false
        var meeting = Meeting()
        engine = Engine(runtime) { report in
            events.append(report.event)
            switch report.event {
            case "ready":
                sendAudio(engine.writer!)
            case "transcript":
                meeting.rows = report.rows!
                if meeting.rows.count == 1 {
                    precondition(meeting.rows[0].speaker == "s1")
                    meeting.rename("s1", "민서")
                    sendAudio(engine.writer!)
                } else {
                    precondition(meeting.name(meeting.rows[0].speaker) == "민서")
                    precondition(meeting.rows[1].speaker == "s2")
                    meeting.rename("s2", "준호")
                    let stream = engine.writer!
                    sender.async { try! stream.close() }
                }
            case "final":
                meeting.rows = report.rows!
                precondition(meeting.rows.allSatisfy { !$0.pending })
                precondition(meeting.plainText == "[00:00:00] 민서  회의를 시작할게요.\n[00:00:03] 준호  좋습니다.\n")
                precondition(report.through! >= 6590 && report.through! < 6620)
                finished = true
            case "progress": precondition(report.through! >= 6590 && report.through! < 6620)
            case "error":
                print(report.message ?? "engine failure")
                finished = true
            default: break
            }
        }
        engine.start(maxSpeakers: 3, language: "ja")
        let deadline = Date().addingTimeInterval(12)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        print("Swift ↔ Python: \(events)")
        guard events == ["status", "ready", "transcript", "transcript", "finishing", "progress", "final"] else {
            engine.cancel()
            exit(1)
        }
        print(meeting.plainText)
    }
}
