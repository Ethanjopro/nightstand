import SwiftUI
import NightstandCore

/// The lamp's light: a halo round the lantern and a soft wedge of beam falling across the
/// water toward the incoming ship. The beam is the only gradient besides the sky.
///
/// Lamp levels are discrete, legible states (brief §4: "discrete beam states instead of
/// animated flicker" on still surfaces): steady = full soft wedge; flicker = shorter and uneven,
/// with a faint double below it; dim = a short, narrow amber wedge; dark = no light at all.
/// In the app (`time`), a flicker gutters and a dim lamp breathes slowly.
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
    /// In the app: seconds (any running clock) driving a real flicker, or a low lamp's slow
    /// breathing. nil holds the lamp still — widgets, Live Activities, snapshots, Reduce Motion.
    var time: Double? = nil

    /// The beam leaves the lantern's left pane and lands on the water this far down.
    static let apex = CGPoint(x: -4.5, y: -113)
    static let waterline: CGFloat = 5
    /// Upper and lower edge angles below the horizontal (degrees). The upper edge is kept
    /// shallow enough to pass beneath the clock in the Lock Screen band.
    static let upper: Double = 24
    static let lower: Double = 43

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
        case .flicker: 0.86
        case .dim: 0.46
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

    /// A low lamp throws a tighter cone; the others use the full one.
    private var edges: (upper: Double, lower: Double) {
        lamp == .dim ? (Self.upper + 3, Self.lower - 5) : (Self.upper, Self.lower)
    }

    /// How bright the light is right now, 0…1 (motion in the app only).
    private var pulse: Double {
        guard let time else { return 1 }
        switch lamp {
        case .flicker: return Self.gutter(time)
        case .dim: return 0.84 + 0.16 * (0.5 + 0.5 * sin(time * 2 * .pi / 6.5))
        case .steady, .dark: return 1
        }
    }

    /// A guttering flame: mostly bright with a restless shimmer, and every few seconds a quick
    /// sputter. Incommensurate frequencies, so it never settles into a visible rhythm.
    static func gutter(_ t: Double) -> Double {
        let shimmer = 0.07 * sin(t * 11.3) + 0.05 * sin(t * 17.9 + 1.3) + 0.04 * sin(t * 5.1 + 0.7)
        let envelope = sin(t * 1.7) * sin(t * 0.63 + 2.1)
        let sputter = envelope > 0.8 ? (envelope - 0.8) / 0.2 * 0.55 : 0
        return max(0.3, min(1, 0.9 + shimmer - sputter))
    }

    private var lightColor: Color { lamp == .dim ? palette.lampLowGlow : palette.lampGlow }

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
        ZStack(alignment: .topLeading) {
            if lamp == .flicker {
                // The light wavers: a faint double sits just below the beam, like an afterimage.
                wedgeLayer(tilt: tilt + 3.6, length: lengthFactor * 0.92,
                           along: Self.stops([(0.4, 0), (0.24, 0.35), (0, 0.74)], scale: pulse))
            }
            wedgeLayer(tilt: tilt, length: lengthFactor, along: alongStops)
            // Where the light lands, a few glints on the water.
            Self.glints(length: lengthFactor, tilt: tilt).applying(camera.transform)
                .fill(lightColor.opacity(0.55 * strength * pulse))
        }
    }

    /// Along the beam: falls off with distance. A flickering lamp is uneven — soft dips where the
    /// flame gutters, not hard gaps; a low lamp fades early.
    private var alongStops: [Gradient.Stop] {
        switch lamp {
        case .flicker:
            Self.stops([(0.82, 0), (0.58, 0.28), (0.4, 0.4), (0.46, 0.5), (0.2, 0.68), (0, 0.82)], scale: pulse)
        case .dim:
            Self.stops([(0.62, 0), (0.36, 0.35), (0.1, 0.72), (0, 0.95)], scale: pulse)
        case .steady, .dark:
            Self.stops([(0.85 * strength, 0), (0.58 * strength, 0.4), (0.24 * strength, 0.78), (0, 1)], scale: 1)
        }
    }

    static func stops(_ values: [(Double, CGFloat)], scale: Double) -> [Gradient.Stop] {
        values.map { .init(color: .white.opacity(max(0, min(1, $0.0 * scale))), location: $0.1) }
    }

    private func wedgeLayer(tilt: Double, length: CGFloat, along: [Gradient.Stop]) -> some View {
        let (upper, lower) = edges
        let (wedge, end) = Self.wedge(upper: upper + tilt, lower: lower + tilt, length: length)
        let start = camera.point(Self.apex), stop = camera.point(end)
        let size = camera.size
        func unit(_ p: CGPoint) -> UnitPoint { UnitPoint(x: p.x / max(size.width, 1), y: p.y / max(size.height, 1)) }
        let glow = lightColor
        let reach = hypot(stop.x - start.x, stop.y - start.y) * 1.08
        // Across the beam: a soft bell, brightest on the axis, nothing at the edges — a blur
        // without a filter (filters are unreliable in widget archives). Angles are screen angles.
        let across = AngularGradient(
            stops: [.init(color: glow.opacity(0), location: 0), .init(color: glow.opacity(0.5), location: 0.16),
                    .init(color: glow.opacity(0.9), location: 0.42), .init(color: glow.opacity(1), location: 0.56),
                    .init(color: glow.opacity(0.55), location: 0.84), .init(color: glow.opacity(0), location: 1)],
            center: unit(start), startAngle: .degrees(180 - lower - tilt), endAngle: .degrees(180 - upper - tilt))
        return wedge.applying(camera.transform).fill(across)
            .mask(Rectangle().fill(RadialGradient(stops: along, center: unit(start), startRadius: 0, endRadius: reach)))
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
        case .flicker: 20
        case .dim: 12
        case .dark: 0
        }
        let r = (base * CGFloat(0.85 + 0.15 * pulse) + CGFloat(flare) * 14) * camera.scale
        return Circle()
            .fill(RadialGradient(colors: [lightColor.opacity(min(1, (0.62 * strength + 0.3 * flare) * pulse)), lightColor.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: r))
            .frame(width: r * 2, height: r * 2)
            .position(c)
    }
}
