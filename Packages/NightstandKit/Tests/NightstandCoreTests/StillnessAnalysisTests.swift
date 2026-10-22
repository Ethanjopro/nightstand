import Testing
import Foundation
@testable import NightstandCore

@Suite("Stillness analysis")
struct StillnessAnalysisTests {

    func record(_ kind: MotionRecord.Kind, _ at: Date, _ confidence: MotionRecord.Confidence = .high) -> MotionRecord {
        MotionRecord(start: at, kind: kind, confidence: confidence)
    }

    let afterWake = oct21.end.addingTimeInterval(60)

    @Test func aPhoneThatNeverMovedSatStill() throws {
        // CoreMotion logs only changes: the last record is from before bedtime, nothing inside the window.
        let history = [record(.moving, date(2026, 10, 21, 22, 0)), record(.stationary, date(2026, 10, 21, 22, 10))]
        let report = try #require(StillnessAnalysis.report(records: history, window: oct21, now: afterWake))
        #expect(report.stationaryFraction == 1)
        #expect(report.pickups == 0)
        #expect(report.satStill)
    }

    @Test func aPickupIsStillToMoving() throws {
        let history = [
            record(.stationary, date(2026, 10, 21, 22, 10)),
            record(.moving, date(2026, 10, 22, 3, 0)),        // 30 minutes moving
            record(.stationary, date(2026, 10, 22, 3, 30)),
        ]
        let report = try #require(StillnessAnalysis.report(records: history, window: oct21, now: afterWake))
        #expect(report.pickups == 1)
        // 30 of 480 minutes moving.
        #expect(abs(report.stationaryFraction - (450.0 / 480.0)) < 1e-9)
    }

    @Test func lowConfidenceMovementIsNoise() throws {
        let history = [
            record(.stationary, date(2026, 10, 21, 22, 10)),
            record(.moving, date(2026, 10, 22, 3, 0), .low),
            record(.stationary, date(2026, 10, 22, 3, 5), .low),
        ]
        let report = try #require(StillnessAnalysis.report(records: history, window: oct21, now: afterWake))
        #expect(report.pickups == 0)
        #expect(report.stationaryFraction == 1)
    }

    @Test func movingBeforeBedtimeIsNotAPickup() throws {
        let history = [record(.moving, date(2026, 10, 21, 22, 0)), record(.stationary, date(2026, 10, 21, 22, 40))]
        let report = try #require(StillnessAnalysis.report(records: history, window: oct21, now: afterWake))
        // Walking until 22:40 (10 minutes inside the window), then still: not a pickup, just a late settle.
        #expect(report.pickups == 0)
        #expect(abs(report.stationaryFraction - (470.0 / 480.0)) < 1e-9)
    }

    @Test func mostlyUnknownMeansNoReport() {
        // The history starts at 05:00: seven of eight hours explained by nothing.
        let history = [record(.stationary, date(2026, 10, 22, 5, 0))]
        #expect(StillnessAnalysis.report(records: history, window: oct21, now: afterWake) == nil)
        #expect(StillnessAnalysis.report(records: [], window: oct21, now: afterWake) == nil)
    }

    @Test func aNightStillInProgressIsMeasuredSoFar() throws {
        let history = [record(.stationary, date(2026, 10, 21, 22, 10))]
        let report = try #require(StillnessAnalysis.report(records: history, window: oct21, now: date(2026, 10, 22, 2, 0)))
        #expect(report.stationaryFraction == 1)
        #expect(StillnessAnalysis.report(records: history, window: oct21, now: date(2026, 10, 21, 22, 0)) == nil)
    }
}
