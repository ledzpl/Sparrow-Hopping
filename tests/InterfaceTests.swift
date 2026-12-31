import AppKit
import Combine
import CryptoKit
import SwiftUI

/// Exercises actual NSWindow, menu, SwiftUI search and focus without putting a
/// window on the screen, accessing the microphone, or opening the user's files.
@main @MainActor enum InterfaceTests {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Language.korean = true
        navigation()
        contrast()
        try window(app)
        print("Passed contrast, transcript navigation, library views, search, window layout and keyboard shortcuts")
    }

    static func contrast() {
        for scheme in [ColorScheme.light, .dark] {
            var env = EnvironmentValues()
            env.colorScheme = scheme
            func luminance(_ c: Color.Resolved) -> Float {
                0.2126 * c.linearRed + 0.7152 * c.linearGreen + 0.0722 * c.linearBlue
            }
            precondition((luminance(Color.canvas.resolve(in: env)) < 0.5) == (scheme == .dark))
            func check(_ ink: Color, _ surface: Color, highlight: Float = 0) {
                let a = ink.resolve(in: env), b = surface.resolve(in: env)
                let backdrop = Color.Resolved(red: b.red + (a.red - b.red) * highlight,
                                              green: b.green + (a.green - b.green) * highlight,
                                              blue: b.blue + (a.blue - b.blue) * highlight)
                let x = luminance(a), y = luminance(backdrop)
                let ratio = (max(x, y) + 0.05) / (min(x, y) + 0.05)
                precondition(ratio >= 4.5, "Low contrast in \(scheme) mode: \(a) against \(backdrop), \(ratio)")
            }
            for color in [Color.ink, .secondaryInk, .leaf, .stopRed, .caution] {
                check(color, .canvas)
                check(color, .panel)
            }
            check(.onPine, .pine)
            check(.white, .recordRed)
            check(.ink, .searchMark)
            for id in 1...16 {
                check(.speaker("s\(id)"), .panel)
                check(.speaker("s\(id)"), .panel, highlight: 0.075)
                check(.speaker("s\(id)"), .canvas, highlight: 0.105)
            }
        }
    }

    static func navigation() {
        var meeting = Meeting.sample
        precondition(Meeting().remark(at: 0, lowerLane: false) == nil)
        precondition(meeting.remark(at: 0, lowerLane: false) == 0)
        precondition(meeting.remark(at: 7000, lowerLane: true) == 1)
        precondition(meeting.remark(at: 21600, lowerLane: false) == 3)
        precondition(meeting.remark(at: 21600, lowerLane: true) == 4)
        precondition(meeting.remark(at: 60000, lowerLane: true) == 6)

        precondition(meeting.matches(for: "  입구\n") == [1, 3, 6])
        precondition(meeting.matches(for: "김민서".decomposedStringWithCanonicalMapping) == [0, 3, 6])
        precondition(meeting.matches(for: "00:00:16") == [3])
        var find = TranscriptFind()
        find.update("입구", in: meeting, keepPosition: false)
        find.step(back: true)
        precondition(find.current == 6)
        find.step(back: false)
        precondition(find.current == 1)
        find.step(back: false)
        meeting.rows[1].text = "안내는 제가 할게요."
        find.update("입구", in: meeting, keepPosition: true)
        precondition(find.current == 3 && find.position == 0)
        find.update("   ", in: meeting, keepPosition: false)
        find.step(back: false)
        precondition(find.current == nil && find.position == 0)
        let text = "☕️ Café, CAFE, 카페"
        let result = highlighted(text, matching: "cafe")
        precondition(String(result.characters) == text)
        precondition(result.runs.filter { $0.backgroundColor != nil }.count == 2)

        let trail = Meeting(rows: [Speech(start: 0, end: 2_000, speaker: "s1", text: "토요일 아침에 숲길 입구에서 만나요.")])
        precondition(trail.excerpt(for: ["입구"]).hasPrefix("토요일"))
        let snippet = meeting.excerpt(for: ["붙여"])
        precondition(snippet.hasPrefix("…") && snippet.contains("붙여"))
        precondition(meeting.excerpt(for: ["00:00:16"]).hasPrefix("00:00:16"))
        let record = Record(id: UUID(), started: Date(), length: 33200, meeting: meeting)
        let entry = Library.Entry(id: record.id, record: record, hasAudio: false)
        precondition(entry.contains(["김민서", "00:16", "안내"]))
        precondition(entry.contains([record.title]))
        precondition(!entry.contains(["김민서", "없는말"]))
        let damaged = Library.Entry(id: UUID(), record: nil, hasAudio: false)
        precondition(damaged.contains([]) && !damaged.contains(["입구"]))
    }

    static func settle(line: UInt = #line, until ready: () -> Bool = { true }) {
        let limit = Date(timeIntervalSinceNow: 4)
        repeat { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08)) } while !ready() && Date() < limit
        precondition(ready(), "Window or search did not finish updating at line \(line)")
    }

    static func window(_ app: NSApplication) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let key = SymmetricKey(size: .bits256)
        let library = Library(folder: root) { _ in key }
        let now = Date()
        for day in 0..<16 {
            try library.save(Record(id: UUID(), started: now.addingTimeInterval(-86400 * Double(day)),
                                    length: 33200, meeting: .sample))
        }
        let listPreference = UserDefaults.standard.object(forKey: LibraryView.listKey)
        defer { UserDefaults.standard.set(listPreference, forKey: LibraryView.listKey) }
        UserDefaults.standard.set(false, forKey: LibraryView.listKey)
        let home = ProcessInfo.processInfo.environment["HANJARI_RESOURCES"] ?? "Sparrow Hopping.app/Contents/Resources"
        let session = Session(Runtime(home: URL(fileURLWithPath: home)), library: library, readInputs: { (nil, []) })
        session.phase = .idle
        let commands = AppMenu(session: session)
        app.mainMenu = commands.menu
        let window = MeetingWindow(session: session)
        defer { session.shutdown() }
        settle()
        precondition(window.contentView?.frame.size == WindowLayout.initial)
        precondition(window.minSize == WindowLayout.minimum, "Minimum was \(window.minSize) with content \(window.contentMinSize)")
        window.setFrame(NSRect(origin: .zero, size: WindowLayout.minimum), display: true)
        settle()
        precondition(window.contentView?.frame.size == WindowLayout.minimum)
        func scrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.compactMap(scrollView).max { $0.contentSize.height < $1.contentSize.height }
        }
        let welcome = scrollView(in: window.contentView!)!
        precondition(welcome.documentView!.frame.height <= welcome.contentSize.height + 1,
                     "The microphone warning and controls must fit in Split View")

        func press(_ key: String, _ code: UInt16, shift: Bool = false) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift, .command] : .command,
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, characters: key, charactersIgnoringModifiers: key,
                                         isARepeat: false, keyCode: code)!
            precondition(window.performKeyEquivalent(with: event) || commands.menu.performKeyEquivalent(with: event),
                         "Unhandled shortcut \(key)")
            settle()
        }

        press(",", 43)
        precondition(session.phase == .setup)
        let previousSize = UserDefaults.standard.object(forKey: ReadingSize.key)
        defer { UserDefaults.standard.set(previousSize, forKey: ReadingSize.key) }
        UserDefaults.standard.set(ReadingSize.standard.rawValue, forKey: ReadingSize.key)
        press("+", 24)
        precondition(UserDefaults.standard.integer(forKey: ReadingSize.key) == ReadingSize.large.rawValue)
        press("-", 27)
        precondition(UserDefaults.standard.integer(forKey: ReadingSize.key) == ReadingSize.standard.rawValue)
        session.meeting = .sample
        // Closing an unsaved meeting would wait for an answer.
        session.saved = true
        session.phase = .finished
        settle()
        var requests: [AppMenu.Find] = []
        let observer = NotificationCenter.default.publisher(for: AppMenu.find).sink {
            if let request = $0.object as? AppMenu.Find { requests.append(request) }
        }
        var toggles = 0
        let toggleObserver = NotificationCenter.default.publisher(for: AppMenu.toggleSpeakers).sink { _ in toggles += 1 }
        defer {
            observer.cancel()
            toggleObserver.cancel()
        }
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        let editor = window.firstResponder as! NSTextView
        editor.insertText("입구", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle()
        press("g", 5)
        press("G", 5, shift: true)
        precondition(requests == [.show, .next, .previous])
        precondition(editor.string == "입구")
        // Measure the visible transcript itself, not just delivery of the menu action.
        func mainScroll() -> NSScrollView? { scrollView(in: window.contentView!) }
        func transcriptHeight() -> CGFloat { mainScroll()?.contentSize.height ?? 0 }
        let expanded = transcriptHeight()
        precondition(expanded > 0)
        press("F", 3, shift: true)
        settle { transcriptHeight() >= expanded + 76 }
        press("F", 3, shift: true)
        settle { abs(transcriptHeight() - expanded) < 1 }
        precondition(toggles == 2 && editor.string == "입구" && window.firstResponder === editor)
        press("-", 27)
        precondition(UserDefaults.standard.integer(forKey: ReadingSize.key) == ReadingSize.small.rawValue)
        press("0", 29)
        precondition(UserDefaults.standard.integer(forKey: ReadingSize.key) == ReadingSize.standard.rawValue)
        precondition(session.meeting == .sample)
        press("n", 45)
        precondition(session.meeting.rows.isEmpty && !session.phase.active)

        session.phase = .idle
        settle()
        press("l", 37)
        settle { !session.listing }
        precondition(session.phase == .library && session.entries.count == 16)
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        let filter = window.firstResponder as! NSTextView
        filter.insertText("입구", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle()
        // Switching layouts must preserve both keyboard focus and the active filter.
        window.setFrame(NSRect(origin: .zero, size: WindowLayout.initial), display: true)
        settle()
        press("2", 19)
        precondition(UserDefaults.standard.bool(forKey: LibraryView.listKey))
        press("1", 18)
        precondition(!UserDefaults.standard.bool(forKey: LibraryView.listKey))
        precondition(filter.string == "입구" && window.firstResponder === filter)
        // Open a meeting in the last row. The library should keep that row in view.
        let gallery = mainScroll()!
        let document = gallery.documentView!
        let bottom = document.frame.height - gallery.contentSize.height
        precondition(bottom > gallery.contentSize.height)
        // AppKit sends these notifications for user scrolls. A bare programmatic
        // change to the clip view doesn't update SwiftUI's scroll position.
        NotificationCenter.default.post(name: NSScrollView.willStartLiveScrollNotification, object: gallery)
        document.scroll(NSPoint(x: 0, y: document.isFlipped ? bottom : 0))
        NotificationCenter.default.post(name: NSScrollView.didLiveScrollNotification, object: gallery)
        settle()
        NotificationCenter.default.post(name: NSScrollView.didEndLiveScrollNotification, object: gallery)
        settle()
        let offset = gallery.documentVisibleRect.minY
        precondition(abs(offset - (document.isFlipped ? bottom : 0)) < 5)
        session.open(session.entries.last!)
        settle()
        precondition(session.phase == .finished && session.opened)
        press("l", 37)
        settle { !session.listing }
        precondition(session.phase == .library && !session.opened)
        func nearEnd() -> Bool {
            guard let scroll = mainScroll(), let page = scroll.documentView else { return false }
            let last = page.isFlipped ? page.frame.height - scroll.contentSize.height : 0
            return abs(scroll.documentVisibleRect.minY - last) < scroll.contentSize.height / 2
        }
        settle { abs((mainScroll()?.documentVisibleRect.minY ?? 0) - offset) < 5 }
        press("2", 19)
        settle(until: nearEnd)
        press("1", 18)
        settle(until: nearEnd)
        window.setFrame(NSRect(origin: .zero, size: WindowLayout.minimum), display: true)
        settle(until: nearEnd)
        window.setFrame(NSRect(origin: .zero, size: WindowLayout.initial), display: true)
        settle(until: nearEnd)
        precondition(!UserDefaults.standard.bool(forKey: LibraryView.listKey))
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        precondition((window.firstResponder as? NSTextView)?.string == "입구")
    }
}
