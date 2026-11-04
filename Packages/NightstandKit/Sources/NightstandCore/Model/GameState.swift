import Foundation

/// Which phone-use detector the game listens to.
public enum DetectorMode: String, Codable, CaseIterable, Sendable {
    /// Screen Time on a real iPhone when authorized, otherwise the simulated detector.
    case automatic
    /// Always use the simulated (debug) detector.
    case simulated
}

public struct Preferences: Codable, Hashable, Sendable {
    public var soundEnabled: Bool
    public var hapticsEnabled: Bool
    public var detectorMode: DetectorMode
    /// The player chose apps/categories in the Screen Time picker (device only).
    public var screenTimeConfigured: Bool
    /// Show the debug menu entry point outside DEBUG builds.
    public var showsDebugMenu: Bool
    /// The app version that last asked for an App Store rating (each version asks at most once).
    public var lastReviewPromptVersion: String?
    /// The player asked for a quiet reminder at bedtime that the lamp is ready (opt-in).
    public var bedtimeReminder: Bool

    public init(soundEnabled: Bool = true, hapticsEnabled: Bool = true, detectorMode: DetectorMode = .automatic,
                screenTimeConfigured: Bool = false, showsDebugMenu: Bool = false, lastReviewPromptVersion: String? = nil,
                bedtimeReminder: Bool = false) {
        self.soundEnabled = soundEnabled
        self.hapticsEnabled = hapticsEnabled
        self.detectorMode = detectorMode
        self.screenTimeConfigured = screenTimeConfigured
        self.showsDebugMenu = showsDebugMenu
        self.lastReviewPromptVersion = lastReviewPromptVersion
        self.bedtimeReminder = bedtimeReminder
    }
}

/// Everything the game remembers, shared through the App Group by the app, widgets and
/// the monitor extension. Usage readings live in a separate ledger file (see `SharedStore`)
/// so the monitor extension never has to rewrite this.
public struct GameState: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var schedule: SleepSchedule
    public var hasOnboarded: Bool
    public var worldID: String
    public var progress: WorldProgress
    /// The lamp is lit.
    public var activeNight: ActiveNight?
    /// A resolved night whose "While you slept" summary hasn't been seen yet.
    public var unseenMorning: NightResult?
    /// Recent results, newest first (trimmed to `GameConstants.recentHistoryLimit`).
    public var recentNights: [NightResult]
    public var preferences: Preferences

    public init(version: Int = GameState.currentVersion, schedule: SleepSchedule = SleepSchedule(), hasOnboarded: Bool = false,
                worldID: String = LighthouseWorld.worldID, progress: WorldProgress = WorldProgress(),
                activeNight: ActiveNight? = nil, unseenMorning: NightResult? = nil, recentNights: [NightResult] = [],
                preferences: Preferences = Preferences()) {
        self.version = version
        self.schedule = schedule
        self.hasOnboarded = hasOnboarded
        self.worldID = worldID
        self.progress = progress
        self.activeNight = activeNight
        self.unseenMorning = unseenMorning
        self.recentNights = recentNights
        self.preferences = preferences
    }

    public static let initial = GameState()

    public var world: any World { Worlds.world(id: worldID) }
    public var worldSnapshot: WorldSnapshot { world.snapshot(of: progress) }
    public var lastResult: NightResult? { recentNights.first }
}

// MARK: - Tolerant decoding
//
// The save file outlives any one build of the app. Decoding never throws away the player's world
// because of a field this build doesn't know, a field an older build didn't write, or one bad
// entry: everything except `progress` falls back to a sensible default. If `progress` itself can't
// be read, decoding throws so `SharedStore` backs the file up instead of overwriting it.
// Every new persisted field needs a default here (and a case in SaveFormatTests).

extension Preferences {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Preferences()
        self.init(
            soundEnabled: (try? c.decodeIfPresent(Bool.self, forKey: .soundEnabled)) ?? defaults.soundEnabled,
            hapticsEnabled: (try? c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled)) ?? defaults.hapticsEnabled,
            detectorMode: (try? c.decodeIfPresent(DetectorMode.self, forKey: .detectorMode)) ?? defaults.detectorMode,
            screenTimeConfigured: (try? c.decodeIfPresent(Bool.self, forKey: .screenTimeConfigured)) ?? defaults.screenTimeConfigured,
            showsDebugMenu: (try? c.decodeIfPresent(Bool.self, forKey: .showsDebugMenu)) ?? defaults.showsDebugMenu,
            lastReviewPromptVersion: (try? c.decodeIfPresent(String.self, forKey: .lastReviewPromptVersion)) ?? defaults.lastReviewPromptVersion,
            bedtimeReminder: (try? c.decodeIfPresent(Bool.self, forKey: .bedtimeReminder)) ?? defaults.bedtimeReminder
        )
    }
}

extension GameState {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? GameState.currentVersion,
            schedule: (try? c.decodeIfPresent(SleepSchedule.self, forKey: .schedule)) ?? SleepSchedule(),
            hasOnboarded: (try? c.decodeIfPresent(Bool.self, forKey: .hasOnboarded)) ?? false,
            worldID: (try? c.decodeIfPresent(String.self, forKey: .worldID)) ?? LighthouseWorld.worldID,
            // The one field that must not silently reset.
            progress: try c.decodeIfPresent(WorldProgress.self, forKey: .progress) ?? WorldProgress(),
            activeNight: try? c.decodeIfPresent(ActiveNight.self, forKey: .activeNight),
            unseenMorning: try? c.decodeIfPresent(NightResult.self, forKey: .unseenMorning),
            recentNights: (try? c.decodeIfPresent(LossyArray<NightResult>.self, forKey: .recentNights))?.elements ?? [],
            preferences: (try? c.decodeIfPresent(Preferences.self, forKey: .preferences)) ?? Preferences()
        )
    }
}

/// Decodes the elements it can and skips the rest.
struct LossyArray<Element: Decodable>: Decodable {
    var elements: [Element]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else if (try? container.decode(Skip.self)) == nil {
                break   // couldn't even step past it; keep what we have
            }
        }
        self.elements = elements
    }

    private struct Skip: Decodable {
        init(from decoder: Decoder) throws {}
    }
}
