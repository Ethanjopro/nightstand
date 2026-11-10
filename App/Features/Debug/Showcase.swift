#if DEBUG
import Foundation
import NightstandCore

/// App Store screenshots and UI review in the Simulator, with no taps:
///
///     xcrun simctl launch booted com.ethanjones.nightstand -showcase grown -screen settings
///
/// `-showcase fresh | grown | dusk | morning | night` runs the app on a throwaway store and log seeded
/// for that moment, so the Simulator's own save is never touched. `-screen settings | world | log |
/// debug | gallery | tips` opens that sheet at launch. DEBUG builds only (scripts/app-store-screenshots.sh).
enum Showcase {
    static var preset: String? { argument("-showcase") }
    static var screen: String? { argument("-screen") }

    private static func argument(_ flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    private static var root: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("nightstand-showcase", isDirectory: true)
    }

    /// Where the seeded log lives (deleted and rewritten at each showcase launch).
    static var logURL: URL { root.appendingPathComponent("log.store") }

    /// A fresh store seeded for `preset`, or nil outside a showcase launch.
    static let store: SharedStore? = {
        guard let preset else { return nil }
        try? FileManager.default.removeItem(at: root)
        let store = SharedStore(directory: root.appendingPathComponent("state", isDirectory: true))
        store.update { $0 = state(for: preset) }
        return store
    }()

    static func state(for preset: String, now: Date = Date(), calendar: Calendar = .current) -> GameState {
        guard preset != "fresh" else { return GameState() }
        var state = GameState(hasOnboarded: true)
        let ships = 14
        state.progress = WorldProgress(shipsDocked: ships, shipsWaiting: 0, currentStreak: 6, bestStreak: 9,
                                       nightsKept: 17, perfectNights: 11)
        // The last six evenings, newest first, each bringing one ship in.
        state.recentNights = (1...6).map { daysAgo in
            let evening = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
            let window = state.schedule.window(forEvening: evening, calendar: calendar)
            let glance = daysAgo == 3
            return NightResult(id: UUID(), key: NightKey(window: window, calendar: calendar), window: window,
                               litAt: window.start.addingTimeInterval(-10 * 60), endedAt: window.end,
                               shipName: ShipNames.name(forShip: ships - daysAgo), totalUsage: glance ? 90 : 0,
                               peakLamp: glance ? .flicker : .steady, coverage: 1, outcome: glance ? .briefGlance : .clearNight,
                               litLate: false, endedEarly: false, shipsArrived: 1, streakAfter: 7 - daysAgo,
                               isNewBest: false, missedNightsBefore: 0, newPieceIDs: [])
        }
        state.progress.lastNight = state.recentNights.first?.key

        switch preset {
        case "dusk":
            // Bedtime an hour from now: Home under the dusk sky with the lamp ready to light
            // (demo recordings of the ceremony, whatever the time of day).
            let bed = calendar.dateComponents([.hour, .minute], from: now.addingTimeInterval(3600))
            let bedtime = ClockTime(hour: bed.hour!, minute: bed.minute!)
            let wake = calendar.dateComponents([.hour, .minute], from: now.addingTimeInterval(9 * 3600))
            state.schedule = SleepSchedule(bedtime: bedtime, wake: ClockTime(hour: wake.hour!, minute: wake.minute!))
        case "morning":
            // Last night is the one just ended: its morning hasn't been seen, and it built something.
            if var last = state.recentNights.first {
                last = NightResult(id: last.id, key: last.key, window: last.window, litAt: last.litAt, endedAt: last.endedAt,
                                   shipName: last.shipName, totalUsage: 0, peakLamp: .steady, coverage: 1, outcome: .clearNight,
                                   litLate: false, endedEarly: false, shipsArrived: 1, streakAfter: 6, isNewBest: false,
                                   missedNightsBefore: 0, newPieceIDs: [LighthouseWorld.catalog[min(ships, LighthouseWorld.catalog.count) - 1].id])
                state.recentNights[0] = last
                state.unseenMorning = last
            }
        case "night":
            // Lit three hours ago, five to go: the in-app night view mid-voyage.
            let window = NightWindow(start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(5 * 3600))
            state.activeNight = ActiveNight(key: NightKey(window: window, calendar: calendar), window: window,
                                            litAt: window.start, shipName: ShipNames.name(forShip: ships))
        default:
            break
        }
        return state
    }
}
#endif
