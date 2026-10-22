import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

// Widget and Live Activity *views*, compiled into both the widget extension and the app so the
// app's debug gallery renders exactly what the system shows. The Widget/ActivityConfiguration
// wrappers live in Widgets/. The Live Activity views are in ActivityViews.swift.

struct LighthouseWidgetView: View {
    var entry: LighthouseEntry
    var family: WidgetFamily

    var body: some View {
        WorldDioramaView(DioramaConfiguration(world: entry.state.worldSnapshot, sky: .dusk))
    }
}
