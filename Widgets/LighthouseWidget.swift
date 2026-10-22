import SwiftUI
import WidgetKit
import NightstandCore
import NightstandScenes

/// Home Screen and StandBy widget. (Skeleton — the system-surfaces pass designs it.)
struct LighthouseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Lighthouse", provider: LighthouseProvider()) { entry in
            WorldDioramaView(DioramaConfiguration(world: entry.world, sky: .dusk))
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Lighthouse")
        .description("Your lighthouse and the world it's growing.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct LighthouseEntry: TimelineEntry {
    var date: Date
    var world: WorldSnapshot
}

struct LighthouseProvider: TimelineProvider {
    func placeholder(in context: Context) -> LighthouseEntry { LighthouseEntry(date: .now, world: .lighthouse(ships: 4)) }
    func getSnapshot(in context: Context, completion: @escaping (LighthouseEntry) -> Void) {
        completion(LighthouseEntry(date: .now, world: SharedStore.shared.load().worldSnapshot))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LighthouseEntry>) -> Void) {
        completion(Timeline(entries: [LighthouseEntry(date: .now, world: SharedStore.shared.load().worldSnapshot)], policy: .atEnd))
    }
}
