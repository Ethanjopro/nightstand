import Foundation

/// A night in progress: the lamp is lit.
public struct ActiveNight: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var key: NightKey
    /// The player's bedtime-to-wake window this night is scored against.
    public var window: NightWindow
    public var litAt: Date
    /// The ship sailing for the lamp tonight.
    public var shipName: String
    /// Debug: a compressed night (1 real minute = 1 hour). Never touches real progress rules
    /// differently, but is flagged so it can be told apart in the log.
    public var isFastForward: Bool
    /// A practice night's own compression (a 30-minute rehearsal of an 8-hour night is ×16).
    /// Optional, so saves written before it existed decode unchanged.
    public var timeScaleOverride: Double?

    public init(id: UUID = UUID(), key: NightKey, window: NightWindow, litAt: Date, shipName: String, isFastForward: Bool = false,
                timeScaleOverride: Double? = nil) {
        self.id = id
        self.key = key
        self.window = window
        self.litAt = litAt
        self.shipName = shipName
        self.isFastForward = isFastForward
        self.timeScaleOverride = timeScaleOverride
    }

    /// 1 for real nights; `GameConstants.fastForwardScale` for debug fast-forward nights; a
    /// rehearsal's own scale.
    public var timeScale: Double { timeScaleOverride ?? (isFastForward ? GameConstants.fastForwardScale : 1) }

    /// The span the lamp actually watches: from lighting (or bedtime, if lit early) to wake-up.
    public var watch: NightWindow { NightWindow(start: max(litAt, window.start), end: window.end) }
}

/// How the night went for the ship. Never "sunk": the worst case is waiting offshore.
public enum NightOutcome: String, Codable, CaseIterable, Sendable {
    /// The lamp burned steady all night. The ship docked at dawn.
    case clearNight
    /// A quick glance made the lamp flicker; the ship still docked at dawn.
    case briefGlance
    /// The lamp burned low (or was lit late / put out a little early). The ship came in late.
    case lateArrival
    /// The lamp went dark for a while (or covered too little of the night).
    /// The ship anchored offshore and will come in with the next good night.
    case waitedOffshore

    /// Did tonight's ship make port this morning?
    public var shipDocked: Bool { self != .waitedOffshore }

    /// Nights in a row count the nights the ship made port.
    public var keepsStreak: Bool { shipDocked }

    public var isPerfect: Bool { self == .clearNight }
}

/// The scored result of one night.
public struct NightResult: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var key: NightKey
    public var window: NightWindow
    public var litAt: Date
    /// When the night was resolved: wake-up, or earlier if the player ended it.
    public var endedAt: Date
    public var shipName: String
    /// Total phone use inside the window.
    public var totalUsage: TimeInterval
    public var peakLamp: LampLevel
    /// Share of the window the lamp covered (after graces).
    public var coverage: Double
    public var outcome: NightOutcome
    public var litLate: Bool
    public var endedEarly: Bool
    /// Ships that docked this morning (tonight's plus any that were waiting offshore).
    public var shipsArrived: Int
    /// Nights in a row after this night.
    public var streakAfter: Int
    /// True if this night beat the previous best run.
    public var isNewBest: Bool
    /// Calendar nights skipped since the previous resolved night.
    public var missedNightsBefore: Int
    /// World pieces unlocked by this morning's arrivals.
    public var newPieceIDs: [String]
    /// CoreMotion's view of the night, when available (device only).
    public var stillness: StillnessReport?
    public var isFastForward: Bool
    /// See `ActiveNight.timeScaleOverride`.
    public var timeScaleOverride: Double?

    public init(id: UUID, key: NightKey, window: NightWindow, litAt: Date, endedAt: Date, shipName: String,
                totalUsage: TimeInterval, peakLamp: LampLevel, coverage: Double, outcome: NightOutcome,
                litLate: Bool, endedEarly: Bool, shipsArrived: Int, streakAfter: Int, isNewBest: Bool,
                missedNightsBefore: Int, newPieceIDs: [String], stillness: StillnessReport? = nil, isFastForward: Bool = false,
                timeScaleOverride: Double? = nil) {
        self.id = id
        self.key = key
        self.window = window
        self.litAt = litAt
        self.endedAt = endedAt
        self.shipName = shipName
        self.totalUsage = totalUsage
        self.peakLamp = peakLamp
        self.coverage = coverage
        self.outcome = outcome
        self.litLate = litLate
        self.endedEarly = endedEarly
        self.shipsArrived = shipsArrived
        self.streakAfter = streakAfter
        self.isNewBest = isNewBest
        self.missedNightsBefore = missedNightsBefore
        self.newPieceIDs = newPieceIDs
        self.stillness = stillness
        self.isFastForward = isFastForward
        self.timeScaleOverride = timeScaleOverride
    }

    /// 1 for real nights; `GameConstants.fastForwardScale` for debug fast-forward nights; a
    /// rehearsal's own scale.
    public var timeScale: Double { timeScaleOverride ?? (isFastForward ? GameConstants.fastForwardScale : 1) }

    /// When this night's ship reaches (or reached) port, given how the night went.
    public var arrival: Date { Voyage.arrival(window: window, outcome: outcome, timeScale: timeScale) }

    /// How long the lamp burned (lighting to resolution).
    public var lampBurned: TimeInterval { max(0, endedAt.timeIntervalSince(litAt)) }
}

/// A secondary signal from CoreMotion activity history: did the phone sit still overnight?
public struct StillnessReport: Codable, Hashable, Sendable {
    /// Share of the window the phone was stationary (0...1).
    public var stationaryFraction: Double
    /// Number of separate times the phone was picked up / moved.
    public var pickups: Int

    public init(stationaryFraction: Double, pickups: Int) {
        self.stationaryFraction = stationaryFraction
        self.pickups = pickups
    }

    public var satStill: Bool { stationaryFraction >= 0.9 && pickups <= 1 }
}

/// Cumulative progress. Ships docked and best streak only ever go up; nothing built is removed.
public struct WorldProgress: Codable, Hashable, Sendable {
    /// Ships that have reached port. Drives world growth. Never decreases.
    public var shipsDocked: Int
    /// Ships anchored offshore after dark nights; they dock with the next good night.
    public var shipsWaiting: Int
    /// Nights in a row the ship made port.
    public var currentStreak: Int
    public var bestStreak: Int
    /// Nights the lamp was lit and resolved.
    public var nightsKept: Int
    public var perfectNights: Int
    /// The most recent resolved night.
    public var lastNight: NightKey?

    public init(shipsDocked: Int = 0, shipsWaiting: Int = 0, currentStreak: Int = 0, bestStreak: Int = 0,
                nightsKept: Int = 0, perfectNights: Int = 0, lastNight: NightKey? = nil) {
        self.shipsDocked = shipsDocked
        self.shipsWaiting = shipsWaiting
        self.currentStreak = currentStreak
        self.bestStreak = max(bestStreak, currentStreak)
        self.nightsKept = nightsKept
        self.perfectNights = perfectNights
        self.lastNight = lastNight
    }

    /// Index of the next ship to sail (for naming).
    public var nextShipIndex: Int { shipsDocked + shipsWaiting }
}

extension WorldProgress {
    /// Tolerant of age, strict about damage: a counter an older file didn't write reads as 0, but a
    /// counter that is present and unreadable throws, so the file is backed up rather than reset.
    /// The best streak is never below the current one (synthesized decoding would skip the
    /// memberwise init's normalization). See GameState.swift.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func count(_ key: CodingKeys) throws -> Int { max(0, try c.decodeIfPresent(Int.self, forKey: key) ?? 0) }
        self.init(shipsDocked: try count(.shipsDocked), shipsWaiting: try count(.shipsWaiting),
                  currentStreak: try count(.currentStreak), bestStreak: try count(.bestStreak),
                  nightsKept: try count(.nightsKept), perfectNights: try count(.perfectNights),
                  lastNight: try? c.decodeIfPresent(NightKey.self, forKey: .lastNight))
    }
}
