import SwiftUI

let windowBarHeight: CGFloat = 52

/// All destinations leave the same space for the native traffic lights.
struct WindowBar<Controls: View>: View {
    @Environment(\.windowLayout) private var layout
    let title: String
    var privacy = true
    @ViewBuilder var controls: () -> Controls

    var body: some View {
        HStack(spacing: 9) {
            Text(title).font(.display(16)).lineLimit(1).truncationMode(.middle)
                .help(title).accessibilityAddTraits(.isHeader)
            if privacy { LocalOnly(iconOnly: layout.narrow).padding(.leading, 3) }
            Spacer(minLength: 6)
            controls()
        }
        .padding(.leading, 96).padding(.trailing, 17).frame(height: windowBarHeight)
    }
}

/// Related toolbar actions share a single silhouette. Their focus rings,
/// keyboard equivalents and hover targets stay separate.
struct BarGroup<Controls: View>: View {
    @ViewBuilder var controls: () -> Controls
    var body: some View {
        HStack(spacing: 1) { controls() }
            .padding(2).modifier(BarSurface())
    }
}

struct BarSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let solid = opaque || contrast == .increased
        let shape = Capsule(style: .circular)
        return content.background {
            shape.fill(Color.panel.opacity(solid ? 1 : scheme == .dark ? 0.54 : 0.60))
                .background {
                    #if compiler(>=6.2)
                    if #available(macOS 26.0, *), !solid {
                        Color.clear.glassEffect(.regular, in: shape)
                    }
                    #endif
                }
                .overlay(shape.strokeBorder(contrast == .increased ? Color.ink : Color.white.opacity(scheme == .dark ? 0.19 : 0.72)))
                .clipShape(shape)
                .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
        }
    }
}

struct BarButton: ButtonStyle {
    var selected = false
    var iconOnly = false
    var grouped = false
    @ViewState private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule(style: .circular)
        let label = Group {
            if iconOnly { configuration.label.labelStyle(.iconOnly) }
            else { configuration.label }
        }
        .font(.system(size: iconOnly ? 15 : 13, weight: iconOnly ? .medium : .semibold))
        .foregroundStyle(selected ? Color.onPine : Color.ink)
        .padding(.horizontal, iconOnly ? 0 : 15)
        .frame(minWidth: grouped ? 34 : 36).frame(height: grouped ? 32 : 36).fixedSize()
        .background(selected ? Color.pine : Color.ink.opacity(configuration.isPressed ? 0.16 : hovered ? 0.08 : 0), in: shape)
        .contentShape(shape).opacity(enabled ? 1 : 0.42)
        .onHover { hovered = $0 && enabled }
        .animation(still ? nil : .easeOut(duration: 0.13), value: hovered)
        if grouped { label } else { label.modifier(BarSurface()) }
    }
}
