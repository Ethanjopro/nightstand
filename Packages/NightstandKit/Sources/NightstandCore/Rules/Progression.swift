import Foundation

/// What a resolved night did to progress.
public struct ProgressDelta: Hashable, Sendable {
    public var shipsArrived: Int
    public var newPieces: [WorldPiece]
    public var missedNights: Int
    public var streakBroken: Bool
    public var isNewBest: Bool
    /// The night was already counted (same or older key); nothing changed.
    public var ignored: Bool
}

/// Applies a night's outcome to progress. Gentle by construction:
///  - ships docked and best streak never decrease; nothing built is removed;
///  - a dark night only holds the ship offshore — it docks with the next good night;
///  - only the "nights in a row" counter can reset (after a dark night or a skipped night).
public enum Progression {

    public static func apply(_ outcome: NightOutcome, night key: NightKey, to progress: WorldProgress,
                             world: any World, calendar: Calendar) -> (WorldProgress, ProgressDelta) {
        var p = progress

        if let last = p.lastNight, key <= last {
            return (p, ProgressDelta(shipsArrived: 0, newPieces: [], missedNights: 0, streakBroken: false, isNewBest: false, ignored: true))
        }

        var missed = 0
        var broken = false
        if let last = p.lastNight {
            missed = max(0, key.days(since: last, calendar: calendar) - 1)
            if missed > 0 && p.currentStreak > 0 {
                p.currentStreak = 0
                broken = true
            }
        }

        let before = p.shipsDocked
        var arrived = 0
        if outcome.shipDocked {
            arrived = 1 + p.shipsWaiting
            p.shipsWaiting = 0
            p.shipsDocked += arrived
            p.currentStreak += 1
        } else {
            p.shipsWaiting += 1
            if p.currentStreak > 0 { broken = true }
            p.currentStreak = 0
        }

        let newBest = p.currentStreak > p.bestStreak
        p.bestStreak = max(p.bestStreak, p.currentStreak)
        p.nightsKept += 1
        if outcome.isPerfect { p.perfectNights += 1 }
        p.lastNight = key

        let delta = ProgressDelta(
            shipsArrived: arrived,
            newPieces: world.newPieces(from: before, to: p.shipsDocked),
            missedNights: missed,
            streakBroken: broken,
            isNewBest: newBest && p.currentStreak > 1,
            ignored: false
        )
        return (p, delta)
    }

    /// The streak as it should be *shown* today: if a night has been skipped since the last
    /// resolved night, the row is already broken even though no night has been resolved yet.
    public static func displayedStreak(_ progress: WorldProgress, schedule: SleepSchedule, now: Date, calendar: Calendar) -> Int {
        guard let last = progress.lastNight else { return progress.currentStreak }
        let tonight = NightKey(window: schedule.upcomingWindow(after: now, calendar: calendar), calendar: calendar)
        return tonight.days(since: last, calendar: calendar) > 1 ? 0 : progress.currentStreak
    }
}
