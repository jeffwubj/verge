import AVFoundation
import Foundation

/// Synthesized audio cues for slopes, swimmable water, and subway theatre.
///
/// Mirrors `CitySetPieceSynth`'s `AVAudioEngine` / `AVAudioPCMBuffer` pattern:
/// mono 44.1 kHz Float buffers rendered once in `prepare()`, deterministic per cue,
/// and guarded by `VERGE_HEADLESS_AUDIO=1` in Simulator tests.
@MainActor
public final class TerrainSynth {
    public static let shared = TerrainSynth()

    public enum Cue: String, CaseIterable, Sendable {
        case downhillWind
        case kickerLaunch
        case apexLaunch
        case waterPlunge
        case dolphinLeap
        case waterExit
        case diveSubmerge
        case hydroDash
        case subwayHorn
        case subwayClack
        case steamHiss

        var variantCount: Int { 1 }
    }

    public static let sampleRate: Double = 44_100

    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var voices: [AVAudioPlayerNode] = []
    private var buffers: [Cue: [AVAudioPCMBuffer]] = [:]
    private var cursor: [Cue: Int] = [:]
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
                buffers[cue] = (0..<cue.variantCount).compactMap { variant in
                    Self.makeBuffer(Self.render(cue, variant: variant), format: format)
                }
            }
        }
        return startIfNeeded()
    }

    /// Next rendered buffer for `cue`, cycling variants. Nil only if rendering failed.
    public func nextBuffer(for cue: Cue) -> AVAudioPCMBuffer? {
        prepare()
        guard let list = buffers[cue], !list.isEmpty else { return nil }
        let index = cursor[cue, default: 0]
        cursor[cue] = index &+ 1
        return list[index % list.count]
    }

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx.terrain", qos: .userInteractive)

    /// Plays one variant. No-op when the engine is unavailable or headless audio is set.
    public func play(_ cue: Cue, volume: Float = 0.8) {
        guard prepare(), let buffer = nextBuffer(for: cue), !voices.isEmpty else { return }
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

    /// Peak absolute sample of the first rendered variant.
    public func peak(of cue: Cue) -> Float {
        prepare()
        guard let buffer = buffers[cue]?.first, let channel = buffer.floatChannelData?[0] else { return 0 }
        var peak: Float = 0
        for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(channel[i])) }
        return peak
    }

    public func frameCount(of cue: Cue) -> Int {
        prepare()
        return Int(buffers[cue]?.first?.frameLength ?? 0)
    }

    private func startIfNeeded() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["VERGE_HEADLESS_AUDIO"] == "1" { return false }
        #endif
        if running, engine.isRunning { return true }
        if startFailed { return false }
        if voices.isEmpty {
            for _ in 0..<6 {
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

    /// Renders one variant to deterministic mono Float samples.
    public static func render(_ cue: Cue, variant: Int = 0) -> [Float] {
        var rng = NoiseRNG(seed: seed(for: cue, variant: variant))
        switch cue {
        case .downhillWind: return downhillWind(&rng)
        case .kickerLaunch: return kickerLaunch(&rng)
        case .apexLaunch: return apexLaunch(&rng)
        case .waterPlunge: return waterPlunge(&rng)
        case .dolphinLeap: return dolphinLeap(&rng)
        case .waterExit: return waterExit(&rng)
        case .diveSubmerge: return diveSubmerge(&rng)
        case .hydroDash: return hydroDash(&rng)
        case .subwayHorn: return subwayHorn(&rng)
        case .subwayClack: return subwayClack(&rng)
        case .steamHiss: return steamHiss(&rng)
        }
    }

    private static func seed(for cue: Cue, variant: Int) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in cue.rawValue.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return hash &+ UInt64(variant) &* 0x9E37_79B9
    }

    /// Rising airy bandpass noise rush.
    private static func downhillWind(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.65)
        var rush = noise(out, rng: &rng)
        bandpass(&rush, low: 450, high: 2600)
        for i in 0..<rush.count {
            let t = Double(i) / sampleRate
            let frac = t / 0.65
            rush[i] *= Float(min(1, t / 0.08) * (0.25 + 0.75 * frac))
        }
        mix(&out, rush, gain: 0.9)
        sweep(&out, duration: 0.6, from: 260, to: 680, amp: 0.16, decay: 0.55)
        fadeOut(&out, seconds: 0.07)
        return out
    }

    /// Punchy upward spring/sweep pop.
    private static func kickerLaunch(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.28)
        sweep(&out, duration: 0.22, from: 190, to: 840, amp: 0.62, decay: 0.14)
        sweep(&out, duration: 0.16, from: 380, to: 1400, amp: 0.26, decay: 0.09)
        var pop = noise(out, rng: &rng)
        bandpass(&pop, low: 900, high: 3600)
        envelope(&pop, attack: 0.001, decay: 0.025)
        mix(&out, pop, gain: 0.45)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Bright triumphant chordal lift.
    private static func apexLaunch(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.55)
        // Major triad + octave shimmer.
        for (freq, amp) in [(523.25, 0.32), (659.25, 0.26), (783.99, 0.24), (1046.50, 0.18)] {
            sweep(&out, duration: 0.48, from: freq * 0.94, to: freq * 1.03, amp: Float(amp), decay: 0.28)
        }
        var sparkle = noise(out, rng: &rng)
        highpass(&sparkle, cutoff: 3200)
        envelope(&sparkle, attack: 0.004, decay: 0.12)
        mix(&out, sparkle, gain: 0.18)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    /// Deep splash transient + bubbling lowpass tail.
    private static func waterPlunge(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.75)
        var splash = noise(out, rng: &rng)
        bandpass(&splash, low: 280, high: 4600)
        envelope(&splash, attack: 0.002, decay: 0.11)
        mix(&out, splash, gain: 0.85)
        sweep(&out, duration: 0.34, from: 220, to: 62, amp: 0.65, decay: 0.16)

        var bubble = noise(out, rng: &rng)
        lowpass(&bubble, cutoff: 520)
        for i in 0..<bubble.count {
            let t = Double(i) / sampleRate
            let wobble = 0.55 + 0.45 * sin(2 * .pi * 11.0 * t)
            bubble[i] *= Float(min(1, t / 0.05) * exp(-t / 0.36) * wobble)
        }
        mix(&out, bubble, gain: 0.6)
        drip(&out, start: 0.18, freq: 380)
        drip(&out, start: 0.30, freq: 520)
        fadeOut(&out, seconds: 0.09)
        return out
    }

    /// Crisp water pop + upward pitch chirp.
    private static func dolphinLeap(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.32)
        sweep(&out, duration: 0.22, from: 420, to: 1320, amp: 0.48, decay: 0.14)
        drip(&out, start: 0.0, freq: 540)
        var spray = noise(out, rng: &rng)
        bandpass(&spray, low: 1000, high: 4500)
        envelope(&spray, attack: 0.002, decay: 0.045)
        mix(&out, spray, gain: 0.45)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Light shake-off splash.
    private static func waterExit(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.30)
        var spray = noise(out, rng: &rng)
        bandpass(&spray, low: 650, high: 4200)
        envelope(&spray, attack: 0.002, decay: 0.075)
        mix(&out, spray, gain: 0.72)
        drip(&out, start: 0.06, freq: 660)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Quick downward lowpass muffle sweep.
    private static func diveSubmerge(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.28)
        sweep(&out, duration: 0.24, from: 440, to: 110, amp: 0.5, decay: 0.15)
        var muffle = noise(out, rng: &rng)
        lowpass(&muffle, cutoff: 420)
        envelope(&muffle, attack: 0.005, decay: 0.12)
        mix(&out, muffle, gain: 0.65)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// High-pressure jet spray hiss + sub thump.
    private static func hydroDash(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.36)
        sweep(&out, duration: 0.18, from: 130, to: 48, amp: 0.75, decay: 0.08)
        var jet = noise(out, rng: &rng)
        bandpass(&jet, low: 1100, high: 5200)
        envelope(&jet, attack: 0.004, decay: 0.18)
        mix(&out, jet, gain: 0.8)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Classic NYC gritty double-tone minor-third horn telegraph.
    private static func subwayHorn(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.75)
        // Minor third interval (D#4 + F#4 ≈ 311 Hz & 370 Hz) with odd brassy harmonics.
        let freqs = [311.13, 369.99]
        for (start, duration) in [(0.0, 0.28), (0.34, 0.36)] {
            for base in freqs {
                partial(&out, start: start, duration: duration, freq: base, amp: 0.24, decay: duration * 1.4)
                partial(&out, start: start, duration: duration, freq: base * 2.0, amp: 0.09, decay: duration * 1.1)
                partial(&out, start: start, duration: duration, freq: base * 3.0, amp: 0.06, decay: duration * 0.9)
            }
        }
        // Soft gritty air hiss for horn realism.
        var grit = noise(out, rng: &rng)
        bandpass(&grit, low: 500, high: 1900)
        for i in 0..<grit.count {
            let t = Double(i) / sampleRate
            let on = (t < 0.28) || (t >= 0.34 && t < 0.70)
            grit[i] *= on ? 0.12 : 0.0
        }
        mix(&out, grit, gain: 1.0)
        fadeOut(&out, seconds: 0.06)
        return out
    }

    /// Rhythmic steel rail "ka-chunk" impact.
    private static func subwayClack(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.28)
        for (start, freq, amp) in [(0.0, 150.0, Float(0.6)), (0.11, 118.0, Float(0.72))] {
            partial(&out, start: start, duration: 0.08, freq: freq, amp: amp, decay: 0.03)
            partial(&out, start: start, duration: 0.05, freq: freq * 3.4, amp: amp * 0.28, decay: 0.018)
        }
        var metallic = noise(out, rng: &rng)
        bandpass(&metallic, low: 1400, high: 4800)
        for i in 0..<metallic.count {
            let t = Double(i) / sampleRate
            let env1 = exp(-t / 0.015)
            let env2 = t >= 0.11 ? exp(-(t - 0.11) / 0.018) : 0.0
            metallic[i] *= Float(env1 + env2)
        }
        mix(&out, metallic, gain: 0.45)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Short airy steam burst.
    private static func steamHiss(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.38)
        var hiss = noise(out, rng: &rng)
        bandpass(&hiss, low: 1800, high: 6500)
        envelope(&hiss, attack: 0.012, decay: 0.14)
        mix(&out, hiss, gain: 0.85)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    // MARK: - Buffer

    private static func makeBuffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(samples.count)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        var peak: Float = 0
        for sample in samples { peak = max(peak, abs(sample)) }
        let scale: Float = peak > 0.95 ? 0.95 / peak : 1
        if let channel = buffer.floatChannelData?[0] {
            for i in 0..<samples.count { channel[i] = samples[i] * scale }
        }
        return buffer
    }

    // MARK: - DSP

    private static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: max(1, Int(seconds * sampleRate)))
    }

    private static func noise(_ like: [Float], rng: inout NoiseRNG) -> [Float] {
        var out = [Float](repeating: 0, count: like.count)
        for i in 0..<out.count { out[i] = rng.white() }
        return out
    }

    private static func mix(_ target: inout [Float], _ source: [Float], gain: Float) {
        for i in 0..<min(target.count, source.count) { target[i] += source[i] * gain }
    }

    private static func sweep(_ out: inout [Float], duration: Double, from: Double, to: Double, amp: Float, decay: Double) {
        let length = min(out.count, Int(duration * sampleRate))
        var phase = 0.0
        for i in 0..<length {
            let t = Double(i) / sampleRate
            let freq = from * pow(to / from, t / duration)
            phase += 2 * .pi * freq / sampleRate
            let env = min(1, t / 0.004) * exp(-t / decay)
            out[i] += Float(sin(phase) * env) * amp
        }
    }

    private static func partial(_ out: inout [Float], start: Double, duration: Double, freq: Double, amp: Float, decay: Double) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        for i in 0..<length {
            let index = begin + i
            guard index >= 0, index < out.count else { continue }
            let t = Double(i) / sampleRate
            phase += 2 * .pi * freq / sampleRate
            out[index] += Float(sin(phase) * min(1, t / 0.002) * exp(-t / decay)) * amp
        }
    }

    private static func drip(_ out: inout [Float], start: Double, freq: Double) {
        let begin = Int(start * sampleRate)
        let length = Int(0.12 * sampleRate)
        var phase = 0.0
        for i in 0..<length {
            let index = begin + i
            guard index < out.count else { break }
            let t = Double(i) / sampleRate
            let f = freq * (1 + 1.6 * t / 0.12)
            phase += 2 * .pi * f / sampleRate
            out[index] += Float(sin(phase) * exp(-t / 0.035)) * 0.28
        }
    }

    private static func envelope(_ buffer: inout [Float], attack: Double, decay: Double) {
        for i in 0..<buffer.count {
            let t = Double(i) / sampleRate
            buffer[i] *= Float(min(1, t / max(attack, 0.0005)) * exp(-t / decay))
        }
    }

    private static func lowpass(_ buffer: inout [Float], cutoff: Double) {
        let alpha = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
        var state: Float = 0
        for i in 0..<buffer.count {
            state += alpha * (buffer[i] - state)
            buffer[i] = state
        }
    }

    private static func highpass(_ buffer: inout [Float], cutoff: Double) {
        var low = buffer
        lowpass(&low, cutoff: cutoff)
        for i in 0..<buffer.count { buffer[i] -= low[i] }
    }

    private static func bandpass(_ buffer: inout [Float], low: Double, high: Double) {
        highpass(&buffer, cutoff: low)
        lowpass(&buffer, cutoff: high)
    }

    private static func fadeOut(_ buffer: inout [Float], seconds: Double) {
        let length = min(buffer.count, Int(seconds * sampleRate))
        guard length > 0 else { return }
        for i in 0..<length {
            buffer[buffer.count - length + i] *= Float(length - i) / Float(length)
        }
    }
}
