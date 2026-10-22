import Foundation
import Testing
@testable import NightstandCore

@Suite("Streaks, world growth, and progress is never removed")
struct ProgressionTests {
    let world = LighthouseWorld()

    func run(_ outcomes: [NightOutcome], startingAt start: NightKey = key(2026, 10, 1), gaps: [Int: Int] = [:]) -> [WorldProgress] {
        var p = WorldProgress()
        var history: [WorldProgress] = []
        var day = cal.date(from: DateComponents(year: start.year, month: start.month, day: start.day, hour: 12))!
        for (i, o) in outcomes.enumerated() {
            if let skip = gaps[i] { day = cal.date(byAdding: .day, value: skip, to: day)! }
            let c = cal.dateComponents([.year, .month, .day], from: day)
            p = Progression.apply(o, night: key(c.year!, c.month!, c.day!), to: p, world: world, calendar: cal).0
            history.append(p)
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        return history
    }

    @Test func goodNightsBuildAStreakAndDockShips() {
        let h = run([.clearNight, .briefGlance, .lateArrival])
        #expect(h.last!.currentStreak == 3)
        #expect(h.last!.shipsDocked == 3)
        #expect(h.last!.perfectNights == 1)
    }

    @Test func darkNightResetsOnlyTheStreakAndTheShipWaits() {
        let h = run([.clearNight, .clearNight, .waitedOffshore])
        #expect(h[2].currentStreak == 0)
        #expect(h[2].bestStreak == 2)
        #expect(h[2].shipsDocked == 2, "docked ships are never removed")
        #expect(h[2].shipsWaiting == 1)
    }

    @Test func waitingShipsComeInWithTheNextGoodNight() {
        let h = run([.waitedOffshore, .waitedOffshore, .clearNight])
        #expect(h[1].shipsWaiting == 2)
        #expect(h[2].shipsWaiting == 0)
        #expect(h[2].shipsDocked == 3)
        let (_, delta) = Progression.apply(.clearNight, night: key(2026, 10, 3), to: h[1], world: world, calendar: cal)
        #expect(delta.shipsArrived == 3)
    }

    @Test func skippedNightBreaksTheRowButNothingElse() {
        let h = run([.clearNight, .clearNight, .clearNight], gaps: [2: 2])  // skip two nights before the third
        #expect(h[2].currentStreak == 1)
        #expect(h[2].shipsDocked == 3)
        #expect(h[2].bestStreak == 2)
    }

    @Test func sameNightIsNeverCountedTwice() {
        let p = run([.clearNight]).last!
        let (again, delta) = Progression.apply(.clearNight, night: key(2026, 10, 1), to: p, world: world, calendar: cal)
        #expect(delta.ignored)
        #expect(again == p)
    }

    @Test func worldGrowsShipsThenHarborThenTown() {
        #expect(world.stage(shipsDocked: 0) == .lighthouse)
        #expect(world.stage(shipsDocked: 1) == .ships)
        #expect(world.stage(shipsDocked: 3) == .ships)
        #expect(world.stage(shipsDocked: 4) == .harbor)
        #expect(world.stage(shipsDocked: 10) == .village)
        #expect(world.stage(shipsDocked: 16) == .town)
        #expect(world.stage(shipsDocked: 500) == .town)
        let stages = world.pieces.map(\.stage)
        #expect(stages == stages.sorted(), "pieces unlock in stage order")
        #expect(Set(world.pieces.map(\.id)).count == world.pieces.count, "piece ids are unique")
    }

    @Test func newPiecesMatchArrivals() {
        let (_, delta) = Progression.apply(.clearNight, night: key(2026, 10, 2),
                                           to: WorldProgress(shipsDocked: 3, shipsWaiting: 1, lastNight: key(2026, 10, 1)),
                                           world: world, calendar: cal)
        #expect(delta.newPieces.map(\.id) == ["harbor.pier", "harbor.lamps"])
    }

    @Test("Progress is never removed, for any sequence of nights", arguments: 0..<40)
    func progressIsNeverRemoved(seed: Int) {
        var rng = SeededGenerator(seed: UInt64(seed + 1))
        let outcomes = (0..<60).map { _ in NightOutcome.allCases.randomElement(using: &rng)! }
        var gaps: [Int: Int] = [:]
        for i in 0..<60 where Int.random(in: 0..<6, using: &rng) == 0 { gaps[i] = Int.random(in: 1...4, using: &rng) }
        let h = run(outcomes, gaps: gaps)
        var unlocked: Set<String> = []
        for (prev, next) in zip([WorldProgress()] + h, h) {
            #expect(next.shipsDocked >= prev.shipsDocked)
            #expect(next.bestStreak >= prev.bestStreak)
            #expect(next.nightsKept == prev.nightsKept + 1)
            #expect(next.shipsDocked + next.shipsWaiting == prev.shipsDocked + prev.shipsWaiting + 1, "every night's ship is accounted for")
            let pieces = Set(world.unlockedPieces(shipsDocked: next.shipsDocked).map(\.id))
            #expect(unlocked.isSubset(of: pieces), "built pieces stay built")
            unlocked = pieces
        }
    }

    @Test func displayedStreakDropsAfterASkippedNight() {
        let p = WorldProgress(shipsDocked: 5, currentStreak: 5, lastNight: key(2026, 10, 20))
        // Afternoon of the 21st: tonight continues the row.
        #expect(Progression.displayedStreak(p, schedule: schedule, now: date(2026, 10, 21, 15), calendar: cal) == 5)
        // Afternoon of the 23rd: the 21st and 22nd were skipped.
        #expect(Progression.displayedStreak(p, schedule: schedule, now: date(2026, 10, 23, 15), calendar: cal) == 0)
    }
}

/// Deterministic RNG for property-style tests.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
