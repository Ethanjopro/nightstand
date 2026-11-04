import Foundation
import UserNotifications
import NightstandCore

/// Whether iOS lets Nightstand post the bedtime reminder.
enum ReminderPermission: Equatable {
    case notAsked, allowed, denied
}

/// Posts the opt-in bedtime reminder (D-26). A protocol so app tests can watch what's scheduled.
@MainActor
protocol ReminderScheduling: AnyObject {
    func permission() async -> ReminderPermission
    /// Asks iOS once; true if reminders may be posted.
    func requestPermission() async -> Bool
    /// Makes the pending bedtime reminders exactly `reminders`, and returns when the ones now
    /// pending will fire.
    @discardableResult
    func replace(with reminders: [ReminderPlan.Reminder]) async -> [Date]
}

@MainActor
final class ReminderScheduler: ReminderScheduling {
    private let center = UNUserNotificationCenter.current()
    private let calendar: Calendar
    private static let prefix = "bedtime-"

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func permission() async -> ReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func replace(with reminders: [ReminderPlan.Reminder]) async -> [Date] {
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = "The lamp is ready"
            content.body = "Light it when you head to bed."
            content.sound = .default
            content.threadIdentifier = "bedtime"
            let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.at)
            let request = UNNotificationRequest(identifier: Self.prefix + reminder.night.description, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
            try? await center.add(request)
        }
        return await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(Self.prefix) }
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
            .sorted()
    }
}
