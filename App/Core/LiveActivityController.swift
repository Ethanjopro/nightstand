import ActivityKit
import Foundation
import NightstandCore

/// Starts, updates and ends the night's Live Activity.
@MainActor
protocol LiveActivityControlling: AnyObject {
    var isRunning: Bool { get }
    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws
    func update(_ content: NightActivityAttributes.ContentState) async
    /// Ends the activity for `nightID` (every activity when nil), leaving the arrived scene briefly
    /// on the Lock Screen when there is final content.
    func end(nightID: UUID?, final content: NightActivityAttributes.ContentState?) async
    /// Ends, immediately, every activity that isn't `nightID`'s.
    func endAll(except nightID: UUID?) async
}

/// Why a night's Live Activity couldn't start. `AppModel` turns any error from `start` into its
/// "Turn on Live Activities…" notice, so the lamp is still lit and the night still counts.
enum LiveActivityError: LocalizedError {
    /// The player turned Live Activities off for Nightstand (Settings, or Focus restrictions).
    case disabled

    var errorDescription: String? {
        switch self {
        case .disabled: "Live Activities are turned off for Nightstand."
        }
    }
}

/// How long the arrived scene stays on the Lock Screen after the ship reaches port. Long enough
/// to catch on waking, short enough not to clutter the morning.
private let arrivalLinger: TimeInterval = 20 * 60

@MainActor
final class LiveActivityController: LiveActivityControlling {
    private var current: Activity<NightActivityAttributes>? {
        Activity<NightActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    var isRunning: Bool { current != nil }

    var areActivitiesEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func start(night: ActiveNight, world: WorldSnapshot, content: NightActivityAttributes.ContentState) async throws {
        // Fail loudly rather than silently: the caller owns the wording the player sees.
        guard areActivitiesEnabled else { throw LiveActivityError.disabled }
        // One night at a time.
        for activity in Activity<NightActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = NightActivityAttributes(night: night, world: world)
        // No alertConfiguration, ever: the night is silent. Stale at wake-up (the system may mark
        // it; the views never depend on it, DECISIONS D-02).
        _ = try Activity.request(attributes: attributes,
                                 content: ActivityContent(state: content, staleDate: night.window.end),
                                 pushType: nil)
    }

    func update(_ content: NightActivityAttributes.ContentState) async {
        guard let activity = current else { return }
        await activity.update(ActivityContent(state: content, staleDate: activity.attributes.window.end))
    }

    func end(nightID: UUID?, final content: NightActivityAttributes.ContentState?) async {
        // With a final scene (the ship's arrival), leave it up for a few minutes. Without one
        // (a reset), there is nothing to linger on. Only the given night's activity is touched, so
        // resolving last night can never end tonight's.
        let policy: ActivityUIDismissalPolicy = content == nil ? .immediate : .after(Date().addingTimeInterval(arrivalLinger))
        for activity in Activity<NightActivityAttributes>.activities where nightID == nil || activity.attributes.nightID == nightID {
            await activity.end(content.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: policy)
        }
    }

    func endAll(except nightID: UUID?) async {
        for activity in Activity<NightActivityAttributes>.activities where activity.attributes.nightID != nightID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

// MARK: - Housekeeping

extension AppModel {
    /// Ends any Live Activity that doesn't belong to the night in progress: the arrived scene
    /// still lingering from a finished night, an activity left over from a reset, or one the
    /// system ended after its 8-hour cap. Call on launch, before resolving the night.
    ///
    /// The app is asleep overnight, so it can't restart an activity the system ended at 8 hours.
    /// That is fine: the ended activity stays on the Lock Screen for up to 4 more hours with its
    /// timers still running (platform-facts Q4), and everything in it is date-driven.
    func endOrphanedActivities() async {
        await liveActivity.endAll(except: state.activeNight?.id)
    }
}
