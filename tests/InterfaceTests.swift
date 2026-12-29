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
        try window(app)
        print("Passed transcript navigation, library search, window layout and menu shortcuts")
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

    static func settle(until ready: () -> Bool = { true }) {
        let limit = Date(timeIntervalSinceNow: 4)
        repeat { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08)) } while !ready() && Date() < limit
        precondition(ready(), "Window or search did not finish updating")
    }

    static func window(_ app: NSApplication) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let key = SymmetricKey(size: .bits256)
        let library = Library(folder: root) { _ in key }
        try library.save(Record(id: UUID(), started: Date(), length: 33200, meeting: .sample))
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
        session.meeting = .sample
        // Closing an unsaved meeting would wait for an answer.
        session.saved = true
        session.phase = .finished
        settle()
        var requests: [AppMenu.Find] = []
        let observer = NotificationCenter.default.publisher(for: AppMenu.find).sink {
            if let request = $0.object as? AppMenu.Find { requests.append(request) }
        }
        defer { observer.cancel() }
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        let editor = window.firstResponder as! NSTextView
        editor.insertText("입구", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle()
        press("g", 5)
        press("G", 5, shift: true)
        precondition(requests == [.show, .next, .previous])
        precondition(editor.string == "입구")
        press("n", 45)
        precondition(session.meeting.rows.isEmpty && !session.phase.active)

        session.phase = .idle
        settle()
        press("l", 37)
        settle { !session.listing }
        precondition(session.phase == .library && session.entries.count == 1)
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        let filter = window.firstResponder as! NSTextView
        filter.insertText("입구", replacementRange: NSRange(location: NSNotFound, length: 0))
        settle()
        session.open(session.entries[0])
        settle()
        precondition(session.phase == .finished && session.opened)
        press("l", 37)
        settle { !session.listing }
        precondition(session.phase == .library && !session.opened)
        press("f", 3)
        settle { window.firstResponder is NSTextView }
        precondition((window.firstResponder as? NSTextView)?.string == "입구")
    }
}
