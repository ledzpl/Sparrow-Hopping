import SwiftUI

/// The same lake at the current local hour, or at the start of a saved meeting.
/// The artwork is drawn at the window's resolution and never needs location access.
struct Sky: View {
    enum Style { case welcome, ribbon, wash, miniature }
    static var fixedHour: Int?
    var style: Style = .welcome
    var hour: Int?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if let hour = hour ?? Self.fixedHour {
                scene(at: hour)
            } else {
                TimelineView(.periodic(from: .now, by: 300)) { time in
                    scene(at: Calendar.current.component(.hour, from: time.date))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func scene(at hour: Int) -> some View {
        let light = Daylight(hour: hour, dark: scheme == .dark)
        return Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            Lake(context: context, size: size, light: light, style: style).paint()
        }
        .opacity(contrast == .increased && style != .miniature ? 0.35 : 1)
    }
}

private struct Daylight {
    enum Period { case morning, noon, evening, night }
    let period: Period
    let dark: Bool
    let sky, mist, glow, ridge, shore: Color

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
        case (.morning, false): palette = (0xD2DFEF, 0xFFF1DB, 0xFFD293, 0x8C97AB, 0x477975)
        case (.noon, false):    palette = (0xBFDEF2, 0xFFFAE9, 0xFFE495, 0x709DB0, 0x287774)
        case (.evening, false): palette = (0xD4D0E7, 0xFFE3CE, 0xFFB676, 0x8C86A4, 0x526887)
        case (.night, false):   palette = (0xA7BDE1, 0xF7EBEE, 0xFFE4B4, 0x717FA4, 0x354F77)
        case (.morning, true):  palette = (0x182941, 0x83605F, 0xFFE7BD, 0x6F627C, 0x223951)
        case (.noon, true):     palette = (0x12233C, 0x456579, 0xFFEAC4, 0x42647F, 0x1D5158)
        case (.evening, true):  palette = (0x201E3D, 0x976359, 0xFFD39A, 0x625774, 0x26324D)
        case (.night, true):    palette = (0x101C33, 0x405277, 0xFFEAC4, 0x3D4F74, 0x1C3651)
        }
        sky = Color(hex: palette.0)
        mist = Color(hex: palette.1)
        glow = Color(hex: palette.2)
        ridge = Color(hex: palette.3)
        shore = Color(hex: palette.4)
    }
}

/// Each ridge is a single continuous silhouette. Detail is kept at the sides
/// so that faces, text and keyboard focus always have quiet space behind them.
private struct Lake {
    let context: GraphicsContext
    let size: CGSize
    let light: Daylight
    let style: Sky.Style
    private var miniature: Bool { style == .miniature }
    private var compact: Bool { style == .ribbon }
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var horizon: CGFloat { h * (miniature ? 0.82 : compact ? 0.73 : 0.464) }
    private var unit: CGFloat { min(w / 1024, horizon / 335) }
    private var moon: Bool { light.dark || light.period == .night }
    private var disc: CGPoint {
        let x: CGFloat = miniature ? 0.89 : compact ? (w < 810 ? 0.92 : 0.85) : 0.79
        let low = light.period == .morning || light.period == .evening
        return CGPoint(x: w * x, y: horizon * (compact ? 0.5 : miniature ? 0.21 : low ? 0.53 : 0.40))
    }

    func paint() {
        let full = Path(CGRect(origin: .zero, size: size))
        if style == .wash {
            context.fill(full, with: .linearGradient(Gradient(colors: [light.sky.opacity(0.38), .canvas]),
                         startPoint: .zero, endPoint: .init(x: 0, y: h)))
            return
        }
        let bottom = miniature ? light.mist : Color.canvas
        let top = compact ? 0.63 : 1.0
        context.fill(full, with: .color(bottom))
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: light.sky.opacity(top), location: 0),
            .init(color: light.sky.opacity(top * 0.56), location: 0.46),
            .init(color: light.mist.opacity(light.dark ? 0.5 : 0.8), location: 0.91),
            .init(color: light.mist.opacity(0.38), location: 1)
        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        sunlight(full)
        ridge([(0, 0.59), (0.072, 0.65), (0.199, 0.536), (0.274, 0.65), (0.33, 0.68),
               (0.48, 0.88), (0.60, 0.78), (0.66, 0.81), (0.77, 0.68), (0.82, 0.70),
               (0.908, 0.554), (1, 0.626)], tone: light.ridge, alpha: 0.22, seed: 5)
        ridge([(0, 0.63), (0.047, 0.6), (0.131, 0.69), (0.19, 0.71), (0.27, 0.79),
               (0.46, 0.94), (0.63, 0.88), (0.71, 0.78), (0.78, 0.81),
               (0.90, 0.63), (0.93, 0.67), (1, 0.59)], tone: light.ridge, alpha: 0.4, seed: 13)
        ridge([(0, 0.68), (0.085, 0.78), (0.14, 0.8), (0.29, 0.91), (0.48, 0.98),
               (0.69, 0.95), (0.88, 0.79), (0.94, 0.77), (1, 0.67)],
              tone: light.shore, alpha: 0.32, seed: 17)
        ridge([(0, 0.79), (0.06, 0.86), (0.135, 0.9), (0.24, 0.99), (0.62, 1.02),
               (0.76, 1), (0.87, 0.89), (0.96, 0.86), (1, 0.81)],
              tone: light.shore, alpha: 0.56, seed: 32, wooded: true)

        if !compact { water() }
        guard !miniature else { return }
        context.fill(full, with: .radialGradient(Gradient(colors: [.canvas, .canvas.opacity(0)]),
            center: .init(x: w / 2, y: horizon * 1.32), startRadius: 0, endRadius: min(w * 0.51, horizon * 1.65)))
        context.fill(full, with: .linearGradient(Gradient(colors: [.canvas.opacity(0), .canvas]),
            startPoint: .init(x: 0, y: horizon * (compact ? 0.61 : 0.93)),
            endPoint: .init(x: 0, y: compact ? horizon : horizon * 1.61)))
    }

    private func sunlight(_ full: Path) {
        let r = (miniature ? 38 : 29) * unit
        let p = disc
        if moon && !compact && !miniature {
            for i in 0..<40 {
                let x = scatter(i, 71) * w, y = scatter(i, 211) * horizon * 0.74
                guard y > 55 else { continue }
                let radius = (0.55 + scatter(i, 3)) * unit
                let rect = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.27 + scatter(i, 733) * 0.45)))
            }
        }
        context.fill(full, with: .radialGradient(Gradient(colors: [
            light.glow.opacity(moon ? 0.14 : 0.58), light.glow.opacity(0)
        ]), center: p, startRadius: 0, endRadius: r * (moon ? 3.8 : 6)))
        let box = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        let circle = Path(ellipseIn: box)
        let shape = moon ? circle.subtracting(Path(ellipseIn: box.offsetBy(dx: -0.56 * r, dy: -0.42 * r))) : circle
        context.fill(shape, with: .linearGradient(Gradient(colors: [.white, light.glow]),
                     startPoint: .init(x: p.x, y: box.minY), endPoint: .init(x: p.x, y: box.maxY + r)))
        if !compact && !miniature && !moon {
            // A few soft, wind-drawn streaks. No animation competes with the birds.
            for (x, y, length) in [(0.036, 0.45, 132.0), (0.085, 0.476, 76), (0.19, 0.3, 74),
                                    (0.76, 0.50, 92), (0.89, 0.47, 148), (0.973, 0.38, 86)] {
                let rect = CGRect(x: x * w - length * unit * 0.5, y: y * horizon, width: length * unit, height: 3 * unit)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.39)))
            }
        }
    }

    private func water() {
        let lake = Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        let end = horizon * 1.68
        context.fill(lake, with: .linearGradient(Gradient(colors: [light.shore.opacity(0.15), light.sky.opacity(0)]),
                       startPoint: .init(x: 0, y: horizon), endPoint: .init(x: 0, y: end)))
        context.fill(lake, with: .radialGradient(Gradient(colors: [light.glow.opacity(moon ? 0.09 : 0.46), light.glow.opacity(0)]),
                       center: .init(x: disc.x, y: horizon), startRadius: 0, endRadius: 142 * unit))
        guard !miniature else { return }
        for i in 0..<96 {
            let t = scatter(i, 3), x = scatter(i, 34) * w
            guard abs(x - w / 2) > w * 0.24 else { continue }
            let length = (8 + 85 * scatter(i, 83)) * unit
            let y = horizon + t * t * (end - horizon)
            let rect = CGRect(x: x - length / 2, y: y, width: length, height: (1 + t * 2) * unit)
            let lightness = (light.dark ? 0.08 : 0.52) * (1 - t)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(lightness)))
        }
    }

    private func scatter(_ index: Int, _ seed: Int) -> CGFloat {
        let value = sin(CGFloat(index * 131 + seed) * 12.9898) * 43758.5453
        return value - floor(value)
    }

    private func ridge(_ points: [(CGFloat, CGFloat)], tone: Color, alpha: Double, seed: Int, wooded: Bool = false) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: horizon))
        var segment = 0
        let steps = max(2, Int(w))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            while segment + 2 < points.count && t > points[segment + 1].0 { segment += 1 }
            let a = points[segment], b = points[segment + 1]
            let mix = (t - a.0) / (b.0 - a.0)
            let slope = mix - sin(2 * .pi * mix) * 0.072
            let x = t * w, z = x / unit + CGFloat(seed) * 72
            let wave = 2.7 * sin(z * 0.09) + 1.1 * sin(z * 0.21) + sin(z * 0.53)
            let y = horizon * (a.1 + (b.1 - a.1) * slope) + unit * (wave + scatter(i, seed) * 1.5)
            let edge = CGPoint(x: x, y: min(horizon, y))
            path.addLine(to: edge)
            if wooded && !miniature && i % 4 == 0 && y < horizon - unit * 6 {
                let height = (5 + 20 * pow(scatter(i, seed + 1), 2)) * unit
                let spread = height * 0.19
                path.addLine(to: .init(x: x - spread, y: y))
                path.addLine(to: .init(x: x - spread * 0.32, y: y - height * 0.52))
                path.addLine(to: .init(x: x - spread * 0.62, y: y - height * 0.45))
                path.addLine(to: .init(x: x, y: y - height))
                path.addLine(to: .init(x: x + spread * 0.53, y: y - height * 0.46))
                path.addLine(to: .init(x: x + spread * 0.26, y: y - height * 0.52))
                path.addLine(to: .init(x: x + spread, y: y))
                path.addLine(to: edge)
            }
        }
        path.addLine(to: .init(x: w, y: horizon))
        path.closeSubpath()
        let strength = alpha * (miniature ? 1.3 : compact ? 0.72 : 0.90)
        context.fill(path, with: .linearGradient(Gradient(colors: [tone.opacity(strength), tone.opacity(strength * (miniature ? 0.12 : 0.25))]),
                     startPoint: .init(x: 0, y: horizon * 0.72), endPoint: .init(x: 0, y: horizon)))
    }
}
