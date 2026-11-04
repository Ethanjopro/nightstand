import Foundation
import Testing
@testable import NightstandCore

@Suite("Review moment")
struct ReviewMomentTests {
    func night(_ outcome: NightOutcome, arrived: Int = 1, fastForward: Bool = false) -> NightResult {
        NightResult(id: UUID(), key: key(2026, 10, 21), window: oct21, litAt: oct21.start, endedAt: oct21.end,
                    shipName: "Marigold", totalUsage: 0, peakLamp: .steady, coverage: 1, outcome: outcome,
                    litLate: false, endedEarly: false, shipsArrived: arrived, streakAfter: 3, isNewBest: false,
                    missedNightsBefore: 0, newPieceIDs: [], isFastForward: fastForward)
    }

    func harbour(_ ships: Int) -> WorldProgress { WorldProgress(shipsDocked: ships) }

    @Test func asksOnAHappyMilestoneMorning() {
        #expect(ReviewMoment.isNow(result: night(.clearNight), progress: harbour(3), lastAskedVersion: nil, version: "1.0.0"))
        #expect(ReviewMoment.isNow(result: night(.briefGlance), progress: harbour(10), lastAskedVersion: "0.9", version: "1.0.0"))
    }

    @Test func neverOnAHardMorningOrBetweenMilestones() {
        #expect(!ReviewMoment.isNow(result: night(.lateArrival), progress: harbour(3), lastAskedVersion: nil, version: "1.0.0"))
        #expect(!ReviewMoment.isNow(result: night(.waitedOffshore, arrived: 0), progress: harbour(3), lastAskedVersion: nil, version: "1.0.0"))
        #expect(!ReviewMoment.isNow(result: night(.clearNight), progress: harbour(4), lastAskedVersion: nil, version: "1.0.0"))
    }

    @Test func oncePerVersionAndNeverForPractice() {
        #expect(!ReviewMoment.isNow(result: night(.clearNight), progress: harbour(3), lastAskedVersion: "1.0.0", version: "1.0.0"))
        #expect(!ReviewMoment.isNow(result: night(.clearNight, fastForward: true), progress: harbour(3), lastAskedVersion: nil, version: "1.0.0"))
    }
}
