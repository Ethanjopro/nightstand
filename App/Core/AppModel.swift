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
    static let shared: AppModel = {
        #if DEBUG
        if let store = Showcase.store { return AppModel(store: store) }
        #endif
        return AppModel()
    }()

    private(set) var state: GameState
    /// Usage recorded for the active night (refreshed with the state).
    private(set) var ledger: UsageLedger?
    /// The most recent user-facing problem (e.g. Live Activities turned off).
    var notice: String?
    /// Whether iOS lets Nightstand show Live Activities (and so the lamp in StandBy).
    private(set) var liveActivitiesEnabled = true
    /// Xcode, TestFlight or the App Store: decides whether the debug tools exist at all.
    private(set) var channel: BuildChannel
    /// A morning just earned the one rating request (`ReviewMoment`); Home asks once it's showing.
    var asksForReview = false
    /// Whether iOS lets the bedtime reminder be posted.
    private(set) var reminderPermission: ReminderPermission = .notAsked
    /// When the pending bedtime reminders fire, as iOS reports them (the debug read-outs show it).
    private(set) var pendingReminders: [Date] = []

    let store: SharedStore
    let simulated: SimulatedDetector
    let liveActivity: LiveActivityControlling
    let stillness: StillnessProviding
    let reminders: ReminderScheduling
    private(set) var detector: PhoneUseDetector
    private let calendar: Calendar
    private let clock: any GameClock
    private let makeDetector: (Preferences, SharedStore, SimulatedDetector) -> PhoneUseDetector
    private let widgetReloader: () -> Void
    private var storeObserver: DarwinObserver?
    /// The refresh in flight. Launch, scene activation, timers, deep links and intents can all ask
    /// at once; they share one pass so a night is never resolved twice.
    private var refreshInFlight: Task<Void, Never>?
    /// Nights being resolved right now (refresh, end early and jump to morning can overlap).
    private var resolving: Set<UUID> = []
    /// The last Live Activity state written to the StandBy log (only changes are logged).
    private var lastLoggedActivities: String?

    /// Every dependency defaults to the real thing; tests inject fakes (AppTests/).
    init(store: SharedStore = .shared,
         liveActivity: LiveActivityControlling? = nil,
         stillness: StillnessProviding? = nil,
         calendar: Calendar = .current,
         clock: any GameClock = SystemClock(),
         makeDetector: ((Preferences, SharedStore, SimulatedDetector) -> PhoneUseDetector)? = nil,
         widgetReloader: (() -> Void)? = nil,
         channel: BuildChannel? = nil,
         reminders: ReminderScheduling? = nil) {
        self.store = store
        self.channel = channel ?? .cached
        self.calendar = calendar
        self.clock = clock
        self.makeDetector = makeDetector ?? { DetectorFactory.make(preferences: $0, store: $1, simulated: $2) }
        self.widgetReloader = widgetReloader ?? { WidgetCenter.shared.reloadAllTimelines() }
        self.state = store.load()
        self.simulated = SimulatedDetector(store: store)
        self.liveActivity = liveActivity ?? LiveActivityController()
        self.stillness = stillness ?? MotionStillness()
        self.reminders = reminders ?? ReminderScheduler(calendar: calendar)
        self.detector = simulated
        self.detector = self.makeDetector(detectorPreferences, store, simulated)
        self.ledger = state.activeNight.map { store.ledger(for: $0.id) }
        storeObserver = DarwinObserver(name: SharedStore.didChangeNotification) { [weak self] in
            Task { @MainActor in self?.storeDidChange() }
        }
        liveActivitiesEnabled = self.liveActivity.areActivitiesEnabled
        let updates = self.liveActivity.enablementUpdates()
        Task { [weak self] in
            for await enabled in updates { self?.liveActivitiesEnabled = enabled }
        }
        LampServiceRegistry.current = self
        if channel == nil {
            Task { [weak self] in
                guard let read = await BuildChannel.resolve() else { return }
                self?.channelDidResolve(read)
            }
        }
    }

    /// StoreKit said where this copy came from. Leaving TestFlight for the App Store drops a
    /// simulated detector chosen there.
    private func channelDidResolve(_ read: BuildChannel) {
        guard read != channel else { return }
        channel = read
        detector = makeDetector(detectorPreferences, store, simulated)
    }

    var engine: NightEngine { NightEngine(calendar: calendar, clock: clock) }

    /// Fast-forward nights, the simulated detector, reset: Xcode and TestFlight builds only.
    var allowsDebugTools: Bool { channel.allowsDebugTools }

    /// Preferences as the detector should read them: App Store builds always use Screen Time when
    /// it's set up, whatever was chosen in a TestFlight build.
    private var detectorPreferences: Preferences {
        var preferences = state.preferences
        if !allowsDebugTools { preferences.detectorMode = .automatic }
        return preferences
    }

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
        Progression.displayedStreak(state.progress, schedule: state.schedule, now: clock.now, calendar: calendar)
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

    /// Another process (the monitor extension, the widget's intent) wrote the store. If tonight's
    /// usage changed while the app is running, the lamp catches up at once in StandBy and widgets.
    private func storeDidChange() {
        let before = ledger
        reload()
        guard state.activeNight != nil, ledger != before else { return }
        Task { await syncLiveActivity() }
        reloadWidgets()
    }

    /// Call on launch and whenever the app becomes active: catches up on the night.
    /// Concurrent callers share one pass. A caller arriving in the instant after a pass finishes
    /// may await that finished pass instead of starting its own; the next trigger (timer, scene
    /// change) catches up. That is deliberate: never let two passes resolve the same night.
    func refresh() async {
        if let inFlight = refreshInFlight {
            await inFlight.value
            return
        }
        let pass = Task {
            await performRefresh()
            await rescheduleReminders()
        }
        refreshInFlight = pass
        await pass.value
        refreshInFlight = nil
    }

    private func performRefresh() async {
        reload()
        liveActivitiesEnabled = liveActivity.areActivitiesEnabled
        await endOrphanedActivities()
        guard let night = state.activeNight else { return }
        logActivitiesIfChanged()
        if engine.isDue(state) {
            await resolve(night: night, endedAt: nil)
        } else {
            await keepLiveActivityShowing(night)
            // The lamp may have changed while we weren't running (monitor extension wrote usage).
            await syncLiveActivity()
        }
    }

    /// StandBy only shows the lamp while tonight's Live Activity is up. If iOS ended it (its
    /// 8-hour cap), it was swiped away, or it never started, bring it back whenever the app runs
    /// during the night — unless wake-up is moments away. The new one gets a fresh 8 hours.
    private func keepLiveActivityShowing(_ night: ActiveNight) async {
        guard !liveActivity.isShowing(nightID: night.id) else { return }
        let lastUseful = night.window.end.addingTimeInterval(-GameConstants.liveActivityRestartMargin / night.timeScale)
        guard clock.now < lastUseful else { return }
        do {
            try await liveActivity.start(night: night, world: world, content: content(for: night))
            log("Live Activity was gone; started a new one (StandBy shows it for 8 h from now)")
        } catch {
            if notice == nil {
                notice = "Turn on Live Activities for Nightstand to see the lamp in StandBy."
                log("Live Activity restart failed: \(error.localizedDescription) (enabled: \(liveActivity.areActivitiesEnabled))")
            }
        }
        logActivitiesIfChanged()
    }

    // MARK: StandBy log
    //
    // The first nights on a real iPhone answer the open Stage 2 questions (does the lamp stay in
    // StandBy all night? does iOS end it at 8 hours?). These lines go to the same log as the
    // Screen Time monitor: Debug → "StandBy & Screen Time log", which can be shared.

    private func log(_ message: String) {
        MonitorLog.append("app", message, now: clock.now, store: store)
    }

    private func logActivitiesIfChanged() {
        let line = liveActivity.diagnostics()
        guard line != lastLoggedActivities else { return }
        lastLoggedActivities = line
        log(line)
    }

    private static let logTime = Date.FormatStyle(date: .omitted, time: .shortened)

    // MARK: Actions

    /// Lights the lamp for tonight (or a debug fast-forward night) and starts everything that watches it.
    @discardableResult
    func lightLamp(fastForward: Bool = false, practiceLength: TimeInterval? = nil) async throws -> ActiveNight {
        let engine = self.engine
        let night = try store.transact { state in try engine.lightLamp(&state, fastForward: fastForward, practiceLength: practiceLength) }
        reload()
        // Choose afresh every night: Screen Time may have become ready (or stopped being ready)
        // since launch, and the app often lives for days. A failure falls back for tonight only.
        detector = makeDetector(detectorPreferences, store, simulated)
        do {
            try await detector.startMonitoring(night)
        } catch {
            notice = "Screen Time couldn't start watching tonight. The lamp is lit; this night is kept by the practice detector."
            try? await simulated.startMonitoring(night)
        }
        let window = "\(night.window.start.formatted(Self.logTime))–\(night.window.end.formatted(Self.logTime))"
        let standByCutoff = engine.standByCutoff(for: night)
        if let standByCutoff, !night.isFastForward, notice == nil { notice = StandByGuide.cutoffNotice(standByCutoff) }
        let cutoff = standByCutoff.map { "StandBy cutoff \($0.formatted(Self.logTime))" } ?? "StandBy covers the night"
        log("lit the lamp for the \(night.shipName), \(window)\(night.isFastForward ? " (practice night)" : ""); \(cutoff)")
        do {
            try await liveActivity.start(night: night, world: world, content: content(for: night))
            log("Live Activity started")
        } catch {
            notice = "Turn on Live Activities for Nightstand to see the lamp in StandBy."
            log("Live Activity didn't start: \(error.localizedDescription) (enabled: \(liveActivity.areActivitiesEnabled))")
        }
        logActivitiesIfChanged()
        reloadWidgets()
        // Tonight's reminder is no longer needed.
        await rescheduleReminders()
        return night
    }

    /// The player puts the lamp out before wake-up.
    func endNight() async {
        guard let night = state.activeNight else { return }
        await resolve(night: night, endedAt: clock.now)
    }

    /// Debug: resolve the night as if wake-up had come.
    func jumpToMorning() async {
        guard let night = state.activeNight else { return }
        await resolve(night: night, endedAt: night.window.end)
    }

    /// Debug: end tonight's Live Activity the way iOS does at its 8-hour cap, to try the restart.
    func debugEndLiveActivity() async {
        guard let night = state.activeNight else { return }
        await liveActivity.end(nightID: night.id, final: nil)
        log("debug: ended tonight's Live Activity (as iOS does at 8 h)")
        logActivitiesIfChanged()
    }

    /// Debug: inject phone use at the threshold for `level`.
    func simulate(_ level: LampLevel) async {
        guard let night = state.activeNight else { return }
        simulated.trigger(level, on: night, at: clock.now)
        reload()
        await syncLiveActivity()
        reloadWidgets()
    }

    func markMorningSeen() {
        if let result = state.unseenMorning { claimReviewMoment(for: result) }
        state = store.update { engine.markMorningSeen(&$0) }
        reloadWidgets()
    }

    /// A happy milestone morning, the first of this version: remember it, and let Home ask.
    private func claimReviewMoment(for result: NightResult) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        guard ReviewMoment.isNow(result: result, progress: state.progress,
                                 lastAskedVersion: state.preferences.lastReviewPromptVersion, version: version) else { return }
        state = store.update { $0.preferences.lastReviewPromptVersion = version }
        asksForReview = true
    }

    func updateSchedule(_ schedule: SleepSchedule) {
        state = store.update { $0.schedule = schedule }
        reloadWidgets()
        Task { await rescheduleReminders() }
    }

    // MARK: Bedtime reminder (D-26)

    /// Turns the reminder on (asking iOS first, once) or off.
    func setBedtimeReminder(_ on: Bool) async {
        if on, reminderPermission != .allowed {
            let allowed = await reminders.requestPermission()
            reminderPermission = allowed ? .allowed : .denied
            guard allowed else {
                state = store.update { $0.preferences.bedtimeReminder = false }
                return
            }
        }
        state = store.update { $0.preferences.bedtimeReminder = on }
        await rescheduleReminders()
    }

    /// When the next reminder would come, for Settings ("at 10:15 PM").
    var nextReminderTime: Date? {
        ReminderPlan.reminders(schedule: state.schedule, after: clock.now, count: 1, calendar: calendar).first?.at
    }

    /// Plans the next week's reminders from scratch (idempotent). Tonight gets none once the lamp is
    /// lit or the night was kept; with the reminder off, or before onboarding, there are none.
    func rescheduleReminders() async {
        reminderPermission = await reminders.permission()
        guard state.hasOnboarded, state.preferences.bedtimeReminder, reminderPermission == .allowed else {
            pendingReminders = await reminders.replace(with: [])
            return
        }
        var settled = Set(state.recentNights.filter { !$0.isFastForward }.map(\.key))
        if let night = state.activeNight, !night.isFastForward { settled.insert(night.key) }
        let plan = ReminderPlan.reminders(schedule: state.schedule, after: clock.now, skipping: settled, calendar: calendar)
        pendingReminders = await reminders.replace(with: plan)
    }

    func updatePreferences(_ body: (inout Preferences) -> Void) {
        state = store.update { body(&$0.preferences) }
        detector = makeDetector(detectorPreferences, store, simulated)
    }

    func completeOnboarding(schedule: SleepSchedule) {
        state = store.update {
            $0.schedule = schedule
            $0.hasOnboarded = true
        }
        reloadWidgets()
        Task { await rescheduleReminders() }
    }

    /// Debug: forget everything.
    func resetAll() async {
        if let night = state.activeNight { detector.stopMonitoring(night) }
        await liveActivity.end(nightID: nil, final: nil)
        store.reset()
        reload()
        detector = makeDetector(detectorPreferences, store, simulated)
        reloadWidgets()
        await rescheduleReminders()
    }

    // MARK: Internals

    private func resolve(night: ActiveNight, endedAt: Date?) async {
        guard !resolving.contains(night.id) else { return }
        resolving.insert(night.id)
        defer { resolving.remove(night.id) }

        let ledger = detector.ledger(for: night)
        let report = await stillness.report(for: night.window)
        let engine = self.engine
        let resolved = try? store.transact { state -> NightResult in
            // Resolve only the night we were asked about, and only once.
            guard state.activeNight?.id == night.id else { throw NightEngineError.noActiveNight }
            if let endedAt {
                return try engine.endNight(&state, ledger: ledger, at: endedAt, stillness: report)
            }
            guard let r = engine.resolveIfDue(&state, ledger: ledger, stillness: report) else { throw NightEngineError.noActiveNight }
            return r
        }
        reload()
        // Someone else resolved it (or the write failed): leave its watchers, ledger and Live
        // Activity alone — they may already belong to tonight.
        guard let result = resolved else { return }

        detector.stopMonitoring(night)
        simulated.stopMonitoring(night)
        // The last painting tells the truth: a late ship is still coming in, a waiting ship stays
        // offshore (its arrival is hours away, so the berth stays empty).
        await liveActivity.end(nightID: night.id, final: .init(lamp: result.peakLamp, voyageEnd: result.arrival))
        log("resolved the \(night.shipName): \(result.outcome.rawValue), lamp \(result.peakLamp), "
            + "use \(Int(result.totalUsage / 60)) min; ended its Live Activity (arrival \(result.arrival.formatted(Self.logTime)))")
        lastLoggedActivities = nil
        store.pruneLedgers(keeping: state.activeNight?.id)
        NightLogRecorder.record(result)
        reloadWidgets()
    }

    private func content(for night: ActiveNight) -> NightActivityAttributes.ContentState {
        NightActivityAttributes.ContentState(
            lamp: engine.lampLevel(for: night, ledger: ledger),
            voyageEnd: engine.voyageArrival(for: night, ledger: ledger),
            darkUntil: ledger?.darkUntil(at: clock.now)
        )
    }

    private func syncLiveActivity() async {
        guard let night = state.activeNight else { return }
        await liveActivity.update(content(for: night))
    }

    func reloadWidgets() {
        widgetReloader()
    }
}

// MARK: - Intent bridge

extension AppModel: LampService {
    func lightLampFromIntent() async throws -> LampIntentOutcome {
        await refresh()
        // Before onboarding there is no window of the player's own to score against.
        guard state.hasOnboarded else { return .notSetUp }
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
