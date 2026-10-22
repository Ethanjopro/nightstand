import Testing
import Foundation
@testable import NightstandCore

/// Screen Time itself only runs on a real iPhone, so the decisions around it are pure functions
/// tested here: names, schedule planning, and what the monitor records for each callback.
@Suite("Screen Time protocol")
struct ScreenTimeProtocolTests {

    func night(window: NightWindow = oct21, litAt: Date? = nil, fastForward: Bool = false) -> ActiveNight {
        ActiveNight(key: key(2026, 10, 21), window: window, litAt: litAt ?? window.start, shipName: "Marigold", isFastForward: fastForward)
    }

    // MARK: Names

    @Test func eventNamesRoundTrip() {
        for minutes in ScreenTimeProtocol.thresholdMinutes {
            #expect(ScreenTimeProtocol.minutes(fromEventName: ScreenTimeProtocol.eventName(minutes: minutes)) == minutes)
        }
        #expect(ScreenTimeProtocol.minutes(fromEventName: "usage.5") == 5)
        #expect(ScreenTimeProtocol.minutes(fromEventName: "usage.") == nil)
        #expect(ScreenTimeProtocol.minutes(fromEventName: "usage.0") == nil)
        #expect(ScreenTimeProtocol.minutes(fromEventName: "usage.-3") == nil)
        #expect(ScreenTimeProtocol.minutes(fromEventName: "other.5") == nil)
    }

    @Test func activityNamesRoundTrip() throws {
        let id = UUID()
        for segment in ScreenTimeProtocol.Segment.allCases {
            let name = ScreenTimeProtocol.activityName(nightID: id, segment: segment)
            let parsed = try #require(ScreenTimeProtocol.parseActivityName(name))
            #expect(parsed.nightID == id)
            #expect(parsed.segment == segment)
            #expect(ScreenTimeProtocol.isOurs(name))
        }
        #expect(ScreenTimeProtocol.parseActivityName("nightstand.not-a-uuid.w") == nil)
        #expect(ScreenTimeProtocol.parseActivityName("nightstand.\(id.uuidString).z") == nil)
        #expect(ScreenTimeProtocol.parseActivityName("something.else") == nil)
        #expect(!ScreenTimeProtocol.isOurs("other.\(id.uuidString).w"))
    }

    @Test func thresholdsCoverTheGameAndAreSane() {
        let minutes = ScreenTimeProtocol.thresholdMinutes
        #expect(minutes == minutes.sorted())
        #expect(Set(minutes).count == minutes.count)
        // If the game's thresholds are retuned, the events must still hit them exactly.
        for seconds in [GameConstants.flickerAfter, GameConstants.dimAfter, GameConstants.darkAfter] {
            #expect(minutes.contains(Int(seconds / 60)), "no event at \(seconds / 60) min")
            #expect(seconds.truncatingRemainder(dividingBy: 60) == 0)
        }
        #expect(ScreenTimeProtocol.threshold(minutes: 45) == DateComponents(hour: 0, minute: 45))
        #expect(ScreenTimeProtocol.threshold(minutes: 60) == DateComponents(hour: 1, minute: 0))
    }

    // MARK: Planning

    @Test func singleScheduleKeepsTheWrap() throws {
        let plan = ScreenTimePlan.segments(for: night(), now: oct21.start, strategy: .singleSchedule, calendar: cal)
        let only = try #require(plan.first)
        #expect(plan.count == 1)
        #expect(only.segment == .whole)
        // Start is later than end on the clock: 22:30 -> 06:30. Time-only components, nothing else.
        #expect(only.intervalStart == DateComponents(hour: 22, minute: 30, second: 0))
        #expect(only.intervalEnd == DateComponents(hour: 6, minute: 30, second: 0))
    }

    @Test func splitScheduleCutsAtMidnight() {
        let plan = ScreenTimePlan.segments(for: night(), now: oct21.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.map(\.segment) == [.beforeMidnight, .afterMidnight])
        #expect(plan[0].intervalStart == DateComponents(hour: 22, minute: 30, second: 0))
        #expect(plan[0].intervalEnd == DateComponents(hour: 23, minute: 59, second: 59))
        #expect(plan[1].intervalStart == DateComponents(hour: 0, minute: 0, second: 0))
        #expect(plan[1].intervalEnd == DateComponents(hour: 6, minute: 30, second: 0))
        #expect(plan[0].activityName != plan[1].activityName)
        #expect(plan[0].end == plan[1].start)
    }

    @Test func lampLitLateStartsWhereTheLampWasLit() throws {
        let lit = date(2026, 10, 21, 23, 15)
        let plan = ScreenTimePlan.segments(for: night(litAt: lit), now: lit, strategy: .singleSchedule, calendar: cal)
        #expect(try #require(plan.first).intervalStart == DateComponents(hour: 23, minute: 15, second: 0))
    }

    @Test func splitAfterMidnightIsJustTheRestOfTheNight() throws {
        let lit = date(2026, 10, 22, 1, 5)
        let plan = ScreenTimePlan.segments(for: night(litAt: lit), now: lit, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.count == 1)
        // No midnight left to cross, so no split and no carry: a plain single schedule.
        #expect(plan[0].segment == .whole)
        #expect(plan[0].intervalStart == DateComponents(hour: 1, minute: 5, second: 0))
    }

    @Test func splitDropsElapsedHalf() {
        // Resumed after midnight: the 22:30 -> 23:59 half is over and must not be scheduled
        // (it would resolve to tomorrow evening).
        let now = date(2026, 10, 22, 0, 40)
        let plan = ScreenTimePlan.segments(for: night(), now: now, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.map(\.segment) == [.afterMidnight])
    }

    @Test func tooShortHalvesAreDropped() {
        let late = NightWindow(start: date(2026, 10, 21, 23, 50), end: date(2026, 10, 22, 7, 50))
        let plan = ScreenTimePlan.segments(for: night(window: late), now: late.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.map(\.segment) == [.afterMidnight])
    }

    @Test func theFirstHalfIsMeasuredToItsRealEnd() throws {
        // DeviceActivity is given 23:59:59 as the first half's end, so 23:45 leaves 14:59: too short,
        // even though the span to midnight is exactly fifteen minutes.
        let borderline = NightWindow(start: date(2026, 10, 21, 23, 45), end: date(2026, 10, 22, 7, 45))
        let dropped = ScreenTimePlan.segments(for: night(window: borderline), now: borderline.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(dropped.map(\.segment) == [.afterMidnight])

        // One minute earlier, 15:59 is enough, and the plan reports the length DeviceActivity will see.
        let enough = NightWindow(start: date(2026, 10, 21, 23, 44), end: date(2026, 10, 22, 7, 44))
        let kept = ScreenTimePlan.segments(for: night(window: enough), now: enough.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(kept.map(\.segment) == [.beforeMidnight, .afterMidnight])
        #expect(try #require(kept.first).intervalLength == 15 * 60 + 59)
        #expect(try #require(kept.last).intervalLength == 7 * 3600 + 44 * 60)
        // `end` stays midnight, so the halves still meet.
        #expect(kept[0].end == kept[1].start)
    }

    @Test func eachScheduleStartsOnItsOwn() throws {
        struct Refused: Error {}
        let plan = ScreenTimePlan.segments(for: night(), now: oct21.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.map(\.segment) == [.beforeMidnight, .afterMidnight])

        // The first half is refused; the second must still be tried, and survives.
        var attempted: [ScreenTimeProtocol.Segment] = []
        let partial = ScreenTimePlan.startEach(plan) { segment in
            attempted.append(segment.segment)
            if segment.segment == .beforeMidnight { throw Refused() }
        }
        #expect(attempted == [.beforeMidnight, .afterMidnight])
        #expect(partial.started.map(\.segment) == [.afterMidnight])
        #expect(partial.failures.map(\.plan.segment) == [.beforeMidnight])
        #expect(partial.firstError is Refused)

        // And the other way round.
        let other = ScreenTimePlan.startEach(plan) { if $0.segment == .afterMidnight { throw Refused() } }
        #expect(other.started.map(\.segment) == [.beforeMidnight])

        // Only when nothing starts is there nothing watching (the detector throws then).
        let none = ScreenTimePlan.startEach(plan) { _ in throw Refused() }
        #expect(none.started.isEmpty)
        #expect(none.failures.count == 2)

        let all = ScreenTimePlan.startEach(plan) { _ in }
        #expect(all.started.count == 2)
        #expect(all.firstError == nil)
    }

    @Test func aWindowWithoutMidnightNeverSplits() {
        let day = NightWindow(start: date(2026, 10, 21, 14, 0), end: date(2026, 10, 21, 20, 0))
        let plan = ScreenTimePlan.segments(for: night(window: day), now: day.start, strategy: .splitAtMidnight, calendar: cal)
        #expect(plan.map(\.segment) == [.whole])
        #expect(!ScreenTimePlan.crossesMidnight(night(window: day), calendar: cal))
        #expect(ScreenTimePlan.crossesMidnight(night(), calendar: cal))
    }

    @Test func fastForwardAndTinyWindowsScheduleNothing() {
        let fast = NightWindow(start: oct21.start, end: oct21.start.addingTimeInterval(8 * 60))
        #expect(ScreenTimePlan.segments(for: night(window: fast, fastForward: true), now: fast.start, strategy: .singleSchedule, calendar: cal).isEmpty)
        // Lit ten minutes before wake-up: below DeviceActivity's 15-minute minimum.
        let lit = oct21.end.addingTimeInterval(-10 * 60)
        #expect(ScreenTimePlan.segments(for: night(litAt: lit), now: lit, strategy: .singleSchedule, calendar: cal).isEmpty)
    }

    @Test func allNamesCoverEverySegment() {
        let n = night()
        #expect(ScreenTimePlan.allActivityNames(for: n).count == ScreenTimeProtocol.Segment.allCases.count)
    }

    // MARK: Reading events

    func decide(_ event: String, segment: ScreenTimeProtocol.Segment = .whole, night n: ActiveNight? = nil, activeID: UUID? = nil,
                ledger: UsageLedger? = nil, at now: Date) -> ScreenTimeReading.Decision {
        let active = n ?? night()
        return ScreenTimeReading.decide(
            eventName: event,
            activityName: ScreenTimeProtocol.activityName(nightID: activeID ?? active.id, segment: segment),
            night: active, ledger: ledger ?? UsageLedger(nightID: active.id), now: now, calendar: cal)
    }

    @Test func recordsTheThreshold() {
        let now = date(2026, 10, 22, 2, 14)
        let decision = decide("usage.5", at: now)
        #expect(decision == .record(UsageSample(at: now, cumulative: 300, source: .screenTime)))
    }

    @Test func duplicatesAndOutOfOrderCallbacksAreIgnored() {
        let n = night()
        var ledger = UsageLedger(nightID: n.id)
        ledger.record(UsageSample(at: date(2026, 10, 22, 2, 14), cumulative: 300, source: .screenTime))
        #expect(decide("usage.5", night: n, ledger: ledger, at: date(2026, 10, 22, 2, 15)) == .ignore("already recorded"))
        #expect(decide("usage.2", night: n, ledger: ledger, at: date(2026, 10, 22, 2, 16)) == .ignore("already recorded"))
        // A real new reading still goes through.
        if case .record(let sample) = decide("usage.10", night: n, ledger: ledger, at: date(2026, 10, 22, 2, 30)) {
            #expect(sample.cumulative == 600)
        } else {
            Issue.record("expected a new reading")
        }
    }

    @Test func staleOrForeignCallbacksAreIgnored() {
        let n = night()
        let at = date(2026, 10, 22, 2, 0)
        #expect(decide("usage.5", night: n, activeID: UUID(), at: at) == .ignore("belongs to another night"))
        #expect(ScreenTimeReading.decide(eventName: "usage.5", activityName: ScreenTimeProtocol.activityName(nightID: n.id, segment: .whole),
                                         night: nil, ledger: UsageLedger(nightID: n.id), now: at, calendar: cal) == .ignore("no lamp is lit"))
        #expect(decide("junk", night: n, at: at) == .ignore("not our event"))
        #expect(ScreenTimeReading.decide(eventName: "usage.5", activityName: "com.other.app", night: n,
                                         ledger: UsageLedger(nightID: n.id), now: at, calendar: cal) == .ignore("not our activity"))
    }

    @Test func aLateCallbackIsStampedInsideTheWindow() {
        let late = oct21.end.addingTimeInterval(20 * 60)
        guard case .record(let sample) = decide("usage.1", at: late) else { Issue.record("expected a reading"); return }
        #expect(sample.at == oct21.end)
        // And the game counts it: scoring drops readings after wake-up.
        var ledger = UsageLedger(nightID: UUID())
        ledger.record(sample)
        #expect(ledger.total(before: oct21.end) == 60)
    }

    @Test func splitScheduleCarriesTheEarlierTotal() {
        let n = night()
        var ledger = UsageLedger(nightID: n.id)
        // 10 minutes before midnight (first interval), then a debug reading that must not be carried.
        let beforeMidnight = date(2026, 10, 21, 23, 20)
        guard case .record(let first) = decide("usage.10", segment: .beforeMidnight, night: n, ledger: ledger, at: beforeMidnight) else {
            Issue.record("expected a reading"); return
        }
        ledger.record(first)
        ledger.record(UsageSample(at: date(2026, 10, 21, 23, 30), cumulative: 2 * 60, source: .simulated))
        #expect(first.cumulative == 600)
        #expect(first.at < ScreenTimePlan.midnightBoundary(in: n.window, calendar: cal)!)

        // After midnight the counter restarted: 5 minutes more is 15 in all.
        guard case .record(let second) = decide("usage.5", segment: .afterMidnight, night: n, ledger: ledger, at: date(2026, 10, 22, 1, 30)) else {
            Issue.record("expected a reading"); return
        }
        #expect(second.cumulative == 900)
        #expect(LampLevel.forUsage(second.cumulative) == .dark)
    }

    @Test func aLateFirstHalfCallbackStaysBeforeMidnight() {
        let n = night()
        let midnight = ScreenTimePlan.midnightBoundary(in: n.window, calendar: cal)!
        guard case .record(let sample) = decide("usage.2", segment: .beforeMidnight, night: n, at: midnight.addingTimeInterval(90)) else {
            Issue.record("expected a reading"); return
        }
        #expect(sample.at < midnight)
    }

    @Test func midnightBoundaryIsTheFirstMidnightInTheWindow() {
        #expect(ScreenTimePlan.midnightBoundary(in: oct21, calendar: cal) == date(2026, 10, 22, 0, 0))
        let after = NightWindow(start: date(2026, 10, 22, 0, 30), end: date(2026, 10, 22, 8, 30))
        #expect(ScreenTimePlan.midnightBoundary(in: after, calendar: cal) == nil)
    }

    // MARK: The monitor log

    @Test func logKeepsTheNewestLines() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("monitor-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SharedStore(directory: dir)
        #expect(MonitorLog.recentLines(store: store).isEmpty)
        for i in 0..<(MonitorLog.maximumLines + 25) {
            MonitorLog.append("test", "line \(i)", store: store)
        }
        let lines = MonitorLog.recentLines(limit: 1000, store: store)
        #expect(lines.count == MonitorLog.maximumLines)
        #expect(lines.last?.hasSuffix("line \(MonitorLog.maximumLines + 24)") == true)
        #expect(lines.first?.hasSuffix("line 25") == true)
        #expect(MonitorLog.recentLines(limit: 3, store: store).count == 3)
    }
}
