import CoreMotion
import Foundation
import NightstandCore

/// CoreMotion activity history: did the phone sit still overnight? NEEDS A REAL IPHONE.
///
/// A secondary signal. It never changes the score; it only colours the morning story. So it must
/// never get in the way: unavailable, undecided, denied, empty or slow all simply mean "no report".
final class MotionStillness: StillnessProviding {

    /// Night resolution waits at most this long for CoreMotion.
    static let timeout: TimeInterval = 3
    /// CoreMotion records *changes*, so a phone that sat still all night has nothing inside the
    /// window. Reaching back a day finds the record that says where it came to rest.
    static let lookBack: TimeInterval = 24 * 3600

    // Kept as a property: a manager that is released mid-query drops the query.
    private let manager = CMMotionActivityManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.ethanjones.nightstand.motion"
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    func report(for window: NightWindow) async -> StillnessReport? {
        // Deliberately does not ask. The first query would put a system alert over the morning
        // reveal; the question belongs in onboarding (`requestAccess()`, called by the Screen Time
        // setup), where the reason can be shown first. Without an answer yet, there is no report.
        guard Self.isAuthorized else { return nil }
        let now = Date()
        guard window.start < now else { return nil }
        let records = await history(from: window.start.addingTimeInterval(-Self.lookBack), to: min(window.end, now))
        guard let records else {
            MonitorLog.append("app", "stillness: no motion history")
            return nil
        }
        let report = StillnessAnalysis.report(records: records, window: window, now: now)
        // Leaves a line for Stage 2: how many records CoreMotion gave and what we made of them.
        MonitorLog.append("app", "stillness: \(records.count) records -> "
                          + (report.map { "\(Int(($0.stationaryFraction * 100).rounded()))% still, \($0.pickups) pickups" } ?? "not enough to say"))
        return report
    }

    // MARK: Permission

    static var isAuthorized: Bool {
        CMMotionActivityManager.isActivityAvailable() && CMMotionActivityManager.authorizationStatus() == .authorized
    }

    /// Shows the system Motion & Fitness prompt if it hasn't been answered yet. Returns whether
    /// access is granted. Safe to call again: once answered, the system doesn't ask twice.
    @discardableResult
    static func requestAccess() async -> Bool {
        guard CMMotionActivityManager.isActivityAvailable() else { return false }
        if CMMotionActivityManager.authorizationStatus() == .notDetermined {
            // A one-minute query is the documented way to trigger the prompt. The handler fires once
            // the player answers, so this waits as long as they take (with a generous safety net).
            let manager = CMMotionActivityManager()
            let queue = OperationQueue()
            let now = Date()
            _ = await resumeOnce(timeout: 120, value: Optional<Bool>.none) { finish in
                manager.queryActivityStarting(from: now.addingTimeInterval(-60), to: now, to: queue) { _, _ in finish(true) }
            }
        }
        return CMMotionActivityManager.authorizationStatus() == .authorized
    }

    // MARK: History

    private func history(from start: Date, to end: Date) async -> [MotionRecord]? {
        await Self.resumeOnce(timeout: Self.timeout, value: nil) { finish in
            manager.queryActivityStarting(from: start, to: end, to: queue) { activities, error in
                // No samples comes back as an error (CMErrorUnknown); denied is an error too.
                guard error == nil, let activities, !activities.isEmpty else { finish(nil); return }
                finish(activities.map(Self.record))
            }
        }
    }

    static func record(_ activity: CMMotionActivity) -> MotionRecord {
        let moving = activity.walking || activity.running || activity.cycling || activity.automotive
        let kind: MotionRecord.Kind = moving ? .moving : (activity.stationary ? .stationary : .unknown)
        let confidence: MotionRecord.Confidence = switch activity.confidence {
        case .high: .high
        case .medium: .medium
        case .low: .low
        @unknown default: .low
        }
        return MotionRecord(start: activity.startDate, kind: kind, confidence: confidence)
    }

    // MARK: Timeout

    /// Runs `start`, which must eventually call `finish`; whichever of `finish` and the timeout
    /// comes first wins, and the continuation is resumed exactly once. (A task group can't do this:
    /// it waits for every child, and a CoreMotion query can't be cancelled.)
    private static func resumeOnce<Value: Sendable>(timeout: TimeInterval, value fallback: Value,
                                                    _ start: (@escaping @Sendable (Value) -> Void) -> Void) async -> Value {
        await withCheckedContinuation { (continuation: CheckedContinuation<Value, Never>) in
            let gate = ResumeOnce(continuation)
            start { gate.resume($0) }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { gate.resume(fallback) }
        }
    }

    private final class ResumeOnce<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value, Never>?

        init(_ continuation: CheckedContinuation<Value, Never>) { self.continuation = continuation }

        func resume(_ value: Value) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(returning: value)
        }
    }
}
