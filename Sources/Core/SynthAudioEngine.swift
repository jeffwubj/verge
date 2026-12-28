import AVFoundation
import Foundation

/// Original procedural audio for Verge.
///
/// Every cue and music bed here is synthesized from warm band-limited oscillators,
/// FM/Rhodes tones, and filtered noise at runtime; nothing is loaded from disk.
/// `AudioManager` uses these cues directly for modded/musical action feedback and
/// falls back to the 4-layer adaptive synth music beds whenever bundled `.m4a`
/// files are absent.
///
/// All engine failures are soft: if `AVAudioEngine` cannot start (for example on a
/// headless simulator), `isRunning` stays `false` and playback becomes a no-op,
/// while rendered PCM buffers remain available for `AudioManager` and unit tests.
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
        case collectible
        case bossParry
        case abilityPickup
        case abilityPickupPower
        case abilityPickupSlowMo
        case abilityWarning
        case abilityEnd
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
        case deathFall
        case deathImpact
        case deathWater
        case deathDramatic
        case gameOverFall
        case gameOverImpact
        case gameOverWater
        case gameOverDramatic

        /// Buffers rendered per cue so repeats do not sound identical.
        var variantCount: Int {
            switch self {
            case .footstepRoof, .footstepCrane, .flap, .glassShatter: return 4
            case .jump, .obstacleHit, .crumble, .flyby, .stumble, .collectible, .perfect: return 3
            default: return 2
            }
        }
    }

    /// Snapshot of the music beat clock, readable at any time.
    public struct BeatPhase: Sendable {
        /// Track tempo in beats per minute (0 while no music plays).
        public let bpm: Double
        /// Whole beats elapsed since the current bed started.
        public let beatIndex: Int
        /// Position inside the current beat, `0..<1`.
        public let phase: Double
        /// Position inside the current 4-beat bar, `0..<1`.
        public let barPhase: Double
        /// Active playback seconds since the current bed started.
        public let elapsed: Double
        /// True while music is active and not paused.
        public let isPlaying: Bool

        public static let idle = BeatPhase(bpm: 0, beatIndex: 0, phase: 0, barPhase: 0, elapsed: 0, isPlaying: false)
    }

    /// Delivered on the main actor at every beat boundary of the playing bed.
    public typealias BeatHandler = @MainActor (_ beatIndex: Int, _ phase: BeatPhase) -> Void

    // MARK: - Configuration

    private static let sampleRate: Double = 44_100
    private static let voiceCount = 12
    private static let musicVolume: Float = 0.75
    public static let gameplayLayerCount = 4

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
    private var musicLayerCache: [MusicTrack: [AVAudioPCMBuffer]] = [:]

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
        self.format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 2)!
    }

    // MARK: - Lifecycle

    /// Renders every cue buffer and starts the engine. Safe to call repeatedly.
    /// Returns true when the engine is running and playback is possible.
    @discardableResult
    public func prepare() -> Bool {
        renderCuesIfNeeded()
        return startEngineIfNeeded()
    }

    /// Ensures cue buffers are rendered in memory even in headless test environments.
    public func renderCuesIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        renderAllCues()
        if ProcessInfo.processInfo.environment["VERGE_SYNTH_SELFTEST"] == "1" {
            for track in MusicTrack.allCases {
                _ = musicBedBuffer(track: track, isTitle: true)
                _ = musicLayerBuffers(track: track)
            }
        }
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

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx.synth", qos: .userInteractive)

    /// Plays one variant of `cue`. No-op while muted or when the engine is unavailable.
    public func play(_ cue: Cue, volume: Float = 0.75) {
        guard !isMuted else { return }
        guard prepare(), let buffers = cueBuffers[cue], !buffers.isEmpty else { return }

        let cursor = cueCursor[cue, default: 0]
        cueCursor[cue] = cursor &+ 1
        let buffer = buffers[cursor % buffers.count]

        let index = acquireVoice()
        let voice = voices[index]
        let clampedVol = max(0, min(volume, 1))
        let duration = Double(buffer.frameLength) / Self.sampleRate
        voiceBusyUntil[index] = CACurrentMediaTime() + duration
        Self.sfxQueue.async { [weak engine = self.engine] in
            guard let engine, engine.isRunning, voice.engine === engine else { return }
            voice.stop()
            voice.volume = clampedVol
            voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            voice.play()
        }
    }

    /// The next rendered variant of `cue`, cycling through variants like `play(_:)`.
    /// `AudioManager` plays these on its own engine so every sound shares one mix.
    /// Works even when `VERGE_HEADLESS_AUDIO=1` prevents starting the local engine.
    public func nextCueBuffer(_ cue: Cue) -> AVAudioPCMBuffer? {
        renderCuesIfNeeded()
        guard let buffers = cueBuffers[cue], !buffers.isEmpty else { return nil }
        let cursor = cueCursor[cue, default: 0]
        cueCursor[cue] = cursor &+ 1
        return buffers[cursor % buffers.count]
    }

    /// The rendered looping stereo bed for `track`, rendering it on first use.
    public func musicBedBuffer(track: MusicTrack, isTitle: Bool) -> AVAudioPCMBuffer? {
        let key = Self.bedKey(track: track, isTitle: isTitle)
        if let cached = musicBuffers[key] { return cached }
        if isTitle {
            guard let rendered = renderTitleBed(track: track) else { return nil }
            musicBuffers[key] = rendered
            return rendered
        }
        guard let layers = musicLayerBuffers(track: track),
              let combined = Self.sumStereoBuffers(layers, format: format) else { return nil }
        musicBuffers[key] = combined
        return combined
    }

    /// The 4 phase-locked stereo adaptive gameplay layers for `track` (Base, Groove, Drive, Climax).
    public func musicLayerBuffers(track: MusicTrack) -> [AVAudioPCMBuffer]? {
        if let cached = musicLayerCache[track] { return cached }
        guard let rendered = renderGameplayLayers(track: track) else { return nil }
        musicLayerCache[track] = rendered
        return rendered
    }

    /// Volume the synth bed plays at, so beds moved to another engine sound balanced.
    public static var bedVolume: Float { musicVolume }

    /// Number of rendered buffers for a cue (0 before `prepare()` / `renderCuesIfNeeded()`).
    public func renderedBufferCount(for cue: Cue) -> Int {
        cueBuffers[cue]?.count ?? 0
    }

    private func acquireVoice() -> Int {
        let now = CACurrentMediaTime()
        if let idle = voiceBusyUntil.firstIndex(where: { $0 <= now }) {
            return idle
        }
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

        guard prepare(), let buffer = musicBedBuffer(track: track, isTitle: isTitle) else { return }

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
        onBeat?(snapshot.beatIndex, snapshot)
    }

    private static func bedKey(track: MusicTrack, isTitle: Bool) -> String {
        "\(track.rawValue)-\(isTitle ? "title" : "game")"
    }

    /// Tempo for each arrangement, snapped to a whole number of samples per beat so the
    /// beat clock stays aligned with both synthesized and bundled loops.
    /// Title arrangements are noticeably calmer and distinct from gameplay.
    public static func tempo(for track: MusicTrack, isTitle: Bool) -> Double {
        let nominal: Double
        switch (track, isTitle) {
        case (.run, _): nominal = 160
        case (.daringescape, _): nominal = 110
        case (.machrunner, _): nominal = 125
        }
        let samplesPerBeat = (60.0 / nominal * sampleRate).rounded()
        return 60.0 * sampleRate / samplesPerBeat
    }

    // MARK: - Cue rendering

    private func renderAllCues() {
        for cue in Cue.allCases {
            var buffers: [AVAudioPCMBuffer] = []
            for variant in 0..<cue.variantCount {
                var rng = NoiseRNG(seed: UInt64(cue.rawValue.utf8.reduce(0) { $0 &+ UInt32($1) }) &* 7919 &+ UInt64(variant) &* 104_729 &+ 1)
                let samples = Self.renderCue(cue, variant: variant, rng: &rng)
                if let buffer = makeMonoAsStereoBuffer(samples) {
                    buffers.append(buffer)
                }
            }
            cueBuffers[cue] = buffers
        }
    }

    private func makeMonoAsStereoBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(samples.count)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        var peak: Float = 0
        for sample in samples { peak = max(peak, abs(sample)) }
        let scale: Float = peak > 0.90 ? 0.90 / peak : 1
        if let left = buffer.floatChannelData?[0], let right = buffer.floatChannelData?[1] {
            for i in 0..<samples.count {
                let s = samples[i] * scale
                left[i] = s
                right[i] = s
            }
        }
        return buffer
    }

    private func makeStereoBuffer(left: [Float], right: [Float], scale: Float = 1.0) -> AVAudioPCMBuffer? {
        let count = min(left.count, right.count)
        let frames = AVAudioFrameCount(count)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        if let chL = buffer.floatChannelData?[0], let chR = buffer.floatChannelData?[1] {
            for i in 0..<count {
                chL[i] = tanh(left[i] * scale * 1.05) * 0.95
                chR[i] = tanh(right[i] * scale * 1.05) * 0.95
            }
        }
        return buffer
    }

    private static func sumStereoBuffers(_ buffers: [AVAudioPCMBuffer], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let minFrames = buffers.map(\.frameLength).min(), minFrames > 0,
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: minFrames) else { return nil }
        out.frameLength = minFrames
        guard let outL = out.floatChannelData?[0], let outR = out.floatChannelData?[1] else { return nil }
        let n = Int(minFrames)
        for i in 0..<n { outL[i] = 0; outR[i] = 0 }
        for buf in buffers {
            guard let bL = buf.floatChannelData?[0], let bR = buf.floatChannelData?[1] else { continue }
            for i in 0..<n {
                outL[i] += bL[i]
                outR[i] += bR[i]
            }
        }
        for i in 0..<n {
            outL[i] = tanh(outL[i]) * 0.92
            outR[i] = tanh(outR[i]) * 0.92
        }
        return out
    }

    private static func renderCue(_ cue: Cue, variant: Int, rng: inout NoiseRNG) -> [Float] {
        switch cue {
        case .footstepRoof: return footstep(metallic: false, rng: &rng)
        case .footstepCrane: return footstep(metallic: true, rng: &rng)
        case .jump: return jump(rng: &rng)
        case .doubleJump: return doubleJump(rng: &rng)
        case .slide: return slide(rng: &rng)
        case .perfect: return perfect(variant: variant, rng: &rng)
        case .collectible: return collectible(variant: variant, rng: &rng)
        case .bossParry: return bossParry(rng: &rng)
        case .abilityPickup: return abilityPickup(style: .shimmer, rng: &rng)
        case .abilityPickupPower: return abilityPickup(style: .power, rng: &rng)
        case .abilityPickupSlowMo: return abilityPickup(style: .slowMo, rng: &rng)
        case .abilityWarning: return abilityWarning(rng: &rng)
        case .abilityEnd: return abilityEnd(rng: &rng)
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
        case .deathFall: return deathFall(rng: &rng)
        case .deathImpact: return deathImpact(rng: &rng)
        case .deathWater: return deathWater(rng: &rng)
        case .deathDramatic: return deathDramatic(rng: &rng)
        case .gameOverFall: return gameOverCadence(style: .fall, rng: &rng)
        case .gameOverImpact: return gameOverCadence(style: .impact, rng: &rng)
        case .gameOverWater: return gameOverCadence(style: .water, rng: &rng)
        case .gameOverDramatic: return gameOverCadence(style: .dramatic, rng: &rng)
        }
    }

    // MARK: - Cue Voices (Cohesive, Warm, Soft-Clipped)

    private static func footstep(metallic: Bool, rng: inout NoiseRNG) -> [Float] {
        let duration = metallic ? 0.095 : 0.072
        var out = silence(duration)
        let thumpFreq = metallic ? rng.range(145, 165) : rng.range(105, 125)
        addSineSweep(&out, start: 0, duration: 0.045, freqStart: thumpFreq * 1.35, freqEnd: thumpFreq, amplitude: metallic ? 0.34 : 0.48, decay: 0.015)

        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        if metallic {
            bandpass(&noise, lowCut: 1200, highCut: 4800)
            applyEnvelope(&noise, attack: 0.001, decay: 0.016)
            mix(&out, noise, gain: 0.42)
            let base = rng.range(1080, 1260)
            addPartial(&out, start: 0, duration: duration, freq: base, amplitude: 0.12, decay: 0.026)
            addPartial(&out, start: 0, duration: duration, freq: base * 2.13, amplitude: 0.06, decay: 0.016)
        } else {
            bandpass(&noise, lowCut: 360, highCut: 2400)
            applyEnvelope(&noise, attack: 0.001, decay: 0.012)
            mix(&out, noise, gain: 0.56)
        }
        softLimit(&out, drive: 1.08, ceiling: 0.60)
        fadeOut(&out, seconds: 0.01)
        return out
    }

    /// Buoyant warm parkour jump lift with a light breath of air.
    private static func jump(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.16)
        let f0 = rng.range(265, 295)
        addSineSweep(&out, start: 0, duration: 0.13, freqStart: f0, freqEnd: f0 * 1.85, amplitude: 0.52, decay: 0.06, attack: 0.004)
        addSineSweep(&out, start: 0, duration: 0.11, freqStart: f0 * 2.0, freqEnd: f0 * 3.7, amplitude: 0.14, decay: 0.032, attack: 0.004)
        var air = [Float](repeating: 0, count: out.count)
        for i in 0..<air.count { air[i] = rng.white() }
        bandpass(&air, lowCut: 1000, highCut: 3600)
        applyEnvelope(&air, attack: 0.003, decay: 0.025)
        mix(&out, air, gain: 0.18)
        softLimit(&out, drive: 1.05, ceiling: 0.78)
        fadeOut(&out, seconds: 0.02)
        return out
    }

    /// Crisp buoyant second-wind leap with a warm musical fifth interval.
    private static func doubleJump(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.21)
        let f0 = rng.range(392, 415) // ~G4
        addSineSweep(&out, start: 0, duration: 0.17, freqStart: f0, freqEnd: f0 * 1.75, amplitude: 0.42, decay: 0.08, attack: 0.003)
        addSineSweep(&out, start: 0.018, duration: 0.17, freqStart: f0 * 1.498, freqEnd: f0 * 2.62, amplitude: 0.28, decay: 0.075, attack: 0.003)
        addRhodesPluck(&out, start: 0.015, duration: 0.16, freq: f0 * 2.0, amplitude: 0.18, decay: 0.065)
        var air = [Float](repeating: 0, count: out.count)
        for i in 0..<air.count { air[i] = rng.white() }
        bandpass(&air, lowCut: 1600, highCut: 4800)
        applyEnvelope(&air, attack: 0.004, decay: 0.035)
        mix(&out, air, gain: 0.14)
        softLimit(&out, drive: 1.05, ceiling: 0.78)
        fadeOut(&out, seconds: 0.025)
        return out
    }

    /// Smooth silky parkour swoosh (filtered wind/cloth glide — never muddy rock rumble).
    private static func slide(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.32)
        var raw = [Float](repeating: 0, count: out.count)
        for i in 0..<raw.count { raw[i] = rng.white() }
        // Sweeping band-pass air glide: starts crisp (~2200 Hz) and settles smoothly to warm (~650 Hz).
        var lpState: Float = 0
        var hpState: Float = 0
        let hpAlpha = Float(1 - exp(-2 * .pi * 240 / sampleRate))
        for i in 0..<raw.count {
            let t = Double(i) / sampleRate
            let progress = min(1, t / 0.30)
            let cutoff = 2300.0 * pow(0.30, progress)
            let lpAlpha = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
            lpState += lpAlpha * (raw[i] - lpState)
            hpState += hpAlpha * (lpState - hpState)
            let shaped = lpState - hpState
            let env = min(1, t / 0.028) * exp(-max(0, t - 0.055) / 0.105)
            out[i] = shaped * Float(env) * 0.95
        }
        // Subtle warm aerodynamic body undertone.
        addSineSweep(&out, start: 0.005, duration: 0.22, freqStart: 220, freqEnd: 115, amplitude: 0.16, decay: 0.09, attack: 0.015)
        softLimit(&out, drive: 1.08, ceiling: 0.70)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    /// Silky warm harmonic fifth chime (perfect jump / bonus — sparkling, never harsh).
    private static func perfect(variant: Int, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.46)
        // Pentatonic-friendly warm roots (A5 / B5 / D6 subtle variety).
        let bases: [Double] = [659.25, 739.99, 698.46]
        let root = bases[variant % bases.count] * rng.range(0.997, 1.003)
        let fifth = root * 1.4983
        addRhodesPluck(&out, start: 0.0, duration: 0.34, freq: root, amplitude: 0.42, decay: 0.14)
        addRhodesPluck(&out, start: 0.055, duration: 0.40, freq: fifth, amplitude: 0.44, decay: 0.17)
        addPartial(&out, start: 0.055, duration: 0.30, freq: fifth * 2.0, amplitude: 0.10, decay: 0.09)
        lowpass(&out, cutoff: 5800)
        softLimit(&out, drive: 1.05, ceiling: 0.76)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Crisp, joyful coin/dollar marimba-bell pickup (short, musical, non-fatiguing in streaks).
    private static func collectible(variant: Int, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.28)
        let root = 783.99 * rng.range(0.996, 1.004) // G5
        let top = root * 1.4983 // D6
        addRhodesPluck(&out, start: 0.0, duration: 0.16, freq: root, amplitude: 0.36, decay: 0.065)
        addRhodesPluck(&out, start: 0.042, duration: 0.23, freq: top, amplitude: 0.42, decay: 0.105)
        addPartial(&out, start: 0.042, duration: 0.16, freq: top * 2.0, amplitude: 0.08, decay: 0.055)
        lowpass(&out, cutoff: 6200)
        softLimit(&out, drive: 1.04, ceiling: 0.70)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Crisp steel deflection ring + triumphant upward fifth power chime for Boss Parry.
    private static func bossParry(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.50)
        // Tight resonant parry impact
        addSineSweep(&out, start: 0, duration: 0.14, freqStart: 185, freqEnd: 68, amplitude: 0.62, decay: 0.045, attack: 0.001)
        let steel = rng.range(880, 920)
        addPartial(&out, start: 0, duration: 0.28, freq: steel, amplitude: 0.28, decay: 0.08)
        addPartial(&out, start: 0, duration: 0.22, freq: steel * 2.41, amplitude: 0.14, decay: 0.05)
        // Triumphant harmonic power-up ring
        addRhodesPluck(&out, start: 0.035, duration: 0.34, freq: 587.33, amplitude: 0.34, decay: 0.14) // D5
        addRhodesPluck(&out, start: 0.09, duration: 0.40, freq: 880.0, amplitude: 0.42, decay: 0.18) // A5
        addRhodesPluck(&out, start: 0.145, duration: 0.35, freq: 1174.66, amplitude: 0.30, decay: 0.16) // D6
        lowpass(&out, cutoff: 6400)
        softLimit(&out, drive: 1.12, ceiling: 0.84)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    private enum AbilityPickupStyle { case shimmer, power, slowMo }

    /// Tailored ability pickup arpeggio cues.
    private static func abilityPickup(style: AbilityPickupStyle, rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.56)
        let detune = rng.range(0.998, 1.002)
        switch style {
        case .shimmer:
            // Ascending warm major-9th sparkle (D5 - F#5 - A5 - E6)
            let notes: [(Double, Double, Float)] = [
                (0.00, 587.33, 0.34),
                (0.055, 739.99, 0.34),
                (0.11, 880.00, 0.38),
                (0.165, 1318.51, 0.40),
            ]
            for (t, f, a) in notes {
                addRhodesPluck(&out, start: t, duration: 0.38, freq: f * detune, amplitude: a, decay: 0.15)
            }
        case .power:
            // Energetic rising power triad + sub boost (A4 - E5 - A5 - C#6)
            addSineSweep(&out, start: 0, duration: 0.18, freqStart: 120, freqEnd: 220, amplitude: 0.35, decay: 0.08, attack: 0.004)
            let notes: [(Double, Double, Float)] = [
                (0.00, 440.00, 0.36),
                (0.05, 659.25, 0.38),
                (0.10, 880.00, 0.42),
                (0.155, 1108.73, 0.44),
            ]
            for (t, f, a) in notes {
                addRhodesPluck(&out, start: t, duration: 0.40, freq: f * detune, amplitude: a, decay: 0.16)
            }
        case .slowMo:
            // Dreamy warm time-dilation bloom: downward air sweep + lush warm major-7th bell.
            addSineSweep(&out, start: 0, duration: 0.45, freqStart: 420, freqEnd: 140, amplitude: 0.28, decay: 0.22, attack: 0.02)
            let notes: [(Double, Double, Float)] = [
                (0.00, 880.00, 0.32),
                (0.08, 659.25, 0.36),
                (0.16, 523.25, 0.42),
            ]
            for (t, f, a) in notes {
                addRhodesPluck(&out, start: t, duration: 0.40, freq: f * detune, amplitude: a, decay: 0.20)
            }
            lowpass(&out, cutoff: 2600)
        }
        lowpass(&out, cutoff: 6200)
        softLimit(&out, drive: 1.08, ceiling: 0.80)
        fadeOut(&out, seconds: 0.06)
        return out
    }

    /// Clean, gentle double-pulse warning chime for the final 1.5s of an active ability.
    private static func abilityWarning(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.36)
        let f = 783.99 * rng.range(0.998, 1.002) // G5
        addRhodesPluck(&out, start: 0.0, duration: 0.14, freq: f, amplitude: 0.32, decay: 0.055)
        addRhodesPluck(&out, start: 0.14, duration: 0.18, freq: f * 0.8909, amplitude: 0.30, decay: 0.075) // F5
        lowpass(&out, cutoff: 4200)
        softLimit(&out, drive: 1.04, ceiling: 0.62)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    /// Soft descending two-note power-down chime when an ability expires.
    private static func abilityEnd(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        let detune = rng.range(0.998, 1.002)
        addRhodesPluck(&out, start: 0.0, duration: 0.20, freq: 659.25 * detune, amplitude: 0.34, decay: 0.085) // E5
        addRhodesPluck(&out, start: 0.095, duration: 0.30, freq: 440.00 * detune, amplitude: 0.36, decay: 0.14) // A4
        addSineSweep(&out, start: 0.02, duration: 0.28, freqStart: 320, freqEnd: 155, amplitude: 0.14, decay: 0.13, attack: 0.01)
        lowpass(&out, cutoff: 3800)
        softLimit(&out, drive: 1.05, ceiling: 0.68)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    /// Punchy futuristic energy dash: clean sub-thump + silky filtered air burst + warm harmonic zip.
    private static func dash(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.36)
        addSineSweep(&out, start: 0, duration: 0.14, freqStart: 158, freqEnd: 52, amplitude: 0.72, decay: 0.052, attack: 0.002)
        var raw = [Float](repeating: 0, count: out.count)
        for i in 0..<raw.count { raw[i] = rng.white() }
        // Rising-then-settling silky whoosh
        var lp: Float = 0
        var hp: Float = 0
        let hpAlpha = Float(1 - exp(-2 * .pi * 380 / sampleRate))
        for i in 0..<raw.count {
            let t = Double(i) / sampleRate
            let cutoff = 700.0 + 2800.0 * sin(.pi * min(1, t / 0.34))
            let lpAlpha = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
            lp += lpAlpha * (raw[i] - lp)
            hp += hpAlpha * (lp - hp)
            let env = min(1, t / 0.022) * exp(-max(0, t - 0.05) / 0.10)
            out[i] += (lp - hp) * Float(env) * 0.44
        }
        // Subtle warm harmonic energy zip
        addSineSweep(&out, start: 0.012, duration: 0.22, freqStart: 440, freqEnd: 880, amplitude: 0.18, decay: 0.09, attack: 0.01)
        addSineSweep(&out, start: 0.018, duration: 0.20, freqStart: 659.25, freqEnd: 1318.5, amplitude: 0.09, decay: 0.08, attack: 0.01)
        lowpass(&out, cutoff: 5200)
        softLimit(&out, drive: 1.12, ceiling: 0.82)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    private static func stumble(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.28)
        addSineSweep(&out, start: 0, duration: 0.12, freqStart: 128, freqEnd: 68, amplitude: 0.64, decay: 0.04)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 260, highCut: 2000)
        let scrapeStart = Int(0.045 * sampleRate)
        for i in 0..<noise.count {
            let t = Double(max(0, i - scrapeStart)) / sampleRate
            noise[i] *= i < scrapeStart ? 0 : Float(min(1, t / 0.02) * exp(-t / 0.075))
        }
        mix(&out, noise, gain: 0.52)
        softLimit(&out, drive: 1.1, ceiling: 0.78)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    private static func wallHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.30)
        addSineSweep(&out, start: 0, duration: 0.20, freqStart: 115, freqEnd: 42, amplitude: 0.88, decay: 0.068, attack: 0.001)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        lowpass(&noise, cutoff: 1500)
        applyEnvelope(&noise, attack: 0.001, decay: 0.028)
        mix(&out, noise, gain: 0.52)
        addPartial(&out, start: 0, duration: 0.18, freq: rng.range(195, 225), amplitude: 0.18, decay: 0.045)
        softLimit(&out, drive: 1.18, ceiling: 0.84)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    private static func glassShatter(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        var crack = [Float](repeating: 0, count: out.count)
        for i in 0..<crack.count { crack[i] = rng.white() }
        bandpass(&crack, lowCut: 2200, highCut: 6200)
        applyEnvelope(&crack, attack: 0.001, decay: 0.042)
        mix(&out, crack, gain: 0.50)

        for g in 0..<18 {
            let start = rng.range(0.0, 0.26) * (g < 7 ? 0.35 : 1.0)
            let length = rng.range(0.010, 0.032)
            let freq = rng.range(2000, 5600)
            let amp = Float(rng.range(0.06, 0.15) * (1 - start / 0.42))
            addPartial(&out, start: start, duration: length * 3, freq: freq, amplitude: amp, decay: length)
        }
        lowpass(&out, cutoff: 6600)
        softLimit(&out, drive: 1.06, ceiling: 0.74)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    private static func obstacleHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.18)
        let f = rng.range(170, 215)
        addSineSweep(&out, start: 0, duration: 0.12, freqStart: f * 1.55, freqEnd: f, amplitude: 0.65, decay: 0.032, attack: 0.001)
        addPartial(&out, start: 0, duration: 0.10, freq: f * 2.5, amplitude: 0.15, decay: 0.018)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 650, highCut: 3000)
        applyEnvelope(&noise, attack: 0.001, decay: 0.014)
        mix(&out, noise, gain: 0.42)
        softLimit(&out, drive: 1.08, ceiling: 0.74)
        fadeOut(&out, seconds: 0.02)
        return out
    }

    private static func flap(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.13)
        for i in 0..<out.count { out[i] = rng.white() }
        bandpass(&out, lowCut: rng.range(420, 600), highCut: rng.range(1800, 2400))
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            out[i] *= Float(min(1, t / 0.024) * exp(-max(0, t - 0.03) / 0.032)) * 0.72
        }
        fadeOut(&out, seconds: 0.015)
        return out
    }

    private static func bombPre(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        let f0 = rng.range(480, 520)
        var phase = 0.0
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let freq = f0 + 320 * (t / 0.42)
            phase += 2 * .pi * freq / sampleRate
            let tremolo = 0.65 + 0.35 * sin(2 * .pi * 15 * t)
            let env = min(1, t / 0.02) * (t > 0.36 ? max(0, (0.42 - t) / 0.06) : 1)
            out[i] = Float((sin(phase) + 0.15 * sin(phase * 2)) * tremolo * env) * 0.34
        }
        return out
    }

    private static func bombLaunch(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.42)
        addSineSweep(&out, start: 0, duration: 0.12, freqStart: 190, freqEnd: 68, amplitude: 0.65, decay: 0.04, attack: 0.001)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 750, highCut: 3400)
        applyEnvelope(&noise, attack: 0.002, decay: 0.055)
        mix(&out, noise, gain: 0.45)
        addSineSweep(&out, start: 0.05, duration: 0.34, freqStart: rng.range(1250, 1380), freqEnd: 460, amplitude: 0.18, decay: 0.24, attack: 0.02)
        softLimit(&out, drive: 1.08, ceiling: 0.76)
        fadeOut(&out, seconds: 0.04)
        return out
    }

    private static func bombExplode(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.85)
        addSineSweep(&out, start: 0, duration: 0.52, freqStart: 105, freqEnd: 32, amplitude: 0.92, decay: 0.24, attack: 0.002)
        var body = [Float](repeating: 0, count: out.count)
        for i in 0..<body.count { body[i] = rng.white() }
        lowpass(&body, cutoff: 820)
        for i in 0..<body.count {
            let t = Double(i) / sampleRate
            body[i] *= Float(min(1, t / 0.004) * exp(-t / 0.26))
        }
        mix(&out, body, gain: 0.78)
        var crack = [Float](repeating: 0, count: out.count)
        for i in 0..<crack.count { crack[i] = rng.white() }
        bandpass(&crack, lowCut: 1600, highCut: 4600)
        applyEnvelope(&crack, attack: 0.001, decay: 0.022)
        mix(&out, crack, gain: 0.36)
        softLimit(&out, drive: 1.25, ceiling: 0.86)
        fadeOut(&out, seconds: 0.09)
        return out
    }

    private static func bombHit(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.30)
        let base = rng.range(340, 380)
        addPartial(&out, start: 0, duration: 0.28, freq: base, amplitude: 0.34, decay: 0.10)
        addPartial(&out, start: 0, duration: 0.24, freq: base * 1.83, amplitude: 0.20, decay: 0.07)
        addSineSweep(&out, start: 0, duration: 0.11, freqStart: 145, freqEnd: 65, amplitude: 0.55, decay: 0.035)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        bandpass(&noise, lowCut: 1100, highCut: 4400)
        applyEnvelope(&noise, attack: 0.001, decay: 0.015)
        mix(&out, noise, gain: 0.38)
        softLimit(&out, drive: 1.15, ceiling: 0.80)
        fadeOut(&out, seconds: 0.03)
        return out
    }

    private static func crumble(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.55)
        for i in 0..<out.count { out[i] = rng.white() }
        lowpass(&out, cutoff: 650)
        for i in 0..<out.count {
            let t = Double(i) / sampleRate
            let wobble = 0.72 + 0.28 * sin(2 * .pi * 8.5 * t + 1.1)
            out[i] *= Float(min(1, t / 0.025) * exp(-t / 0.24) * wobble) * 1.05
        }
        for _ in 0..<10 {
            let start = rng.range(0.02, 0.42)
            let freq = rng.range(520, 2000)
            addPartial(&out, start: start, duration: 0.035, freq: freq, amplitude: Float(rng.range(0.05, 0.13)), decay: 0.008)
        }
        softLimit(&out, drive: 1.1, ceiling: 0.76)
        fadeOut(&out, seconds: 0.06)
        return out
    }

    private static func giantLeg(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.75)
        addSineSweep(&out, start: 0, duration: 0.58, freqStart: 68, freqEnd: 28, amplitude: 0.92, decay: 0.25, attack: 0.003)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        lowpass(&noise, cutoff: 460)
        applyEnvelope(&noise, attack: 0.002, decay: 0.10)
        mix(&out, noise, gain: 0.62)
        softLimit(&out, drive: 1.2, ceiling: 0.84)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    private static func giantLegRelease(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.50)
        var hiss = [Float](repeating: 0, count: out.count)
        for i in 0..<hiss.count { hiss[i] = rng.white() }
        bandpass(&hiss, lowCut: 1800, highCut: 6200)
        for i in 0..<hiss.count {
            let t = Double(i) / sampleRate
            hiss[i] *= Float(min(1, t / 0.025) * exp(-t / 0.16))
        }
        mix(&out, hiss, gain: 0.42)
        addSineSweep(&out, start: 0.02, duration: 0.36, freqStart: 180, freqEnd: 380, amplitude: 0.16, decay: 0.22, attack: 0.04)
        addPartial(&out, start: 0.34, duration: 0.12, freq: 880, amplitude: 0.24, decay: 0.025)
        softLimit(&out, drive: 1.08, ceiling: 0.74)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    private static func flyby(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.60)
        var noise = [Float](repeating: 0, count: out.count)
        for i in 0..<noise.count { noise[i] = rng.white() }
        var state: Float = 0
        for i in 0..<noise.count {
            let t = Double(i) / sampleRate
            let progress = t / 0.60
            let cutoff = 380 + 2800 * sin(.pi * progress)
            let alpha = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
            state += alpha * (noise[i] - state)
            let env = sin(.pi * progress)
            out[i] = state * Float(env * env) * 0.9
        }
        addSineSweep(&out, start: 0.08, duration: 0.44, freqStart: 210, freqEnd: 135, amplitude: 0.10, decay: 0.35, attack: 0.12)
        softLimit(&out, drive: 1.05, ceiling: 0.70)
        fadeOut(&out, seconds: 0.05)
        return out
    }

    // MARK: - Death & Game-Over Stings

    /// Airy falling pitch-glissando drop for rooftop falls.
    private static func deathFall(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.55)
        let f0 = rng.range(520, 560)
        addSineSweep(&out, start: 0.0, duration: 0.48, freqStart: f0, freqEnd: 145, amplitude: 0.40, decay: 0.26, attack: 0.015)
        addSineSweep(&out, start: 0.01, duration: 0.42, freqStart: f0 * 1.5, freqEnd: 215, amplitude: 0.14, decay: 0.20, attack: 0.015)
        var wind = [Float](repeating: 0, count: out.count)
        for i in 0..<wind.count { wind[i] = rng.white() }
        bandpass(&wind, lowCut: 300, highCut: 1600)
        applyEnvelope(&wind, attack: 0.03, decay: 0.22)
        mix(&out, wind, gain: 0.24)
        lowpass(&out, cutoff: 2600)
        softLimit(&out, drive: 1.08, ceiling: 0.74)
        fadeOut(&out, seconds: 0.07)
        return out
    }

    /// Low resonant knockout power-down thump for wall / city-cast impacts.
    private static func deathImpact(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.52)
        addSineSweep(&out, start: 0, duration: 0.44, freqStart: 160, freqEnd: 48, amplitude: 0.68, decay: 0.20, attack: 0.003)
        addRhodesPluck(&out, start: 0.02, duration: 0.36, freq: 220.0 * rng.range(0.995, 1.005), amplitude: 0.26, decay: 0.16)
        addRhodesPluck(&out, start: 0.10, duration: 0.36, freq: 164.81, amplitude: 0.28, decay: 0.18)
        lowpass(&out, cutoff: 1800)
        softLimit(&out, drive: 1.15, ceiling: 0.80)
        fadeOut(&out, seconds: 0.07)
        return out
    }

    /// Warm muffled sub-plunge complement for canal water deaths.
    private static func deathWater(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.62)
        addSineSweep(&out, start: 0, duration: 0.48, freqStart: 260, freqEnd: 62, amplitude: 0.50, decay: 0.24, attack: 0.012)
        // Soft rising-then-sinking bubble plucks
        for (idx, t) in [0.06, 0.15, 0.25].enumerated() {
            let f = 280.0 + Double(idx) * 55.0 + rng.range(-10, 10)
            addSineSweep(&out, start: t, duration: 0.10, freqStart: f, freqEnd: f * 1.45, amplitude: 0.18, decay: 0.04, attack: 0.004)
        }
        lowpass(&out, cutoff: 1100)
        softLimit(&out, drive: 1.06, ceiling: 0.72)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    /// Dramatic low brassy/sub down-sweep for bomb, boss projectile, or boss catch.
    private static func deathDramatic(rng: inout NoiseRNG) -> [Float] {
        var out = silence(0.64)
        addSineSweep(&out, start: 0, duration: 0.56, freqStart: 195, freqEnd: 46, amplitude: 0.74, decay: 0.26, attack: 0.004)
        let detune = rng.range(0.996, 1.004)
        addRhodesPluck(&out, start: 0.0, duration: 0.45, freq: 293.66 * detune, amplitude: 0.28, decay: 0.18) // D4
        addRhodesPluck(&out, start: 0.08, duration: 0.48, freq: 233.08 * detune, amplitude: 0.30, decay: 0.22) // Bb3
        lowpass(&out, cutoff: 1600)
        softLimit(&out, drive: 1.18, ceiling: 0.82)
        fadeOut(&out, seconds: 0.08)
        return out
    }

    private enum GameOverStyle { case fall, impact, water, dramatic }

    /// Musical game-over sting played when the payslip card appears.
    private static func gameOverCadence(style: GameOverStyle, rng: inout NoiseRNG) -> [Float] {
        var out = silence(1.15)
        let detune = rng.range(0.998, 1.002)
        let notes: [(start: Double, freq: Double, amp: Float, decay: Double)]
        let cutoff: Double
        switch style {
        case .fall:
            // Wistful descending Dm9 Rhodes cadence (A4 -> F4 -> E4 -> D4 + warm D3 sub)
            notes = [
                (0.00, 440.00, 0.32, 0.22),
                (0.14, 349.23, 0.32, 0.24),
                (0.28, 329.63, 0.34, 0.26),
                (0.44, 293.66, 0.42, 0.48),
                (0.44, 146.83, 0.34, 0.52),
                (0.44, 349.23, 0.20, 0.44),
            ]
            cutoff = 2600
        case .impact:
            // Punchy muted minor cadence (G4 -> F4 -> D4 + low D3 resolve)
            notes = [
                (0.00, 392.00, 0.36, 0.18),
                (0.13, 349.23, 0.34, 0.20),
                (0.28, 293.66, 0.44, 0.50),
                (0.28, 146.83, 0.40, 0.54),
                (0.28, 220.00, 0.24, 0.45),
            ]
            cutoff = 2100
        case .water:
            // Muffled underwater downward chord (E4 -> C4 -> A3 + A2 sub)
            notes = [
                (0.00, 329.63, 0.30, 0.24),
                (0.16, 261.63, 0.32, 0.26),
                (0.34, 220.00, 0.40, 0.52),
                (0.34, 110.00, 0.38, 0.56),
                (0.34, 261.63, 0.18, 0.48),
            ]
            cutoff = 1350
        case .dramatic:
            // Cinematic minor-9th resolve (F4 -> E4 -> C#4 -> D4 + deep D2/A2)
            notes = [
                (0.00, 349.23, 0.34, 0.20),
                (0.14, 329.63, 0.34, 0.22),
                (0.28, 277.18, 0.32, 0.22),
                (0.44, 293.66, 0.44, 0.54),
                (0.44, 146.83, 0.42, 0.58),
                (0.44, 220.00, 0.26, 0.50),
            ]
            cutoff = 2300
        }
        for n in notes {
            addRhodesPluck(&out, start: n.start, duration: max(0.35, 1.12 - n.start), freq: n.freq * detune, amplitude: n.amp, decay: n.decay)
        }
        lowpass(&out, cutoff: cutoff)
        softLimit(&out, drive: 1.08, ceiling: 0.78)
        fadeOut(&out, seconds: 0.14)
        return out
    }

    // MARK: - Stereo Adaptive Music Rendering (Fallback when .m4a stems are absent)

    private struct TrackHarmony {
        let root: Int
        let chords: [[Int]]
        let bassRoots: [Int]
        let isHalfTimeDnb: Bool
    }

    private static func harmony(for track: MusicTrack) -> TrackHarmony {
        switch track {
        case .run:
            return TrackHarmony(
                root: 50, // D3
                chords: [
                    [0, 3, 7, 10], [-4, 0, 3, 7], [-2, 2, 5, 7], [-5, -2, 2, 5],
                    [0, 3, 7, 10], [3, 7, 10, 14], [5, 8, 12, 15], [7, 10, 12, 14],
                ],
                bassRoots: [0, -4, -2, -5, 0, 3, 5, 7],
                isHalfTimeDnb: true
            )
        case .daringescape:
            return TrackHarmony(
                root: 45, // A2
                chords: [
                    [0, 3, 7, 10], [-4, 0, 3, 7], [5, 8, 12, 15], [7, 10, 14, 17],
                    [0, 3, 7, 10], [-4, 0, 3, 7], [-2, 2, 5, 10], [7, 12, 14, 17],
                ],
                bassRoots: [0, -4, 5, 7, 0, -4, -2, 7],
                isHalfTimeDnb: false
            )
        case .machrunner:
            return TrackHarmony(
                root: 40, // E2
                chords: [
                    [0, 3, 7, 10], [-4, 0, 3, 7], [3, 7, 10, 14], [-2, 2, 5, 9],
                    [0, 3, 7, 10], [-4, 0, 3, 7], [5, 8, 12, 15], [7, 12, 14, 17],
                ],
                bassRoots: [0, -4, 3, -2, 0, -4, 5, 7],
                isHalfTimeDnb: false
            )
        }
    }

    /// Renders a warm, spacious stereo title bed (distinct from gameplay in tempo, voicing, and density).
    private func renderTitleBed(track: MusicTrack) -> AVAudioPCMBuffer? {
        let bpm = Self.tempo(for: track, isTitle: true)
        let h = Self.harmony(for: track)
        let sr = Self.sampleRate
        let spb = Int((60.0 / bpm * sr).rounded())
        let spBar = spb * 4
        let bars = 8
        let total = spBar * bars
        let fade = min(1024, total / 8)
        var left = [Float](repeating: 0, count: total + fade)
        var right = [Float](repeating: 0, count: total + fade)
        var rng = NoiseRNG(seed: UInt64(track.rawValue.utf8.reduce(17) { $0 &* 31 &+ UInt32($1) }) &+ 91)

        for bar in 0..<bars {
            let start = bar * spBar
            let chord = h.chords[bar % h.chords.count]
            let bassMidi = h.root + h.bassRoots[bar % h.bassRoots.count] - 12

            for (idx, iv) in chord.enumerated() {
                let hz = Self.midiToHz(h.root + 12 + iv)
                Self.addStereoPad(&left, &right, start: start, length: spBar, freq: hz, amplitude: 0.065, pan: Float(idx) * 0.25 - 0.35, sr: sr)
                Self.addStereoRhodes(&left, &right, start: start + idx * 700, length: spb * 2, freq: hz, amplitude: 0.085, pan: Float(idx) * 0.24 - 0.36, sr: sr)
            }
            Self.addStereoBass(&left, &right, start: start, length: spb * 2, freq: Self.midiToHz(bassMidi), amplitude: 0.22, sr: sr)
            Self.addStereoBass(&left, &right, start: start + spb * 2, length: spb * 2, freq: Self.midiToHz(bassMidi), amplitude: 0.17, sr: sr)

            Self.addStereoKick(&left, &right, start: start, sr: sr, amplitude: 0.28)
            for beat in 0..<4 {
                Self.addStereoHat(&left, &right, start: start + beat * spb + spb / 2, sr: sr, amplitude: 0.045, pan: beat % 2 == 0 ? -0.25 : 0.25, rng: &rng)
            }
            // Delicate ambient bell motif
            let mNote = h.root + 24 + chord[(bar + 2) % chord.count]
            Self.addStereoRhodes(&left, &right, start: start + spb * 2 + spb / 2, length: spb, freq: Self.midiToHz(mNote), amplitude: 0.11, pan: bar % 2 == 0 ? 0.28 : -0.28, sr: sr)
        }

        let (outL, outR) = Self.foldStereoLoop(left: left, right: right, total: total, fade: fade)
        var peak: Float = 0
        for i in 0..<total { peak = max(peak, max(abs(outL[i]), abs(outR[i]))) }
        let scale: Float = peak > 0.72 ? 0.72 / peak : 1.0
        return makeStereoBuffer(left: outL, right: outR, scale: scale)
    }

    /// Renders 4 phase-locked stereo adaptive gameplay layers (Base, Groove, Drive, Climax).
    private func renderGameplayLayers(track: MusicTrack) -> [AVAudioPCMBuffer]? {
        let bpm = Self.tempo(for: track, isTitle: false)
        let h = Self.harmony(for: track)
        let sr = Self.sampleRate
        let spb = Int((60.0 / bpm * sr).rounded())
        let spBar = spb * 4
        let bars = 8
        let total = spBar * bars
        let fade = min(1024, total / 8)
        let eighth = spb / 2
        var rng = NoiseRNG(seed: UInt64(track.rawValue.utf8.reduce(31) { $0 &* 37 &+ UInt32($1) }) &+ 7)

        var layersL = (0..<Self.gameplayLayerCount).map { _ in [Float](repeating: 0, count: total + fade) }
        var layersR = (0..<Self.gameplayLayerCount).map { _ in [Float](repeating: 0, count: total + fade) }

        for bar in 0..<bars {
            let barStart = bar * spBar
            let chordIdx = h.isHalfTimeDnb ? ((bar / 2) % h.chords.count) : (bar % h.chords.count)
            let chord = h.chords[chordIdx]
            let bassMidi = h.root + h.bassRoots[chordIdx] - 12

            // Layer 0: Base (kick, sub-bass, warm Rhodes & pad)
            if h.isHalfTimeDnb {
                Self.addStereoKick(&layersL[0], &layersR[0], start: barStart, sr: sr, amplitude: 0.46)
                Self.addStereoKick(&layersL[0], &layersR[0], start: barStart + spb * 2 + eighth, sr: sr, amplitude: 0.40)
            } else {
                for beat in 0..<4 {
                    Self.addStereoKick(&layersL[0], &layersR[0], start: barStart + beat * spb, sr: sr, amplitude: 0.46)
                }
            }
            for (idx, iv) in chord.enumerated() {
                let hz = Self.midiToHz(h.root + 12 + iv)
                Self.addStereoPad(&layersL[0], &layersR[0], start: barStart, length: spBar, freq: hz, amplitude: 0.048, pan: Float(idx) * 0.26 - 0.38, sr: sr)
                Self.addStereoRhodes(&layersL[0], &layersR[0], start: barStart, length: spb * 2, freq: hz, amplitude: 0.065, pan: Float(idx) * 0.22 - 0.33, sr: sr)
            }
            Self.addStereoBass(&layersL[0], &layersR[0], start: barStart, length: spb * 2, freq: Self.midiToHz(bassMidi), amplitude: 0.25, sr: sr)
            Self.addStereoBass(&layersL[0], &layersR[0], start: barStart + spb * 2, length: spb * 2, freq: Self.midiToHz(bassMidi), amplitude: 0.22, sr: sr)

            // Layer 1: Groove (snare + silky hi-hat pocket)
            Self.addStereoSnare(&layersL[1], &layersR[1], start: barStart + spb, sr: sr, amplitude: 0.30, pan: 0.06, rng: &rng)
            Self.addStereoSnare(&layersL[1], &layersR[1], start: barStart + spb * 3, sr: sr, amplitude: 0.32, pan: -0.06, rng: &rng)
            for step in 0..<8 {
                let amp: Float = step % 2 == 1 ? 0.11 : 0.055
                Self.addStereoHat(&layersL[1], &layersR[1], start: barStart + step * eighth, sr: sr, amplitude: amp, pan: step % 2 == 0 ? -0.32 : 0.32, rng: &rng)
            }

            // Layer 2: Drive (syncopated octave bass + stereo pentatonic pluck arp)
            for step in 0..<8 {
                let bMidi = step % 2 == 1 ? bassMidi + 12 : bassMidi
                Self.addStereoBass(&layersL[2], &layersR[2], start: barStart + step * eighth, length: eighth, freq: Self.midiToHz(bMidi), amplitude: step % 2 == 0 ? 0.16 : 0.12, sr: sr)
                let arpIv = chord[(step + bar) % chord.count]
                let arpHz = Self.midiToHz(h.root + 24 + arpIv)
                Self.addStereoRhodes(&layersL[2], &layersR[2], start: barStart + step * eighth, length: eighth, freq: arpHz, amplitude: 0.095, pan: step % 2 == 0 ? -0.40 : 0.40, sr: sr)
            }

            // Layer 3: Climax (singable melodic pluck lead)
            let hookSteps = [0, 3, 5]
            for (k, step) in hookSteps.enumerated() {
                let iv = chord[(k + bar + 1) % chord.count]
                let hz = Self.midiToHz(h.root + 24 + iv + (bar >= 4 && k == 2 ? 12 : 0))
                Self.addStereoRhodes(&layersL[3], &layersR[3], start: barStart + step * eighth, length: spb, freq: hz, amplitude: 0.15, pan: bar % 2 == 0 ? 0.24 : -0.24, sr: sr)
            }
        }

        // Fold each layer and normalize with ONE shared headroom scale computed from the full sum.
        var folded: [([Float], [Float])] = []
        var sumPeak: Float = 0
        var sumL = [Float](repeating: 0, count: total)
        var sumR = [Float](repeating: 0, count: total)
        for idx in 0..<Self.gameplayLayerCount {
            let pair = Self.foldStereoLoop(left: layersL[idx], right: layersR[idx], total: total, fade: fade)
            folded.append(pair)
            for i in 0..<total {
                sumL[i] += pair.0[i]
                sumR[i] += pair.1[i]
            }
        }
        for i in 0..<total {
            sumPeak = max(sumPeak, max(abs(sumL[i]), abs(sumR[i])))
        }
        let sharedScale: Float = sumPeak > 0.85 ? 0.85 / sumPeak : 1.0
        var result: [AVAudioPCMBuffer] = []
        for (l, r) in folded {
            guard let buf = makeStereoBuffer(left: l, right: r, scale: sharedScale) else { return nil }
            result.append(buf)
        }
        return result
    }

    private static func foldStereoLoop(left: [Float], right: [Float], total: Int, fade: Int) -> ([Float], [Float]) {
        var outL = Array(left[0..<total])
        var outR = Array(right[0..<total])
        for i in 0..<fade {
            let g = Float(i) / Float(fade)
            outL[i] = left[total + i] * (1 - g) + left[i] * g
            outR[i] = right[total + i] * (1 - g) + right[i] * g
        }
        return (outL, outR)
    }

    private static func midiToHz(_ note: Int) -> Double {
        440 * pow(2, Double(note - 69) / 12)
    }

    private static func panGains(_ pan: Float) -> (Float, Float) {
        let p = max(-1, min(1, pan))
        return (cos((p + 1) * .pi / 4), sin((p + 1) * .pi / 4))
    }

    private static func addStereoPad(_ outL: inout [Float], _ outR: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, pan: Float, sr: Double) {
        let (gL, gR) = panGains(pan)
        let attack = Int(0.28 * sr)
        let release = Int(0.22 * sr)
        var phaseL = 0.0
        var phaseR = 0.0
        let stepL = 2 * Double.pi * freq * 0.998 / sr
        let stepR = 2 * Double.pi * freq * 1.002 / sr
        let end = min(outL.count, start + length + release)
        for i in max(0, start)..<end {
            let local = i - start
            var env = 1.0
            if local < attack { env = Double(local) / Double(attack) }
            if local > length { env = max(0, 1 - Double(local - length) / Double(release)) }
            let sL = sin(phaseL) + 0.16 * sin(phaseL * 2)
            let sR = sin(phaseR) + 0.16 * sin(phaseR * 2)
            outL[i] += Float(sL * env) * amplitude * gL
            outR[i] += Float(sR * env) * amplitude * gR
            phaseL += stepL
            phaseR += stepR
        }
    }

    private static func addStereoRhodes(_ outL: inout [Float], _ outR: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, pan: Float, sr: Double) {
        let (gL, gR) = panGains(pan)
        var phase = 0.0
        let step = 2 * Double.pi * freq / sr
        let end = min(outL.count, start + length)
        let decay = max(0.10, Double(length) / sr * 0.55)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let env = min(1, t / 0.005) * exp(-t / decay)
            let mod = sin(phase * 2) * (0.55 * exp(-t / 0.06) + 0.10)
            let s = Float((sin(phase + mod) + 0.12 * sin(phase * 2) * exp(-t / 0.08)) * env) * amplitude
            outL[i] += s * gL
            outR[i] += s * gR
            phase += step
        }
    }

    private static func addStereoBass(_ outL: inout [Float], _ outR: inout [Float], start: Int, length: Int, freq: Double, amplitude: Float, sr: Double) {
        var phase = 0.0
        let step = 2 * Double.pi * freq / sr
        let end = min(outL.count, start + length)
        let decay = max(0.14, 0.45 * Double(length) / sr)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let env = min(1, t / 0.006) * exp(-t / decay)
            let s = Float((sin(phase) + 0.26 * sin(phase * 2) + 0.06 * sin(phase * 3)) * env) * amplitude
            outL[i] += s
            outR[i] += s
            phase += step
        }
    }

    private static func addStereoKick(_ outL: inout [Float], _ outR: inout [Float], start: Int, sr: Double, amplitude: Float) {
        let length = Int(0.20 * sr)
        var phase = 0.0
        let end = min(outL.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            let freq = 45 + 100 * exp(-t / 0.025)
            phase += 2 * Double.pi * freq / sr
            let env = min(1, t / 0.002) * exp(-t / 0.082)
            let s = Float(sin(phase) * env) * amplitude
            outL[i] += s
            outR[i] += s
        }
    }

    private static func addStereoSnare(_ outL: inout [Float], _ outR: inout [Float], start: Int, sr: Double, amplitude: Float, pan: Float, rng: inout NoiseRNG) {
        let (gL, gR) = panGains(pan)
        let length = Int(0.15 * sr)
        var phase = 0.0
        var lp: Float = 0
        let end = min(outL.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            phase += 2 * Double.pi * 192 / sr
            let tone = Float(sin(phase) * exp(-t / 0.036))
            lp += 0.55 * (rng.white() - lp)
            let snap = (rng.white() - lp) * Float(exp(-t / 0.052))
            let s = (tone * 0.42 + snap * 0.72) * amplitude
            outL[i] += s * gL
            outR[i] += s * gR
        }
    }

    private static func addStereoHat(_ outL: inout [Float], _ outR: inout [Float], start: Int, sr: Double, amplitude: Float, pan: Float, rng: inout NoiseRNG) {
        let (gL, gR) = panGains(pan)
        let length = Int(0.042 * sr)
        var lp: Float = 0
        let end = min(outL.count, start + length)
        for i in max(0, start)..<end {
            let t = Double(i - start) / sr
            lp += 0.45 * (rng.white() - lp)
            let s = (rng.white() - lp) * Float(exp(-t / 0.013)) * amplitude
            outL[i] += s * gL
            outR[i] += s * gR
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

    private static func softLimit(_ buffer: inout [Float], drive: Float, ceiling: Float) {
        let norm = tanh(drive)
        guard norm > 1e-6 else { return }
        for i in 0..<buffer.count {
            buffer[i] = (tanh(buffer[i] * drive) / norm) * ceiling
        }
    }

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

    private static func addPartial(_ out: inout [Float], start: Double, duration: Double, freq: Double, amplitude: Float, decay: Double) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        let step = 2 * .pi * freq / sampleRate
        for i in 0..<length {
            let index = begin + i
            guard index >= 0, index < out.count else { continue }
            let t = Double(i) / sampleRate
            let env = min(1, t / 0.0015) * exp(-t / decay)
            out[index] += Float(sin(phase) * env) * amplitude
            phase += step
        }
    }

    /// Warm FM Rhodes/kalimba pluck: glassy soft attack settling into a silky tone.
    private static func addRhodesPluck(_ out: inout [Float], start: Double, duration: Double, freq: Double, amplitude: Float, decay: Double) {
        let begin = Int(start * sampleRate)
        let length = Int(duration * sampleRate)
        var phase = 0.0
        let step = 2 * .pi * freq / sampleRate
        for i in 0..<length {
            let index = begin + i
            guard index >= 0, index < out.count else { continue }
            let t = Double(i) / sampleRate
            let env = min(1, t / 0.004) * exp(-t / decay)
            let mod = sin(phase * 2.0) * (0.65 * exp(-t / 0.045) + 0.08)
            let s = sin(phase + mod) + 0.14 * sin(phase * 2.0) * exp(-t / 0.06)
            out[index] += Float(s * env) * amplitude
            phase += step
        }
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
