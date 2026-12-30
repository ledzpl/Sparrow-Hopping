import SwiftUI

/// A chubby tree sparrow drawn with a shaky pen, one per person. The scarf carries
/// the person's color. Its feet touch the bottom edge of the frame.
struct Sparrow: View {
    var color: Color
    var size: CGFloat = 56
    /// Talking: open beak, flapping wings, and lines redrawn like a flip book.
    var singing = false
    /// Smiling eyes only.
    var happy = false
    var facingLeft = false
    /// Blinks now and then. Off for icons and lists.
    var alive = false
    /// A greeting is a single pose. Only a person speaking keeps flapping.
    var greeting = false
    var lean: Double = 0
    @ViewState private var blinking = false
    @ViewState private var drawing = 0
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var window

    private static let ink = Color(hex: 0x3A231D)
    private static let cream = Color(hex: 0xFFF5DA)
    private static let brown = Color(hex: 0xB97038)
    private static let bark = Color(hex: 0x864124)

    var body: some View {
        Canvas { context, area in
            let s = area.width / 100
            context.scaleBy(x: s, y: s)
            if lean != 0 {
                context.translateBy(x: 50, y: 100)
                context.rotate(by: .degrees(lean))
                context.translateBy(x: -50, y: -100)
            }
            draw(context)
        }
        .frame(width: size, height: size)
        .scaleEffect(x: facingLeft ? -1 : 1)
        .accessibilityHidden(true)
        .task(id: [alive && !still && window != .inactive, singing]) {
            drawing = 0
            blinking = false
            guard alive && !still && window != .inactive else { return }
            while !Task.isCancelled {
                if singing && !greeting {
                    try? await Task.sleep(for: .milliseconds(275))
                    guard !Task.isCancelled else { return }
                    drawing = 1 - drawing
                } else {
                    try? await Task.sleep(for: .seconds(.random(in: 2.2...6)))
                    blinking = !Task.isCancelled
                    try? await Task.sleep(for: .milliseconds(130))
                    blinking = false
                }
            }
        }
    }

    private func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ degrees: CGFloat = 0) -> Path {
        Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
            .applying(CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180))
    }

    private func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
        }
    }

    /// One plump shape for head and body, and the down poking out of it.
    private func plumage(_ seed: CGFloat) -> (outline: Path, down: Path) {
        let point = { (t: CGFloat, extra: CGFloat) -> CGPoint in
            let shake = 1 + 0.007 * sin(3 * t + seed) + 0.006 * sin(9 * t + seed * 2.3)
            let wide = 38 + 1.5 * sin(t)
            return CGPoint(x: 52 + (wide * shake + extra) * cos(t), y: 53 + (36 * shake + extra) * sin(t))
        }
        var outline = Path(), down = Path()
        outline.addLines((0..<140).map { point(CGFloat($0) / 140 * 2 * .pi - 1.9, 0) })
        outline.closeSubpath()
        for i in 0..<23 {
            let n = CGFloat(i)
            let t = (n + 0.3 * sin(n * 5.1 + seed)) / 23 * 2 * .pi
            down.move(to: point(t, -1))
            down.addLine(to: point(t + 0.05 * sin(n * 2.7 + seed), 2.3 + 1.2 * sin(n * 3.9 + seed)))
        }
        return (outline, down)
    }

    /// A folded or raised wing, pointing down before it is turned.
    private func wing(_ x: CGFloat, _ y: CGFloat, _ degrees: CGFloat, _ scale: CGFloat = 1) -> (shape: Path, feathers: Path) {
        let place = CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180).scaledBy(x: scale, y: scale)
        let shape = Path { p in
            p.move(to: CGPoint(x: -8, y: 0))
            p.addCurve(to: CGPoint(x: 9, y: 1), control1: CGPoint(x: -6, y: -9), control2: CGPoint(x: 8, y: -8))
            p.addQuadCurve(to: CGPoint(x: -3, y: 26), control: CGPoint(x: 9, y: 16))
            p.addQuadCurve(to: CGPoint(x: -8, y: 0), control: CGPoint(x: -11, y: 12))
        }
        let feathers = Path { p in
            for y in [6.0, 12.5] {
                p.move(to: CGPoint(x: -6, y: y))
                p.addQuadCurve(to: CGPoint(x: 0, y: y), control: CGPoint(x: -3, y: y + 5))
                p.addQuadCurve(to: CGPoint(x: 5.5 - (y - 6) * 0.2, y: y - 1), control: CGPoint(x: 3, y: y + 4))
            }
        }
        return (shape.applying(place), feathers.applying(place))
    }

    private func draw(_ context: GraphicsContext) {
        let seed = 0.6 + CGFloat(drawing) * 1.9
        let inkColor = GraphicsContext.Shading.color(Self.ink)
        let softShadow = Color(hex: 0x9D4B28)
        func ink(_ path: Path, _ width: CGFloat = 1.9, in target: GraphicsContext? = nil) {
            (target ?? context).fill(Pen.line(path, width: width, seed: seed, tremor: 0.38), with: inkColor)
        }
        /// Colored pencil: a flat layer that misses the outline a little, and visible strokes.
        func pencil(_ path: Path, _ tint: Color, in target: GraphicsContext? = nil, slip: CGFloat = 0.6) {
            var layer = target ?? context
            let area = Pen.shape(path, seed: seed)
            layer.translateBy(x: slip, y: slip * 0.6)
            layer.fill(area, with: .color(tint))
            layer.clip(to: area)
            let box = area.boundingRect
            layer.fill(area, with: .linearGradient(Gradient(colors: [
                .white.opacity(0.22), .white.opacity(0.02), Self.bark.opacity(0.24)
            ]), startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX - box.width * 0.25, y: box.maxY)))
            guard size > 36 else { return }
            layer.fill(Pen.hatch(box, gap: 5.2, width: 1.8, seed: seed), with: .color(Self.ink.opacity(0.085)))
            layer.fill(Pen.hatch(box.offsetBy(dx: 2.4, dy: 0), gap: 6.1, width: 1.5, seed: seed + 2),
                       with: .color(.white.opacity(0.16)))
        }
        let (bird, down) = plumage(seed)

        // Straight little tail with a notch.
        let tail = Path { p in
            p.move(to: CGPoint(x: 22, y: 66))
            p.addLine(to: CGPoint(x: 2.5, y: 73.5))
            p.addLine(to: CGPoint(x: 6.5, y: 78.5))
            p.addLine(to: CGPoint(x: 5, y: 84))
            p.addLine(to: CGPoint(x: 27, y: 81))
            p.closeSubpath()
        }
        var legs = Path()
        for x in [46.0, 61.0] {
            legs.addPath(line(x, 87, x - 0.6, 96.5))
            for toe in [-4.8, 0.4, 4.4] { legs.addPath(line(x - 0.6, 95, x + toe, 98.2)) }
        }
        let flap = CGFloat(drawing) * 14
        let near = singing ? wing(20, 63, 128 + flap) : wing(24, 65, 14)
        let far = singing ? wing(82, 60, -140 - flap * 0.6, 0.62) : nil

        // A narrow rim of reflected light separates the wing tips from the night sky.
        if scheme == .dark {
            for shape in [bird, down, tail, legs, near.shape] + (far.map { [$0.shape] } ?? []) {
                context.stroke(shape, with: .color(Color(hex: 0xFFE2B8).opacity(0.84)),
                               style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            }
        }

        ink(legs)
        context.fill(Pen.shape(tail, seed: seed), with: .color(Self.cream))
        pencil(tail, Self.bark)
        ink(tail)
        ink(line(9, 77.5, 21, 73.5), 1.4)
        if let far {
            context.fill(Pen.shape(far.shape, seed: seed), with: .color(Self.cream))
            pencil(far.shape, Self.brown)
            ink(far.shape)
        }

        ink(down, 1.7)
        let skin = Pen.shape(bird, seed: seed)
        context.fill(skin, with: .color(Self.cream))
        var inside = context
        inside.clip(to: skin)
        inside.fill(skin, with: .radialGradient(Gradient(colors: [
            .white.opacity(0.75), Self.cream, Color(hex: 0xEABF8F)
        ]), center: CGPoint(x: 62, y: 43), startRadius: 5, endRadius: 52))
        // Chestnut from the brow, over the head and all the way down the back.
        let back = Path { p in
            p.move(to: CGPoint(x: 0, y: 5))
            p.addLine(to: CGPoint(x: 100, y: 5))
            p.addLine(to: CGPoint(x: 100, y: 38))
            p.addQuadCurve(to: CGPoint(x: 65, y: 42), control: CGPoint(x: 78, y: 24))
            p.addQuadCurve(to: CGPoint(x: 35, y: 38), control: CGPoint(x: 53, y: 25))
            p.addQuadCurve(to: CGPoint(x: 32, y: 62), control: CGPoint(x: 23, y: 50))
            p.addQuadCurve(to: CGPoint(x: 30, y: 100), control: CGPoint(x: 40, y: 82))
            p.addLine(to: CGPoint(x: 0, y: 100))
            p.closeSubpath()
        }
        var backShadow = inside
        backShadow.translateBy(x: -0.5, y: 2)
        backShadow.fill(back, with: .color(softShadow.opacity(0.16)))
        pencil(back, Self.brown, in: inside)
        // Warm rim light over the crown.
        inside.stroke(bird, with: .linearGradient(Gradient(colors: [.yellow.opacity(0.53), .clear]),
                      startPoint: CGPoint(x: 64, y: 10), endPoint: CGPoint(x: 64, y: 42)),
                      style: StrokeStyle(lineWidth: 8, lineCap: .round))
        for (x, y) in [(43.0, 22.0), (52.0, 19.5), (61.0, 21.5)] {
            inside.fill(Pen.line(line(x, y, x - 0.8, y + 5.5), width: 2.1, seed: seed), with: .color(Self.bark))
        }
        // A few loose feathers on the tummy.
        for (x, y) in [(50.0, 79.0), (58.0, 82.5), (66.0, 78.5)] {
            let tuft = Path { p in
                p.move(to: CGPoint(x: x - 2.2, y: y))
                p.addQuadCurve(to: CGPoint(x: x + 2.2, y: y), control: CGPoint(x: x, y: y + 3.4))
            }
            inside.fill(Pen.line(tuft, width: 1.4, seed: seed), with: .color(Self.brown))
        }
        // Smudged blush with quick slanted strokes on top.
        for (x, r) in [(47.5, 8.5), (82.0, 8.0)] {
            inside.fill(oval(x, 52, r, r * 0.68), with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFF6F55).opacity(0.6), Color(hex: 0xFF8A66).opacity(0)]),
                center: CGPoint(x: x, y: 52), startRadius: 0, endRadius: r))
            for dx in [-3.0, 0.2, 3.2] {
                inside.fill(Pen.line(line(x + dx - 1, 54, x + dx + 1.2, 50), width: 1.4, seed: seed),
                            with: .color(Color(hex: 0xE8553F).opacity(0.75)))
            }
        }

        // Scarf in the person's color.
        let scarf = Path { p in
            p.move(to: CGPoint(x: 8, y: 58))
            p.addQuadCurve(to: CGPoint(x: 98, y: 58), control: CGPoint(x: 56, y: 67))
            p.addLine(to: CGPoint(x: 98, y: 67.5))
            p.addQuadCurve(to: CGPoint(x: 8, y: 67.5), control: CGPoint(x: 56, y: 77))
            p.closeSubpath()
        }
        var fold = inside
        fold.translateBy(x: -0.7, y: 2.9)
        fold.fill(scarf, with: .color(Self.bark.opacity(0.22)))
        inside.fill(Pen.shape(scarf, seed: seed), with: .color(Self.cream))
        pencil(scarf, color, in: inside, slip: 0.7)
        let seam = Path { path in
            path.move(to: .init(x: 32, y: 63.6))
            path.addQuadCurve(to: .init(x: 88, y: 62.6), control: .init(x: 58, y: 66))
        }
        inside.stroke(seam, with: .color(.white.opacity(0.57)),
                      style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2.1, 2.5]))
        ink(scarf, 1.7, in: inside)
        ink(bird, 2.15)
        let end = Path { p in
            p.move(to: CGPoint(x: 71.5, y: 69))
            p.addLine(to: CGPoint(x: 81, y: 67.5))
            p.addLine(to: CGPoint(x: 83, y: 81))
            p.addLine(to: CGPoint(x: 73.5, y: 83))
            p.closeSubpath()
        }
        context.fill(Pen.shape(end, seed: seed), with: .color(Self.cream))
        pencil(end, color, slip: 0.7)
        ink(end, 2)
        for x in [75.0, 78.2, 81.2] { ink(line(x, 82, x + 0.6, 86), 1.5) }

        let wingShadow = near.shape.applying(CGAffineTransform(translationX: 1.8, y: 2.6))
        inside.fill(wingShadow, with: .color(Self.ink.opacity(0.21)))
        context.fill(Pen.shape(near.shape, seed: seed), with: .color(Self.cream))
        pencil(near.shape, Self.brown)
        context.fill(Pen.line(near.feathers, width: 2, seed: seed), with: .color(Self.cream))
        ink(near.shape)

        // Bean eyes with tiny catch lights.
        for (x, side) in [(52.5, 1.0), (76.5, -1.0)] {
            if happy && !singing {
                let smile = Path { p in
                    p.move(to: CGPoint(x: x - 3.8, y: 45.8))
                    p.addQuadCurve(to: CGPoint(x: x + 3.8, y: 45.5), control: CGPoint(x: x, y: 38.6))
                }
                ink(smile, 2.5)
            } else if blinking {
                ink(line(x - 3.4, 44.3, x + 3.4, 44.7), 2.4)
            } else {
                context.fill(Pen.shape(oval(x, 44, 2.95, 3.45, 5 * side), seed: seed + side, tremor: 0.2), with: inkColor)
                context.fill(oval(x + 0.85, 42.8, 0.89, 0.9), with: .color(.white))
            }
            let brow = Path { p in
                p.move(to: CGPoint(x: x - 4 * side, y: 36.8))
                p.addQuadCurve(to: CGPoint(x: x + 1.3 * side, y: 35.9), control: CGPoint(x: x - 2 * side, y: 34.2))
            }
            inside.stroke(brow, with: .color(Self.bark), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }

        // Short cone of a beak.
        let upper = Path { p in
            p.move(to: CGPoint(x: 59.8, y: 48.5))
            p.addQuadCurve(to: CGPoint(x: 70.2, y: 48.5), control: CGPoint(x: 65.1, y: 42.5))
            p.addLine(to: CGPoint(x: 65.4, y: singing ? 51 : 54))
            p.closeSubpath()
        }
        if singing {
            let mouth = oval(65.1, 53, 4.3, 4.9 + CGFloat(drawing))
            context.fill(Pen.shape(mouth, seed: seed), with: .color(Color(hex: 0xB34943)))
            context.fill(oval(65.1, 55.2, 2.8, 1.9), with: .color(Color(hex: 0xFF9381)))
            ink(mouth, 1.8)
            for (dx, y1, y2) in [(0.0, 21.0, 10.0), (4.0, 27.0, 20.0)] {
                context.fill(Pen.line(line(86 + dx, y1, 91 + dx * 1.4, y2), width: 2.3, seed: seed), with: .color(.ink))
            }
        }
        context.fill(Pen.shape(upper, seed: seed), with: .color(Color(hex: 0xF7B544)))
        ink(upper, 1.8)
    }
}

/// Crouch, stretch, hop and land softly whenever `beat` changes, unless Reduce Motion is on.
struct Hop<Content: View>: View {
    let beat: Int
    var rise: CGFloat = 15
    var delay: TimeInterval = 0
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var still

    struct Pose {
        var height: CGFloat = 0
        var stretch: CGFloat = 1
    }

    var body: some View {
        if still {
            content()
        } else {
            content().keyframeAnimator(initialValue: Pose(), trigger: beat) { view, pose in
                view.scaleEffect(x: 2 - pose.stretch, y: pose.stretch, anchor: .bottom).offset(y: -pose.height)
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    LinearKeyframe(0, duration: 0.09 + delay)
                    CubicKeyframe(rise, duration: 0.15)
                    CubicKeyframe(0, duration: 0.14)
                    CubicKeyframe(rise * 0.30, duration: 0.10)
                    CubicKeyframe(0, duration: 0.10)
                }
                KeyframeTrack(\.stretch) {
                    LinearKeyframe(1, duration: 0.01 + delay)
                    CubicKeyframe(0.90, duration: 0.08)
                    CubicKeyframe(1.10, duration: 0.15)
                    CubicKeyframe(0.90, duration: 0.16)
                    CubicKeyframe(1.04, duration: 0.10)
                    SpringKeyframe(1, duration: 0.25, spring: .bouncy)
                }
            }
        }
    }
}

/// One expressive silhouette at Dock size, with simplified feathers at 16 and 32 px.
struct AppMark: View {
    var size: CGFloat
    var body: some View {
        let square = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        let tiny = size < 36
        ZStack {
            square.fill(LinearGradient(colors: [Color(hex: 0xFFE59C), Color(hex: 0xFFBE55), Color(hex: 0xEF8C30)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            if !tiny {
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF5C7), .clear], center: .center, startRadius: 0, endRadius: size * 0.5))
                    .offset(x: size * 0.14, y: -size * 0.18)
            }
            Path { path in
                path.move(to: .init(x: 0, y: size * 0.765))
                path.addQuadCurve(to: .init(x: size, y: size * 0.765), control: .init(x: size * 0.5, y: size * 0.87))
            }.stroke(Color(hex: 0x453127), lineWidth: max(1, size * 0.021))
            Sparrow(color: Color(hex: 0x3C84CC), size: size * (tiny ? 0.87 : 0.78), singing: !tiny)
                .offset(x: -size * 0.005, y: -size * (tiny ? 0.11 : 0.072))
                .shadow(color: Color(hex: 0x8B401F).opacity(0.23), radius: size * 0.018, y: size * 0.026)
        }
        .frame(width: size, height: size)
        .clipShape(square)
        .overlay(square.strokeBorder(LinearGradient(colors: [.white.opacity(0.58), .white.opacity(0.08), .black.opacity(0.11)],
                                                    startPoint: .top, endPoint: .bottom), lineWidth: size * 0.011))
        .environment(\.colorScheme, .light)
    }
}
