import SwiftUI

let windowBarHeight: CGFloat = 52

/// All destinations leave the same space for the native traffic lights.
struct WindowBar<Controls: View>: View {
    @Environment(\.windowLayout) private var layout
    let title: String
    var privacy = true
    @ViewBuilder var controls: () -> Controls

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.display(15)).lineLimit(1).truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
            if privacy { LocalOnly(iconOnly: layout.narrow).padding(.leading, 4) }
            Spacer(minLength: 12)
            controls()
        }
        .padding(.leading, 96).padding(.trailing, 18).frame(height: windowBarHeight)
    }
}

/// A consistent target around a single toolbar symbol.
struct BarButton: ButtonStyle {
    var selected = false
    var iconOnly = false
    @ViewState private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .circular)
        Group {
            if iconOnly {
                configuration.label.labelStyle(.iconOnly)
            } else {
                configuration.label
            }
        }
            .font(.system(size: iconOnly ? 16 : 13, weight: iconOnly ? .medium : .semibold))
            .foregroundStyle(selected ? Color.onPine : Color.ink)
            .padding(.horizontal, iconOnly ? 0 : 14)
            .frame(minWidth: 34).frame(height: 34).fixedSize()
            .background(selected ? Color.pine : Color.panel.opacity(hovered || opaque ? 1 : 0.64), in: shape)
            .overlay(shape.strokeBorder(contrast == .increased ? Color.ink : Color.clear, lineWidth: 1))
            .contentShape(shape)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.65 : 1)
            .onHover { hovered = $0 }
    }
}
