import Foundation

/// Sound and haptics for the big moments (code-synthesized audio, Core Haptics).
/// Every call respects the player's Sound / Haptics preferences and Reduce Motion.
/// (Stub — the experience pass implements it. Keep these names.)
@MainActor
enum Feel {
    /// Press-and-hold ramp while lighting the lamp (0…1).
    static func lightingProgress(_ progress: Double) {}
    /// The lamp catches: one warm bell note + transient haptic.
    static func lampLit() {}
    /// Morning reveal: soft pad swell + sunrise haptic.
    static func sunrise() {}
    /// The "While you slept" card lands.
    static func cardLanded() {}
    /// A new world piece settles in.
    static func pieceUnlocked() {}
    /// A light UI tick.
    static func tick() {}
}
