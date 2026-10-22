import SwiftUI
import NightstandCore

/// How a scene may move.
public enum SceneRendering: Sendable, Hashable {
    /// In the app: free to animate (TimelineView). Positions come from `at` / the current time.
    case animated
    /// Widgets and Live Activities: a still painting. Motion only from timer-driven views
    /// (`timerReveal`, `TimerGlide`, `TimerSteps`, `Text(.currentDate, format:)`).
    case still
    /// SceneRenderer / ImageRenderer snapshots: no timers at all; everything placed from `at`.
    case snapshot
}

/// What the clock text should show.
public enum SceneClock: Sendable, Hashable {
    /// The real current time, self-updating in widgets and Live Activities (iOS 18).
    case live
    /// A fixed time (fast-forward nights, snapshots).
    case fixed(Date)
    /// No clock.
    case hidden
}

/// The small line under the clock.
public enum SceneCaption: Sendable, Hashable {
    /// "Lamp lit 3h 12m", counting up from the date.
    case litSince(Date)
    case text(String)
}

/// Everything needed to paint the night. Same model drives the Live Activity, widgets,
/// the in-app night mode and the debug gallery.
public struct NightSceneConfiguration: Sendable, Hashable {
    public var world: WorldSnapshot
    public var lamp: LampLevel
    /// Ship leaves the horizon at `lowerBound` and reaches port at `upperBound`.
    public var voyage: ClosedRange<Date>?
    /// Wake-up: the sky starts to warm a little before.
    public var wake: Date?
    /// The moment to paint for `.animated`/`.snapshot` (fast-forward, renders). nil = now.
    public var at: Date?
    public var clock: SceneClock
    public var caption: SceneCaption?
    public var rendering: SceneRendering
    /// Tonight's ship. When set, a "Lamp lit …" caption gives way to "The Marigold reached port"
    /// once the voyage ends, so the first glance at wake-up carries the good news.
    public var shipName: String?

    public init(world: WorldSnapshot, lamp: LampLevel = .steady, voyage: ClosedRange<Date>? = nil, wake: Date? = nil,
                at: Date? = nil, clock: SceneClock = .live, caption: SceneCaption? = nil, rendering: SceneRendering = .still,
                shipName: String? = nil) {
        self.world = world
        self.lamp = lamp
        self.voyage = voyage
        self.wake = wake
        self.at = at
        self.clock = clock
        self.caption = caption
        self.rendering = rendering
        self.shipName = shipName
    }

    /// "The Marigold reached port" and when it becomes true, for a "Lamp lit" caption with a
    /// named ship and a voyage; nil otherwise.
    var arrivalCaption: (text: String, at: Date)? {
        guard case .litSince = caption, let shipName, let voyage else { return nil }
        return ("The \(shipName) reached port", voyage.upperBound)
    }

    /// Ship progress 0…1 at the configured moment (for animated/snapshot rendering).
    public func shipProgress(now: Date = Date()) -> Double {
        guard let voyage else { return 0 }
        return Voyage.progress(start: voyage.lowerBound, arrival: voyage.upperBound, at: at ?? now)
    }
}

/// The morning after: sunrise over the same lighthouse.
public struct MorningSceneConfiguration: Sendable, Hashable {
    /// The world *after* this morning's arrivals.
    public var world: WorldSnapshot
    public var outcome: NightOutcome
    /// Pieces built this morning (drawn with an entrance when `reveal` passes ~0.8).
    public var newPieceIDs: [String]
    public var shipName: String
    /// Choreography 0…1: 0 pre-dawn · 0.35 sun clears the sea · 0.65 ship docks (or anchors
    /// offshore) · 0.85 keeper stretches · 1 new pieces settled.
    public var reveal: Double
    public var rendering: SceneRendering

    public init(world: WorldSnapshot, outcome: NightOutcome, newPieceIDs: [String] = [], shipName: String = "Marigold",
                reveal: Double = 1, rendering: SceneRendering = .animated) {
        self.world = world
        self.outcome = outcome
        self.newPieceIDs = newPieceIDs
        self.shipName = shipName
        self.reveal = reveal
        self.rendering = rendering
    }
}

/// Time of day for the world diorama (widgets, home screen, world view).
public enum SkyTime: String, Sendable, Hashable, CaseIterable {
    case day, dusk, night, dawn

    /// The sky for a moment relative to the player's schedule.
    public static func at(_ date: Date, window: NightWindow) -> SkyTime {
        if window.contains(date) {
            return date >= window.end.addingTimeInterval(-45 * 60) ? .dawn : .night
        }
        if date < window.start && date >= window.start.addingTimeInterval(-2 * 3600) { return .dusk }
        return .day
    }
}

public struct DioramaConfiguration: Sendable, Hashable {
    public var world: WorldSnapshot
    public var sky: SkyTime
    public var lamp: LampLevel?
    public var rendering: SceneRendering

    public init(world: WorldSnapshot, sky: SkyTime, lamp: LampLevel? = nil, rendering: SceneRendering = .still) {
        self.world = world
        self.sky = sky
        self.lamp = lamp
        self.rendering = rendering
    }
}
