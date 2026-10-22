import Foundation
import Testing
@testable import NightstandCore

@Suite("Schedule and windows")
struct ScheduleTests {
    @Test func defaultWindowCrossesMidnight() {
        #expect(oct21.start == date(2026, 10, 21, 22, 30))
        #expect(oct21.end == date(2026, 10, 22, 6, 30))
        #expect(oct21.duration == 8 * 3600)
    }

    @Test func smallHoursBedtimeBelongsToPreviousEvening() {
        let late = SleepSchedule(bedtime: ClockTime(hour: 1, minute: 0), wake: ClockTime(hour: 9, minute: 0))
        let w = late.window(forEvening: date(2026, 10, 21, 12), calendar: cal)
        #expect(w.start == date(2026, 10, 22, 1, 0))
        #expect(NightKey(window: w, calendar: cal) == key(2026, 10, 21))
    }

    @Test func lightableWindowOpensBeforeBedtimeAndClosesAtWake() {
        #expect(schedule.lightableWindow(at: date(2026, 10, 21, 14), calendar: cal) == nil)
        #expect(schedule.lightableWindow(at: date(2026, 10, 21, 19), calendar: cal) == oct21)
        #expect(schedule.lightableWindow(at: date(2026, 10, 22, 3), calendar: cal) == oct21)
        #expect(schedule.lightableWindow(at: date(2026, 10, 22, 6, 30), calendar: cal) == nil)
    }

    @Test func upcomingWindowDuringTheDayIsTonight() {
        #expect(schedule.upcomingWindow(after: date(2026, 10, 21, 9), calendar: cal) == oct21)
    }

    @Test func nightKeyCountsConsecutiveDays() {
        #expect(key(2026, 10, 22).days(since: key(2026, 10, 21), calendar: cal) == 1)
        #expect(key(2026, 11, 1).days(since: key(2026, 10, 31), calendar: cal) == 1)
        #expect(key(2026, 10, 25).days(since: key(2026, 10, 21), calendar: cal) == 4)
    }

    @Test func scheduleValidity() {
        #expect(schedule.isValid)
        #expect(!SleepSchedule(bedtime: ClockTime(hour: 23, minute: 0), wake: ClockTime(hour: 1, minute: 0)).isValid)
    }
}
