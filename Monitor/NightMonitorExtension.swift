import DeviceActivity
import Foundation
import NightstandCore

/// Runs (on a real iPhone) when Screen Time thresholds are crossed during the sleep window and
/// writes the readings to the shared ledger. Keep this tiny: the extension has ~6 MB of memory.
/// (Skeleton — the detection pass implements it.)
final class NightMonitorExtension: DeviceActivityMonitor {
    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
    }
}
