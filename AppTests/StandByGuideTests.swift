import Foundation
import Testing
import NightstandCore
@testable import Nightstand

@Suite("StandBy guide")
struct StandByGuideTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }

    func window(_ bed: (Int, Int), _ wake: (Int, Int)) -> NightWindow {
        let s = SleepSchedule(bedtime: ClockTime(hour: bed.0, minute: bed.1), wake: ClockTime(hour: wake.0, minute: wake.1))
        return s.window(forEvening: calendar.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 12))!, calendar: calendar)
    }

    @Test func noHintWhenStandByCoversTheNight() {
        let w = window((22, 30), (6, 30))
        #expect(StandByGuide.lightingHint(window: w, now: w.start) == nil)
        #expect(StandByGuide.lightingHint(window: w, now: w.start.addingTimeInterval(-25 * 60)) == nil)
    }

    @Test func earlyLightingGetsATimeToAimFor() throws {
        let w = window((22, 30), (6, 30))
        let hint = try #require(StandByGuide.lightingHint(window: w, now: w.start.addingTimeInterval(-90 * 60)))
        #expect(hint.contains("Light it after"))
        #expect(hint.contains("all night"))
    }

    @Test func aLongNightIsExplainedNotBlamed() throws {
        let w = window((21, 0), (8, 0))
        let hint = try #require(StandByGuide.lightingHint(window: w, now: w.start))
        #expect(hint.contains("longer than StandBy"))
    }

    @Test func theGuideTellsYouToTapTheLamp() {
        #expect(StandByGuide.steps.contains { $0.text.contains("Tap") && $0.detail != nil })
    }
}
