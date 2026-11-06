import Foundation
import Testing
import NightstandCore
@testable import Nightstand

/// The story line under the lamp: it names the right ship, in italics, and stays gentle.
@MainActor @Suite("Home story line")
struct HomeCopyTests {
    let window = NightWindow(start: Date(timeIntervalSince1970: 1_792_600_000), end: Date(timeIntervalSince1970: 1_792_628_800))
    var ready: LightingAvailability { .ready(window) }
    var tooEarly: LightingAvailability { .tooEarly(opensAt: window.start, window: window) }

    func result(ship: String, arrived: Int) -> NightResult {
        NightResult(id: UUID(), key: NightKey(window: window, calendar: .current), window: window, litAt: window.start,
                    endedAt: window.end, shipName: ship, totalUsage: 0, peakLamp: .steady, coverage: 1,
                    outcome: arrived > 0 ? .clearNight : .waitedOffshore, litLate: false, endedEarly: false,
                    shipsArrived: arrived, streakAfter: 1, isNewBest: false, missedNightsBefore: 0, newPieceIDs: [])
    }

    /// The italic run of a styled line: the ship's name.
    func italic(_ line: String) -> String? {
        let styled = HomeCopy.styled(line)
        return styled.runs.first { $0.inlinePresentationIntent?.contains(.emphasized) == true }
            .map { String(styled[$0.range].characters) }
    }

    @Test func namesTonightsShipInItalics() {
        let progress = WorldProgress(shipsDocked: 14, nightsKept: 17)
        let next = ShipNames.name(forShip: 14)
        for availability in [ready, tooEarly] {
            let line = HomeCopy.storyLine(availability, progress: progress, lastNight: nil)
            #expect(italic(line) == next)
            #expect(!String(HomeCopy.styled(line).characters).contains("*"))
        }
    }

    @Test func holdsAllEveningAndChangesWithTheNextShip() {
        let tonight = WorldProgress(shipsDocked: 5, nightsKept: 6)
        let tomorrow = WorldProgress(shipsDocked: 6, nightsKept: 7)
        #expect(HomeCopy.storyLine(ready, progress: tonight, lastNight: nil)
                == HomeCopy.storyLine(ready, progress: tonight, lastNight: nil))
        #expect(HomeCopy.storyLine(ready, progress: tonight, lastNight: nil)
                != HomeCopy.storyLine(ready, progress: tomorrow, lastNight: nil))
    }

    @Test func firstShipIsCalledYourFirst() {
        let line = HomeCopy.storyLine(ready, progress: WorldProgress(), lastNight: nil)
        #expect(line.hasPrefix("Your first ship"))
        #expect(italic(line) == ShipNames.name(forShip: 0))
    }

    @Test func aWaitingShipComesFirst() {
        let one = WorldProgress(shipsDocked: 4, shipsWaiting: 1, nightsKept: 5)
        let line = HomeCopy.storyLine(ready, progress: one, lastNight: nil)
        #expect(italic(line) == ShipNames.name(forShip: 4))
        #expect(line.contains("waiting offshore"))
        let three = WorldProgress(shipsDocked: 4, shipsWaiting: 3, nightsKept: 5)
        #expect(HomeCopy.storyLine(tooEarly, progress: three, lastNight: nil) == "3 ships are waiting offshore, safe and close.")
    }

    @Test func aKeptNightTalksAboutLastNightsShip() {
        let next = window
        let docked = HomeCopy.storyLine(.alreadyKept(next: next), progress: WorldProgress(shipsDocked: 3),
                                        lastNight: result(ship: "Puffin", arrived: 1))
        #expect(docked == "The *Puffin* is safe in the harbor.")
        let offshore = HomeCopy.storyLine(.alreadyKept(next: next), progress: WorldProgress(shipsDocked: 3, shipsWaiting: 1),
                                          lastNight: result(ship: "Puffin", arrived: 0))
        #expect(offshore == "The *Puffin* is anchored offshore, safe.")
    }

    @Test func aLitLampSendsHerOnHerWay() {
        let night = ActiveNight(key: NightKey(window: window, calendar: .current), window: window, litAt: window.start, shipName: "Tern")
        #expect(HomeCopy.storyLine(.alreadyLit(night), progress: WorldProgress(), lastNight: nil) == "The *Tern* is on her way.")
    }

    @Test func everyShipNameStaysItalic() {
        for index in 0..<ShipNames.names.count {
            let progress = WorldProgress(shipsDocked: index, nightsKept: index + 1)
            for availability in [ready, tooEarly] {
                #expect(italic(HomeCopy.storyLine(availability, progress: progress, lastNight: nil)) == ShipNames.name(forShip: index))
            }
        }
    }

    @Test func nightLengthIsShort() {
        let en = Locale(identifier: "en_US")
        #expect(HomeCopy.nightLength(8 * 3600, locale: en) == "8h")
        #expect(HomeCopy.nightLength(7 * 3600 + 45 * 60, locale: en) == "7h 45m")
    }
}
