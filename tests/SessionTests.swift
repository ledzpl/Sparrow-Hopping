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
        precondition(!s.book.enabled && s.book.people.isEmpty, "Voice memory must be a choice")
        s.setVoiceMemory(true)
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
        hear(s, ["s1": voice(0.66, 0, 0.751)])
        precondition(s.isRecognized("s1") && s.suggestion("s1") == nil)
        s = meeting(runtime, file)
        hear(s, ["s1": voice(0.55, 0, 0.835), "s2": voice(0.2, 0, 0.98)])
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
        precondition(!s.book.enabled && VoiceBook(file: file).people.isEmpty && !VoiceBook(file: file).damaged)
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
        // Cue the silent fixture without touching the audio, then load it
        // once. Clicking a transcript timestamp must override that position.
        s.player.seek(-8)
        precondition(s.player.time == 0)
        s.player.seek(0.4)
        precondition(s.player.time == 0.4 && s.player.length == 0 && !s.player.loading && !s.player.playing)
        s.togglePlayback()
        wait("Loading silent recording") { !s.player.loading }
        s.player.pause()
        precondition(s.player.length > 0.9 && abs(s.player.time - 0.4) < 0.1)
        s.play(from: 120)
        s.player.pause()
        precondition(abs(s.player.time - 0.12) < 0.1)
        s.player.seek(10)
        precondition(s.player.time < s.player.length)
        s.saved = true
        s.reset()
        precondition(s.recording == nil && !s.recordingSaved && s.progress == 0)
        precondition(s.player.time == 0 && s.player.length == 0)
        // No text at all: an engine error must not throw the sound away.
        s.phase = .live
        s.keep(sound())
        s.stop()
        s.receive(Report(event: "error", message: "오류"))
        precondition(s.phase == .finished && s.hasRecording && s.error == "오류")

        // Better vectors of a known voice wait in memory until the meeting ends.
        let store = folder.appendingPathComponent("voices.json")
        let m = meeting(runtime, store)
        m.setVoiceMemory(true)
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

    /// Live numbers are never reused. A finished meeting counts from 1, and nothing else changes.
    @MainActor static func speakerNumbers(_ runtime: Runtime, _ folder: URL) throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let library = Library(folder: folder) { _ in key }
        func rows(_ ids: String...) -> [Speech] {
            ids.enumerated().map { Speech(start: $0.offset * 1000, end: $0.offset * 1000 + 900, speaker: $0.element, text: "네.", pending: true) }
        }
        func names(_ s: Session, _ ids: String...) -> [String] { ids.map(s.meeting.name) }
        func live() -> Session {
            let s = Session(runtime, library: library)
            s.phase = .live
            s.keep(Recording()!, since: Date())
            s.receive(Report(event: "transcript", rows: rows("s3", "s1", "s4"), through: 3000))
            return s
        }
        let s = live()
        precondition(names(s, "s3", "s1", "s4") == ["화자 3", "화자 1", "화자 4"], "Live numbers must not jump")
        s.rename("s4", to: "이준호")
        wait("live text kept") { s.keeping == .saved }
        // On disk it is complete already, in case the app never gets to the end.
        let early = try library.list()[0].record!.meeting
        precondition(early.name("s3") == "화자 1" && early.number("s4") == 3 && !early.rows[0].pending && s.meeting.rows[0].pending)
        s.stop()
        s.receive(Report(event: "final", rows: rows("s3", "s6", "unknown", "s4", "s3", "s5"), through: 6000))
        precondition(names(s, "s3", "s6", "unknown", "s4", "s5") == ["화자 1", "화자 2", "화자 미확인", "이준호", "화자 4"])
        precondition(s.meeting.plainText.hasPrefix("[00:00:00] 화자 1  네.\n[00:00:01] 화자 2  네.\n[00:00:02] 화자 미확인"))
        precondition(s.meeting.rows.map(\.speaker) == ["s3", "s6", "unknown", "s4", "s3", "s5"], "Colors, names and voices belong to the ids")
        // A new person gets the next number, and nobody else a different one.
        s.rename("s7", to: "박지윤", remember: false)
        s.correct(1, to: "s7", text: "네.")
        s.rename("s7", to: "")
        s.rename("s4", to: "")
        precondition(names(s, "s3", "s7", "s4", "s5") == ["화자 1", "화자 5", "화자 3", "화자 4"])
        wait("kept") { s.keeping == .saved }
        precondition(try! library.list()[0].record!.meeting == s.meeting)

        // Without a final pass as well, because the user skips it or it fails.
        let skipped = live(), failed = live()
        skipped.stop()
        skipped.finishNow()
        failed.stop()
        failed.receive(Report(event: "error", message: "오류"))
        for s in [skipped, failed] { precondition(s.phase == .finished && names(s, "s3", "s1", "s4") == ["화자 1", "화자 2", "화자 3"]) }
        print("Speakers of a finished meeting count from 1, live numbers and ids stay OK")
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
        // The sound does not wait for the final pass.
        precondition(files().count == 2 && library.count == 1)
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
        print("Encrypted meetings: refused key, keeping, list, playback copy, edits, tampering and deletion OK")
    }

    /// Voices are encrypted as well. Older readable files are converted once.
    static func sealedVoices(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("voices.json")
        let key = SymmetricKey(size: .bits256)
        var plain = VoiceBook(file: file)
        plain.setEnabled(true)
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

    /// Pieces, recovery, versions, the copy of 0.9 and the key backup.
    @MainActor static func storage(_ folder: URL) throws {
        let files = FileManager.default
        defer { try? files.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256), other = SymmetricKey(size: .bits256)
        let library = Library(folder: folder.appendingPathComponent("a/Meetings")) { _ in key }
        let tone = (0..<Library.partLength).map { Float(0.3 * sin(Double($0) * 0.1)) }.withUnsafeBytes { Data($0) }

        // 95 seconds are recorded, then the app disappears.
        let session = Session(Runtime(home: folder), library: library)
        session.phase = .live
        let recording = Recording()!
        session.keep(recording, since: Date(timeIntervalSince1970: 1_798_607_520))
        for _ in 0..<3 { recording.append(tone); session.keepParts() }
        recording.append(tone.prefix(5 * 16000 * 4))
        session.keepParts()
        library.queue.sync {}
        func names() -> [String] { try! files.contentsOfDirectory(atPath: folder.appendingPathComponent("a/Meetings").path) }
        precondition(names().filter { $0.contains(".part-") }.count == 3 && names().count == 4, "\(names())")
        let id = UUID(uuidString: String(names()[0].prefix(36)))!
        // Recovery that comes late must not take a meeting that is still being recorded.
        precondition(try! library.recover() == 0 && names().count == 4)
        // The app that opens next has recorded nothing itself.
        let next = Library(folder: folder.appendingPathComponent("a/Meetings")) { _ in key }
        // A piece in the middle is damaged. Later sound keeps its place.
        let middle = folder.appendingPathComponent("a/Meetings/\(id.uuidString).part-00001")
        try Data("broken".utf8).write(to: middle)
        precondition(try! Library(folder: folder.appendingPathComponent("a/Meetings")) { _ in other }.recover() == 0)
        precondition(names().count == 4, "Another key must not delete anything")
        precondition(try! next.recover() == 1 && names().count == 2)
        precondition(abs(try! AVAudioPlayer(data: library.audio(id)).duration - 90) < 0.3)
        precondition(try! library.list()[0].record?.length == 90000 && next.recover() == 0)

        // A piece that could not be written is shown, and written with the next one.
        Diagnostics.shared.open(folder.appendingPathComponent("log"))
        var refuse = true
        let shaky = Library(folder: folder.appendingPathComponent("d")) { _ in refuse ? nil : key }
        let failing = Session(Runtime(home: folder), library: shaky), sound = Recording()!
        failing.phase = .live
        failing.keep(sound, since: Date())
        sound.append(tone); failing.keepParts()
        wait("a failed piece is reported") { failing.missingParts == [0] }
        sound.append(tone); failing.keepParts()
        wait("it is tried again") { failing.missingParts == [0, 1] }
        refuse = false
        sound.append(tone); failing.keepParts()
        wait("the piece is written later") { failing.missingParts.isEmpty }
        shaky.queue.sync {}
        precondition(try! files.contentsOfDirectory(atPath: folder.appendingPathComponent("d").path).filter { $0.contains(".part-") }.count == 3)

        // The log tells why, once for each piece, and never where.
        try Data().write(to: folder.appendingPathComponent("file"))
        let blocked = Session(Runtime(home: folder), library: Library(folder: folder.appendingPathComponent("file/e")) { _ in key })
        blocked.phase = .live
        blocked.keep(sound, since: Date())
        blocked.keepParts()
        wait("nowhere to write") { blocked.missingParts == [0, 1, 2] && blocked.keeping == .failed }
        let log = String(decoding: Diagnostics.shared.contents, as: UTF8.self)
        for line in ["piece 0 not kept: keyRefused\n", "piece 1 not kept: keyRefused\n", "meeting not kept: keyRefused\n",
                     "piece 2 not kept: NSCocoaErrorDomain ", "meeting not kept: NSCocoaErrorDomain ", " (NSPOSIXErrorDomain "] {
            precondition(log.contains(line), "\(line) is missing in \(log)")
        }
        precondition(log.components(separatedBy: "piece 0 not kept: keyRefused").count == 2 && !log.contains(folder.lastPathComponent))

        // At launch the screen only changes on the main thread.
        var elsewhere = 0, published = 0
        let watch = failing.$language.dropFirst().sink { _ in published += 1; if !Thread.isMainThread { elsewhere += 1 } }
        failing.loadVoices { failing.prepareLibrary(from: nil, to: folder); return .waiting }
        wait("library is ready") { published > 0 }
        precondition(elsewhere == 0)
        watch.cancel()

        // Files from before versions, and from a later version of the app.
        let old = #"{"id":"\#(id.uuidString)","started":0,"length":5,"meeting":{"rows":[{"start":0,"end":9,"speaker":"s1","text":"네."}],"names":{},"recognized":{}}}"#
        precondition(try! JSONDecoder().decode(Record.self, from: Data(old.utf8)).meeting.rows[0].pending == false)
        var later = try library.list()[0].record!
        later.version = 99
        try library.save(later)
        let entry = try library.list()[0]
        precondition(entry.record == nil && entry.newer)
        later.version = 1
        try library.save(later)

        // Copied once. Originals stay, and deleted meetings do not come back.
        let from = folder.appendingPathComponent("a"), to = folder.appendingPathComponent("b")
        try Data("voices".utf8).write(to: from.appendingPathComponent("voices.json"))
        precondition(try! Migration.copy(from: from, to: to) == 3 && names().count == 2)
        let copy = Library(folder: to.appendingPathComponent("Meetings")) { _ in key }
        precondition(try! copy.list()[0].record?.length == 90000)
        try copy.delete(id)
        precondition(try! Migration.copy(from: from, to: to) == 0 && copy.count == 0)
        precondition(try! Migration.copy(from: folder.appendingPathComponent("missing"), to: folder.appendingPathComponent("c")) == 0)

        // Everything at once, in readable files.
        let out = folder.appendingPathComponent("out")
        try files.createDirectory(at: out, withIntermediateDirectories: true)
        for _ in 0..<2 {
            session.exportAll(to: out)
            wait("all exported") { !session.exporting }
        }
        precondition(try! files.contentsOfDirectory(atPath: out.path).count == 4 && session.error.isEmpty)

        // The key comes back only with its password, and never replaces a working one.
        let backup = try KeyBackup.seal(key, password: "참새 열 마리입니다", rounds: 2000)
        precondition(backup.range(of: key.withUnsafeBytes { Data($0) }) == nil)
        precondition(try! KeyBackup.open(backup, password: "참새 열 마리입니다".decomposedStringWithCanonicalMapping) == key)
        do { _ = try KeyBackup.open(backup, password: "참새 두 마리입니다"); preconditionFailure() } catch KeyBackup.Failure.password {}
        do { _ = try KeyBackup.open(Data("{}".utf8), password: "x"); preconditionFailure() } catch KeyBackup.Failure.format {}
        precondition(Session.mayRestore(other, over: key, in: library) == .inUse)
        precondition(Session.mayRestore(key, over: other, in: library) == .done && Session.mayRestore(key, over: nil, in: library) == .done)
        precondition(Session.mayRestore(other, over: nil, in: library) == .wrongKey)
        let lost = KeyStore(mayCreate: { false }) { $0 ? key : nil }
        do { _ = try lost.key(create: true); preconditionFailure() } catch Library.Failure.keyMissing {}
        precondition(Diagnostics.clean("open /Users/someone/Music/a") == "open ~/Music/a" && Diagnostics.reason(MicError.full) == "full")
        precondition(Diagnostics.engineLines(Data("비밀 발언\nggml_metal: error\nsparrow: OSError at a.py:1\n".utf8)).count == 2)
        print("Crash recovery, later versions, copy of 0.9, export of everything and key backup OK")
    }

    /// The key is gone and nobody made a backup. Deleting what it sealed starts over, in either order.
    static func lostKey(_ folder: URL) throws {
        let files = FileManager.default
        defer { try? files.removeItem(at: folder) }
        for voicesFirst in [true, false] {
            let home = folder.appendingPathComponent("\(voicesFirst)")
            let meetings = home.appendingPathComponent("Meetings"), voices = home.appendingPathComponent("voices.json")
            var keychain: SymmetricKey?
            func store() -> KeyStore {
                KeyStore(mayCreate: { KeyStore.nothingSealed(in: meetings, voices) }) { create in
                    if keychain == nil && create { keychain = SymmetricKey(size: .bits256) }
                    return keychain
                }
            }
            let before = store()
            var book = VoiceBook(file: voices, key: before.key)
            book.setEnabled(true)
            book.remember("김민서", key: "a", voice: voice(1, 0, 0))
            try Library(folder: meetings, key: before.key).save(Record(id: UUID(), started: Date(), length: 1000, meeting: .sample))
            precondition(!book.saveFailed && keychain != nil)

            keychain = nil
            let after = store(), library = Library(folder: meetings, key: after.key)
            book = VoiceBook(file: voices, key: after.key)
            func saves() -> Bool { (try? library.save(Record(id: UUID(), started: Date(), length: 1000, meeting: .sample))) != nil }
            func deleteVoices() {
                book.removeAll()
                precondition(!book.damaged && !book.saveFailed && !files.fileExists(atPath: voices.path))
            }
            func deleteMeetings() throws {
                for entry in try library.list() {
                    precondition(entry.record == nil)
                    try library.delete(entry.id)
                }
            }
            precondition(book.damaged && !saves() && keychain == nil, "A lost key must not be replaced unasked")
            if voicesFirst { deleteVoices() } else { try deleteMeetings() }
            precondition(!saves() && keychain == nil, "The rest could still be restored from a backup")
            if voicesFirst { try deleteMeetings() } else { deleteVoices() }
            precondition(saves() && keychain != nil && (try! library.list()).allSatisfy { $0.record != nil })
            book.setEnabled(true)
            book.remember("이준호", key: "b", voice: voice(0, 1, 0))
            precondition(!book.saveFailed && VoiceBook(file: voices, key: after.key).people.map(\.name) == ["이준호"])
        }
        // A file that cannot be deleted is not reported as gone.
        let home = folder.appendingPathComponent("fixed"), voices = home.appendingPathComponent("voices.json")
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: voices)
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: home.path)
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: home.path) }
        var stuck = VoiceBook(file: voices)
        stuck.removeAll()
        precondition(stuck.damaged && stuck.saveFailed)
        print("Lost key without a backup: never replaced unasked, new meetings and voices after deleting the old ones OK")
    }

    /// A recovery that fails is shown and tried again. Until then the meeting does not look like text only.
    @MainActor static func lateRecovery(_ folder: URL) throws {
        let files = FileManager.default
        defer { try? files.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256), id = UUID()
        let raw = Recording()!
        raw.append((0..<Library.partLength).map { Float(0.3 * sin(Double($0) * 0.1)) }.withUnsafeBytes { Data($0) })
        let piece = raw.raw(at: 0, count: Library.partLength)!
        let before = Library(folder: folder) { _ in key }
        try before.save(Record(id: id, started: Date(), length: 30000, meeting: .sample))
        try before.savePart(piece, id, 0)

        // The app opens again after a crash, and the keychain question is declined.
        var answer = Result<SymmetricKey?, Error>.failure(Library.Failure.keyRefused)
        let library = Library(folder: folder) { _ in try answer.get() }
        let s = Session(Runtime(home: folder), library: library)
        s.phase = .idle
        s.loadVoices { s.prepareLibrary(from: nil, to: folder); return .waiting }
        wait("the failed recovery is shown") { !s.error.isEmpty }
        precondition(s.error.contains("녹음을 아직 복구하지 못했습니다") && s.error.contains("키체인 접근을 허용") && s.recovered.isEmpty)
        func open() {
            s.phase = .idle
            s.showLibrary()
            wait("listed") { !s.listing }
        }
        answer = .success(nil)
        open()
        precondition(s.entries.count == 1 && s.entries[0].waiting && !s.entries[0].hasAudio && s.error.contains("백업한 키를 복원"))
        // With the key, opening the library is enough. The app does not have to start again.
        answer = .success(key)
        open()
        precondition(s.error.isEmpty && !s.recovered.isEmpty && s.entries[0].hasAudio && !s.entries[0].waiting && s.entries[0].record?.meeting == .sample)
        precondition(abs(try! AVAudioPlayer(data: library.audio(id)).duration - 30) < 0.3)
        open()
        precondition(s.recovered.isEmpty && s.error.isEmpty, "Nothing is left to recover")

        // Pieces that cannot be read stay on disk, and the list says so.
        let other = UUID(), part = folder.appendingPathComponent("\(other.uuidString).part-00000")
        try before.save(Record(id: other, started: Date(timeIntervalSinceNow: 60), length: 30000, meeting: .sample))
        try Data("broken".utf8).write(to: part)
        open()
        precondition(s.entries.map(\.waiting) == [true, false] && s.entries[0].record != nil && files.fileExists(atPath: part.path))

        // No room to put the sound together. That is an error as well, not a meeting to skip.
        try before.savePart(piece, other, 0)
        signal(SIGXFSZ, SIG_IGN)
        var normal = rlimit()
        getrlimit(RLIMIT_FSIZE, &normal)
        var full = normal
        full.rlim_cur = 100_000
        setrlimit(RLIMIT_FSIZE, &full)
        let result = Result { try library.recover() }
        setrlimit(RLIMIT_FSIZE, &normal)
        if case .success(let count) = result { preconditionFailure("Recovered \(count) without any space") }
        precondition(try! !library.hasAudio(other) && library.recover() == 1 && library.hasAudio(other))
        print("Failed recovery: shown, tried again with the key, unreadable pieces and a full disk OK")
    }

    /// Quitting during a meeting or right after it keeps the sound and the text up to that moment.
    @MainActor static func quitting(_ folder: URL) throws {
        let files = FileManager.default
        defer { try? files.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let second = (0..<16000).map { Float(0.3 * sin(Double($0) * 0.1)) }.withUnsafeBytes { Data($0) }
        func record(_ seconds: Int, in library: Library) -> Session {
            let s = Session(Runtime(home: folder), library: library), sound = Recording()!
            s.phase = .live
            s.keep(sound, since: Date())
            for _ in 0..<seconds { sound.append(second); s.keepParts() }
            // The second text comes too soon after the first to be saved on its own.
            for text in ["처음", "마지막"] {
                s.receive(Report(event: "transcript", rows: [Speech(start: 0, end: 900, speaker: "s1", text: text)], through: 900))
            }
            return s
        }
        func reopened(_ place: URL, _ seconds: Int) {
            let next = Library(folder: place) { _ in key }
            precondition(try! next.recover() == 1, "Nothing to recover after \(seconds) s")
            let kept = try! next.list()[0].record!, length = try! AVAudioPlayer(data: next.audio(kept.id)).duration
            precondition(kept.length == seconds * 1000 && abs(length - Double(seconds)) < 0.3, "\(kept.length) ms and \(length) s of \(seconds) s")
            precondition(kept.meeting.rows.map(\.text) == ["마지막"])
        }
        for seconds in [12, 59, 60] {
            let place = folder.appendingPathComponent("live-\(seconds)")
            let s = record(seconds, in: Library(folder: place) { _ in key })
            s.finishKeeping()
            s.shutdown()
            reopened(place, seconds)
        }
        // The meeting has ended, and the app is gone before its sound is one file.
        let place = folder.appendingPathComponent("ended")
        func pieces() -> Int { ((try? files.contentsOfDirectory(atPath: place.path)) ?? []).filter { $0.contains(".part-") }.count }
        let library = Library(folder: place) { _ in
            if pieces() == 2 { throw Library.Failure.keyRefused }
            return key
        }
        let s = record(59, in: library)
        s.stop()
        library.queue.sync {}
        precondition(pieces() == 2, "The last \(59 - 30) s must not wait for the whole sound")
        reopened(place, 59)

        // Once the microphone says it has stopped, nothing it heard is still on its way.
        for _ in 0..<50 {
            let sound = Recording()!
            Microphone(recording: sound, onMeter: { _, _, _ in }, onChange: { _, _ in }, onError: { _ in }).stopAndWait()
            precondition(sound.wait(past: 0, timeout: 0).ended)
        }
        print("Quitting during a meeting and right after it: sound and text up to that moment OK")
    }

    /// Real child processes that crash, hang or fail while recording goes on.
    @MainActor static func engineRecovery(_ home: URL) throws {
        guard let resources = ProcessInfo.processInfo.environment["HANJARI_RESOURCES"] else { return print("Skipped engine recovery, no Python") }
        let runtime = Runtime(home: home, resources: URL(fileURLWithPath: "tests/crash"))
        try FileManager.default.createDirectory(at: runtime.python.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: runtime.models, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: runtime.python, withDestinationURL: URL(fileURLWithPath: resources + "/python/bin/python3.13"))
        defer { try? FileManager.default.removeItem(at: home) }
        for name in ["cohere-transcribe-2.0-Q6_K.gguf", "community-1/config.yaml", "community-1/tensors.json",
                     "community-1/segmentation/pytorch_model.bin", "community-1/embedding/pytorch_model.bin",
                     "community-1/plda/plda.npz", "community-1/plda/xvec_transform.npz"] {
            let file = runtime.models.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: file)
        }
        precondition(runtime.installed)
        Session.restartDelay = 0.05
        func plan(_ steps: String) { try! Data(steps.utf8).write(to: runtime.models.appendingPathComponent("plan")) }
        func start() -> (Session, Recording) {
            let s = Session(runtime), recording = Recording()!
            s.phase = .live
            s.keep(recording, since: Date())
            recording.append(Data(count: 9 * 64000))
            s.elapsed = 9000
            s.receive(Report(event: "transcript", rows: [Speech(start: 0, end: 4000, speaker: "s1", text: "하나"),
                                                         Speech(start: 4000, end: 9000, speaker: "s2", text: "둘")], through: 9000))
            s.rename("s1", to: "김민서")
            return (s, recording)
        }
        // The first new engine crashes too. The next one numbers people the other way round.
        plan("crash work")
        var (s, recording) = start()
        s.receive(Report(event: "crashed", message: "중단"))
        precondition(s.phase == .live && s.error.isEmpty && !s.notice.isEmpty && s.meeting.rows.count == 2)
        wait("caught up") { s.meeting.rows.count == 3 }
        recording.append(Data(count: 3 * 64000))
        precondition(s.phase == .live && s.notice.isEmpty && recording.samples == 12 * 16000)
        precondition(s.meeting.rows.map(\.speaker) == ["s1", "s2", "s3"] && s.meeting.name("s1") == "김민서", "\(s.meeting.rows)")
        s.stop()
        wait("final after restart") { s.phase == .finished }
        precondition(s.error.isEmpty && s.through == 12000 && s.meeting.rows.map(\.speaker) == ["s1", "s2", "s3"])

        // It never comes back. The recording goes on and is analyzed at the end.
        plan("crash crash crash work")
        (s, recording) = start()
        s.receive(Report(event: "crashed"))
        wait("given up") { s.notice.contains("회의가 끝나면") }
        precondition(s.phase == .live && recording.append(Data(count: 3 * 64000)))
        s.stop()
        wait("final without live text") { s.phase == .finished }
        precondition(s.error.isEmpty && s.through == 12000 && s.meeting.rows.count == 3)

        // The final pass crashes twice. Text and sound are still there.
        // However long each attempt takes, it is tried again only once.
        plan("crash")
        Session.forgiveAfter = 0
        (s, recording) = start()
        s.stop()
        wait("final failed") { s.phase == .finished }
        precondition(!s.error.isEmpty && s.meeting.rows.count == 2 && s.hasRecording && s.meeting.plainText.contains("김민서"))

        // Recording starts before the engine is ready. What was said until then is transcribed as well.
        Session.forgiveAfter = 600
        func begin() -> (Session, Recording) {
            let s = Session(runtime), recording = Recording()!
            s.phase = .live
            s.keep(recording, since: Date())
            s.startEngine()
            recording.append(Data(count: 9 * 64000))
            s.elapsed = 9000
            return (s, recording)
        }
        plan("late")
        (s, recording) = begin()
        precondition(s.liveText == .preparing)
        wait("text from before the engine was ready") { s.through == 9000 }
        precondition(s.phase == .live && s.liveText == .running && s.meeting.rows.count == 3 && s.meeting.rows[0].start == 0)
        s.stop()
        wait("final after an early start") { s.phase == .finished }
        precondition(s.error.isEmpty && s.through == 9000)

        // The meeting ends even before that. The screen keeps saying what happens.
        (s, recording) = begin()
        s.stop()
        let ending = s.status
        precondition(s.phase == .finishing && s.liveText == .preparing && !ending.isEmpty)
        wait("final of a short meeting") { s.phase == .finished || s.status != ending }
        precondition(s.phase == .finished && s.error.isEmpty && s.through == 9000 && s.meeting.rows.count == 3)

        // It never loads. The reason is shown while recording goes on, and the end brings two more tries.
        plan("error error error error error work")
        (s, recording) = begin()
        wait("given up loading") { s.liveText == .stopped }
        precondition(s.phase == .live && s.error.isEmpty && s.notice.hasPrefix("메모리가 부족합니다. ") && s.notice.contains("회의가 끝나면"))
        precondition(recording.append(Data(count: 3 * 64000)))
        s.stop()
        precondition(s.phase == .finishing && s.notice.isEmpty)
        wait("final after failed loading") { s.phase == .finished }
        precondition(s.error.isEmpty && s.through == 12000 && s.meeting.rows.count == 3)

        // It hangs while loading.
        plan("hang work")
        Session.loadingLimit = 0.5
        (s, recording) = begin()
        Session.loadingLimit = 180
        wait("another engine after one that hangs") { s.through == 9000 }
        precondition(s.phase == .live && s.liveText == .running)
        s.shutdown()

        // An engine that no longer reads cannot hold up the recording or the quit.
        plan("hang")
        let engine = Engine(runtime) { _ in }
        engine.start()
        let long = Recording()!
        engine.feed(long)
        let began = Date()
        for _ in 0..<60 { long.append(Data(count: 64000)) }
        engine.cancel()
        precondition(Date().timeIntervalSince(began) < 1 && long.samples == 60 * 16000)
        precondition(Microphone.gap(from: 10, to: 12.5) == 40000 && Microphone.gap(from: 0, to: 9000) == 960_000 && Microphone.gap(from: 5, to: 4) == 0)
        print("Engine late, crash, repeated crash, failed final pass and hang: recording goes on, names stay OK")
    }

    @MainActor static func main() throws {
        Language.korean = true
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let runtime = Runtime(home: scratch)
        let session = Session(runtime)
        precondition(session.phase == .setup && !session.installed)
        session.meeting = .sample
        session.phase = .finished
        session.rename("s1", to: "오세진")
        precondition(session.meeting.plainText.components(separatedBy: "오세진").count == 4)
        session.correct(0, to: "s2", text: "화자와 문장 수정")
        precondition(session.meeting.rows[0].speaker == "s2")
        precondition(session.meeting.rows[3].speaker == "s1")
        precondition(session.meeting.plainText.hasPrefix("[00:00:01] 이준호  화자와 문장 수정\n"))
        session.correct(0, to: "s3", text: "\t  \n")
        precondition(session.meeting.rows[0].speaker == "s2")
        session.saved = true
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
        // A microphone that stands in is shown until the first one is back, whatever text arrives.
        session.microphoneChanged(to: "내장 마이크", away: true)
        session.receive(Report(event: "transcript", rows: words, through: 6000))
        precondition(session.standIn.contains("내장 마이크") && session.notice.isEmpty && session.micName == "내장 마이크")
        session.microphoneChanged(to: "회의실 마이크", away: false)
        precondition(session.standIn.isEmpty && session.notice.contains("회의실 마이크"))
        session.microphoneChanged(to: "내장 마이크", away: true)
        precondition(session.meeting.name("s1") == "이해인")
        session.stop()
        precondition(session.phase == .finishing && session.standIn.isEmpty)
        session.receive(Report(event: "final", rows: words, through: 6400))
        precondition(session.phase == .finished && session.elapsed == 6400)
        precondition(session.meeting.plainText == "[00:00:00] 이해인  지난 주는 어땠어요?\n")
        session.saved = true
        session.reset()
        session.phase = .live
        session.receive(Report(event: "transcript", rows: words, through: 3000))
        session.receive(Report(event: "error", message: "처리 오류"))
        precondition(session.meeting.rows == words && session.phase == .finished && session.error == "처리 오류")
        session.saved = true
        session.reset()
        precondition(session.phase == .setup && session.meeting.rows.isEmpty)
        signal(SIGPIPE, SIG_IGN)
        try recordingAndEarlyFinish(runtime, scratch.appendingPathComponent("sound"))
        try sealedVoices(scratch.appendingPathComponent("sealed"))
        try storage(scratch.appendingPathComponent("storage"))
        try lostKey(scratch.appendingPathComponent("lost"))
        try lateRecovery(scratch.appendingPathComponent("late"))
        try quitting(scratch.appendingPathComponent("quit"))
        try engineRecovery(scratch.appendingPathComponent("recovery"))
        try speakerNumbers(runtime, scratch.appendingPathComponent("numbers"))
        try meetingLibrary(runtime, scratch.appendingPathComponent("library"))
        try voiceMemory(runtime, scratch.appendingPathComponent("voices.json"))
        print("First run, global names, single-row edits, reset and failure recovery OK")
    }
}
