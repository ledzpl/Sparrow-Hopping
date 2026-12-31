import AppKit
import CryptoKit
import SwiftUI

// A real backing scale renders native text and symbols sharply even without a
// Retina display. Enlarging the destination bitmap alone scales a 1x raster.
private final class SnapshotWindow: MeetingWindow {
    static let scale = ProcessInfo.processInfo.environment["SPARROW_SNAPSHOT_SCALE"] == "2" ? 2 : 1
    override var backingScaleFactor: CGFloat { CGFloat(Self.scale) }
}

@main enum Render {
    @MainActor static func snapshot<T: View>(_ root: T, _ name: String, _ size: NSSize,
                                            dark: Bool = false, contrast: Bool = false, folded: Bool = false,
                                            search: String? = nil, watched: Bool = false) throws {
        let name = Language.korean ? name : name + "-en"
        let requested = CommandLine.arguments.dropFirst()
        guard requested.isEmpty || requested.contains(name) else { return }
        let folder = URL(fileURLWithPath: ".build", isDirectory: true)
        let style: NSAppearance.Name = contrast ? (dark ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua)
                                               : (dark ? .darkAqua : .aqua)
        let view: NSView
        // Rendering in the real window picks up the system titlebar, insets,
        // keyboard focus and the direction of shadows in the live application.
        let window = (root as? MainView).map { SnapshotWindow(session: $0.session, size: size) }
        if let window {
            window.appearance = NSAppearance(named: style)
            window.presence.watched = watched
            if contrast, let main = root as? MainView {
                // A window appearance alone does not simulate the system-wide
                // accessibility preferences read by the SwiftUI environment.
                let host = NSHostingView(rootView: main
                    .environment(\._colorSchemeContrast, .increased)
                    .environment(\._accessibilityDifferentiateWithoutColor, true)
                    .environment(\._accessibilityReduceTransparency, true)
                    .environment(\._accessibilityReduceMotion, true))
                host.safeAreaRegions = []
                host.sizingOptions = [.minSize]
                window.contentView = host
            }
            view = window.contentView!.superview!
        } else {
            view = NSHostingView(rootView: root.frame(width: size.width, height: size.height))
            view.frame = NSRect(origin: .zero, size: size)
            view.appearance = NSAppearance(named: style)
        }
        defer {
            window?.makeFirstResponder(nil)
            window?.contentView = nil
            window?.close()
        }
        func settle() {
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.14))
        }
        settle()
        if folded {
            NotificationCenter.default.post(name: AppMenu.toggleSpeakers, object: nil)
            for _ in 0..<3 { settle() }
        }
        if let search {
            NotificationCenter.default.post(name: AppMenu.find, object: AppMenu.Find.show)
            let limit = Date(timeIntervalSinceNow: 5)
            repeat { settle() } while !(window?.firstResponder is NSTextView) && Date() < limit
            guard let editor = window?.firstResponder as? NSTextView else { fatalError("Could not focus search in \(name)") }
            editor.insertText(search, replacementRange: NSRange(location: NSNotFound, length: 0))
            settle()
            settle()
        }
        let scale = window == nil ? 1 : SnapshotWindow.scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        image.size = size
        view.cacheDisplay(in: view.bounds, to: image)
        let data = image.representation(using: .png, properties: [:])!
        try data.write(to: folder.appendingPathComponent("\(name).png"))
        print("Rendered: \(name) \(image.pixelsWide)x\(image.pixelsHigh)")
    }

    @MainActor static func main() throws {
        Sky.fixedHour = 11
        let listPreference = UserDefaults.standard.object(forKey: LibraryView.listKey)
        defer { UserDefaults.standard.set(listPreference, forKey: LibraryView.listKey) }
        UserDefaults.standard.set(false, forKey: LibraryView.listKey)
        for korean in [true, false] {
            Language.korean = korean
            try screens()
        }
    }

    @MainActor static func screens() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let standard = WindowLayout.initial
        let split = WindowLayout.minimum
        let minimum = NSSize(width: 900, height: 650)
        let runtime = Runtime(home: URL(fileURLWithPath: "Sparrow Hopping.app/Contents/Resources"))
        let mic = InputDevice(device: 1, id: "built-in", name: L("MacBook Pro 마이크", "MacBook Pro Microphone"),
                              bluetooth: false, volume: 0.8)
        let session = Session(runtime, readInputs: { (mic, [mic]) })
        let chosen = UserDefaults.standard.object(forKey: SpeechLanguage.key)
        defer { UserDefaults.standard.set(chosen, forKey: SpeechLanguage.key) }
        session.language = L("ko", "en")
        session.phase = .setup
        try snapshot(MainView(session: session), "setup", standard)
        try snapshot(MainView(session: session), "setup-split", split)
        try snapshot(MainView(session: session), "setup-dark", standard, dark: true)
        try snapshot(KeySheet(session: session, mode: .backup), "backup", NSSize(width: 440, height: 340))
        try snapshot(KeySheet(session: session, mode: .restore), "restore", NSSize(width: 440, height: 300), dark: true)
        session.verified = true
        try snapshot(MainView(session: session), "checked", minimum)
        session.verified = false
        session.error = L("Cohere 음성 인식 파일이 없거나 불완전합니다. Sparrow Hopping ZIP을 다시 풀어 주세요.",
                          "The Cohere speech recognition file is missing or incomplete. Unzip Sparrow Hopping again.")
        try snapshot(MainView(session: session), "setup-error", minimum)
        session.error = ""
        session.meeting = .sample
        session.elapsed = 33200
        session.through = 33200
        session.phase = .finished
        try snapshot(MainView(session: session), "search", standard, search: L("입구", "entrance"))
        try snapshot(MainView(session: session), "search-split", split, dark: true, search: L("입구", "entrance"))
        try snapshot(MainView(session: session), "search-contrast", standard, contrast: true, search: L("민서", "Minseo"))
        // A dedicated, ephemeral preferences domain prevents changing the app's setting.
        let suite = "Render-" + UUID().uuidString
        let store = UserDefaults(suiteName: suite)!
        store.set(ReadingSize.extraLarge.rawValue, forKey: ReadingSize.key)
        try snapshot(MainView(session: session).defaultAppStorage(store), "large-text", standard)
        try snapshot(MainView(session: session).defaultAppStorage(store), "large-split", split)
        store.removePersistentDomain(forName: suite)
        try snapshot(Editor(session: session, choice: EditorChoice(uid: "s1")), "rename", NSSize(width: 460, height: 300))
        try snapshot(Editor(session: session, choice: EditorChoice(uid: "s2", index: 1, speech: session.meeting.rows[1])), "edit", NSSize(width: 460, height: 386))
        session.phase = .live
        session.micName = mic.name
        session.clock.meter = (1...34).map { abs(sin(Double($0) * 0.75)) * 0.6 }
        session.meeting.rows[6].pending = true
        try snapshot(MainView(session: session), "live", standard)
        try snapshot(MainView(session: session), "live-dark", standard, dark: true)
        try snapshot(MainView(session: session), "live-split", split)
        try snapshot(MainView(session: session), "live-dark-split", split, dark: true)
        try snapshot(MainView(session: session), "live-mid", NSSize(width: 790, height: 650))
        try snapshot(MainView(session: session), "live-contrast", split, dark: true, contrast: true)
        session.notice = L("기존 마이크가 분리되어 시스템 마이크로 녹음하고 있습니다.",
                           "The selected mic was unplugged. Recording continues with the system microphone.")
        try snapshot(MainView(session: session), "live-warning", split)
        session.notice = ""
        // Closing an unsaved meeting would wait for an answer.
        session.saved = true
        session.reset()
        session.phase = .idle
        session.phase = .loading
        session.status = L("마이크 접근을 확인하고 있습니다.", "Checking microphone access.")
        try snapshot(MainView(session: session), "preparing", split)
        session.phase = .live
        session.liveText = .preparing
        session.micName = mic.name
        try snapshot(MainView(session: session), "early", split)
        session.liveText = .stopped
        session.notice = L("메모리가 부족합니다. 사용하지 않는 앱을 닫고 다시 시도해 주세요. 녹음은 계속되며 회의가 끝나면 전체를 분석합니다.",
                           "Not enough memory. Close apps you are not using and try again. Recording continues, and everything is analyzed after the meeting.")
        try snapshot(MainView(session: session), "textless", split)
        session.liveText = .running
        session.notice = ""
        try snapshot(MainView(session: session), "listening", split)
        session.clock.meter = (1...34).map { abs(sin(Double($0) * 0.75)) * 0.7 }
        session.elapsed = 2640
        try snapshot(MainView(session: session), "listening-active", standard, watched: true)
        try snapshot(MainView(session: session), "listening-active-split", split, dark: true, watched: true)
        session.clock.meter = Clock.silence
        session.elapsed = 0
        session.meeting.rows = [Speech(start: 1050, end: 2800, speaker: "unknown", text: L("잘 들리시나요?", "Can you hear me?"))]
        try snapshot(MainView(session: session), "unidentified", split)
        session.meeting = Meeting()
        session.phase = .finished
        try snapshot(MainView(session: session), "silent", split)
        session.reset()
        session.phase = .idle
        try snapshot(MainView(session: session), "idle", standard)
        try snapshot(MainView(session: session), "idle-split", split)
        try snapshot(MainView(session: session), "idle-tall", NSSize(width: 600, height: 980))
        try snapshot(MainView(session: session), "idle-wide", NSSize(width: 1440, height: 900))
        try snapshot(MainView(session: session), "idle-dark", standard, dark: true)
        try snapshot(MainView(session: session), "idle-contrast", standard, contrast: true)
        try snapshot(MainView(session: session), "idle-dark-split", split, dark: true)
        try snapshot(MainView(session: session), "idle-letterbox", NSSize(width: 1440, height: 540))
        try snapshot(MainView(session: session), "idle-mid", NSSize(width: 790, height: 630))
        try snapshot(MainView(session: session), "idle-stacked", NSSize(width: 909, height: 635))
        try snapshot(MainView(session: session), "idle-inline", NSSize(width: 910, height: 540))
        let absent = Session(runtime, readInputs: { (nil, []) })
        absent.phase = .idle
        try snapshot(MainView(session: absent), "idle-absent", split)
        let earbuds = InputDevice(device: 2, id: "bluetooth", name: L("김민서의 AirPods Pro 마이크", "Minseo’s AirPods Pro Microphone"),
                                  bluetooth: true, volume: 0.8)
        let wireless = Session(runtime, readInputs: { (earbuds, [earbuds]) })
        wireless.phase = .idle
        try snapshot(MainView(session: wireless), "idle-wireless", split)
        try snapshot(MainView(session: wireless), "idle-wireless-mid", NSSize(width: 796, height: 650))
        session.error = L("입력 장치가 변경되어 녹음을 멈췄습니다.", "Recording stopped because the input device changed.")
        session.permissionMissing = true
        try snapshot(MainView(session: session), "idle-error", minimum)
        try snapshot(MainView(session: session), "error-split", split)
        try snapshot(MainView(session: session), "error-dark-split", split, dark: true)
        session.error = ""
        session.permissionMissing = false
        try snapshot(AppMark(size: 256), "mark", NSSize(width: 300, height: 300))
        try snapshot(HStack(spacing: 24) {
            Sparrow(color: .speaker("s1"), size: 200)
            Sparrow(color: .speaker("s2"), size: 200, singing: true)
            Sparrow(color: .speaker("s5"), size: 200, happy: true, facingLeft: true)
        }.padding(24).background(Color.raised), "poses", NSSize(width: 720, height: 260))
        var book = VoiceBook()
        book.setEnabled(true)
        for (i, name) in ["s1", "s2", "s3"].map({ Meeting.sample.name($0) }).enumerated() {
            book.remember(name, key: name, voice: Voice(vector: (0..<3).map { $0 == i ? 1 : 0 }, ms: 9000))
        }
        let known = Session(runtime, book: book, readInputs: { (mic, [mic]) })
        known.phase = .setup
        try snapshot(MainView(session: known), "setup-voices", minimum)
        try snapshot(VoiceList(session: known), "voices", NSSize(width: 460, height: 460))
        known.phase = .idle
        try snapshot(MainView(session: known), "idle-voices", standard)
        for (i, name) in [L("강나래", "Avery"), L("서지훈", "David")].enumerated() {
            book.remember(name, key: name, voice: Voice(vector: [0.2, Float(i), 0.5], ms: 9000))
        }
        let five = Session(runtime, book: book, readInputs: { (mic, [mic]) })
        five.phase = .idle
        try snapshot(MainView(session: five), "known-split", split)
        try snapshot(MainView(session: five), "known-tall", NSSize(width: 600, height: 900))
        known.phase = .live
        known.elapsed = 22000
        known.receive(Report(event: "transcript", rows: Array(Meeting.sample.rows.prefix(4)), through: 22000, voices: [
            "s1": Voice(vector: [1, 0, 0], ms: 9000), "s2": Voice(vector: [0, 1, 0], ms: 5000)]))
        try snapshot(MainView(session: known), "recognized", standard)
        // Many people, long names, a long meeting and repeated turns.
        let crowd = Session(runtime, readInputs: { (mic, [mic]) })
        crowd.phase = .finished
        crowd.elapsed = 3_600_000
        crowd.through = crowd.elapsed
        crowd.meeting.rows = (0..<600).map { i in
            Speech(start: i * 6000, end: i * 6000 + 5200, speaker: "s\((i / 2 * 7) % 12 + 1)",
                   text: "안건이 많아서 순서대로 짧게 이야기하고, 결정한 내용은 바로 적어 두면 좋겠습니다. 다음 순서로 넘어갈게요.")
        }
        crowd.rename("s1", to: "브랜드마케팅팀 김수한무거북이와두루미")
        try snapshot(MainView(session: crowd), "crowd", minimum)
        try snapshot(MainView(session: crowd), "crowd-split", split)
        try snapshot(MainView(session: crowd), "crowd-folded", split, folded: true)
        try snapshot(MainView(session: crowd), "crowd-search", split, search: "00:59:42")
        try snapshot(Editor(session: known, choice: EditorChoice(uid: "s3")), "remember", NSSize(width: 460, height: 400))
        session.meeting = .sample
        session.elapsed = 33200
        session.through = 33200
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
        let archive = Session(runtime, library: library, readInputs: { (mic, [mic]) })
        func settle() { while archive.listing || archive.keeping == .saving { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) } }
        archive.phase = .idle
        archive.showLibrary()
        settle()
        try snapshot(MainView(session: archive), "library-empty", minimum)
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 14, minute: 12))!
        // Short, independent examples make previews and filter results unambiguous.
        let meetings: [Meeting] = [
            .sample,
            Meeting(rows: [
                Speech(start: 500, end: 7100, speaker: "s2", text: L("토요일 아침에 숲길 입구에서 만나서 같이 올라가요.", "Let’s meet at the trail entrance on Saturday morning.")),
                Speech(start: 7900, end: 11100, speaker: "s4", text: L("아홉 시쯤이면 좋겠어요.", "Around nine would be good.")),
                Speech(start: 12400, end: 18000, speaker: "s2", text: L("좋아요. 제가 따뜻한 차를 가져갈게요.", "Great. I’ll bring some hot tea."))
            ], names: ["s2": L("이준호", "Junho"), "s4": L("강나래", "Narae")]),
            Meeting(rows: [
                Speech(start: 900, end: 5200, speaker: "s1", text: L("이번 낭독회에서는 어떤 시를 읽을까요?", "Which poem should we read at our next gathering?")),
                Speech(start: 6300, end: 11600, speaker: "s3", text: L("겨울 이야기를 담은 시를 찾아봤어요.", "I found a few poems about winter.")),
                Speech(start: 11900, end: 14500, speaker: "s5", text: L("한 편만 읽어 주실래요?", "Could you read us one?")),
                Speech(start: 15100, end: 19800, speaker: "s3", text: L("첫눈이라는 시를 읽어 볼게요.", "I’ll read one called First Snow."))
            ], names: ["s1": L("김민서", "Minseo"), "s3": L("박지윤", "Jiyoon"), "s5": L("최하은", "Haeun")]),
            Meeting(rows: [
                Speech(start: 1800, end: 6300, speaker: "s4", text: L("두 번째 소식지에 실을 사진을 같이 골라 봐요.", "Let’s choose photos for our second newsletter.")),
                Speech(start: 6500, end: 15200, speaker: "s1", text: L("지난번에 찍은 단체 사진을 맨 앞에 넣고 싶어요.", "I’d like to start with the group photo from our last meeting."))
            ], names: ["s4": L("강나래", "Narae"), "s1": L("김민서", "Minseo")])
        ]
        for (i, ago) in [0.0, 1.29, 6.69, 8.05].enumerated() {
            let meeting = meetings[i]
            let id = UUID()
            try library.save(Record(id: id, started: day.addingTimeInterval(-ago * 86400), length: meeting.rows.last!.end + 800, meeting: meeting))
            // Only the presence of an audio attachment affects these pictures.
            // Actual AAC encoding and playback are covered by NativeTests and SessionTests.
            if i != 2 { try library.saveAudio(Data("audio fixture".utf8), id) }
        }
        archive.showLibrary()
        settle()
        try snapshot(MainView(session: archive), "library", standard)
        try snapshot(MainView(session: archive), "library-narrowest-grid", NSSize(width: 790, height: 540))
        try snapshot(MainView(session: archive), "library-gallery-contrast", standard, contrast: true)
        UserDefaults.standard.set(true, forKey: LibraryView.listKey)
        try snapshot(MainView(session: archive), "library-list", standard)
        UserDefaults.standard.set(false, forKey: LibraryView.listKey)
        try snapshot(MainView(session: archive), "library-filtered", standard, search: L("입구", "entrance"))
        try snapshot(MainView(session: archive), "library-not-found", split, search: L("박물관", "museum"))
        try snapshot(MainView(session: archive), "library-dark", standard, dark: true)
        try snapshot(MainView(session: archive), "library-contrast", split, contrast: true)
        try snapshot(MainView(session: archive), "library-split", split)
        try snapshot(MainView(session: archive), "library-dark-split", split, dark: true)
        try Data("damaged".utf8).write(to: folder.appendingPathComponent("\(UUID().uuidString).meeting"))
        try library.savePart(Data("piece".utf8), archive.entries[2].id, 0)  // Not recovered yet.
        archive.showLibrary()
        settle()
        try snapshot(MainView(session: archive), "library-damaged", standard)
        archive.open(archive.entries[0])
        try snapshot(MainView(session: archive), "opened", standard)
        try snapshot(MainView(session: archive), "opened-small", minimum)
        try snapshot(MainView(session: archive), "opened-split", split)
        try snapshot(MainView(session: archive), "opened-dark", standard, dark: true)
        try snapshot(MainView(session: archive), "opened-dark-split", split, dark: true)
        archive.player.seek(13.3)
        try snapshot(MainView(session: archive), "cued", standard)
        try snapshot(MainView(session: archive), "folded", standard, folded: true)
        try snapshot(MainView(session: archive), "folded-search", split, folded: true, search: L("입구", "entrance"))
        try snapshot(PrivacyDetail(), "privacy", NSSize(width: 330, height: 290))
        for dark in [false, true] {
            try snapshot(VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    let row = Speech(start: i * 4000, end: i * 4000 + 3000, speaker: "s\(i + 1)", text: Meeting.sample.rows[i].text,
                                     overlap: i != 1, pending: i != 0)
                    SpeechLine(row: row, number: i + 1, name: Meeting.sample.name(row.speaker), continues: false, marked: false,
                               first: i == 0, last: i == 2)
                }
            }.padding(12).background(Color.canvas), dark ? "signs-dark" : "signs", NSSize(width: 620, height: 260), dark: dark)
        }
        try snapshot(Editor(session: archive, choice: EditorChoice(uid: "s1")), "opened-rename", NSSize(width: 460, height: 300))
    }
}
