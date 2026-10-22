import Foundation
import WidgetKit
import NightstandCore

/// Sample situations for previews and the in-app debug gallery.
enum SurfaceScenario: String, CaseIterable, Identifiable {
    case firstEvening   // brand-new player, dusk, lamp not lit
    case dusk           // a few ships in, lamp ready to light
    case night          // lamp lit, steady, mid-voyage
    case nightDim       // lamp dimmed (≥5 min use)
    case nightDark      // lamp dark for a while
    case morning        // ship docked, summary unseen
    case townDay        // a grown town, daytime
    var id: String { rawValue }
}

/// One moment of the game for widgets. Built from the shared `GameState`.
/// (The system-surfaces pass owns this file's contents; keep the type name, `init(state:date:)`
/// and `sample(_:)`.)
struct LighthouseEntry: TimelineEntry {
    var date: Date
    var state: GameState

    init(state: GameState, date: Date) {
        self.date = date
        self.state = state
    }

    static func sample(_ scenario: SurfaceScenario, now: Date = .now) -> LighthouseEntry {
        LighthouseEntry(state: GameState(hasOnboarded: true, progress: WorldProgress(shipsDocked: 4, currentStreak: 3)), date: now)
    }
}

/// Live Activity sample attributes/state for previews and the gallery (night scenarios only).
enum ActivitySamples {
    static func make(_ scenario: SurfaceScenario, now: Date = .now) -> (NightActivityAttributes, NightActivityAttributes.ContentState)? {
        let window = NightWindow(start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(5 * 3600))
        let night = ActiveNight(key: NightKey(year: 2026, month: 10, day: 21), window: window, litAt: window.start, shipName: "Marigold")
        let lamp: LampLevel
        switch scenario {
        case .nightDim: lamp = .dim
        case .nightDark: lamp = .dark
        case .night: lamp = .steady
        default: return nil
        }
        return (NightActivityAttributes(night: night, world: .lighthouse(ships: 6)),
                .init(lamp: lamp, voyageEnd: Voyage.arrival(window: window, lamp: lamp)))
    }
}
