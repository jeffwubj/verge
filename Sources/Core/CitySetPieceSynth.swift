import AVFoundation
import Foundation

/// Synthesized cues for city set pieces and characters.
///
/// These are not part of `SynthAudioEngine.Cue` because that engine was left unchanged.
/// A later integration plays them the same way `AudioManager` plays synth fallbacks:
///
/// ```swift
/// // Once, after AudioManager.warmUp():
/// CitySetPieceSynth.shared.prepare()
///
/// // When the runner enters a set piece:
/// if let cue = CitySetPieceSynth.Cue.enter(for: piece) {
///     CitySetPieceSynth.shared.play(cue)
/// }
/// // Or, to share AudioManager's voice pool and highlight mix, fetch the buffer instead:
/// let buffer = CitySetPieceSynth.shared.nextBuffer(for: .waterFail)
/// ```
///
/// `play` uses this object's own `AVAudioEngine`. If the engine cannot start (headless
/// simulator), play is a no-op. Buffers are mono 44.1 kHz float, rendered once in `prepare()`.
@MainActor
public final class CitySetPieceSynth {
    public static let shared = CitySetPieceSynth()

    public enum Cue: String, CaseIterable, Sendable {
        case enterDownhill
        case enterWater
        case enterCorridor
        case waterFail
        case characterTelegraph
        case characterAttack
        case successfulDodge

        /// The enter cue for a set piece, or nil when the piece has no dedicated enter sound.
        public static func enter(for piece: CitySetPiece) -> Cue? {
            switch piece {
            case .downhill: return .enterDownhill
            case .boat, .pontoon, .canalBoat: return .enterWater
            case .corridor, .interior: return .enterCorridor
            default: return nil
            }
        }

        var variantCount: Int {
            switch self {
            case .characterTelegraph, .characterAttack, .successfulDodge: return 2
            default: return 1
            }
        }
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

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx.setpiece", qos: .userInteractive)

    /// Plays one variant. No-op when the engine is unavailable.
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

    /// Peak absolute sample of the first rendered variant. Used by tests to prove the cue is not silent.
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

    /// Renders one variant to samples. Deterministic for a given cue and variant.
    public static func render(_ cue: Cue, variant: Int) -> [Float] {
        var rng = NoiseRNG(seed: seed(for: cue, variant: variant))
        switch cue {
        case .enterDownhill: return downhill(&rng)
        case .enterWater: return waterEnter(&rng)
        case .enterCorridor: return corridor(&rng)
        case .waterFail: return waterFail(&rng)
        case .characterTelegraph: return telegraph(variant: variant, rng: &rng)
        case .characterAttack: return attack(variant: variant, rng: &rng)
        case .successfulDodge: return dodge(variant: variant, rng: &rng)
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

    /// Downhill: a falling whistle over rising wind, pitch dropping the whole way.
    private static func downhill(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.7)
        sweep(&out, duration: 0.62, from: 720, to: 180, amp: 0.42, decay: 0.5)
        sweep(&out, duration: 0.62, from: 1080, to: 270, amp: 0.12, decay: 0.45)
        var wind = noise(out, rng: &rng)
        bandpass(&wind, low: 400, high: 2400)
        for i in 0..<wind.count {
            let t = Double(i) / sampleRate
            wind[i] *= Float(min(1, t / 0.08) * (0.35 + 0.65 * t / 0.7))
        }
        mix(&out, wind, gain: 0.45)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    /// Water enter: soft lapping plus two hollow drips. Not an alarm; the fail cue is separate.
    private static func waterEnter(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.65)
        var lap = noise(out, rng: &rng)
        lowpass(&lap, cutoff: 900)
        for i in 0..<lap.count {
            let t = Double(i) / sampleRate
            let swell = 0.55 + 0.45 * sin(2 * .pi * 3.2 * t)
            lap[i] *= Float(min(1, t / 0.06) * exp(-t / 0.45) * swell)
        }
        mix(&out, lap, gain: 0.7)
        drip(&out, start: 0.08, freq: 640)
        drip(&out, start: 0.28, freq: 520)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    /// Corridor: a short enclosed tone with two delayed echoes, like a footstep in a hall.
    private static func corridor(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.55)
        let base = rng.range(280, 300)
        for (delay, gain) in [(0.0, 1.0), (0.11, 0.45), (0.22, 0.22)] {
            partial(&out, start: delay, duration: 0.28, freq: base, amp: Float(0.4 * gain), decay: 0.08)
            partial(&out, start: delay, duration: 0.22, freq: base * 2.01, amp: Float(0.12 * gain), decay: 0.05)
        }
        var step = noise(out, rng: &rng)
        bandpass(&step, low: 200, high: 1400)
        envelope(&step, attack: 0.002, decay: 0.04)
        mix(&out, step, gain: 0.35)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Water fail: a heavy splash, then a muffled gulp as the sound goes under.
    private static func waterFail(_ rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.85)
        var splash = noise(out, rng: &rng)
        bandpass(&splash, low: 300, high: 5000)
        envelope(&splash, attack: 0.002, decay: 0.12)
        mix(&out, splash, gain: 0.85)
        sweep(&out, duration: 0.45, from: 180, to: 55, amp: 0.7, decay: 0.18)
        // Underwater: low-passed noise that swells after the splash.
        var under = noise(out, rng: &rng)
        lowpass(&under, cutoff: 420)
        let start = Int(0.18 * sampleRate)
        for i in start..<under.count {
            let t = Double(i - start) / sampleRate
            under[i] *= Float(min(1, t / 0.05) * exp(-t / 0.28))
        }
        for i in 0..<start { under[i] = 0 }
        mix(&out, under, gain: 0.8)
        drip(&out, start: 0.22, freq: 300)
        fadeOut(&out, seconds: 0.1)
        return out
    }

    /// Telegraph: two rising warning blips. High and short so it cuts through footsteps.
    private static func telegraph(variant: Int, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.32)
        let lift = variant == 0 ? 0.0 : 40.0
        blip(&out, start: 0.0, freq: 740 + lift, duration: 0.09)
        blip(&out, start: 0.13, freq: 980 + lift, duration: 0.11)
        _ = rng.next()
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Attack: a hard downward slash and a low thud.
    private static func attack(variant: Int, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.38)
        sweep(&out, duration: 0.16, from: variant == 0 ? 900 : 760, to: 160, amp: 0.35, decay: 0.06)
        sweep(&out, duration: 0.2, from: 140, to: 50, amp: 0.75, decay: 0.07)
        var hit = noise(out, rng: &rng)
        bandpass(&hit, low: 800, high: 4200)
        envelope(&hit, attack: 0.001, decay: 0.03)
        mix(&out, hit, gain: 0.55)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Dodge: one bright upward flick, clearly not the two-blip warning.
    private static func dodge(variant: Int, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.22)
        let from = variant == 0 ? 880.0 : 960.0
        sweep(&out, duration: 0.14, from: from, to: from * 1.8, amp: 0.4, decay: 0.07)
        sweep(&out, duration: 0.12, from: from * 2, to: from * 3.2, amp: 0.1, decay: 0.04)
        _ = rng.next()
        fadeOut(&out, seconds: 0.03)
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

    private static func blip(_ out: inout [Float], start: Double, freq: Double, duration: Double) {
        partial(&out, start: start, duration: duration, freq: freq, amp: 0.45, decay: duration * 0.45)
        partial(&out, start: start, duration: duration, freq: freq * 2, amp: 0.08, decay: duration * 0.25)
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
