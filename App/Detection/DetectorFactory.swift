import Foundation
import NightstandCore

/// Picks the phone-use detector: Screen Time on a configured real iPhone, otherwise simulated.
///
/// Re-run whenever something that could change the answer changes (`AppModel.updatePreferences`
/// does; the Screen Time setup view calls it when it saves a selection), so lighting the lamp
/// right after setup already uses the real detector, not after the next launch. The choice is
/// "is Screen Time actually ready", never a flag the player could have left stale: authorization
/// can be revoked in Settings at any time.
@MainActor
enum DetectorFactory {
    static func make(preferences: Preferences, store: SharedStore, simulated: SimulatedDetector) -> PhoneUseDetector {
        if preferences.detectorMode == .simulated { return simulated }
        let screenTime = ScreenTimeDetector(store: store)
        return screenTime.isAvailable ? screenTime : simulated
    }

    /// Where Screen Time setup stands, for Settings and the debug menu to show.
    static func screenTimeStatus(store: SharedStore = .shared) -> ScreenTimeStatus {
        ScreenTimeDetector(store: store).status
    }
}

/// A secondary, device-only signal: did the phone sit still overnight (CoreMotion history)?
protocol StillnessProviding: AnyObject {
    func report(for window: NightWindow) async -> StillnessReport?
}
