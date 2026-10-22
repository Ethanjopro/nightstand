import ActivityKit
import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

/// The night in StandBy and on the Lock Screen. (Skeleton — the system-surfaces pass designs it.)
struct NightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NightActivityAttributes.self) { context in
            NightSceneView(NightSceneConfiguration(
                world: context.attributes.world,
                lamp: context.state.lamp,
                voyage: context.attributes.litAt...context.state.voyageEnd,
                wake: context.attributes.window.end,
                caption: .litSince(context.attributes.litAt)))
                .activityBackgroundTint(.black)
                .widgetURL(DeepLink.night)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { SceneClockText(.live) }
            } compactLeading: {
                LighthouseGlyph(lamp: context.state.lamp)
            } compactTrailing: {
                SceneClockText(.live)
            } minimal: {
                LighthouseGlyph(lamp: context.state.lamp)
            }
        }
    }
}
