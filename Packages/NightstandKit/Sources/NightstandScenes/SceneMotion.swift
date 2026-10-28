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
}
