import Foundation

/// How brightly the lamp burns. Ordered from best to worst.
public enum LampLevel: Int, Codable, CaseIterable, Comparable, Sendable {
    case steady
    case flicker
    case dim
    case dark

    public static func < (lhs: LampLevel, rhs: LampLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The worst level reached for a total amount of phone use.
    public static func forUsage(_ seconds: TimeInterval) -> LampLevel {
        switch seconds {
        case GameConstants.darkAfter...: .dark
        case GameConstants.dimAfter...: .dim
        case GameConstants.flickerAfter...: .flicker
        default: .steady
        }
    }

    /// Relative brightness for art: 1 = full beam, 0 = out.
    public var brightness: Double {
        switch self {
        case .steady: 1
        case .flicker: 0.8
        case .dim: 0.45
        case .dark: 0
        }
    }
}

/// Where a usage reading came from.
public enum UsageSource: String, Codable, Sendable {
    /// DeviceActivity threshold events written by the monitor extension (device only).
    case screenTime
    /// Debug events from the simulated detector.
    case simulated
}

/// One reading of total phone use so far tonight.
public struct UsageSample: Codable, Hashable, Sendable {
    /// When this much use had been reached.
    public var at: Date
    /// Total phone use inside the window as of `at`.
    public var cumulative: TimeInterval
    public var source: UsageSource

    public init(at: Date, cumulative: TimeInterval, source: UsageSource) {
        self.at = at
        self.cumulative = cumulative
        self.source = source
    }
}

/// Every usage reading for one night. Readings are cumulative, so the total is the largest one.
/// Written by detectors (possibly from another process), read by the game.
public struct UsageLedger: Codable, Hashable, Sendable {
    public var nightID: UUID
    public var samples: [UsageSample]

    public init(nightID: UUID, samples: [UsageSample] = []) {
        self.nightID = nightID
        self.samples = samples.sorted { $0.at < $1.at }
    }

    public mutating func record(_ sample: UsageSample) {
        samples.append(sample)
        samples.sort { $0.at < $1.at }
    }

    /// Total use inside the window, counting only readings taken before `cutoff`.
    public func total(before cutoff: Date = .distantFuture) -> TimeInterval {
        samples.filter { $0.at <= cutoff }.map(\.cumulative).max() ?? 0
    }

    /// When cumulative use first reached `threshold`, if it did.
    public func firstTime(reaching threshold: TimeInterval) -> Date? {
        samples.first { $0.cumulative >= threshold }?.at
    }

    /// The worst lamp level reached over the whole night.
    public var peakLevel: LampLevel { LampLevel.forUsage(total()) }

    /// The lamp as it looks at `date`: flickers briefly after a glance, burns low after
    /// heavier use, and goes dark for a spell before the keeper relights it (dim).
    public func level(at date: Date) -> LampLevel {
        let used = total(before: date)
        switch LampLevel.forUsage(used) {
        case .steady:
            return .steady
        case .flicker:
            guard let t = firstTime(reaching: GameConstants.flickerAfter) else { return .steady }
            return date.timeIntervalSince(t) < GameConstants.flickerSpell ? .flicker : .steady
        case .dim:
            return .dim
        case .dark:
            guard let t = firstTime(reaching: GameConstants.darkAfter) else { return .dim }
            return date.timeIntervalSince(t) < GameConstants.darkSpell ? .dark : .dim
        }
    }

    /// The moment the current dark spell ends, if the lamp is dark at `date`.
    public func darkUntil(at date: Date) -> Date? {
        guard level(at: date) == .dark, let t = firstTime(reaching: GameConstants.darkAfter) else { return nil }
        return t.addingTimeInterval(GameConstants.darkSpell)
    }
}
