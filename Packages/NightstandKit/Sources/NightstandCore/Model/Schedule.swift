import Foundation

/// A wall-clock time of day, independent of date and time zone.
public struct ClockTime: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = ((hour % 24) + 24) % 24
        self.minute = ((minute % 60) + 60) % 60
    }

    public init(minutesSinceMidnight: Int) {
        let m = ((minutesSinceMidnight % 1440) + 1440) % 1440
        self.init(hour: m / 60, minute: m % 60)
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    public static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }

    public var description: String { String(format: "%02d:%02d", hour, minute) }

    /// The first moment at or after `date` (same day) with this clock time, in `calendar`.
    public func on(_ date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    /// A `DateComponents` for pickers and DeviceActivity schedules.
    public var dateComponents: DateComponents { DateComponents(hour: hour, minute: minute) }
}

/// The player's own bedtime and wake-up. Success is measured against this window,
/// never against "longest time", so leaving the phone on the charger all day doesn't win.
public struct SleepSchedule: Codable, Hashable, Sendable {
    public var bedtime: ClockTime
    public var wake: ClockTime

    public init(bedtime: ClockTime = GameConstants.defaultBedtime, wake: ClockTime = GameConstants.defaultWake) {
        self.bedtime = bedtime
        self.wake = wake
    }

    /// Nominal window length (ignores daylight-saving shifts).
    public var nominalDuration: TimeInterval {
        var minutes = wake.minutesSinceMidnight - bedtime.minutesSinceMidnight
        if minutes <= 0 { minutes += 1440 }
        return TimeInterval(minutes * 60)
    }

    public var isValid: Bool {
        nominalDuration >= GameConstants.minimumWindow && nominalDuration <= GameConstants.maximumWindow
    }

    /// The window that begins on the evening of `evening`'s calendar day. A bedtime in the
    /// small hours (before noon) falls on the following calendar day.
    public func window(forEvening evening: Date, calendar: Calendar) -> NightWindow {
        var start = bedtime.on(evening, calendar: calendar)
        if bedtime.hour < 12 { start = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400) }
        var end = wake.on(start, calendar: calendar)
        if end <= start { end = calendar.date(byAdding: .day, value: 1, to: end) ?? end.addingTimeInterval(86_400) }
        return NightWindow(start: start, end: end)
    }

    /// The window the lamp would belong to if lit at `date`: the one that is open for
    /// lighting (from `lightingOpensBeforeBedtime` before bedtime until wake-up).
    /// Returns nil during the day, when no window is open.
    public func lightableWindow(at date: Date, calendar: Calendar) -> NightWindow? {
        for offset in [-1, 0] {
            guard let evening = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            let w = window(forEvening: evening, calendar: calendar)
            if date >= w.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime) && date < w.end {
                return w
            }
        }
        return nil
    }

    /// The next window that has not ended yet, as of `date`.
    public func upcomingWindow(after date: Date, calendar: Calendar) -> NightWindow {
        if let w = lightableWindow(at: date, calendar: calendar) { return w }
        let today = window(forEvening: date, calendar: calendar)
        if today.end > date { return today }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86_400)
        return window(forEvening: tomorrow, calendar: calendar)
    }
}

/// A concrete bedtime-to-wake interval.
public struct NightWindow: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = max(end, start)
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
    public var range: ClosedRange<Date> { start...end }

    public func contains(_ date: Date) -> Bool { date >= start && date < end }

    /// 0 at bedtime, 1 at wake-up, clamped.
    public func progress(at date: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / duration))
    }

    /// The moment `fraction` of the way through the window.
    public func date(atProgress fraction: Double) -> Date {
        start.addingTimeInterval(duration * min(1, max(0, fraction)))
    }
}

/// Identifies a night by the calendar date of its evening (e.g. the night of 21 Oct → 22 Oct
/// is "2026-10-21"). A bedtime after midnight still belongs to the previous evening.
public struct NightKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(window: NightWindow, calendar: Calendar) {
        // The calendar day of bedtime — or the day before, for a small-hours bedtime (before noon),
        // mirroring `SleepSchedule.window(forEvening:)`. Calendar arithmetic, not "minus 12 hours",
        // so a daylight-saving day can't give two evenings the same key.
        var evening = window.start
        if calendar.component(.hour, from: window.start) < 12 {
            evening = calendar.date(byAdding: .day, value: -1, to: evening) ?? evening.addingTimeInterval(-86_400)
        }
        let c = calendar.dateComponents([.year, .month, .day], from: evening)
        self.init(year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 0)
    }

    public static func < (lhs: NightKey, rhs: NightKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Whole days from `earlier` to `self` (1 = consecutive nights).
    public func days(since earlier: NightKey, calendar: Calendar) -> Int {
        guard let a = earlier.noon(calendar), let b = noon(calendar) else { return 0 }
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    func noon(_ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// A stable small integer for picking story variants deterministically.
    public var seed: Int { year * 372 + month * 31 + day }
}
