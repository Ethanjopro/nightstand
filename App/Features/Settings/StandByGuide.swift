import Foundation
import NightstandCore

/// How to get the lamp into StandBy, said the same way in onboarding and Settings.
/// StandBy first shows a Live Activity's small view (DECISIONS D-16); one tap fills the screen.
enum StandByGuide {
    struct Step: Hashable {
        let symbol: String
        let text: String
        var detail: String? = nil
    }

    static let steps: [Step] = [
        Step(symbol: "bolt.fill", text: "Charge it."),
        Step(symbol: "iphone.landscape", text: "Turn it on its side."),
        Step(symbol: "hand.tap.fill", text: "Tap the little lamp once.",
             detail: "StandBy shows a small lamp first. One tap fills the screen with the night."),
        Step(symbol: "moon.zzz.fill", text: "Leave it be."),
    ]

    static let turnOn = "StandBy is on in Settings → StandBy."
    static let alwaysOn = "Only iPhones with an always-on display stay lit all night. Others wake with a tap, or when the room brightens."
    static let noStand = "No stand? The lamp works in the app too, anywhere."
    static let widgetTip = "Add the Night Clock widget to StandBy too, for any night the lamp isn't showing."

    /// One calm line before lighting, when lighting now would outlast what StandBy can show.
    /// iOS keeps a Live Activity for about 8 hours.
    static func lightingHint(window: NightWindow, now: Date) -> String? {
        guard NightEngine.standByCutoff(litAt: now, window: window) != nil else { return nil }
        let earliest = NightEngine.earliestAllNightLighting(for: window)
        if earliest > window.start.addingTimeInterval(GameConstants.lateLightingGrace) {
            return "Your night is longer than StandBy's 8 hours. The lamp keeps watch either way."
        }
        return "StandBy shows the lamp for 8 hours. Light it after \(earliest.formatted(date: .omitted, time: .shortened)) to keep it all night."
    }

    /// Said faintly once the lamp is lit early.
    static func cutoffNotice(_ cutoff: Date) -> String {
        "StandBy can show the lamp until \(cutoff.formatted(date: .omitted, time: .shortened)) tonight."
    }
}
