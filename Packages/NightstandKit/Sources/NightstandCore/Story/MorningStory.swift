import Foundation

/// The "While you slept" card: three short lines, an optional unlock line, and a short log entry.
public struct MorningStory: Codable, Hashable, Sendable {
    public var title: String
    /// Exactly three short lines: the lamp, the ship, the run.
    public var lines: [String]
    /// "New on the cliff: a blue cottage." when something was built.
    public var unlock: String?
    /// Two or three sentences for the keeper's log.
    public var log: String
    public var outcome: NightOutcome
}

/// Builds the morning story from pre-written tables (no network). Variants are picked
/// deterministically from the night, so the same night always tells the same story.
public enum MorningStoryWriter {

    public static func story(for result: NightResult, world: any World = LighthouseWorld()) -> MorningStory {
        let seed = result.key.seed
        let ship = "the \(result.shipName)"
        let Ship = "The \(result.shipName)"

        // Line 1 — the lamp
        let lamp: String = switch result.outcome {
        case .clearNight: pick(Tables.lampClear, seed)
        case .briefGlance: pick(Tables.lampGlance, seed)
        case .lateArrival:
            result.peakLamp == .dim ? pick(Tables.lampDim, seed)
                : result.litLate ? pick(Tables.lampLitLate, seed)
                : pick(Tables.lampEndedEarly, seed)
        case .waitedOffshore:
            result.peakLamp == .dark ? pick(Tables.lampDark, seed) : pick(Tables.lampShort, seed)
        }

        // Line 2 — the ship
        let others = result.shipsArrived - 1
        let shipLine: String = switch result.outcome {
        case .clearNight, .briefGlance:
            others > 0 ? fill(pick(Tables.shipDockedWithOthers, seed), ship: Ship, n: result.shipsArrived, others: others)
                : fill(pick(Tables.shipDocked, seed), ship: Ship)
        case .lateArrival:
            others > 0 ? fill(pick(Tables.shipLateWithOthers, seed), ship: Ship, n: result.shipsArrived, others: others)
                : fill(pick(Tables.shipLate, seed), ship: Ship)
        case .waitedOffshore:
            fill(pick(Tables.shipOffshore, seed), ship: Ship)
        }

        // Line 3 — the run
        let run: String
        if result.outcome == .waitedOffshore {
            run = pick(Tables.runOffshore, seed)
        } else if result.missedNightsBefore > 0 && result.streakAfter <= 1 {
            run = pick(Tables.runWelcomeBack, seed)
        } else if result.streakAfter <= 1 {
            run = pick(Tables.runFirst, seed)
        } else if result.isNewBest {
            run = fill(pick(Tables.runBest, seed), n: result.streakAfter)
        } else {
            run = fill(pick(Tables.runStreak, seed), n: result.streakAfter)
        }

        // Unlock
        let pieces = result.newPieceIDs.compactMap { id in world.pieces.first { $0.id == id } }
        let unlock: String? = pieces.isEmpty ? nil : {
            let place = place(for: pieces.last!)
            let names = pieces.map(\.name)
            let list = names.count == 1 ? names[0]
                : names.dropLast().joined(separator: ", ") + " and " + names.last!
            return "New \(place): \(list)."
        }()

        // Keeper's log
        var log = [pick(Tables.weather, seed / 3 + 7)]
        switch result.outcome {
        case .clearNight, .briefGlance: log.append(fill(pick(Tables.logDocked, seed / 5 + 1), ship: ship).capitalizedFirst)
        case .lateArrival: log.append(fill(pick(Tables.logLate, seed / 5 + 2), ship: ship).capitalizedFirst)
        case .waitedOffshore: log.append(fill(pick(Tables.logOffshore, seed / 5 + 3), ship: ship).capitalizedFirst)
        }
        if let piece = pieces.last {
            log.append(fill(pick(Tables.logBuilt, seed / 7), piece: piece.name))
        } else if result.streakAfter >= 3 && result.outcome.shipDocked {
            log.append(fill(pick(Tables.logRun, seed / 7), n: result.streakAfter))
        }

        return MorningStory(title: "While you slept", lines: [lamp, shipLine, run], unlock: unlock,
                            log: log.joined(separator: " "), outcome: result.outcome)
    }

    static func place(for piece: WorldPiece) -> String {
        switch piece.kind {
        case .ship: "in the cove"
        case .harbor: "in the harbor"
        case .building, .flourish: piece.stage >= .village ? "on the cliff" : "by the light"
        }
    }

    static func pick(_ options: [String], _ seed: Int) -> String {
        options[((seed % options.count) + options.count) % options.count]
    }

    static func fill(_ template: String, ship: String = "", n: Int = 0, others: Int = 0, piece: String = "") -> String {
        template
            .replacingOccurrences(of: "{ship}", with: ship)
            .replacingOccurrences(of: "{n}", with: spelled(n))
            .replacingOccurrences(of: "{N}", with: spelled(n).capitalizedFirst)
            .replacingOccurrences(of: "{others}", with: spelled(others))
            .replacingOccurrences(of: "{piece}", with: piece)
    }

    /// Small numbers read better as words on a calm morning card.
    static func spelled(_ n: Int) -> String {
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                     "eleven", "twelve"]
        return n >= 0 && n < words.count ? words[n] : "\(n)"
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The pre-written event tables. Short, warm, never scolding.
enum Tables {
    static let lampClear = [
        "The lamp burned all night.",
        "The lamp held steady till morning.",
        "Not a flicker, all night long.",
    ]
    static let lampGlance = [
        "The lamp flickered once, then held.",
        "A quick flicker, then steady as ever.",
        "The lamp wavered, but held.",
    ]
    static let lampDim = [
        "The lamp burned low for a while.",
        "The lamp dimmed, but kept going.",
    ]
    static let lampLitLate = [
        "The lamp was lit a little past bedtime.",
        "The lamp came on after bedtime.",
    ]
    static let lampEndedEarly = [
        "The lamp went out a little early.",
        "The lamp was put out before dawn.",
    ]
    static let lampDark = [
        "The lamp went dark for a while.",
        "The lamp went out for a spell.",
    ]
    static let lampShort = [
        "The lamp kept part of the night.",
        "The lamp burned for a few hours.",
    ]

    static let shipDocked = [
        "{ship} reached port.",
        "{ship} tied up at first light.",
        "{ship} came safely home.",
    ]
    static let shipDockedWithOthers = [
        "{ship} and {others} more reached port.",
        "{N} ships reached port together.",
    ]
    static let shipLate = [
        "{ship} came in late, but safe.",
        "{ship} docked mid-morning.",
    ]
    static let shipLateWithOthers = [
        "{ship} and {others} more came in late.",
        "{N} ships made port, a little late.",
    ]
    static let shipOffshore = [
        "{ship} is waiting offshore.",
        "{ship} anchored to wait for light.",
    ]

    static let runStreak = [
        "{N} nights in a row.",
        "{N} nights in a row now.",
    ]
    static let runBest = [
        "{N} nights in a row. Your best yet.",
        "{N} in a row. A new record.",
    ]
    static let runFirst = [
        "A new run begins.",
        "The first of many.",
    ]
    static let runWelcomeBack = [
        "Welcome back, keeper.",
        "Good to have the light back.",
    ]
    static let runOffshore = [
        "She'll come in with your next good night.",
        "Light the lamp tonight and she'll come home.",
    ]

    static let weather = [
        "Fog rolled in after midnight.",
        "The sea was calm as glass.",
        "A light rain passed over around two.",
        "The stars were out all night.",
        "A soft wind came off the water.",
        "The tide turned a little after three.",
        "Gulls slept on the rocks below.",
    ]
    static let logDocked = [
        "The beam carried {ship} past the point and into the cove at first light.",
        "{ship} followed the light all the way in and tied up as the sky turned gold.",
        "Watchers on the cliff saw {ship} round the rocks just before sunrise.",
    ]
    static let logLate = [
        "With the lamp burning low, {ship} took the long way round and came in after breakfast.",
        "{ship} felt her way in slowly, a little behind the tide.",
    ]
    static let logOffshore = [
        "When the light went out, {ship} dropped anchor beyond the rocks to wait. She is safe, and close.",
        "{ship} waited out the dark at sea. One good night and she'll be in.",
    ]
    static let logBuilt = [
        "By morning, someone had built {piece}.",
        "The crew stayed to help, and now there is {piece}.",
        "There's something new to see: {piece}.",
    ]
    static let logRun = [
        "That's {n} nights in a row the light has held.",
        "{N} nights running now. The harbor has noticed.",
    ]
}
