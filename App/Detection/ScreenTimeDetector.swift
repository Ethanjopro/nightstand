import Foundation
import NightstandCore

/// Real phone-use detection with FamilyControls + DeviceActivity. NEEDS A REAL IPHONE.
/// (Skeleton — the detection pass implements it.)
final class ScreenTimeDetector: PhoneUseDetector {
    let store: SharedStore
    init(store: SharedStore) { self.store = store }

    var kind: DetectorKind { .screenTime }
    var isAvailable: Bool { false }
    func startMonitoring(_ night: ActiveNight) async throws {}
    func stopMonitoring(_ night: ActiveNight) {}
    func ledger(for night: ActiveNight) -> UsageLedger { store.ledger(for: night.id) }
}

/// CoreMotion activity history. NEEDS A REAL IPHONE. (Skeleton — the detection pass implements it.)
final class MotionStillness: StillnessProviding {
    func report(for window: NightWindow) async -> StillnessReport? { nil }
}
