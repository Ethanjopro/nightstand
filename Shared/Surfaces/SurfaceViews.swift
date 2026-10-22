import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

// Widget and Live Activity *views*, compiled into both the widget extension and the app so the
// app's debug gallery renders exactly what the system shows. The Widget/ActivityConfiguration
// wrappers live in Widgets/. (The system-surfaces pass owns these bodies; keep the type names
// and initializers.)

struct LighthouseWidgetView: View {
    var entry: LighthouseEntry
    var family: WidgetFamily

    var body: some View {
        WorldDioramaView(DioramaConfiguration(world: entry.state.worldSnapshot, sky: .dusk))
    }
}

/// Lock Screen banner; StandBy shows it scaled 2× full-screen after a tap.
struct NightActivityLockScreenView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState

    var body: some View {
        NightSceneView(NightSceneConfiguration(world: attributes.world, lamp: state.lamp,
                                               voyage: attributes.litAt...state.voyageEnd, wake: attributes.window.end,
                                               caption: .litSince(attributes.litAt)))
    }
}

/// StandBy's first presentation and the Dynamic Island's minimal view.
struct NightActivityMinimalView: View {
    var state: NightActivityAttributes.ContentState
    var body: some View { LighthouseGlyph(lamp: state.lamp) }
}

struct NightActivityCompactLeadingView: View {
    var state: NightActivityAttributes.ContentState
    var body: some View { LighthouseGlyph(lamp: state.lamp) }
}

struct NightActivityCompactTrailingView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState
    var body: some View { SceneClockText(.live) }
}

/// The expanded Dynamic Island, as one view (the wrapper splits it into regions).
struct NightActivityExpandedView: View {
    var attributes: NightActivityAttributes
    var state: NightActivityAttributes.ContentState
    var body: some View { SceneClockText(.live) }
}
