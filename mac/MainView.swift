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

extension EnvironmentValues {
    var windowLayout: WindowLayout {
        get { self[WindowLayout.self] }
        set { self[WindowLayout.self] = newValue }
    }
}

struct MainView: View {
    @ObservedObject var session: Session
    @ViewState private var libraryQuery = ""
    @ViewState private var libraryPosition: UUID?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { window in
            Group {
                if session.phase == .setup || session.phase == .checking {
                    Setup(session: session)
                } else if session.phase == .library {
                    LibraryView(session: session, query: $libraryQuery, position: $libraryPosition)
                } else {
                    MeetingView(session: session)
                }
            }
            .environment(\.windowLayout, WindowLayout(window.size))
            .animation(still ? nil : .easeOut(duration: 0.18), value: session.phase == .library)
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
        let host = NSHostingView(rootView: MainView(session: session))
        // The content includes its own titlebar. Counting it a second time
        // would add the system toolbar's height to the minimum.
        host.safeAreaRegions = []
        host.sizingOptions = [.minSize]
        contentView = host
    }
}
