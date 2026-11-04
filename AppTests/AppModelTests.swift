import Foundation
import SwiftData
import Testing
import NightstandCore
@testable import Nightstand

// The app's lifecycle around the rules engine: refreshes that overlap, nights resolved exactly once,
// a detector chosen fresh every night. These are the bugs the Stage 1 code review found (DECISIONS
// D-22); each test here reproduces one so it can't come back.

// MARK: - Fakes

/// A clock the test moves by hand.
final class TestClock: GameClock, @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// Records what the model asks of the Live Activity.
@MainActor
final class FakeLiveActivity: LiveActivityControlling {
    var started: [UUID] = []
    var updates = 0
    var ended: [(nightID: UUID?, final: NightActivityAttributes.ContentState?)] = []
    var endedAllExcept: [UUID?] = []

    /// Nights whose activity is up. `start` adds; `end`/`endAll` remove; tests remove one to play
    /// iOS ending it at the 8-hour cap.
    var showing: Set<UUID> = []
    var enabled = true

    var isRunning: Bool { !showing.isEmpty }
    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws {
        guard enabled else { throw LiveActivityError.disabled }
        started.append(night.id)
        showing = [night.id]
    }
    func update(_ content: NightActivityAttributes.ContentState) async { updates += 1 }
    func end(nightID: UUID?, final content: NightActivityAttributes.ContentState?) async {
        ended.append((nightID, content))
        if let nightID { showing.remove(nightID) } else { showing.removeAll() }
    }
    func endAll(except nightID: UUID?) async {
        endedAllExcept.append(nightID)
        showing = showing.filter { $0 == nightID }
    }
    func isShowing(nightID: UUID) -> Bool { showing.contains(nightID) }
    var areActivitiesEnabled: Bool { enabled }
    func enablementUpdates() -> AsyncStream<Bool> { AsyncStream { $0.finish() } }
    func diagnostics() -> String { "fake: \(showing.count) showing" }
}

/// Stillness that takes a moment, the way CoreMotion does: the suspension is what let two
/// resolutions overlap before the fix.
final class SlowStillness: StillnessProviding, @unchecked Sendable {
    func report(for window: NightWindow) async -> StillnessReport? {
        try? await Task.sleep(for: .milliseconds(60))
        return nil
    }
}

/// Stillness that waits until the test lets it go, so the test can change the world mid-resolve.
final class GatedStillness: StillnessProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { lock.withLock { continuation != nil } }

    func report(for window: NightWindow) async -> StillnessReport? {
        await withCheckedContinuation { c in lock.withLock { continuation = c } }
        return nil
    }

    func open() {
        lock.withLock {
            continuation?.resume()
            continuation = nil
        }
    }
}

/// A Screen Time stand-in that refuses to start.
final class RefusingDetector: PhoneUseDetector {
    let store: SharedStore
    var starts = 0
    init(store: SharedStore) { self.store = store }
    var kind: DetectorKind { .screenTime }
    var isAvailable: Bool { true }
    func startMonitoring(_ night: ActiveNight) async throws {
        starts += 1
        throw CocoaError(.featureUnsupported)
    }
    func stopMonitoring(_ night: ActiveNight) {}
    func ledger(for night: ActiveNight) -> UsageLedger { store.ledger(for: night.id) }
}

// MARK: - Harness

@MainActor
struct Harness {
    let store: SharedStore
    let clock: TestClock
    let live = FakeLiveActivity()
    let model: AppModel
    var recorded: [NightResult] { Harness.log }

    static var log: [NightResult] = []

    init(onboarded: Bool = true, stillness: StillnessProviding = SlowStillness(),
         channel: BuildChannel = .xcode, detectorMode: DetectorMode? = nil,
         makeDetector: ((Preferences, SharedStore, SimulatedDetector) -> PhoneUseDetector)? = nil) {
        store = SharedStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("nightstand-app-tests-\(UUID().uuidString)"))
        if onboarded { store.update { $0.hasOnboarded = true } }
        if let detectorMode { store.update { $0.preferences.detectorMode = detectorMode } }
        clock = TestClock(Date(timeIntervalSince1970: 1_792_600_000))
        model = AppModel(store: store, liveActivity: live, stillness: stillness, clock: clock,
                         makeDetector: makeDetector, widgetReloader: {}, channel: channel)
        Harness.log = []
        NightLogRecorder.sink = { Harness.log.append($0) }
    }

    /// Lights a fast-forward night (8 minutes long) and returns it.
    func lightNight() async throws -> ActiveNight {
        try await model.lightLamp(fastForward: true)
    }

    func passWakeUp(of night: ActiveNight) {
        clock.now = night.window.end.addingTimeInterval(1)
    }
}

// MARK: - Tests

@Suite("App lifecycle", .serialized)
@MainActor
struct AppModelTests {
    init() { NightLogRecorder.sink = nil }

    @Test func concurrentRefreshesResolveTheNightOnce() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        h.passWakeUp(of: night)

        async let a: Void = h.model.refresh()
        async let b: Void = h.model.refresh()
        async let c: Void = h.model.refresh()
        _ = await (a, b, c)

        #expect(h.live.ended.count == 1)
        #expect(h.live.ended.first?.nightID == night.id)
        #expect(h.recorded.count == 1)
        #expect(h.model.state.progress.shipsDocked == 1)
        #expect(h.model.state.activeNight == nil)
        #expect(h.model.state.unseenMorning?.id == night.id)
    }

    @Test func endingTheNightWhileARefreshRunsResolvesOnce() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        h.passWakeUp(of: night)

        async let a: Void = h.model.refresh()
        async let b: Void = h.model.endNight()
        async let c: Void = h.model.jumpToMorning()
        _ = await (a, b, c)

        #expect(h.live.ended.count == 1)
        #expect(h.recorded.count == 1)
        #expect(h.model.state.recentNights.count == 1)
        #expect(h.model.state.progress.nightsKept == 1)
    }

    @Test func aResolutionThatLosesTheRaceLeavesTonightAlone() async throws {
        let gate = GatedStillness()
        let h = Harness(stillness: gate)
        let last = try await h.lightNight()
        h.passWakeUp(of: last)

        // Start resolving last night; it pauses in the stillness query…
        let resolving = Task { await h.model.jumpToMorning() }
        while !gate.isWaiting { await Task.yield() }

        // …while another process resolves it and lights tonight, with usage already recorded.
        let engine = NightEngine(calendar: .current, clock: h.clock)
        let tonight = try h.store.transact { state -> ActiveNight in
            try engine.endNight(&state, ledger: nil, at: last.window.end)
            return try engine.lightLamp(&state, fastForward: true)
        }
        h.store.record(UsageSample(at: h.clock.now, cumulative: 70, source: .simulated), nightID: tonight.id)

        gate.open()
        await resolving.value

        #expect(h.live.ended.isEmpty, "the loser ends nothing")
        #expect(h.recorded.isEmpty, "the loser logs nothing")
        #expect(h.store.ledger(for: tonight.id).total() == 70, "tonight's ledger survives")
        #expect(h.model.state.activeNight?.id == tonight.id)
    }

    @Test func theDetectorIsChosenAgainEveryNight() async throws {
        var made = 0
        var refusing: RefusingDetector?
        let h = Harness(makeDetector: { _, store, _ in
            made += 1
            if refusing == nil { refusing = RefusingDetector(store: store) }
            return refusing!
        })
        let first = try await h.lightNight()
        #expect(refusing?.starts == 1)
        #expect(h.model.notice != nil, "the player hears about it")
        h.passWakeUp(of: first)
        await h.model.refresh()
        h.model.notice = nil

        _ = try await h.lightNight()
        #expect(refusing?.starts == 2, "Screen Time is tried again tonight, not abandoned")
        #expect(made >= 3, "chosen at launch and at each lighting")
    }

    @Test func theIntentWontLightBeforeOnboarding() async throws {
        let h = Harness(onboarded: false)
        let outcome = try await h.model.lightLampFromIntent()
        guard case .notSetUp = outcome else { Issue.record("expected .notSetUp, got \(outcome)"); return }
        #expect(h.model.state.activeNight == nil)
        #expect(h.live.started.isEmpty)
    }

    @Test func aDarkNightLeavesTheBerthEmpty() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        await h.model.simulate(.dark)
        await h.model.jumpToMorning()

        let result = try #require(h.model.state.unseenMorning)
        #expect(result.outcome == .waitedOffshore)
        let final = try #require(h.live.ended.last?.final)
        #expect(final.voyageEnd == result.arrival)
        #expect(final.voyageEnd > night.window.end, "the ship isn't drawn at the berth")
        #expect(h.model.state.progress.shipsWaiting == 1)
    }

    @Test func launchEndsOtherNightsActivities() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        await h.model.refresh()
        #expect(h.live.endedAllExcept.last == night.id)
    }
}

@Suite("StandBy keeps the lamp", .serialized)
@MainActor
struct LiveActivityRestartTests {
    init() { NightLogRecorder.sink = nil }

    @Test func aMissingActivityComesBackWhenTheAppRunsAtNight() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        #expect(h.live.started == [night.id])
        h.live.showing.remove(night.id)            // iOS ended it at 8 hours
        h.clock.now = night.window.start.addingTimeInterval(60)
        await h.model.refresh()
        #expect(h.live.started == [night.id, night.id])
        #expect(h.live.isShowing(nightID: night.id))
    }

    @Test func aShowingActivityIsLeftAlone() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        await h.model.refresh()
        await h.model.refresh()
        #expect(h.live.started == [night.id])
    }

    @Test func noRestartRightBeforeWakeUp() async throws {
        let h = Harness()
        let night = try await h.lightNight()
        h.live.showing.remove(night.id)
        h.clock.now = night.window.end.addingTimeInterval(-1)   // within the (scaled) margin
        await h.model.refresh()
        #expect(h.live.started == [night.id])
    }

    @Test func aFailedStartIsRetriedLater() async throws {
        let h = Harness()
        h.live.enabled = false
        let night = try await h.lightNight()
        #expect(h.live.started.isEmpty)
        #expect(h.model.notice != nil)
        h.live.enabled = true
        await h.model.refresh()
        #expect(h.live.started == [night.id])
    }
}

@Suite("Build channel", .serialized)
@MainActor
struct BuildChannelTests {
    init() { NightLogRecorder.sink = nil }

    @Test func theAppStoreBuildIgnoresASimulatedDetector() {
        var asked: [DetectorMode] = []
        let h = Harness(channel: .appStore, detectorMode: .simulated, makeDetector: { prefs, _, simulated in
            asked.append(prefs.detectorMode)
            return simulated
        })
        #expect(!h.model.allowsDebugTools)
        #expect(asked == [.automatic], "a choice made in TestFlight doesn't follow the player to the App Store")
    }

    @Test func testFlightKeepsTheToolsAndTheChoice() {
        var asked: [DetectorMode] = []
        let h = Harness(channel: .testFlight, detectorMode: .simulated, makeDetector: { prefs, _, simulated in
            asked.append(prefs.detectorMode)
            return simulated
        })
        #expect(h.model.allowsDebugTools)
        #expect(asked == [.simulated])
    }

    @Test func anUnknownChannelHidesTheTools() {
        #expect(!BuildChannel.appStore.allowsDebugTools)
        #expect(BuildChannel.testFlight.allowsDebugTools && BuildChannel.xcode.allowsDebugTools)
    }
}

@Suite("Review moment in the app", .serialized)
@MainActor
struct ReviewPromptTests {
    init() { NightLogRecorder.sink = nil }

    /// A real, on-time night that brought the harbour to `ships`.
    func realMorning(_ h: Harness, ships: Int) {
        let window = NightWindow(start: h.clock.now.addingTimeInterval(-8 * 3600), end: h.clock.now)
        let result = NightResult(id: UUID(), key: NightKey(year: 2026, month: 11, day: 3), window: window,
                                 litAt: window.start, endedAt: window.end, shipName: "Marigold", totalUsage: 0,
                                 peakLamp: .steady, coverage: 1, outcome: .clearNight, litLate: false, endedEarly: false,
                                 shipsArrived: 1, streakAfter: 3, isNewBest: false, missedNightsBefore: 0, newPieceIDs: [])
        h.store.update {
            $0.unseenMorning = result
            $0.progress.shipsDocked = ships
        }
        h.model.reload()
    }

    @Test func theThirdShipAsksOncePerVersion() {
        let h = Harness()
        realMorning(h, ships: 3)
        h.model.markMorningSeen()
        #expect(h.model.asksForReview)
        #expect(h.model.state.preferences.lastReviewPromptVersion != nil)

        h.model.asksForReview = false
        realMorning(h, ships: 10)
        h.model.markMorningSeen()
        #expect(!h.model.asksForReview, "already asked in this version")
    }

    @Test func aPracticeMorningNeverAsks() async throws {
        let h = Harness()
        h.store.update { $0.progress.shipsDocked = 2 }
        h.model.reload()
        let night = try await h.lightNight()
        h.passWakeUp(of: night)
        await h.model.refresh()
        h.model.markMorningSeen()
        #expect(!h.model.asksForReview)
        #expect(h.model.state.preferences.lastReviewPromptVersion == nil)
    }
}

@Suite("Keeper's log storage", .serialized)
@MainActor
struct NightLogStorageTests {
    func night(_ day: Int) -> NightResult {
        let start = Date(timeIntervalSince1970: 1_792_600_000 + Double(day) * 86_400)
        let window = NightWindow(start: start, end: start.addingTimeInterval(8 * 3600))
        return NightResult(id: UUID(), key: NightKey(year: 2026, month: 10, day: day), window: window,
                           litAt: window.start, endedAt: window.end, shipName: "Marigold", totalUsage: 0,
                           peakLamp: .steady, coverage: 1, outcome: .clearNight, litLate: false, endedEarly: false,
                           shipsArrived: 1, streakAfter: day, isNewBest: false, missedNightsBefore: 0, newPieceIDs: [])
    }

    /// Stage 1 wrote the log with a plain `Schema([NightLogEntry.self])`. The versioned container must
    /// open that same file with every page, not fall back to an empty in-memory log.
    @Test func aLogFromBeforeVersioningKeepsEveryPage() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("log-\(UUID().uuidString).store")
        let nights = [night(20), night(21)]
        do {
            let schema = Schema([NightLogEntry.self])
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            for n in nights { NightLogStore.record(n, in: context) }
        }
        let reopened = ModelContext(NightLogStore.makeContainer(storeURL: url))
        let ids = try reopened.fetch(FetchDescriptor<NightLogEntry>()).map(\.id)
        #expect(Set(ids) == Set(nights.map(\.id)))

        NightLogStore.record(night(22), in: reopened)
        let again = ModelContext(NightLogStore.makeContainer(storeURL: url))
        #expect(try again.fetchCount(FetchDescriptor<NightLogEntry>()) == 3, "and it keeps writing to the same file")
    }
}
