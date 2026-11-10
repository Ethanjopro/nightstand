import SwiftUI
import NightstandCore

/// Where the clock and caption go, in view points.
struct NightTypeLayout {
    var clockSize: CGFloat
    var captionSize: CGFloat
    var origin: CGPoint
    var alignment: HorizontalAlignment
    var width: CGFloat
    /// Rough bounds of the type, kept clear of stars.
    var bounds: CGRect

    /// `insets`: edges the type keeps clear of (`sceneTypeInsets`); zero outside the app.
    static func make(_ camera: SceneCamera, insets: EdgeInsets = EdgeInsets()) -> NightTypeLayout {
        let w = camera.size.width, h = camera.size.height, m = camera.margin
        if camera.isWide {
            // ~74 pt digits in the 160 pt band (brief §3: ~76 pt), caption ≥16 pt.
            let clock = h * 0.46, caption = max(11, h * 0.104)
            let width = clock * 2.95
            // In the app's landscape night the island or notch sits along one side: the type
            // starts past it rather than under it.
            let x = max(m, insets.leading)
            return NightTypeLayout(clockSize: clock, captionSize: caption, origin: CGPoint(x: x, y: m - clock * 0.205),
                                   alignment: .leading, width: width,
                                   bounds: CGRect(x: x, y: m, width: width, height: clock * 0.78 + caption * 1.5))
        }
        let clock = min(w * 0.3, h * 0.13), caption = max(13, clock * 0.22)
        let top = max(h * 0.11, insets.top)
        return NightTypeLayout(clockSize: clock, captionSize: caption, origin: CGPoint(x: 0, y: top - clock * 0.205),
                               alignment: .center, width: w,
                               bounds: CGRect(x: w / 2 - clock * 1.5, y: top, width: clock * 3, height: clock * 0.8 + caption * 1.6))
    }
}

/// The night painting at a size. Static layers are built once per configuration; only the few
/// moving layers sit inside TimelineViews in the app.
struct NightCanvas: View {
    let configuration: NightSceneConfiguration
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sceneMotion) private var motion
    @Environment(\.sceneTypeInsets) private var typeInsets

    private var camera: SceneCamera { .night(size) }
    private let palette = ScenePalette.night

    var body: some View {
        let cam = camera
        let world = WorldArt.cached(world: configuration.world, palette: palette)
        let (waiting, waitingGlows) = WorldArt.waiting(count: configuration.world.shipsWaiting, night: true)
        let type = NightTypeLayout.make(cam, insets: typeInsets)
        let moves = configuration.rendering == .animated && !reduceMotion
        let lamp = configuration.lamp

        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Color.black
                SkyLayer(palette: palette, camera: cam)
                dawnGlow(cam)
                if moves {
                    TimelineView(.animation(minimumInterval: motion.interval(1 / 15, quiet: 1 / 2))) { ctx in
                        StarsLayer(color: palette.stars!, camera: cam, avoid: [type.bounds],
                                   twinkle: ctx.date.timeIntervalSinceReferenceDate / 9, maxCount: cam.isWide ? 26 : 14)
                    }
                } else {
                    StarsLayer(color: palette.stars!, camera: cam, avoid: [type.bounds], maxCount: cam.isWide ? 26 : 14)
                }
                if moves {
                    TimelineView(.animation(minimumInterval: motion.interval(1 / 20, quiet: 1 / 4))) { ctx in
                        SeaLayer(palette: palette, camera: cam, drift: Self.drift(ctx.date))
                    }
                } else {
                    SeaLayer(palette: palette, camera: cam)
                }
                PaintingView(Self.far(waiting: waiting), palette: palette, camera: cam)
                PaintingView(world.cove, palette: palette, camera: cam)
                if moves {
                    TimelineView(.animation(minimumInterval: motion.interval(1 / 20, quiet: 1 / 6))) { ctx in
                        LampLight(lamp: lamp, palette: palette, camera: cam,
                                  sweep: ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 18) / 18,
                                  time: ctx.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    LampLight(lamp: lamp, palette: palette, camera: cam)
                }
                PaintingView(world.back, palette: palette, camera: cam)
                PaintingView(world.land, palette: palette, camera: cam)
                PaintingView(Lighthouse.painting(lamp: lamp, palette: palette), palette: palette, camera: cam)
                PaintingView(world.harbor, palette: palette, camera: cam)
                voyage(cam, moves: moves)
                PaintingView(world.front, palette: palette, camera: cam)
                GlowLayer(spots: world.glows + waitingGlows, palette: palette, camera: cam, intensity: GlowLayer.townAtNight)
                Self.vignette(cam)
            }
            // The painting is described once; the clock and caption read as themselves.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.description(configuration))
            typeBlock(type)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    static func description(_ c: NightSceneConfiguration) -> Text {
        switch c.lamp {
        case .steady: Text("The lighthouse at night, its lamp burning steady")
        case .flicker: Text("The lighthouse at night, its lamp flickering")
        case .dim: Text("The lighthouse at night, its lamp burning low")
        case .dark: Text("The lighthouse at night, its lamp out for now")
        }
    }

    /// The sea and rocks dissolve into black at the bottom edge, so the painting floats in the
    /// black of the bezel and StandBy's edge clipping never cuts anything (brief §4).
    static func vignette(_ cam: SceneCamera) -> some View {
        let h = cam.size.height
        let band = h * (cam.isWide ? 0.16 : 0.3)
        return Rectangle()
            .fill(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
            .frame(width: cam.size.width, height: band)
            .offset(y: h - band)
            .allowsHitTesting(false)
    }

    /// Crests drift a few units and back, never accumulating.
    static func drift(_ date: Date) -> CGFloat {
        CGFloat(sin(date.timeIntervalSinceReferenceDate / 7 * .pi) * 3)
    }

    static func far(waiting: Painting) -> Painting {
        var p = Painting()
        p.append(waiting)
        return p
    }

    // MARK: Dawn

    /// A faint warm band low on the horizon in the last 45 minutes before wake-up.
    @ViewBuilder private func dawnGlow(_ cam: SceneCamera) -> some View {
        if let wake = configuration.wake {
            let glow = Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0x3A1410, opacity: 0), Color(hex: 0x5A2018)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: cam.size.width, height: cam.size.height * 0.28)
                .offset(y: cam.horizonY - cam.size.height * 0.28)
            let dawnStart = wake.addingTimeInterval(-45 * 60)
            switch configuration.rendering {
            case .still:
                glow.appears(at: dawnStart)
            case .animated where configuration.at == nil:
                // In the app on a real night the glow has to keep up with the clock.
                TimelineView(.everyMinute) { ctx in
                    glow.opacity(Self.dawn(ctx.date, start: dawnStart))
                }
            case .animated, .snapshot:
                glow.opacity(Self.dawn(configuration.at ?? Date(), start: dawnStart))
            }
        }
    }

    static func dawn(_ now: Date, start: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(start) / (45 * 60)))
    }

    // MARK: The voyage

    @ViewBuilder private func voyage(_ cam: SceneCamera, moves: Bool) -> some View {
        if let range = configuration.voyage {
            let startX = cam.worldX(screen: cam.margin + 6 * cam.scale)
            switch configuration.rendering {
            case .still:
                StillVoyage(range: range, camera: cam, startX: startX, palette: palette)
            case .snapshot:
                ShipOnVoyage(progress: configuration.shipProgress(), startX: startX, camera: cam, palette: palette)
            case .animated:
                if moves {
                    TimelineView(.animation(minimumInterval: motion.interval(1 / 10, quiet: 1 / 2))) { ctx in
                        ShipOnVoyage(progress: configuration.shipProgress(now: ctx.date), startX: startX, camera: cam, palette: palette,
                                     bob: sin(ctx.date.timeIntervalSinceReferenceDate * 1.3) * 0.5)
                    }
                } else {
                    ShipOnVoyage(progress: configuration.shipProgress(), startX: startX, camera: cam, palette: palette)
                }
            }
        }
    }

    // MARK: Type

    private func typeBlock(_ t: NightTypeLayout) -> some View {
        VStack(alignment: t.alignment, spacing: -t.clockSize * 0.1) {
            SceneClockText(configuration.clock)
                .font(.system(size: t.clockSize, weight: .medium, design: .rounded))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let caption = configuration.caption {
                captionText(caption, alignment: t.alignment == .leading ? .leading : .center)
                    .font(.system(size: t.captionSize, weight: .medium, design: .rounded))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                    .padding(.leading, t.alignment == .leading ? t.clockSize * 0.045 : 0)
            }
        }
        .frame(width: t.width, alignment: t.alignment == .leading ? .leading : .center)
        .offset(x: t.origin.x, y: t.origin.y)
    }

    /// Widgets and the Live Activity let the system keep the caption current; the app ticks it
    /// once a minute ("Lamp lit 3h 12m"); snapshots and fast-forward nights use `at`.
    /// With a named ship, "Lamp lit" gives way to "The Marigold reached port" when she docks:
    /// in a Live Activity by timer (`disappears(at:)` / `appears(at:)`, D-02), since nothing else
    /// will update it before the player wakes.
    @ViewBuilder private func captionText(_ caption: SceneCaption, alignment: Alignment) -> some View {
        switch configuration.rendering {
        case .still:
            if let arrival = configuration.arrivalCaption {
                // `disappears(at:)` erases with a full-size colour, which would take all the space
                // offered; so both lines are laid out once, hidden, and the timed pair is drawn
                // over that line-sized box.
                ZStack(alignment: alignment) {
                    SceneCaptionText(caption)
                    Self.arrivalText(arrival.text)
                }
                .hidden()
                .overlay(alignment: alignment) {
                    ZStack(alignment: alignment) {
                        SceneCaptionText(caption)
                            .frame(maxWidth: .infinity, alignment: alignment)
                            .disappears(at: arrival.at)
                        Self.arrivalText(arrival.text)
                            .frame(maxWidth: .infinity, alignment: alignment)
                            .appears(at: arrival.at)
                    }
                }
            } else {
                SceneCaptionText(caption)
            }
        case .animated where configuration.at == nil:
            TimelineView(.everyMinute) { ctx in captionLine(caption, at: ctx.date) }
        case .animated, .snapshot:
            captionLine(caption, at: configuration.at ?? Date())
        }
    }

    @ViewBuilder private func captionLine(_ caption: SceneCaption, at date: Date) -> some View {
        if let arrival = configuration.arrivalCaption, date >= arrival.at {
            Self.arrivalText(arrival.text)
        } else {
            SceneCaptionText(caption, at: date)
        }
    }

    /// One line at the caption's size; a long name ("The Saltwater Rose reached port") shrinks a
    /// little rather than wrap or run into the beam.
    static func arrivalText(_ text: String) -> some View {
        Text(text).minimumScaleFactor(0.7)
    }
}

/// Tonight's ship, placed from its progress (app and snapshots).
struct ShipOnVoyage: View {
    let progress: Double
    let startX: CGFloat
    let camera: SceneCamera
    let palette: ScenePalette
    var bob: Double = 0

    var body: some View {
        let (point, scale) = Geo.voyage(progress, startX: startX)
        let w = CGPoint(x: point.x, y: point.y + CGFloat(bob) * 0.4)
        ZStack(alignment: .topLeading) {
            PaintingView(Ships.painting(.voyager, at: w, scale: scale, night: palette.isNight), palette: palette, camera: camera)
            if palette.isNight, let l = Ships.lightPoint(.voyager, at: w, scale: scale) {
                // Tonight's ship carries the lamp's gold, as the Lock Screen's running light does;
                // the town's lights sit a step lower.
                GlowLayer(spots: [GlowSpot(point: l, radius: 3.4, ink: .lampGlow)], palette: palette, camera: camera)
                PaintingView({ var p = Painting(); p.fill(.blob(center: l, radius: 1.1, seed: 9), .lampGlow); return p }(),
                             palette: palette, camera: camera)
            }
        }
    }
}

/// The voyage in a widget or Live Activity, where nothing may run: one running light glides
/// along the wake line toward the harbor (TimerGlide), and the ship appears at its berth
/// when the voyage ends.
struct StillVoyage: View {
    let range: ClosedRange<Date>
    let camera: SceneCamera
    let startX: CGFloat
    let palette: ScenePalette

    var body: some View {
        let a = camera.point(pt(startX, Geo.routeY + 0.5))
        let b = camera.point(pt(Geo.harborTurn.x + 6, Geo.routeY + 0.5))
        let thickness = max(1.5, camera.scale * 2.2)
        // The glide reaches the harbor mouth a little before arrival; the berth then fills.
        let glideEnd = range.lowerBound.addingTimeInterval(range.upperBound.timeIntervalSince(range.lowerBound) * 0.9)
        ZStack(alignment: .topLeading) {
            TimerGlide(from: range.lowerBound, to: glideEnd, trail: 0.035) {
                Capsule().fill(palette.lampGlow)
                    .frame(height: thickness)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(width: max(1, b.x - a.x), height: thickness * 3)
            .offset(x: a.x, y: a.y - thickness * 1.5)

            ShipOnVoyage(progress: 1, startX: startX, camera: camera, palette: palette)
                .appears(at: range.upperBound)
        }
        .frame(width: camera.size.width, height: camera.size.height, alignment: .topLeading)
    }
}
