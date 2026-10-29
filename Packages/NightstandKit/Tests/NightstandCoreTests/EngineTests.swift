import Foundation
import Testing
@testable import NightstandCore

@Suite("Night engine")
struct EngineTests {

    @Test func cannotLightDuringTheDay() {
        var state = GameState.initial
        let e = engine(at: date(2026, 10, 21, 13))
        guard case .tooEarly(let opens, let window) = e.availability(in: state) else { Issue.record("expected tooEarly"); return }
        #expect(window == oct21)
        #expect(opens == oct21.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime))
        #expect(throws: NightEngineError.self) { try e.lightLamp(&state) }
    }

    @Test func lightThenResolveAtWake() throws {
        var state = GameState.initial
        let night = try engine(at: date(2026, 10, 21, 22, 10)).lightLamp(&state)
        #expect(night.window == oct21)
        #expect(night.key == key(2026, 10, 21))
        #expect(night.shipName == ShipNames.name(forShip: 0))

        // Not due before wake.
        #expect(engine(at: date(2026, 10, 22, 5)).resolveIfDue(&state, ledger: nil) == nil)
        // Due after wake.
        let result = try #require(engine(at: date(2026, 10, 22, 8)).resolveIfDue(&state, ledger: ledger(0)))
        #expect(result.outcome == .clearNight)
        #expect(result.endedAt == oct21.end, "resolved at wake-up, not when the app happened to open")
        #expect(result.newPieceIDs == ["ship.sloop"])
        #expect(state.activeNight == nil)
        #expect(state.unseenMorning == result)
        #expect(state.progress.shipsDocked == 1)
        #expect(state.progress.currentStreak == 1)
    }

    @Test func alreadyLitAndAlreadyKept() throws {
        var state = GameState.initial
        try engine(at: date(2026, 10, 21, 22, 30)).lightLamp(&state)
        if case .alreadyLit = engine(at: date(2026, 10, 21, 23)).availability(in: state) {} else { Issue.record("expected alreadyLit") }
        // Ending early, then trying again the same night.
        let r = try engine(at: date(2026, 10, 22, 1)).endNight(&state, ledger: nil)
        #expect(r.endedEarly)
        #expect(r.outcome == .waitedOffshore)
        if case .alreadyKept = engine(at: date(2026, 10, 22, 2)).availability(in: state) {} else { Issue.record("expected alreadyKept") }
        // The next evening is fine.
        if case .ready = engine(at: date(2026, 10, 22, 21)).availability(in: state) {} else { Issue.record("expected ready") }
    }

    @Test func jumpToMorningResolvesAtWindowEnd() throws {
        var state = GameState.initial
        let night = try engine(at: date(2026, 10, 21, 22, 30)).lightLamp(&state)
        let r = try engine(at: date(2026, 10, 21, 22, 31)).endNight(&state, ledger: ledger(0), at: night.window.end)
        #expect(r.outcome == .clearNight)
        #expect(!r.endedEarly)
    }

    @Test func fastForwardNightsCompressAndChain() throws {
        var state = GameState.initial
        let noon = date(2026, 10, 21, 12)
        let n1 = try engine(at: noon).lightLamp(&state, fastForward: true)
        #expect(n1.isFastForward)
        #expect(n1.window.duration == schedule.nominalDuration / 60, "1 minute = 1 hour")
        try engine(at: noon).endNight(&state, ledger: nil, at: n1.window.end)
        let n2 = try engine(at: noon.addingTimeInterval(600)).lightLamp(&state, fastForward: true)
        #expect(n2.key.days(since: n1.key, calendar: cal) == 1)
        try engine(at: noon).endNight(&state, ledger: nil, at: n2.window.end)
        #expect(state.progress.currentStreak == 2)
        // A real night that evening still counts after the fast-forward ones.
        let real = try engine(at: date(2026, 10, 21, 22, 30)).lightLamp(&state)
        let r = try engine(at: date(2026, 10, 22, 7)).endNight(&state, ledger: nil, at: real.window.end)
        #expect(state.progress.shipsDocked == 3)
        #expect(r.streakAfter == 3)
    }

    @Test func historyIsTrimmed() throws {
        var state = GameState.initial
        var t = date(2026, 1, 1, 12)
        for _ in 0..<(GameConstants.recentHistoryLimit + 5) {
            let n = try engine(at: t).lightLamp(&state, fastForward: true)
            try engine(at: t).endNight(&state, ledger: nil, at: n.window.end)
            t = t.addingTimeInterval(3600)
        }
        #expect(state.recentNights.count == GameConstants.recentHistoryLimit)
        #expect(state.progress.shipsDocked == GameConstants.recentHistoryLimit + 5)
    }
}

@Suite("Shared store and simulated detector")
struct StoreTests {
    func tempStore() -> SharedStore {
        SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("nightstand-tests-\(UUID().uuidString)"))
    }

    @Test func stateRoundTrips() throws {
        let store = tempStore()
        #expect(store.load() == .initial)
        let saved = store.update { $0.hasOnboarded = true; $0.progress.shipsDocked = 4 }
        #expect(store.load() == saved)
        #expect(store.load().progress.shipsDocked == 4)
    }

    @Test func transactDoesNotWriteOnFailure() {
        let store = tempStore()
        struct Boom: Error {}
        #expect(throws: Boom.self) { try store.transact { s -> Void in s.hasOnboarded = true; throw Boom() } }
        #expect(store.load().hasOnboarded == false)
    }

    @Test func simulatedDetectorTriggersThresholds() {
        let store = tempStore()
        let detector = SimulatedDetector(store: store)
        let night = ActiveNight(key: key(2026, 10, 21), window: oct21, litAt: oct21.start, shipName: "Marigold")
        let t = oct21.start.addingTimeInterval(3600)
        detector.trigger(.flicker, on: night, at: t)
        #expect(detector.ledger(for: night).peakLevel == .flicker)
        detector.trigger(.dim, on: night, at: t.addingTimeInterval(60))
        #expect(detector.ledger(for: night).peakLevel == .dim)
        detector.trigger(.flicker, on: night, at: t.addingTimeInterval(120))
        #expect(detector.ledger(for: night).peakLevel == .dim, "triggers never lower the total")
        detector.addUse(10 * 60, to: night, at: t.addingTimeInterval(180))
        #expect(detector.ledger(for: night).peakLevel == .dark)
        store.pruneLedgers(keeping: nil)
        #expect(detector.ledger(for: night).samples.isEmpty)
    }
}

@Suite("Morning story")
struct StoryTests {
    func result(_ outcome: NightOutcome, streak: Int = 3, arrived: Int = 1, pieces: [String] = [], missed: Int = 0, best: Bool = false) -> NightResult {
        NightResult(id: UUID(), key: key(2026, 10, 21), window: oct21, litAt: oct21.start, endedAt: oct21.end,
                    shipName: "Saltwater Rose", totalUsage: 0, peakLamp: outcome == .waitedOffshore ? .dark : outcome == .lateArrival ? .dim : .steady,
                    coverage: 1, outcome: outcome, litLate: false, endedEarly: false, shipsArrived: arrived,
                    streakAfter: outcome.shipDocked ? streak : 0, isNewBest: best, missedNightsBefore: missed, newPieceIDs: pieces)
    }

    @Test(arguments: NightOutcome.allCases)
    func everyOutcomeTellsThreeShortLines(outcome: NightOutcome) {
        let s = MorningStoryWriter.story(for: result(outcome))
        #expect(s.title == "While you slept")
        #expect(s.lines.count == 3)
        #expect(s.lines.allSatisfy { $0.count <= 48 && !$0.contains("{") })
        #expect(!s.log.contains("{"))
        #expect(s.log.first?.isUppercase == true)
    }

    @Test func goodNightReadsLikeTheSpec() {
        let s = MorningStoryWriter.story(for: result(.clearNight, streak: 7))
        #expect(s.lines[0].contains("lamp") || s.lines[0].contains("flicker"))
        #expect(s.lines[1].contains("Saltwater Rose"))
        #expect(s.lines[2].contains("Seven nights in a row"))
    }

    @Test func darkNightIsGentle() {
        let s = MorningStoryWriter.story(for: result(.waitedOffshore))
        let all = (s.lines + [s.log]).joined(separator: " ").lowercased()
        for harsh in ["sank", "sunk", "fail", "lost", "broke", "shame"] { #expect(!all.contains(harsh)) }
        #expect(s.lines[1].contains("offshore") || s.lines[1].contains("anchor"))
    }

    @Test func unlockLineNamesThePiece() {
        let s = MorningStoryWriter.story(for: result(.clearNight, pieces: ["village.cottage.blue"]))
        #expect(s.unlock == "New on the cliff: a blue cottage.")
        let two = MorningStoryWriter.story(for: result(.clearNight, arrived: 2, pieces: ["ship.sloop", "ship.fishing"]))
        #expect(two.unlock == "New in the cove: a little sloop and a red fishing boat.")
    }

    @Test func storyIsDeterministic() {
        #expect(MorningStoryWriter.story(for: result(.briefGlance)) == MorningStoryWriter.story(for: result(.briefGlance)))
    }
}

@Suite("Review fixes")
struct ReviewFixTests {
    @Test func aRealNightCannotBeCountedTwiceAfterFastForwardNights() throws {
        var state = GameState.initial
        // Real night of the 21st, ended early.
        try engine(at: date(2026, 10, 21, 22, 30)).lightLamp(&state)
        try engine(at: date(2026, 10, 21, 23, 0)).endNight(&state, ledger: nil)
        let docked = state.progress.shipsDocked + state.progress.shipsWaiting
        // A debug fast-forward night moves lastNight ahead…
        let ff = try engine(at: date(2026, 10, 21, 23, 5)).lightLamp(&state, fastForward: true)
        try engine(at: date(2026, 10, 21, 23, 5)).endNight(&state, ledger: nil, at: ff.window.end)
        // …but the 21st is still kept.
        guard case .alreadyKept = engine(at: date(2026, 10, 21, 23, 20)).availability(in: state) else {
            Issue.record("the kept real night must not be lightable again"); return
        }
        #expect(state.progress.shipsDocked + state.progress.shipsWaiting == docked + 1, "only the fast-forward ship was added")
    }

    @Test func fastForwardGracesShrinkWithTheNight() throws {
        var state = GameState.initial
        let t = date(2026, 10, 21, 12)
        let ff = try engine(at: t).lightLamp(&state, fastForward: true)
        let r = try engine(at: t.addingTimeInterval(10)).endNight(&state, ledger: nil)
        #expect(ff.window.duration == 480)
        #expect(r.endedEarly)
        #expect(r.outcome == .waitedOffshore, "ending an 8-minute night after 10 s is not a full night")
    }

    @Test func nightKeysStayDistinctAcrossDaylightSaving() {
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        for (bed, wake) in [((12, 30), (20, 30)), ((11, 30), (19, 30)), ((22, 30), (6, 30)), ((1, 0), (9, 0))] {
            let s = SleepSchedule(bedtime: ClockTime(hour: bed.0, minute: bed.1), wake: ClockTime(hour: wake.0, minute: wake.1))
            var keys: [NightKey] = []
            var day = ny.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 15))!
            while day < ny.date(from: DateComponents(year: 2027, month: 3, day: 20))! {
                keys.append(NightKey(window: s.window(forEvening: day, calendar: ny), calendar: ny))
                day = ny.date(byAdding: .day, value: 1, to: day)!
            }
            #expect(Set(keys).count == keys.count, "bedtime \(bed): every evening has its own key")
            #expect(zip(keys, keys.dropFirst()).allSatisfy { $1.days(since: $0, calendar: ny) == 1 })
        }
    }

    @Test func resolvedNightsArriveByOutcome() {
        #expect(Voyage.arrival(window: oct21, outcome: .clearNight) == oct21.end)
        #expect(Voyage.arrival(window: oct21, outcome: .lateArrival) > oct21.end)
        #expect(Voyage.arrival(window: oct21, outcome: .waitedOffshore) > Voyage.arrival(window: oct21, outcome: .lateArrival))
    }
}

@Suite("StandBy coverage")
struct StandByCoverageTests {
    @Test func lightingAtBedtimeCoversAnEightHourNight() {
        #expect(NightEngine.standByCutoff(litAt: oct21.start, window: oct21) == nil)
    }

    @Test func lightingEarlyRunsOutBeforeWake() {
        let early = oct21.start.addingTimeInterval(-2 * 3600)
        #expect(NightEngine.standByCutoff(litAt: early, window: oct21) == early.addingTimeInterval(GameConstants.liveActivityLifetime))
    }

    @Test func earliestAllNightLightingIsTheBoundary() {
        let boundary = NightEngine.earliestAllNightLighting(for: oct21)
        #expect(NightEngine.standByCutoff(litAt: boundary, window: oct21) == nil)
        #expect(NightEngine.standByCutoff(litAt: boundary.addingTimeInterval(-60), window: oct21) != nil)
    }

    @Test func aLongWindowCannotBeCoveredByOneActivity() {
        let long = SleepSchedule(bedtime: ClockTime(hour: 21, minute: 0), wake: ClockTime(hour: 8, minute: 0))
        let w = long.window(forEvening: date(2026, 10, 21, 12), calendar: cal)
        #expect(NightEngine.standByCutoff(litAt: w.start, window: w) != nil)
    }
}

@Suite("Rehearsal nights")
struct RehearsalTests {
    @Test func aRehearsalCompressesTheWindowIntoHalfAnHour() throws {
        var state = GameState.initial
        let t = date(2026, 10, 21, 14)
        let night = try engine(at: t).lightLamp(&state, practiceLength: GameConstants.rehearsalLength)
        #expect(night.window.duration == 30 * 60)
        #expect(night.isFastForward, "a practice night: chained keys, 'practice night' in the log")
        #expect(night.timeScale == schedule.nominalDuration / (30 * 60))   // 8 h → ×16
        #expect(NightEngine.standByCutoff(litAt: night.litAt, window: night.window, timeScale: night.timeScale) == nil)
    }

    @Test func gracesAndDelaysCompressByTheRehearsalsScale() throws {
        var state = GameState.initial
        let t = date(2026, 10, 21, 14)
        let night = try engine(at: t).lightLamp(&state, practiceLength: GameConstants.rehearsalLength)
        let dim = UsageLedger(nightID: night.id, samples: [UsageSample(at: t.addingTimeInterval(60), cumulative: 6 * 60, source: .screenTime)])
        #expect(engine(at: t).voyageArrival(for: night, ledger: dim)
                == night.window.end.addingTimeInterval(GameConstants.lateArrivalDelay / 16))
        // Ending 10 minutes in (of 30) is a short night, not a full one.
        let r = try engine(at: t).endNight(&state, ledger: nil, at: t.addingTimeInterval(10 * 60))
        #expect(r.endedEarly)
        #expect(r.timeScale == 16)
        #expect(r.arrival == Voyage.arrival(window: night.window, outcome: r.outcome, timeScale: 16))
    }

    @Test func screenTimeWatchesARehearsalButNotAFastForwardNight() throws {
        var state = GameState.initial
        let t = date(2026, 10, 21, 14)
        let rehearsal = try engine(at: t).lightLamp(&state, practiceLength: GameConstants.rehearsalLength)
        #expect(!ScreenTimePlan.segments(for: rehearsal, now: t, strategy: .singleSchedule, calendar: cal).isEmpty)
        state.activeNight = nil
        let quick = try engine(at: t).lightLamp(&state, fastForward: true)
        #expect(ScreenTimePlan.segments(for: quick, now: t, strategy: .singleSchedule, calendar: cal).isEmpty)
    }
}
