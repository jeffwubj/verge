import AVFoundation
import Foundation

/// Original procedural audio for Verge.
///
/// Every cue and music bed here is synthesized from oscillators and noise at
/// runtime; nothing is loaded from disk. `AudioManager` falls back to this
/// engine whenever the matching bundled `.caf` / `.m4a` is absent, so a fresh
/// clone with no `BundleAssets` still has a full soundscape.
///
/// Short cues are rendered once into PCM buffers during `prepare()` and played
/// through a pool of `AVAudioPlayerNode`s. Music beds are rendered per track
/// (title and gameplay arrangements) and looped on a dedicated player node.
///
/// All engine failures are soft: if `AVAudioEngine` cannot start (for example
/// on a headless simulator) the engine reports `isRunning == false` and every
/// play call becomes a no-op instead of crashing.
@MainActor
public final class SynthAudioEngine {

    // MARK: - Public types

    /// Every synthesized cue. Names mirror the `AudioManager` play methods.
    public enum Cue: String, CaseIterable, Sendable {
        case footstepRoof
        case footstepCrane
        case jump
        case doubleJump
        case slide
        case perfect
        case abilityPickup
        case dash
        case stumble
        case wallHit
        case glassShatter
        case obstacleHit
        case flap
        case bombPre
        case bombLaunch
        case bombExplode
        case bombHit
        case crumble
        case giantLeg
        case giantLegRelease
        case flyby

        /// Buffers rendered per cue so repeats do not sound identical.
        var variantCount: Int {
            switch self {
            case .footstepRoof, .footstepCrane, .flap, .glassShatter: return 4
            case .jump, .obstacleHit, .crumble, .flyby, .stumble: return 3
            default: return 2
            }
        }
    }

    /// Snapshot of the music beat clock, readable at any time.
    public struct BeatPhase: Sendable {
        /// Track tempo in beats per minute (0 while no synth music plays).
        public let bpm: Double
        /// Whole beats elapsed since the current bed started.
        public let beatIndex: Int
        /// Position inside the current beat, `0..<1`.
        public let phase: Double
        /// Position inside the current 4-beat bar, `0..<1`.
        public let barPhase: Double
        /// Seconds since the current bed started.
        public let elapsed: Double
        /// True while a synth bed is scheduled and not paused.
        public let isPlaying: Bool

        public static let idle = BeatPhase(bpm: 0, beatIndex: 0, phase: 0, barPhase: 0, elapsed: 0, isPlaying: false)
    }

    /// Delivered on the main actor at every beat boundary of the playing bed.
    public typealias BeatHandler = @MainActor (_ beatIndex: Int, _ phase: BeatPhase) -> Void

    // MARK: - Configuration

    private static let sampleRate: Double = 44_100
    private static let voiceCount = 12
    private static let musicVolume: Float = 0.55

    // MARK: - State

    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var voices: [AVAudioPlayerNode] = []
    private var voiceCursor = 0
    private var voiceBusyUntil: [CFTimeInterval] = []
    private let musicNode = AVAudioPlayerNode()

    private var cueBuffers: [Cue: [AVAudioPCMBuffer]] = [:]
    private var cueCursor: [Cue: Int] = [:]
    private var musicBuffers: [String: AVAudioPCMBuffer] = [:]

    private var didPrepare = false
    /// True once `AVAudioEngine.start()` succeeded. False means silent no-op mode.
    public private(set) var isRunning = false
    /// Set after a failed start so we do not retry (and log) every cue.
    private var startFailed = false

    private var isMuted = false
    private var currentBedKey: String?
    private var currentBPM: Double = 0
    private var musicPaused = false
    private var musicStartedAt: CFTimeInterval = 0
    private var musicElapsedBeforePause: Double = 0
    private var lastBeatIndex = -1
    private var beatTask: Task<Void, Never>?

    /// Optional callback fired on each beat of the synth music bed.
    public var onBeat: BeatHandler?

    public init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1)!
    }

    // MARK: - Lifecycle

    /// Renders every cue buffer and starts the engine. Safe to call repeatedly.
    /// Returns true when the engine is running and playback is possible.
    @discardableResult
    public func prepare() -> Bool {
        if !didPrepare {
            didPrepare = true
            renderAllCues()
            // Verification hook: `VERGE_SYNTH_SELFTEST=1` renders every music bed up front.
            if ProcessInfo.processInfo.environment["VERGE_SYNTH_SELFTEST"] == "1" {
                for track in MusicTrack.allCases {
                    for isTitle in [true, false] {
                        let key = Self.bedKey(track: track, isTitle: isTitle)
                        if musicBuffers[key] == nil, let buffer = renderMusicBed(track: track, isTitle: isTitle) {
                            musicBuffers[key] = buffer
                        }
                    }
                }
            }
        }
        return startEngineIfNeeded()
    }

    private func startEngineIfNeeded() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["VERGE_HEADLESS_AUDIO"] == "1" { return false }
        #endif
        if isRunning { return true }
        if startFailed { return false }

        if voices.isEmpty {
            for _ in 0..<Self.voiceCount {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
                voices.append(node)
                voiceBusyUntil.append(0)
            }
            engine.attach(musicNode)
            engine.connect(musicNode, to: engine.mainMixerNode, format: format)
        }

        engine.mainMixerNode.outputVolume = isMuted ? 0 : 1
        engine.prepare()
        do {
            try engine.start()
        } catch {
            startFailed = true
            isRunning = false
            #if DEBUG
            print("[SynthAudioEngine] engine start failed, audio disabled: \(error.localizedDescription)")
            #endif
            return false
        }
        isRunning = true
        for voice in voices { voice.play() }
        return true
    }

    /// Silences or restores all synth output. Music keeps its place while muted.
    public func setMuted(_ muted: Bool) {
        isMuted = muted
        guard isRunning else { return }
        engine.mainMixerNode.outputVolume = muted ? 0 : 1
    }

    // MARK: - Cues

    /// Plays one variant of `cue`. No-op while muted or when the engine is unavailable.
    public func play(_ cue: Cue, volume: Float = 0.75) {
        guard !isMuted else { return }
        guard prepare(), let buffers = cueBuffers[cue], !buffers.isEmpty else { return }

        let cursor = cueCursor[cue, default: 0]
        cueCursor[cue] = cursor &+ 1
        let buffer = buffers[cursor % buffers.count]

        let index = acquireVoice()
        let voice = voices[index]
        voice.stop()
        voice.volume = max(0, min(volume, 1))
        voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        voice.play()
        let duration = Double(buffer.frameLength) / Self.sampleRate
        voiceBusyUntil[index] = CACurrentMediaTime() + duration
    }

    /// The next rendered variant of `cue`, cycling through variants like `play(_:)`.
    /// `AudioManager` plays these on its own engine so every sound shares one mix.
    public func nextCueBuffer(_ cue: Cue) -> AVAudioPCMBuffer? {
        guard prepare(), let buffers = cueBuffers[cue], !buffers.isEmpty else { return nil }
        let cursor = cueCursor[cue, default: 0]
        cueCursor[cue] = cursor &+ 1
        return buffers[cursor % buffers.count]
    }

    /// The rendered looping bed for `track`, rendering it on first use.
    public func musicBedBuffer(track: MusicTrack, isTitle: Bool) -> AVAudioPCMBuffer? {
        guard prepare() else { return nil }
        let key = Self.bedKey(track: track, isTitle: isTitle)
        if let cached = musicBuffers[key] { return cached }
        guard let rendered = renderMusicBed(track: track, isTitle: isTitle) else { return nil }
        musicBuffers[key] = rendered
        return rendered
    }

    /// Volume the synth bed plays at, so beds moved to another engine sound the same.
    public static var bedVolume: Float { musicVolume }

    /// Number of rendered buffers for a cue (0 before `prepare()`).
    public func renderedBufferCount(for cue: Cue) -> Int {
        cueBuffers[cue]?.count ?? 0
    }

    private func acquireVoice() -> Int {
        let now = CACurrentMediaTime()
        if let idle = voiceBusyUntil.firstIndex(where: { $0 <= now }) {
            return idle
        }
        // All voices busy: steal the one that finishes soonest.
        var best = 0
        for i in 1..<voiceBusyUntil.count where voiceBusyUntil[i] < voiceBusyUntil[best] {
            best = i
        }
        voiceCursor = best
        return best
    }

    // MARK: - Music

    /// Starts (or restarts) the looping bed for `track`. `isTitle` selects the
    /// sparse menu arrangement; otherwise the driving gameplay arrangement plays.
    public func playMusic(track: MusicTrack, isTitle: Bool) {
        let key = Self.bedKey(track: track, isTitle: isTitle)
        if currentBedKey == key, isRunning {
            musicPaused = false
            if !musicNode.isPlaying { resumeMusicClock(); musicNode.play() }
            return
        }

        guard prepare() else { return }

        let buffer: AVAudioPCMBuffer
        if let cached = musicBuffers[key] {
            buffer = cached
        } else {
            guard let rendered = renderMusicBed(track: track, isTitle: isTitle) else { return }
            musicBuffers[key] = rendered
            buffer = rendered
        }

        musicNode.stop()
        musicNode.volume = Self.musicVolume
        musicNode.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        musicNode.play()

        currentBedKey = key
        currentBPM = Self.tempo(for: track, isTitle: isTitle)
        musicPaused = false
        musicElapsedBeforePause = 0
        musicStartedAt = CACurrentMediaTime()
        lastBeatIndex = -1
        startBeatTask()
    }

    public func pauseMusic() {
        guard currentBedKey != nil, !musicPaused else { return }
        musicPaused = true
        musicElapsedBeforePause = currentElapsed()
        if isRunning { musicNode.pause() }
    }

    public func resumeMusic() {
        guard currentBedKey != nil, musicPaused else { return }
        musicPaused = false
        resumeMusicClock()
        if isRunning, prepare() { musicNode.play() }
    }

    public func stopMusic() {
        beatTask?.cancel()
        beatTask = nil
        if isRunning { musicNode.stop() }
        currentBedKey = nil
        currentBPM = 0
        musicPaused = false
        musicElapsedBeforePause = 0
        lastBeatIndex = -1
    }

    /// True while a synth bed is current (playing or paused).
    public var isMusicActive: Bool { currentBedKey != nil }

    /// Current beat clock snapshot. `.idle` when no synth bed is active.
    public var beatPhase: BeatPhase {
        guard currentBedKey != nil, currentBPM > 0 else { return .idle }
        let elapsed = currentElapsed()
        let beats = elapsed * currentBPM / 60
        let beatIndex = Int(beats.rounded(.down))
        let phase = beats - Double(beatIndex)
        let barPhase = (beats / 4).truncatingRemainder(dividingBy: 1)
        return BeatPhase(
            bpm: currentBPM,
            beatIndex: beatIndex,
            phase: phase,
            barPhase: barPhase < 0 ? barPhase + 1 : barPhase,
            elapsed: elapsed,
            isPlaying: !musicPaused
        )
    }

    private func currentElapsed() -> Double {
        if musicPaused { return musicElapsedBeforePause }
        return musicElapsedBeforePause + (CACurrentMediaTime() - musicStartedAt)
    }

    private func resumeMusicClock() {
        musicStartedAt = CACurrentMediaTime()
    }

    private func startBeatTask() {
        beatTask?.cancel()
        beatTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000)
                guard let self, !Task.isCancelled else { return }
                self.pollBeat()
            }
        }
    }

    private func pollBeat() {
        guard currentBedKey != nil, !musicPaused else { return }
        let snapshot = beatPhase
        guard snapshot.beatIndex != lastBeatIndex else { return }
        lastBeatIndex = snapshot.beatIndex
        #if DEBUG
        // One line per bed start so a headless run can confirm the clock advances.
        if snapshot.beatIndex == 1, let key = currentBedKey {
            print(String(format: "[SynthAudioEngine] beat clock running for %@ bpm=%.2f", key, snapshot.bpm))
        }
        #endif
        onBeat?(snapshot.beatIndex, snapshot)
    }

    private static func bedKey(track: MusicTrack, isTitle: Bool) -> String {
        "\(track.rawValue)-\(isTitle ? "title" : "game")"
    }

    /// Tempo for each bed, snapped to a whole number of samples per beat so the
    /// beat clock stays aligned with the rendered loop. Gameplay runs faster than the menu.
    public static func tempo(for track: MusicTrack, isTitle: Bool) -> Double {
        let nominal: Double
        switch (track, isTitle) {
        case (.run, true): nominal = 84
        case (.run, false): nominal = 112
        case (.daringescape, true): nominal = 96
        case (.daringescape, false): nominal = 132
        case (.machrunner, true): nominal = 100
        case (.machrunner, false): nominal = 140
        }
        let samplesPerBeat = (60.0 / nominal * sampleRate).rounded()
        return 60.0 * sampleRate / samplesPerBeat
    }

    // MARK: - Cue rendering

    private func renderAllCues() {
        var report: [String] = []
        for cue in Cue.allCases {
            var buffers: [AVAudioPCMBuffer] = []
            var peak: Float = 0
            for variant in 0..<cue.variantCount {
                var rng = NoiseRNG(seed: UInt64(cue.rawValue.utf8.reduce(0) { $0 &+ UInt32($1) }) &* 7919 &+ UInt64(variant) &* 104_729 &+ 1)
                let samples = Self.renderCue(cue, variant: variant, rng: &rng)
                peak = max(peak, samples.reduce(0) { max($0, abs($1)) })
                if let buffer = makeBuffer(samples) {
                    buffers.append(buffer)
                }
            }
            cueBuffers[cue] = buffers
            let frames = buffers.first?.frameLength ?? 0
            report.append(String(format: "%@=%dx%df@%.2f", cue.rawValue, buffers.count, frames, peak))
        }
        #if DEBUG
        print("[SynthAudioEngine] rendered \(Cue.allCases.count) synth cues: \(report.joined(separator: " "))")
        #endif
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(samples.count)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        // Leave a little headroom so stacked layers do not hard-clip.
        var peak: Float = 0
        for sample in samples { peak = max(peak, abs(sample)) }
        let scale: Float = peak > 0.95 ? 0.95 / peak : 1
        if let channel = buffer.floatChannelData?[0] {
            for i in 0..<samples.count {
                channel[i] = samples[i] * scale
            }
        }
        return buffer
    }

    private static func renderCue(_ cue: Cue, variant: Int, rng: inout NoiseRNG) -> [Float] {
        switch cue {
        case .footstepRoof: return footstep(metallic: false, rng: &rng)
        case .footstepCrane: return footstep(metallic: true, rng: &rng)
        case .jump: return jump(rng: &rng)
        case .doubleJump: return doubleJump(rng: &rng)
        case .slide: return slide(rng: &rng)
        case .perfect: return perfect(rng: &rng)
        case .abilityPickup: return abilityPickup(rng: &rng)
        case .dash: return dash(rng: &rng)
        case .stumble: return stumble(rng: &rng)
        case .wallHit: return wallHit(rng: &rng)
        case .glassShatter: return glassShatter(rng: &rng)
        case .obstacleHit: return obstacleHit(rng: &rng)
        case .flap: return flap(rng: &rng)
        case .bombPre: return bombPre(rng: &rng)
        case .bombLaunch: return bombLaunch(rng: &rng)
        case .bombExplode: return bombExplode(rng: &rng)
        case .bombHit: return bombHit(rng: &rng)
        case .crumble: return crumble(rng: &rng)
        case .giantLeg: return giantLeg(rng: &rng)
        case .giantLegRelease: return giantLegRelease(rng: &rng)
        case .flyby: return flyby(rng: &rng)
        }
    }

    // MARK: Cue voices

    /// Short filtered noise burst over a low thump. Roof is a dull concrete tap;
    /// crane adds ringing metallic partials.
    private static func footstep(metallic: Bool, rng: inout NoiseRNG) -> [Float] {
        let duration = metallic ? 0.13 : 0.09
        var out = silence(duration)
        let thumpFreq = metallic ? rng.range(150, 175) : rng.range(95, 115)
        addSineSweep(&out, start: 0, duration: 0.06, freqStart: thumpFreq * 1.4, freqEnd: thumpFreq, amplitude: metallic ? 0.35 : 0.5, decay: 0.018)

        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        if metallic {
            bandpass(&noise, lowCut: 1800, highCut: 6500)
            applyEnvelope(&noise, attack: 0.001, decay: 0.022)
            mix(&out, noise, gain: 0.55)
            let base = rng.range(1150, 1450)
            let partials: [(ratio: Double, amp: Float)] = [(1.0, 0.16), (2.37, 0.11), (3.91, 0.07)]
            for partial in partials {
                addPartial(&out, start: 0, duration: duration, freq: base * partial.ratio, amplitude: partial.amp, decay: 0.035)
            }
        } else {
            bandpass(&noise, lowCut: 500, highCut: 2800)
            applyEnvelope(&noise, attack: 0.001, decay: 0.014)
            mix(&out, noise, gain: 0.7)
        }
        fadeOut(&out, seconds: 0.01)
        return out
    }

    /// Rising sine sweep with a breath of noise.
    private static func jump(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.2)
        let f0 = rng.range(290, 320)
        addSineSweep(&out, start: 0, duration: 0.18, freqStart: f0, freqEnd: f0 * 2.1, amplitude: 0.55, decay: 0.09, attack: 0.004)
        addSineSweep(&out, start: 0, duration: 0.18, freqStart: f0 * 2, freqEnd: f0 * 4.2, amplitude: 0.12, decay: 0.06, attack: 0.004)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 1200, highCut: 4000)
        applyEnvelope(&noise, attack: 0.003, decay: 0.03)
        mix(&out, noise, gain: 0.18)
        fadeOut(&out, seconds: 0.02)
        return out
    }

    /// Higher, quicker sweep with an added fifth for a "second wind" feel.
    private static func doubleJump(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.22)
        let f0 = rng.range(430, 460)
        addSineSweep(&out, start: 0, duration: 0.2, freqStart: f0, freqEnd: f0 * 1.9, amplitude: 0.45, decay: 0.1, attack: 0.003)
        addSineSweep(&out, start: 0.01, duration: 0.19, freqStart: f0 * 1.5, freqEnd: f0 * 2.85, amplitude: 0.22, decay: 0.08, attack: 0.003)
        addSineSweep(&out, start: 0, duration: 0.2, freqStart: f0 * 3, freqEnd: f0 * 5.7, amplitude: 0.08, decay: 0.05, attack: 0.003)
        fadeOut(&out, seconds: 0.02)
        return out
    }

    /// Low-passed noise scrape with a slow swell and gritty amplitude wobble.
    private static func slide(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.38)
        for i in 0..<out.count { out[i] = rng.white() }
        lowpass(&out, cutoff: rng.range(900, 1200))
        lowpass(&out, cutoff: 1400)
        let wobbleRate = rng.range(28, 36)
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let swell = min(1, t / 0.05) * exp(-max(0, t - 0.12) / 0.12)
            let wobble = 0.75 + 0.25 * sin(2 * .pi * wobbleRate * t)
            out[i] *= Float(swell * wobble) * 0.9
        }
        addSineSweep(&out, start: 0, duration: 0.3, freqStart: 140, freqEnd: 90, amplitude: 0.18, decay: 0.15, attack: 0.02)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Bright two-note chime a fifth apart with octave shimmer.
    private static func perfect(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.55)
        let root = 1318.5 * rng.range(0.995, 1.005) // E6
        let fifth = root * 1.4983
        addBell(&out, start: 0, duration: 0.4, freq: root, amplitude: 0.4, decay: 0.16)
        addBell(&out, start: 0.07, duration: 0.48, freq: fifth, amplitude: 0.42, decay: 0.2)
        addBell(&out, start: 0.07, duration: 0.4, freq: fifth * 2, amplitude: 0.12, decay: 0.12)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Three ascending notes with a soft octave shimmer, distinct from the perfect-jump cue.
    private static func abilityPickup(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        let root = 523.25 * rng.range(0.998, 1.002)
        addBell(&out, start: 0, duration: 0.22, freq: root, amplitude: 0.36, decay: 0.09)
        addBell(&out, start: 0.06, duration: 0.24, freq: root * 1.5, amplitude: 0.35, decay: 0.10)
        addBell(&out, start: 0.12, duration: 0.30, freq: root * 2, amplitude: 0.44, decay: 0.13)
        addBell(&out, start: 0.12, duration: 0.25, freq: root * 4, amplitude: 0.09, decay: 0.09)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Sub-bass punch followed by a band-passed noise whoosh.
    private static func dash(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        addSineSweep(&out, start: 0, duration: 0.16, freqStart: 160, freqEnd: 48, amplitude: 0.8, decay: 0.06, attack: 0.002)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 600, highCut: 5200)
        for i in 0..<noise.count {
            let t = Double(i) / sampleRate
            let env = min(1, t / 0.04) * exp(-max(0, t - 0.08) / 0.13)
            noise[i] *= Float(env)
        }
        mix(&out, noise, gain: 0.55)
        addSineSweep(&out, start: 0.02, duration: 0.3, freqStart: 700, freqEnd: 1800, amplitude: 0.08, decay: 0.2, attack: 0.03)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Body thud plus a short scuffing scrape.
    private static func stumble(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.3)
        addSineSweep(&out, start: 0, duration: 0.12, freqStart: 130, freqEnd: 70, amplitude: 0.7, decay: 0.04)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 300, highCut: 2200)
        let scrapeStart = Int(0.05 * sampleRate)
        for i in 0..<noise.count {
            let t = Double(max(0, i - scrapeStart)) / sampleRate
            noise[i] *= i < scrapeStart ? 0 : Float(min(1, t / 0.02) * exp(-t / 0.08))
        }
        mix(&out, noise, gain: 0.6)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Heavy low impact with a short noise crack.
    private static func wallHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.32)
        addSineSweep(&out, start: 0, duration: 0.22, freqStart: 120, freqEnd: 42, amplitude: 0.95, decay: 0.07, attack: 0.001)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        lowpass(&noise, cutoff: 1800)
        applyEnvelope(&noise, attack: 0.001, decay: 0.03)
        mix(&out, noise, gain: 0.6)
        addPartial(&out, start: 0, duration: 0.2, freq: rng.range(210, 240), amplitude: 0.2, decay: 0.05)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Many short high-passed noise grains scattered over a bright initial crack.
    private static func glassShatter(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.5)
        var crack = [Float](repeating: 0, count: out.count)
        for i in 0..<crack.count { crack[i] = rng.white() }
        highpass(&crack, cutoff: 3000)
        applyEnvelope(&crack, attack: 0.001, decay: 0.05)
        mix(&out, crack, gain: 0.7)

        let grainCount = 26
        for g in 0..<grainCount {
            let start = rng.range(0.0, 0.34) * (g < 8 ? 0.3 : 1.0)
            let length = rng.range(0.008, 0.03)
            let freq = rng.range(2800, 9000)
            let amp = Float(rng.range(0.08, 0.22) * (1 - start / 0.5))
            addPartial(&out, start: start, duration: length * 3, freq: freq, amplitude: amp, decay: length)
        }
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Mid wooden knock with a noise transient.
    private static func obstacleHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.2)
        let f = rng.range(180, 230)
        addSineSweep(&out, start: 0, duration: 0.14, freqStart: f * 1.6, freqEnd: f, amplitude: 0.7, decay: 0.035, attack: 0.001)
        addPartial(&out, start: 0, duration: 0.12, freq: f * 2.7, amplitude: 0.18, decay: 0.02)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 800, highCut: 3500)
        applyEnvelope(&noise, attack: 0.001, decay: 0.015)
        mix(&out, noise, gain: 0.5)
        fadeOut(&out, seconds: 0.02)
        return out
    }

    /// Soft airy wing beat: band-passed noise with a quick swell.
    private static func flap(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.12)
        for i in 0..<out.count { out[i] = rng.white() }
        bandpass(&out, lowCut: rng.range(500, 700), highCut: rng.range(2200, 2800))
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            out[i] *= Float(min(1, t / 0.025) * exp(-max(0, t - 0.03) / 0.03)) * 0.8
        }
        fadeOut(&out, seconds: 0.015)
        return out
    }

    /// Rising warning tone with a fast tremolo.
    private static func bombPre(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.45)
        let f0 = rng.range(520, 560)
        var phase = 0.0
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let freq = f0 + 380 * (t / 0.45)
            phase += 2 * .pi * freq / sampleRate
            let tremolo = 0.6 + 0.4 * sin(2 * .pi * 18 * t)
            let env = min(1, t / 0.02) * (t > 0.4 ? max(0, (0.45 - t) / 0.05) : 1)
            out[i] = Float(sin(phase) * tremolo * env) * 0.4 + Float(sin(phase * 2) * tremolo * env) * 0.1
        }
        return out
    }

    /// Sharp launch thump into a descending whistle.
    private static func bombLaunch(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.5)
        addSineSweep(&out, start: 0, duration: 0.12, freqStart: 200, freqEnd: 70, amplitude: 0.7, decay: 0.04, attack: 0.001)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 900, highCut: 4000)
        applyEnvelope(&noise, attack: 0.002, decay: 0.06)
        mix(&out, noise, gain: 0.5)
        addSineSweep(&out, start: 0.06, duration: 0.42, freqStart: rng.range(1500, 1600), freqEnd: 520, amplitude: 0.22, decay: 0.3, attack: 0.02)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Deep sub drop, long low-passed noise tail, and a crack at the front.
    private static func bombExplode(rng: inout NoiseRNG) -> [Float] {
        var out = silence(1.1)
        addSineSweep(&out, start: 0, duration: 0.6, freqStart: 110, freqEnd: 32, amplitude: 1.0, decay: 0.28, attack: 0.002)
        var body = [Float](repeating: 0, count: out.count)
        for i in 0..<body.count { body[i] = rng.white() }
        lowpass(&body, cutoff: 900)
        lowpass(&body, cutoff: 1200)
        for i in 0..<body.count {
            let t = Double(i) / sampleRate
            body[i] *= Float(min(1, t / 0.004) * exp(-t / 0.32))
        }
        mix(&out, body, gain: 0.9)
        var crack = [Float](repeating: 0, count: out.count)
        for i in 0..<crack.count { crack[i] = rng.white() }
        highpass(&crack, cutoff: 2500)
        applyEnvelope(&crack, attack: 0.001, decay: 0.025)
        mix(&out, crack, gain: 0.5)
        // Gentle saturation to glue the layers.
        for i in 0..<out.count { out[i] = tanh(out[i] * 1.3) * 0.85 }
        fadeOut(&out, seconds: 0.1)
        return out
    }

    /// Tight metallic clang: inharmonic partials over a short noise hit.
    private static func bombHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.35)
        let base = rng.range(380, 420)
        let partials: [(ratio: Double, amp: Float, decay: Double)] = [(1.0, 0.4, 0.12), (1.83, 0.28, 0.09), (2.71, 0.2, 0.06), (4.15, 0.12, 0.04)]
        for partial in partials {
            addPartial(&out, start: 0, duration: 0.35, freq: base * partial.ratio, amplitude: partial.amp, decay: partial.decay)
        }
        addSineSweep(&out, start: 0, duration: 0.1, freqStart: 150, freqEnd: 80, amplitude: 0.5, decay: 0.03)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 1500, highCut: 6000)
        applyEnvelope(&noise, attack: 0.001, decay: 0.012)
        mix(&out, noise, gain: 0.45)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Rumbling low noise with random debris crackles.
    private static func crumble(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.7)
        for i in 0..<out.count { out[i] = rng.white() }
        lowpass(&out, cutoff: 700)
        lowpass(&out, cutoff: 900)
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let wobble = 0.7 + 0.3 * sin(2 * .pi * 9 * t + 1.3)
            out[i] *= Float(min(1, t / 0.03) * exp(-t / 0.3) * wobble) * 1.2
        }
        for _ in 0..<14 {
            let start = rng.range(0.02, 0.55)
            let freq = rng.range(600, 2400)
            addPartial(&out, start: start, duration: 0.04, freq: freq, amplitude: Float(rng.range(0.06, 0.16)), decay: 0.008)
        }
        fadeOut(&out, seconds: 0.06)
        return out
    }

    /// Enormous low stomp with a metallic groan.
    private static func giantLeg(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.9)
        addSineSweep(&out, start: 0, duration: 0.7, freqStart: 70, freqEnd: 28, amplitude: 1.0, decay: 0.3, attack: 0.003)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        lowpass(&noise, cutoff: 500)
        applyEnvelope(&noise, attack: 0.002, decay: 0.12)
        mix(&out, noise, gain: 0.7)
        let groan = rng.range(82, 90)
        var phase = 0.0
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            phase += 2 * .pi * (groan - 8 * t) / sampleRate
            let env = min(1, t / 0.08) * exp(-t / 0.35)
            out[i] += Float((sin(phase) + 0.4 * sin(phase * 2.01) + 0.2 * sin(phase * 3.3)) * env) * 0.22
        }
        for i in 0..<out.count { out[i] = tanh(out[i] * 1.2) * 0.9 }
        fadeOut(&out, seconds: 0.1)
        return out
    }

    /// Hydraulic hiss with a rising mechanical whine and a latch clack.
    private static func giantLegRelease(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.6)
        var hiss = [Float](repeating: 0, count: out.count)
        for i in 0..<hiss.count { hiss[i] = rng.white() }
        bandpass(&hiss, lowCut: 2500, highCut: 9000)
        for i in 0..<hiss.count {
            let t = Double(i) / sampleRate
            hiss[i] *= Float(min(1, t / 0.03) * exp(-t / 0.2))
        }
        mix(&out, hiss, gain: 0.5)
        addSineSweep(&out, start: 0.02, duration: 0.45, freqStart: 180, freqEnd: 420, amplitude: 0.2, decay: 0.3, attack: 0.05)
        addSineSweep(&out, start: 0.02, duration: 0.45, freqStart: 361, freqEnd: 843, amplitude: 0.08, decay: 0.25, attack: 0.05)
        addPartial(&out, start: 0.42, duration: 0.15, freq: 950, amplitude: 0.3, decay: 0.03)
        addPartial(&out, start: 0.42, duration: 0.15, freq: 2310, amplitude: 0.15, decay: 0.02)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Doppler-style pass: noise swell whose brightness rises then falls.
    private static func flyby(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.8)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        // Sweep the low-pass cutoff by re-filtering in short blocks.
        let block = 512
        var filtered = noise
        var state: Float = 0
        for start in stride(from: 0, to: noise.count, by: block) {
            let t = Double(start) / sampleRate
            let progress = t / 0.8
            let cutoff = 400 + 3600 * sin(.pi * progress)
            let alpha = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
            for i in start..<min(noise.count, start + block) {
                state += alpha * (noise[i] - state)
                filtered[i] = state
            }
        }
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let env = sin(.pi * t / 0.8)
            out[i] = filtered[i] * Float(env * env) * 1.1
        }
        addSineSweep(&out, start: 0.1, duration: 0.6, freqStart: 220, freqEnd: 140, amplitude: 0.12, decay: 0.5, attack: 0.2)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    // MARK: - Music rendering

    private struct Bed {
        let bpm: Double
        /// Root MIDI note of the tonic.
        let root: Int
        /// Scale intervals in semitones from the root.
        let scale: [Int]
        /// Chord roots as scale degrees, one per bar (8 bars).
        let progression: [Int]
        let isTitle: Bool
        /// Lead pattern: scale degree per eighth note (nil = rest), 8 bars x 8.
        let lead: [Int?]
    }

    private static func bed(for track: MusicTrack, isTitle: Bool) -> Bed {
        let bpm = tempo(for: track, isTitle: isTitle)
        switch track {
        case .run:
            // D minor, i-VI-III-VII. Warm and steady.
            let lead: [Int?] = isTitle
                ? [0, nil, nil, nil, 4, nil, nil, nil, 2, nil, nil, nil, 4, nil, nil, nil,
                   5, nil, nil, nil, 4, nil, nil, nil, 2, nil, nil, nil, 1, nil, nil, nil,
                   0, nil, nil, nil, 4, nil, nil, nil, 2, nil, nil, nil, 4, nil, nil, nil,
                   6, nil, nil, nil, 5, nil, nil, nil, 4, nil, nil, nil, 2, nil, nil, nil]
                : [0, nil, 2, 4, nil, 4, 2, nil, 5, nil, 4, 2, nil, 2, 0, nil,
                   2, nil, 4, 5, nil, 5, 4, nil, 6, nil, 5, 4, nil, 2, 1, nil,
                   0, nil, 2, 4, nil, 4, 2, nil, 5, nil, 4, 2, nil, 2, 0, nil,
                   4, nil, 5, 6, nil, 6, 5, nil, 4, 2, 1, nil, 0, nil, nil, nil]
            return Bed(bpm: bpm, root: 50, scale: [0, 2, 3, 5, 7, 8, 10], progression: [0, 5, 2, 6, 0, 5, 2, 6], isTitle: isTitle, lead: lead)
        case .daringescape:
            // A minor, i-VII-VI-VII with a iv turnaround. Urgent.
            let lead: [Int?] = isTitle
                ? [4, nil, nil, 2, nil, nil, 0, nil, 6, nil, nil, 4, nil, nil, 2, nil,
                   5, nil, nil, 4, nil, nil, 2, nil, 6, nil, nil, 5, nil, nil, 4, nil,
                   4, nil, nil, 2, nil, nil, 0, nil, 6, nil, nil, 4, nil, nil, 2, nil,
                   3, nil, nil, 5, nil, nil, 4, nil, 2, nil, nil, 1, nil, nil, nil, nil]
                : [0, 2, 4, 2, 0, 2, 4, 5, 6, 5, 4, 5, 6, nil, 4, nil,
                   5, 4, 2, 4, 5, nil, 4, 2, 6, nil, 5, 4, 2, 1, 2, nil,
                   0, 2, 4, 2, 0, 2, 4, 5, 6, 5, 4, 5, 6, nil, 7, nil,
                   3, 4, 5, 4, 3, nil, 2, nil, 1, 2, 1, nil, 0, nil, nil, nil]
            return Bed(bpm: bpm, root: 45, scale: [0, 2, 3, 5, 7, 8, 10], progression: [0, 6, 5, 6, 0, 6, 3, 4], isTitle: isTitle, lead: lead)
        case .machrunner:
            // E minor, driving i-VI-VII-i with a Phrygian colour. Fast.
            let lead: [Int?] = isTitle
                ? [0, nil, 1, nil, 2, nil, nil, nil, 4, nil, nil, nil, 2, nil, 1, nil,
                   0, nil, 1, nil, 2, nil, nil, nil, 6, nil, nil, nil, 5, nil, 4, nil,
                   0, nil, 1, nil, 2, nil, nil, nil, 4, nil, nil, nil, 2, nil, 1, nil,
                   5, nil, 4, nil, 2, nil, 1, nil, 0, nil, nil, nil, nil, nil, nil, nil]
                : [0, 1, 2, nil, 4, nil, 2, 1, 0, 1, 2, nil, 4, 5, 4, nil,
                   5, nil, 4, 2, 1, nil, 2, 4, 6, nil, 5, 4, 2, nil, 1, nil,
                   0, 1, 2, nil, 4, nil, 2, 1, 0, 1, 2, nil, 4, 5, 4, nil,
                   6, 5, 4, nil, 2, 1, 2, nil, 0, nil, nil, nil, 4, nil, nil, nil]
            return Bed(bpm: bpm, root: 40, scale: [0, 1, 3, 5, 7, 8, 10], progression: [0, 5, 6, 0, 0, 5, 6, 4], isTitle: isTitle, lead: lead)
        }
    }

    /// Renders an 8-bar loop. Bar length is rounded to whole samples and the
    /// tempo reported by `tempo(for:isTitle:)` is derived from that rounding so
    /// the beat clock stays aligned with the audible loop.
    private func renderMusicBed(track: MusicTrack, isTitle: Bool) -> AVAudioPCMBuffer? {
        let bed = Self.bed(for: track, isTitle: isTitle)
        let sr = Self.sampleRate
        let samplesPerBeat = Int((60.0 / bed.bpm * sr).rounded())
        let samplesPerBar = samplesPerBeat * 4
        let bars = bed.progression.count
        let total = samplesPerBar * bars
        // Render a short tail past the loop end so it can be folded back over the head.
        let fade = min(1024, total / 8)
        var rendered = [Float](repeating: 0, count: total + fade)
        var rng = NoiseRNG(seed: UInt64(track.rawValue.utf8.reduce(7) { $0 &* 31 &+ UInt32($1) }) &+ (isTitle ? 1 : 2))

        let eighth = samplesPerBeat / 2
        let sixteenth = samplesPerBeat / 4

        for bar in 0..<bars {
            let barStart = bar * samplesPerBar
            let degree = bed.progression[bar]
            let chord = Self.chordNotes(root: bed.root, scale: bed.scale, degree: degree)

            // Pad: sustained triad, soft attack, slight detune.
            for note in chord {
                let freq = Self.midiToHz(note + 12)
                let amp: Float = bed.isTitle ? 0.07 : 0.045
                Self.addPad(&rendered, start: barStart, length: samplesPerBar, freq: freq, amplitude: amp, sr: sr)
                Self.addPad(&rendered, start: barStart, length: samplesPerBar, freq: freq * 1.004, amplitude: amp * 0.6, sr: sr)
            }

            // Bass: title plays halves, gameplay plays driving eighths.
            let bassNote = chord[0] - 12
            if bed.isTitle {
                Self.addBass(&rendered, start: barStart, length: samplesPerBeat * 2, freq: Self.midiToHz(bassNote), amplitude: 0.22, sr: sr)
                Self.addBass(&rendered, start: barStart + samplesPerBeat * 2, length: samplesPerBeat * 2, freq: Self.midiToHz(bassNote), amplitude: 0.2, sr: sr)
            } else {
                for step in 0..<8 {
                    let note = (step == 6) ? bassNote + 12 : bassNote
                    Self.addBass(&rendered, start: barStart + step * eighth, length: eighth, freq: Self.midiToHz(note), amplitude: step % 2 == 0 ? 0.3 : 0.22, sr: sr)
                }
            }

            // Lead line.
            for step in 0..<8 {
                guard let deg = bed.lead[bar * 8 + step] else { continue }
                let note = Self.scaleNote(root: bed.root, scale: bed.scale, degree: deg) + 24
                let start = barStart + step * eighth
                let length = bed.isTitle ? eighth * 2 : Int(Double(eighth) * 0.9)
                Self.addLead(&rendered, start: start, length: length, freq: Self.midiToHz(note), amplitude: bed.isTitle ? 0.11 : 0.13, soft: bed.isTitle, sr: sr)
            }

            // Drums.
            if bed.isTitle {
                // Sparse heartbeat kick on beats 1 and 3, brushed hat on the off-eighths.
                Self.addKick(&rendered, start: barStart, sr: sr, amplitude: 0.35)
                Self.addKick(&rendered, start: barStart + samplesPerBeat * 2, sr: sr, amplitude: 0.3)
                for step in stride(from: 1, to: 8, by: 2) {
                    Self.addHat(&rendered, start: barStart + step * eighth, sr: sr, amplitude: 0.05, rng: &rng)
                }
            } else {
                for beat in 0..<4 {
                    Self.addKick(&rendered, start: barStart + beat * samplesPerBeat, sr: sr, amplitude: 0.6)
                    Self.addHat(&rendered, start: barStart + beat * samplesPerBeat + eighth, sr: sr, amplitude: 0.12, rng: &rng)
                }
                Self.addSnare(&rendered, start: barStart + samplesPerBeat, sr: sr, amplitude: 0.32, rng: &rng)
                Self.addSnare(&rendered, start: barStart + samplesPerBeat * 3, sr: sr, amplitude: 0.32, rng: &rng)
                // Sixteenth hat ghost notes for drive.
                for step in stride(from: 1, to: 16, by: 2) {
                    Self.addHat(&rendered, start: barStart + step * sixteenth, sr: sr, amplitude: 0.05, rng: &rng)
                }
            }
        }

        // Gentle master saturation and headroom.
        var peak: Float = 0
        for i in 0..<rendered.count {
            rendered[i] = tanh(rendered[i] * 1.1)
            peak = max(peak, abs(rendered[i]))
        }
        if peak > 0.9 {
            let scale = 0.9 / peak
            for i in 0..<rendered.count { rendered[i] *= scale }
        }
        // Fold the tail back over the head: sample `total` continues into sample 0,
        // so the loop seam is continuous.
        var out = Array(rendered[0..<total])
        for i in 0..<fade {
            let g = Float(i) / Float(fade)
            out[i] = rendered[total + i] * (1 - g) + rendered[i] * g
        }

        let buffer = makeBuffer(out)
        #if DEBUG
        let actualBPM = 60.0 * sr / Double(samplesPerBeat)
        print(String(format: "[SynthAudioEngine] rendered music bed %@ frames=%d bpm=%.2f peak=%.2f", Self.bedKey(track: track, isTitle: isTitle), total, actualBPM, peak))
        #endif
        return buffer
    }

    private static func midiToHz(_ note: Int) -> Double {
        440 * pow(2, Double(note - 69) / 12)
    }

    private static func scaleNote(root: Int, scale: [Int], degree: Int) -> Int {
        let octave = Int((Double(degree) / Double(scale.count)).rounded(.down))
        let index = degree - octave * scale.count
        return root + scale[index] + 12 * octave
    }

    private static func chordNotes(root: Int, scale: [Int], degree: Int) -> [Int] {
        [scaleNote(root: root, scale: scale, degree: degree),
         scaleNote(root: root, scale: scale, degree: degree + 2),
         scaleNote(root: root, scale: scale, degree: degree + 4)]
    }

    private static func addPad(_ out: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, sr: Double) {
        let attack = Int(0.25 * sr)
        let release = Int(0.2 * sr)
        var phase = 0.0
        let step = 2 * Double.pi * freq / sr
        let end = min(out.count, start + length + release)
        for i in max(0, start)..<end {
            let local = i - start
            var env = 1.0
            if local < attack { env = Double(local) / Double(attack) }
            if local > length { env = max(0, 1 - Double(local - length) / Double(release)) }
            // Soft triangle-ish tone: sine plus a quiet third harmonic.
            let s = sin(phase) + 0.18 * sin(phase * 3)
            out[i] += Float(s * env) * amplitude
            phase += step
        }
    }

    private static func addBass(_ out: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, sr: Double) {
        var phase = 0.0
        let step = 2 * Double.pi * freq / sr
        let end = min(out.count, start + length)
        let decay = 0.35 * Double(length) / sr
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let env = min(1, t / 0.005) * exp(-t / decay)
            // Sine fundamental with a soft second harmonic for small-speaker presence.
            let s = sin(phase) + 0.3 * sin(phase * 2)
            out[i] += Float(s * env) * amplitude
            phase += step
        }
    }

    private static func addLead(_ out: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, soft: Bool, sr: Double) {
        var phase = 0.0
        let step = 2 * Double.pi * freq / sr
        let end = min(out.count, start + length)
        let decay = soft ? 0.5 : 0.18
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let env = min(1, t / (soft ? 0.03 : 0.004)) * exp(-t / decay)
            // Band-limited-ish square: first three odd harmonics.
            let s = soft ? sin(phase) + 0.1 * sin(phase * 2) : sin(phase) + 0.33 * sin(phase * 3) + 0.2 * sin(phase * 5)
            out[i] += Float(s * env) * amplitude
            phase += step
        }
    }

    private static func addKick(_ out: inout [Float], start: Int, sr: Double, amplitude: Float) {
        let length = Int(0.22 * sr)
        var phase = 0.0
        let end = min(out.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let freq = 45 + 110 * exp(-t / 0.03)
            phase += 2 * Double.pi * freq / sr
            let env = min(1, t / 0.002) * exp(-t / 0.09)
            out[i] += Float(sin(phase) * env) * amplitude
        }
    }

    private static func addSnare(_ out: inout [Float], start: Int, sr: Double, amplitude: Float, rng: inout NoiseRNG) {
        let length = Int(0.16 * sr)
        var phase = 0.0
        var lp: Float = 0
        let end = min(out.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            phase += 2 * Double.pi * 190 / sr
            let tone = Float(sin(phase) * exp(-t / 0.04))
            let alpha: Float = 0.6
            lp += alpha * (rng.white() - lp)
            let noise = (rng.white() - lp) * Float(exp(-t / 0.06))
            out[i] += (tone * 0.5 + noise * 0.8) * amplitude
        }
    }

    private static func addHat(_ out: inout [Float], start: Int, sr: Double, amplitude: Float, rng: inout NoiseRNG) {
        let length = Int(0.04 * sr)
        var lp: Float = 0
        let end = min(out.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            lp += 0.5 * (rng.white() - lp)
            out[i] += (rng.white() - lp) * Float(exp(-t / 0.012)) * amplitude
        }
    }

    // MARK: - DSP helpers

    private static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: max(1, Int(seconds * sampleRate)))
    }

    private static func mix(_ target: inout [Float], _ source: [Float], gain: Float) {
        let count = min(target.count, source.count)
        for i in 0..<count { target[i] += source[i] * gain }
    }

    /// Adds a sine whose frequency glides exponentially from `freqStart` to `freqEnd`.
    private static func addSineSweep(_ out: inout [Float], start: Double, duration: Double, freqStart: Double, freqEnd: Double, amplitude: Float, decay: Double, attack: Double = 0.001) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        for i in 0..<length {
            let index = begin + i
            guard index >= 0, index < out.count else { continue }
            let t = Double(i) / sampleRate
            let progress = t / duration
            let freq = freqStart * pow(freqEnd / freqStart, progress)
            phase += 2 * .pi * freq / sampleRate
            let env = min(1, t / max(attack, 0.0005)) * exp(-t / decay)
            out[index] += Float(sin(phase) * env) * amplitude
        }
    }

    /// Adds a fixed-frequency sine partial with exponential decay.
    private static func addPartial(_ out: inout [Float], start: Double, duration: Double, freq: Double, amplitude: Float, decay: Double) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        let step = 2 * .pi * freq / sampleRate
        for i in 0..<length {
            let index = begin + i
            guard index >= 0, index < out.count else { continue }
            let t = Double(i) / sampleRate
            let env = min(1, t / 0.001) * exp(-t / decay)
            out[index] += Float(sin(phase) * env) * amplitude
            phase += step
        }
    }

    /// Bell tone: fundamental plus a slightly detuned upper partial.
    private static func addBell(_ out: inout [Float], start: Double, duration: Double, freq: Double, amplitude: Float, decay: Double) {
        addPartial(&out, start: start, duration: duration, freq: freq, amplitude: amplitude, decay: decay)
        addPartial(&out, start: start, duration: duration, freq: freq * 2.76, amplitude: amplitude * 0.25, decay: decay * 0.4)
        addPartial(&out, start: start, duration: duration, freq: freq * 5.4, amplitude: amplitude * 0.08, decay: decay * 0.2)
    }

    private static func applyEnvelope(_ buffer: inout [Float], attack: Double, decay: Double) {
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

    private static func bandpass(_ buffer: inout [Float], lowCut: Double, highCut: Double) {
        highpass(&buffer, cutoff: lowCut)
        lowpass(&buffer, cutoff: highCut)
    }

    private static func fadeOut(_ buffer: inout [Float], seconds: Double) {
        let length = min(buffer.count, Int(seconds * sampleRate))
        guard length > 0 else { return }
        for i in 0..<length {
            let index = buffer.count - length + i
            buffer[index] *= Float(length - i) / Float(length)
        }
    }
}

/// Small deterministic xorshift generator so cue variants are stable between launches.
struct NoiseRNG {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    /// Uniform white noise in `-1...1`.
    mutating func white() -> Float {
        Float(next() >> 40) / Float(1 << 24) * 2 - 1
    }

    /// Uniform Double in `low..<high`.
    mutating func range(_ low: Double, _ high: Double) -> Double {
        low + (high - low) * Double(next() >> 11) / Double(1 << 53)
    }
}
