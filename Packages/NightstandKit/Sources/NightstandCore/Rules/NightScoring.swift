import Foundation

/// The raw verdict on a night, before it touches progress.
public struct NightScore: Hashable, Sendable {
    public var totalUsage: TimeInterval
    public var peakLamp: LampLevel
    public var coverage: Double
    public var litLate: Bool
    public var endedEarly: Bool
    public var outcome: NightOutcome
}

/// Scores a night against the player's own window. Pure; every input is explicit.
public enum NightScoring {

    /// Share of the window the lamp covered, after graces: lighting a little after bedtime
    /// or ending a little before wake-up still counts as covering the whole window.
    public static func coverage(window: NightWindow, litAt: Date, endedAt: Date) -> Double {
        guard window.duration > 0 else { return 1 }
        var start = max(litAt, window.start)
        if start <= window.start.addingTimeInterval(GameConstants.lateLightingGrace) { start = window.start }
        var end = min(endedAt, window.end)
        if end >= window.end.addingTimeInterval(-GameConstants.wakeGrace) { end = window.end }
        return max(0, min(1, end.timeIntervalSince(start) / window.duration))
    }

    public static func outcome(peakLamp: LampLevel, coverage: Double) -> NightOutcome {
        let byUsage: NightOutcome = switch peakLamp {
        case .steady: .clearNight
        case .flicker: .briefGlance
        case .dim: .lateArrival
        case .dark: .waitedOffshore
        }
        let byCoverage: NightOutcome = switch coverage {
        case GameConstants.onTimeCoverage...: .clearNight
        case GameConstants.lateCoverage...: .lateArrival
        default: .waitedOffshore
        }
        return worse(byUsage, byCoverage)
    }

    public static func score(window: NightWindow, litAt: Date, endedAt: Date, ledger: UsageLedger) -> NightScore {
        // Only use inside the window counts; anything recorded after the night ended is ignored.
        let used = ledger.total(before: min(endedAt, window.end))
        let peak = LampLevel.forUsage(used)
        let cov = coverage(window: window, litAt: litAt, endedAt: endedAt)
        return NightScore(
            totalUsage: used,
            peakLamp: peak,
            coverage: cov,
            litLate: litAt > window.start.addingTimeInterval(GameConstants.lateLightingGrace),
            endedEarly: endedAt < window.end.addingTimeInterval(-GameConstants.wakeGrace),
            outcome: outcome(peakLamp: peak, coverage: cov)
        )
    }

    static func worse(_ a: NightOutcome, _ b: NightOutcome) -> NightOutcome {
        let order: [NightOutcome] = [.clearNight, .briefGlance, .lateArrival, .waitedOffshore]
        return order[max(order.firstIndex(of: a)!, order.firstIndex(of: b)!)]
    }
}

/// When the ship reaches port, for drawing. A delay slides arrival past wake-up; it never sinks.
public enum Voyage {
    /// - Parameter timeScale: 1 for real nights; fast-forward nights pass
    ///   `GameConstants.fastForwardScale` so delays compress with the night.
    public static func arrival(window: NightWindow, lamp: LampLevel, timeScale: Double = 1) -> Date {
        let scale = max(timeScale, 1)
        switch lamp {
        case .steady, .flicker: return window.end
        case .dim: return window.end.addingTimeInterval(GameConstants.lateArrivalDelay / scale)
        case .dark: return window.end.addingTimeInterval(GameConstants.offshoreDelay / scale)
        }
    }

    /// Where the ship is along its route (0 = horizon, 1 = in port) at `date`.
    public static func progress(start: Date, arrival: Date, at date: Date) -> Double {
        NightWindow(start: start, end: arrival).progress(at: date)
    }
}
