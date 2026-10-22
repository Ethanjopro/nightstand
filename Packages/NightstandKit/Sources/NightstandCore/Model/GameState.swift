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

    public init(soundEnabled: Bool = true, hapticsEnabled: Bool = true, detectorMode: DetectorMode = .automatic,
                screenTimeConfigured: Bool = false, showsDebugMenu: Bool = false) {
        self.soundEnabled = soundEnabled
        self.hapticsEnabled = hapticsEnabled
        self.detectorMode = detectorMode
        self.screenTimeConfigured = screenTimeConfigured
        self.showsDebugMenu = showsDebugMenu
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
