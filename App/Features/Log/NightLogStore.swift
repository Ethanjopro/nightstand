import Foundation
import SwiftData
import NightstandCore

/// Persistence for the keeper's log. Game rules never read it (D-05): it is append-only history for
/// browsing, and the game works the same if it is empty.
@MainActor
enum NightLogStore {

    /// The log's container. It never throws: a problem with the on-disk store must not stop the app
    /// launching, so the worst case is a log that lasts one session. That is also why the schema is
    /// versioned: a model change ships as a new schema plus a migration stage, never as a store
    /// SwiftData can't open. `storeURL` is for tests.
    static func makeContainer(storeURL: URL? = nil) -> ModelContainer {
        let schema = Schema(versionedSchema: NightLogSchemaV1.self)
        do {
            // `groupContainer: .none` keeps the store in the app's own Application Support. SwiftData
            // would otherwise move it into the App Group, which only exists to share game state with
            // the widgets and the monitor extension; the log is app-only.
            let configuration = storeURL.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
                ?? ModelConfiguration(schema: schema, groupContainer: .none, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, migrationPlan: NightLogMigrationPlan.self, configurations: configuration)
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

// MARK: - Schema versions
//
// V1 is the log as Stage 1 shipped it (and as stores from before versioning already hold it).
// To change `NightLogEntry`: copy today's class into `NightLogSchemaV1` as a nested type so V1 stays
// frozen, add `NightLogSchemaV2` with the new model, and add a V1 → V2 stage below. The hosted test
// `NightLogStorageTests` opens a store from before versioning; keep it passing.

enum NightLogSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [NightLogEntry.self] }
}

enum NightLogMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [NightLogSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
