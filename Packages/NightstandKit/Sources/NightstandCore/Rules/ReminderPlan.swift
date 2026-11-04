import Foundation

/// The opt-in bedtime reminder: one quiet nudge an evening that the lamp is ready (D-26).
public enum ReminderPlan {
    public struct Reminder: Hashable, Sendable {
        public let night: NightKey
        public let at: Date
    }

    /// The next `count` reminders after `now`. Each comes `bedtimeReminderLead` before bedtime, or
    /// later if lighting then would outlast StandBy's 8 hours before wake-up, but never after bedtime.
    /// Nights in `skipping` (already lit, already kept) get none.
    public static func reminders(schedule: SleepSchedule, after now: Date, count: Int = GameConstants.reminderHorizon,
                                 skipping: Set<NightKey> = [], calendar: Calendar) -> [Reminder] {
        var reminders: [Reminder] = []
        var offset = -1
        while reminders.count < count, offset <= count + 1 {
            defer { offset += 1 }
            guard let evening = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let window = schedule.window(forEvening: evening, calendar: calendar)
            let key = NightKey(window: window, calendar: calendar)
            guard !skipping.contains(key), !reminders.contains(where: { $0.night == key }) else { continue }
            let at = max(window.start.addingTimeInterval(-GameConstants.bedtimeReminderLead),
                         min(NightEngine.earliestAllNightLighting(for: window), window.start))
            guard at > now else { continue }
            reminders.append(Reminder(night: key, at: at))
        }
        return reminders
    }
}
