import SwiftUI
import WidgetKit
import NightstandCore

/// "Night Clock": a bedside clock with the lighthouse around it, made for StandBy.
///
/// A second way into StandBy that doesn't depend on the Live Activity (D-16: StandBy shows an
/// activity's minimal view first, and whether the full scene persists overnight is a device
/// question). A small widget is shown full-bleed there and stays put, so the painting and the
/// live clock are always on the nightstand, lit or not.
struct NightClockWidget: Widget {
    static let kind = "NightClock"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: LighthouseProvider(previewScenario: .night)) { entry in
            NightClockFamilyView(entry: entry)
        }
        .configurationDisplayName("Night Clock")
        .description("A bedside clock with your lighthouse. Made for StandBy.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct NightClockFamilyView: View {
    @Environment(\.widgetFamily) private var family
    var entry: LighthouseEntry

    var body: some View {
        NightClockWidgetView(entry: entry, family: family)
            .containerBackground(.black, for: .widget)
    }
}
