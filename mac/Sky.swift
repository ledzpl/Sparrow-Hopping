import SwiftUI

/// The same lake at the current local time, or at the start of a saved meeting.
/// The artwork is drawn at the window's resolution and never needs location access.
struct Sky: View {
    enum Style { case welcome, ribbon, wash, miniature }
    /// An hour of the sun's day for pictures and tests, whatever the season.
    static var fixedHour: Int?
    var style: Style = .welcome
    var date: Date?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.watched) private var watched
    /// Seconds of weather so far, and when it last began to move. It stops with the
    /// window and goes on from the same place, so the clouds never jump.
    @ViewState private var drifted = 0.0
    @ViewState private var moving: Date?

    var body: some View {
        Group {
            if let date {
                scene(at: Daylight.hour(of: date))
            } else if let hour = Self.fixedHour {
                scene(at: Double(hour))
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { time in scene(at: Daylight.hour(of: time.date)) }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Whether a meeting began under the moon.
    static func night(_ date: Date) -> Bool {
        let hour = Daylight.hour(of: date)
        return hour < 5 || hour >= 20
    }

    private func scene(at hour: Double) -> some View {
        let light = Daylight(hour: hour, dark: scheme == .dark)
        let style = style
        // Clouds and glints drift only in front of someone who is looking.
        let resting = still || !watched
        return ZStack {
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let lake = Lake(context: context, size: size, light: light, style: style)
                lake.land()
                if style != .welcome { lake.weather(0) }
            }
            if style == .welcome {
                // Only the weather is drawn again. The land stays as it was painted.
                TimelineView(.animation(minimumInterval: 1.0 / 12, paused: resting)) { time in
                    let drift = drifted + max(0, moving.map { time.date.timeIntervalSince($0) } ?? 0)
                    Canvas { context, size in
                        guard size.width > 0, size.height > 0 else { return }
                        Lake(context: context, size: size, light: light, style: style).weather(drift)
                    }
                }
                .onChange(of: resting, initial: true) { _, rest in
                    let now = Date()
                    if rest {
                        drifted += max(0, moving.map { now.timeIntervalSince($0) } ?? 0)
                        moving = nil
                    } else {
                        moving = now
                    }
                }
            }
        }
        .opacity(contrast == .increased && style != .miniature ? 0.35 : 1)
    }
}

/// The colors of one moment. Hours are those of a day in which the sun rises at
/// half past five and sets at half past seven, so the same hour looks the same
/// in every season.
struct Daylight {
    let dark: Bool
    let hour: Double
    /// From 0 with the sun on the horizon to 1 at midday.
    let height: CGFloat
    /// How much of the moon shows, from 0 to 1.
    let moon: Double
    let zenith, haze, glow, ridge, shore: Color

    private static let rise = 5.5, set = 19.5

    // Zenith, haze near the horizon, sun or moon, far ridges and wooded shore.
    private static let pale: [(Double, [UInt32])] = [
        (4.5, [0x93ABDB, 0xFFE4DB, 0xFFF0C3, 0x747EAF, 0x254871]),
        (6, [0x9FAAE4, 0xFFCC9B, 0xFF9C5F, 0x927695, 0x405788]),
        (7.5, [0x8EC7EE, 0xFFE1AF, 0xFFBD66, 0x787DA2, 0x2C6B75]),
        (10.5, [0x79C6EC, 0xFFF2CE, 0xFFCF56, 0x497EA7, 0x186763]),
        (15.5, [0x79C6EC, 0xFFF2CE, 0xFFCF56, 0x497EA7, 0x186763]),
        (17.5, [0x9FBAEA, 0xFFD7A9, 0xFFA855, 0x7C76A6, 0x355A78]),
        (19, [0xB69FD8, 0xFFBA94, 0xFF804C, 0x9274A0, 0x424E7C]),
        (20.5, [0x93ABDB, 0xFFE4DB, 0xFFF0C3, 0x747EAF, 0x254871])
    ]
    private static let deep: [(Double, [UInt32])] = [
        (4.5, [0x101735, 0x796AB0, 0xFFE1AC, 0x343F80, 0x0B254B]),
        (6, [0x181A40, 0xCB7D8A, 0xFFF2CD, 0x525591, 0x1D2D53]),
        (7.5, [0x0F234B, 0xB78CB5, 0xFFE7BC, 0x405995, 0x0F3054]),
        (10.5, [0x0D1C40, 0x639CC4, 0xFFE5AE, 0x244A82, 0x0D3650]),
        (15.5, [0x0D1C40, 0x639CC4, 0xFFE5AE, 0x244A82, 0x0D3650]),
        (17.5, [0x181D49, 0xB487A3, 0xFFD699, 0x4C5486, 0x183357]),
        (19, [0x211B49, 0xD6778A, 0xFFD19A, 0x5A4A82, 0x252F54]),
        (20.5, [0x101735, 0x796AB0, 0xFFE1AC, 0x343F80, 0x0B254B])
    ]

    init(hour: Double, dark: Bool) {
        self.dark = dark
        self.hour = hour
        let keys = dark ? Self.deep : Self.pale
        let next = keys.firstIndex { $0.0 >= hour } ?? keys.count - 1
        let a = keys[max(next - 1, 0)], b = keys[next]
        let t = b.0 > a.0 ? min(1, max(0, (hour - a.0) / (b.0 - a.0))) : 0
        func mix(_ i: Int) -> Color {
            func part(_ shift: UInt32) -> Double {
                let x = Double(a.1[i] >> shift & 255), y = Double(b.1[i] >> shift & 255)
                return (x + (y - x) * t) / 255
            }
            return Color(.sRGB, red: part(16), green: part(8), blue: part(0))
        }
        zenith = mix(0)
        haze = mix(1)
        glow = mix(2)
        ridge = mix(3)
        shore = mix(4)
        height = CGFloat(max(0, sin(.pi * (hour - Self.rise) / (Self.set - Self.rise))))
        // The moon comes out during the hour after sunset and leaves in the hour before sunrise.
        moon = dark ? 1 : min(1, max(0, hour < 12 ? Self.rise - hour : hour - Self.set))
    }

    /// No location is read. The length of the day follows the calendar at a middle
    /// latitude, north or south of the equator as the time zone suggests.
    static func hour(of date: Date, in zone: TimeZone = .current) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let clock = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
        let day = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let southern = ["Australia/", "Pacific/Auckland", "America/Sao_Paulo", "America/Argentina/", "America/Buenos_Aires",
                        "America/Santiago", "America/Montevideo", "Africa/Johannesburg"].contains { zone.identifier.hasPrefix($0) }
        let tilt = -23.44 * cos(2 * .pi * (day + 10) / 365) * (southern ? -1 : 1) * .pi / 180
        let half = acos(min(1, max(-1, -tan(37 * .pi / 180) * tan(tilt)))) * 12 / .pi
        let noon = 12.5 + zone.daylightSavingTimeOffset(for: date) / 3600
        if clock < noon - half { return max(0, rise - (noon - half - clock)) }
        if clock > noon + half { return min(24, set + (clock - noon - half)) }
        return rise + (set - rise) * (clock - noon + half) / (2 * half)
    }
}

/// Fine paper under the whole picture, so that wide gradients do not band and
/// the lake shares the tooth of the pencil on the birds.
private enum Paper {
    static let grain: Image = {
        let side = 128
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        var state: UInt32 = 0x2F6E2B1
        for i in 0..<side * side {
            state = state &* 1_664_525 &+ 1_013_904_223
            let tone = UInt8(96 + (state >> 24) / 4)
            for part in 0..<3 { bytes[i * 4 + part] = tone }
        }
        let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
                            shouldInterpolate: false, intent: .defaultIntent)!
        return Image(decorative: image, scale: 1)
    }()
}

/// Each ridge is a single continuous silhouette. Detail is kept at the sides
/// so that faces, text and keyboard focus always have quiet space behind them.
struct Lake {
    let context: GraphicsContext
    let size: CGSize
    let light: Daylight
    let style: Sky.Style
    var miniature: Bool { style == .miniature }
    var compact: Bool { style == .ribbon }
    var w: CGFloat { size.width }
    var h: CGFloat { size.height }
    var horizon: CGFloat { h * (miniature ? 0.83 : compact ? 0.67 : 0.452) }
    var unit: CGFloat { min(w / 1024, horizon / 335) }
    var full: Path { Path(CGRect(origin: .zero, size: size)) }
    private var radius: CGFloat { (miniature ? 40 : 32) * unit }

    /// The moon keeps its place. The sun climbs until midday and sets behind the far ridge.
    private func disc(moon: Bool) -> CGPoint {
        // Morning and evening covers are distinguishable without reading the title.
        let coverX: CGFloat = light.hour < 12 ? 0.11 : 0.89
        let x: CGFloat = miniature ? coverX : compact ? (w < 810 ? 0.92 : 0.85) : 0.806
        let lift = moon ? 0.91 : light.height
        let y = compact ? 0.475 : miniature ? 0.40 - 0.19 * lift : 0.78 - 0.43 * lift
        return CGPoint(x: w * x, y: horizon * y)
    }

    func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    func scatter(_ index: Int, _ seed: Int) -> CGFloat {
        let value = sin(CGFloat(index * 131 + seed) * 12.9898) * 43758.5453
        return value - floor(value)
    }

    // The window, thin header and small meeting covers share one landscape.
    // Only the large illustration has a near bank and moving weather.
    func land() {
        if style == .wash {
            context.fill(full, with: .linearGradient(Gradient(colors: [light.zenith.opacity(0.22), .canvas]),
                         startPoint: .zero, endPoint: .init(x: 0, y: h)))
            return
        }
        let top = compact ? 0.52 : 1.0
        context.fill(full, with: .color(light.dark ? .canvas : .white))
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: light.zenith.opacity(top), location: 0),
            .init(color: light.zenith.opacity(top * (light.dark ? 0.88 : 0.42)), location: 0.54),
            .init(color: light.haze.opacity(light.dark ? 0.85 : 1), location: 0.98)
        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        if light.dark && !miniature {
            glow(at: .init(x: w * 0.22, y: horizon * 0.56), radius: horizon * 0.88,
                 tint: Color(hex: 0x388BBD).opacity(0.26))
        }
        let peaks = summits()
        var sky = context
        sky.clip(to: peaks, options: .inverse)
        stars(in: sky)
        sunlight(sky)
        mountains(peaks)
        if !compact { water() }
        banks()
        if style == .welcome {
            // Leave a quiet patch of water where the welcome and the controls sit.
            var mist = context
            mist.translateBy(x: w / 2, y: horizon + (h - horizon) * 0.53)
            mist.scaleBy(x: max(1, w * 0.59), y: max(1, (h - horizon) * 0.82))
            let tint = light.dark ? Color.canvas : Color(hex: 0xFFFDF5)
            mist.fill(circle(.zero, 1), with: .radialGradient(Gradient(stops: [
                .init(color: tint, location: 0), .init(color: tint.opacity(0.93), location: 0.58),
                .init(color: tint.opacity(0), location: 1)
            ]), center: .zero, startRadius: 0, endRadius: 1))
            meadow()
        }
        guard !miniature else { return }
        var paper = context
        paper.blendMode = .softLight
        paper.opacity = light.dark ? 0.30 : 0.42
        paper.fill(full, with: .tiledImage(Paper.grain))
    }

    func glow(at p: CGPoint, radius: CGFloat, tint: Color) {
        context.fill(circle(p, radius), with: .radialGradient(Gradient(colors: [tint, tint.opacity(0)]),
                     center: p, startRadius: 0, endRadius: radius))
    }

    private func stars(in context: GraphicsContext, at time: Double? = nil) {
        guard light.moon > 0, !miniature || w > 180 else { return }
        let count = miniature ? 36 : compact ? 46 : 116
        let moon = disc(moon: true)
        for i in 0..<count {
            let x = scatter(i, 71) * w, y = scatter(i, 211) * horizon * 0.72
            guard miniature || y > 45 || (x > 260 && x < w - 180), hypot(x - moon.x, y - moon.y) > radius * 1.23 else { continue }
            var shine = 0.30 + scatter(i, 733) * 0.56
            if let time {
                guard i % 3 == 0, y < horizon * 0.38 else { continue }
                shine = 0.52 * max(0, sin(time * (0.6 + scatter(i, 5) * 0.9) + scatter(i, 9) * 6.28))
            }
            let size = (0.50 + 1.07 * pow(scatter(i, 3), 2)) * unit
            let point = CGPoint(x: x, y: y)
            let tint = Color.white.opacity(shine * light.moon)
            if i % 12 == 0 {
                let rays = size * 5
                glow(at: point, radius: rays * 1.8, tint: tint.opacity(0.27))
                sparkle(x: x, y: y, length: rays, color: tint)
            }
            context.fill(circle(point, size), with: .color(tint))
        }
    }

    private func sparkle(x: CGFloat, y: CGFloat, length: CGFloat, color: Color) {
        var path = Path()
        path.move(to: .init(x: x, y: y - length))
        for (dx, dy) in [(0.74, 0.0), (0, 1.0), (-0.74, 0), (0, -1.0)] {
            path.addQuadCurve(to: .init(x: x + dx * length, y: y + dy * length), control: .init(x: x, y: y))
        }
        context.fill(path, with: .color(color))
    }

    private func sunlight(_ beyond: GraphicsContext) {
        let sun = 1 - light.moon
        if sun > 0 {
            let low = 1 - light.height, p = disc(moon: false)
            let r = radius * (1 + 0.14 * low)
            // The glow spreads along the horizon as the sun comes down.
            var bloom = context
            bloom.opacity = sun
            bloom.translateBy(x: p.x, y: p.y)
            bloom.scaleBy(x: 1 + 0.9 * low, y: 1)
            bloom.fill(circle(.zero, r * 6.6), with: .radialGradient(Gradient(colors: [
                light.glow.opacity(0.92), light.glow.opacity(0.30), light.glow.opacity(0)
            ]), center: .zero, startRadius: 0, endRadius: r * 6.6))
            var air = beyond
            air.opacity = sun
            air.fill(circle(p, r * 1.9), with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .white.opacity(0)]),
                     center: p, startRadius: r * 0.9, endRadius: r * 1.9))
            air.fill(circle(p, r), with: .linearGradient(Gradient(colors: [.white, light.glow]),
                     startPoint: .init(x: p.x, y: p.y - r * 0.4), endPoint: .init(x: p.x, y: p.y + 1.7 * r)))
        }
        guard light.moon > 0 else { return }
        let p = disc(moon: true), r = radius
        var air = beyond
        air.opacity = light.moon
        air.fill(circle(p, r * 4.2), with: .radialGradient(Gradient(colors: [
            light.glow.opacity(0.32), light.glow.opacity(0.085), light.glow.opacity(0)
        ]), center: p, startRadius: 0, endRadius: r * 4.2))
        let box = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        // The rest of the moon shows faintly, lit by the earth.
        air.fill(Path(ellipseIn: box), with: .color(.white.opacity(light.dark ? 0.045 : 0.22)))
        let crescent = Path(ellipseIn: box).subtracting(Path(ellipseIn: box.offsetBy(dx: -0.56 * r, dy: -0.42 * r)))
        air.fill(crescent, with: .linearGradient(Gradient(colors: [.white, light.glow]),
                 startPoint: .init(x: p.x, y: box.minY), endPoint: .init(x: p.x, y: box.maxY + r)))
    }


    private func water() {
        let lake = Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        let deep = light.dark
        let foot = CGPoint(x: 0, y: horizon)
        let surface = deep ? Color(hex: 0x1C3B53) : Color(hex: 0xB4E2DB)
        let pool = deep ? Color(hex: 0x10253D) : Color(hex: 0x96CAD4)
        context.fill(lake, with: .linearGradient(Gradient(stops: [
            .init(color: light.haze, location: 0),
            .init(color: surface, location: 0.29),
            .init(color: pool, location: 1)
        ]), startPoint: foot, endPoint: .init(x: 0, y: h)))
        var mirror = context
        mirror.clip(to: lake)
        mirror.translateBy(x: 0, y: horizon)
        mirror.scaleBy(x: 1, y: -0.53)
        mirror.translateBy(x: 0, y: -horizon)
        mirror.opacity = deep ? 0.40 : 0.27
        hills(in: mirror)
        let x = disc(moon: light.moon > 0.5).x
        let shine = CGPoint(x: x, y: horizon)
        context.fill(lake, with: .radialGradient(Gradient(colors: [
            light.glow.opacity(deep ? 0.20 : 0.55), light.glow.opacity(0)
        ]), center: shine, startRadius: 0, endRadius: 184 * unit))
        let seam = CGRect(x: 0, y: horizon - unit, width: w, height: max(1, 1.7 * unit))
        context.fill(Path(seam), with: .color(.white.opacity(deep ? 0.26 : 0.9)))
    }

    // MARK: Weather

    func weather(_ time: Double) {
        guard style != .wash else { return }
        if miniature {
            if w > 180 {
                // A still view from that hour, even when the app is active.
                clouds(light.hour * 37)
                glitter(light.hour)
            }
            return
        }
        clouds(time)
        if compact {
            context.fill(full, with: .linearGradient(Gradient(stops: [
                .init(color: .canvas.opacity(0), location: 0),
                .init(color: .canvas.opacity(0.20), location: 0.54),
                .init(color: .canvas, location: 1)
            ]), startPoint: .init(x: 0, y: horizon * 0.67), endPoint: .init(x: 0, y: horizon + 2)))
        } else {
            stars(in: context, at: time)
            ripples(time)
            glitter(time)
        }
    }

    /// A few banks of cumulus, with a bright top and a long, feathered underside.
    private static let cloud = Path { path in
        path.move(to: .init(x: -124, y: 1))
        path.addQuadCurve(to: .init(x: -76, y: -4), control: .init(x: -110, y: -2))
        path.addQuadCurve(to: .init(x: -51, y: -9), control: .init(x: -70, y: -13))
        path.addCurve(to: .init(x: -25, y: -21), control1: .init(x: -50, y: -17), control2: .init(x: -38, y: -25))
        path.addCurve(to: .init(x: 27, y: -15), control1: .init(x: -14, y: -49), control2: .init(x: 17, y: -39))
        path.addQuadCurve(to: .init(x: 50, y: -11), control: .init(x: 40, y: -23))
        path.addQuadCurve(to: .init(x: 72, y: -5), control: .init(x: 67, y: -15))
        path.addQuadCurve(to: .init(x: 115, y: 0), control: .init(x: 90, y: -5))
        path.addQuadCurve(to: .init(x: -124, y: 1), control: .init(x: -5, y: 8))
    }

    private func clouds(_ time: Double) {
        let tint = light.dark ? light.haze : Color.white
        let strength = (light.dark ? 0.145 : 0.88) * (compact ? 0.58 : 1)
        let banks = [(0.022, 0.36, 1.36, 1.6), (0.125, 0.37, 0.94, 0.76),
                     (0.35, 0.23, 0.87, 0.58), (0.994, 0.41, 1.29, 1.51), (0.655, 0.392, 0.56, 0.29)]
        for (i, bank) in banks.enumerated() {
            let length = 140 * bank.2 * unit, span = w + 2 * length
            let drift = time * unit * (0.9 + 0.65 * scatter(i, 2))
            let x = (bank.0 * w + length + drift).truncatingRemainder(dividingBy: span) - length
            var sky = context
            sky.translateBy(x: x, y: horizon * bank.1)
            sky.scaleBy(x: bank.2 * unit * (i % 2 == 0 ? 1 : -1), y: bank.3 * unit)
            sky.fill(Self.cloud, with: .linearGradient(Gradient(colors: [tint.opacity(strength), tint.opacity(strength * 0.17)]),
                     startPoint: .init(x: 0, y: -30), endPoint: .init(x: 0, y: 7)))
            if i == 2 || i == 3 {
                sky.fill(Path(ellipseIn: CGRect(x: -73, y: 7, width: 155, height: 2)), with: .color(tint.opacity(strength * 0.48)))
            }
        }
    }

    /// In Split View the reflection can fall under the microphone instructions.
    /// Keep the glints on the far bank and fade them as they approach the text.
    private func gleam(at point: CGPoint) -> CGFloat {
        guard !miniature else { return 1 }
        let side = (abs(point.x - w / 2) - 216) / 86
        let bank = 1 - (point.y - horizon) / 26
        return min(1, max(0, side, bank))
    }

    /// Light on the ripples, away from the middle.
    private func ripples(_ time: Double) {
        for i in 0..<158 {
            let t = scatter(i, 3), x = scatter(i, 34) * w
            guard abs(x - w / 2) > w * 0.28, t < 0.83 else { continue }
            // Nearer ripples are longer, further apart and fainter.
            let length = (8 + 85 * scatter(i, 83)) * unit * (1 + 1.6 * t)
            let rect = CGRect(x: x - length / 2, y: horizon + t * t * (h - horizon), width: length, height: (1 + t * 2.6) * unit)
            let shimmer = 0.72 + 0.28 * sin(time * (0.5 + scatter(i, 7)) + scatter(i, 11) * 6.28)
            let strength = gleam(at: .init(x: x, y: rect.midY))
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity((light.dark ? 0.12 : 0.52) * (1 - 0.72 * t) * shimmer * strength)))
        }
    }

    /// A path of light on the water below the sun or the moon. It is brighter when the sun is low.
    private func glitter(_ time: Double) {
        let sunny = 1 - light.moon
        for (moon, amount) in [(false, sunny * (0.55 + 0.45 * (1 - light.height))), (true, light.moon * 0.88)] where amount > 0 {
            let x = disc(moon: moon).x
            for i in 0..<34 {
                let t = (CGFloat(i) + scatter(i, 19)) / 34
                let length = (10 + 64 * t) * unit * (0.45 + scatter(i, 23))
                let rect = CGRect(x: x + (scatter(i, 29) - 0.5) * (12 + 64 * t) * unit - length / 2,
                                  y: horizon + (2 + 150 * pow(t, 1.45)) * unit, width: length, height: (1 + 1.7 * t) * unit)
                let shimmer = 0.6 + 0.4 * sin(time * (1.1 + scatter(i, 31)) + scatter(i, 37) * 6.28)
                let tint = moon || light.dark ? light.glow : Color.white
                let strength = gleam(at: .init(x: rect.midX, y: rect.midY))
                context.fill(Path(ellipseIn: rect), with: .color(tint.opacity((moon ? 0.75 : 0.98) * pow(1 - t, 0.75) * shimmer * amount * strength)))
            }
        }
        guard !miniature else { return }
        for i in 0..<15 {
            let edge = scatter(i, 14) * 0.21
            let x = w * (i % 2 == 0 ? edge : 1 - edge)
            let y = horizon + (h - horizon) * (0.12 + scatter(i, 9) * 0.56)
            let shine = max(0, sin(time * 0.92 + scatter(i, 13) * .pi * 2))
            let strength = gleam(at: .init(x: x, y: y))
            sparkle(x: x, y: y, length: unit * (2 + 5 * shine), color: .white.opacity(shine * 0.93 * strength))
        }
    }
}
