import Foundation
import Testing
@testable import NightstandCore

@Suite("Usage thresholds and night scoring")
struct ScoringTests {

    @Test("Usage thresholds map to lamp levels", arguments: [
        (0.0, LampLevel.steady), (0.5, .steady), (1.0, .flicker), (4.9, .flicker),
        (5.0, .dim), (14.9, .dim), (15.0, .dark), (90.0, .dark),
    ])
    func thresholds(minutes: Double, expected: LampLevel) {
        #expect(LampLevel.forUsage(minutes * 60) == expected)
    }

    @Test func thresholdsLiveInConstants() {
        #expect(GameConstants.flickerAfter == 60)
        #expect(GameConstants.dimAfter == 300)
        #expect(GameConstants.darkAfter == 900)
    }

    @Test func fullNightNoUseIsClear() {
        let s = NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.end, ledger: ledger(0))
        #expect(s.outcome == .clearNight)
        #expect(s.coverage == 1)
        #expect(!s.litLate && !s.endedEarly)
    }

    @Test func quickGlanceIsStillOnTime() {
        let s = NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.end, ledger: ledger(2))
        #expect(s.outcome == .briefGlance)
        #expect(s.outcome.shipDocked)
    }

    @Test func fiveMinutesDelaysTheShip() {
        let s = NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.end, ledger: ledger(6))
        #expect(s.outcome == .lateArrival)
        #expect(s.outcome.shipDocked, "a dim night delays the ship but it still docks")
    }

    @Test func fifteenMinutesHoldsTheShipOffshoreButNeverSinksIt() {
        let s = NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.end, ledger: ledger(20))
        #expect(s.outcome == .waitedOffshore)
        #expect(!NightOutcome.allCases.contains { "\($0)".contains("sunk") })
    }

    @Test func rewardsTheScheduleNotTheLongestTime() {
        // Lit hours early and left on the charger all day: the window still caps the night.
        let early = oct21.start.addingTimeInterval(-3 * 3600)
        let s = NightScoring.score(window: oct21, litAt: early, endedAt: oct21.end.addingTimeInterval(6 * 3600), ledger: ledger(0))
        #expect(s.coverage == 1)
        #expect(s.outcome == .clearNight)
        // Use after wake-up doesn't count against the night.
        let after = UsageLedger(nightID: UUID(), samples: [UsageSample(at: oct21.end.addingTimeInterval(600), cumulative: 3600, source: .simulated)])
        #expect(NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.end, ledger: after).outcome == .clearNight)
    }

    @Test func lightingGraceAndWakeGrace() {
        let lit = oct21.start.addingTimeInterval(30 * 60)          // within 45 min grace
        let ended = oct21.end.addingTimeInterval(-20 * 60)         // within 30 min grace
        let s = NightScoring.score(window: oct21, litAt: lit, endedAt: ended, ledger: ledger(0))
        #expect(s.coverage == 1)
        #expect(s.outcome == .clearNight)
    }

    @Test func lightingLateOrEndingEarlyDelaysTheShip() {
        let late = NightScoring.score(window: oct21, litAt: oct21.start.addingTimeInterval(90 * 60), endedAt: oct21.end, ledger: ledger(0))
        #expect(late.litLate)
        #expect(late.outcome == .lateArrival)       // 6.5 / 8 ≈ 0.81
        let short = NightScoring.score(window: oct21, litAt: oct21.start, endedAt: oct21.start.addingTimeInterval(3 * 3600), ledger: ledger(0))
        #expect(short.endedEarly)
        #expect(short.outcome == .waitedOffshore)   // 3 / 8
    }

    @Test func outcomeIsTheWorseOfUsageAndCoverage() {
        #expect(NightScoring.outcome(peakLamp: .flicker, coverage: 0.8) == .lateArrival)
        #expect(NightScoring.outcome(peakLamp: .dark, coverage: 1) == .waitedOffshore)
        #expect(NightScoring.outcome(peakLamp: .steady, coverage: 1) == .clearNight)
    }

    @Test func lampTimelineFlickersBrieflyAndRelightsAfterDark() {
        let t0 = oct21.start.addingTimeInterval(3600)
        var l = UsageLedger(nightID: UUID())
        l.record(UsageSample(at: t0, cumulative: 70, source: .simulated))
        #expect(l.level(at: t0.addingTimeInterval(60)) == .flicker)
        #expect(l.level(at: t0.addingTimeInterval(GameConstants.flickerSpell + 1)) == .steady)
        l.record(UsageSample(at: t0.addingTimeInterval(1800), cumulative: 16 * 60, source: .simulated))
        #expect(l.level(at: t0.addingTimeInterval(1801)) == .dark)
        #expect(l.darkUntil(at: t0.addingTimeInterval(1801)) == t0.addingTimeInterval(1800 + GameConstants.darkSpell))
        #expect(l.level(at: t0.addingTimeInterval(1800 + GameConstants.darkSpell + 1)) == .dim)
        #expect(l.peakLevel == .dark)
    }

    @Test func fastForwardDelaysCompressWithTheNight() {
        let real = Voyage.arrival(window: oct21, lamp: .dim).timeIntervalSince(oct21.end)
        let fast = Voyage.arrival(window: oct21, lamp: .dim, timeScale: GameConstants.fastForwardScale).timeIntervalSince(oct21.end)
        #expect(fast * GameConstants.fastForwardScale == real)
        var state = GameState.initial
        let night = try! engine(at: date(2026, 10, 21, 12)).lightLamp(&state, fastForward: true)
        let dimmed = UsageLedger(nightID: night.id, samples: [UsageSample(at: night.window.start, cumulative: 400, source: .simulated)])
        #expect(engine(at: night.window.start).voyageArrival(for: night, ledger: dimmed) == night.window.end.addingTimeInterval(GameConstants.lateArrivalDelay / GameConstants.fastForwardScale))
    }

    @Test func voyageArrivalSlidesButNeverDisappears() {
        #expect(Voyage.arrival(window: oct21, lamp: .steady) == oct21.end)
        #expect(Voyage.arrival(window: oct21, lamp: .dim) > oct21.end)
        #expect(Voyage.arrival(window: oct21, lamp: .dark) > Voyage.arrival(window: oct21, lamp: .dim))
    }
}
