import AVFoundation
import Foundation

/// The few sounds Nightstand makes, synthesized in code (no audio files): sums of sine partials
/// with exponential decay, shaped by soft envelopes. Everything sits in D major so the bell,
/// the sunrise pad and the unlock chime belong to one small world.
struct FeelSound: Sendable {
    struct Partial: Sendable {
        /// Seconds after the sound starts.
        var start: Double
        var frequency: Double
        var amplitude: Double
        /// Exponential decay time constant in seconds; 0 sustains (the envelope shapes it).
        var decay: Double
        /// Soft (smoothstep) attack in seconds. A few milliseconds avoids a click.
        var attack: Double
    }

    var partials: [Partial]
    var duration: Double
    /// The whole sound fades out from here to `duration` (cosine-smooth, no clicks).
    var fadeFrom: Double
    var gain: Double

    /// The lamp catches: one warm bell note, A4, ≤ 600 ms, no melody (design brief §5).
    /// Bell-like partials (a hum below, a bright inharmonic shimmer above) that die quickly,
    /// leaving the fundamental to ring.
    static let bell: FeelSound = {
        let f = 440.0
        let shape: [(ratio: Double, amp: Double, decay: Double)] = [
            (0.5, 0.22, 0.42),   // hum
            (1.0, 1.00, 0.28),   // fundamental
            (2.0, 0.32, 0.17),   // octave
            (2.76, 0.16, 0.11),  // bell shimmer (inharmonic)
            (3.0, 0.10, 0.09),
            (4.07, 0.05, 0.06),
        ]
        return FeelSound(partials: shape.map { Partial(start: 0, frequency: f * $0.ratio, amplitude: $0.amp, decay: $0.decay, attack: 0.004) },
                         duration: 0.6, fadeFrom: 0.48, gain: 0.24)
    }()

    /// Sunrise: a soft pad that swells and recedes in under four seconds. Notes of a D add9
    /// chord bloom upward one after another at uneven gaps, so it never sounds metronomic
    /// (after Alto's Odyssey's score, ADA 2018). Each voice has a slightly detuned twin for warmth.
    static let sunrisePad: FeelSound = {
        let chord: [(start: Double, frequency: Double, amp: Double)] = [
            (0.00, 293.66, 0.55),   // D4
            (0.17, 440.00, 0.42),   // A4
            (0.41, 659.26, 0.30),   // E5
            (0.62, 739.99, 0.26),   // F#5
        ]
        var partials: [Partial] = []
        for note in chord {
            for detune in [-0.6, 0.6] {   // Hz: a slow, gentle beating between the twins
                partials.append(Partial(start: note.start, frequency: note.frequency + detune, amplitude: note.amp,
                                        decay: 0, attack: 1.3))
            }
            // A quiet second harmonic gives the pad presence on a phone speaker.
            partials.append(Partial(start: note.start, frequency: note.frequency * 2, amplitude: note.amp * 0.18,
                                    decay: 0, attack: 1.5))
        }
        return FeelSound(partials: partials, duration: 3.8, fadeFrom: 2.1, gain: 0.07)
    }()

    /// Something new was built: a gentle two-note chime, D5 then A5.
    static let chime: FeelSound = {
        let notes: [(start: Double, frequency: Double)] = [(0, 587.33), (0.17, 880.0)]
        var partials: [Partial] = []
        for note in notes {
            partials.append(Partial(start: note.start, frequency: note.frequency, amplitude: 1, decay: 0.5, attack: 0.003))
            partials.append(Partial(start: note.start, frequency: note.frequency * 2, amplitude: 0.18, decay: 0.22, attack: 0.003))
            partials.append(Partial(start: note.start, frequency: note.frequency * 3, amplitude: 0.07, decay: 0.12, attack: 0.003))
        }
        return FeelSound(partials: partials, duration: 1.3, fadeFrom: 0.95, gain: 0.15)
    }()
}

/// Plays `FeelSound`s through one `AVAudioEngine`, each on its own `AVAudioSourceNode`.
///
/// A node's render block owns its voice outright (only the audio thread touches the frame
/// counter), so the render path takes no locks and allocates nothing. Nodes are attached for
/// the length of their sound and detached after; the engine stops once it falls silent so
/// the audio hardware isn't kept awake.
@MainActor
final class FeelSynth {
    static let shared = FeelSynth()

    private let engine = AVAudioEngine()
    private var sessionReady = false
    private var activeVoices = 0
    private var stopTask: Task<Void, Never>?

    // A route change (headphones, AirPlay) stops the engine by itself; `play` restarts it
    // whenever it isn't running, so no configuration-change observer is needed.
    private init() {}

    func play(_ sound: FeelSound) {
        guard prepareSession() else { return }
        let sampleRate = outputSampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        let node = Self.makeNode(format: format, voice: FeelVoice(sound, sampleRate: sampleRate))
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)

        if !engine.isRunning {
            engine.prepare()
            do {
                try engine.start()
            } catch {
                engine.detach(node)
                return
            }
        }

        activeVoices += 1
        stopTask?.cancel()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(sound.duration + 0.2))
            self?.retire(node)
        }
    }

    // MARK: Internals

    /// Built outside the main actor on purpose: the render block runs on the real-time audio
    /// thread and must not inherit (or assert) main-actor isolation.
    nonisolated private static func makeNode(format: AVAudioFormat, voice: FeelVoice) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { isSilence, _, frameCount, bufferList in
            let finished = voice.render(frames: Int(frameCount), into: UnsafeMutableAudioBufferListPointer(bufferList))
            if finished { isSilence.pointee = true }
            return noErr
        }
    }

    private var outputSampleRate: Double {
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        return rate > 0 ? rate : 48_000
    }

    private func retire(_ node: AVAudioSourceNode) {
        engine.disconnectNodeOutput(node)
        engine.detach(node)
        activeVoices = max(0, activeVoices - 1)
        guard activeVoices == 0 else { return }
        stopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled, self.activeVoices == 0 else { return }
            self.engine.stop()
        }
    }

    /// `.ambient`: Nightstand's sounds mix under whatever the player is listening to, never
    /// interrupt it, and respect the silent switch.
    private func prepareSession() -> Bool {
        if sessionReady { return true }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default)
            try session.setActive(true)
            sessionReady = true
        } catch {
            sessionReady = false
        }
        return sessionReady
    }
}

/// One playing sound. Read-only after init except `frame`, which only the render thread advances.
private final class FeelVoice {
    private let partials: [FeelSound.Partial]
    private let sampleRate: Double
    private let totalFrames: Int
    private let fadeFrom: Double
    private let duration: Double
    private let gain: Double
    private var frame = 0

    init(_ sound: FeelSound, sampleRate: Double) {
        partials = sound.partials
        self.sampleRate = sampleRate
        totalFrames = Int(sound.duration * sampleRate)
        fadeFrom = sound.fadeFrom
        duration = sound.duration
        gain = sound.gain
    }

    /// Fills every buffer with the next `frames` samples. Returns true once the sound is over.
    func render(frames: Int, into buffers: UnsafeMutableAudioBufferListPointer) -> Bool {
        let twoPi = 2 * Double.pi
        for i in 0..<frames {
            var sample = 0.0
            if frame < totalFrames {
                let t = Double(frame) / sampleRate
                for p in partials {
                    let local = t - p.start
                    guard local >= 0 else { continue }
                    let attack = p.attack > 0 && local < p.attack ? Self.smoothstep(local / p.attack) : 1
                    let decay = p.decay > 0 ? exp(-local / p.decay) : 1
                    sample += p.amplitude * attack * decay * sin(twoPi * p.frequency * local)
                }
                sample *= gain * envelope(t)
            }
            let value = Float(sample)
            for buffer in buffers {
                buffer.mData?.assumingMemoryBound(to: Float.self)[i] = value
            }
            frame += 1
        }
        return frame >= totalFrames
    }

    private func envelope(_ t: Double) -> Double {
        guard t > fadeFrom else { return 1 }
        let x = min(1, (t - fadeFrom) / max(0.001, duration - fadeFrom))
        return 0.5 * (1 + cos(Double.pi * x))
    }

    private static func smoothstep(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }
}
