import AppKit
import SwiftUI

@main
class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let session = Session(book: .waiting, library: Library())

    @MainActor private lazy var commands = AppMenu(session: session)

    @MainActor static func main() {
        signal(SIGPIPE, SIG_IGN)
        ProcessInfo.processInfo.processName = AppName.display
        Migration.preferences()
        let app = NSApplication.shared
        let delegate = Application()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = commands.menu
        window = MeetingWindow(session: session)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("SparrowHoppingWindow")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let folder = VoiceBook.standardFile.deletingLastPathComponent()
        Diagnostics.shared.open(folder.appendingPathComponent("Logs", isDirectory: true))
        session.loadVoices { [session] in
            // Any keychain question comes now, not in the middle of a meeting.
            _ = try? KeyStore.shared.key(create: false)
            session.prepareLibrary(from: Migration.oldFolder, to: folder)
            return VoiceBook(file: VoiceBook.standardFile, key: KeyStore.shared.key)
        }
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
