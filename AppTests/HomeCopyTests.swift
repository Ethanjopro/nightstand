import Foundation
import Testing
import NightstandCore
@testable import Nightstand

/// The hint that pops up above the lamp after a tap: how to light it, or why it can't be lit yet.
@MainActor @Suite("Lamp hint")
struct HomeCopyTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }

    var window: NightWindow {
        let s = SleepSchedule(bedtime: ClockTime(hour: 22, minute: 30), wake: ClockTime(hour: 6, minute: 30))
        return s.window(forEvening: calendar.date(from: DateComponents(year: 2026, month: 10, day: 21, hour: 12))!, calendar: calendar)
    }

    @Test func aTapWhenReadySaysHold() {
        let hint = HomeCopy.lampHint(.ready(window), debugFastForward: false, now: window.start)
        #expect(hint == HomeCopy.LampHint(text: "Hold to light the lamp"))
    }

    @Test func lightingEarlyAddsTheStandByLine() throws {
        let early = window.start.addingTimeInterval(-90 * 60)
        let hint = HomeCopy.lampHint(.ready(window), debugFastForward: false, now: early)
        #expect(hint.text == "Hold to light the lamp")
        let detail = try #require(hint.detail)
        #expect(detail.contains("StandBy all night"))
    }

    @Test func aTapTooEarlySaysWhen() {
        let opens = window.start.addingTimeInterval(-60 * 60)
        let hint = HomeCopy.lampHint(.tooEarly(opensAt: opens, window: window), debugFastForward: false, now: opens.addingTimeInterval(-3600))
        #expect(hint.text.hasPrefix("The lamp can be lit from"))
        #expect(hint.detail == nil)
    }

    @Test func aKeptNightRests() {
        let hint = HomeCopy.lampHint(.alreadyKept(next: window), debugFastForward: false, now: window.start)
        #expect(hint.text == "The lamp rests until dusk")
    }

    @Test func debugBuildsOfferAFastForwardNight() {
        let opens = window.start.addingTimeInterval(-60 * 60)
        let hint = HomeCopy.lampHint(.tooEarly(opensAt: opens, window: window), debugFastForward: true, now: opens)
        #expect(hint.text == "Hold for a fast-forward night")
    }
}
