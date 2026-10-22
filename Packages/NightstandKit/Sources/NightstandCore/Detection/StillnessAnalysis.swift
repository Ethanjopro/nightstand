import Foundation

/// One entry from CoreMotion's activity history, reduced to what the game cares about.
/// (The device-only `MotionStillness` maps `CMMotionActivity` onto this; everything below it is
/// plain Foundation so it can be tested on a Mac.)
public struct MotionRecord: Equatable, Sendable {
    public enum Kind: Sendable { case stationary, moving, unknown }
    public enum Confidence: Int, Comparable, Sendable {
        case low, medium, high
        public static func < (a: Confidence, b: Confidence) -> Bool { a.rawValue < b.rawValue }
    }

    /// CoreMotion reports changes: this state lasts until the next record.
    public var start: Date
    public var kind: Kind
    public var confidence: Confidence

    public init(start: Date, kind: Kind, confidence: Confidence) {
        self.start = start
        self.kind = kind
        self.confidence = confidence
    }
}

/// "Did the phone sit still overnight?" from activity history. A secondary signal: it never
/// changes the score, it only colours the morning story (see `StillnessReport`).
public enum StillnessAnalysis {

    /// Less than this share of the window explained by the history means we don't know.
    static let minimumKnownShare = 0.5

    /// - Parameter records: history that should reach back before `window.start`, so the state the
    ///   phone was already in at bedtime is known. CoreMotion only logs *changes*, so a phone
    ///   that sat on the nightstand all night often has no record inside the window at all.
    public static func report(records: [MotionRecord], window: NightWindow, now: Date) -> StillnessReport? {
        let end = min(window.end, now)
        let observed = end.timeIntervalSince(window.start)
        guard observed > 0 else { return nil }

        // Low-confidence movement is noise (a bus passing, a heavy step): it never changes state.
        // Stationary readings are believed at any confidence.
        let usable = records
            .filter { $0.kind != .moving || $0.confidence >= .medium }
            .sorted { $0.start < $1.start }

        // The state in effect at bedtime is the last record before it.
        var current: MotionRecord.Kind? = usable.last(where: { $0.start <= window.start })?.kind
        if current == .unknown { current = nil }
        var cursor = window.start
        var stationary: TimeInterval = 0
        var moving: TimeInterval = 0
        var pickups = 0

        func close(at date: Date) {
            let span = max(0, min(date, end).timeIntervalSince(cursor))
            switch current {
            case .stationary: stationary += span
            case .moving: moving += span
            case .unknown, nil: break
            }
            cursor = max(cursor, min(date, end))
        }

        for record in usable where record.start > window.start && record.start < end {
            close(at: record.start)
            // A pickup is the phone going from still to moving, believed only at medium confidence or better.
            if current == .stationary, record.kind == .moving, record.confidence >= .medium { pickups += 1 }
            current = record.kind == .unknown ? nil : record.kind
        }
        close(at: end)

        let known = stationary + moving
        guard known >= observed * minimumKnownShare else { return nil }
        return StillnessReport(stationaryFraction: stationary / known, pickups: pickups)
    }
}
