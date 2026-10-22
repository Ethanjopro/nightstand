import Foundation
import NightstandCore

/// What lighting the lamp from an intent (widget button, Shortcuts, Siri) resolved to.
enum LampIntentOutcome: Sendable {
    case lit(shipName: String, wake: Date)
    case alreadyLit(shipName: String)
    case tooEarly(opensAt: Date)
    case alreadyKept
    /// Onboarding hasn't been finished, so there is no schedule of the player's own yet.
    case notSetUp
}

/// The app's side of the "Light the lamp" intent. `LiveActivityIntent`s always run in the app's
/// process (iOS launches it in the background if needed), and the app registers itself in
/// `App.init`, so `current` is set whenever `perform()` runs. In the widget process it stays nil.
@MainActor
protocol LampService: AnyObject {
    func lightLampFromIntent() async throws -> LampIntentOutcome
}

@MainActor
enum LampServiceRegistry {
    static weak var current: LampService?
}

/// URLs the widgets and Live Activity open.
enum DeepLink {
    static let scheme = "nightstand"
    /// Open the app and light the lamp (with the full in-app ceremony).
    static let light = URL(string: "nightstand://light")!
    /// Open the in-app night view.
    static let night = URL(string: "nightstand://night")!
    /// Open the morning summary.
    static let morning = URL(string: "nightstand://morning")!
    /// Open the world view.
    static let world = URL(string: "nightstand://world")!
}
