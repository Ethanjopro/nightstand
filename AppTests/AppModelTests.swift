import Foundation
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

    var isRunning: Bool { !started.isEmpty }
    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws {
        started.append(night.id)
    }
    func update(_ content: NightActivityAttributes.ContentState) async { updates += 1 }
    func end(nightID: UUID?, final content: NightActivityAttributes.ContentState?) async { ended.append((nightID, content)) }
    func endAll(except nightID: UUID?) async { endedAllExcept.append(nightID) }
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
         makeDetector: ((Preferences, SharedStore, SimulatedDetector) -> PhoneUseDetector)? = nil) {
        store = SharedStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("nightstand-app-tests-\(UUID().uuidString)"))
        if onboarded { store.update { $0.hasOnboarded = true } }
        clock = TestClock(Date(timeIntervalSince1970: 1_792_600_000))
        model = AppModel(store: store, liveActivity: live, stillness: stillness, clock: clock,
                         makeDetector: makeDetector, widgetReloader: {})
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
