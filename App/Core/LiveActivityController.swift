import ActivityKit
import Foundation
import NightstandCore

/// Starts, updates and ends the night's Live Activity.
@MainActor
protocol LiveActivityControlling: AnyObject {
    var isRunning: Bool { get }
    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws
    func update(_ content: NightActivityAttributes.ContentState) async
    /// Ends the activity, leaving the arrived scene briefly on the Lock Screen.
    func end(final content: NightActivityAttributes.ContentState?) async
}

@MainActor
final class LiveActivityController: LiveActivityControlling {
    private var current: Activity<NightActivityAttributes>? {
        Activity<NightActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    var isRunning: Bool { current != nil }

    var areActivitiesEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws {
        // One night at a time.
        for activity in Activity<NightActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = NightActivityAttributes(night: night, world: world)
        // Stale at wake-up (the system may mark it; views never depend on it — DECISIONS D-02).
        _ = try Activity.request(attributes: attributes,
                                 content: ActivityContent(state: content, staleDate: night.window.end),
                                 pushType: nil)
    }

    func update(_ content: NightActivityAttributes.ContentState) async {
        guard let activity = current else { return }
        await activity.update(ActivityContent(state: content, staleDate: activity.attributes.window.end))
    }

    func end(final content: NightActivityAttributes.ContentState?) async {
        for activity in Activity<NightActivityAttributes>.activities {
            let final = content.map { ActivityContent(state: $0, staleDate: nil) }
            await activity.end(final, dismissalPolicy: .after(Date().addingTimeInterval(20 * 60)))
        }
    }
}
