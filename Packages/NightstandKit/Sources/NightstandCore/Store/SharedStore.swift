import Foundation

/// Shared state in the App Group container, readable by the app, the widget extension and the
/// DeviceActivityMonitor extension. Two kinds of files:
///  - `state.json`: the `GameState`, written by the app (and the light-the-lamp intent).
///  - `ledger-<night>.json`: usage readings, appended by detectors (possibly from the monitor
///    extension) so they never race the app's state writes.
/// Writes are coordinated with `NSFileCoordinator` and announced with a Darwin notification.
public final class SharedStore: @unchecked Sendable {
    /// The App Group every target shares. Read from the `NightstandAppGroup` Info.plist key, which
    /// the build fills in from `BUNDLE_ID_PREFIX` (Config/Signing.xcconfig), so changing the prefix
    /// changes the group everywhere. The constant is the fallback (tests, tools without a plist).
    public static let appGroupID: String = {
        if let group = Bundle.main.object(forInfoDictionaryKey: "NightstandAppGroup") as? String,
           group.hasPrefix("group."), !group.contains("$(") {
            return group
        }
        return "group.com.ethanjones.nightstand"
    }()
    /// Posted (Darwin, cross-process) whenever state or a ledger changes.
    public static let didChangeNotification = "com.ethanjones.nightstand.store-changed"

    public static let shared = SharedStore()

    public let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    /// - Parameter directory: override for tests; defaults to the App Group container
    ///   (falling back to Application Support if the group is unavailable).
    public init(directory: URL? = nil) {
        let fm = FileManager.default
        let dir = directory
            ?? fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?.appendingPathComponent("Nightstand", isDirectory: true)
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Nightstand", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.directory = dir
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
    }

    var stateURL: URL { directory.appendingPathComponent("state.json") }
    func ledgerURL(_ nightID: UUID) -> URL { directory.appendingPathComponent("ledger-\(nightID.uuidString).json") }

    // MARK: Game state

    public func load() -> GameState {
        read(GameState.self, at: stateURL) ?? .initial
    }

    /// Replaces the saved state. Goes through `transact`, so an unreadable file is backed up first.
    public func save(_ state: GameState) {
        _ = try? transact { $0 = state }
    }

    /// Coordinated read-modify-write of the game state. Returns the state as saved.
    @discardableResult
    public func update(_ body: (inout GameState) -> Void) -> GameState {
        // The closure can't throw, so the transaction can't either.
        (try? transact { state -> GameState in body(&state); return state }) ?? load()
    }

    /// Coordinated read-modify-write that may fail. If `body` throws, nothing is written.
    public func transact<T>(_ body: (inout GameState) throws -> T) throws -> T {
        var outcome: Result<T, Error>?
        coordinate(writingAt: stateURL) { url in
            var state = self.readStateForWriting(at: url)
            outcome = Result { try body(&state) }
            if case .success = outcome { self.write(state, to: url, coordinated: false) }
        }
        guard let outcome else { throw CocoaError(.fileWriteUnknown) }
        if case .success = outcome { notify() }
        return try outcome.get()
    }

    /// The state to modify. A file that exists but can't be read is copied aside before the
    /// caller's write replaces it, so a player's world is never silently overwritten.
    private func readStateForWriting(at url: URL) -> GameState {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return .initial }
        if let state = try? decoder.decode(GameState.self, from: data) { return state }
        let stamp = Self.backupStamp.string(from: Date())
        let backup = directory.appendingPathComponent("state.unreadable-\(stamp)-\(UUID().uuidString.prefix(4)).json")
        try? data.write(to: backup, options: .atomic)
        MonitorLog.append("store", "state.json was unreadable; kept a copy as \(backup.lastPathComponent)", store: self)
        return .initial
    }

    private static let backupStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    // MARK: Usage ledger

    public func ledger(for nightID: UUID) -> UsageLedger {
        read(UsageLedger.self, at: ledgerURL(nightID)) ?? UsageLedger(nightID: nightID)
    }

    /// Appends a usage reading for a night. Safe to call from the monitor extension.
    public func record(_ sample: UsageSample, nightID: UUID) {
        let url = ledgerURL(nightID)
        coordinate(writingAt: url) { url in
            var ledger = self.read(UsageLedger.self, at: url, coordinated: false) ?? UsageLedger(nightID: nightID)
            ledger.record(sample)
            self.write(ledger, to: url, coordinated: false)
        }
        notify()
    }

    /// Removes ledgers for every night except `keep`.
    public func pruneLedgers(keeping keep: UUID?) {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("ledger-") {
            if let keep, file.lastPathComponent == ledgerURL(keep).lastPathComponent { continue }
            try? fm.removeItem(at: file)
        }
    }

    /// Debug: forget everything.
    public func reset() {
        let fm = FileManager.default
        for file in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: file)
        }
        notify()
    }

    // MARK: Plumbing

    private func read<T: Decodable>(_ type: T.Type, at url: URL, coordinated: Bool = true) -> T? {
        var value: T?
        let body = { (u: URL) in
            guard let data = try? Data(contentsOf: u) else { return }
            value = try? self.decoder.decode(T.self, from: data)
        }
        if coordinated {
            var error: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error, byAccessor: body)
        } else {
            body(url)
        }
        return value
    }

    private func write<T: Encodable>(_ value: T, to url: URL, coordinated: Bool = true) {
        guard let data = try? encoder.encode(value) else { return }
        let body = { (u: URL) in try? data.write(to: u, options: .atomic) }
        if coordinated {
            coordinate(writingAt: url) { body($0) }
        } else {
            _ = body(url)
        }
    }

    private func coordinate(writingAt url: URL, _ body: (URL) -> Void) {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error, byAccessor: body)
    }

    private func notify() {
        #if os(iOS)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(Self.didChangeNotification as CFString), nil, nil, true)
        #endif
    }
}
