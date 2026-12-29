import SwiftUI

/// An idle trio, or a preview of the voices the app will listen for.
struct WaitingWire: View {
    let names: [String]
    var beat = 0
    var compact = false
    @ViewState private var hover: Int?

    var body: some View {
        let shown = Array(names.prefix(5))
        let count = shown.isEmpty ? 3 : shown.count
        GeometryReader { area in
            let w = max(1, area.size.width)
            let space = max(1, area.size.height - 40)
            let scale = compact ? min(0.74, space / 134) : min(1.12, max(0.82, space / 192))
            let sag: CGFloat = compact ? 15 : 30
            let base = area.size.height - 38 - sag
            let step = min(141 * scale, w / CGFloat(count + 1))
            ZStack(alignment: .topLeading) {
                PenWire(sag: sag).offset(y: base - 6)
                ForEach(0..<count, id: \.self) { i in
                    let nudge = shown.isEmpty ? [-10.0, 0, 13][i] * scale : 0
                    let x = w / 2 + (CGFloat(i) - CGFloat(count - 1) / 2) * step + nudge
                    let t = x / w
                    let y = base + sag * 4 * t * (1 - t)
                    let size = shown.isEmpty ? [115.0, 138, 106][i] * scale : min(112 * scale, step * 0.92)
                    let scarf = shown.isEmpty ? ["s1", "s3", "s2"][i] : "s\(i + 1)"
                    Hop(beat: beat + (hover == i ? 1 : 0)) {
                        Sparrow(color: .speaker(scarf, scarf: true), size: size,
                                singing: shown.isEmpty && i == 1 && !compact && hover != i,
                                happy: hover == i || (shown.isEmpty && i == 2),
                                facingLeft: i >= (count + 1) / 2, alive: true, greeting: true)
                    }
                    .contentShape(Rectangle()).onHover { over in
                        if over { hover = i } else if hover == i { hover = nil }
                    }.position(x: x, y: y - size / 2)
                    if !shown.isEmpty {
                        Text(shown[i]).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            .foregroundStyle(Color.ink).frame(width: max(0, step - 8)).position(x: x, y: y + 19)
                    }
                }
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(names.isEmpty ? "" : L("기억하는 목소리 ", "Remembered voices: ") + names.joined(separator: ", "))
            .accessibilityHidden(names.isEmpty)
    }
}
