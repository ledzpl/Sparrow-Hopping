import AppKit

/// Keep key equivalents in the Mac menu bar, including commands whose buttons
/// are inside a closed menu. Shifted shortcuts use the shifted character.
@MainActor final class AppMenu: NSObject, NSMenuItemValidation {
    enum Find { case show, next, previous }
    static let find = Notification.Name("SparrowHoppingFind")
    private enum Command: Int {
        case settings, new, start, test, example, stop, meetings, play
        case transcript, recording, copy, find, next, previous
    }

    let menu = NSMenu()
    private let session: Session

    init(session: Session) {
        self.session = session
        super.init()
        let app = NSMenu(title: AppName.display)
        app.addItem(withTitle: L("\(AppName.display) 정보", "About \(AppName.display)"),
                    action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        add(.settings, to: app, L("설정…", "Settings…"), ",")
        app.addItem(.separator())
        app.addItem(withTitle: L("\(AppName.display) 가리기", "Hide \(AppName.display)"),
                    action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: L("\(AppName.display) 종료", "Quit \(AppName.display)"),
                    action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let meeting = NSMenu(title: L("회의", "Meeting"))
        add(.new, to: meeting, L("새 회의", "New Meeting"), "n")
        add(.start, to: meeting, L("회의 시작", "Start Meeting"), "r")
        add(.test, to: meeting, L("마이크 15초 시험", "Test Mic for 15 Seconds"))
        add(.stop, to: meeting, L("녹음 종료", "Stop Recording"), ".")
        meeting.addItem(.separator())
        add(.meetings, to: meeting, L("회의록 보기", "Show Meetings"), "l")
        add(.example, to: meeting, L("예시 회의 보기", "See an Example"))
        add(.play, to: meeting, L("재생 또는 일시 정지", "Play or Pause"), "p")
        meeting.addItem(.separator())
        add(.transcript, to: meeting, L("전문 내보내기…", "Export Transcript…"), "s")
        add(.recording, to: meeting, L("녹음 내보내기…", "Export Recording…"), "S", shift: true)

        let edit = NSMenu(title: L("편집", "Edit"))
        for (name, action, key) in [(L("실행 취소", "Undo"), "undo:", "z"), (L("오려두기", "Cut"), "cut:", "x"),
                                     (L("복사", "Copy"), "copy:", "c"), (L("붙여넣기", "Paste"), "paste:", "v"),
                                     (L("전체 선택", "Select All"), "selectAll:", "a")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        edit.addItem(.separator())
        add(.copy, to: edit, L("전문 복사", "Copy Transcript"), "C", shift: true)
        add(.find, to: edit, L("찾기…", "Find…"), "f")
        add(.next, to: edit, L("다음 찾기", "Find Next"), "g")
        add(.previous, to: edit, L("이전 찾기", "Find Previous"), "G", shift: true)

        let window = NSMenu(title: L("윈도우", "Window"))
        window.addItem(withTitle: L("최소화", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: L("닫기", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for group in [app, meeting, edit, window] {
            let item = NSMenuItem()
            item.submenu = group
            menu.addItem(item)
        }
    }

    private func add(_ command: Command, to group: NSMenu, _ title: String, _ key: String = "", shift: Bool = false) {
        let item = group.addItem(withTitle: title, action: #selector(performCommand(_:)), keyEquivalent: key)
        item.tag = command.rawValue
        item.target = self
        item.keyEquivalentModifierMask = shift ? [.shift, .command] : .command
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard NSApp.modalWindow == nil, NSApp.mainWindow?.attachedSheet == nil,
              let command = Command(rawValue: item.tag) else { return false }
        let idle = session.phase == .idle
        let finished = session.phase == .finished
        let hasText = !session.meeting.rows.isEmpty
        switch command {
        case .start, .test, .settings: return idle
        case .example: return idle || session.phase == .setup
        case .stop: return session.phase == .live
        case .new: return !session.keepingAudio && (session.phase == .example || (finished && !session.opened))
        case .meetings: return idle || session.opened
        case .play: return finished && session.hasRecording
        case .recording: return finished && session.hasRecording && !session.exporting
        case .transcript: return hasText && !session.exporting
        case .copy, .next, .previous: return hasText
        case .find: return hasText || (session.phase == .library && !session.entries.isEmpty)
        }
    }

    @objc private func performCommand(_ item: NSMenuItem) {
        guard validateMenuItem(item), let command = Command(rawValue: item.tag) else { return }
        switch command {
        case .settings: session.error = ""; session.phase = .setup
        case .new: session.reset()
        case .start: session.start()
        case .test: session.start(trial: true)
        case .example: session.showExample()
        case .stop: session.stop()
        case .meetings: session.opened ? session.closeOpened() : session.showLibrary()
        case .play: session.togglePlayback()
        case .transcript: session.save()
        case .recording: session.saveRecording()
        case .copy: session.copyText()
        case .find, .next, .previous:
            let request: Find = command == .next ? .next : command == .previous ? .previous : .show
            NotificationCenter.default.post(name: Self.find, object: request)
        }
    }
}
