import SwiftUI

/// Onboarding/settings step that asks for Screen Time permission and lets the player pick which
/// apps and categories count. NEEDS A REAL IPHONE; in the simulator it explains in-app mode instead.
/// (Stub — the detection pass implements it. Keep the type name and initializer.)
struct ScreenTimeSetupView: View {
    /// Called with `true` when Screen Time is authorized and a selection was saved.
    var onFinished: (Bool) -> Void
    var body: some View {
        Button("Continue") { onFinished(false) }
    }
}
