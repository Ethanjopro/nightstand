import SwiftUI
import NightstandCore

// Layers shared by every scene. Five flat layers at most (brief §1): sky, far headland, sea,
// cliff + tower (+ the world), foreground rock. Gradients only in the sky and the light.

/// The sky: a 2–5 stop gradient from the top of the view to the horizon.
struct SkyLayer: View {
    let palette: ScenePalette
    let camera: SceneCamera

    var body: some View {
        let h = max(camera.size.height, 1)
        Rectangle()
            .fill(LinearGradient(colors: palette.sky, startPoint: .top,
                                 endPoint: UnitPoint(x: 0.5, y: min(1, max(0.05, camera.horizonY / h)))))
            .frame(width: camera.size.width, height: camera.size.height)
    }
}

/// A handful of tiny stars, placed once (fixed seed). `twinkle` (0…1 phase) lets the app make
/// three groups breathe out of step; widgets pass nil and the stars hold still.
struct StarsLayer: View {
    let color: Color
    let camera: SceneCamera
    /// Screen rects to keep clear (the clock).
    var avoid: [CGRect] = []
    var twinkle: Double? = nil
    var opacity: Double = 1
    var maxCount = 26

    var body: some View {
        let groups = Self.cachedStars(camera: camera, avoid: avoid, maxCount: maxCount)
        ZStack {
            ForEach(0..<3, id: \.self) { g in
                groups[g].fill(color).opacity(opacity * level(g))
            }
        }
        .frame(width: camera.size.width, height: camera.size.height)
        .allowsHitTesting(false)
    }

    private func level(_ g: Int) -> Double {
        guard let twinkle else { return [1, 0.75, 0.55][g] }
        let phase = (twinkle + Double(g) / 3) * 2 * .pi
        return 0.55 + 0.4 * (0.5 + 0.5 * sin(phase))
    }

    // Animated scenes redraw every frame; the star field only depends on the framing.
    private static var starCache: [String: [Path]] = [:]
    private static let starLock = NSLock()

    static func cachedStars(camera: SceneCamera, avoid: [CGRect], maxCount: Int) -> [Path] {
        let key = "\(camera.size)|\(camera.scale)|\(camera.origin)|\(avoid)|\(maxCount)"
        starLock.lock()
        defer { starLock.unlock() }
        if let hit = starCache[key] { return hit }
        let stars = stars(camera: camera, avoid: avoid, maxCount: maxCount)
        if starCache.count > 32 { starCache.removeAll() }
        starCache[key] = stars
        return stars
    }

    static func stars(camera: SceneCamera, avoid: [CGRect], maxCount: Int = 26) -> [Path] {
        var rng = SeededRandom(seed: 9001)
        var groups = [Path(), Path(), Path()]
        let w = camera.size.width
        let skyBottom = camera.horizonY - camera.scale * 18
        // Sparse: roughly one star per 2,600 pt² of sky at Lock Screen scale.
        let count = Int(min(CGFloat(maxCount), max(8, (w * skyBottom) / 2600 * (160 / max(camera.size.height, 160)) * 1.0)))
        // The radius follows the view's shorter side: the band's height on the Lock Screen and in
        // StandBy (2x), the width on a tall screen. Scaled by height, full-screen portrait stars
        // were 4-8 pt discs, petals rather than stars; now they are 1-2 pt, as in StandBy.
        let base = max(0.55, min(camera.size.width, camera.size.height) / 160 * 0.62)
        let (wedge, _) = LampLight.wedge(upper: LampLight.upper - 3, lower: LampLight.lower + 9, length: 1)
        let beam = wedge.applying(camera.transform)
        var placed = 0
        var attempts = 0
        while placed < count && attempts < 400 {
            attempts += 1
            let x = rng.unit() * w
            // Denser toward the top, thinning toward the horizon glow.
            let y = pow(rng.unit(), 1.4) * skyBottom
            let r = base * (0.6 + rng.unit() * 0.7)
            let p = CGPoint(x: x, y: y)
            if x < camera.margin * 0.6 || x > w - camera.margin * 0.6 || y < camera.margin * 0.5 { continue }
            if avoid.contains(where: { $0.insetBy(dx: -6, dy: -6).contains(p) }) { continue }
            // Keep clear of the lighthouse, its glow and its beam (a star inside the light would
            // read as a speck of dust, not a star).
            let lamp = camera.point(Geo.lamp)
            if abs(x - lamp.x) < camera.scale * 34 && y > lamp.y - camera.scale * 40 { continue }
            if beam.contains(p) { continue }
            groups[placed % 3].addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            placed += 1
        }
        return groups
    }
}

/// The sea: flat bands from the horizon down, plus a few hand-drawn wave crests.
/// `drift` (world units) slides the crests sideways in the app.
struct SeaLayer: View {
    let palette: ScenePalette
    let camera: SceneCamera
    var drift: CGFloat = 0
    var crestOpacity: Double = 1

    /// Band boundaries in world y (far → near).
    static let bands: [CGFloat] = [0, 10, 44]

    var body: some View {
        let t = camera.transform
        let vis = camera.visible
        ZStack(alignment: .topLeading) {
            ForEach(0..<palette.sea.count, id: \.self) { i in
                let top = camera.point(pt(0, Self.bands[min(i, Self.bands.count - 1)])).y
                Rectangle().fill(palette.sea[i])
                    .frame(width: camera.size.width, height: max(0, camera.size.height - top + 1))
                    .offset(y: top)
            }
            Self.cachedCrests(in: vis).applying(CGAffineTransform(translationX: drift, y: 0).concatenating(t))
                .fill(palette.seaCrest)
                .opacity(crestOpacity)
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
        .clipped()
    }

    /// Short, gently curved crest strokes, sparser and smaller toward the horizon.
    private static var crestCache: [CGRect: Path] = [:]
    private static let crestLock = NSLock()

    static func cachedCrests(in vis: CGRect) -> Path {
        crestLock.lock()
        defer { crestLock.unlock() }
        if let hit = crestCache[vis] { return hit }
        let path = crests(in: vis)
        if crestCache.count > 32 { crestCache.removeAll() }
        crestCache[vis] = path
        return path
    }

    static func crests(in vis: CGRect) -> Path {
        var rng = SeededRandom(seed: 7001)
        var p = Path()
        let x0 = floor((vis.minX - 60) / 60) * 60
        var x = x0
        while x < vis.maxX + 60 {
            for _ in 0..<2 {
                let depth = pow(rng.unit(), 1.2)
                let y = 4 + depth * 120
                let len = 5 + depth * 12 + rng.unit() * 4
                let cx = x + rng.unit() * 60
                let width = 0.9 + depth * 0.9
                let crest = Path.waver(from: cx, to: cx + len, y: y, amplitude: 0.5, seed: UInt64(abs(Int(cx * 13 + y * 7))) &+ 3, steps: 3)
                p.addPath(crest.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round)))
            }
            x += 60
        }
        return p
    }
}

/// Soft light around small lamps.
struct GlowLayer: View {
    let spots: [GlowSpot]
    let palette: ScenePalette
    let camera: SceneCamera
    var intensity: Double = 1

    /// The town's lights at night: a softer halo than the lamp's own, so thirty panes and lamps
    /// never add up to more light than the lighthouse (brief §2a).
    static let townAtNight: Double = 0.6

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(spots.enumerated()), id: \.offset) { _, s in
                let c = camera.point(s.point)
                let r = s.radius * camera.scale
                Circle()
                    .fill(RadialGradient(colors: [palette.color(s.ink).opacity(0.55 * intensity), palette.color(s.ink).opacity(0)],
                                         center: .center, startRadius: 0, endRadius: r))
                    .frame(width: r * 2, height: r * 2)
                    .position(c)
            }
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
