import SwiftUI
import NightstandCore

/// The world as a small diorama at a time of day: widgets, the home screen, the world view.
struct DioramaCanvas: View {
    let configuration: DioramaConfiguration
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cam = SceneCamera.diorama(size)
        let sky = configuration.sky
        let palette = ScenePalette.diorama(sky)
        let world = WorldArt.cached(world: configuration.world, palette: palette)
        let (waiting, waitingGlows) = WorldArt.waiting(count: configuration.world.shipsWaiting, night: palette.isNight)
        // nil = the lamp hasn't been lit tonight (yet): at dusk that unlit lantern is the
        // invitation to light it. Any level means it's burning (or out, for `.dark`).
        let lamp: LampLevel = configuration.lamp ?? .dark
        let lit = configuration.lamp != nil && lamp != .dark
        let moves = configuration.rendering == .animated && !reduceMotion
        let glows = palette.windowLit || palette.isNight ? world.glows + waitingGlows : []

        ZStack(alignment: .topLeading) {
            SkyLayer(palette: palette, camera: cam)
            if let stars = palette.stars {
                StarsLayer(color: stars, camera: cam, opacity: sky == .night ? 1 : 0.55)
            }
            Clouds(sky: sky, camera: cam)
            PaintingView(world.sky, palette: palette, camera: cam)
            if moves {
                TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
                    SeaLayer(palette: palette, camera: cam, drift: NightCanvas.drift(ctx.date))
                }
            } else {
                SeaLayer(palette: palette, camera: cam)
            }
            PaintingView(Self.bay(waiting), palette: palette, camera: cam)
            PaintingView(world.cove, palette: palette, camera: cam)
            if lit {
                if moves {
                    TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
                        LampLight(lamp: lamp, palette: palette, camera: cam,
                                  sweep: ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 18) / 18,
                                  showsBeam: sky != .day, time: ctx.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    LampLight(lamp: lamp, palette: palette, camera: cam, showsBeam: sky != .day)
                }
            }
            PaintingView(world.back, palette: palette, camera: cam)
            PaintingView(world.land, palette: palette, camera: cam)
            PaintingView(Lighthouse.painting(lamp: lit ? lamp : .dark, palette: lit ? palette : palette.unlit),
                         palette: lit ? palette : palette.unlit, camera: cam)
            PaintingView(world.harbor, palette: palette, camera: cam)
            if configuration.world.shipsDocked > 0 {
                // Last night's ship, tied up at the berth.
                PaintingView(Ships.painting(.voyager, at: Geo.berth, night: palette.isNight), palette: palette, camera: cam)
            }
            PaintingView(world.front, palette: palette, camera: cam)
            if !glows.isEmpty {
                GlowLayer(spots: glows, palette: palette, camera: cam, intensity: palette.isNight ? GlowLayer.townAtNight : 0.8)
            }
            if sky == .night || sky == .dusk {
                // After dark the near water dissolves into black, as on the night painting.
                NightCanvas.vignette(cam)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.description(configuration))
    }

    static func description(_ c: DioramaConfiguration) -> Text {
        let when: String = switch c.sky {
        case .day: "by day"
        case .dusk: "at dusk"
        case .night: "at night"
        case .dawn: "at dawn"
        }
        return Text("The lighthouse \(when). \(c.world.stage.title).")
    }

    static func bay(_ waiting: Painting) -> Painting {
        var p = Painting()
        p.append(waiting)
        return p
    }
}

/// At most two flat clouds (brief §1), by day and at dusk only.
struct Clouds: View {
    let sky: SkyTime
    let camera: SceneCamera

    var body: some View {
        let t = camera.transform
        let color: Color? = switch sky {
        case .day: Color(hex: 0xFFF8EC, opacity: 0.85)
        case .dusk: Color(hex: 0xF2A27C, opacity: 0.45)
        case .dawn: Color(hex: 0xF4AE88, opacity: 0.3)
        case .night: nil
        }
        if let color {
            Self.shapes.applying(t).fill(color)
                .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
        }
    }

    static let shapes: Path = {
        var p = Path()
        p.addPath(.hand([pt(-226, -112), pt(-214, -120), pt(-200, -118), pt(-190, -126), pt(-172, -124), pt(-162, -114),
                         pt(-150, -112), pt(-230, -110)], wobble: 0.6, seed: 1201))
        p.addPath(.hand([pt(30, -150), pt(40, -157), pt(54, -156), pt(62, -150), pt(72, -149), pt(26, -147)], wobble: 0.5, seed: 1202))
        return p
    }()
}

extension ScenePalette {
    /// By day the lantern glass is clear and the lamp rests.
    var unlit: ScenePalette {
        var p = self
        p.windowLit = false
        return p
    }
}
