import StoreKit
import SwiftUI
import NightstandCore
import NightstandScenes

/// Day and dusk: the world, full-bleed and quiet, and the lamp waiting to be lit.
///
/// Composition follows the brief's "taking things out" (Alto's Odyssey, ADA 2018): the painting
/// fills the screen; one line of progress sits at the top; the lamp control sits low and
/// centered between the world and the keeper's log. Lighting the lamp is a press-and-hold
/// ceremony — ring fills, haptics rise, the lamp catches with one bell note, a single beam
/// sweeps, and the screen goes to black as the night begins.
struct HomeView: View {

    @Environment(\.requestReview) private var requestReview
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// When the hold completed and the lamp caught. Drives the whole ignition overlay.
    @State private var ignitedAt: Date?
    /// The lamp control's center in global coordinates: the ignition's warmth spreads from there
    /// (the beam itself leaves the painted lantern).
    @State private var lampCenter: CGPoint = .zero

    // Sizes from the brief, scaled with Dynamic Type.
    @ScaledMetric(relativeTo: .title2) private var headlineSize: CGFloat = 26
    @ScaledMetric(relativeTo: .subheadline) private var sublineSize: CGFloat = 14
    @ScaledMetric(relativeTo: .callout) private var availabilitySize: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var storySize: CGFloat = 17
    @ScaledMetric(relativeTo: .caption) private var hintSize: CGFloat = 12

    /// Debug entry points appear in DEBUG builds, or in TestFlight when the tester turned them on.
    /// App Store builds never show them (D-25).
    static func showsDebug(_ model: AppModel) -> Bool {
        #if DEBUG
        Showcase.preset == nil   // screenshots show the app as players see it
        #else
        model.allowsDebugTools && model.state.preferences.showsDebugMenu
        #endif
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            ZStack {
                diorama(at: context.date)
                scrims
                content(now: context.date)
                if let ignitedAt {
                    HomeIgnitionOverlay(ignitedAt: ignitedAt, origin: lampCenter, reduceMotion: reduceMotion)
                }
            }
        }
        .onAppear { Feel.prepare() }
        .task(id: model.asksForReview) {
            // A moment after the morning gives way to Home, never over the ceremony itself.
            guard model.asksForReview else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            model.asksForReview = false
            requestReview()
        }
    }

    // MARK: Layers

    private func diorama(at now: Date) -> some View {
        let window = model.state.schedule.upcomingWindow(after: now, calendar: .current)
        return WorldDioramaView(DioramaConfiguration(
            world: model.world,
            sky: SkyTime.at(now, window: window),
            lamp: ignitedAt == nil ? nil : .steady,
            rendering: .animated))
            .ignoresSafeArea()
            .accessibilityElement()
            .accessibilityLabel(HomeCopy.worldDescription(model.world))
    }

    /// Just enough shade at the edges for white text on any sky; the middle stays untouched.
    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [DS.Home.topScrim, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 220)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, DS.Home.bottomScrim], startPoint: .top, endPoint: .bottom)
                .frame(height: 320)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func content(now: Date) -> some View {
        VStack(spacing: 0) {
            topBar
            if let notice = model.notice {
                HomeNoticeBanner(text: notice) {
                    withAnimation(DS.Motion.gentle) { model.notice = nil }
                }
                .padding(.top, 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Spacer(minLength: 24)
            bottomCluster(now: now)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .foregroundStyle(.white)
        .shadow(color: DS.Home.textShadow, radius: 10, y: 1)
        .opacity(ignitedAt == nil ? 1 : 0)
        // Faded-out buttons must not open a sheet as the night begins.
        .allowsHitTesting(ignitedAt == nil)
        .animation(.easeOut(duration: 0.8), value: ignitedAt)
        .animation(DS.Motion.gentle, value: model.notice)
    }

    // MARK: Header

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(HomeCopy.headline(progress: model.state.progress, streak: model.displayedStreak))
                    .font(DS.Font.title(headlineSize))
                Text(HomeCopy.subline(progress: model.state.progress, streak: model.displayedStreak))
                    .font(DS.Font.label(sublineSize))
                    .opacity(0.85)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if Self.showsDebug(model) {
                HomeCircleButton(symbol: "ant", label: "Debug") { router.sheet = .debug }
            }
            HomeCircleButton(symbol: "gearshape", label: "Settings") { router.sheet = .settings }
        }
    }

    // MARK: Lamp

    private func bottomCluster(now: Date) -> some View {
        let availability = model.availability
        let canLight = HomeCopy.isReady(availability)
        // In debug builds the lamp can always be lit: off-hours it lights a fast-forward night,
        // so the whole ceremony can be tried in the simulator at any time of day.
        let debugFastForward = !canLight && Self.showsDebug(model) && model.state.activeNight == nil

        return VStack(spacing: 14) {
            HStack(alignment: .center) {
                HomeCircleButton(symbol: "map", label: "World") { router.sheet = .world }
                Spacer()
                HomeLampControl(enabled: (canLight || debugFastForward) && ignitedAt == nil,
                                unavailableHint: HomeCopy.availabilityLine(availability)) {
                    ignite(fastForward: !canLight)
                }
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .global)
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { lampCenter = $0 }
                Spacer()
                HomeCircleButton(symbol: "book.closed", label: "Keeper's Log") { router.sheet = .log }
            }
            VStack(spacing: 6) {
                Text(HomeCopy.availabilityLine(availability))
                    .font(DS.Font.label(availabilitySize))
                if case .ready(let window) = availability, let hint = StandByGuide.lightingHint(window: window, now: now) {
                    Text(hint)
                        .font(DS.Font.label(hintSize))
                        .opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if debugFastForward {
                    Text("Debug · hold for a fast-forward night")
                        .font(DS.Font.label(hintSize))
                        .opacity(0.7)
                }
                // Tonight's voyage: where the ship is, then the passage from bedtime to wake.
                Text(HomeCopy.styled(HomeCopy.storyLine(availability, progress: model.state.progress,
                                                        lastNight: model.state.lastResult)))
                    .font(DS.Font.story(storySize))
                    .opacity(0.92)
                    .fixedSize(horizontal: false, vertical: true)
                    // Story, not instruction: past AX1 it would push the lamp up over the painting.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .padding(.top, 10)
                Button {
                    router.sheet = .settings
                } label: {
                    HomeVoyageLine(schedule: model.state.schedule, now: now)
                        .opacity(0.72)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HomeCopy.scheduleLine(model.state.schedule, near: now))
                .accessibilityHint("Opens settings")
            }
            .multilineTextAlignment(.center)
        }
    }

    // MARK: Ignition

    private func ignite(fastForward: Bool) {
        guard ignitedAt == nil else { return }
        Feel.lampLit()
        ignitedAt = .now
        Task { await finishCeremony(fastForward: fastForward) }
    }

    /// Lets the ceremony play to black, *then* lights the lamp. `lightLamp` flips the phase
    /// as soon as it writes the night, so calling it first would cut the ceremony short;
    /// the black hand-off makes the cross-fade into the (black) night view seamless.
    private func finishCeremony(fastForward: Bool) async {
        try? await Task.sleep(for: .seconds(HomeIgnitionOverlay.length(reduceMotion: reduceMotion)))
        do {
            try await model.lightLamp(fastForward: fastForward)
        } catch {
            // Availability changed during the ceremony (rare). Undo gently and say why.
            model.notice = HomeCopy.lightingFailed(error)
            withAnimation(.easeOut(duration: 0.8)) { ignitedAt = nil }
        }
    }
}

// MARK: - The lamp control

/// Press and hold ≈0.9 s: a gold ring fills while the lamp gathers light and the haptics rise.
/// Letting go early unwinds it gently. VoiceOver gets the same thing as one action.
private struct HomeLampControl: View {
    @ScaledMetric(relativeTo: .footnote) private var nudgeSize: CGFloat = 13
    var enabled: Bool
    var unavailableHint: String
    var onIgnite: () -> Void

    @State private var progress: Double = 0
    @State private var pressing = false
    @State private var holdTask: Task<Void, Never>?
    /// Shown briefly after a tap that was too short.
    @State private var nudge = false

    private let size = DS.Home.lampControlSize

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
            // The lamp: a warm core that gathers light as the ring fills.
            Circle()
                .fill(RadialGradient(colors: [DS.Color.lamp, DS.Color.lamp.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: size * 0.42))
                .scaleEffect(0.45 + 0.55 * progress)
                .opacity(enabled || progress > 0 ? 0.35 + 0.65 * progress : 0.15)
            Circle()
                .fill(enabled || progress > 0 ? DS.Color.lamp : DS.Color.moonlight.opacity(0.5))
                .frame(width: size * 0.16, height: size * 0.16)
                .shadow(color: DS.Color.lamp.opacity(enabled ? 0.6 : 0), radius: 6)
            Circle()
                .stroke(Color.white.opacity(enabled ? 0.28 : 0.14), lineWidth: 2.5)
                .padding(4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(DS.Color.lamp, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(4)
        }
        .frame(width: size, height: size)
        .scaleEffect(pressing ? 0.95 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 1), value: pressing)
        .overlay(alignment: .top) {
            if nudge {
                Text("Keep holding")
                    .font(DS.Font.label(nudgeSize))
                    .fixedSize()
                    .offset(y: -28)
                    .transition(.opacity)
            }
        }
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in begin() }
                .onEnded { _ in release() }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Light the lamp")
        .accessibilityHint(enabled ? "Lights the lamp for tonight" : unavailableHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            if enabled { onIgnite() }
        }
        .onDisappear { holdTask?.cancel() }
        // If lighting failed after ignition, the control comes back: unwind the full ring
        // so it can be held again.
        .onChange(of: enabled) { _, isEnabled in
            if isEnabled && !pressing {
                withAnimation(.spring(response: 0.45, dampingFraction: 1)) { progress = 0 }
            }
        }
    }

    private func begin() {
        guard enabled, !pressing, progress < 1 else { return }
        pressing = true
        withAnimation(.easeOut(duration: 0.2)) { nudge = false }
        holdTask = Task { @MainActor in
            let start = Date.now
            while !Task.isCancelled {
                let p = min(1, Date.now.timeIntervalSince(start) / DS.Home.holdDuration)
                progress = p
                Feel.lightingProgress(p)
                if p >= 1 {
                    pressing = false
                    onIgnite()
                    return
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func release() {
        guard pressing else { return }
        pressing = false
        holdTask?.cancel()
        guard progress < 1 else { return }
        Feel.lightingProgress(0)
        let wasShortTap = progress < 0.35
        withAnimation(.spring(response: 0.45, dampingFraction: 1)) { progress = 0 }
        if wasShortTap {
            withAnimation(.easeOut(duration: 0.25)) { nudge = true }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeIn(duration: 0.4)) { nudge = false }
            }
        }
    }
}

// MARK: - Ignition overlay

/// The lamp catches: a warm bloom spreads from the control, one beam sweeps the sky from the
/// painted lantern, then everything fades to black for the night. Time-driven (not
/// transaction-driven) so the choreography is exact and survives re-renders.
private struct HomeIgnitionOverlay: View {
    var ignitedAt: Date
    var origin: CGPoint
    var reduceMotion: Bool

    /// Seconds from ignition until the screen is fully black.
    static func length(reduceMotion: Bool) -> Double {
        reduceMotion ? 1.6 : DS.Home.ceremonyLength
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(ignitedAt)
            GeometryReader { geo in
                let frame = geo.frame(in: .global)
                let bloom = CGPoint(x: origin.x - frame.minX, y: origin.y - frame.minY)
                // The diorama fills this same full-screen frame, so the painted lantern is here.
                let lantern = WorldDioramaView.lampPoint(in: geo.size)
                let reach = hypot(geo.size.width, geo.size.height)
                Canvas { ctx, size in
                    draw(in: &ctx, size: size, t: t, bloom: bloom, lantern: lantern, reach: reach)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize, t: Double, bloom center: CGPoint, lantern: CGPoint, reach: CGFloat) {
        let glow: Double
        let beam: Double?
        let blackout: Double
        if reduceMotion {
            // Cross-fades only: the light comes up, then the screen dims to black.
            glow = ExperienceEase.inOut(t / 0.6)
            beam = nil
            blackout = ExperienceEase.inOut((t - 0.9) / 0.7)
        } else {
            glow = ExperienceEase.out(t / DS.Home.lampFadeUp)
            let b = (t - DS.Home.beamDelay) / DS.Home.beamSweep
            beam = b > 0 && b < 1 ? ExperienceEase.inOut(b) : nil
            blackout = ExperienceEase.in((t - DS.Home.beamDelay - DS.Home.beamSweep) / DS.Home.blackoutDuration)
        }

        ctx.blendMode = .plusLighter
        // Bloom: the lamp's warmth filling the room.
        let radius = 60 + reach * 0.5 * glow
        let bloom = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        ctx.fill(bloom, with: .radialGradient(
            Gradient(colors: [DS.Color.lamp.opacity(0.7 * glow), DS.Color.lamp.opacity(0.22 * glow), .clear]),
            center: center, startRadius: 0, endRadius: radius))

        // One beam from the painted lantern, sweeping left to right across the sky, brightest
        // mid-sweep. The warmth fills the room from the player's own lamp; the light itself
        // leaves the lighthouse.
        if let beam {
            let angle = Angle.degrees(-165 + 150 * beam).radians
            let spread = Angle.degrees(7).radians
            var wedge = Path()
            wedge.move(to: lantern)
            wedge.addLine(to: CGPoint(x: lantern.x + reach * cos(angle - spread), y: lantern.y + reach * sin(angle - spread)))
            wedge.addLine(to: CGPoint(x: lantern.x + reach * cos(angle + spread), y: lantern.y + reach * sin(angle + spread)))
            wedge.closeSubpath()
            let strength = sin(Double.pi * beam)
            ctx.fill(wedge, with: .radialGradient(
                Gradient(colors: [DS.Color.lamp.opacity(0.55 * strength), DS.Color.lamp.opacity(0.12 * strength), .clear]),
                center: lantern, startRadius: 0, endRadius: reach))
        }

        ctx.blendMode = .normal
        if blackout > 0 {
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(blackout)))
        }
    }
}

/// Small easing helpers for time-driven choreography (inputs are clamped to 0…1).
enum ExperienceEase {
    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func out(_ x: Double) -> Double { let c = clamp(x); return 1 - pow(1 - c, 3) }
    static func `in`(_ x: Double) -> Double { let c = clamp(x); return c * c * c }
    static func inOut(_ x: Double) -> Double {
        let c = clamp(x)
        return c < 0.5 ? 4 * c * c * c : 1 - pow(-2 * c + 2, 3) / 2
    }
}

// MARK: - Small pieces

/// A quiet round button that sits on the painting.
struct HomeCircleButton: View {
    var symbol: String
    var label: String
    var action: () -> Void

    var body: some View {
        Button {
            Feel.tick()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 46, height: 46)
                .background(.ultraThinMaterial, in: Circle())
                .environment(\.colorScheme, .dark)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel(label)
    }
}

/// Bedtime to wake as a small passage: the moon, a dotted line carrying the night's length, the
/// sunrise. Falls back to the plain "Bedtime · Wake" line when it doesn't fit on one line.
private struct HomeVoyageLine: View {
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13
    @ScaledMetric(relativeTo: .footnote) private var dotsWidth: CGFloat = 20
    var schedule: SleepSchedule
    var now: Date

    var body: some View {
        let length = HomeCopy.nightLength(schedule.upcomingWindow(after: now, calendar: .current).duration)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                Image(systemName: "moon.stars.fill")
                Text(HomeCopy.clock(schedule.bedtime, near: now))
                dots
                Text(length)
                dots
                Text(HomeCopy.clock(schedule.wake, near: now))
                Image(systemName: "sunrise.fill")
            }
            .symbolRenderingMode(.hierarchical)
            .fixedSize()
            Text(HomeCopy.scheduleLine(schedule, near: now))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(DS.Font.label(size))
    }

    private var dots: some View {
        HomeDottedRule()
            .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.01, 4.5]))
            .frame(width: dotsWidth, height: 2)
    }
}

private struct HomeDottedRule: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
        }
    }
}

/// A notice from the model (e.g. Live Activities are off). Cream on anything, dismissable.
private struct HomeNoticeBanner: View {
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 14
    var text: String
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(text)
                .font(DS.Font.label(textSize))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(DS.Color.ink)
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background(DS.Color.cream, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }
}

// MARK: - Copy

/// Every word on the home screen. Short, warm, never scolding (brief §6).
enum HomeCopy {
    static func headline(progress: WorldProgress, streak: Int) -> String {
        if streak > 0 { return streak == 1 ? "1 night in a row" : "\(streak) nights in a row" }
        return progress.nightsKept == 0 ? "Welcome, keeper" : "A new run begins"
    }

    /// The best run is worth a mention only when it is more than the run under way, and more than
    /// a single night ("Best 1 · 1 ship" reads like a placeholder; the widget's `bestLine` never
    /// shows a best of 1 either). The morning card's stats follow the same rule.
    static func showsBest(_ best: Int, current: Int) -> Bool {
        best > max(current, 1)
    }

    static func subline(progress: WorldProgress, streak: Int) -> String {
        var parts: [String] = []
        if showsBest(progress.bestStreak, current: streak) { parts.append("Best \(progress.bestStreak)") }
        if progress.shipsDocked > 0 {
            parts.append(progress.shipsDocked == 1 ? "1 ship in the harbor" : "\(progress.shipsDocked) ships in the harbor")
        }
        if progress.shipsWaiting > 0 {
            parts.append("\(progress.shipsWaiting) waiting offshore")
        }
        return parts.isEmpty ? "Light the lamp at bedtime." : parts.joined(separator: " · ")
    }

    static func isReady(_ availability: LightingAvailability) -> Bool {
        if case .ready = availability { return true }
        return false
    }

    static func availabilityLine(_ availability: LightingAvailability) -> String {
        switch availability {
        case .ready: "Hold to light the lamp"
        case .tooEarly(let opensAt, _): "The lamp can be lit from \(opensAt.formatted(date: .omitted, time: .shortened))"
        case .alreadyKept: "The lamp rests until dusk"
        case .alreadyLit: "The lamp is lit"
        }
    }

    /// One line of story under the lamp: where tonight's ship is. Ship names are italic, as ship
    /// names are in print (`*…*`, see `styled`). The phrasing is picked by ship, so it holds all
    /// evening (day and dusk read as a pair) and changes when the next ship sails.
    static func storyLine(_ availability: LightingAvailability, progress: WorldProgress, lastNight: NightResult?) -> String {
        let evening: Bool
        switch availability {
        case .alreadyLit(let night):
            return "The *\(night.shipName)* is on her way."
        case .alreadyKept:
            guard let lastNight else { return "The harbor is quiet until dusk." }
            return lastNight.shipsArrived > 0 ? "The *\(lastNight.shipName)* is safe in the harbor."
                : "The *\(lastNight.shipName)* is anchored offshore, safe."
        case .ready: evening = true
        case .tooEarly: evening = false
        }

        // A delayed ship comes first: she comes in with the next good night.
        if progress.shipsWaiting > 0 {
            let first = "The *\(ShipNames.name(forShip: progress.shipsDocked))* is"
            let who = progress.shipsWaiting == 1 ? first : "\(progress.shipsWaiting) ships are"
            return evening ? "\(who) waiting offshore for your light." : "\(who) waiting offshore, safe and close."
        }

        let index = progress.nextShipIndex
        let ship = "*\(ShipNames.name(forShip: index))*"
        if progress.shipsDocked == 0 && progress.nightsKept == 0 {
            return evening ? "Your first ship, the \(ship), is watching for your light."
                : "Your first ship, the \(ship), sets sail at dusk."
        }
        let lines = evening ? [
            "The \(ship) is watching for your light.",
            "The \(ship) is out past the point.",
            "The \(ship) is making for the harbor.",
            "The \(ship) sails tonight. Guide her in.",
        ] : [
            "The \(ship) sets sail at dusk.",
            "The \(ship) is still far out at sea.",
            "The \(ship) will be in sight by dusk.",
        ]
        return lines[index % lines.count]
    }

    /// A story line with its `*ship name*` set in italics.
    static func styled(_ line: String) -> AttributedString {
        (try? AttributedString(markdown: line)) ?? AttributedString(line)
    }

    /// The night's length for the voyage line: "8h", "7h 45m".
    static func nightLength(_ duration: TimeInterval, locale: Locale = .current) -> String {
        Duration.seconds(duration.rounded()).formatted(.units(allowed: [.hours, .minutes], width: .narrow).locale(locale))
    }

    /// "Bedtime 10:30 · Wake 6:30" — no AM/PM; context makes it obvious and it stays short.
    static func scheduleLine(_ schedule: SleepSchedule, near now: Date) -> String {
        "Bedtime \(clock(schedule.bedtime, near: now)) · Wake \(clock(schedule.wake, near: now))"
    }

    static func clock(_ time: ClockTime, near now: Date) -> String {
        time.on(now, calendar: .current).formatted(SceneClockText.format)
    }

    static func lightingFailed(_ error: Error) -> String {
        if case NightEngineError.notLightable(let availability) = error {
            switch availability {
            case .tooEarly(let opensAt, _): return "The lamp can be lit from \(opensAt.formatted(date: .omitted, time: .shortened))."
            case .alreadyKept: return "Tonight is already kept. The lamp rests until dusk."
            case .alreadyLit: return "The lamp is already lit."
            case .ready: break
            }
        }
        return "The lamp didn't catch. Try again in a moment."
    }

    static func worldDescription(_ world: WorldSnapshot) -> String {
        let built = world.unlockedPieceIDs.count
        return built == 0 ? "The lighthouse on its cliff, \(world.stage.title.lowercased())."
            : "The lighthouse and its world: \(world.stage.title.lowercased()), \(built) things built."
    }
}
