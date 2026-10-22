import DeviceActivity
import Foundation
import NightstandCore
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

/// Runs (on a real iPhone) when Screen Time thresholds are crossed during the sleep window and
/// writes the readings to the shared ledger. NEEDS A REAL IPHONE.
///
/// Keep this tiny: the extension has a ~6 MB memory ceiling and no SwiftUI, no scenes, no art.
/// It does three things and nothing else: decide (using the same pure code the tests cover),
/// record, and leave a one-line trail in `monitor-log.txt` so a night nobody watched can be read
/// back in the morning.
///
/// It cannot update the Live Activity (D-09): the lamp in StandBy catches up the next time the app
/// runs, and the morning summary always reflects every reading written here.
final class NightMonitorExtension: DeviceActivityMonitor {

    /// Stage 2 probe for D-09: log how many Live Activities this process can see. Read once per
    /// night, after the reading is safely written, and only counts: it touches nothing.
    private static let probesLiveActivities = true

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)

        let store = SharedStore.shared
        let label = "\(event.rawValue) \(shortName(activity))"
        // Only a lamp that is lit right now, for the very night this schedule was started for,
        // may add to the ledger. A late callback from a finished night finds nothing to write to.
        guard let night = store.load().activeNight else {
            MonitorLog.append("monitor", "\(label) ignored: no lamp is lit", store: store)
            return
        }

        switch ScreenTimeReading.decide(eventName: event.rawValue, activityName: activity.rawValue, night: night,
                                        ledger: store.ledger(for: night.id), now: Date(), calendar: .current) {
        case .record(let sample):
            // `SharedStore.record` is coordinated and posts the Darwin notification, so a running
            // app reloads straight away. Written first: nothing below may get in its way.
            store.record(sample, nightID: night.id)
            MonitorLog.append("monitor", "\(label) recorded \(Int(sample.cumulative))s", store: store)
            if Self.probesLiveActivities, event.rawValue == ScreenTimeProtocol.eventName(minutes: 1) {
                MonitorLog.append("monitor", "probe Activity<NightActivityAttributes>.activities.count = \(liveActivityCount())", store: store)
            }
        case .ignore(let reason):
            MonitorLog.append("monitor", "\(label) ignored: \(reason)", store: store)
        }
    }

    // The interval callbacks write nothing to the ledger. They exist so the log shows whether a
    // schedule really began at bedtime (and ended at wake-up), which is what Stage 2 needs to know
    // about overnight schedules.
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        MonitorLog.append("monitor", "interval started \(shortName(activity))")
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        MonitorLog.append("monitor", "interval ended \(shortName(activity))")
    }

    /// `nightstand.8F2C1A7E-….w` -> `8F2C.w`, to keep log lines short.
    private func shortName(_ activity: DeviceActivityName) -> String {
        guard let parsed = ScreenTimeProtocol.parseActivityName(activity.rawValue) else { return activity.rawValue }
        return "\(parsed.nightID.uuidString.prefix(4)).\(parsed.segment.rawValue)"
    }

    private func liveActivityCount() -> Int {
        #if canImport(ActivityKit) && os(iOS)
        return Activity<NightActivityAttributes>.activities.count
        #else
        return -1
        #endif
    }
}
