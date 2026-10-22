import AppIntents
import Foundation
import NightstandCore

/// "Light the lamp" — from the in-app button, an interactive widget, Shortcuts or Siri.
/// A `LiveActivityIntent` so it may start the night's Live Activity without opening the app.
struct LightTheLampIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Light the Lamp"
    static let description = IntentDescription("Light the lighthouse lamp for tonight. Put your phone down and the light will guide a ship home.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let service = LampServiceRegistry.current else {
            return .result(dialog: "Open Nightstand to light the lamp.")
        }
        switch try await service.lightLampFromIntent() {
        case .lit(let ship, _):
            return .result(dialog: "The lamp is lit. The \(ship) sets sail. Goodnight.")
        case .alreadyLit(let ship):
            return .result(dialog: "The lamp is already burning for the \(ship).")
        case .tooEarly(let opensAt):
            return .result(dialog: "It's a little early. The lamp can be lit from \(opensAt.formatted(date: .omitted, time: .shortened)).")
        case .alreadyKept:
            return .result(dialog: "The lamp rests until dusk.")
        }
    }
}
