import Foundation

/// Where "now" comes from. Inject a fixed clock in tests; the app uses the system clock.
public protocol GameClock: Sendable {
    var now: Date { get }
}

public struct SystemClock: GameClock {
    public init() {}
    public var now: Date { Date() }
}

public struct FixedClock: GameClock {
    public var now: Date
    public init(_ now: Date) { self.now = now }
}

/// Can the lamp be lit right now?
public enum LightingAvailability: Hashable, Sendable {
    /// Yes, for this window.
    case ready(NightWindow)
    /// Not yet: lighting opens at `opensAt` for `window`.
    case tooEarly(opensAt: Date, window: NightWindow)
    /// The lamp is already burning.
    case alreadyLit(ActiveNight)
    /// Tonight was already kept (e.g. ended early); the lamp rests until the next dusk.
    case alreadyKept(next: NightWindow)
}

public enum NightEngineError: Error, Equatable {
    case notLightable(LightingAvailability)
    case noActiveNight
}

/// The game's state machine: light the lamp, resolve the night, record the morning.
/// Pure value logic over `GameState`; persistence and side effects live in the app.
public struct NightEngine: Sendable {
    public var calendar: Calendar
    public var clock: any GameClock

    public init(calendar: Calendar = .current, clock: any GameClock = SystemClock()) {
        self.calendar = calendar
        self.clock = clock
    }

    public var now: Date { clock.now }

    // MARK: Lighting

    public func availability(in state: GameState) -> LightingAvailability {
        if let night = state.activeNight { return .alreadyLit(night) }
        let now = self.now
        if let window = state.schedule.lightableWindow(at: now, calendar: calendar) {
            let key = NightKey(window: window, calendar: calendar)
            // Kept already if a real night holds this key — even when debug fast-forward nights have
            // since moved `lastNight` ahead (otherwise the same evening could be counted twice).
            let keptForReal = state.recentNights.contains { !$0.isFastForward && $0.key == key }
            let behindRealNight = (state.progress.lastNight.map { key <= $0 } ?? false) && state.lastResult?.isFastForward != true
            if keptForReal || behindRealNight,
               let evening = key.noon(calendar), let following = calendar.date(byAdding: .day, value: 1, to: evening) {
                return .alreadyKept(next: state.schedule.window(forEvening: following, calendar: calendar))
            }
            return .ready(window)
        }
        let window = state.schedule.upcomingWindow(after: now, calendar: calendar)
        return .tooEarly(opensAt: window.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime), window: window)
    }

    /// Lights the lamp for tonight. A fast-forward night (debug) compresses the player's window so that
    /// one real minute plays one hour, starting now, and may be lit at any time of day. A practice
    /// length (a rehearsal) compresses it into that many real seconds instead — long enough for
    /// Screen Time to watch (`GameConstants.rehearsalLength`).
    @discardableResult
    public func lightLamp(_ state: inout GameState, fastForward: Bool = false, practiceLength: TimeInterval? = nil) throws -> ActiveNight {
        let now = self.now
        let night: ActiveNight
        let shipName = ShipNames.name(forShip: state.progress.nextShipIndex)

        if fastForward || practiceLength != nil {
            if let active = state.activeNight { throw NightEngineError.notLightable(.alreadyLit(active)) }
            let nominal = state.schedule.nominalDuration
            let length = practiceLength.map { max(60, min($0, nominal)) } ?? nominal / GameConstants.fastForwardScale
            let window = NightWindow(start: now, end: now.addingTimeInterval(length))
            night = ActiveNight(key: fastForwardKey(state), window: window, litAt: now, shipName: shipName, isFastForward: true,
                                timeScaleOverride: practiceLength == nil ? nil : nominal / length)
        } else {
            switch availability(in: state) {
            case .ready(let window):
                night = ActiveNight(key: NightKey(window: window, calendar: calendar), window: window, litAt: now, shipName: shipName)
            case let other:
                throw NightEngineError.notLightable(other)
            }
        }
        state.activeNight = night
        return night
    }

    /// Fast-forward nights play out on consecutive "days" after the last resolved night,
    /// so several in a row build a streak the way real nights would.
    func fastForwardKey(_ state: GameState) -> NightKey {
        let real = NightKey(window: state.schedule.upcomingWindow(after: now, calendar: calendar), calendar: calendar)
        guard let last = state.progress.lastNight, let noon = last.noon(calendar),
              let next = calendar.date(byAdding: .day, value: 1, to: noon) else { return real }
        let c = calendar.dateComponents([.year, .month, .day], from: next)
        let following = NightKey(year: c.year!, month: c.month!, day: c.day!)
        return max(real, following)
    }

    // MARK: Resolving

    /// Is the active night over (wake-up has passed)?
    public func isDue(_ state: GameState) -> Bool {
        guard let night = state.activeNight else { return false }
        return now >= night.window.end
    }

    /// Resolves the active night if wake-up has passed. Returns the morning's result.
    @discardableResult
    public func resolveIfDue(_ state: inout GameState, ledger: UsageLedger?, stillness: StillnessReport? = nil) -> NightResult? {
        guard let night = state.activeNight, now >= night.window.end else { return nil }
        return resolve(&state, night: night, endedAt: night.window.end, ledger: ledger, stillness: stillness)
    }

    /// Ends the night now (the player put the lamp out) — or, with `at`, at a chosen moment
    /// (debug "jump to morning" passes the window's end).
    @discardableResult
    public func endNight(_ state: inout GameState, ledger: UsageLedger?, at date: Date? = nil, stillness: StillnessReport? = nil) throws -> NightResult {
        guard let night = state.activeNight else { throw NightEngineError.noActiveNight }
        let endedAt = min(max(date ?? now, night.litAt), night.window.end)
        return resolve(&state, night: night, endedAt: endedAt, ledger: ledger, stillness: stillness)
    }

    func resolve(_ state: inout GameState, night: ActiveNight, endedAt: Date, ledger: UsageLedger?, stillness: StillnessReport?) -> NightResult {
        let score = NightScoring.score(window: night.window, litAt: night.litAt, endedAt: endedAt,
                                       ledger: ledger ?? UsageLedger(nightID: night.id),
                                       timeScale: night.timeScale)

        // A real night that follows debug fast-forward nights picks up the row where they left it.
        var progress = state.progress
        if !night.isFastForward, let last = progress.lastNight, night.key <= last, state.lastResult?.isFastForward == true,
           let noon = night.key.noon(calendar), let prev = calendar.date(byAdding: .day, value: -1, to: noon) {
            let c = calendar.dateComponents([.year, .month, .day], from: prev)
            progress.lastNight = NightKey(year: c.year!, month: c.month!, day: c.day!)
        }

        let (updated, delta) = Progression.apply(score.outcome, night: night.key, to: progress, world: state.world, calendar: calendar)

        let result = NightResult(
            id: night.id, key: night.key, window: night.window, litAt: night.litAt, endedAt: endedAt,
            shipName: night.shipName, totalUsage: score.totalUsage, peakLamp: score.peakLamp,
            coverage: score.coverage, outcome: score.outcome, litLate: score.litLate, endedEarly: score.endedEarly,
            shipsArrived: delta.shipsArrived, streakAfter: updated.currentStreak, isNewBest: delta.isNewBest,
            missedNightsBefore: delta.missedNights, newPieceIDs: delta.newPieces.map(\.id),
            stillness: stillness, isFastForward: night.isFastForward, timeScaleOverride: night.timeScaleOverride
        )

        state.progress = delta.ignored ? state.progress : updated
        state.activeNight = nil
        state.unseenMorning = result
        state.recentNights.insert(result, at: 0)
        if state.recentNights.count > GameConstants.recentHistoryLimit {
            state.recentNights.removeLast(state.recentNights.count - GameConstants.recentHistoryLimit)
        }
        return result
    }

    public func markMorningSeen(_ state: inout GameState) {
        state.unseenMorning = nil
    }

    // MARK: Reading the night

    /// The lamp as it should look right now.
    public func lampLevel(for night: ActiveNight, ledger: UsageLedger?) -> LampLevel {
        ledger?.level(at: now) ?? .steady
    }

    // MARK: StandBy

    /// When StandBy would stop showing the night if the lamp were lit at `litAt`: iOS ends a Live
    /// Activity after `GameConstants.liveActivityLifetime`. nil when that comes at or after wake-up
    /// (less the wake grace), i.e. the whole night is covered.
    public static func standByCutoff(litAt: Date, window: NightWindow, timeScale: Double = 1) -> Date? {
        let cutoff = litAt.addingTimeInterval(GameConstants.liveActivityLifetime)
        let needed = window.end.addingTimeInterval(-GameConstants.wakeGrace / max(timeScale, 1))
        return cutoff < needed ? cutoff : nil
    }

    public func standByCutoff(for night: ActiveNight) -> Date? {
        Self.standByCutoff(litAt: night.litAt, window: night.window, timeScale: night.timeScale)
    }

    /// The earliest lighting that StandBy can show all the way to wake-up.
    public static func earliestAllNightLighting(for window: NightWindow) -> Date {
        window.end.addingTimeInterval(-GameConstants.liveActivityLifetime - GameConstants.wakeGrace)
    }

    /// When tonight's ship will reach port given the worst lamp so far.
    public func voyageArrival(for night: ActiveNight, ledger: UsageLedger?) -> Date {
        Voyage.arrival(window: night.window, lamp: ledger?.peakLevel ?? .steady, timeScale: night.timeScale)
    }
}
