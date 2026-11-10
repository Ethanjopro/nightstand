import SwiftUI
import UIKit
import NightstandCore
import NightstandScenes

/// The in-app night: a whole night playable without a charging stand. The phone becomes the
/// lighthouse — a black screen, the lamp, the ship's slow voyage and the time.
///
/// It asks nothing of the player (the ideal night has no phone use): no sound, no prompts,
/// no badges. A tap brings up two faint controls for a few seconds; otherwise nothing.
struct NightView: View {
    @ScaledMetric(relativeTo: .subheadline) private var noticeSize: CGFloat = 14
    var night: ActiveNight

    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var controlsVisible = false
    /// Low Power Mode keeps the painting quiet even with the controls up.
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var hideTask: Task<Void, Never>?
    @State private var confirmingEnd = false

    var body: some View {
        // Fast-forward nights tick once a real second (one scene minute); real nights only need
        // a periodic re-read of the lamp, because the scene animates itself and the clock is live.
        // The painting fills the screen, but the clock and caption keep clear of the safe area:
        // in landscape the island or notch sits along one side, right where the type begins.
        GeometryReader { safe in
            TimelineView(.periodic(from: .now, by: night.isFastForward ? 1 : 20)) { context in
                NightSceneView(sceneConfiguration(now: context.date))
                    .environment(\.sceneMotion, quiet ? .quiet : .full)
                    .environment(\.sceneTypeInsets, safe.safeAreaInsets)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(NightViewCopy.sceneDescription(night: night, lamp: model.currentLamp,
                                                                       arrival: model.voyageEnd, now: context.date))
            }
            .ignoresSafeArea()
        }
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { showControls() }
        .overlay { veil }
        .overlay(alignment: .bottom) { controls }
        .overlay(alignment: .top) { noticeLine }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            // Something worth knowing at bedtime (e.g. Live Activities are off, so StandBy won't
            // show the lamp): let it be read once, faintly, then fade with the controls.
            if model.notice != nil { showControls() }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            hideTask?.cancel()
        }
        .task(id: night.id) { await pollForMorning() }
        .task {
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange) {
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
        .task(id: night.id) { await refreshAtWake() }
        // Usage written by a detector (another process, or the debug menu) should reach the
        // lamp and the Live Activity right away, not at the next poll.
        .onChange(of: model.ledger) { Task { await model.refresh() } }
        .confirmationDialog("End the night?", isPresented: $confirmingEnd, titleVisibility: .visible) {
            Button("End the night") { Task { await model.endNight() } }
            Button("Keep the lamp lit", role: .cancel) { scheduleHide() }
        } message: {
            Text(NightViewCopy.endingConsequence(night: night, ledger: model.ledger, at: .now))
        }
    }

    // MARK: Scene

    private func sceneConfiguration(now: Date) -> NightSceneConfiguration {
        let timeline = InAppNightTimeline(night: night, schedule: model.state.schedule)
        let voyageEnd = model.voyageEnd ?? night.window.end
        guard night.isFastForward else {
            return NightSceneConfiguration(
                world: model.world, lamp: model.currentLamp,
                voyage: night.litAt...max(night.litAt, voyageEnd), wake: night.window.end,
                at: nil, clock: .live, caption: .litSince(night.litAt), rendering: .animated)
        }
        let sceneNow = timeline.scene(now)
        return NightSceneConfiguration(
            world: model.world, lamp: model.currentLamp,
            voyage: timeline.litAt...max(timeline.litAt, timeline.arrival(voyageEnd)),
            wake: timeline.scene(night.window.end),
            at: sceneNow, clock: .fixed(sceneNow), caption: .litSince(timeline.litAt), rendering: .animated)
    }

    // MARK: Veil

    /// The painting was tuned for a 160 pt strip; full screen at 2 a.m. its sea is a bright slab
    /// on the nightstand. Once the controls have gone, a black veil settles over everything, so the
    /// room stays dark and the lamp is still the brightest thing in it. A tap lifts it with the
    /// controls. Taps pass through it.
    /// Nobody is looking: the veil is down, or the phone is saving power.
    private var quiet: Bool { !(controlsVisible || voiceOver) || lowPower }

    private var veil: some View {
        let lifted = controlsVisible || voiceOver
        return Color.black
            .opacity(lifted ? 0 : DS.Night.veil)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(.easeInOut(duration: lifted ? 0.35 : 0.9), value: lifted)
    }

    // MARK: Controls

    private var controls: some View {
        let visible = controlsVisible || voiceOver
        return HStack(spacing: 12) {
            NightControlButton(title: "End the night") { confirmingEnd = true }
            if HomeView.showsDebug(model) {
                NightControlButton(title: "Debug") { router.sheet = .debug }
            }
        }
        .padding(.bottom, 28)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .animation(.easeInOut(duration: visible ? 0.35 : 0.9), value: visible)
    }

    /// A pending notice, shown only alongside the controls and in the same faint ink.
    @ViewBuilder
    private var noticeLine: some View {
        if let notice = model.notice {
            let visible = controlsVisible || voiceOver
            Text(notice)
                .font(DS.Font.label(noticeSize))
                .foregroundStyle(DS.Night.controlInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .padding(.horizontal, 32)
                .padding(.top, 24)
                .opacity(visible ? 1 : 0)
                .animation(.easeInOut(duration: visible ? 0.35 : 0.9), value: visible)
                .allowsHitTesting(false)
        }
    }

    private func showControls() {
        controlsVisible = true
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(DS.Night.controlsLinger))
            guard !Task.isCancelled, !confirmingEnd else { return }
            controlsVisible = false
        }
    }

    // MARK: Morning

    /// A fast-forward night resolves into the morning on its own; a real one catches up too
    /// if the app stayed open all night.
    private func pollForMorning() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(DS.Night.refreshInterval))
            guard !Task.isCancelled else { return }
            await model.refresh()
        }
    }

    /// One precise refresh right at wake-up, so morning arrives on the minute, not up to a poll late.
    private func refreshAtWake() async {
        let wait = night.window.end.timeIntervalSinceNow + 0.5
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        guard !Task.isCancelled else { return }
        await model.refresh()
    }
}

/// Maps real time onto the night the scene shows. For a real night this is the identity.
/// A fast-forward night (debug) plays one hour per real minute starting from the player's own
/// bedtime, so *every* date handed to the scene — voyage, wake, the moment, the clock and the
/// caption's anchor — must live on that one timeline, or the ship and the clock disagree.
struct InAppNightTimeline {
    let night: ActiveNight
    /// The scene-time moment the lamp was lit: the player's bedtime for a fast-forward night.
    let litAt: Date

    init(night: ActiveNight, schedule: SleepSchedule, calendar: Calendar = .current) {
        self.night = night
        litAt = night.isFastForward ? schedule.window(forEvening: night.litAt, calendar: calendar).start : night.litAt
    }

    func scene(_ real: Date) -> Date {
        guard night.isFastForward else { return real }
        return litAt.addingTimeInterval(real.timeIntervalSince(night.litAt) * night.timeScale)
    }

    /// The ship's arrival in scene time. Lateness past wake-up isn't compressed: a ship that is
    /// 75 minutes late reads 75 minutes late on the scene clock too.
    func arrival(_ voyageEnd: Date) -> Date {
        guard night.isFastForward else { return voyageEnd }
        return scene(night.window.end).addingTimeInterval(voyageEnd.timeIntervalSince(night.window.end))
    }
}

extension DS.Night {
    /// How dark the veil over the in-app night is. The clock (#FFEBDF) under it stays about 5:1.
    static let veil: Double = 0.45
}

/// A faint, tappable label on the night: barely there, readable when wanted.
private struct NightControlButton: View {
    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 15
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DS.Font.label(titleSize))
                .foregroundStyle(DS.Night.controlInk)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .overlay(Capsule().strokeBorder(DS.Night.controlHairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Night words: few, and kind.
enum NightViewCopy {
    /// What ending now would mean for the ship, worked out with the same rules that will score it.
    static func endingConsequence(night: ActiveNight, ledger: UsageLedger?, at now: Date) -> String {
        // Exactly the engine's scoring, including the time scale of fast-forward nights.
        let score = NightScoring.score(window: night.window, litAt: night.litAt, endedAt: now,
                                       ledger: ledger ?? UsageLedger(nightID: night.id), timeScale: night.timeScale)
        switch score.outcome {
        case .clearNight, .briefGlance: return "The ship is nearly in. She'll still make port on time."
        case .lateArrival: return "The ship would come in late, but safe."
        case .waitedOffshore: return "The ship would wait offshore, safe, for your next good night."
        }
    }

    static func sceneDescription(night: ActiveNight, lamp: LampLevel, arrival: Date?, now: Date) -> String {
        let light: String = switch lamp {
        case .steady: "The lamp is burning"
        case .flicker: "The lamp flickers"
        case .dim: "The lamp burns low"
        case .dark: "The lamp is resting"
        }
        guard let arrival else { return "\(light). The \(night.shipName) is on her way." }
        if now >= arrival { return "\(light). The \(night.shipName) has reached port." }
        return "\(light). The \(night.shipName) is on her way, due by \(arrival.formatted(date: .omitted, time: .shortened))."
    }
}
