import SwiftUI
import WidgetKit
import NightstandCore

/// Home Screen, Lock Screen and StandBy widget. Views live in Shared/Surfaces.
///
/// Before bedtime it shows the world with a "Light the lamp" button; at night, the night painting
/// with the live clock; in the morning, where the ship is. See docs/decisions/surfaces.md.
struct LighthouseWidget: Widget {
    static let kind = "Lighthouse"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: LighthouseProvider(previewScenario: .dusk)) { entry in
            LighthouseWidgetFamilyView(entry: entry)
        }
        .configurationDisplayName("Lighthouse")
        .description("Light the lamp at bedtime and watch your little world grow.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
        // The picture runs to the edge (StandBy shows small widgets full-bleed); the views keep their own insets.
        .contentMarginsDisabled()
    }
}

private struct LighthouseWidgetFamilyView: View {
    @Environment(\.widgetFamily) private var family
    var entry: LighthouseEntry

    var body: some View {
        LighthouseWidgetView(entry: entry, family: family)
            .containerBackground(for: .widget) {
                // Accessory widgets sit on the Lock Screen's own material; everything else is black behind the painting.
                switch family {
                case .accessoryCircular, .accessoryRectangular, .accessoryInline: Color.clear
                default: Color.black
                }
            }
    }
}

/// Reads the shared state the app and the monitor extension write, and lays out the coming hours.
struct LighthouseProvider: TimelineProvider {
    /// What the widget gallery shows before the player has added the widget.
    var previewScenario: SurfaceScenario

    func placeholder(in context: Context) -> LighthouseEntry { .sample(previewScenario) }

    func getSnapshot(in context: Context, completion: @escaping (LighthouseEntry) -> Void) {
        if context.isPreview {
            completion(.sample(previewScenario))
        } else {
            completion(Self.current())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LighthouseEntry>) -> Void) {
        let now = Date()
        let store = SharedStore.shared
        let state = store.load()
        let ledger = state.activeNight.map { store.ledger(for: $0.id) }
        let entries = LighthouseTimeline.entries(state: state, ledger: ledger, now: now)
        completion(Timeline(entries: entries, policy: LighthouseTimeline.policy(for: entries, now: now)))
    }

    static func current() -> LighthouseEntry {
        let store = SharedStore.shared
        let state = store.load()
        return LighthouseEntry(state: state, date: .now, ledger: state.activeNight.map { store.ledger(for: $0.id) })
    }
}
