import ActivityKit
import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

/// The night in StandBy, on the Lock Screen and in the Dynamic Island. Views live in Shared/Surfaces.
///
/// The night is silent: this activity is only ever updated with content (never with an
/// `alertConfiguration`), because an alert would light the screen in a dark bedroom.
struct NightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NightActivityAttributes.self) { context in
            NightActivityLockScreenView(attributes: context.attributes, state: context.state)
                // Pure black: StandBy extends this to the whole screen, so the painting's border becomes the bezel.
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(SurfaceStyle.moonlight)
                .widgetURL(DeepLink.night)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    NightActivityExpandedLeadingView(attributes: context.attributes, state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    NightActivityExpandedTrailingView(attributes: context.attributes, state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    NightActivityExpandedBottomView(attributes: context.attributes, state: context.state)
                }
            } compactLeading: {
                NightActivityCompactLeadingView(state: context.state)
            } compactTrailing: {
                NightActivityCompactTrailingView(attributes: context.attributes, state: context.state)
            } minimal: {
                NightActivityMinimalView(attributes: context.attributes, state: context.state)
            }
            .keylineTint(SurfaceStyle.lamp)
            .widgetURL(DeepLink.night)
        }
    }
}
