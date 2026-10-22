import Foundation
import WidgetKit
import NightstandCore
import NightstandScenes

/// Sample situations for previews and the in-app debug gallery.
enum SurfaceScenario: String, CaseIterable, Identifiable {
    case firstEvening   // brand-new player, dusk, lamp not lit
    case dusk           // a few ships in, lamp ready to light
    case night          // lamp lit, steady, mid-voyage
    case nightDim       // lamp dimmed (≥5 min use)
    case nightDark      // lamp dark for a while
    case morning        // ship docked, summary unseen
    case townDay        // a grown town, daytime
    var id: String { rawValue }
}

// MARK: - What the surfaces are showing

/// Where the game is at one moment, as far as a widget cares. Worked out from the shared state
/// and the clock, never stored, so a timeline can ask about any time in the future.
enum LighthouseMoment: Equatable {
    /// First launch not finished: the world waits.
    case welcome
    /// The lamp can be lit now.
    case ready(NightWindow)
    /// The lamp can't be lit yet (daytime), or tonight is already kept.
    case resting(opensAt: Date, kept: Bool)
    /// The lamp is lit and the night is under way.
    case night(Night)
    /// Wake-up has come: the ship is in, or waiting offshore.
    case morning(Morning)

    struct Night: Equatable {
        var night: ActiveNight
        var lamp: LampLevel
        var voyageEnd: Date
    }

    struct Morning: Equatable {
        var shipName: String
        var outcome: NightOutcome
        var litAt: Date
        var window: NightWindow
        /// When the ship reaches port (later than wake-up after a dim night).
        var arrival: Date
    }
}

/// One moment of the game for widgets. Built from the shared `GameState`.
struct LighthouseEntry: TimelineEntry {
    var date: Date
    var state: GameState
    /// Phone use so far tonight, when the lamp is lit. Lets a widget draw the lamp as the monitor saw it.
    var ledger: UsageLedger?

    init(state: GameState, date: Date) {
        self.date = date
        self.state = state
        self.ledger = nil
    }

    init(state: GameState, date: Date, ledger: UsageLedger?) {
        self.date = date
        self.state = state
        self.ledger = ledger
    }

    var calendar: Calendar { .current }

    // MARK: Moment

    var moment: LighthouseMoment {
        if !state.hasOnboarded { return .welcome }

        // Could the lamp be lit now? Asked as if any finished night were already settled, so a player
        // who only ever uses the widget still gets the bedtime button back that evening, even though
        // the app (which resolves the night and shows "While you slept") hasn't run. The intent
        // resolves the old night first, then lights the lamp.
        var settled = state
        if let night = state.activeNight, date >= night.window.end { settled.activeNight = nil }
        let availability = NightEngine(calendar: calendar, clock: FixedClock(date)).availability(in: settled)
        if case .ready(let window) = availability {
            // A finished but unresolved night must not make its *own* window look lightable again
            // (a schedule edited mid-night, or a DST shift, can leave the two a few minutes apart).
            let isNewerNight = state.activeNight.map { NightKey(window: window, calendar: calendar) > $0.key } ?? true
            if isNewerNight { return .ready(window) }
        }

        if let night = state.activeNight {
            let peak = ledger?.peakLevel ?? .steady
            let arrival = Voyage.arrival(window: night.window, lamp: peak, timeScale: night.isFastForward ? GameConstants.fastForwardScale : 1)
            if date < night.window.end {
                return .night(.init(night: night, lamp: ledger?.level(at: date) ?? .steady, voyageEnd: arrival))
            }
            // Wake-up has passed but the app hasn't resolved the night yet (it is asleep, or
            // closed). The widget can still tell the story from the same ledger.
            return .morning(.init(shipName: night.shipName, outcome: Self.outcome(for: peak), litAt: night.litAt,
                                  window: night.window, arrival: arrival))
        }

        // The morning's story stays until the lamp can be lit again, or the player has seen it in the app.
        if let result = state.unseenMorning {
            return .morning(.init(shipName: result.shipName, outcome: result.outcome, litAt: result.litAt,
                                  window: result.window, arrival: Voyage.arrival(window: result.window, lamp: result.peakLamp, timeScale: result.isFastForward ? GameConstants.fastForwardScale : 1)))
        }

        switch availability {
        case .ready(let window): return .ready(window)
        case .tooEarly(let opensAt, _): return .resting(opensAt: opensAt, kept: false)
        case .alreadyKept(let next): return .resting(opensAt: next.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime), kept: true)
        case .alreadyLit: return .welcome   // unreachable: activeNight was nil above
        }
    }

    /// The outcome an unresolved night is heading for, from the worst the lamp has been.
    private static func outcome(for peak: LampLevel) -> NightOutcome {
        switch peak {
        case .steady: .clearNight
        case .flicker: .briefGlance
        case .dim: .lateArrival
        case .dark: .waitedOffshore
        }
    }

    // MARK: Derived

    var world: WorldSnapshot { state.worldSnapshot }

    var isMorning: Bool {
        if case .morning = moment { return true }
        return false
    }

    /// Nights in a row as they should read right now (already 0 if a night was skipped).
    var streak: Int {
        Progression.displayedStreak(state.progress, schedule: state.schedule, now: date, calendar: calendar)
    }

    var bestStreak: Int { state.progress.bestStreak }

    /// The sky over the world at this time, relative to the player's own schedule.
    var sky: SkyTime {
        SkyTime.at(date, window: state.schedule.upcomingWindow(after: date, calendar: calendar))
    }

    /// What tapping the widget (outside any button) opens.
    var link: URL {
        switch moment {
        case .welcome: DeepLink.world
        case .ready: DeepLink.light
        case .resting: DeepLink.world
        case .night: DeepLink.night
        case .morning: DeepLink.morning
        }
    }
}

// MARK: - Words

/// The short lines widgets say. Gentle by construction: a late ship is "nearly in", an offshore one
/// "waits", and no line ever mentions a loss.
extension LighthouseEntry {

    /// "3 nights in a row", "A new run begins", or "Your first night". Never a zero.
    var streakTitle: String {
        if streak >= 1 { return "\(streak) \(streak == 1 ? "night" : "nights") in a row" }
        return state.progress.nightsKept > 0 ? "A new run begins" : "Your first night"
    }

    /// "3 nights": the same, shorter, and nothing at all when there is no run.
    var streakShort: String? {
        streak >= 1 ? "\(streak) \(streak == 1 ? "night" : "nights")" : nil
    }

    /// "Best 7", shown once a run has been long enough to have a best.
    var bestLine: String? {
        bestStreak >= 2 ? "Best \(bestStreak)" : nil
    }

    var shipsInPort: String {
        let n = world.shipsDocked
        return n == 0 ? "No ships yet" : "\(n) \(n == 1 ? "ship" : "ships") in port"
    }

    /// The one line under the picture when the lamp isn't burning.
    var restingLine: String? {
        switch moment {
        case .resting(let opensAt, let kept):
            return kept ? "Rests until dusk" : "Ready at \(opensAt.formatted(date: .omitted, time: .shortened))"
        case .welcome:
            return "Set up your lamp"
        case .morning(let m):
            return Self.arrivalLine(m, at: date)
        default:
            return nil
        }
    }

    /// What VoiceOver says for the whole widget, or nil where there is a button to reach instead.
    var spokenSummary: String? {
        switch moment {
        case .night(let night):
            return "The lamp is lit. \(night.night.shipName) is sailing for port. \(streakTitle)."
        case .morning(let morning):
            return "\(Self.arrivalLine(morning, at: date)). \(streakTitle)."
        case .resting:
            return [restingLine, streakTitle].compactMap { $0 }.joined(separator: ". ") + "."
        case .welcome:
            return "Nightstand. Set up your lamp."
        case .ready:
            return nil
        }
    }

    static func arrivalLine(_ morning: LighthouseMoment.Morning, at date: Date) -> String {
        guard morning.outcome.shipDocked else { return "\(morning.shipName) waits offshore" }
        return date >= morning.arrival ? "\(morning.shipName) reached port" : "\(morning.shipName) is nearly in"
    }
}

// MARK: - Timeline

/// When a widget should look different. Entries are free (only timeline *reloads* count against the
/// daily budget), so the whole stretch to the next morning is laid out in one go and the system
/// walks through it. The app reloads timelines whenever the game changes (lighting, a usage event, morning).
enum LighthouseTimeline {

    /// How often a lit night gets a fresh entry. The ship and clock move by themselves between
    /// entries; this is the safety net that re-reads the lamp and re-draws from a fresh clock.
    static let overnightStep: TimeInterval = 30 * 60

    static func entries(state: GameState, ledger: UsageLedger?, now: Date, calendar: Calendar = .current) -> [LighthouseEntry] {
        let window = state.activeNight?.window ?? state.schedule.upcomingWindow(after: now, calendar: calendar)
        var dates: Set<Date> = [now]
        func add(_ date: Date) { if date > now { dates.insert(date) } }

        add(window.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime))   // the lamp can be lit
        add(window.start.addingTimeInterval(-2 * 3600))                                   // the sky turns to dusk
        add(window.start)                                                                 // bedtime
        add(window.end.addingTimeInterval(-45 * 60))                                      // the sky begins to warm
        add(window.end)                                                                   // wake-up
        add(window.end.addingTimeInterval(45 * 60))                                       // the morning settles

        // Until the app settles a finished night, the widget still needs to know when the *next* evening opens.
        if state.activeNight != nil || state.unseenMorning != nil {
            let next = state.schedule.upcomingWindow(after: window.end.addingTimeInterval(3600), calendar: calendar)
            add(next.start.addingTimeInterval(-GameConstants.lightingOpensBeforeBedtime))
            add(next.start.addingTimeInterval(-2 * 3600))
            add(next.start)
        }

        if let night = state.activeNight {
            // Overnight: a steady beat, on the half hour so nothing drifts.
            var t = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / overnightStep).rounded(.up) * overnightStep)
            while t < window.end {
                add(t)
                t = t.addingTimeInterval(overnightStep)
            }
            add(Voyage.arrival(window: night.window, lamp: ledger?.peakLevel ?? .steady, timeScale: night.isFastForward ? GameConstants.fastForwardScale : 1))   // a late ship docks
            // Spells that end by themselves: a flicker steadies, a dark lamp is relit.
            if let ledger {
                if let flickered = ledger.firstTime(reaching: GameConstants.flickerAfter) {
                    add(flickered.addingTimeInterval(GameConstants.flickerSpell))
                }
                if let darkened = ledger.firstTime(reaching: GameConstants.darkAfter) {
                    add(darkened.addingTimeInterval(GameConstants.darkSpell))
                }
            }
        }

        return dates.sorted().map { LighthouseEntry(state: state, date: $0, ledger: ledger) }
    }

    /// When to ask again. `.atEnd` normally; if every entry is already in the past (an unresolved
    /// night long after wake-up), a short wait, so the system doesn't loop on an empty timeline.
    static func policy(for entries: [LighthouseEntry], now: Date) -> TimelineReloadPolicy {
        guard let last = entries.last?.date, last > now.addingTimeInterval(60) else {
            return .after(now.addingTimeInterval(30 * 60))
        }
        return .atEnd
    }
}

// MARK: - Samples

extension LighthouseEntry {

    /// A realistic entry for each situation, for previews, the widget gallery and the debug gallery.
    /// Each builds its own sleep schedule around `now`, so the moment really is what the name says.
    static func sample(_ scenario: SurfaceScenario, now: Date = .now) -> LighthouseEntry {
        let calendar = Calendar.current

        /// A schedule whose bedtime is `minutes` from now (negative: that long ago), eight hours long unless told otherwise.
        func schedule(bedtimeIn minutes: Int, hours: Int = 8) -> SleepSchedule {
            let bed = now.addingTimeInterval(Double(minutes) * 60)
            let c = calendar.dateComponents([.hour, .minute], from: bed)
            let minutes = (c.hour ?? 22) * 60 + (c.minute ?? 0)
            let start = ClockTime(minutesSinceMidnight: ((minutes + 2) / 5) * 5)   // tidy to five minutes
            return SleepSchedule(bedtime: start, wake: ClockTime(minutesSinceMidnight: start.minutesSinceMidnight + hours * 60))
        }

        /// The night before `window`, so a streak counts as unbroken.
        func previousNight(of window: NightWindow) -> NightKey {
            NightKey(window: NightWindow(start: window.start.addingTimeInterval(-86_400), end: window.end.addingTimeInterval(-86_400)),
                     calendar: calendar)
        }

        func progress(ships: Int, streak: Int, best: Int, before window: NightWindow) -> WorldProgress {
            WorldProgress(shipsDocked: ships, currentStreak: streak, bestStreak: best, nightsKept: max(ships, streak),
                          perfectNights: max(0, ships - 2), lastNight: previousNight(of: window))
        }

        /// An active night that began three hours ago and ends in five.
        func midNight(ships: Int, streak: Int, best: Int, usage: [UsageSample] = []) -> LighthouseEntry {
            let sched = schedule(bedtimeIn: -180)
            let window = NightWindow(start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(5 * 3600))
            let night = ActiveNight(key: NightKey(window: window, calendar: calendar), window: window,
                                    litAt: window.start.addingTimeInterval(8 * 60), shipName: ShipNames.name(forShip: ships))
            var state = GameState(schedule: sched, hasOnboarded: true,
                                  progress: progress(ships: ships, streak: streak, best: best, before: window), activeNight: night)
            state.progress.lastNight = previousNight(of: window)
            return LighthouseEntry(state: state, date: now, ledger: usage.isEmpty ? nil : UsageLedger(nightID: night.id, samples: usage))
        }

        switch scenario {
        case .firstEvening:
            let sched = schedule(bedtimeIn: 90)
            return LighthouseEntry(state: GameState(schedule: sched, hasOnboarded: true), date: now)

        case .dusk:
            let sched = schedule(bedtimeIn: 75)
            let window = sched.upcomingWindow(after: now, calendar: calendar)
            let state = GameState(schedule: sched, hasOnboarded: true,
                                  progress: progress(ships: 4, streak: 3, best: 5, before: window))
            return LighthouseEntry(state: state, date: now)

        case .night:
            return midNight(ships: 6, streak: 4, best: 5)

        case .nightDim:
            // Six minutes of use, a little while ago: the lamp burns low and the ship will be late.
            return midNight(ships: 6, streak: 4, best: 5,
                            usage: [UsageSample(at: now.addingTimeInterval(-40 * 60), cumulative: 6 * 60, source: .simulated)])

        case .nightDark:
            // Sixteen minutes of use, ten minutes ago: dark until the keeper relights it.
            return midNight(ships: 6, streak: 4, best: 5,
                            usage: [UsageSample(at: now.addingTimeInterval(-10 * 60), cumulative: 16 * 60, source: .simulated)])

        case .morning:
            let sched = schedule(bedtimeIn: -(8 * 60 + 30))   // woke half an hour ago
            let window = NightWindow(start: now.addingTimeInterval(-8.5 * 3600), end: now.addingTimeInterval(-30 * 60))
            let key = NightKey(window: window, calendar: calendar)
            let ships = 6
            let result = NightResult(
                id: UUID(), key: key, window: window, litAt: window.start.addingTimeInterval(6 * 60), endedAt: window.end,
                shipName: ShipNames.name(forShip: ships), totalUsage: 0, peakLamp: .steady, coverage: 1, outcome: .clearNight,
                litLate: false, endedEarly: false, shipsArrived: 1, streakAfter: 5, isNewBest: true,
                missedNightsBefore: 0, newPieceIDs: [LighthouseWorld.catalog[ships].id])
            var state = GameState(schedule: sched, hasOnboarded: true,
                                  progress: WorldProgress(shipsDocked: ships + 1, currentStreak: 5, bestStreak: 5, nightsKept: ships + 1,
                                                          perfectNights: ships, lastNight: key),
                                  unseenMorning: result)
            state.recentNights = [result]
            return LighthouseEntry(state: state, date: now)

        case .townDay:
            // Twenty ships in: a town on the cliff. Midday, with the evening still hours off.
            let sched = schedule(bedtimeIn: 7 * 60)
            let window = sched.upcomingWindow(after: now, calendar: calendar)
            let state = GameState(schedule: sched, hasOnboarded: true,
                                  progress: progress(ships: 20, streak: 12, best: 12, before: window))
            return LighthouseEntry(state: state, date: now)
        }
    }
}

// MARK: - Live Activity samples

/// Live Activity sample attributes/state for previews and the gallery (night scenarios only).
enum ActivitySamples {
    static func make(_ scenario: SurfaceScenario, now: Date = .now) -> (NightActivityAttributes, NightActivityAttributes.ContentState)? {
        let window = NightWindow(start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(5 * 3600))
        let night = ActiveNight(key: NightKey(year: 2026, month: 10, day: 21), window: window, litAt: window.start, shipName: "Marigold")
        let lamp: LampLevel
        switch scenario {
        case .nightDim: lamp = .dim
        case .nightDark: lamp = .dark
        case .night: lamp = .steady
        default: return nil
        }
        // A dark lamp is relit forty-five minutes after it went out.
        let darkUntil: Date? = lamp == .dark ? now.addingTimeInterval(35 * 60) : nil
        return (NightActivityAttributes(night: night, world: .lighthouse(ships: 6)),
                .init(lamp: lamp, voyageEnd: Voyage.arrival(window: window, lamp: lamp), darkUntil: darkUntil))
    }
}
