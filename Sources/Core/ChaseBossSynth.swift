import AVFoundation
import Foundation

/// Synthesized cues for the chasing boss. Rendered in code like `CitySetPieceSynth`,
/// with its own small `AVAudioEngine` so the shared engine stays untouched. No audio files.
///
/// Playback is a no-op when the engine cannot start (headless simulator, tests).
@MainActor
public final class ChaseBossSynth {
    public static let shared = ChaseBossSynth()

    public enum Cue: String, CaseIterable, Sendable {
        /// The runner has been slow long enough: the boss is about to appear.
        case warning
        /// The boss lands on the roof behind the runner and the chase starts.
        case appear
        /// Looming beat while he is close.
        case closing
        /// The runner pulled away and the boss gave up.
        case gaveUp
        /// The boss caught the runner.
        case caught
    }

    public static let sampleRate: Double = 44_100

    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var voices: [AVAudioPlayerNode] = []
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var prepared = false
    private var running = false
    private var startFailed = false

    public init() {
        format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1)!
    }

    /// Renders every cue. Safe to call more than once. Returns whether playback is possible.
    @discardableResult
    public func prepare() -> Bool {
        if !prepared {
            prepared = true
            for cue in Cue.allCases {
                buffers[cue] = Self.makeBuffer(Self.render(cue), format: format)
            }
        }
        return startIfNeeded()
    }

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx.boss", qos: .userInteractive)

    /// Plays one cue. No-op when the engine is unavailable.
    public func play(_ cue: Cue, volume: Float = 0.85) {
        guard prepare(), let buffer = buffers[cue], !voices.isEmpty else { return }
        let voice = voices.first(where: { !$0.isPlaying }) ?? voices[0]
        let clampedVol = max(0, min(volume, 1))
        Self.sfxQueue.async { [weak engine = self.engine] in
            guard let engine, engine.isRunning, voice.engine === engine else { return }
            voice.stop()
            voice.volume = clampedVol
            voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            voice.play()
        }
    }

    /// Peak absolute sample. Tests use it to prove a cue is not silent.
    public func peak(of cue: Cue) -> Float {
        Self.render(cue).reduce(0) { max($0, abs($1)) }
    }

    private func startIfNeeded() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["VERGE_HEADLESS_AUDIO"] == "1" { return false }
        #endif
        if running, engine.isRunning { return true }
        if startFailed { return false }
        if voices.isEmpty {
            for _ in 0..<3 {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
                voices.append(node)
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            startFailed = true
            return false
        }
        running = true
        for voice in voices { voice.play() }
        return true
    }

    // MARK: - Rendering

    /// Deterministic samples for `cue`.
    public static func render(_ cue: Cue) -> [Float] {
        switch cue {
        case .warning:
            // Three urgent low honks, like an office intercom calling you back.
            var out = silence(0.62)
            for (i, start) in [0.0, 0.2, 0.4].enumerated() {
                tone(&out, start: start, duration: 0.14, freq: i == 2 ? 520 : 392, amp: 0.42, square: true)
            }
            return fade(out)
        case .appear:
            // Heavy landing thud plus a short angry growl.
            var out = silence(0.6)
            sweep(&out, start: 0, duration: 0.22, from: 150, to: 42, amp: 0.8)
            tone(&out, start: 0.12, duration: 0.4, freq: 110, amp: 0.3, square: true, vibrato: 9)
            tone(&out, start: 0.12, duration: 0.4, freq: 165, amp: 0.12, square: true, vibrato: 9)
            return fade(out)
        case .closing:
            // Two fast heartbeat-like thumps.
            var out = silence(0.36)
            sweep(&out, start: 0, duration: 0.12, from: 120, to: 50, amp: 0.7)
            sweep(&out, start: 0.17, duration: 0.12, from: 120, to: 50, amp: 0.6)
            return fade(out)
        case .gaveUp:
            // Descending sigh; the chase is over.
            var out = silence(0.55)
            sweep(&out, start: 0, duration: 0.45, from: 440, to: 180, amp: 0.3)
            sweep(&out, start: 0.05, duration: 0.4, from: 660, to: 270, amp: 0.1)
            return fade(out)
        case .caught:
            // Grab: a sharp slap and a low stamp.
            var out = silence(0.5)
            var rng = ChaseNoise(seed: 0xB055)
            let slapStart = Int(0.0 * sampleRate)
            for i in slapStart..<min(out.count, slapStart + Int(0.05 * sampleRate)) {
                let t = Double(i - slapStart) / sampleRate
                out[i] += rng.white() * Float(exp(-t / 0.012)) * 0.6
            }
            sweep(&out, start: 0.02, duration: 0.35, from: 200, to: 40, amp: 0.8)
            return fade(out)
        }
    }

    private static func makeBuffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(samples.count)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        if let channel = buffer.floatChannelData?[0] {
            for i in 0..<samples.count { channel[i] = samples[i] }
        }
        return buffer
    }

    // MARK: - DSP

    private static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: max(1, Int(seconds * sampleRate)))
    }

    private static func tone(_ out: inout [Float], start: Double, duration: Double, freq: Double, amp: Float, square: Bool, vibrato: Double = 0) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        for i in 0..<length {
            let index = begin + i
            guard index < out.count else { break }
            let t = Double(i) / sampleRate
            let f = freq * (1 + (vibrato > 0 ? 0.04 * sin(2 * .pi * vibrato * t) : 0))
            phase += 2 * .pi * f / sampleRate
            let wave = square ? (sin(phase) >= 0 ? 0.6 : -0.6) + 0.25 * sin(phase) : sin(phase)
            let env = min(1, t / 0.006) * min(1, (duration - t) / 0.02)
            out[index] += Float(wave * env) * amp
        }
    }

    private static func sweep(_ out: inout [Float], start: Double, duration: Double, from: Double, to: Double, amp: Float) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        for i in 0..<length {
            let index = begin + i
            guard index < out.count else { break }
            let t = Double(i) / sampleRate
            phase += 2 * .pi * (from * pow(to / from, t / duration)) / sampleRate
            out[index] += Float(sin(phase) * min(1, t / 0.003) * exp(-t / (duration * 0.45))) * amp
        }
    }

    private static func fade(_ buffer: [Float]) -> [Float] {
        var out = buffer
        let length = min(out.count, Int(0.03 * sampleRate))
        for i in 0..<length { out[out.count - length + i] *= Float(length - i) / Float(length) }
        var peak: Float = 0
        for s in out { peak = max(peak, abs(s)) }
        if peak > 0.9 { for i in 0..<out.count { out[i] *= 0.9 / peak } }
        return out
    }
}

/// Small deterministic noise source for the catch cue.
private struct ChaseNoise {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func white() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(Int32(truncatingIfNeeded: state >> 32)) / Float(Int32.max)
    }
}
