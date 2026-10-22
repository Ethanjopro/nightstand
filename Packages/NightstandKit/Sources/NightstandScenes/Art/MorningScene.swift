import SwiftUI
import NightstandCore

/// The morning after. `reveal` (0…1) drives the whole choreography so the app can animate it
/// with a single `withAnimation` (MorningSceneView is Animatable on `reveal`):
///   0.00–0.35  the sky warms from the last of the night; the sun clears the sea; the lamp goes out
///   0.35–0.65  tonight's ship comes in and ties up (or rides at anchor offshore, or is still coming)
///   0.65–0.90  the keeper wakes, stretches, waves
///   0.80–1.00  this morning's new pieces settle into the world
struct MorningCanvas: View {
    let configuration: MorningSceneConfiguration
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let palette = ScenePalette.sunrise
    private let before = ScenePalette.dawn

    static func smooth(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        let r = min(1, max(0, configuration.reveal))
        let cam = SceneCamera.morning(size)
        let warm = Self.smooth(r / 0.35)
        let entrance = Self.smooth((r - 0.8) / 0.2)
        let newIDs = Set(configuration.newPieceIDs.filter { configuration.world.has($0) })
        let world = WorldArt.cached(world: configuration.world, palette: palette, excluding: newIDs)
        let fresh = WorldArt.cached(world: Self.only(newIDs, of: configuration.world), palette: palette, base: false)
        let waitingCount = configuration.outcome == .waitedOffshore ? max(1, configuration.world.shipsWaiting) : configuration.world.shipsWaiting
        let (waiting, _) = WorldArt.waiting(count: waitingCount, night: false)
        let moves = configuration.rendering == .animated && !reduceMotion

        ZStack(alignment: .topLeading) {
            // Sky: the last of the night, warming into sunrise.
            SkyLayer(palette: before, camera: cam)
            SkyLayer(palette: palette, camera: cam).opacity(warm)
            StarsLayer(color: before.stars!, camera: cam, opacity: 0.7 * (1 - Self.smooth(r / 0.2)))
            Clouds(sky: .dawn, camera: cam).opacity(0.6 + 0.4 * warm)
            Sun(palette: palette, camera: cam, rise: r)

            // Sea.
            SeaLayer(palette: before, camera: cam, crestOpacity: 0.6)
            if moves {
                TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
                    SeaLayer(palette: palette, camera: cam, drift: NightCanvas.drift(ctx.date)).opacity(warm)
                }
            } else {
                SeaLayer(palette: palette, camera: cam).opacity(warm)
            }
            SunPath(camera: cam, color: palette.sun!).opacity(Self.smooth((r - 0.12) / 0.3))

            PaintingView(waiting, palette: palette, camera: cam)
            PaintingView(world.cove, palette: palette, camera: cam)
            // The lamp is still burning at first light, and goes out as the sun clears the sea.
            LampLight(lamp: .steady, palette: palette, camera: cam).opacity(1 - warm)
            PaintingView(world.back, palette: palette, camera: cam)
            PaintingView(world.land, palette: palette, camera: cam)
            PaintingView(Lighthouse.painting(lamp: .dark, palette: palette), palette: palette, camera: cam)
            PaintingView({ var p = Painting(); p.fill(Lighthouse.glass, .lampCore); p.line(Lighthouse.mullion, .ironwork, width: 1); return p }(),
                         palette: palette, camera: cam)
                .opacity(1 - warm)
            PaintingView(Self.keeper(r), palette: palette, camera: cam)
            PaintingView(world.harbor, palette: palette, camera: cam)
            ship(cam, r)
            PaintingView(world.front, palette: palette, camera: cam)

            // This morning's new pieces: a gentle rise into place, no confetti.
            Group {
                PaintingView(fresh.back, palette: palette, camera: cam)
                PaintingView(fresh.cove, palette: palette, camera: cam)
                PaintingView(fresh.land, palette: palette, camera: cam)
                PaintingView(fresh.harbor, palette: palette, camera: cam)
                PaintingView(fresh.front, palette: palette, camera: cam)
                PaintingView(fresh.sky, palette: palette, camera: cam)
            }
            .opacity(entrance)
            .offset(y: (1 - entrance) * 5 * cam.scale)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.description(configuration))
    }

    static func description(_ c: MorningSceneConfiguration) -> Text {
        switch c.outcome {
        case .clearNight, .briefGlance: Text("Sunrise over the lighthouse. The \(c.shipName) is tied up in the harbor.")
        case .lateArrival: Text("Sunrise over the lighthouse. The \(c.shipName) is still coming in.")
        case .waitedOffshore: Text("Sunrise over the lighthouse. The \(c.shipName) rides at anchor offshore.")
        }
    }

    static func only(_ ids: Set<String>, of world: WorldSnapshot) -> WorldSnapshot {
        var w = world
        w.unlockedPieceIDs = world.unlockedPieceIDs.filter { ids.contains($0) }
        return w
    }

    /// The keeper, with the gallery rail redrawn in front of his legs.
    static func keeper(_ r: Double) -> Painting {
        var p = Keeper.painting(Keeper.pose(forReveal: r))
        p.line(Lighthouse.railing, .ironwork, width: 1.1)
        p.fill(Lighthouse.galleryDeck, .ironwork)
        return p
    }

    @ViewBuilder private func ship(_ cam: SceneCamera, _ r: Double) -> some View {
        switch configuration.outcome {
        case .clearNight, .briefGlance:
            // Waiting at the harbor mouth at first light; ties up by 0.65.
            let p = r < 0.35 ? 0.8 + 0.03 * r / 0.35 : 0.83 + 0.17 * Self.smooth((r - 0.35) / 0.3)
            let (point, scale) = Geo.voyage(p, startX: Geo.harborTurn.x - 200)
            PaintingView(Ships.painting(.voyager, at: point, scale: scale, night: false), palette: palette, camera: cam)
        case .lateArrival:
            // Late, but safe: still gliding in when the morning settles.
            let t = CGFloat(Self.smooth(r))
            let point = CGPoint(x: -318 + 70 * t, y: 4 + 2.5 * t)
            PaintingView(Ships.painting(.voyager, at: point, scale: 0.66 + 0.06 * t, night: false), palette: palette, camera: cam)
        case .waitedOffshore:
            EmptyView()  // She rides at anchor beyond the rocks with the others (see `waiting`).
        }
    }
}

/// The sun: a soft halo and a pale disc, rising out of the sea (drawn behind the sea layer,
/// which hides whatever is still below the horizon).
struct Sun: View {
    let palette: ScenePalette
    let camera: SceneCamera
    let rise: Double

    static let x: CGFloat = -150

    var body: some View {
        let t = MorningCanvas.smooth(rise / 0.35)
        let y = 20 - 46 * t - 10 * MorningCanvas.smooth((rise - 0.35) / 0.65)
        let c = camera.point(pt(Self.x, CGFloat(y)))
        let r = 13 * camera.scale, halo = 90 * camera.scale
        ZStack(alignment: .topLeading) {
            Circle()
                .fill(RadialGradient(colors: [palette.sunHalo!.opacity(0.75), palette.sunHalo!.opacity(0.25), palette.sunHalo!.opacity(0)],
                                     center: .center, startRadius: r * 0.8, endRadius: halo))
                .frame(width: halo * 2, height: halo * 2)
                .position(c)
                .opacity(0.4 + 0.6 * t)
            Circle().fill(palette.sun!)
                .frame(width: r * 2, height: r * 2)
                .position(c)
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
    }
}

/// The sun's path on the water: short horizontal glints widening toward the viewer.
struct SunPath: View {
    let camera: SceneCamera
    let color: Color

    static let glints: Path = {
        var rng = SeededRandom(seed: 1401)
        var p = Path()
        for i in 0..<16 {
            let depth = CGFloat(i) / 15
            let y = 1.6 + depth * depth * 70
            let spread = 6 + depth * 26
            let x = Sun.x + rng.signed() * spread
            let len = 4 + depth * 12 + rng.unit() * 4
            p.addPath(Path.waver(from: x - len / 2, to: x + len / 2, y: y, amplitude: 0.25, seed: 1410 + UInt64(i), steps: 2)
                .strokedPath(StrokeStyle(lineWidth: 1 + depth * 0.8, lineCap: .round)))
        }
        return p
    }()

    var body: some View {
        Self.glints.applying(camera.transform).fill(color.opacity(0.85))
            .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
    }
}
