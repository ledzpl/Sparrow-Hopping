import SwiftUI

/// The sky behind the wire follows the time of day outside the meeting room.
struct Sky: View {
    /// Fixed for pictures and tests. Nil uses the clock.
    static var fixedHour: Int?
    @Environment(\.colorScheme) private var scheme

    static func colors(hour: Int, dark: Bool) -> [Color] {
        let pair: (UInt32, UInt32)
        switch hour {
        case 5..<9: pair = dark ? (0x1A2230, 0x35303A) : (0xDCE8F4, 0xFCEBDD)
        case 9..<17: pair = dark ? (0x16212A, 0x24343D) : (0xD3E6F3, 0xF1F7F9)
        case 17..<20: pair = dark ? (0x1D2033, 0x3C3047) : (0xDEE2F3, 0xFCE2CF)
        default: pair = dark ? (0x10151F, 0x1E2733) : (0xD6DEED, 0xEDEFF5)
        }
        return [Color(hex: pair.0), Color(hex: pair.1)]
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 600)) { time in
            let hour = Self.fixedHour ?? Calendar.current.component(.hour, from: time.date)
            LinearGradient(colors: Self.colors(hour: hour, dark: scheme == .dark), startPoint: .top, endPoint: .bottom)
        }.accessibilityHidden(true)
    }
}

/// The page that lies under the sky.
struct Sheet: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Color.canvas, in: UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous))
    }
}

/// Clouds by day, a moon and stars by night, in the same pen as the birds.
struct SkyScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 600)) { time in
            let hour = Sky.fixedHour ?? Calendar.current.component(.hour, from: time.date)
            Canvas { context, size in draw(context, size, hour) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ hour: Int) {
        let dark = scheme == .dark
        let night = !(5..<20).contains(hour)
        let line = Color.wire.opacity(dark ? 0.5 : 0.42)
        let light = CGPoint(x: size.width * 0.865, y: 104)
        if night {
            let moon = Path(ellipseIn: CGRect(x: light.x - 27, y: light.y - 27, width: 54, height: 54))
                .subtracting(Path(ellipseIn: CGRect(x: light.x - 38, y: light.y - 34, width: 48, height: 48)))
            context.fill(Pen.shape(moon, seed: 2), with: .color(Color.marigold.opacity(dark ? 0.85 : 0.7)))
            context.fill(Pen.line(moon, width: 1.8, seed: 2), with: .color(line))
            for (i, star) in [(0.09, 92.0), (0.25, 152.0), (0.38, 88.0), (0.63, 96.0), (0.79, 172.0), (0.94, 206.0), (0.05, 226.0)].enumerated() {
                let c = CGPoint(x: size.width * star.0, y: star.1), r: CGFloat = i % 2 == 0 ? 5 : 3.5
                let cross = Path { p in
                    p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                    p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
                }
                context.fill(Pen.line(cross, width: 1.6, seed: CGFloat(i), tremor: 0.3), with: .color(line))
            }
        } else {
            let low = !(9..<17).contains(hour)
            let sun = CGPoint(x: light.x, y: low ? 150 : 100)
            let disc = Path(ellipseIn: CGRect(x: sun.x - 23, y: sun.y - 23, width: 46, height: 46))
            context.fill(Pen.shape(disc, seed: 4), with: .color((low ? Color(hex: 0xF3A06B) : .marigold).opacity(dark ? 0.7 : 0.75)))
            context.fill(Pen.line(disc, width: 1.8, seed: 4), with: .color(line))
            for i in 0..<9 {
                let a = CGFloat(i) / 9 * 2 * .pi + 0.2, inner: CGFloat = 32, outer: CGFloat = i % 2 == 0 ? 42 : 38
                let ray = Path { p in
                    p.move(to: CGPoint(x: sun.x + cos(a) * inner, y: sun.y + sin(a) * inner))
                    p.addLine(to: CGPoint(x: sun.x + cos(a) * outer, y: sun.y + sin(a) * outer))
                }
                context.fill(Pen.line(ray, width: 1.8, seed: CGFloat(i)), with: .color(line))
            }
        }
        cloud(context, CGPoint(x: size.width * 0.105, y: 146), 1, 1, line)
        cloud(context, CGPoint(x: size.width * 0.21, y: 86), 0.62, 5, line)
        if size.width > 960 { cloud(context, CGPoint(x: size.width * 0.72, y: 128), 0.7, 8, line) }
    }

    private func cloud(_ context: GraphicsContext, _ c: CGPoint, _ k: CGFloat, _ seed: CGFloat, _ line: Color) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + x * k, y: c.y + y * k) }
        let path = Path { p in
            p.move(to: at(-54, 16))
            p.addCurve(to: at(-38, -8), control1: at(-72, 12), control2: at(-62, -14))
            p.addCurve(to: at(2, -18), control1: at(-34, -36), control2: at(-8, -40))
            p.addCurve(to: at(36, -6), control1: at(16, -34), control2: at(40, -26))
            p.addCurve(to: at(50, 16), control1: at(60, -12), control2: at(68, 14))
            p.closeSubpath()
        }
        context.fill(Pen.shape(path, seed: seed), with: .color(.white.opacity(scheme == .dark ? 0.07 : 0.62)))
        context.fill(Pen.line(path, width: 1.8, seed: seed), with: .color(line))
    }
}
