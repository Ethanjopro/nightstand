import Foundation
import Testing
@testable import NightstandCore

@Suite("Bedtime reminder")
struct ReminderPlanTests {
    func clock(_ d: Date) -> String {
        let c = cal.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }

    @Test func aWeekOfEveningsAtQuarterPastTen() {
        let plan = ReminderPlan.reminders(schedule: schedule, after: date(2026, 10, 21, 9), calendar: cal)
        #expect(plan.count == 7)
        #expect(plan.first?.night == key(2026, 10, 21))
        #expect(plan.allSatisfy { clock($0.at) == "22:15" })
        #expect(Set(plan.map(\.night)).count == 7, "one an evening")
    }

    @Test func tonightIsSkippedOnceItsTimeHasPassedOrItIsLit() {
        let late = ReminderPlan.reminders(schedule: schedule, after: date(2026, 10, 21, 22, 20), calendar: cal)
        #expect(late.first?.night == key(2026, 10, 22))
        let lit = ReminderPlan.reminders(schedule: schedule, after: date(2026, 10, 21, 20), skipping: [key(2026, 10, 21)], calendar: cal)
        #expect(lit.first?.night == key(2026, 10, 22))
        #expect(lit.count == 7)
    }

    @Test func daylightSavingKeepsTheWallClock() {
        // Chicago falls back on 2026-11-01.
        let plan = ReminderPlan.reminders(schedule: schedule, after: date(2026, 10, 30, 9), count: 4, calendar: cal)
        #expect(plan.map(\.night) == [key(2026, 10, 30), key(2026, 10, 31), key(2026, 11, 1), key(2026, 11, 2)])
        // The night the clocks go back lasts 9 real hours, so 22:15 would outlast StandBy: remind at bedtime.
        #expect(plan.map { clock($0.at) } == ["22:15", "22:30", "22:15", "22:15"])
    }

    @Test func longAndShortWindows() {
        // 9 h (22:30–07:30): lighting at 22:15 outlasts StandBy, so remind at bedtime itself.
        let long = SleepSchedule(bedtime: ClockTime(hour: 22, minute: 30), wake: ClockTime(hour: 7, minute: 30))
        #expect(ReminderPlan.reminders(schedule: long, after: date(2026, 10, 21, 9), count: 1, calendar: cal).map { clock($0.at) } == ["22:30"])
        // 12 h: still never after bedtime.
        let veryLong = SleepSchedule(bedtime: ClockTime(hour: 20, minute: 0), wake: ClockTime(hour: 8, minute: 0))
        #expect(ReminderPlan.reminders(schedule: veryLong, after: date(2026, 10, 21, 9), count: 1, calendar: cal).map { clock($0.at) } == ["20:00"])
        // A small-hours bedtime belongs to the evening before.
        let owl = SleepSchedule(bedtime: ClockTime(hour: 1, minute: 0), wake: ClockTime(hour: 9, minute: 0))
        let night = ReminderPlan.reminders(schedule: owl, after: date(2026, 10, 21, 12), count: 1, calendar: cal).first
        #expect(night?.night == key(2026, 10, 21))
        #expect(night.map { clock($0.at) } == "00:45")
    }
}
