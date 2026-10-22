import SwiftUI
import NightstandCore

extension Binding where Value == ClockTime {
    /// Bridges a time of day to the `Date` a `DatePicker` needs (today, at that time), and back.
    func asDate(calendar: Calendar = .current) -> Binding<Date> {
        Binding<Date>(
            get: { wrappedValue.on(Date(), calendar: calendar) },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                wrappedValue = ClockTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }
        )
    }
}

extension ClockTime {
    /// "10:30 PM" / "22:30", following the player's locale.
    func displayText(calendar: Calendar = .current) -> String {
        on(Date(), calendar: calendar).formatted(date: .omitted, time: .shortened)
    }
}

extension SleepSchedule {
    /// "8 hours" for a whole number of hours, the way people say a night; "7 h 30 m" otherwise,
    /// short enough for the dial's centre at every length the handles reach (5-minute steps).
    var durationText: String {
        let minutes = Int(nominalDuration / 60)
        let (h, m) = (minutes / 60, minutes % 60)
        if m == 0 { return h == 1 ? "1 hour" : "\(h) hours" }
        return "\(h) h \(m) m"
    }

    /// One calm sentence for a window outside the allowed range. Nil when the schedule is fine.
    var validationNote: String? {
        guard !isValid else { return nil }
        let low = Int(GameConstants.minimumWindow / 3600)
        let high = Int(GameConstants.maximumWindow / 3600)
        return "Pick a window between \(low) and \(high) hours."
    }
}
