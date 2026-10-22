import Foundation
@testable import NightstandCore

/// A fixed Gregorian calendar in Chicago so tests don't depend on the machine's locale.
let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Chicago")!
    return c
}()

func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// 22:30 → 06:30, the default schedule.
let schedule = SleepSchedule()

/// The default window for the evening of 2026-10-21.
let oct21 = schedule.window(forEvening: date(2026, 10, 21, 12), calendar: cal)

func key(_ y: Int, _ m: Int, _ d: Int) -> NightKey { NightKey(year: y, month: m, day: d) }

func ledger(_ minutes: Double, at when: Date = oct21.start.addingTimeInterval(3600)) -> UsageLedger {
    UsageLedger(nightID: UUID(), samples: minutes > 0 ? [UsageSample(at: when, cumulative: minutes * 60, source: .simulated)] : [])
}

func engine(at now: Date) -> NightEngine { NightEngine(calendar: cal, clock: FixedClock(now)) }
