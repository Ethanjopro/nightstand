import Foundation
import NightstandCore

/// Picks the phone-use detector: Screen Time on a configured real iPhone, otherwise simulated.
@MainActor
enum DetectorFactory {
    static func make(preferences: Preferences, store: SharedStore, simulated: SimulatedDetector) -> PhoneUseDetector {
        if preferences.detectorMode == .simulated { return simulated }
        let screenTime = ScreenTimeDetector(store: store)
        return screenTime.isAvailable ? screenTime : simulated
    }
}

/// A secondary, device-only signal: did the phone sit still overnight (CoreMotion history)?
protocol StillnessProviding: AnyObject {
    func report(for window: NightWindow) async -> StillnessReport?
}
