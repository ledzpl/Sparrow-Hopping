import SwiftUI

/// The same lake at the current local time, or at the start of a saved meeting.
/// The artwork is drawn at the window's resolution and never needs location access.
struct Sky: View {
    enum Style { case welcome, ribbon, wash, miniature }
    /// An hour of the sun's day for pictures and tests, whatever the season.
    static var fixedHour: Int?
    var style: Style = .welcome
    var date: Date?
    /// Another place for the sun or the moon, as parts of the width and of the height above the horizon.
    var disc: UnitPoint?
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
        let style = style, place = disc
        // Clouds and glints drift only in front of someone who is looking.
        let resting = still || !watched || ProcessInfo.processInfo.isLowPowerModeEnabled
        return ZStack {
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let lake = Lake(context: context, size: size, light: light, style: style, place: place)
                lake.land()
                if style != .welcome { lake.weather(0) }
            }
            if style == .welcome {
                // Only the weather is drawn again. The land stays as it was painted.
                TimelineView(.animation(minimumInterval: 1.0 / 12, paused: resting)) { time in
                    let drift = drifted + max(0, moving.map { time.date.timeIntervalSince($0) } ?? 0)
                    Canvas { context, size in
                        guard size.width > 0, size.height > 0 else { return }
                        Lake(context: context, size: size, light: light, style: style, place: place).weather(drift)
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
private struct Daylight {
    let dark: Bool
    /// From 0 with the sun on the horizon to 1 at midday.
    let height: CGFloat
    /// How much of the moon shows, from 0 to 1.
    let moon: Double
    let zenith, haze, glow, ridge, shore: Color

    private static let rise = 5.5, set = 19.5

    // Zenith, haze near the horizon, sun or moon, far ridges and wooded shore.
    private static let pale: [(Double, [UInt32])] = [
        (4.5, [0xA7BDE1, 0xF7EBEE, 0xFFE4B4, 0x717FA4, 0x354F77]),
        (6, [0xC4CCEA, 0xFFDCC6, 0xFFBC8C, 0x9792B0, 0x566C8A]),
        (7.5, [0xD2DFEF, 0xFFF1DB, 0xFFD293, 0x8C97AB, 0x477975]),
        (10.5, [0xBFDEF2, 0xFFFAE9, 0xFFE495, 0x709DB0, 0x287774]),
        (15.5, [0xBFDEF2, 0xFFFAE9, 0xFFE495, 0x709DB0, 0x287774]),
        (17.5, [0xCDD3EB, 0xFFE8CC, 0xFFC27A, 0x8689A6, 0x4A6C80]),
        (19, [0xD4CCE6, 0xFFD9C8, 0xFFA975, 0x8C82A6, 0x566487]),
        (20.5, [0xA7BDE1, 0xF7EBEE, 0xFFE4B4, 0x717FA4, 0x354F77])
    ]
    private static let deep: [(Double, [UInt32])] = [
        (4.5, [0x101C33, 0x405277, 0xFFEAC4, 0x3D4F74, 0x1C3651]),
        (6, [0x1B2444, 0x8E5F66, 0xFFDDB5, 0x6B5C7C, 0x243450]),
        (7.5, [0x182941, 0x83605F, 0xFFE7BD, 0x6F627C, 0x223951]),
        (10.5, [0x12233C, 0x456579, 0xFFEAC4, 0x42647F, 0x1D5158]),
        (15.5, [0x12233C, 0x456579, 0xFFEAC4, 0x42647F, 0x1D5158]),
        (17.5, [0x1C2340, 0x7E6468, 0xFFDCAA, 0x54607A, 0x213C52]),
        (19, [0x201E3D, 0x976359, 0xFFD39A, 0x625774, 0x26324D]),
        (20.5, [0x101C33, 0x405277, 0xFFEAC4, 0x3D4F74, 0x1C3651])
    ]

    init(hour: Double, dark: Bool) {
        self.dark = dark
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
private struct Lake {
    let context: GraphicsContext
    let size: CGSize
    let light: Daylight
    let style: Sky.Style
    let place: UnitPoint?
    private var miniature: Bool { style == .miniature }
    private var compact: Bool { style == .ribbon }
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var horizon: CGFloat { h * (miniature ? 0.82 : compact ? 0.73 : 0.464) }
    private var unit: CGFloat { min(w / 1024, horizon / 335) }
    private var full: Path { Path(CGRect(origin: .zero, size: size)) }
    private var radius: CGFloat { (miniature ? 38 : 29) * unit }

    // Far to near. The last one is wooded.
    private static let ridges: [(shape: [(CGFloat, CGFloat)], alpha: Double, seed: Int)] = [
        ([(0, 0.59), (0.072, 0.65), (0.199, 0.536), (0.274, 0.65), (0.33, 0.68), (0.48, 0.88),
          (0.60, 0.78), (0.66, 0.81), (0.77, 0.68), (0.82, 0.70), (0.908, 0.554), (1, 0.626)], 0.22, 5),
        ([(0, 0.63), (0.047, 0.6), (0.131, 0.69), (0.19, 0.71), (0.27, 0.79), (0.46, 0.94),
          (0.63, 0.88), (0.71, 0.78), (0.78, 0.81), (0.90, 0.63), (0.93, 0.67), (1, 0.59)], 0.4, 13),
        ([(0, 0.68), (0.085, 0.78), (0.14, 0.8), (0.29, 0.91), (0.48, 0.98),
          (0.69, 0.95), (0.88, 0.79), (0.94, 0.77), (1, 0.67)], 0.32, 17),
        ([(0, 0.79), (0.06, 0.86), (0.135, 0.9), (0.24, 0.99), (0.62, 1.02),
          (0.76, 1), (0.87, 0.89), (0.96, 0.86), (1, 0.81)], 0.56, 32)
    ]

    /// The moon keeps its place. The sun climbs until midday and sets behind the far ridge.
    private func disc(moon: Bool) -> CGPoint {
        if let place { return CGPoint(x: w * place.x, y: horizon * place.y) }
        let x: CGFloat = miniature ? 0.89 : compact ? (w < 810 ? 0.92 : 0.85) : 0.79
        let lift = moon ? 0.91 : light.height
        let y = compact ? 0.5 : miniature ? 0.40 - 0.19 * lift : 0.80 - 0.44 * lift
        return CGPoint(x: w * x, y: horizon * y)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func scatter(_ index: Int, _ seed: Int) -> CGFloat {
        let value = sin(CGFloat(index * 131 + seed) * 12.9898) * 43758.5453
        return value - floor(value)
    }

    // MARK: Land

    func land() {
        if style == .wash {
            context.fill(full, with: .linearGradient(Gradient(colors: [light.zenith.opacity(0.38), .canvas]),
                         startPoint: .zero, endPoint: .init(x: 0, y: h)))
            return
        }
        let top = compact ? 0.63 : 1.0
        context.fill(full, with: .color(miniature ? light.haze : Color.canvas))
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: light.zenith.opacity(top), location: 0),
            .init(color: light.zenith.opacity(top * 0.56), location: 0.46),
            .init(color: light.haze.opacity(light.dark ? 0.5 : 0.8), location: 0.91),
            .init(color: light.haze.opacity(0.38), location: 1)
        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        let ridges = Self.ridges.indices.map { ridge($0) }
        // Stars, sun and moon are behind the hills. Only their glow comes over.
        var beyond = context
        if style == .welcome {
            for ridge in ridges { beyond.clip(to: ridge, options: .inverse) }
        }
        stars(in: beyond)
        sunlight(beyond)
        for (i, ridge) in ridges.enumerated() {
            let strength = Self.ridges[i].alpha * (miniature ? 1.3 : compact ? 0.72 : 0.90)
            let tone = i < 2 ? light.ridge : light.shore
            context.fill(ridge, with: .linearGradient(Gradient(colors: [
                tone.opacity(strength), tone.opacity(strength * (miniature ? 0.12 : 0.25))
            ]), startPoint: .init(x: 0, y: horizon * 0.72), endPoint: .init(x: 0, y: horizon)))
        }
        if !compact { water(under: ridges) }
        guard !miniature else { return }
        var paper = context
        paper.blendMode = .softLight
        paper.opacity = light.dark ? 0.42 : 0.5
        paper.fill(full, with: .tiledImage(Paper.grain))
    }

    private func stars(in context: GraphicsContext, at time: Double? = nil) {
        guard light.moon > 0, style == .welcome else { return }
        for i in 0..<64 {
            let x = scatter(i, 71) * w, y = scatter(i, 211) * horizon * 0.74
            guard y > 55 else { continue }
            var shine = 0.25 + scatter(i, 733) * 0.47
            if let time {
                // A third of them twinkle, above the hills only.
                guard i % 3 == 0, y < horizon * 0.5 else { continue }
                shine = 0.42 * max(0, sin(time * (0.6 + scatter(i, 5) * 0.9) + scatter(i, 9) * 6.28))
            }
            let size = (0.5 + 1.15 * pow(scatter(i, 3), 2)) * unit
            context.fill(circle(.init(x: x, y: y), size), with: .color(.white.opacity(shine * light.moon)))
        }
    }

    private func sunlight(_ beyond: GraphicsContext) {
        let sun = light.dark ? 0 : 1 - light.moon
        if sun > 0 {
            let low = 1 - light.height, p = disc(moon: false)
            let r = radius * (1 + 0.14 * low)
            // The glow spreads along the horizon as the sun comes down.
            var bloom = context
            bloom.opacity = sun
            bloom.translateBy(x: p.x, y: p.y)
            bloom.scaleBy(x: 1 + 0.9 * low, y: 1)
            bloom.fill(circle(.zero, r * 6.6), with: .radialGradient(Gradient(colors: [
                light.glow.opacity(0.62), light.glow.opacity(0.19), light.glow.opacity(0)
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
            light.glow.opacity(0.17), light.glow.opacity(0.05), light.glow.opacity(0)
        ]), center: p, startRadius: 0, endRadius: r * 4.2))
        let box = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
        // The rest of the moon shows faintly, lit by the earth.
        air.fill(Path(ellipseIn: box), with: .color(.white.opacity(light.dark ? 0.045 : 0.22)))
        let crescent = Path(ellipseIn: box).subtracting(Path(ellipseIn: box.offsetBy(dx: -0.56 * r, dy: -0.42 * r)))
        air.fill(crescent, with: .linearGradient(Gradient(colors: [.white, light.glow]),
                 startPoint: .init(x: p.x, y: box.minY), endPoint: .init(x: p.x, y: box.maxY + r)))
    }

    private func ridge(_ index: Int) -> Path {
        let points = Self.ridges[index].shape, seed = Self.ridges[index].seed
        let wooded = index == Self.ridges.count - 1 && !miniature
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
            if wooded && i % 4 == 0 && y < horizon - unit * 6 {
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
        return path
    }

    private func water(under ridges: [Path]) {
        let lake = Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
        let end = horizon * 1.68
        context.fill(lake, with: .linearGradient(Gradient(colors: [light.shore.opacity(0.15), light.zenith.opacity(0)]),
                       startPoint: .init(x: 0, y: horizon), endPoint: .init(x: 0, y: end)))
        // Further out the water holds the sky overhead.
        if !miniature {
            context.fill(lake, with: .linearGradient(Gradient(colors: [light.zenith.opacity(0), light.zenith.opacity(light.dark ? 0.9 : 0.75)]),
                         startPoint: .init(x: 0, y: horizon * 1.3), endPoint: .init(x: 0, y: h)))
        }
        // The hills lie upside down on the water, shorter and paler.
        var surface = context
        surface.clip(to: lake)
        let mirror = CGAffineTransform(translationX: 0, y: horizon).scaledBy(x: 1, y: -0.58).translatedBy(x: 0, y: -horizon)
        for (i, ridge) in ridges.enumerated() {
            let tone = i < 2 ? light.ridge : light.shore
            let strength = Self.ridges[i].alpha * (miniature ? 0.55 : 0.42)
            surface.fill(ridge.applying(mirror), with: .linearGradient(Gradient(colors: [tone.opacity(strength), tone.opacity(0)]),
                         startPoint: .init(x: 0, y: horizon), endPoint: .init(x: 0, y: horizon * 1.25)))
        }
        let sunny = light.dark ? 0 : 1 - light.moon
        for (moon, amount) in [(false, sunny), (true, light.moon)] where amount > 0 {
            let foot = CGPoint(x: disc(moon: moon).x, y: horizon)
            surface.fill(lake, with: .radialGradient(Gradient(colors: [
                light.glow.opacity((moon ? 0.09 : 0.46) * amount), light.glow.opacity(0)
            ]), center: foot, startRadius: 0, endRadius: 142 * unit))
        }
        // A bright seam where the far shore meets the water.
        let seam = CGRect(x: 0, y: horizon - 0.5 * unit, width: w, height: max(1, 1.2 * unit))
        context.fill(Path(seam), with: .linearGradient(Gradient(colors: [
            .white.opacity(light.dark ? 0.10 : 0.50), .white.opacity(light.dark ? 0.03 : 0.14), .white.opacity(light.dark ? 0.10 : 0.50)
        ]), startPoint: .zero, endPoint: .init(x: w, y: 0)))
    }

    // MARK: Weather

    /// Everything that moves, and the mist that keeps the text readable in front of it.
    func weather(_ time: Double) {
        guard style != .wash else { return }
        if !miniature { clouds(time) }
        stars(in: context, at: time)
        guard !miniature else { return }
        if compact {
            context.fill(full, with: .linearGradient(Gradient(colors: [.canvas.opacity(0), .canvas]),
                startPoint: .init(x: 0, y: horizon * 0.61), endPoint: .init(x: 0, y: horizon)))
            return
        }
        ripples(time)
        context.fill(full, with: .radialGradient(Gradient(colors: [.canvas, .canvas.opacity(0)]),
            center: .init(x: w / 2, y: horizon * 1.32), startRadius: 0, endRadius: min(w * 0.51, horizon * 1.65)))
        // Mist lies on the water where the words are, and thins again towards the near shore.
        context.fill(full, with: .linearGradient(Gradient(stops: [
            .init(color: .canvas.opacity(0), location: 0), .init(color: .canvas.opacity(0.55), location: 0.3),
            .init(color: .canvas.opacity(0.8), location: 0.6), .init(color: .canvas.opacity(0.58), location: 1)
        ]), startPoint: .init(x: 0, y: horizon * 0.93), endPoint: .init(x: 0, y: h)))
        glitter(time)
    }

    /// Soft banks of cloud, lit from the horizon. They cross the window in about ten minutes.
    private func clouds(_ time: Double) {
        let tint = light.dark ? light.haze : Color.white
        let strength = (light.dark ? 0.16 : 0.66) * (compact ? 0.7 : 1)
        for (i, bank) in [(0.07, 0.36, 210.0), (0.30, 0.17, 150), (0.57, 0.27, 120), (0.94, 0.47, 230)].enumerated() {
            let long = bank.2 * unit, span = w + 3 * long
            let drift = CGFloat(time) * unit * (1.3 + 0.5 * scatter(i, 2))
            // Each bank is out of sight on both sides when it comes round again.
            let x = (bank.0 * w + long * 1.5 + drift).truncatingRemainder(dividingBy: span) - long * 1.5
            // A long veil, and a few rounder heaps on top of its middle.
            for puff in 0..<11 {
                let veil = puff < 7, n = i * 11 + puff
                let along = veil ? CGFloat(puff) / 6 - 0.5 : (CGFloat(puff - 7) / 3 - 0.5) * 0.46
                let width = long * (veil ? (0.34 + 0.3 * scatter(n, 41)) * (1 - abs(along) * 0.5) : 0.13 + 0.09 * scatter(n, 41))
                let rise = veil ? (scatter(n, 13) - 0.5) * 9 : -(5 + 5 * scatter(n, 13))
                var puffed = context
                puffed.translateBy(x: x + along * long * 1.5, y: horizon * bank.1 + rise * unit)
                puffed.scaleBy(x: 1, y: veil ? 0.2 : 0.46)
                puffed.fill(circle(.zero, width), with: .radialGradient(Gradient(colors: [
                    tint.opacity(strength * (veil ? 0.5 + 0.5 * scatter(n, 5) : 0.6)), tint.opacity(0)
                ]), center: .zero, startRadius: 0, endRadius: width))
            }
        }
    }

    /// Light on the ripples, away from the middle.
    private func ripples(_ time: Double) {
        for i in 0..<120 {
            let t = scatter(i, 3), x = scatter(i, 34) * w
            guard abs(x - w / 2) > w * 0.24 else { continue }
            // Nearer ripples are longer, further apart and fainter.
            let length = (8 + 85 * scatter(i, 83)) * unit * (1 + 1.6 * t)
            let rect = CGRect(x: x - length / 2, y: horizon + t * t * (h - horizon), width: length, height: (1 + t * 2.6) * unit)
            let shimmer = 0.72 + 0.28 * sin(time * (0.5 + scatter(i, 7)) + scatter(i, 11) * 6.28)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity((light.dark ? 0.08 : 0.52) * (1 - 0.72 * t) * shimmer)))
        }
    }

    /// A path of light on the water below the sun or the moon. It is brighter when the sun is low.
    private func glitter(_ time: Double) {
        let sunny = light.dark ? 0 : 1 - light.moon
        for (moon, amount) in [(false, sunny * (0.55 + 0.45 * (1 - light.height))), (true, light.moon * 0.6)] where amount > 0 {
            let x = disc(moon: moon).x
            for i in 0..<34 {
                let t = (CGFloat(i) + scatter(i, 19)) / 34
                let length = (10 + 64 * t) * unit * (0.45 + scatter(i, 23))
                let rect = CGRect(x: x + (scatter(i, 29) - 0.5) * (12 + 64 * t) * unit - length / 2,
                                  y: horizon + (2 + 150 * pow(t, 1.45)) * unit, width: length, height: (1 + 1.7 * t) * unit)
                let shimmer = 0.6 + 0.4 * sin(time * (1.1 + scatter(i, 31)) + scatter(i, 37) * 6.28)
                let tint = moon || light.dark ? light.glow : Color.white
                context.fill(Path(ellipseIn: rect), with: .color(tint.opacity((moon ? 0.42 : 0.95) * pow(1 - t, 1.3) * shimmer * amount)))
            }
        }
    }
}
