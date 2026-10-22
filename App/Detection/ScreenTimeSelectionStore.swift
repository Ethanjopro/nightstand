import FamilyControls
import Foundation

/// Remembers which apps, categories and websites count, in a JSON file in the App Group.
///
/// A file rather than UserDefaults: it sits beside `state.json`, so "Reset all state" in the debug
/// menu forgets it too, and the tokens (opaque, per-device, `Codable`) never need a second store.
/// The monitor extension doesn't read it: the events are built here, in the app, from the tokens.
struct ScreenTimeSelectionStore {
    private let url: URL

    init(directory: URL) {
        url = directory.appendingPathComponent("screentime-selection.json")
    }

    func load() -> FamilyActivitySelection? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
    }

    func save(_ selection: FamilyActivitySelection) throws {
        // Atomic, so the file is never half-written if the app is suspended mid-save.
        try JSONEncoder().encode(selection).write(to: url, options: .atomic)
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}

extension FamilyActivitySelection {
    /// A selection that names nothing would monitor nothing, so it doesn't count as "chosen".
    var namesAnything: Bool {
        !applicationTokens.isEmpty || !categoryTokens.isEmpty || !webDomainTokens.isEmpty
    }
}
