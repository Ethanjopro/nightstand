import Foundation
import Testing
@testable import NightstandCore

/// The save file must survive the app changing around it: an older file missing fields, a newer
/// file with fields this build doesn't know, one bad entry, or plain corruption must never cost the
/// player their world.
@Suite("Save format")
struct SaveFormatTests {
    func tempStore() -> SharedStore {
        SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("nightstand-save-\(UUID().uuidString)"))
    }

    /// Encodes like `SharedStore` does.
    func json(_ state: GameState) throws -> [String: Any] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(state)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func write(_ object: Any, to store: SharedStore) throws {
        try JSONSerialization.data(withJSONObject: object).write(to: store.stateURL)
    }

    let grownState: GameState = {
        var state = GameState(hasOnboarded: true,
                              progress: WorldProgress(shipsDocked: 7, shipsWaiting: 1, currentStreak: 3, bestStreak: 5,
                                                      nightsKept: 9, perfectNights: 4, lastNight: key(2026, 10, 20)))
        state.recentNights = [NightResult(id: UUID(), key: key(2026, 10, 20), window: oct21, litAt: oct21.start, endedAt: oct21.end,
                                          shipName: "Marigold", totalUsage: 0, peakLamp: .steady, coverage: 1, outcome: .clearNight,
                                          litLate: false, endedEarly: false, shipsArrived: 1, streakAfter: 3, isNewBest: false,
                                          missedNightsBefore: 0, newPieceIDs: ["harbor.pier"])]
        return state
    }()

    @Test func roundTripIsUnchanged() throws {
        let store = tempStore()
        store.update { $0 = grownState }
        #expect(store.load() == grownState)
    }

    @Test func olderFileMissingFieldsKeepsProgress() throws {
        let store = tempStore()
        var file = try json(grownState)
        file.removeValue(forKey: "preferences")
        file.removeValue(forKey: "recentNights")
        file.removeValue(forKey: "unseenMorning")
        try write(file, to: store)

        let loaded = store.load()
        #expect(loaded.progress == grownState.progress)
        #expect(loaded.hasOnboarded)
        #expect(loaded.preferences == Preferences())
        #expect(loaded.recentNights.isEmpty)
    }

    @Test func preferencesFromBeforeReviewsAndRemindersLoad() throws {
        let store = tempStore()
        var state = grownState
        state.preferences = Preferences(soundEnabled: false, showsDebugMenu: true)
        var file = try json(state)
        var prefs = try #require(file["preferences"] as? [String: Any])
        prefs.removeValue(forKey: "lastReviewPromptVersion")
        prefs.removeValue(forKey: "bedtimeReminder")
        file["preferences"] = prefs
        try write(file, to: store)

        let loaded = store.load()
        #expect(loaded.preferences.lastReviewPromptVersion == nil)
        #expect(!loaded.preferences.bedtimeReminder, "reminders stay opt-in")
        #expect(!loaded.preferences.soundEnabled && loaded.preferences.showsDebugMenu, "the other choices survive")

        store.update {
            $0.preferences.lastReviewPromptVersion = "1.0.0"
            $0.preferences.bedtimeReminder = true
        }
        #expect(store.load().preferences.lastReviewPromptVersion == "1.0.0")
        #expect(store.load().preferences.bedtimeReminder)
    }

    @Test func newerFileWithUnknownFieldsAndValuesStillLoads() throws {
        let store = tempStore()
        var file = try json(grownState)
        file["someFutureFeature"] = ["enabled": true]
        var prefs = try #require(file["preferences"] as? [String: Any])
        prefs["detectorMode"] = "aFutureDetector"
        prefs["aFuturePreference"] = 3
        file["preferences"] = prefs
        try write(file, to: store)

        let loaded = store.load()
        #expect(loaded.progress == grownState.progress)
        #expect(loaded.preferences.detectorMode == .automatic)
        #expect(loaded.recentNights == grownState.recentNights)
    }

    @Test func oneUnreadableNightIsDroppedNotEverything() throws {
        let store = tempStore()
        var file = try json(grownState)
        var nights = try #require(file["recentNights"] as? [Any])
        nights.append(["outcome": "aFutureOutcome"])
        file["recentNights"] = nights
        file["activeNight"] = ["broken": true]
        try write(file, to: store)

        let loaded = store.load()
        #expect(loaded.progress == grownState.progress)
        #expect(loaded.recentNights == grownState.recentNights)
        #expect(loaded.activeNight == nil)
    }

    @Test func progressNormalizesBestStreak() throws {
        let store = tempStore()
        var file = try json(grownState)
        var progress = try #require(file["progress"] as? [String: Any])
        progress["bestStreak"] = 1          // lower than currentStreak 3
        progress.removeValue(forKey: "perfectNights")
        file["progress"] = progress
        try write(file, to: store)

        let loaded = store.load().progress
        #expect(loaded.bestStreak == 3)
        #expect(loaded.perfectNights == 0)
        #expect(loaded.shipsDocked == 7)
    }

    @Test func corruptFileIsBackedUpBeforeAnyWrite() throws {
        let store = tempStore()
        let garbage = Data("not a save file {".utf8)
        try garbage.write(to: store.stateURL)

        store.update { $0.hasOnboarded = true }

        let backups = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.unreadable-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: try #require(backups.first)) == garbage)
        #expect(store.load().hasOnboarded)
    }

    @Test func unreadableProgressIsBackedUpRatherThanReset() throws {
        let store = tempStore()
        var file = try json(grownState)
        file["progress"] = "not progress"
        try write(file, to: store)
        let original = try Data(contentsOf: store.stateURL)

        store.update { $0.hasOnboarded = true }

        let backups = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.unreadable-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: try #require(backups.first)) == original)
    }

    @Test func savingIsProtectedToo() throws {
        let store = tempStore()
        try Data("{ broken".utf8).write(to: store.stateURL)
        store.save(grownState)
        let backups = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.unreadable-") }
        #expect(backups.count == 1)
        #expect(store.load() == grownState)
    }
}

extension SaveFormatTests {
    @Test func damagedCounterIsBackedUpNotZeroed() throws {
        let store = tempStore()
        var file = try json(grownState)
        var progress = try #require(file["progress"] as? [String: Any])
        progress["shipsDocked"] = "seven"
        file["progress"] = progress
        try write(file, to: store)
        let original = try Data(contentsOf: store.stateURL)

        store.update { $0.hasOnboarded = true }

        let backups = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.unreadable-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: try #require(backups.first)) == original)
    }
}

extension SaveFormatTests {
    @Test func anActiveNightFromBeforeRehearsalsStillLoads() throws {
        let store = tempStore()
        var state = grownState
        state.activeNight = ActiveNight(key: key(2026, 10, 21), window: oct21, litAt: oct21.start, shipName: "Halcyon")
        var file = try json(state)
        var night = try #require(file["activeNight"] as? [String: Any])
        night.removeValue(forKey: "timeScaleOverride")
        file["activeNight"] = night
        try write(file, to: store)
        let loaded = store.load()
        #expect(loaded.activeNight?.shipName == "Halcyon")
        #expect(loaded.activeNight?.timeScale == 1)
    }

    @Test func aRehearsalRoundTrips() throws {
        let store = tempStore()
        var state = grownState
        state.activeNight = ActiveNight(key: key(2026, 10, 21), window: oct21, litAt: oct21.start, shipName: "Halcyon",
                                        isFastForward: true, timeScaleOverride: 16)
        store.update { $0 = state }
        #expect(store.load().activeNight?.timeScale == 16)
    }
}
