import Foundation

public enum DetectorKind: String, Codable, Sendable {
    case screenTime
    case simulated
}

/// Measures phone use during a night. Implementations write readings to the night's
/// `UsageLedger` in the shared store; the game only ever reads the ledger.
///
/// - `ScreenTimeDetector` (app target): FamilyControls + DeviceActivity. Real iPhone only.
/// - `SimulatedDetector` (here): debug events you trigger from the debug menu.
public protocol PhoneUseDetector: AnyObject {
    var kind: DetectorKind { get }
    /// Whether this detector can run on this device right now (authorized, configured, not a simulator…).
    var isAvailable: Bool { get }
    /// Begin watching for use during `night.window`.
    func startMonitoring(_ night: ActiveNight) async throws
    /// Stop watching (the night ended or was resolved).
    func stopMonitoring(_ night: ActiveNight)
    /// Everything recorded for `night` so far.
    func ledger(for night: ActiveNight) -> UsageLedger
}

/// Debug detector: lets the simulator (or a tester) inject phone use.
public final class SimulatedDetector: PhoneUseDetector, @unchecked Sendable {
    public let store: SharedStore
    public private(set) var monitoredNight: UUID?

    public init(store: SharedStore = .shared) {
        self.store = store
    }

    public var kind: DetectorKind { .simulated }
    public var isAvailable: Bool { true }

    public func startMonitoring(_ night: ActiveNight) async throws { monitoredNight = night.id }
    public func stopMonitoring(_ night: ActiveNight) { if monitoredNight == night.id { monitoredNight = nil } }

    public func ledger(for night: ActiveNight) -> UsageLedger { store.ledger(for: night.id) }

    /// Adds `seconds` of phone use at `date`.
    public func addUse(_ seconds: TimeInterval, to night: ActiveNight, at date: Date) {
        let current = store.ledger(for: night.id).total()
        store.record(UsageSample(at: date, cumulative: current + max(0, seconds), source: .simulated), nightID: night.id)
    }

    /// Pushes total use just past the threshold for `level` (no-op if already past it).
    public func trigger(_ level: LampLevel, on night: ActiveNight, at date: Date) {
        let target: TimeInterval = switch level {
        case .steady: 0
        case .flicker: GameConstants.flickerAfter + 5
        case .dim: GameConstants.dimAfter + 5
        case .dark: GameConstants.darkAfter + 5
        }
        let current = store.ledger(for: night.id).total()
        guard target > current else { return }
        store.record(UsageSample(at: date, cumulative: target, source: .simulated), nightID: night.id)
    }
}
