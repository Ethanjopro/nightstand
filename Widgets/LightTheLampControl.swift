import AppIntents
import SwiftUI
import WidgetKit

/// "Light the Lamp" in Control Center and as a Lock Screen control: the fastest bedtime path.
/// One press, no app to open, the same intent as the in-app button and the widget.
///
/// A plain button, not a toggle: a toggle would invite switching the lamp *off*, and putting the
/// lamp out is a deliberate act that belongs inside the app, not on a control you can brush at night.
struct LightTheLampControl: ControlWidget {
    static let kind = "com.ethanjones.nightstand.control.light-the-lamp"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LightTheLampIntent()) {
                Label("Light the Lamp", systemImage: "light.beacon.max.fill")
            }
            .tint(SurfaceStyle.lamp)
        }
        .displayName("Light the Lamp")
        .description("Light the lamp at bedtime, without opening the app.")
    }
}
