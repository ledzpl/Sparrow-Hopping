import SwiftUI

// The land is drawn once per size and daylight change. Coordinates along the
// horizon follow the window, while trees and the cabin keep their proportions.
extension Lake {
    private typealias Profile = [(CGFloat, CGFloat)]

    // A tall window reveals more sky instead of stretching the mountain peaks.
    private var relief: CGFloat { min(horizon, w * 0.52) }

    private func elevation(_ level: CGFloat) -> CGFloat {
        horizon - (1 - level) * (compact ? 0.8 : 1) * relief
    }

    private func ridge(_ points: Profile, seed: Int, trees: Bool = false) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: horizon))
        var segment = 0
        let steps = max(2, min(1800, Int(w)))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            while segment + 2 < points.count && t > points[segment + 1].0 { segment += 1 }
            let a = points[segment], b = points[segment + 1]
            let f = (t - a.0) / (b.0 - a.0)
            let x = t * w, z = x / unit + CGFloat(seed) * 72
            let wave = 3.1 * sin(z * 0.09) + 1.7 * sin(z * 0.21) + sin(z * 0.53)
            let noise = wave + scatter(i, seed) * (trees ? 5 : 2.4)
            let level = a.1 + (b.1 - a.1) * f
            let y = elevation(level) + unit * noise
            path.addLine(to: .init(x: x, y: min(horizon, y)))
            if trees && !miniature && i % 4 == 0 && y < horizon - 6 * unit {
                let tip = (6 + 13 * pow(scatter(i, 4), 2)) * unit
                path.addLine(to: .init(x: x + 2 * unit, y: y - tip))
                path.addLine(to: .init(x: x + 4 * unit, y: y))
            }
        }
        path.addLine(to: .init(x: w, y: horizon))
        path.closeSubpath()
        return path
    }

    func summits() -> Path {
        // A pale saddle behind the birds and two stronger peaks at the edges.
        ridge([(0, 0.48), (0.064, 0.55), (0.105, 0.47), (0.13, 0.5), (0.165, 0.39),
                         (0.215, 0.56), (0.244, 0.53), (0.31, 0.65), (0.35, 0.61), (0.46, 0.83),
                         (0.56, 0.78), (0.65, 0.62), (0.69, 0.65), (0.75, 0.57), (0.795, 0.67),
                         (0.86, 0.56), (0.92, 0.444), (0.965, 0.54), (1, 0.48)], seed: 7)
    }

    func mountains(_ far: Path) {
        let strength = compact ? 0.33 : 0.52
        context.fill(far, with: .linearGradient(Gradient(colors: [
            light.ridge.opacity(strength), light.ridge.opacity(0.08)
        ]), startPoint: .init(x: 0, y: elevation(0.42)), endPoint: .init(x: 0, y: horizon)))
        if !miniature {
            var stone = context
            stone.clip(to: far)
            // Broken planes of light and snow at the two summits.
            for (x, y, side) in [(0.165, 0.39, 1.0), (0.92, 0.444, -1.0)] {
                var peak = stone
                peak.translateBy(x: w * x, y: elevation(y))
                peak.scaleBy(x: w / 1024 * side, y: relief / 335)
                let snow = light.dark ? Color(hex: 0xB3CFF6) : Color(hex: 0xFFFAEF)
                let slope = polygon([(0, -8), (-8, 23), (-4, 25), (-91, 142), (97, 140), (57, -6)])
                peak.fill(slope, with: .linearGradient(Gradient(colors: [light.haze.opacity(0.37), light.haze.opacity(0)]),
                          startPoint: .zero, endPoint: .init(x: 0, y: 100)))
                let cap = polygon([(-55, -8), (-42, 23), (-53, 42), (-26, 31), (-32, 41), (-8, 18),
                                   (-29, 59), (3, 19), (2, 30), (13, 22), (38, 50), (29, 33), (61, 57), (35, -8)])
                peak.fill(Pen.shape(cap, seed: x, tremor: 1.1),
                          with: .linearGradient(Gradient(colors: [snow.opacity(light.dark ? 0.42 : 0.98), snow.opacity(0.06)]),
                              startPoint: .zero, endPoint: .init(x: 0, y: 60)))
                peak.fill(Pen.shape(polygon([(-16, 52), (-27, 70), (-49, 87), (-21, 54), (5, 24)]), seed: 4),
                          with: .color(snow.opacity(0.23)))
            }
        }
        hills(in: context)
    }

    func hills(in layer: GraphicsContext) {
        let middle = ridge([(0, 0.51), (0.04, 0.57), (0.09, 0.62), (0.14, 0.67), (0.2, 0.62),
                            (0.36, 0.86), (0.56, 0.97), (0.71, 0.84), (0.81, 0.68), (0.86, 0.71),
                            (0.94, 0.57), (1, 0.56)], seed: 13)
        let near = ridge([(0, 0.68), (0.07, 0.75), (0.12, 0.76), (0.23, 0.88), (0.38, 1.02),
                          (0.59, 1.04), (0.76, 0.93), (0.88, 0.79), (0.91, 0.81), (1, 0.65)], seed: 21, trees: true)
        let strength = compact ? 0.44 : 0.77
        for (path, tint) in [(middle, light.ridge), (near, light.shore)] {
            layer.fill(path, with: .linearGradient(Gradient(colors: [
                tint.opacity(strength), tint.opacity(strength * 0.70), tint.opacity(0.14)
            ]), startPoint: .init(x: 0, y: elevation(0.62)), endPoint: .init(x: 0, y: horizon)))
        }
    }

    func banks() {
        if miniature && w < 180 { return }
        for right in [false, true] {
            let length = w * (right ? 0.178 : 0.215)
            let y = horizon + (compact ? -10 : right ? 2 : 10) * unit
            var bank = context
            bank.translateBy(x: right ? w : 0, y: y)
            bank.scaleBy(x: right ? -unit : unit, y: unit)
            let span = length / unit
            if !compact && !miniature {
                var reflection = bank
                reflection.scaleBy(x: 1, y: -0.56)
                reflection.opacity = light.dark ? 0.38 : 0.29
                forest(in: reflection, span: span, right: right)
            }
            if compact { bank.opacity = 0.62 }
            forest(in: bank, span: span, right: right)
        }
    }

    private func forest(in bank: GraphicsContext, span: CGFloat, right: Bool) {
        let dark = light.dark, seed = right ? 57 : 35
        let pine = Color(hex: dark ? 0x091D37 : 0x174E51)
        let grass = Color(hex: dark ? 0x28546C : 0x80A957)
        let house = span * 0.56
        // Collect all the little firs in one path for each plane.
        for row in 0...1 {
            var trees = Path()
            let count = Int(min(112, span / (row == 0 ? 5 : 10)))
            for i in 0..<count {
                let n = i + seed * row
                let f = (CGFloat(i) + scatter(n, seed)) / CGFloat(count)
                let x = span * f
                if !right && row == 1 && abs(x - house) < 33 { continue }
                let height = (row == 0 ? 22.0 : 15.0) + 78 * pow(scatter(n, seed + 1), 2)
                let size = height * (1 - f * 0.85) * (row == 0 ? 1.02 : 1.45)
                trees.addPath(fir(x: x, base: -3, height: size, seed: n))
            }
            let ink = row == 0 ? light.shore : pine
            bank.fill(trees, with: .linearGradient(Gradient(colors: [ink, ink.opacity(row == 0 ? 0.38 : 0.88)]),
                      startPoint: .init(x: 0, y: -75), endPoint: .zero))
        }
        bank.fill(polygon([(0, -21), (span * 0.34, -14), (span * 0.69, -10), (span, -1), (span * 0.62, 2), (0, 2)]),
                  with: .color(pine))
        for i in 0..<36 {
            let t = scatter(i, seed), x = t * span
            let radius = (5 + 14 * scatter(i, 88)) * (1 - t * 0.77)
            let y = -radius - 3
            let shrub = Path(ellipseIn: .init(x: x - radius, y: y, width: radius * 2, height: -y))
            bank.fill(shrub, with: .color((i % 3 == 0 ? grass : light.shore).opacity(0.72)))
        }
        bank.stroke(Path(ellipseIn: .init(x: -span, y: -2, width: 2 * span, height: 3)),
                    with: .color(light.haze.opacity(0.72)), lineWidth: 1)
        if !right { cabin(in: bank, at: house) }
    }

    private func fir(x: CGFloat, base: CGFloat, height: CGFloat, seed: Int) -> Path {
        var tree = Path()
        tree.move(to: .init(x: x, y: base - height))
        let tiers = height > 44 ? 10 : 5
        for side: CGFloat in [1, -1] {
            for i in 1...tiers {
                let level = side > 0 ? i : tiers + 1 - i
                let t = CGFloat(level) / CGFloat(tiers)
                let y = base - height * (1 - t * 0.96)
                let dx = height * (0.045 + t * 0.14) * (0.73 + scatter(level, seed) * 0.42) * side
                let tip = CGPoint(x: x + dx, y: y)
                let inner = CGPoint(x: x + dx * 0.37, y: y - height * 0.064)
                tree.addLine(to: side > 0 ? tip : inner)
                tree.addLine(to: side > 0 ? inner : tip)
            }
            if side > 0 { tree.addLine(to: .init(x: x, y: base)) }
        }
        tree.closeSubpath()
        return tree
    }

    /// Light in the cabin windows at night gives the lake a human scale.
    private func cabin(in bank: GraphicsContext, at x: CGFloat) {
        var c = bank
        c.translateBy(x: x, y: -4)
        let trim = Color(hex: light.dark ? 0x0E182B : 0x673E32)
        let wall = Color(hex: light.dark ? 0x34435A : 0xFFDC90)
        let tile = Color(hex: light.dark ? 0x984B46 : 0xDC5734)
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ tint: Color) {
            c.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(tint))
        }
        box(-18, -36, 5, 14, trim)
        box(-19, -37, 7, 3, tile)
        box(-28, -19, 54, 19, trim)
        c.fill(polygon([(-3, -18), (12, -34), (26, -18), (26, 0), (-3, 0)]), with: .color(wall))
        c.fill(polygon([(-33, -16), (-18, -34), (13, -34), (-2, -16)]), with: .color(tile))
        c.fill(polygon([(-6, -16), (12, -36), (30, -16), (26, -16), (12, -30), (0, -16)]), with: .color(trim))
        box(-18, -35, 31, 2, Color(hex: 0xFFD5A3))
        box(8, -12, 8, 12, trim)
        box(-32, -1, 62, 2, trim)
        for left: CGFloat in [-24, -13, 0, 18] {
            let lit = light.dark || light.moon > 0
            box(left, -13, 6, 8, trim)
            box(left + 1, -12, 4, 6, lit ? Color(hex: 0xFFDA7E) : Color(hex: 0xFFF6D6))
            if lit {
                let p = CGPoint(x: left + 3, y: -9)
                c.fill(circle(p, 13), with: .radialGradient(Gradient(colors: [
                    Color.orange.opacity(0.70), .orange.opacity(0)
                ]), center: p, startRadius: 0, endRadius: 13))
            }
        }
    }

    private func polygon(_ points: Profile) -> Path {
        var path = Path()
        path.addLines(points.map { .init(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    /// Rushes and little flowers at the two bottom corners. Keep the middle
    /// open even in Split View so the privacy button never sits on the leaves.
    func meadow() {
        for right in [false, true] {
            let seed = right ? 17 : 31
            var c = context
            c.translateBy(x: right ? w : 0, y: h + 6)
            let scale = unit * (right ? 0.86 : 1)
            c.scaleBy(x: right ? -scale : scale, y: scale)
            for plane in 0..<3 {
                var blades = Path()
                for i in 0..<54 {
                    let n = i + plane * 54
                    let t = scatter(n, seed)
                    let x = t * 230, dx = (scatter(n, 5) - 0.35) * 84
                    let length = (12 + 146 * pow(1 - t, 1.9)) * (0.50 + scatter(n, 32) * 0.65)
                    let y = -length * (1 - CGFloat(plane) * 0.22)
                    let width = (4 + scatter(n, 7) * 22) * (1 - t * 0.64)
                    blades.move(to: .init(x: x - width, y: 0))
                    blades.addQuadCurve(to: .init(x: x + dx, y: y), control: .init(x: x - width, y: 0.7 * y))
                    blades.addQuadCurve(to: .init(x: x + width, y: 0), control: .init(x: x + width, y: 0.44 * y))
                }
                let tint = [Color(hex: 0x70AB76), Color(hex: 0x278773), Color(hex: 0x145F60)][plane]
                let night = [Color(hex: 0x35637A), Color(hex: 0x153E58), Color(hex: 0x091934)][plane]
                let color = light.dark ? night : tint
                c.fill(blades, with: .linearGradient(Gradient(colors: [color.opacity(0.52), color]),
                       startPoint: .init(x: 0, y: -144), endPoint: .zero))
            }
            for i in 0..<13 {
                let t = scatter(i, seed)
                let x = t * 179, dx = (scatter(i, 56) - 0.36) * 40
                let y = -(20 + (1 - t) * (32 + scatter(i, 47) * 88))
                let r = 3.3 + 4.2 * scatter(i, 16)
                var stem = Path()
                stem.move(to: .init(x: x, y: 0))
                stem.addQuadCurve(to: .init(x: x + dx, y: y), control: .init(x: x, y: y * 0.72))
                c.stroke(stem, with: .color(Color(hex: light.dark ? 0x3D7784 : 0x20725A)), lineWidth: 1.6)
                var petals = c
                petals.translateBy(x: x + dx, y: y)
                petals.rotate(by: .radians(dx * 0.03))
                petals.scaleBy(x: 1, y: 0.58 + 0.42 * scatter(i, 18))
                let white = Color(hex: light.dark ? 0xA8CCE0 : 0xFFFEEC)
                let tint = i % 3 == 1 ? Color(hex: light.dark ? 0xE4AC6C : 0xFFB435) : white
                for _ in 0..<7 {
                    let leaf = CGRect(x: -0.33 * r, y: -r, width: 0.66 * r, height: r)
                    petals.fill(Path(ellipseIn: leaf), with: .color(tint))
                    petals.rotate(by: .radians(2 * .pi / 7))
                }
                petals.fill(circle(.zero, r * 0.41), with: .color(Color(hex: 0xF79332)))
            }
        }
    }
}
