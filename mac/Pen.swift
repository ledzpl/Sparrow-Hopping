import SwiftUI

/// Turns clean geometry into something drawn by hand: uneven pressure, a slight
/// tremor, tapered ends, and outlines that do not quite meet where they started.
enum Pen {
    /// Evenly spaced points along each part of a path.
    private static func trace(_ path: Path) -> [(points: [CGPoint], closed: Bool)] {
        var parts: [(points: [CGPoint], closed: Bool)] = []
        var raw: [CGPoint] = []
        func finish(closed: Bool) {
            if raw.count > 1 { parts.append((spaced(closed ? raw + [raw[0]] : raw), closed)) }
            raw = []
        }
        path.forEach { element in
            switch element {
            case .move(let p):
                finish(closed: false)
                raw = [p]
            case .line(let p): raw.append(p)
            case .quadCurve(let p, let c):
                guard let a = raw.last else { return }
                for i in 1...16 {
                    let t = CGFloat(i) / 16, u = 1 - t
                    raw.append(CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * p.x,
                                       y: u * u * a.y + 2 * u * t * c.y + t * t * p.y))
                }
            case .curve(let p, let c, let d):
                guard let a = raw.last else { return }
                for i in 1...20 {
                    let t = CGFloat(i) / 20, u = 1 - t
                    let k = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                    raw.append(CGPoint(x: k.0 * a.x + k.1 * c.x + k.2 * d.x + k.3 * p.x,
                                       y: k.0 * a.y + k.1 * c.y + k.2 * d.y + k.3 * p.y))
                }
            case .closeSubpath: finish(closed: true)
            }
        }
        finish(closed: false)
        return parts
    }

    private static func spaced(_ raw: [CGPoint], step: CGFloat = 1.3) -> [CGPoint] {
        var result = [raw[0]]
        var left = step
        for (a, b) in zip(raw, raw.dropFirst()) {
            let length = hypot(b.x - a.x, b.y - a.y)
            var at = left
            while at < length {
                result.append(CGPoint(x: a.x + (b.x - a.x) * at / length, y: a.y + (b.y - a.y) * at / length))
                at += step
            }
            left = at - length
        }
        if let last = raw.last { result.append(last) }
        return result
    }

    /// Depends on the position, so a fill and its outline tremble together.
    private static func shake(_ p: CGPoint, _ seed: CGFloat, _ amount: CGFloat) -> CGPoint {
        CGPoint(x: p.x + amount * (sin(p.y * 0.29 + seed) + 0.55 * sin(p.x * 0.47 + p.y * 0.71 + seed * 2.1)),
                y: p.y + amount * (sin(p.x * 0.26 + seed * 1.7) + 0.55 * sin(p.x * 0.67 - p.y * 0.43 + seed)))
    }

    static func shape(_ path: Path, seed: CGFloat, tremor: CGFloat = 0.6) -> Path {
        Path { result in
            for part in trace(path) {
                result.addLines(part.points.map { shake($0, seed, tremor) })
                result.closeSubpath()
            }
        }
    }

    /// One filled ribbon per stroke, so the width can follow the pressure.
    static func line(_ path: Path, width: CGFloat, seed: CGFloat, tremor: CGFloat = 0.6) -> Path {
        Path { result in
            for part in trace(path) {
                var points = part.points.map { shake($0, seed, tremor) }
                if part.closed {
                    // Run a little past the start, drifting off the first line.
                    for (i, p) in points.prefix(7).enumerated() {
                        points.append(CGPoint(x: p.x + CGFloat(i) * 0.16, y: p.y - CGFloat(i) * 0.2))
                    }
                }
                guard points.count > 1 else { continue }
                let taper = min(CGFloat(points.count) * 0.3, 5)
                var left: [CGPoint] = [], right: [CGPoint] = []
                for i in points.indices {
                    let a = points[max(i - 1, 0)], b = points[min(i + 1, points.count - 1)]
                    let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
                    let n = CGFloat(i)
                    let end = min(n, CGFloat(points.count - 1) - n)
                    let pressure = 0.95 + 0.27 * sin(n * 0.17 + seed * 3 + points[0].x) + 0.13 * sin(n * 0.61 + seed)
                    let half = width / 2 * pressure * (0.4 + 0.6 * min(1, end / taper))
                    let dx = -(b.y - a.y) / length * half, dy = (b.x - a.x) / length * half
                    left.append(CGPoint(x: points[i].x + dx, y: points[i].y + dy))
                    right.append(CGPoint(x: points[i].x - dx, y: points[i].y - dy))
                }
                result.addLines(left + right.reversed())
                result.closeSubpath()
            }
        }
    }

    /// Back-and-forth pencil strokes across a rectangle.
    static func hatch(_ box: CGRect, gap: CGFloat, width: CGFloat, seed: CGFloat) -> Path {
        var lines = Path()
        var x = box.minX - box.height * 0.6, i: CGFloat = 0
        while x < box.maxX {
            let slip = 1.2 * sin(i * 2.3 + seed)
            lines.move(to: CGPoint(x: x + slip, y: box.maxY + 1))
            lines.addLine(to: CGPoint(x: x + box.height * 0.6 - slip, y: box.minY - 1))
            x += gap * (1 + 0.35 * sin(i * 1.7))
            i += 1
        }
        return line(lines, width: width, seed: seed, tremor: 0.5)
    }
}

/// The wire, drawn in one go across the window.
struct PenWire: View {
    var sag: CGFloat = 0
    var body: some View {
        Canvas { context, size in
            let wire = Path { p in
                p.move(to: CGPoint(x: -4, y: 6))
                p.addQuadCurve(to: CGPoint(x: size.width + 4, y: 6), control: CGPoint(x: size.width / 2, y: 6 + sag * 2))
            }
            // A slower tremor than the birds: scale the path down, shake it, scale it back.
            let k: CGFloat = 5
            let small = wire.applying(CGAffineTransform(scaleX: 1 / k, y: 1 / k))
            context.scaleBy(x: k, y: k)
            context.fill(Pen.line(small, width: 2.3 / k, seed: 1, tremor: 0.12), with: .color(.wire))
        }.frame(height: sag + 14).allowsHitTesting(false).accessibilityHidden(true)
    }
}
