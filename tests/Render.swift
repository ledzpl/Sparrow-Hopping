import AppKit
import CryptoKit
import SwiftUI

@main enum Render {
    @MainActor static func snapshot<T: View>(_ root: T, _ name: String, _ size: NSSize, dark: Bool = false) throws {
        let folder = URL(fileURLWithPath: ".build", isDirectory: true)
        let view = NSHostingView(rootView: root.frame(width: size.width, height: size.height))
        view.frame = NSRect(origin: .zero, size: size)
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        let data = image.representation(using: .png, properties: [:])!
        let name = Language.korean ? name : name + "-en"
        try data.write(to: folder.appendingPathComponent("\(name).png"))
        print("Rendered: \(name) \(image.pixelsWide)x\(image.pixelsHigh)")
    }

    @MainActor static func main() throws {
        Sky.fixedHour = 11
        for korean in [true, false] {
            Language.korean = korean
            try screens()
        }
    }

    @MainActor static func screens() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let standard = NSSize(width: 1024, height: 730)
        let minimum = NSSize(width: 900, height: 650)
        let session = Session(Runtime(home: URL(fileURLWithPath: "Sparrow Hopping.app/Contents/Resources")))
        session.phase = .setup
        try snapshot(MainView(session: session), "setup", standard)
        session.verified = true
        try snapshot(MainView(session: session), "checked", minimum)
        session.verified = false
        session.error = L("Cohere 음성 인식 파일이 없거나 불완전합니다. Sparrow Hopping ZIP을 다시 풀어 주세요.",
                          "The Cohere speech recognition file is missing or incomplete. Unzip Sparrow Hopping again.")
        try snapshot(MainView(session: session), "setup-error", minimum)
        session.showExample()
        try snapshot(MainView(session: session), "example", standard)
        try snapshot(Editor(session: session, choice: EditorChoice(uid: "s1")), "rename", NSSize(width: 430, height: 300))
        try snapshot(Editor(session: session, choice: EditorChoice(uid: "s2", index: 1, speech: session.meeting.rows[1])), "edit", NSSize(width: 430, height: 386))
        session.phase = .live
        session.micName = "MacBook Pro 마이크"
        session.clock.meter = (1...34).map { abs(sin(Double($0) * 0.75)) * 0.6 }
        session.meeting.rows[6].pending = true
        try snapshot(MainView(session: session), "live", standard)
        try snapshot(MainView(session: session), "live-dark", standard, dark: true)
        session.trial = true
        session.meeting.rows = Array(session.meeting.rows.prefix(2))
        session.elapsed = 13000
        session.through = 12000
        try snapshot(MainView(session: session), "trial", minimum)
        session.reset()
        session.phase = .idle
        try snapshot(MainView(session: session), "idle", standard)
        try snapshot(MainView(session: session), "idle-dark", minimum, dark: true)
        session.error = L("입력 장치가 변경되어 녹음을 멈췄습니다.", "Recording stopped because the input device changed.")
        session.permissionMissing = true
        try snapshot(MainView(session: session), "idle-error", minimum)
        session.error = ""
        session.permissionMissing = false
        try snapshot(AppMark(size: 256), "mark", NSSize(width: 300, height: 300))
        try snapshot(HStack(spacing: 24) {
            Sparrow(color: .speaker("s1"), size: 200)
            Sparrow(color: .speaker("s2"), size: 200, singing: true)
            Sparrow(color: .speaker("s5"), size: 200, happy: true, facingLeft: true)
        }.padding(24).background(Color.raised), "poses", NSSize(width: 720, height: 260))
        var book = VoiceBook()
        for (i, name) in ["s1", "s2", "s3"].map { Meeting.sample.name($0) }.enumerated() {
            book.remember(name, key: name, voice: Voice(vector: (0..<3).map { $0 == i ? 1 : 0 }, ms: 9000))
        }
        let known = Session(Runtime(home: URL(fileURLWithPath: "Sparrow Hopping.app/Contents/Resources")), book: book)
        known.phase = .setup
        try snapshot(MainView(session: known), "setup-voices", minimum)
        try snapshot(VoiceList(session: known), "voices", NSSize(width: 430, height: 460))
        known.phase = .idle
        try snapshot(MainView(session: known), "idle-voices", standard)
        known.phase = .live
        known.receive(Report(event: "transcript", rows: Array(Meeting.sample.rows.prefix(4)), through: 22000, voices: [
            "s1": Voice(vector: [1, 0, 0], ms: 9000), "s2": Voice(vector: [0, 1, 0], ms: 5000)]))
        try snapshot(MainView(session: known), "recognized", standard)
        // Many people, long names, a long meeting and repeated turns.
        let crowd = Session(Runtime(home: URL(fileURLWithPath: "Sparrow Hopping.app/Contents/Resources")))
        crowd.phase = .finished
        crowd.elapsed = 3_600_000
        crowd.through = crowd.elapsed
        crowd.meeting.rows = (0..<600).map { i in
            Speech(start: i * 6000, end: i * 6000 + 5200, speaker: "s\((i / 2 * 7) % 12 + 1)",
                   text: "안건이 많아서 순서대로 짧게 이야기하고, 결정한 내용은 바로 적어 두면 좋겠습니다. 다음 순서로 넘어갈게요.")
        }
        crowd.rename("s1", to: "브랜드마케팅팀 김수한무거북이와두루미")
        try snapshot(MainView(session: crowd), "crowd", minimum)
        try snapshot(Editor(session: known, choice: EditorChoice(uid: "s3")), "remember", NSSize(width: 430, height: 400))
        session.showExample()
        session.phase = .finishing
        session.progress = 0.42
        session.status = L("전체 녹음으로 화자와 발언을 다시 맞추고 있습니다.", "Matching speakers and words again using the full recording.")
        try snapshot(MainView(session: session), "finish", standard)
        session.finishNow()
        let kept = Recording()!
        kept.append(Data(count: 64000))
        session.keep(kept)
        try snapshot(MainView(session: session), "done", standard)
        try snapshot(MainView(session: session), "done-small", minimum)
        // Closing an unsaved meeting would wait for an answer.
        session.saved = true
        session.recordingSaved = true
        for (name, hour) in [("dawn", 7), ("dusk", 18), ("night", 22)] {
            Sky.fixedHour = hour
            try snapshot(MainView(session: known), "sky-" + name, minimum)
            session.reset()
            session.phase = .idle
            try snapshot(MainView(session: session), "sky-idle-" + name, minimum)
            try snapshot(MainView(session: session), "sky-idle-dark-" + name, minimum, dark: true)
        }
        Sky.fixedHour = 11

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let library = Library(folder: folder) { _ in key }
        let archive = Session(Runtime(home: URL(fileURLWithPath: "Sparrow Hopping.app/Contents/Resources")), library: library)
        func settle() { while archive.listing || archive.keeping == .saving { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) } }
        archive.phase = .idle
        archive.showLibrary()
        settle()
        try snapshot(MainView(session: archive), "library-empty", minimum)
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 14, minute: 12))!
        for (i, ago) in [0.0, 1.2, 6.9, 8.05].enumerated() {
            var meeting = Meeting.sample
            meeting.rows = Array(meeting.rows[(i % 3)...])
            let id = UUID()
            try library.save(Record(id: id, started: day.addingTimeInterval(-ago * 86400), length: 34_000 + i * 1_000, meeting: meeting))
            if i != 2 { try library.saveAudio(kept.m4a(), id) }
        }
        try Data("damaged".utf8).write(to: folder.appendingPathComponent("\(UUID().uuidString).meeting"))
        archive.showLibrary()
        settle()
        try snapshot(MainView(session: archive), "library", standard)
        try snapshot(MainView(session: archive), "library-dark", minimum, dark: true)
        archive.open(archive.entries[0])
        try snapshot(MainView(session: archive), "opened", standard)
        try snapshot(MainView(session: archive), "opened-small", minimum)
        try snapshot(PrivacyDetail(), "privacy", NSSize(width: 330, height: 290))
        for dark in [false, true] {
            try snapshot(VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    let row = Speech(start: i * 4000, end: i * 4000 + 3000, speaker: "s\(i + 1)", text: Meeting.sample.rows[i].text,
                                     overlap: i != 1, pending: i != 0)
                    SpeechLine(row: row, name: Meeting.sample.name(row.speaker), continues: false, marked: false, canEdit: false,
                               rename: {}, correct: {})
                }
            }.padding(12).background(Color.canvas), dark ? "signs-dark" : "signs", NSSize(width: 620, height: 260), dark: dark)
        }
        try snapshot(Editor(session: archive, choice: EditorChoice(uid: "s1")), "opened-rename", NSSize(width: 430, height: 300))
    }
}
