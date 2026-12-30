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

    static let canvas = Color(light: 0xF9FAF8, dark: 0x111C24)
    static let panel = Color(light: 0xFFFFFF, dark: 0x1C2A34)
    static let raised = Color(light: 0xEEF2F1, dark: 0x263945)
    static let subtle = Color(light: 0xDCE4E2, dark: 0x384A55, highLight: 0x738581, highDark: 0xA1B9BC)
    static let wire = Color(light: 0x29363C, dark: 0x9CB7C6)
    static let ink = Color(light: 0x112F38, dark: 0xF3F8FC, highLight: 0x051A20, highDark: 0xFFFFFF)
    static let secondaryInk = Color(light: 0x53666C, dark: 0xBBCCD4, highLight: 0x20383F, highDark: 0xE3EDEB)
    static let resting = Color(light: 0x6F8389, dark: 0xABBDC6)
    static let stopRed = Color(light: 0xB52539, dark: 0xFF9C96)
    static let recordRed = Color(light: 0xC33143, dark: 0xCA3441)
    static let leaf = Color(light: 0x006C62, dark: 0x87E3CB, highLight: 0x004139, highDark: 0xBCFFEE)
    static let pine = Color(light: 0x006D64, dark: 0x91E5D1, highLight: 0x00483D, highDark: 0xBCFFEE)
    static let onPine = Color(light: 0xFFFFFF, dark: 0x05302B)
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

/// Keep the shadow, pressed state and accessible shape together for each action.
struct Action: ButtonStyle {
    var recording = false
    var compact = false
    var large = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @ViewState private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color = recording ? .recordRed : .pine
        let shape = RoundedRectangle(cornerRadius: compact ? 12 : large ? 17 : 14, style: .continuous)
        let pressed = configuration.isPressed
        configuration.label
            .font(.display(compact ? 13 : large ? 16 : 14, weight: .semibold))
            .padding(.horizontal, compact ? 17 : large ? 21 : 18).frame(height: compact ? 35 : large ? 54 : 43)
            .foregroundStyle(recording ? Color.white : Color.onPine)
            .background {
                shape.fill(fill)
                    .overlay(shape.fill(LinearGradient(colors: [.white.opacity(hovered ? 0.14 : 0.055), .clear, .black.opacity(0.045)],
                                                      startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)],
                                                              startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: .black.opacity(pressed ? 0 : 0.10), radius: 1, y: 1)
                    .shadow(color: fill.opacity(pressed ? 0 : large ? 0.18 : 0.12),
                            radius: large ? 8 : 5, y: large ? 4 : 2)
            }
            .contentShape(shape).opacity(!enabled ? 0.42 : pressed ? 0.82 : 1)
            .scaleEffect(still ? 1 : pressed ? 0.97 : hovered && large ? 1.012 : 1)
            .onHover { hovered = $0 && enabled }
            .animation(still ? nil : .spring(duration: 0.24, bounce: 0.22), value: hovered)
            .animation(still ? nil : .easeOut(duration: 0.12), value: pressed)
    }
}

struct Outline: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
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

/// Gently lit surfaces with a solid alternative for Reduce Transparency.
struct Surface: ViewModifier {
    var radius: CGFloat = 20
    var floating = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let shadow = scheme == .dark ? Color.black : Color(hex: 0x163F49)
        content.background {
            shape.fill(Color.panel.opacity(opaque || contrast == .increased || !floating ? 1 : 0.91))
                .overlay(shape.strokeBorder(contrast == .increased ? Color.secondaryInk :
                    (scheme == .dark ? Color.white.opacity(0.14) : Color.ink.opacity(0.11)), lineWidth: contrast == .increased ? 1 : 0.8))
                .shadow(color: shadow.opacity(floating ? 0.10 : 0.03), radius: floating ? 19 : 8, y: floating ? 9 : 3)
                .shadow(color: shadow.opacity(floating ? 0.04 : 0), radius: 2, y: 1)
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
            .background(color.opacity(0.10), in: Capsule())
    }
}

// Use the property wrapper on both Xcode and Command Line Tools.
typealias ViewState<Value> = State<Value>
