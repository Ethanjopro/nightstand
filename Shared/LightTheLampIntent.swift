import AppIntents
import Foundation
import NightstandCore

/// "Light the lamp": from the in-app button, an interactive widget, a Control, Shortcuts or Siri.
///
/// A `LiveActivityIntent`, so iOS runs `perform()` in the *app's* process (launching it in the
/// background if needed) and the app may start the night's Live Activity without opening.
/// The widget extension compiles this type only so `Button(intent:)` and the Control can name it.
///
/// This is bedtime's whole interaction, so it does its work and says one short, warm thing.
/// It never asks the player to do anything at night (the spec's "no nighttime tasks").
struct LightTheLampIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Light the Lamp"
    static let description = IntentDescription(
        "Light the lighthouse lamp for tonight. Put your phone down and the light will guide a ship home.",
        categoryName: "Bedtime"
    )

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Set whenever the app process is running; nil only if this ever executes elsewhere.
        guard let service = LampServiceRegistry.current else {
            return .result(dialog: "Open Nightstand to light the lamp.")
        }

        let outcome: LampIntentOutcome
        do {
            outcome = try await service.lightLampFromIntent()
        } catch {
            // Answer in words rather than surfacing a Shortcuts error banner.
            return .result(dialog: "The lamp wouldn't light just now. Open Nightstand to try again.")
        }

        switch outcome {
        case .lit(let ship, let wake):
            return .result(dialog: "Goodnight. The \(ship) will reach port by \(Self.time(wake)).")
        case .alreadyLit(let ship):
            return .result(dialog: "The lamp is already burning for the \(ship).")
        case .tooEarly(let opensAt):
            return .result(dialog: "It's a little early. The lamp can be lit from \(Self.time(opensAt)).")
        case .alreadyKept:
            return .result(dialog: "The lamp rests until dusk.")
        case .notSetUp:
            return .result(dialog: "Open Nightstand to set up your lamp first.")
        }
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}
