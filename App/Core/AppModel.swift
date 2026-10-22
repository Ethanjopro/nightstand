import Foundation
import Observation
import WidgetKit
import NightstandCore

/// What the app should be showing.
enum AppPhase: Equatable {
    /// First launch.
    case onboarding
    /// Daytime / dusk: the world, and the lamp waiting to be lit.
    case day
    /// The lamp is lit.
    case night(ActiveNight)
    /// A resolved night whose "While you slept" hasn't been seen yet.
    case morning(NightResult)
}

/// The app's single source of truth. Wraps the shared store + rules engine and performs the
/// side effects around them: Live Activity, detectors, widget reloads.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var state: GameState
    /// Usage recorded for the active night (refreshed with the state).
    private(set) var ledger: UsageLedger?
    /// The most recent user-facing problem (e.g. Live Activities turned off).
    var notice: String?

    let store: SharedStore
    let simulated: SimulatedDetector
    let liveActivity: LiveActivityControlling
    let stillness: StillnessProviding
    private(set) var detector: PhoneUseDetector
    private let calendar: Calendar
    private var storeObserver: DarwinObserver?

    init(store: SharedStore = .shared,
         liveActivity: LiveActivityControlling? = nil,
         stillness: StillnessProviding? = nil,
         calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
        self.state = store.load()
        self.simulated = SimulatedDetector(store: store)
        self.liveActivity = liveActivity ?? LiveActivityController()
        self.stillness = stillness ?? MotionStillness()
        self.detector = simulated
        self.detector = DetectorFactory.make(preferences: state.preferences, store: store, simulated: simulated)
        self.ledger = state.activeNight.map { store.ledger(for: $0.id) }
        storeObserver = DarwinObserver(name: SharedStore.didChangeNotification) { [weak self] in
            Task { @MainActor in self?.reload() }
        }
        LampServiceRegistry.current = self
    }

    var engine: NightEngine { NightEngine(calendar: calendar, clock: SystemClock()) }

    // MARK: Derived

    var phase: AppPhase {
        if !state.hasOnboarded { return .onboarding }
        if let night = state.activeNight { return .night(night) }
        if let morning = state.unseenMorning { return .morning(morning) }
        return .day
    }

    var availability: LightingAvailability { engine.availability(in: state) }

    var world: WorldSnapshot { state.worldSnapshot }

    /// The streak as it should be shown right now (already 0 if a night was skipped).
    var displayedStreak: Int {
        Progression.displayedStreak(state.progress, schedule: state.schedule, now: Date(), calendar: calendar)
    }

    /// The lamp as it looks right now.
    var currentLamp: LampLevel {
        guard let night = state.activeNight else { return .steady }
        return engine.lampLevel(for: night, ledger: ledger)
    }

    /// When tonight's ship reaches port, given the lamp so far.
    var voyageEnd: Date? {
        state.activeNight.map { engine.voyageArrival(for: $0, ledger: ledger) }
    }

    var morningStory: MorningStory? {
        state.unseenMorning.map { MorningStoryWriter.story(for: $0, world: state.world) }
    }

    // MARK: Lifecycle

    /// Re-read shared state (another process may have written it).
    func reload() {
        state = store.load()
        ledger = state.activeNight.map { store.ledger(for: $0.id) }
    }

    /// Call on launch and whenever the app becomes active: catches up on the night.
    func refresh() async {
        reload()
        await endOrphanedActivities()
        guard let night = state.activeNight else { return }
        if engine.isDue(state) {
            await resolve(night: night, endedAt: nil)
        } else {
            // The lamp may have changed while we weren't running (monitor extension wrote usage).
            await syncLiveActivity()
        }
    }

    // MARK: Actions

    /// Lights the lamp for tonight (or a debug fast-forward night) and starts everything that watches it.
    @discardableResult
    func lightLamp(fastForward: Bool = false) async throws -> ActiveNight {
        let engine = self.engine
        let night = try store.transact { state in try engine.lightLamp(&state, fastForward: fastForward) }
        reload()
        do {
            try await detector.startMonitoring(night)
        } catch {
            notice = "Couldn't start Screen Time monitoring. The simulated detector will keep watch."
            detector = simulated
            try? await simulated.startMonitoring(night)
        }
        do {
            try await liveActivity.start(night: night, world: world, content: content(for: night))
        } catch {
            notice = "Turn on Live Activities for Nightstand to see the lamp in StandBy."
        }
        reloadWidgets()
        return night
    }

    /// The player puts the lamp out before wake-up.
    func endNight() async {
        guard let night = state.activeNight else { return }
        await resolve(night: night, endedAt: Date())
    }

    /// Debug: resolve the night as if wake-up had come.
    func jumpToMorning() async {
        guard let night = state.activeNight else { return }
        await resolve(night: night, endedAt: night.window.end)
    }

    /// Debug: inject phone use at the threshold for `level`.
    func simulate(_ level: LampLevel) async {
        guard let night = state.activeNight else { return }
        simulated.trigger(level, on: night, at: Date())
        reload()
        await syncLiveActivity()
        reloadWidgets()
    }

    func markMorningSeen() {
        state = store.update { engine.markMorningSeen(&$0) }
        reloadWidgets()
    }

    func updateSchedule(_ schedule: SleepSchedule) {
        state = store.update { $0.schedule = schedule }
        reloadWidgets()
    }

    func updatePreferences(_ body: (inout Preferences) -> Void) {
        state = store.update { body(&$0.preferences) }
        detector = DetectorFactory.make(preferences: state.preferences, store: store, simulated: simulated)
    }

    func completeOnboarding(schedule: SleepSchedule) {
        state = store.update {
            $0.schedule = schedule
            $0.hasOnboarded = true
        }
        reloadWidgets()
    }

    /// Debug: forget everything.
    func resetAll() async {
        if let night = state.activeNight { detector.stopMonitoring(night) }
        await liveActivity.end(final: nil)
        store.reset()
        reload()
        detector = DetectorFactory.make(preferences: state.preferences, store: store, simulated: simulated)
        reloadWidgets()
    }

    // MARK: Internals

    private func resolve(night: ActiveNight, endedAt: Date?) async {
        let ledger = detector.ledger(for: night)
        let report = await stillness.report(for: night.window)
        let engine = self.engine
        let result = try? store.transact { state -> NightResult in
            if let endedAt {
                return try engine.endNight(&state, ledger: ledger, at: endedAt, stillness: report)
            }
            guard let r = engine.resolveIfDue(&state, ledger: ledger, stillness: report) else { throw NightEngineError.noActiveNight }
            return r
        }
        detector.stopMonitoring(night)
        reload()
        let finalLamp = result?.peakLamp ?? .steady
        await liveActivity.end(final: .init(lamp: finalLamp, voyageEnd: min(Date(), night.window.end)))
        store.pruneLedgers(keeping: nil)
        if let result { NightLogRecorder.record(result) }
        reloadWidgets()
    }

    private func content(for night: ActiveNight) -> NightActivityAttributes.ContentState {
        NightActivityAttributes.ContentState(
            lamp: engine.lampLevel(for: night, ledger: ledger),
            voyageEnd: engine.voyageArrival(for: night, ledger: ledger),
            darkUntil: ledger?.darkUntil(at: Date())
        )
    }

    private func syncLiveActivity() async {
        guard let night = state.activeNight else { return }
        await liveActivity.update(content(for: night))
    }

    func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Intent bridge

extension AppModel: LampService {
    func lightLampFromIntent() async throws -> LampIntentOutcome {
        await refresh()
        switch availability {
        case .alreadyLit(let night):
            return .alreadyLit(shipName: night.shipName)
        case .tooEarly(let opensAt, _):
            return .tooEarly(opensAt: opensAt)
        case .alreadyKept:
            return .alreadyKept
        case .ready:
            let night = try await lightLamp()
            return .lit(shipName: night.shipName, wake: night.window.end)
        }
    }
}

/// Persists resolved nights to the keeper's log (SwiftData). `NightstandApp.init` installs the sink
/// before anything can resolve a night; the core loop never depends on it.
@MainActor
enum NightLogRecorder {
    static var sink: ((NightResult) -> Void)?
    static func record(_ result: NightResult) { sink?(result) }
}

/// Listens for a cross-process Darwin notification.
final class DarwinObserver {
    private let name: String
    private let handler: () -> Void

    init(name: String, handler: @escaping () -> Void) {
        self.name = name
        self.handler = handler
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, Unmanaged.passUnretained(self).toOpaque(), { _, observer, _, _, _ in
            guard let observer else { return }
            Unmanaged<DarwinObserver>.fromOpaque(observer).takeUnretainedValue().handler()
        }, name as CFString, nil, .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }
}
