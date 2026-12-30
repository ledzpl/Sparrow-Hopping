import SwiftUI

/// An idle trio, or a preview of the voices the app will listen for.
struct WaitingWire: View {
    let names: [String]
    var beat = 0
    var clearance: CGFloat = 38
    @ViewState private var hover: Int?
    @ViewState private var greetings: [Int: Int] = [:]

    var body: some View {
        let shown = Array(names.prefix(5))
        let count = shown.isEmpty ? 3 : shown.count
        GeometryReader { area in
            let w = max(1, area.size.width)
            let space = max(1, area.size.height - clearance)
            let scale = min(1.50, w / 800, space / 180)
            let sag = min(40, space * 0.15)
            let base = space - sag
            let step = min(132 * scale, w / CGFloat(count + 1))
            ZStack(alignment: .topLeading) {
                PenWire(sag: sag).offset(y: base - 6)
                ForEach(0..<count, id: \.self) { i in
                    let nudge = shown.isEmpty ? [-10.0, 0, 13][i] * scale : 0
                    let x = w / 2 + (CGFloat(i) - CGFloat(count - 1) / 2) * step + nudge
                    let t = x / w
                    let y = base + sag * 4 * t * (1 - t)
                    let size = shown.isEmpty ? [111.0, 135, 103][i] * scale : min(112 * scale, step * 0.92)
                    let scarf = shown.isEmpty ? ["s1", "s3", "s2"][i] : "s\(i + 1)"
                    Hop(beat: beat + greetings[i, default: 0], rise: min(16, size * 0.13),
                        delay: hover == i ? 0 : Double(i) * 0.065) {
                        Sparrow(color: .speaker(scarf, scarf: true), size: size,
                                singing: shown.isEmpty && i == 1 && hover != i,
                                happy: hover == i || (shown.isEmpty && i == 2),
                                facingLeft: i >= (count + 1) / 2, alive: true, greeting: true,
                                lean: shown.isEmpty && i != 1 ? (i == 0 ? 4 : 3) : 0)
                    }
                    .contentShape(Rectangle()).onHover { over in
                        if over {
                            hover = i
                            greetings[i, default: 0] += 1
                        } else if hover == i {
                            hover = nil
                        }
                    }.position(x: x, y: y - size / 2 + size * 0.013)
                    if !shown.isEmpty {
                        Text(shown[i]).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            .foregroundStyle(Color.ink).padding(.horizontal, 9).frame(height: 24)
                            .background(Color.panel.opacity(0.92), in: Capsule())
                            .frame(width: max(0, step - 8)).position(x: x, y: y + 21)
                    }
                }
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(names.isEmpty ? "" : L("기억하는 목소리 ", "Remembered voices: ") + names.joined(separator: ", "))
            .accessibilityHidden(names.isEmpty)
    }
}
