import AppKit
import SwiftUI

@main
class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let session = Session(book: .waiting, library: Library())

    @MainActor static func main() {
        signal(SIGPIPE, SIG_IGN)
        ProcessInfo.processInfo.processName = AppName.display
        let app = NSApplication.shared
        let delegate = Application()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        let frame = NSRect(x: 0, y: 0, width: 1024, height: 730)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .fullSizeContentView, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = AppName.display
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = NSColor(Color.canvas)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: MainView(session: session))
        window.contentMinSize = NSSize(width: 900, height: 650)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        session.loadVoices {
            // Any keychain question comes now, not in the middle of a meeting.
            _ = try? KeyStore.shared.key(create: false)
            return VoiceBook(file: VoiceBook.standardFile, key: KeyStore.shared.key)
        }
    }

    func configureMenu() {
        let menu = NSMenu()
        let app = NSMenu(title: AppName.display)
        app.addItem(withTitle: L("\(AppName.display) 정보", "About \(AppName.display)"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: L("\(AppName.display) 가리기", "Hide \(AppName.display)"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: L("\(AppName.display) 종료", "Quit \(AppName.display)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: L("편집", "Edit"))
        for (name, action, key) in [(L("실행 취소", "Undo"), "undo:", "z"), (L("오려두기", "Cut"), "cut:", "x"),
                                     (L("복사", "Copy"), "copy:", "c"), (L("붙여넣기", "Paste"), "paste:", "v"),
                                     (L("전체 선택", "Select All"), "selectAll:", "a")] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        let window = NSMenu(title: L("윈도우", "Window"))
        window.addItem(withTitle: L("최소화", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: L("닫기", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for group in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = group
            menu.addItem(item)
        }
        NSApp.mainMenu = menu
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !session.mayQuit() { return .terminateCancel }
        session.finishKeeping()
        session.shutdown()
        return .terminateNow
    }
}
