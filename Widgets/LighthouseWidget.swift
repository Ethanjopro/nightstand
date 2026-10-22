import SwiftUI
import WidgetKit
import NightstandCore

/// Home Screen, Lock Screen and StandBy widget. Views live in Shared/Surfaces.
struct LighthouseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Lighthouse", provider: LighthouseProvider()) { entry in
            LighthouseWidgetFamilyView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Lighthouse")
        .description("Your lighthouse and the world it's growing.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct LighthouseWidgetFamilyView: View {
    @Environment(\.widgetFamily) private var family
    var entry: LighthouseEntry
    var body: some View { LighthouseWidgetView(entry: entry, family: family) }
}

struct LighthouseProvider: TimelineProvider {
    func placeholder(in context: Context) -> LighthouseEntry { .sample(.dusk) }
    func getSnapshot(in context: Context, completion: @escaping (LighthouseEntry) -> Void) {
        completion(LighthouseEntry(state: SharedStore.shared.load(), date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LighthouseEntry>) -> Void) {
        completion(Timeline(entries: [LighthouseEntry(state: SharedStore.shared.load(), date: .now)], policy: .atEnd))
    }
}
