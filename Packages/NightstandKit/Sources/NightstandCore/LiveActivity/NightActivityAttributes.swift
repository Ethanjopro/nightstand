import Foundation

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// The night scene in StandBy. The app isn't running overnight, so everything that moves is
/// driven by dates in these attributes (timer-based views), not by updates:
///  - the clock: `Text(.currentDate, format:)` (iOS 18),
///  - the ship: timer `ProgressView` masks spanning `litAt...voyageEnd`,
///  - "Lamp lit 3h 12m": a timer text from `litAt`.
/// Updates (lamp level, delayed arrival) only arrive when the app — or possibly the monitor
/// extension, on device — gets a chance to run.
public struct NightActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var lamp: LampLevel
        /// When the ship reaches port. Equals wake-up unless the lamp dimmed (late) or went dark (offshore).
        public var voyageEnd: Date
        /// If the lamp is dark, when the keeper relights it.
        public var darkUntil: Date?

        public init(lamp: LampLevel, voyageEnd: Date, darkUntil: Date? = nil) {
            self.lamp = lamp
            self.voyageEnd = voyageEnd
            self.darkUntil = darkUntil
        }
    }

    public var nightID: UUID
    public var litAt: Date
    public var window: NightWindow
    public var shipName: String
    public var world: WorldSnapshot
    public var isFastForward: Bool

    public init(nightID: UUID, litAt: Date, window: NightWindow, shipName: String, world: WorldSnapshot, isFastForward: Bool) {
        self.nightID = nightID
        self.litAt = litAt
        self.window = window
        self.shipName = shipName
        self.world = world
        self.isFastForward = isFastForward
    }

    public init(night: ActiveNight, world: WorldSnapshot) {
        self.init(nightID: night.id, litAt: night.litAt, window: night.window, shipName: night.shipName,
                  world: world, isFastForward: night.isFastForward)
    }
}
#endif
