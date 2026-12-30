import SwiftUI

/// The hour is read locally. Nothing in the landscape depends on location or weather data.
struct Sky: View {
    static var fixedHour: Int?
    var compact = false
    var centered = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 300)) { time in
            let hour = Self.fixedHour ?? Calendar.current.component(.hour, from: time.date)
            let light = Daylight(hour: hour, dark: scheme == .dark)
            Canvas { context, size in
                Landscape(context: context, size: size, light: light, compact: compact, centered: centered).paint()
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct Daylight {
    enum Period { case morning, noon, evening, night }
    let period: Period
    let dark: Bool
    let sky, horizon, glow, ridge, forest: Color

    init(hour: Int, dark: Bool) {
        self.dark = dark
        switch hour {
        case 5..<9: period = .morning
        case 9..<17: period = .noon
        case 17..<20: period = .evening
        default: period = .night
        }
        let palette: (UInt32, UInt32, UInt32, UInt32, UInt32)
        switch (period, dark) {
        case (.morning, false): palette = (0xB1CFE3, 0xFFE0C3, 0xFFE4AB, 0x829DB0, 0x46777E)
        case (.noon, false):    palette = (0x9ACFEC, 0xFFF0D4, 0xFFF1AF, 0x79ABBA, 0x2F7472)
        case (.evening, false): palette = (0xB1BCD9, 0xFFC6A7, 0xFFD086, 0x938EA8, 0x485E74)
        case (.night, false):   palette = (0x93A9D7, 0xF4E4DF, 0xFFEDC9, 0x798DB2, 0x395979)
        case (.morning, true):  palette = (0x192D47, 0xAC7164, 0xFFF1CA, 0x4D5376, 0x203D53)
        case (.noon, true):     palette = (0x112B44, 0x598F97, 0xFFF1CA, 0x336883, 0x1B4C58)
        case (.evening, true):  palette = (0x19223E, 0xBF7064, 0xFFF1CA, 0x544967, 0x283247)
        case (.night, true):    palette = (0x0B162F, 0x526894, 0xFFF1CA, 0x344875, 0x1F304A)
        }
        sky = Color(hex: palette.0)
        horizon = Color(hex: palette.1)
        glow = Color(hex: palette.2)
        ridge = Color(hex: palette.3)
        forest = Color(hex: palette.4)
    }
}

/// A cut-paper valley. The sides keep their detail when the window is resized,
/// while the middle stays open for the wire and the text beneath it.
private struct Landscape {
    let context: GraphicsContext
    let size: CGSize
    let light: Daylight
    let compact: Bool
    let centered: Bool
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var unit: CGFloat { min(w / 1024, h / (compact ? 205 : 440)) }
    private var night: Bool { light.period == .night }
    /// Dark mode has a crescent moon at any hour.
    private var moon: Bool { night || light.dark }
    private var disc: CGPoint {
        let low = light.period == .morning || light.period == .evening
        let x = centered ? min(w * 0.456, w - 401) : w * (compact ? 0.84 : 0.786)
        return CGPoint(x: x, y: h * (compact ? 0.37 : low ? 0.405 : 0.31))
    }

    func paint() {
        guard w > 0 && h > 0 else { return }
        let full = Path(CGRect(origin: .zero, size: size))
        let haze = light.dark ? 0.5 : 0.82
        context.fill(full, with: .color(.canvas))
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: light.sky, location: 0),
            .init(color: light.sky.opacity(haze), location: 0.23),
            .init(color: light.horizon.opacity(haze), location: 0.64),
            .init(color: .canvas, location: 0.96)
        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        sunOrMoon(full)
        clouds()
        if !compact { swifts() }
        // From the distant ridgeline to the two wooded shores.
        ridge([(0, 0.40), (0.09, 0.46), (0.16, 0.41), (0.23, 0.49), (0.28, 0.47), (0.38, 0.61),
               (0.47, 0.64), (0.55, 0.57), (0.62, 0.61), (0.71, 0.50), (0.75, 0.52), (0.88, 0.40), (1, 0.46)],
              color: light.ridge, strength: 0.35, seed: 5)
        ridge([(0, 0.47), (0.04, 0.43), (0.13, 0.53), (0.19, 0.51), (0.28, 0.61), (0.41, 0.68),
               (0.60, 0.69), (0.70, 0.57), (0.78, 0.61), (0.91, 0.49), (0.96, 0.44), (1, 0.43)],
              color: light.ridge, strength: 0.58, seed: 11)
        ridge([(0, 0.51), (0.08, 0.56), (0.16, 0.63), (0.24, 0.64), (0.34, 0.74), (0.5, 0.80),
               (0.68, 0.73), (0.79, 0.64), (0.845, 0.59), (0.91, 0.57), (1, 0.48)],
              color: light.forest, strength: 0.53, seed: 2, trees: 0.48)
        ridge([(0, 0.57), (0.07, 0.62), (0.14, 0.70), (0.25, 0.76), (0.50, 0.91),
               (0.75, 0.80), (0.86, 0.68), (0.935, 0.65), (1, 0.59)],
              color: light.forest, strength: 0.80, seed: 7, trees: 1)
        // Mist over the centre gives the birds a quiet background even at dusk.
        context.fill(full, with: .radialGradient(Gradient(colors: [.canvas, .canvas.opacity(0)]),
                     center: CGPoint(x: w / 2, y: h * 1.06), startRadius: 0, endRadius: min(w * 0.54, h * (compact ? 2.4 : 1.35))))
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: .canvas.opacity(0), location: 0),
            .init(color: .canvas.opacity(0.64), location: 0.58),
            .init(color: .canvas, location: 1)
        ]), startPoint: CGPoint(x: 0, y: h * (compact ? 0.48 : 0.60)), endPoint: CGPoint(x: 0, y: h)))
    }

    private func sunOrMoon(_ full: Path) {
        let r = (compact ? 16 : 33) * unit
        let sun = disc
        let glow = light.glow
        if night {
            for i in 0..<(compact ? 28 : 82) {
                let x = noise(i, 71) * w
                let y = noise(i, 211) * h * 0.54
                guard y > 45 || (x > 310 && x < w - 220) else { continue }
                let radius = (0.4 + noise(i, 3) * 1.2) * unit
                let rect = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
                let color = Color.white.opacity(0.38 + Double(noise(i, 733)) * 0.55)
                if i % 11 == 0 {
                    let cross = Path { path in
                        path.move(to: CGPoint(x: x, y: y - 4 * radius))
                        path.addQuadCurve(to: CGPoint(x: x + 3 * radius, y: y), control: CGPoint(x: x, y: y))
                        path.addQuadCurve(to: CGPoint(x: x, y: y + 4 * radius), control: CGPoint(x: x, y: y))
                        path.addQuadCurve(to: CGPoint(x: x - 3 * radius, y: y), control: CGPoint(x: x, y: y))
                        path.addQuadCurve(to: CGPoint(x: x, y: y - 4 * radius), control: CGPoint(x: x, y: y))
                    }
                    context.fill(cross, with: .color(color))
                } else {
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        context.fill(full, with: .radialGradient(Gradient(colors: [
            glow.opacity(moon ? 0.15 : 0.85), glow.opacity(0)
        ]), center: sun, startRadius: 0, endRadius: r * (moon ? 3.3 : 5.2)))
        let box = CGRect(x: sun.x - r, y: sun.y - r, width: 2 * r, height: 2 * r)
        let circle = Path(ellipseIn: box)
        let shape = moon ? circle.subtracting(Path(ellipseIn: box.offsetBy(dx: -0.61 * r, dy: -0.47 * r))) : circle
        context.fill(shape, with: .linearGradient(Gradient(colors: [.white, glow]),
                     startPoint: CGPoint(x: sun.x, y: box.minY), endPoint: CGPoint(x: sun.x, y: box.maxY)))
    }

    private func clouds() {
        let clear = Color.white.opacity(light.dark ? 0.085 : 0.70)
        let warm = light.glow.opacity(light.dark ? 0.035 : 0.15)
        func bank(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ alpha: Double) {
            var layer = context
            layer.translateBy(x: x * w, y: y * h)
            layer.scaleBy(x: unit * k, y: unit * k)
            layer.opacity = alpha
            let cloud = Path { p in
                p.move(to: .init(x: -123, y: 5))
                p.addQuadCurve(to: .init(x: -64, y: -2), control: .init(x: -108, y: -1))
                p.addCurve(to: .init(x: -29, y: -13), control1: .init(x: -57, y: -15), control2: .init(x: -40, y: -15))
                p.addCurve(to: .init(x: 29, y: -17), control1: .init(x: -20, y: -40), control2: .init(x: 14, y: -42))
                p.addQuadCurve(to: .init(x: 58, y: -6), control: .init(x: 52, y: -21))
                p.addCurve(to: .init(x: 121, y: 4), control1: .init(x: 83, y: -8), control2: .init(x: 87, y: 1))
                p.addQuadCurve(to: .init(x: -123, y: 5), control: .init(x: 10, y: 10))
            }
            layer.fill(cloud, with: .linearGradient(Gradient(colors: [clear, warm]),
                       startPoint: .init(x: 0, y: -34), endPoint: .init(x: 0, y: 11)))
            for i in 0...3 {
                let mark = CGRect(x: -132 + noise(i, 42) * 182, y: noise(i, 13) * 13 + 6,
                                  width: 20 + noise(i, 4) * 66, height: 1 + noise(i, 19) * 3.5)
                layer.fill(Path(ellipseIn: mark), with: .color(clear.opacity(0.42)))
            }
        }
        if compact {
            bank(0.095, 0.46, 0.8, 0.72)
            bank(0.96, 0.45, 0.65, 0.85)
        } else {
            bank(0.01, 0.395, 2.1, 0.90)
            bank(0.155, 0.35, 0.88, 0.72)
            bank(0.25, 0.22, 0.62, 0.48)
            bank(0.89, 0.38, 1.15, 0.85)
            bank(1.01, 0.30, 1.37, 0.65)
            bank(0.69, 0.195, 0.48, 0.32)
        }
    }

    private func swifts() {
        guard !night else { return }
        for (x, y, s, tilt) in [(0.205, 0.31, 0.70, -0.20), (0.237, 0.29, 0.98, 0.14),
                                (0.264, 0.346, 0.58, 0.40), (0.827, 0.46, 0.58, -0.24)] {
            var layer = context
            layer.translateBy(x: w * x, y: h * y)
            layer.rotate(by: .radians(tilt))
            layer.scaleBy(x: unit * s, y: unit * s)
            let wings = Path { p in
                p.move(to: .init(x: -10, y: -3))
                p.addQuadCurve(to: .zero, control: .init(x: -4, y: -3.5))
                p.addQuadCurve(to: .init(x: 10, y: -5), control: .init(x: 3, y: -5))
                p.addQuadCurve(to: .init(x: 0, y: 3), control: .init(x: 3, y: -2))
                p.addQuadCurve(to: .init(x: -10, y: -3), control: .init(x: -3, y: -1))
            }
            layer.fill(wings, with: .color(Color.wire.opacity(0.64)))
        }
    }

    // Stable scatter prevents the trees and stars from jumping between redraws.
    private func noise(_ index: Int, _ seed: Int) -> CGFloat {
        let value = sin(CGFloat(index * 131 + seed) * 12.9898) * 43758.5453
        return value - floor(value)
    }

    private func ridge(_ points: [(CGFloat, CGFloat)], color: Color, strength: Double,
                       seed: Int, trees: CGFloat = 0) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h))
        var segment = 0
        let steps = max(2, Int(w / unit))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            if segment + 2 < points.count && t > points[segment + 1].0 { segment += 1 }
            let a = points[segment], b = points[segment + 1]
            let mix = (t - a.0) / (b.0 - a.0)
            let x = t * w
            let z = x / unit + CGFloat(seed) * 72
            let wave = 3.6 * sin(z * 0.096) + 1.8 * sin(z * 0.231) + sin(z * 0.56)
            let y = h * (a.1 + (b.1 - a.1) * mix) + unit * (wave * (compact ? 0.44 : 1) + noise(i, seed) * 2)
            let edge = CGPoint(x: x, y: y)
            path.addLine(to: edge)
            if trees > 0, i % (trees < 1 ? 3 : 5) == 0, t < 0.38 || t > 0.62 {
                let k = trees * unit * (compact ? 0.58 : 1)
                let canopy = 0.74 + 0.26 * cos(z / 17)
                let height = (8 + 32 * pow(noise(i, seed + 1), 2) * canopy) * k
                let spread = height * (0.14 + noise(i, seed + 2) * 0.11)
                // Stepped boughs group the scattered peaks into little firs.
                path.addLine(to: .init(x: x - spread, y: y + k))
                path.addLine(to: .init(x: x - spread * 0.37, y: y - height * 0.42))
                path.addLine(to: .init(x: x - spread * 0.76, y: y - height * 0.34))
                path.addLine(to: .init(x: x - spread * 0.23, y: y - height * 0.68))
                path.addLine(to: .init(x: x - spread * 0.5, y: y - height * 0.61))
                path.addLine(to: .init(x: x, y: y - height))
                path.addLine(to: .init(x: x + spread * 0.52, y: y - height * 0.60))
                path.addLine(to: .init(x: x + spread * 0.24, y: y - height * 0.66))
                path.addLine(to: .init(x: x + spread * 0.73, y: y - height * 0.31))
                path.addLine(to: .init(x: x + spread * 0.35, y: y - height * 0.39))
                path.addLine(to: .init(x: x + spread, y: y + k))
                path.addLine(to: edge)
            }
        }
        path.addLine(to: .init(x: w, y: h))
        path.closeSubpath()
        context.fill(path, with: .linearGradient(Gradient(colors: [color.opacity(strength), color.opacity(0)]),
                     startPoint: .init(x: 0, y: 0.55 * h), endPoint: .init(x: 0, y: 0.86 * h)))
    }
}
