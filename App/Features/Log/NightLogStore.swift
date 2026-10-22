import Foundation
import SwiftData
import NightstandCore

/// Persistence for the keeper's log. Game rules never read it (D-05): it is append-only history for
/// browsing, and the game works the same if it is empty.
@MainActor
enum NightLogStore {

    /// The log's container. It never throws: a problem with the on-disk store must not stop the app
    /// launching, so the worst case is a log that lasts one session.
    static func makeContainer() -> ModelContainer {
        let schema = Schema([NightLogEntry.self])
        do {
            // `groupContainer: .none` keeps the store in the app's own Application Support. SwiftData
            // would otherwise move it into the App Group, which only exists to share game state with
            // the widgets and the monitor extension; the log is app-only.
            let configuration = ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            // An in-memory store has nothing to fail on.
            return try! ModelContainer(for: schema, configurations: memory)
        }
    }

    /// Writes a resolved night into the log unless it is already there (a night can resolve twice if a
    /// widget intent and the app both catch up on it).
    static func record(_ result: NightResult, in context: ModelContext, world: any World = Worlds.lighthouse) {
        let id = result.id
        var existing = FetchDescriptor<NightLogEntry>(predicate: #Predicate { $0.id == id })
        existing.fetchLimit = 1
        if let count = try? context.fetchCount(existing), count > 0 { return }

        context.insert(NightLogEntry(result: result, story: MorningStoryWriter.story(for: result, world: world)))
        try? context.save()
    }

    /// First launch of the log on a device that already has history in the shared state: fill the book
    /// from the recent nights (newest first in `GameState`) so it doesn't open empty.
    static func backfillIfEmpty(from recent: [NightResult], in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<NightLogEntry>())) ?? 0
        guard count == 0 else { return }
        for result in recent.reversed() { record(result, in: context) }
    }

    static func deleteAll(in context: ModelContext) {
        try? context.delete(model: NightLogEntry.self)
        try? context.save()
    }
}
