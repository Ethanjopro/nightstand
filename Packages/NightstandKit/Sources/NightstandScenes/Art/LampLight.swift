import SwiftUI
import NightstandCore

/// The lamp's light: a halo round the lantern and a soft wedge of beam falling across the
/// water toward the incoming ship. The beam is the only gradient besides the sky.
///
/// Lamp levels are discrete, legible states (brief §4: "discrete beam states instead of
/// animated flicker"): steady = full soft wedge; flicker = the wedge broken and shorter;
/// dim = a short faint wedge; dark = no light at all.
struct LampLight: View {
    let lamp: LampLevel
    let palette: ScenePalette
    let camera: SceneCamera
    /// 0…1 sweep phase in the app (the wedge scans slowly along the water); nil holds still.
    var sweep: Double? = nil
    /// Extra brightness of the halo, 0…1 (lighting the lamp, dawn).
    var flare: Double = 0
    /// Draw the beam at all (dioramas by day only want the glass).
    var showsBeam = true

    /// The beam leaves the lantern's left pane and lands on the water this far down.
    static let apex = CGPoint(x: -4.5, y: -113)
    static let waterline: CGFloat = 5
    /// Upper and lower edge angles below the horizontal (degrees). The upper edge is kept
    /// shallow enough to pass beneath the clock in the Lock Screen band.
    static let upper: Double = 21.5
    static let lower: Double = 41

    var body: some View {
        ZStack(alignment: .topLeading) {
            if lamp != .dark {
                if showsBeam { beam }
                halo
            }
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var tilt: Double {
        guard let sweep else { return 0 }
        // Scan down toward the harbor and back, never up into the clock.
        return 5.5 * (0.5 - 0.5 * cos(sweep * 2 * .pi))
    }

    private var lengthFactor: CGFloat {
        switch lamp {
        case .steady: 1
        case .flicker: 0.78
        case .dim: 0.42
        case .dark: 0
        }
    }

    private var strength: Double {
        switch lamp {
        case .steady: 1
        case .flicker: 0.8
        case .dim: 0.5
        case .dark: 0
        }
    }

    /// A wedge from the apex between two angles, cut at the waterline, shortened by `length`.
    static func wedge(upper: Double, lower: Double, length: CGFloat) -> (Path, CGPoint) {
        let drop = waterline - apex.y
        func far(_ deg: Double) -> CGPoint {
            let a = deg * .pi / 180
            let reach = drop / CGFloat(tan(a))
            return CGPoint(x: apex.x - reach, y: waterline)
        }
        let a = far(upper), b = far(lower)
        var p = Path()
        p.move(to: apex)
        p.addLine(to: CGPoint(x: apex.x + (a.x - apex.x) * length, y: apex.y + (a.y - apex.y) * length))
        p.addLine(to: CGPoint(x: apex.x + (b.x - apex.x) * length, y: apex.y + (b.y - apex.y) * length))
        p.closeSubpath()
        let axisEnd = CGPoint(x: apex.x + ((a.x + b.x) / 2 - apex.x) * length, y: apex.y + (waterline - apex.y) * length)
        return (p, axisEnd)
    }

    private var beam: some View {
        let t = camera.transform
        let (wedge, end) = Self.wedge(upper: Self.upper + tilt, lower: Self.lower + tilt, length: lengthFactor)
        let start = camera.point(Self.apex), stop = camera.point(end)
        let size = camera.size
        func unit(_ p: CGPoint) -> UnitPoint { UnitPoint(x: p.x / max(size.width, 1), y: p.y / max(size.height, 1)) }
        let glow = palette.lampGlow
        let reach = hypot(stop.x - start.x, stop.y - start.y) * 1.08

        // Across the beam: a soft bell, brightest on the axis, nothing at the edges — a blur
        // without a filter (filters are unreliable in widget archives). Angles are screen angles.
        let across = AngularGradient(
            stops: [.init(color: glow.opacity(0), location: 0), .init(color: glow.opacity(0.5), location: 0.16),
                    .init(color: glow.opacity(0.9), location: 0.42), .init(color: glow.opacity(1), location: 0.56),
                    .init(color: glow.opacity(0.55), location: 0.84), .init(color: glow.opacity(0), location: 1)],
            center: unit(start), startAngle: .degrees(180 - Self.lower - tilt), endAngle: .degrees(180 - Self.upper - tilt))

        // Along the beam: falls off with distance; a flickering lamp gutters in two places.
        let along: [Gradient.Stop] = lamp == .flicker
            // Hard-edged gaps read as a stutter at a glance, where soft ones read as a smudge.
            ? [.init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0.6), location: 0.3),
               .init(color: .white.opacity(0), location: 0.3), .init(color: .white.opacity(0), location: 0.4),
               .init(color: .white.opacity(0.42), location: 0.4), .init(color: .white.opacity(0.32), location: 0.62),
               .init(color: .white.opacity(0), location: 0.62), .init(color: .white.opacity(0), location: 0.72),
               .init(color: .white.opacity(0.2), location: 0.72), .init(color: .white.opacity(0), location: 0.9)]
            : [.init(color: .white.opacity(0.85 * strength), location: 0), .init(color: .white.opacity(0.58 * strength), location: 0.4),
               .init(color: .white.opacity(0.24 * strength), location: 0.78), .init(color: .white.opacity(0), location: 1)]

        return ZStack(alignment: .topLeading) {
            wedge.applying(t).fill(across)
                .mask(Rectangle().fill(RadialGradient(stops: along, center: unit(start), startRadius: 0, endRadius: reach)))
            // Where the light lands, a few glints on the water.
            Self.glints(length: lengthFactor, tilt: tilt).applying(t)
                .fill(glow.opacity(lamp == .dim ? 0.25 : 0.55 * strength))
        }
    }

    static func glints(length: CGFloat, tilt: Double) -> Path {
        let (_, end) = wedge(upper: upper + tilt, lower: lower + tilt, length: 1)
        var rng = SeededRandom(seed: 8101)
        var p = Path()
        guard length > 0.9 else { return p }
        for i in 0..<7 {
            let x = end.x + (rng.unit() - 0.5) * 120
            let y = waterline + 1.5 + CGFloat(i % 3) * 3.2 + rng.unit() * 2
            let len = 5 + rng.unit() * 9
            p.addPath(Path.waver(from: x, to: x + len, y: y, amplitude: 0.3, seed: 8200 + UInt64(i), steps: 2)
                .strokedPath(StrokeStyle(lineWidth: 1.1, lineCap: .round)))
        }
        return p
    }

    private var halo: some View {
        let c = camera.point(Geo.lamp)
        let base: CGFloat = switch lamp {
        case .steady: 24
        case .flicker: 19
        case .dim: 13
        case .dark: 0
        }
        let r = (base + CGFloat(flare) * 14) * camera.scale
        return Circle()
            .fill(RadialGradient(colors: [palette.lampGlow.opacity(min(1, 0.62 * strength + 0.3 * flare)), palette.lampGlow.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: r))
            .frame(width: r * 2, height: r * 2)
            .position(c)
    }
}
