import Foundation
import Testing
import NightstandCore
@testable import Nightstand

/// VoiceOver wording. A Live Activity's label is an archived string, so it must stay true on both
/// sides of the arrival; the in-app and widget wording can say which side it is.
@Suite("Spoken summaries")
struct SpeechTests {
    let window = NightWindow(start: Date(timeIntervalSince1970: 1_792_600_000), end: Date(timeIntervalSince1970: 1_792_628_800))
    var night: ActiveNight { ActiveNight(key: NightKey(year: 2026, month: 10, day: 21), window: window, litAt: window.start, shipName: "Marigold") }

    @Test func liveActivityNeverClaimsTheShipIsStillSailing() {
        let attributes = NightActivityAttributes(night: night, world: .lighthouse(ships: 3))
        let steady = NightActivitySpeech.summary(attributes: attributes, state: .init(lamp: .steady, voyageEnd: window.end))
        #expect(steady.contains("Marigold"))
        #expect(steady.contains("due in port by"))
        #expect(!steady.contains("sailing"))
        let dark = NightActivitySpeech.summary(attributes: attributes, state: .init(lamp: .dark, voyageEnd: window.end))
        #expect(dark.contains("resting"))
    }

    @MainActor @Test func inAppDescriptionKnowsWhichSideOfArrivalItIs() {
        let before = NightViewCopy.sceneDescription(night: night, lamp: .steady, arrival: window.end, now: window.start)
        let after = NightViewCopy.sceneDescription(night: night, lamp: .steady, arrival: window.end, now: window.end)
        #expect(before.contains("on her way"))
        #expect(after.contains("has reached port"))
    }
}
