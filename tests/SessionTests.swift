import AVFoundation
import CryptoKit
import Foundation

@main
enum SessionTests {
    static func voice(_ x: Float, _ y: Float, _ z: Float, ms: Int = 5000) -> Voice {
        Voice(vector: [x, y, z], ms: ms)
    }

    @MainActor static func meeting(_ runtime: Runtime, _ file: URL) -> Session {
        let session = Session(runtime, book: VoiceBook(file: file))
        session.phase = .live
        return session
    }

    @MainActor static func hear(_ session: Session, _ voices: [String: Voice], event: String = "transcript") {
        let rows = voices.keys.sorted().enumerated().map {
            Speech(start: $0.offset * 5000, end: $0.offset * 5000 + 4000, speaker: $0.element, text: "네.")
        }
        session.receive(Report(event: event, rows: rows, through: 9000, voices: voices))
    }

    @MainActor static func voiceMemory(_ runtime: Runtime, _ file: URL) throws {
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        var s = meeting(runtime, file)
        precondition(s.book.enabled && s.book.people.isEmpty)
        // Too little speech at first. The name is stored once there is enough.
        hear(s, ["s1": voice(1, 0, 0, ms: 900), "s2": voice(0, 1, 0)])
        s.rename("s1", to: "민서")
        precondition(s.book.people.isEmpty && s.needsMoreSpeech("s1") && s.voiceNote!.contains("3초 이상"))
        hear(s, ["s1": voice(1, 0, 0), "s2": voice(0, 1, 0)])
        precondition(s.book.people.map(\.name) == ["민서"] && s.voiceNote == "목소리 저장됨: 민서")
        // Fixing a typo moves the sample. Opting out stores nothing.
        s.rename("s1", to: "김민서")
        precondition(s.book.people.map(\.name) == ["김민서"])
        s.rename("s2", to: "손님", remember: false)
        hear(s, ["s1": voice(1, 0.1, 0), "s2": voice(0, 1, 0)], event: "final")
        precondition(s.book.people.count == 1 && s.book.people[0].samples.count == 1)
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        precondition(mode == 0o600)

        // The next meeting has different numbers and a slightly different voice.
        s = meeting(runtime, file)
        hear(s, ["s1": voice(0, 1, 0), "s2": voice(0.9, 0.3, 0.1, ms: 1000)])
        precondition(s.meeting.recognized.isEmpty)
        hear(s, ["s1": voice(0, 1, 0), "s2": voice(0.9, 0.3, 0.1)])
        precondition(s.meeting.name("s1") == "화자 1" && s.meeting.name("s2") == "김민서" && s.isRecognized("s2"))
        precondition(s.meeting.plainText.contains("김민서  네."))
        // An unconfirmed guess never trains the stored voice.
        precondition(s.book.people[0].samples.count == 1)
        s.rename("s2", to: "김민서")
        precondition(!s.isRecognized("s2") && s.book.people[0].samples.count == 2)
        // Clearing a name is final for this meeting and withdraws the sample.
        s.rename("s2", to: "")
        hear(s, ["s2": voice(1, 0, 0)])
        precondition(s.meeting.name("s2") == "화자 2" && s.book.people[0].samples.count == 1)

        // Another room makes the same voice less alike. Named, offered, or left alone.
        s = meeting(runtime, file)
        hear(s, ["s1": voice(0.55, 0, 0.835)])
        precondition(s.isRecognized("s1") && s.suggestion("s1") == nil)
        s = meeting(runtime, file)
        hear(s, ["s1": voice(0.43, 0, 0.903), "s2": voice(0.2, 0, 0.98)])
        precondition(s.meeting.recognized.isEmpty && s.suggestion("s1") == "김민서" && s.suggestion("s2") == nil)
        // One voice under two names is pointed out, since neither can win later.
        s = meeting(runtime, file)
        hear(s, ["s1": voice(1, 0, 0)])
        s.rename("s1", to: "민서 님")
        precondition(s.voiceNote!.contains("비슷합니다"))
        s.rename("s1", to: "")
        precondition(s.book.people.map(\.name) == ["김민서"] && s.voiceNote == nil)

        // Two equally close stored people, or two speakers for one person.
        s = meeting(runtime, file)
        hear(s, ["s1": voice(1, 0.05, 0), "s2": voice(0.8, 0.6, 0)])
        precondition(s.meeting.recognized == ["s1": "김민서"])
        s.rename("s2", to: "이준호")
        s = meeting(runtime, file)
        hear(s, ["s1": voice(0.95, 0.33, 0)])
        precondition(s.meeting.recognized.isEmpty)

        // Deleting during a meeting does not store the person again.
        s.rename("s1", to: "박지윤")
        s.forgetVoice("박지윤")
        hear(s, ["s1": voice(0.95, 0.33, 0)], event: "final")
        precondition(s.book.people.map(\.name) == ["김민서", "이준호"] && s.meeting.name("s1") == "박지윤")

        // Switched off: no names, nothing stored, and the choice persists.
        s.setVoiceMemory(false)
        s = meeting(runtime, file)
        hear(s, ["s1": voice(1, 0, 0), "s2": voice(0, 0, 1)])
        s.rename("s2", to: "새 사람")
        precondition(s.meeting.recognized.isEmpty && s.book.people.count == 2 && !s.book.enabled)
        s.setVoiceMemory(true)
        precondition(s.meeting.name("s1") == "김민서" && s.book.people.count == 3)

        // A damaged file is preserved until the user deletes everything.
        try Data("broken".utf8).write(to: file)
        s = meeting(runtime, file)
        hear(s, ["s1": voice(1, 0, 0)])
        s.rename("s1", to: "김민서")
        precondition(s.book.damaged && !s.book.enabled)
        precondition(try! Data(contentsOf: file) == Data("broken".utf8))
        s.forgetAllVoices()
        precondition(s.book.enabled && VoiceBook(file: file).people.isEmpty && !VoiceBook(file: file).damaged)
        print("Voice memory: storing, matching, corrections, deletion, opt-out and damaged file OK")
    }

    /// The sound outlives the engine, and the user can skip the final pass.
    @MainActor static func recordingAndEarlyFinish(_ runtime: Runtime, _ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let row = Speech(start: 0, end: 900, speaker: "s1", text: "네.", pending: true)
        func sound() -> Recording {
            let kept = Recording()!
            kept.append(Data(count: 16000 * 4))
            return kept
        }
        let s = Session(runtime)
        s.phase = .live
        s.keep(sound())
        s.receive(Report(event: "transcript", rows: [row], through: 900))
        precondition(!s.hasRecording)
        s.stop()
        s.elapsed = 1000
        s.receive(Report(event: "progress", through: 500))
        precondition(s.progress == 0.5 && s.hasRecording)
        s.finishNow()
        precondition(s.phase == .finished && s.meeting.rows.count == 1 && !s.meeting.rows[0].pending)
        let file = folder.appendingPathComponent("a.m4a")
        s.exportRecording(to: file)
        precondition(s.exporting)
        let deadline = Date().addingTimeInterval(10)
        while s.exporting && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        precondition(s.recordingSaved && s.error.isEmpty && FileManager.default.fileExists(atPath: file.path))
        s.saved = true
        s.reset()
        precondition(s.recording == nil && !s.recordingSaved && s.progress == 0)
        // No text at all: an engine error must not throw the sound away.
        s.phase = .live
        s.keep(sound())
        s.receive(Report(event: "error", message: "오류"))
        precondition(s.phase == .finished && s.hasRecording && s.error == "오류")

        // Better vectors of a known voice wait in memory until the meeting ends.
        let store = folder.appendingPathComponent("voices.json")
        let m = meeting(runtime, store)
        hear(m, ["s1": voice(1, 0, 0)])
        m.rename("s1", to: "민서")
        let first = try Data(contentsOf: store)
        hear(m, ["s1": voice(1, 0.2, 0)])
        precondition(try! Data(contentsOf: store) == first)
        hear(m, ["s1": voice(1, 0.3, 0)], event: "final")
        precondition(VoiceBook(file: store).people == m.book.people && (try! Data(contentsOf: store)) != first)
        print("Recording export, early finish, sound after an engine error and fewer voice writes OK")
    }

    @MainActor static func wait(_ what: String, _ done: () -> Bool) {
        let deadline = Date().addingTimeInterval(10)
        while !done() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        precondition(done(), what)
    }

    /// Meetings are kept encrypted, listed by start time and opened again.
    @MainActor static func meetingLibrary(_ runtime: Runtime, _ folder: URL) throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        var refused = true
        let library = Library(folder: folder) { _ in
            if refused { throw Library.Failure.keyRefused }
            return key
        }
        func files() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
        let began = Date(timeIntervalSince1970: 1_798_607_520)
        precondition(Record.title(began).range(of: #"^\d{4}년 \d+월 \d+일 \d{2}시 \d{2}분$"#, options: .regularExpression) != nil)

        // The key is refused at first. Nothing is written and nothing is lost.
        let s = Session(runtime, library: library)
        s.phase = .live
        let sound = Recording()!
        let tone = (0..<48000).map { Float(0.3 * sin(Double($0) * 0.1)) }
        sound.append(tone.withUnsafeBytes { Data($0) })
        s.keep(sound, since: began)
        s.elapsed = 3000
        let row = Speech(start: 0, end: 900, speaker: "s1", text: "비밀 안건입니다.", pending: true)
        s.receive(Report(event: "transcript", rows: [row], through: 900))
        wait("refused") { s.keeping == .failed }
        precondition(files().isEmpty && !s.error.isEmpty)
        refused = false
        s.stop()
        wait("live text kept") { s.keeping == .saved }
        precondition(files().count == 1 && library.count == 1)
        s.receive(Report(event: "finishing"))
        s.rename("s1", to: "김민서")
        let other = Speech(start: 1000, end: 2000, speaker: "s2", text: "좋습니다.")
        s.receive(Report(event: "final", rows: [row, other], through: 3000))
        wait("sound kept") { s.keeping == .saved && !s.keepingAudio }
        precondition(files().count == 2 && s.kept == 1 && s.mayQuit())

        // Neither names, words nor an audio container can be read from the files.
        for name in files() {
            let url = folder.appendingPathComponent(name)
            let raw = try Data(contentsOf: url)
            for text in ["비밀", "김민서", "speaker", "ftyp", "mdat"] { precondition(raw.range(of: Data(text.utf8)) == nil) }
            let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            precondition(mode == 0o600)
        }

        // A second, later meeting comes first in the list.
        try library.save(Record(id: UUID(), started: began.addingTimeInterval(3600), length: 5000, meeting: .sample))
        s.reset()
        s.phase = .idle
        s.showLibrary()
        wait("listed") { !s.listing }
        precondition(s.entries.count == 2 && s.entries[0].record?.length == 5000 && !s.entries[0].hasAudio)
        let entry = s.entries[1]
        precondition(entry.hasAudio && entry.record?.meeting.rows.contains { $0.pending } == false)
        s.open(entry)
        precondition(s.phase == .finished && s.opened && s.title == Record.title(began) && s.hasRecording)
        precondition(s.meeting.plainText.contains("김민서  비밀 안건입니다."))
        // Export gives back a readable file.
        let copy = folder.appendingPathComponent("copy.m4a")
        s.exportRecording(to: copy)
        wait("exported") { !s.exporting }
        precondition(abs(try! AVAudioPlayer(contentsOf: copy).duration - 3) < 0.2)
        try FileManager.default.removeItem(at: copy)
        // Changes to a kept meeting are kept as well, and other names stay.
        s.correct(1, to: "s2", text: "아주 좋습니다.")
        s.rename("s2", to: "이준호")
        wait("edited") { s.keeping == .saved }
        s.closeOpened()
        wait("listed again") { !s.listing }
        precondition(s.entries.count == 2 && s.entries[1].record?.meeting.plainText.contains("이준호  아주 좋습니다.") == true)
        precondition(s.entries[1].record?.meeting.name("s1") == "김민서")

        // Swapped or damaged files and a different key are noticed, never shown wrongly.
        let id = entry.id
        let audio = folder.appendingPathComponent("\(id.uuidString).audio")
        let text = folder.appendingPathComponent("\(id.uuidString).meeting")
        let good = try Data(contentsOf: text)
        try Data(contentsOf: audio).write(to: text)
        precondition(try! library.list().filter { $0.record == nil }.count == 1)
        try good.write(to: text)
        precondition(try! Library(folder: folder) { _ in SymmetricKey(size: .bits256) }.list().allSatisfy { $0.record == nil })
        precondition(try! library.list().allSatisfy { $0.record != nil })

        s.delete(s.entries[1])
        wait("deleted") { !s.listing && s.entries.count == 1 }
        precondition(files().count == 1)
        s.closeLibrary()

        // An automatic name can be cleared in a kept meeting, and stays cleared.
        var named = Meeting(rows: [other])
        named.recognized = ["s2": "김민서"]
        let auto = UUID()
        try library.save(Record(id: auto, started: began.addingTimeInterval(7200), length: 3000, meeting: named))
        s.phase = .idle
        s.showLibrary()
        wait("listed with automatic name") { !s.listing }
        s.open(s.entries[0])
        precondition(s.meeting.name("s2") == "김민서")
        s.rename("s2", to: "")
        precondition(s.meeting.name("s2") == "화자 2")
        wait("cleared") { s.keeping == .saved }
        s.closeOpened()
        wait("listed after clearing") { !s.listing }
        precondition(s.entries[0].record?.meeting.name("s2") == "화자 2")
        s.delete(s.entries[0])
        wait("automatic deleted") { !s.listing && s.entries.count == 1 }
        s.closeLibrary()

        // If the library fails, both the text and the sound need an export.
        for (text, audio) in [(false, false), (true, false), (false, true), (true, true)] {
            let f = Session(runtime, library: Library(folder: folder) { _ in throw Library.Failure.keyRefused })
            f.phase = .live
            f.keep(sound, since: began)
            f.receive(Report(event: "final", rows: [other], through: 3000))
            wait("not kept") { f.keeping == .failed && !f.keepingAudio }
            f.saved = text
            f.recordingSaved = audio
            precondition(f.hasEdits == !(text && audio))
        }

        // A microphone test is never kept.
        s.phase = .live
        s.trial = true
        s.keep(sound, since: began)
        s.receive(Report(event: "final", rows: [other], through: 3000))
        library.queue.sync {}
        precondition(files().count == 1 && s.keeping == .none)
        print("Encrypted meetings: refused key, keeping, list, playback copy, edits, tampering and deletion OK")
    }

    /// Voices are encrypted as well. Older readable files are converted once.
    static func sealedVoices(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("voices.json")
        let key = SymmetricKey(size: .bits256)
        var plain = VoiceBook(file: file)
        plain.remember("김민서", key: "a", voice: voice(1, 0, 0))
        precondition(try! Data(contentsOf: file).range(of: Data("김민서".utf8)) != nil)
        // A refused key leaves the readable file and its voices usable.
        let waiting = VoiceBook(file: file) { _ in throw Library.Failure.keyRefused }
        precondition(waiting.people.count == 1 && waiting.saveFailed)
        var book = VoiceBook(file: file) { _ in key }
        precondition(book.people == plain.people && !book.saveFailed)
        let sealed = try Data(contentsOf: file)
        for text in ["김민서", "people", "vector"] { precondition(sealed.range(of: Data(text.utf8)) == nil) }
        book.remember("이준호", key: "b", voice: voice(0, 1, 0))
        precondition(VoiceBook(file: file) { _ in key }.people.count == 2)
        // Refused later: nothing is shown, changed or deleted until the key is back.
        var locked = VoiceBook(file: file) { _ in throw Library.Failure.keyRefused }
        let before = try Data(contentsOf: file)
        locked.remember("박지윤", key: "c", voice: voice(0, 0, 1))
        locked.setEnabled(false)
        locked.removeAll()
        precondition(locked.locked && !locked.enabled && locked.people.isEmpty && (try! Data(contentsOf: file)) == before)
        precondition(VoiceBook(file: file) { _ in SymmetricKey(size: .bits256) }.damaged)
        precondition(VoiceBook(file: file) { _ in nil }.damaged)
        var early = VoiceBook.waiting
        early.remember("박지윤", key: "c", voice: voice(0, 0, 1))
        precondition(early.people.isEmpty && !early.enabled)
        print("Encrypted voices: conversion, refused, missing and wrong key OK")
    }

    @MainActor static func main() throws {
        Language.korean = true
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let runtime = Runtime(home: scratch)
        let session = Session(runtime)
        precondition(session.phase == .setup && !session.installed)
        session.showExample()
        precondition(session.meeting.rows.count == 7 && session.phase == .example)
        session.rename("s1", to: "오세진")
        precondition(session.meeting.plainText.components(separatedBy: "오세진").count == 4)
        session.correct(0, to: "s2", text: "화자와 문장 수정")
        precondition(session.meeting.rows[0].speaker == "s2")
        precondition(session.meeting.rows[3].speaker == "s1")
        precondition(session.meeting.plainText.hasPrefix("[00:00:01] 이준호  화자와 문장 수정\n"))
        session.correct(0, to: "s3", text: "\t  \n")
        precondition(session.meeting.rows[0].speaker == "s2")
        session.reset()
        precondition(session.phase == .setup && session.meeting.rows.isEmpty && session.meeting.names.isEmpty)
        session.phase = .live
        var words = [Speech(start: 200, end: 750, speaker: "s1", text: "지난", pending: true)]
        session.receive(Report(event: "transcript", rows: words, through: 3000))
        session.rename("s1", to: "이해인")
        session.correct(0, to: "s2", text: "실시간 수정 방지")
        precondition(session.meeting.rows[0].text == "지난")
        words[0].text = "지난 주는 어땠어요?"
        words[0].pending = false
        session.receive(Report(event: "transcript", rows: words, through: 6000))
        precondition(session.meeting.name("s1") == "이해인")
        session.stop()
        precondition(session.phase == .finishing)
        session.receive(Report(event: "final", rows: words, through: 6400))
        precondition(session.phase == .finished && session.elapsed == 6400)
        precondition(session.meeting.plainText == "[00:00:00] 이해인  지난 주는 어땠어요?\n")
        session.saved = true
        session.reset()
        session.phase = .live
        session.receive(Report(event: "transcript", rows: words, through: 3000))
        session.receive(Report(event: "error", message: "처리 오류"))
        precondition(session.meeting.rows == words && session.phase == .finished && session.error == "처리 오류")
        session.trial = true
        session.reset()
        precondition(session.phase == .setup && session.meeting.rows.isEmpty && session.trial == false)
        try recordingAndEarlyFinish(runtime, scratch.appendingPathComponent("sound"))
        try sealedVoices(scratch.appendingPathComponent("sealed"))
        try meetingLibrary(runtime, scratch.appendingPathComponent("library"))
        try voiceMemory(runtime, scratch.appendingPathComponent("voices.json"))
        print("First run, preview, global names, single-row edits, reset and failure recovery OK")
    }
}
