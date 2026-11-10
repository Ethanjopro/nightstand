import SwiftUI

/// How lively an animated scene should be. The in-app night spends most of its hours under a dark
/// veil while the player sleeps; there, `.quiet` keeps the painting alive at a few frames a second
/// instead of 10–20, which saves battery over a whole night. Widgets and Live Activities don't
/// animate, so this only affects `.animated` rendering.
public enum SceneMotion: Sendable, Hashable {
    case full
    case quiet

    /// The TimelineView interval for a layer that normally runs every `full` seconds.
    func interval(_ full: TimeInterval, quiet: TimeInterval) -> TimeInterval {
        self == .quiet ? max(full, quiet) : full
    }
}

public extension EnvironmentValues {
    /// Set `.quiet` when nobody is looking (NightView does, under its veil and in Low Power Mode).
    @Entry var sceneMotion: SceneMotion = .full

    /// Edges the night's clock and caption keep clear of, while the painting still fills the
    /// screen: the app's full-screen night passes its safe area, so in landscape the type moves
    /// out from under the Dynamic Island or notch. StandBy, the Lock Screen and widgets lay the
    /// scene out inside the system's own margins and leave this at zero.
    @Entry var sceneTypeInsets: EdgeInsets = EdgeInsets()
}
