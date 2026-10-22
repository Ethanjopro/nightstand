import SwiftUI
import WidgetKit

@main
struct NightstandWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NightLiveActivity()
        LighthouseWidget()
        NightClockWidget()
        LightTheLampControl()
    }
}
