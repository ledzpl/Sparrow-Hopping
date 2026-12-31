import AppKit
import SwiftUI

// Warm paper and deep pine carry through from the sky to the reading surface.
extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    init(light: UInt32, dark: UInt32, highLight: UInt32? = nil, highDark: UInt32? = nil) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            switch appearance.bestMatch(from: [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                                                .aqua, .darkAqua]) {
            case .accessibilityHighContrastAqua: return NSColor(hex: highLight ?? light)
            case .accessibilityHighContrastDarkAqua: return NSColor(hex: highDark ?? dark)
            case .darkAqua: return NSColor(hex: dark)
            default: return NSColor(hex: light)
            }
        })
    }

    static let canvas = Color(light: 0xF6F9F9, dark: 0x101B29)
    static let panel = Color(light: 0xFFFFFF, dark: 0x1D2C3D)
    static let raised = Color(light: 0xEEF2F1, dark: 0x263945)
    static let subtle = Color(light: 0xDCE4E2, dark: 0x384A55, highLight: 0x738581, highDark: 0xA1B9BC)
    static let wire = Color(light: 0x29363C, dark: 0x9CB7C6)
    static let ink = Color(light: 0x112F38, dark: 0xF3F8FC, highLight: 0x051A20, highDark: 0xFFFFFF)
    static let secondaryInk = Color(light: 0x49606B, dark: 0xC0CFDF, highLight: 0x20383F, highDark: 0xE3EDEB)
    static let resting = Color(light: 0x6F8389, dark: 0xABBDC6)
    static let stopRed = Color(light: 0xB3263A, dark: 0xFFA79D)
    static let recordRed = Color(light: 0xBE273F, dark: 0xBF2A40)
    static let leaf = Color(light: 0x006B65, dark: 0x7CE5D4, highLight: 0x004139, highDark: 0xBCFFEE)
    static let pine = Color(light: 0x006861, dark: 0x86E9D6, highLight: 0x00483D, highDark: 0xBCFFEE)
    static let onPine = Color(light: 0xFFFFFF, dark: 0x072D35)
    static let caution = Color(light: 0x884B0F, dark: 0xFFCA81)
    static let searchMark = Color(light: 0xFFDF88, dark: 0x725326, highLight: 0xFFD457, highDark: 0x694710)

    // Keep the same hues on the scarves and in the timeline, but use darker
    // inks for small type and lighter dyes for the illustration. Each of the
    // 16 selectable speakers has its own pair.
    private static let people: [(ink: Color, dye: Color)] = [
        (Color(light: 0x235FBA, dark: 0xA7CCFF), Color(hex: 0x4589E0)),
        (Color(light: 0x00735F, dark: 0x72E5C9), Color(hex: 0x12A68B)),
        (Color(light: 0xAB3F13, dark: 0xFFB182), Color(hex: 0xF2743D)),
        (Color(light: 0x7F47A8, dark: 0xD2ACFF), Color(hex: 0xA37AC5)),
        (Color(light: 0xAA365E, dark: 0xFF9DC1), Color(hex: 0xD75788)),
        (Color(light: 0x076C86, dark: 0x76D8F3), Color(hex: 0x3C94AF)),
        (Color(light: 0x796012, dark: 0xEBCB6F), Color(hex: 0xDDA837)),
        (Color(light: 0x4E5195, dark: 0xB6B9FF), Color(hex: 0x7378BD)),
        (Color(light: 0x486B2B, dark: 0xBDDE87), Color(hex: 0x82AC58)),
        (Color(light: 0xA13B42, dark: 0xFFA3A3), Color(hex: 0xDF5554)),
        (Color(light: 0x365E6B, dark: 0x9FC3D1), Color(hex: 0x577D8B)),
        (Color(light: 0x935322, dark: 0xFFBE94), Color(hex: 0xBD7444)),
        (Color(light: 0x7F4184, dark: 0xF3ADEF), Color(hex: 0xC470C2)),
        (Color(light: 0x6556A4, dark: 0xCCBBFF), Color(hex: 0x9686DF)),
        (Color(light: 0x27685C, dark: 0x8FD9C5), Color(hex: 0x287A68)),
        (Color(light: 0x6F4B3A, dark: 0xEAC3A9), Color(hex: 0xA57F69))
    ]

    static func speaker(_ uid: String, scarf: Bool = false) -> Color {
        guard let n = Int(uid.dropFirst()), n > 0 else { return .resting }
        let person = people[(n - 1) % people.count]
        return scarf ? person.dye : person.ink
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Font {
    static func display(_ size: CGFloat, weight: Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Light from above on every prominent action, whatever its shape.
struct Lit<Outline: InsettableShape>: View {
    let shape: Outline
    var fill: Color = .pine
    var hovered = false
    var pressed = false
    var lift: CGFloat = 1

    var body: some View {
        shape.fill(fill)
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(hovered ? 0.15 : 0.085), .clear, .black.opacity(0.085)],
                                              startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(pressed ? 0 : 0.10), radius: 1, y: 1)
            .shadow(color: fill.opacity(pressed ? 0 : 0.055 + 0.045 * lift), radius: 2 + 3 * lift, y: 2.5 * lift)
    }
}

/// Keep the shadow, pressed state and accessible shape together for each action.
struct Action: ButtonStyle {
    var recording = false
    var compact = false
    var large = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @ViewState private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule(style: .circular)
        let pressed = configuration.isPressed
        configuration.label
            .font(.display(compact ? 13 : large ? 18 : 14, weight: .semibold))
            .padding(.horizontal, compact ? 18 : large ? 30 : 20).frame(height: compact ? 36 : large ? 56 : 44)
            .foregroundStyle(recording ? Color.white : Color.onPine)
            .background(Lit(shape: shape, fill: recording ? .recordRed : .pine, hovered: hovered, pressed: pressed, lift: large ? 2.8 : 1))
            .contentShape(shape).opacity(!enabled ? 0.42 : pressed ? 0.82 : 1)
            .scaleEffect(still ? 1 : pressed ? 0.97 : hovered && large ? 1.012 : 1)
            .onHover { hovered = $0 && enabled }
            .animation(still ? nil : .spring(duration: 0.24, bounce: 0.22), value: hovered)
            .animation(still ? nil : .easeOut(duration: 0.12), value: pressed)
    }
}

/// A round action, such as Play.
struct RoundAction: ButtonStyle {
    var size: CGFloat = 44
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @ViewState private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label.frame(width: size, height: size).foregroundStyle(Color.onPine)
            .background(Lit(shape: Circle(), hovered: hovered, pressed: pressed))
            .contentShape(Circle()).opacity(!enabled ? 0.42 : pressed ? 0.82 : 1)
            .scaleEffect(still ? 1 : pressed ? 0.94 : hovered ? 1.04 : 1)
            .onHover { hovered = $0 && enabled }
            .animation(still ? nil : .spring(duration: 0.24, bounce: 0.3), value: hovered)
            .animation(still ? nil : .easeOut(duration: 0.12), value: pressed)
    }
}

struct Outline: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule(style: .circular)
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 14).frame(height: 34).foregroundStyle(configuration.role == .destructive ? Color.stopRed : Color.ink)
            .background(configuration.isPressed ? Color.subtle : Color.panel.opacity(opaque || hovered ? 1 : 0.76), in: shape)
            .overlay(shape.strokeBorder(Color.subtle, lineWidth: 1))
            .opacity(enabled ? 1 : 0.4).contentShape(shape).onHover { hovered = $0 && enabled }
    }
}

struct Tool: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 10).frame(minWidth: 32).frame(height: 32).foregroundStyle(Color.ink)
            .background(Color.ink.opacity(configuration.isPressed ? 0.14 : hovered && enabled ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(enabled ? 1 : 0.38).contentShape(Rectangle()).onHover { hovered = $0 }
    }
}

/// An icon that answers the pointer without a frame of its own.
struct Quiet: ButtonStyle {
    var tint: Color = .ink
    @Environment(\.isEnabled) private var enabled
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(tint)
            .background(tint.opacity(configuration.isPressed ? 0.14 : hovered ? 0.07 : 0), in: Circle())
            .opacity(enabled ? 1 : 0.38).contentShape(Rectangle()).onHover { hovered = $0 && enabled }
    }
}

/// Translucent controls above the landscape and paper for reading. Opaque
/// outlines make the same boundaries clear with Increase Contrast enabled.
struct Surface: ViewModifier {
    var radius: CGFloat = 20
    var floating = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        let shadow = dark ? Color.black : Color(hex: 0x113B48)
        let plain = contrast == .increased
        let transparent = floating && !opaque && !plain
        let rim: [Color] = dark ? [.white.opacity(0.22), .white.opacity(0.075)] :
            [floating ? .white : .ink.opacity(0.045), .ink.opacity(0.13)]
        content.background {
            shape.fill(Color.panel.opacity(transparent ? (dark ? 0.62 : 0.68) : 1))
                .background { if transparent { shape.fill(.thinMaterial) } }
                .overlay(shape.strokeBorder(LinearGradient(colors: plain ? [.secondaryInk] : rim,
                                                            startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: shadow.opacity(floating ? 0.10 : 0.04), radius: floating ? 17 : 9, y: floating ? 8 : 4)
                .shadow(color: shadow.opacity(floating ? 0.07 : 0.025), radius: 2, y: 1)
        }
    }
}

struct Rule: View {
    var vertical = false
    var body: some View {
        Rectangle().fill(Color.subtle).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

struct AlertLine: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.font(.system(size: 13, weight: .medium)).lineSpacing(2).foregroundStyle(Color.stopRed)
    }
}

/// Shared sheet inset and a quiet wash of the current speaker or section color.
struct SheetSurface: ViewModifier {
    var width: CGFloat = 460
    var tint: Color = .leaf
    @Environment(\.accessibilityReduceTransparency) private var opaque

    func body(content: Content) -> some View {
        content.padding(26).frame(width: width).foregroundStyle(Color.ink).tint(Color.leaf)
            .background(alignment: .top) {
                if !opaque {
                    RadialGradient(colors: [tint.opacity(0.105), tint.opacity(0)], center: .topLeading,
                                   startRadius: 0, endRadius: width * 0.58)
                }
            }
            .background(Color.canvas)
    }
}

struct EntryField: ViewModifier {
    let focused: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content.background(Color.panel, in: shape)
            .overlay(shape.strokeBorder(focused ? Color.leaf : Color.subtle, lineWidth: focused ? 2 : 1))
    }
}

struct SymbolTile: View {
    let symbol: String
    var tint: Color = .leaf
    var size: CGFloat = 36
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.47, weight: .medium))
            .symbolRenderingMode(.hierarchical).foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: size * 0.33, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct Tag: View {
    let text: String
    var color: Color = .secondaryInk
    var body: some View {
        Text(text).font(.system(size: 11, weight: .medium)).fixedSize().foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.10), in: Capsule(style: .circular))
    }
}

// Set by the window through Presence. Here, because the icon is drawn with this file alone.
private struct OnScreen: EnvironmentKey {
    static let defaultValue = false
}

private struct Watched: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var onScreen: Bool {
        get { self[OnScreen.self] }
        set { self[OnScreen.self] = newValue }
    }

    var watched: Bool {
        get { self[Watched.self] }
        set { self[Watched.self] = newValue }
    }
}

/// A ring leaves the red light about every second and a half while the microphone is on.
struct Pulse: View {
    var color: Color = .recordRed
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.watched) private var watched

    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7).padding(3)
            .background(color.opacity(0.14), in: Circle())
            .background {
                if !still && watched {
                    Circle().stroke(color, lineWidth: 1.5)
                        .phaseAnimator([false, true]) { ring, out in
                            ring.scaleEffect(out ? 1.9 : 0.6).opacity(out ? 0 : 0.55)
                        } animation: { out in out ? .easeOut(duration: 1.5) : .linear(duration: 0.01) }
                }
            }
            .accessibilityHidden(true)
    }
}

// Use the property wrapper on both Xcode and Command Line Tools.
typealias ViewState<Value> = State<Value>
