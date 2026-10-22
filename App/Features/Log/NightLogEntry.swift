import Foundation
import SwiftData
import NightstandCore

/// One page of the keeper's log: a resolved night, frozen at the moment it was written.
///
/// It mirrors `NightResult` plus the morning story's text. The story is stored as written rather than
/// recomputed when opened, so a page never changes after the fact (and later edits to the story tables
/// can't rewrite someone's history). Raw values stand in for enums so the store stays easy to migrate.
@Model
final class NightLogEntry {
    @Attribute(.unique) var id: UUID
    /// "2026-10-21": the calendar date of the evening (`NightKey.description`).
    var nightKey: String
    var litAt: Date
    var endedAt: Date
    var windowStart: Date
    var windowEnd: Date
    var shipName: String
    /// `NightOutcome.rawValue`
    var outcomeRaw: String
    /// `LampLevel.rawValue`
    var peakLampRaw: Int
    /// Seconds of phone use inside the window.
    var totalUsage: Double
    /// Share of the window the lamp covered, 0…1.
    var coverage: Double
    var shipsArrived: Int
    var streakAfter: Int
    var newPieceIDs: [String]
    /// The three lines of "While you slept": the lamp, the ship, the run.
    var storyLines: [String]
    /// "New in the harbor: a boathouse.", when something was built.
    var unlockLine: String?
    /// The keeper's note: two or three sentences.
    var logText: String
    var isFastForward: Bool

    init(result: NightResult, story: MorningStory) {
        id = result.id
        nightKey = result.key.description
        litAt = result.litAt
        endedAt = result.endedAt
        windowStart = result.window.start
        windowEnd = result.window.end
        shipName = result.shipName
        outcomeRaw = result.outcome.rawValue
        peakLampRaw = result.peakLamp.rawValue
        totalUsage = result.totalUsage
        coverage = result.coverage
        shipsArrived = result.shipsArrived
        streakAfter = result.streakAfter
        newPieceIDs = result.newPieceIDs
        storyLines = story.lines
        unlockLine = story.unlock
        logText = story.log
        isFastForward = result.isFastForward
    }

    var outcome: NightOutcome { NightOutcome(rawValue: outcomeRaw) ?? .lateArrival }
    var peakLamp: LampLevel { LampLevel(rawValue: peakLampRaw) ?? .steady }

    /// How the lamp looked at the end of the night, for the outcome glyph: a clear night is a steady
    /// lamp, a glance a flicker, a late arrival a dim lamp, and a ship left waiting a dark one.
    var glyphLevel: LampLevel {
        switch outcome {
        case .clearNight: .steady
        case .briefGlance: .flicker
        case .lateArrival: .dim
        case .waitedOffshore: .dark
        }
    }

    /// The ship's line, which doubles as the one-line summary in the list.
    var summaryLine: String { storyLines.count > 1 ? storyLines[1] : (storyLines.first ?? "") }
}
