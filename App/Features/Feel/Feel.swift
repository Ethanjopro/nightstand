import Foundation
import UIKit
import NightstandCore

/// Sound and haptics for the big moments (code-synthesized audio, Core Haptics).
/// Every call respects the player's Sound / Haptics preferences and Reduce Motion.
///
/// The palette is deliberately tiny — one bell, one pad, one chime, a few soft taps — so each
/// cue keeps its meaning (design brief §5, after (Not Boring) Habits and Alto's Odyssey).
/// The night itself is silent: nothing here plays while the lamp is burning.
@MainActor
enum Feel {
    /// Press-and-hold ramp while lighting the lamp (0…1).
    /// Call it as the hold fills; 0 (or any value lower than the last) cancels the ramp,
    /// 1 ends it (ignition follows with `lampLit()`).
    static func lightingProgress(_ progress: Double) {
        guard hapticsOn else { return }
        FeelHaptics.shared.ramp(progress, gentle: reduceMotion)
    }

    /// The lamp catches: one warm bell note + transient haptic.
    static func lampLit() {
        if hapticsOn { FeelHaptics.shared.tap(intensity: 0.85, sharpness: 0.35, gentle: reduceMotion) }
        if soundOn { FeelSynth.shared.play(.bell) }
    }

    /// Morning reveal: soft pad swell + sunrise haptic.
    static func sunrise() {
        if hapticsOn { FeelHaptics.shared.tap(intensity: 0.4, sharpness: 0.1, gentle: reduceMotion) }
        if soundOn { FeelSynth.shared.play(.sunrisePad) }
    }

    /// The "While you slept" card lands.
    static func cardLanded() {
        if hapticsOn { FeelHaptics.shared.tap(intensity: 0.5, sharpness: 0.2, gentle: reduceMotion) }
    }

    /// A new world piece settles in.
    static func pieceUnlocked() {
        if hapticsOn { FeelHaptics.shared.tap(intensity: 0.55, sharpness: 0.3, gentle: reduceMotion) }
        if soundOn { FeelSynth.shared.play(.chime) }
    }

    /// A light UI tick.
    static func tick() {
        if hapticsOn { FeelHaptics.shared.tap(intensity: 0.3, sharpness: 0.6, gentle: reduceMotion) }
    }

    /// Warms the haptic engine so the first press of the lamp responds instantly.
    /// Cheap and idempotent; call when a screen with a big moment appears.
    static func prepare() {
        if hapticsOn { FeelHaptics.shared.prepare() }
    }

    /// Whether the player asked the system to reduce motion. Views use the SwiftUI environment
    /// value; this is for code paths outside a view.
    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    // MARK: Preferences

    private static var preferences: Preferences { AppModel.shared.state.preferences }

    private static var hapticsOn: Bool { !isHostingTests && preferences.hapticsEnabled }

    private static let isHostingTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Sound is off when the player turned it off, and always at night: the lamp burns in silence.
    /// Also off while the app is hosting unit tests: a test must never depend on the audio server
    /// (a wedged Simulator audio service makes AVAudioEngine abort the process).
    private static var soundOn: Bool {
        guard !isHostingTests, preferences.soundEnabled else { return false }
        if case .night = AppModel.shared.phase { return false }
        return true
    }
}
