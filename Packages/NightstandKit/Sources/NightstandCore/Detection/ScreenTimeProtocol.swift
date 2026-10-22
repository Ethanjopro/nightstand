import Foundation

/// The shared language between the app (which schedules Screen Time monitoring) and the
/// DeviceActivityMonitor extension (which hears the thresholds).
///
/// It lives in Core, with no DeviceActivity import, for two reasons: the extension may link
/// nothing heavier than Core, and plain `String`/`Date` logic can be unit-tested with `swift test`
/// on a Mac, which matters because none of the real thing can run in the simulator.
public enum ScreenTimeProtocol {

    // MARK: Thresholds

    /// Minutes of use at which the monitor is told. Cumulative within one scheduled interval.
    /// The game's own thresholds (1, 5 and 15 minutes) are in here (a test pins that); the rest
    /// give the morning story a finer sense of "how long" without more callbacks than needed.
    public static let thresholdMinutes: [Int] = [1, 2, 5, 10, 15, 20, 30, 45, 60]

    /// DeviceActivity rejects schedules shorter than this (`intervalTooShort`).
    public static let minimumIntervalLength: TimeInterval = 15 * 60

    // MARK: Names

    /// How one night is covered by schedules. The suffix of the activity name.
    public enum Segment: String, CaseIterable, Sendable {
        /// One schedule for the whole watched span.
        case whole = "w"
        /// Split fallback: bedtime until midnight.
        case beforeMidnight = "a"
        /// Split fallback: midnight until wake-up. Its thresholds start from zero again.
        case afterMidnight = "b"
    }

    /// Whether a night that crosses midnight gets one schedule or two.
    public enum OvernightStrategy: Sendable {
        /// One schedule whose start is later than its end (22:30 → 06:30). The simplest thing that
        /// should work; whether DeviceActivity accepts it is a Stage 2 device check.
        case singleSchedule
        /// The documented-safe fallback: 22:30 → 23:59:59 and 00:00 → 06:30, with distinct names.
        /// Thresholds reset in each interval, so readings after midnight carry the earlier total.
        case splitAtMidnight
    }

    static let activityPrefix = "nightstand"
    static let eventPrefix = "usage."

    /// `usage.5`
    public static func eventName(minutes: Int) -> String { "\(eventPrefix)\(minutes)" }

    /// The minutes in an event name, or nil if it isn't one of ours.
    public static func minutes(fromEventName name: String) -> Int? {
        guard name.hasPrefix(eventPrefix), let minutes = Int(name.dropFirst(eventPrefix.count)),
              (1...24 * 60).contains(minutes) else { return nil }
        return minutes
    }

    /// `nightstand.<night id>.w`. Encoding the night's id means a late callback from a schedule
    /// that belongs to a finished night can never be mistaken for tonight's.
    public static func activityName(nightID: UUID, segment: Segment) -> String {
        "\(activityPrefix).\(nightID.uuidString).\(segment.rawValue)"
    }

    public static func parseActivityName(_ name: String) -> (nightID: UUID, segment: Segment)? {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == activityPrefix,
              let id = UUID(uuidString: String(parts[1])), let segment = Segment(rawValue: String(parts[2])) else { return nil }
        return (id, segment)
    }

    /// True for any activity this app started, whichever night it belonged to.
    public static func isOurs(_ name: String) -> Bool { name.hasPrefix(activityPrefix + ".") }

    /// A threshold as `DateComponents` (60 minutes is spelled as one hour).
    public static func threshold(minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60)
    }
}

// MARK: - Planning schedules

/// One DeviceActivity schedule to start.
public struct ScreenTimeSegmentPlan: Equatable, Sendable {
    public var segment: ScreenTimeProtocol.Segment
    public var activityName: String
    /// The concrete span this covers (for logs and tests).
    public var start: Date
    public var end: Date
    /// Time-only components, as DeviceActivity wants them. Mixing date and time-only components
    /// fails silently (research Q7), so only hour, minute and second are ever set.
    public var intervalStart: DateComponents
    public var intervalEnd: DateComponents

    /// How long DeviceActivity actually sees this interval. The pre-midnight half is handed
    /// 23:59:59 as its end, one second short of `end`, so a bedtime of 23:45 leaves 14:59, not 15:00.
    public var intervalLength: TimeInterval {
        end.timeIntervalSince(start) - (segment == .beforeMidnight ? ScreenTimePlan.preMidnightShortfall : 0)
    }
}

/// What came of starting a plan's schedules one by one.
public struct ScreenTimeStartReport {
    public var started: [ScreenTimeSegmentPlan] = []
    public var failures: [(plan: ScreenTimeSegmentPlan, error: any Error)] = []

    public var firstError: (any Error)? { failures.first?.error }
}

public enum ScreenTimePlan {

    /// The schedules to run for `night`, as of `now`. Empty when Screen Time can't help:
    ///  - a debug fast-forward night (its window is minutes long; the simulated detector covers it),
    ///  - a watched span shorter than DeviceActivity's 15-minute minimum.
    /// Segments that have already ended are dropped, so a lamp lit after midnight never schedules
    /// a pre-midnight interval that would quietly resolve to tomorrow evening.
    /// The 15-minute minimum is measured on the interval DeviceActivity will really be given, which
    /// for the pre-midnight half ends at 23:59:59 (`ScreenTimeSegmentPlan.intervalLength`).
    public static func segments(for night: ActiveNight, now: Date, strategy: ScreenTimeProtocol.OvernightStrategy,
                                calendar: Calendar) -> [ScreenTimeSegmentPlan] {
        guard !night.isFastForward else { return [] }
        let start = minuteFloor(night.watch.start)
        let end = night.window.end
        guard end > start else { return [] }

        var spans: [(ScreenTimeProtocol.Segment, Date, Date)] = [(.whole, start, end)]
        if strategy == .splitAtMidnight, let midnight = midnightBoundary(in: night.window, calendar: calendar),
           start < midnight, midnight < end {
            spans = [(.beforeMidnight, start, midnight), (.afterMidnight, midnight, end)]
        }

        return spans
            .map { segment, from, to in
                ScreenTimeSegmentPlan(
                    segment: segment,
                    activityName: ScreenTimeProtocol.activityName(nightID: night.id, segment: segment),
                    start: from, end: to,
                    // The pre-midnight half ends at the last second of the day; the other half starts at 00:00:00.
                    intervalStart: segment == .afterMidnight ? DateComponents(hour: 0, minute: 0, second: 0) : clock(from, calendar),
                    intervalEnd: segment == .beforeMidnight ? DateComponents(hour: 23, minute: 59, second: 59) : clock(to, calendar)
                )
            }
            .filter { $0.intervalLength >= ScreenTimeProtocol.minimumIntervalLength && $0.end > now }
    }

    /// Starts every schedule in `plan` on its own: one that DeviceActivity refuses never stops the
    /// others from starting, so a rejected half of a split night still leaves the other half
    /// watching. The caller throws only if nothing started (`report.started.isEmpty`).
    public static func startEach(_ plan: [ScreenTimeSegmentPlan],
                                 using start: (ScreenTimeSegmentPlan) throws -> Void) -> ScreenTimeStartReport {
        var report = ScreenTimeStartReport()
        for segment in plan {
            do {
                try start(segment)
                report.started.append(segment)
            } catch {
                report.failures.append((segment, error))
            }
        }
        return report
    }

    /// Every activity name that could belong to `night`, for stopping them all.
    public static func allActivityNames(for night: ActiveNight) -> [String] {
        ScreenTimeProtocol.Segment.allCases.map { ScreenTimeProtocol.activityName(nightID: night.id, segment: $0) }
    }

    /// The first midnight inside the window, or nil if the window doesn't cross one.
    public static func midnightBoundary(in window: NightWindow, calendar: Calendar) -> Date? {
        guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: window.start)),
              next > window.start, next < window.end else { return nil }
        return next
    }

    /// Does the player's watched span run through midnight (so overnight scheduling matters)?
    public static func crossesMidnight(_ night: ActiveNight, calendar: Calendar) -> Bool {
        guard let midnight = midnightBoundary(in: night.window, calendar: calendar) else { return false }
        return minuteFloor(night.watch.start) < midnight
    }

    /// The pre-midnight half's end (23:59:59) falls this far short of midnight.
    static let preMidnightShortfall: TimeInterval = 1

    static func minuteFloor(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    private static func clock(_ date: Date, _ calendar: Calendar) -> DateComponents {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return DateComponents(hour: c.hour, minute: c.minute, second: 0)
    }
}

// MARK: - Reading threshold events

/// What the monitor extension should do with one threshold callback. Pure, so every edge case
/// (duplicates, stale schedules, the split-schedule carry) is covered by tests rather than by
/// waiting for a real night.
public enum ScreenTimeReading {

    public enum Decision: Equatable, Sendable {
        case record(UsageSample)
        case ignore(String)
    }

    public static func decide(eventName: String, activityName: String, night: ActiveNight?, ledger: UsageLedger,
                              now: Date, calendar: Calendar) -> Decision {
        guard let minutes = ScreenTimeProtocol.minutes(fromEventName: eventName) else { return .ignore("not our event") }
        guard let parsed = ScreenTimeProtocol.parseActivityName(activityName) else { return .ignore("not our activity") }
        guard let night else { return .ignore("no lamp is lit") }
        guard parsed.nightID == night.id else { return .ignore("belongs to another night") }

        var cumulative = TimeInterval(minutes * 60)
        // Use that crossed a threshold happened inside the interval, so a callback that arrives
        // late is still stamped inside the window (scoring drops readings after wake-up).
        var at = min(max(now, night.watch.start), night.window.end)

        switch parsed.segment {
        case .whole:
            break
        case .beforeMidnight:
            if let midnight = ScreenTimePlan.midnightBoundary(in: night.window, calendar: calendar) {
                at = min(at, midnight.addingTimeInterval(-1))
            }
        case .afterMidnight:
            // Thresholds restarted at midnight: add what the first interval had reached.
            // (A lower bound: it is the highest threshold crossed before midnight.)
            if let midnight = ScreenTimePlan.midnightBoundary(in: night.window, calendar: calendar) {
                cumulative += carried(from: ledger, before: midnight)
                at = max(at, midnight)
            }
        }

        // Duplicate and out-of-order callbacks happen (research Q7). The ledger keeps the largest
        // reading, so a reading that adds nothing is simply not written.
        if ledger.total() >= cumulative { return .ignore("already recorded") }
        return .record(UsageSample(at: at, cumulative: cumulative, source: .screenTime))
    }

    /// Screen Time use already counted before `midnight` (ignores debug readings).
    static func carried(from ledger: UsageLedger, before midnight: Date) -> TimeInterval {
        ledger.samples.filter { $0.source == .screenTime && $0.at < midnight }.map(\.cumulative).max() ?? 0
    }
}
