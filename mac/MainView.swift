import SwiftUI

/// Use breakpoints so dragging the window doesn't invalidate every transcript
/// row for every pixel. The narrow layout fits beside another app in Split View.
struct WindowLayout: EnvironmentKey, Equatable {
    static let minimum = NSSize(width: 600, height: 540)
    static let initial = NSSize(width: 1024, height: 730)
    static let defaultValue = WindowLayout(initial)

    let narrow: Bool
    let short: Bool

    init(_ size: CGSize) {
        narrow = size.width < 790
        short = size.height < 690
    }
}

/// Whether someone can see the window. Drawing an animation for a window that is covered,
/// in the Dock, on another desktop or on a locked screen keeps the processor busy for nothing.
final class Presence: ObservableObject {
    /// On a screen and not covered. What answers the meeting, such as a hop, moves only then.
    @Published var onScreen = false
    /// In front with Low Power Mode off. Only then do the clouds and water move.
    @Published var watched = false
}

extension EnvironmentValues {
    var windowLayout: WindowLayout {
        get { self[WindowLayout.self] }
        set { self[WindowLayout.self] = newValue }
    }
}

struct MainView: View {
    @ObservedObject var session: Session
    @ObservedObject var presence = Presence()
    @ViewState private var libraryQuery = ""
    @ViewState private var libraryPosition: UUID?
    @Environment(\.accessibilityReduceMotion) private var still

    private var place: Int {
        switch session.phase {
        case .setup, .checking: return 0
        case .library: return 1
        default: return 2
        }
    }

    var body: some View {
        GeometryReader { window in
            // Settings and the library rise over the lake. The screen that leaves goes at once,
            // because it would be drawn again for a phase it was not made for.
            let rise = AnyTransition.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .identity)
            ZStack {
                if session.phase == .setup || session.phase == .checking {
                    Setup(session: session).transition(rise)
                } else if session.phase == .library {
                    LibraryView(session: session, query: $libraryQuery, position: $libraryPosition).transition(rise)
                } else {
                    MeetingView(session: session).transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
            }
            .environment(\.windowLayout, WindowLayout(window.size))
            .environment(\.onScreen, presence.onScreen).environment(\.watched, presence.watched)
            .animation(still || !presence.onScreen ? nil : .smooth(duration: 0.26), value: place)
        }
        .frame(minWidth: WindowLayout.minimum.width, minHeight: WindowLayout.minimum.height)
        .background(Color.canvas).tint(Color.leaf)
        .onChange(of: session.phase) { _, phase in
            // Keep the filter while reading a result, clear it when leaving the library.
            if phase == .idle {
                libraryQuery = ""
                libraryPosition = nil
            }
        }
        .ignoresSafeArea()
    }
}

/// A transparent, unified toolbar keeps the traffic lights aligned with the
/// SwiftUI controls. The window size includes the title bar.
@MainActor class MeetingWindow: NSWindow {
    let presence = Presence()
    private var visibilityObservers: [NSObjectProtocol] = []

    init(session: Session, size: NSSize = WindowLayout.initial) {
        let frame = NSRect(origin: .zero, size: size)
        super.init(contentRect: frame, styleMask: [.titled, .fullSizeContentView, .closable, .miniaturizable, .resizable],
                   backing: .buffered, defer: false)
        title = AppName.display
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        backgroundColor = NSColor(Color.canvas)
        isReleasedWhenClosed = false
        toolbar = NSToolbar(identifier: "MeetingToolbar")
        toolbar?.showsBaselineSeparator = false
        toolbarStyle = .unified
        showsToolbarButton = false
        let host = NSHostingView(rootView: MainView(session: session, presence: presence))
        // The content includes its own titlebar. Counting it a second time
        // would add the system toolbar's height to the minimum.
        host.safeAreaRegions = []
        host.sizingOptions = [.minSize]
        contentView = host
        let center = NotificationCenter.default
        let changes: [(Notification.Name, AnyObject?)] = [
            (NSWindow.didChangeOcclusionStateNotification, self),
            (NSApplication.didBecomeActiveNotification, NSApp),
            (NSApplication.didResignActiveNotification, NSApp),
            (.NSProcessInfoPowerStateDidChange, nil)
        ]
        visibilityObservers = changes.map { name, sender in
            center.addObserver(forName: name, object: sender, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
        }
    }

    deinit {
        for observer in visibilityObservers { NotificationCenter.default.removeObserver(observer) }
    }

    private func look() {
        let onScreen = occlusionState.contains(.visible)
        let watched = onScreen && NSApp.isActive && !ProcessInfo.processInfo.isLowPowerModeEnabled
        if presence.onScreen != onScreen { presence.onScreen = onScreen }
        if presence.watched != watched { presence.watched = watched }
    }
}
