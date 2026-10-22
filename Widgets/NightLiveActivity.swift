import ActivityKit
import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

/// The night in StandBy and on the Lock Screen. Views live in Shared/Surfaces.
struct NightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NightActivityAttributes.self) { context in
            NightActivityLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(.black)
                .widgetURL(DeepLink.night)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    NightActivityExpandedView(attributes: context.attributes, state: context.state)
                }
            } compactLeading: {
                NightActivityCompactLeadingView(state: context.state)
            } compactTrailing: {
                NightActivityCompactTrailingView(attributes: context.attributes, state: context.state)
            } minimal: {
                NightActivityMinimalView(state: context.state)
            }
        }
    }
}
