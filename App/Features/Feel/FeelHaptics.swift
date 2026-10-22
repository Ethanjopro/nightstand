import CoreHaptics
import Foundation

/// Core Haptics for `Feel`: soft transient taps and the rising ramp under the lamp control.
///
/// Haptics are optional garnish, so every failure is silent: no hardware (the simulator),
/// an engine reset or a player error simply means no buzz.
@MainActor
final class FeelHaptics {
    static let shared = FeelHaptics()

    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var rampPlayer: CHHapticAdvancedPatternPlayer?
    private var lastRampIntensity: Float = -1
    private var lastRampProgress: Double = 0

    /// Under Reduce Motion the sensory feedback is eased too (after Pine Hearts, ADA 2026):
    /// taps are softer and the ramp tops out lower.
    private static let gentleScale: Float = 0.6

    private init() {}

    func prepare() {
        _ = startedEngine()
    }

    /// One soft transient tap.
    func tap(intensity: Float, sharpness: Float, gentle: Bool) {
        guard let engine = startedEngine() else { return }
        let scale = gentle ? Self.gentleScale : 1
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity * scale),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: 0)
        do {
            let player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Haptics are never essential.
        }
    }

    /// The hold-to-light ramp: a low continuous hum whose intensity rises with `progress`,
    /// so the lamp feels like it is gathering itself before it catches.
    func ramp(_ progress: Double, gentle: Bool) {
        let p = min(max(progress, 0), 1)
        // Released early (or finished): let the hum go.
        if p <= 0 || p >= 1 || p < lastRampProgress {
            stopRamp()
            lastRampProgress = p >= 1 ? 0 : p
            if p <= 0 || p >= 1 { return }
        }
        lastRampProgress = p

        if rampPlayer == nil { startRamp() }
        guard let rampPlayer else { return }

        // A soft start that rises faster toward ignition reads as "building".
        let top: Float = gentle ? 0.45 : 0.8
        let intensity = 0.1 + (top - 0.1) * Float(pow(p, 1.6))
        // Sending 60 updates a second is wasteful; small changes aren't felt anyway.
        guard abs(intensity - lastRampIntensity) >= 0.02 else { return }
        lastRampIntensity = intensity
        let parameters = [
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: intensity, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(p) * 0.25, relativeTime: 0),
        ]
        try? rampPlayer.sendParameters(parameters, atTime: CHHapticTimeImmediate)
    }

    // MARK: Internals

    private func startRamp() {
        guard let engine = startedEngine() else { return }
        // Longer than any hold (ignition is at 0.9 s), so the hum never runs out mid-press.
        let hum = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.15),
        ], relativeTime: 0, duration: 3)
        do {
            let player = try engine.makeAdvancedPlayer(with: CHHapticPattern(events: [hum], parameters: []))
            try player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.1, relativeTime: 0)],
                                      atTime: CHHapticTimeImmediate)
            try player.start(atTime: CHHapticTimeImmediate)
            rampPlayer = player
            lastRampIntensity = 0.1
        } catch {
            rampPlayer = nil
        }
    }

    private func stopRamp() {
        try? rampPlayer?.stop(atTime: CHHapticTimeImmediate)
        rampPlayer = nil
        lastRampIntensity = -1
    }

    private func startedEngine() -> CHHapticEngine? {
        guard supported else { return nil }
        if engine == nil {
            guard let created = try? CHHapticEngine() else { return nil }
            created.playsHapticsOnly = true
            // Let the system power the Taptic Engine down between moments.
            created.isAutoShutdownEnabled = true
            created.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.rampPlayer = nil
                    try? self?.engine?.start()
                }
            }
            created.stoppedHandler = { [weak self] _ in
                Task { @MainActor in self?.rampPlayer = nil }
            }
            engine = created
        }
        do {
            try engine?.start()
        } catch {
            return nil
        }
        return engine
    }
}
