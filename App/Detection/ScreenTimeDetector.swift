import DeviceActivity
import FamilyControls
import Foundation
import NightstandCore
import os

/// How far Screen Time setup has got.
enum ScreenTimeStatus: Equatable {
    /// Running in the simulator, where Screen Time doesn't exist. The simulated detector is used.
    case simulator
    /// Not authorized yet (or declined, or revoked in Settings).
    case notAllowed
    /// Authorized, but no apps or categories chosen.
    case nothingChosen
    /// Authorized and configured: nights are watched by Screen Time.
    case ready
}

/// Real phone-use detection with FamilyControls + DeviceActivity. NEEDS A REAL IPHONE.
///
/// The app only *schedules* the watch. During the night the system runs the monitor extension
/// (`Monitor/NightMonitorExtension.swift`) when use crosses a threshold; it writes the ledger and
/// the app reads it back (`ledger(for:)`), so nothing here has to be running overnight.
final class ScreenTimeDetector: PhoneUseDetector {

    /// ONE CONSTANT to flip if a real iPhone rejects (or silently ignores) a schedule whose start
    /// is later than its end. `.splitAtMidnight` runs two schedules instead (bedtime to 23:59:59,
    /// then 00:00 to wake-up); the monitor adds the first half's total to the second half's readings.
    /// Left at `.singleSchedule`, a throw from DeviceActivity falls back to the split on its own.
    static let overnightStrategy: ScreenTimeProtocol.OvernightStrategy = .singleSchedule

    enum SetupError: LocalizedError {
        case notReady
        var errorDescription: String? { "Screen Time isn't set up yet." }
    }

    let store: SharedStore
    private let selections: ScreenTimeSelectionStore
    private let calendar: Calendar
    private let log = Logger(subsystem: "com.ethanjones.nightstand", category: "ScreenTime")

    init(store: SharedStore, calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
        self.selections = ScreenTimeSelectionStore(directory: store.directory)
    }

    var kind: DetectorKind { .screenTime }

    /// True on a real iPhone once the player allowed Screen Time and chose something to count.
    /// Never in the simulator, where the picker is empty and nothing would ever fire.
    var isAvailable: Bool { status == .ready }

    /// Where Screen Time stands, in the order a player gets through it (also for Settings and the debug menu).
    var status: ScreenTimeStatus {
        #if targetEnvironment(simulator)
        return .simulator
        #else
        guard AuthorizationCenter.shared.authorizationStatus == .approved else { return .notAllowed }
        return selections.load()?.namesAnything == true ? .ready : .nothingChosen
        #endif
    }

    func startMonitoring(_ night: ActiveNight) async throws {
        // Debug fast-forward nights last minutes, below DeviceActivity's 15-minute minimum:
        // the simulated detector (debug menu) covers them. Same for a lamp lit just before wake-up.
        // A 30-minute rehearsal night is long enough and is watched for real.
        let plan = ScreenTimePlan.segments(for: night, now: Date(), strategy: Self.overnightStrategy, calendar: calendar)
        guard !plan.isEmpty else {
            note("not scheduled: less than 15 minutes to watch\(night.isFastForward ? " (fast-forward night)" : "")")
            return
        }
        guard isAvailable, let selection = selections.load(), selection.namesAnything else { throw SetupError.notReady }

        let center = DeviceActivityCenter()
        // A schedule that outlived its night (the app was force-quit and never stopped it) would
        // otherwise count toward DeviceActivity's 20-activity limit for good.
        center.stopMonitoring(center.activities.filter { ScreenTimeProtocol.isOurs($0.rawValue) })

        var report = begin(plan, selection: selection, center: center)

        if report.started.isEmpty, Self.overnightStrategy == .singleSchedule, ScreenTimePlan.crossesMidnight(night, calendar: calendar),
           let refusal = report.firstError as? DeviceActivityCenter.MonitoringError, Self.isScheduleShapeError(refusal) {
            // The wrap-around schedule was refused. Use the documented fallback instead.
            note("single overnight schedule refused (\(refusal)); splitting at midnight")
            stopMonitoring(night)
            let split = ScreenTimePlan.segments(for: night, now: Date(), strategy: .splitAtMidnight, calendar: calendar)
            report = begin(split, selection: selection, center: center)
            if report.started.isEmpty { throw report.firstError ?? refusal }
        }

        // Each schedule starts on its own, so one refused half of a split night leaves the other
        // half watching. Only a night with nothing watching it is an error.
        if report.started.isEmpty, let error = report.firstError { throw error }
        if !report.failures.isEmpty {
            note("watching \(report.started.map(\.segment.rawValue).joined(separator: ", ")) only; the rest of the night is not covered")
        }
    }

    func stopMonitoring(_ night: ActiveNight) {
        let names = ScreenTimePlan.allActivityNames(for: night).map { DeviceActivityName($0) }
        DeviceActivityCenter().stopMonitoring(names)
        note("stopped \(ScreenTimePlan.allActivityNames(for: night).count) possible schedules for \(night.id.uuidString.prefix(4))")
    }

    func ledger(for night: ActiveNight) -> UsageLedger { store.ledger(for: night.id) }

    // MARK: Internals

    /// Starts each schedule independently and reports what started and what was refused.
    private func begin(_ plan: [ScreenTimeSegmentPlan], selection: FamilyActivitySelection, center: DeviceActivityCenter) -> ScreenTimeStartReport {
        // Events are cumulative within one interval, one per threshold, all over the same selection.
        // `includesPastActivity: false` so only use after the lamp is lit counts.
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for minutes in ScreenTimeProtocol.thresholdMinutes {
            events[DeviceActivityEvent.Name(ScreenTimeProtocol.eventName(minutes: minutes))] = DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: ScreenTimeProtocol.threshold(minutes: minutes),
                includesPastActivity: false)
        }

        let report = ScreenTimePlan.startEach(plan) { segment in
            let name = DeviceActivityName(segment.activityName)
            // `repeats: false`: the schedule ends by itself at wake-up even if the app never runs again.
            let schedule = DeviceActivitySchedule(intervalStart: segment.intervalStart, intervalEnd: segment.intervalEnd, repeats: false)
            try center.startMonitoring(name, during: schedule, events: events)

            // Leave evidence for Stage 2: what the system says it will do with this schedule.
            let next = center.schedule(for: name)?.nextInterval
            note("scheduled \(segment.segment.rawValue) \(Self.clock(segment.intervalStart))-\(Self.clock(segment.intervalEnd)), "
                 + "\(events.count) events, system's next interval: \(next.map { "\($0.start.formatted(.dateTime.hour().minute())) to \($0.end.formatted(.dateTime.hour().minute()))" } ?? "none")")
        }
        for failure in report.failures {
            note("could not schedule \(failure.plan.segment.rawValue) (\(failure.error))")
        }
        return report
    }

    /// Errors that mean "this schedule's shape is wrong", as opposed to "not allowed" or "too many".
    private static func isScheduleShapeError(_ error: DeviceActivityCenter.MonitoringError) -> Bool {
        switch error {
        case .invalidDateComponents, .intervalTooShort, .intervalTooLong: true
        case .excessiveActivities, .unauthorized: false
        @unknown default: false
        }
    }

    private static func clock(_ c: DateComponents) -> String {
        String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    private func note(_ message: String) {
        log.info("\(message, privacy: .public)")
        MonitorLog.append("app", message, store: store)
    }
}
