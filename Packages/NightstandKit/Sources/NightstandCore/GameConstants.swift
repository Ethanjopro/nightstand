import Foundation

/// Every tunable number in the game. Change behaviour here, not in the rules.
public enum GameConstants {

    // MARK: Phone use (total use inside the bedtime-to-wake window)

    /// A quick glance is fine: the lamp flickers but the ship stays on time.
    public static let flickerAfter: TimeInterval = 1 * 60
    /// The lamp burns low and the ship comes in late.
    public static let dimAfter: TimeInterval = 5 * 60
    /// The lamp goes dark for a while and the ship waits offshore for the next good night.
    public static let darkAfter: TimeInterval = 15 * 60

    /// How long a flicker shows on the lamp before it steadies again.
    public static let flickerSpell: TimeInterval = 10 * 60
    /// How long the lamp stays dark before the keeper relights it (it comes back dim).
    public static let darkSpell: TimeInterval = 45 * 60

    // MARK: Lighting and ending the night

    /// The lamp can be lit this long before bedtime.
    public static let lightingOpensBeforeBedtime: TimeInterval = 4 * 3600
    /// Lighting this late after bedtime still counts as on time.
    public static let lateLightingGrace: TimeInterval = 45 * 60
    /// Ending the night this close to wake-up still counts as a full night.
    public static let wakeGrace: TimeInterval = 30 * 60

    /// Share of the window the lamp must cover for the ship to arrive on time.
    public static let onTimeCoverage: Double = 0.9
    /// Below this share the ship cannot make port and waits offshore.
    public static let lateCoverage: Double = 0.75

    // MARK: Ship timing (visual)

    /// When the ship is late, it reaches port this long after wake-up.
    public static let lateArrivalDelay: TimeInterval = 75 * 60
    /// When the ship waits offshore, its voyage is stretched this far past wake-up.
    public static let offshoreDelay: TimeInterval = 4 * 3600

    // MARK: Schedule

    public static let defaultBedtime = ClockTime(hour: 22, minute: 30)
    public static let defaultWake = ClockTime(hour: 6, minute: 30)
    public static let minimumWindow: TimeInterval = 4 * 3600
    public static let maximumWindow: TimeInterval = 13 * 3600

    // MARK: Live Activity

    /// iOS ends a Live Activity after about eight hours.
    public static let liveActivityLifetime: TimeInterval = 8 * 3600
    /// After iOS ends it, the activity can stay on the Lock Screen up to four more hours.
    public static let liveActivityLinger: TimeInterval = 4 * 3600
    /// The app brings a missing Live Activity back when it runs during the night, unless wake-up is
    /// this close.
    public static let liveActivityRestartMargin: TimeInterval = 5 * 60

    // MARK: Bedtime reminder

    /// The opt-in reminder comes this long before bedtime (or, for a long window, when lighting
    /// would let StandBy carry the lamp to wake-up, but never after bedtime).
    public static let bedtimeReminderLead: TimeInterval = 15 * 60
    /// Reminders are planned this many evenings ahead and re-planned whenever the app runs, so
    /// they stop on their own if the app isn't opened for a week.
    public static let reminderHorizon = 7

    // MARK: App Store

    /// A rating is asked for on the happy morning the harbour reaches one of these sizes, at most
    /// once per app version (`ReviewMoment`).
    public static let reviewMilestones: Set<Int> = [3, 10, 30]

    // MARK: Debug

    /// Fast-forward nights: one real minute plays one hour of the night.
    public static let fastForwardScale: Double = 60
    /// A rehearsal night plays the whole window in this much real time: long enough for Screen Time
    /// (15-minute minimum) and for watching the voyage in StandBy, short enough for one sitting.
    public static let rehearsalLength: TimeInterval = 30 * 60

    // MARK: Storage

    /// Nights kept in the shared state's recent history (the full log lives in SwiftData).
    public static let recentHistoryLimit = 60
}
