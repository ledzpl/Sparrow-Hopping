import AppKit
import SwiftUI

// Color belongs to people. Everything else stays neutral, in light and dark.
extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    static let canvas = Color(light: 0xFFFFFF, dark: 0x171A1B)
    static let panel = Color(light: 0xFFFFFF, dark: 0x22282B)
    static let raised = Color(light: 0xF3F5F6, dark: 0x252A2C)
    static let subtle = Color(light: 0xDDE3E6, dark: 0x363D40)
    static let wire = Color(light: 0x3C474B, dark: 0x8C989C)
    static let ink = Color(light: 0x1A1F21, dark: 0xECEFF0)
    static let secondaryInk = Color(light: 0x546064, dark: 0xA6B0B3)
    static let resting = Color(light: 0x94A1A7, dark: 0x7E8B90)
    static let remembered = Color(light: 0x7F9BB5, dark: 0x9DB6CC)
    static let stopRed = Color(light: 0xC22F3E, dark: 0xFF8088)
    static let recordRed = Color(hex: 0xC93343)
    static let leaf = Color(light: 0x0B6650, dark: 0x4FCBA6)
    static let caution = Color(light: 0x84500F, dark: 0xF0B567)
    static let marigold = Color(hex: 0xF7BC35)

    private static let people: [Color] = [
        Color(light: 0x3158D5, dark: 0x8FAAFF), Color(light: 0x067960, dark: 0x4FCBA6),
        Color(light: 0xA55218, dark: 0xF0A35E), Color(light: 0x884BBF, dark: 0xC79BF5),
        Color(light: 0xA83767, dark: 0xF388B0), Color(light: 0x15748A, dark: 0x62C4DC),
        Color(light: 0x62612B, dark: 0xC9C66A)
    ]

    static func speaker(_ uid: String) -> Color {
        guard let n = Int(uid.dropFirst()), n > 0 else { return .resting }
        return people[(n - 1) % people.count]
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct Action: ButtonStyle {
    var recording = false
    var compact = false
    var large = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: compact ? 13 : large ? 17 : 15, weight: .semibold))
            .padding(.horizontal, compact ? 16 : large ? 34 : 22).frame(height: compact ? 34 : large ? 54 : 46)
            .foregroundStyle(recording ? Color.white : Color.canvas)
            .background(recording ? Color.recordRed : Color.ink, in: Capsule(style: .circular))
            .opacity(!enabled ? 0.35 : configuration.isPressed ? 0.78 : 1)
            .contentShape(Capsule(style: .circular))
    }
}

struct Outline: ButtonStyle {
    /// For a main destination, such as the kept meetings.
    var strong = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: strong ? 14 : 13, weight: strong ? .semibold : .medium))
            .padding(.horizontal, 14).frame(height: 34).foregroundStyle(Color.ink)
            .background(configuration.isPressed ? Color.subtle : Color.panel, in: Capsule(style: .circular))
            .overlay(Capsule(style: .circular).strokeBorder(Color.subtle, lineWidth: 1))
            .opacity(enabled ? 1 : 0.4).contentShape(Capsule(style: .circular))
    }
}

/// Quiet window-bar button. The label remains available to VoiceOver and as help.
struct Tool: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    @ViewState private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 10).frame(minWidth: 32).frame(height: 30).foregroundStyle(Color.ink)
            .background(configuration.isPressed ? Color.subtle : hovered && enabled ? Color.ink.opacity(0.07) : .clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(enabled ? 1 : 0.38).contentShape(Rectangle()).onHover { hovered = $0 }
    }
}

struct AlertLine: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.font(.system(size: 13, weight: .medium)).foregroundStyle(Color.stopRed)
    }
}

struct Tag: View {
    let text: String
    var color: Color = .secondaryInk
    var body: some View {
        Text(text).font(.system(size: 11, weight: .medium)).fixedSize().foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .overlay(Capsule(style: .circular).strokeBorder(color.opacity(0.45), lineWidth: 1))
    }
}

// Use the property wrapper on both Xcode and Command Line Tools.
typealias ViewState<Value> = State<Value>
