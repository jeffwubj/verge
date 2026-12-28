import AVFoundation
import Foundation

/// Adaptive music, sound-effect, ability-state, and transition manager for Verge.
///
/// Loads `.caf` sound effects from `Bundle.main/sound/` and `.m4a` tracks/stems from
/// `Bundle.main/music/` when present, and uses `SynthAudioEngine` for dedicated musical
/// action cues (perfect chime, coin pickup, smooth slide, energy dash, boss parry,
/// ability cues, death/game-over stings) as well as full 4-layer stereo fallback beds.
///
/// Every sound routes through one `AVAudioEngine`:
/// ```
/// SFX voices (20x player -> varispeed) ─────────────────────────────┐
/// Music stems (4x player) -> musicMixer -> musicSpeed -> musicEQ ───┴─> mainMixerNode -> [Highlight Tap]
/// ```
/// All engine failures are soft: if the engine cannot start (or `VERGE_HEADLESS_AUDIO=1`
/// is set), playback calls become safe no-ops while state machines remain deterministic.
@MainActor
public final class AudioManager {
    public static let shared = AudioManager()

    private static let muteStorageKey = "verge.isMuted"
    private static let voiceCount = 20
    public static let musicLayerCount = SynthAudioEngine.gameplayLayerCount

    /// Format every buffer is converted to and the highlight tap delivers.
    public nonisolated static let highlightAudioFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    // MARK: - Tuning Constants

    /// Gentle playback rate ceiling so high-speed runs stay crisp and musical.
    public static let maxPlaybackRate: Float = 1.12
    /// Pitch-preserved slowdown rate during slow-motion ability.
    public static let slowMoPlaybackRate: Float = 0.84
    /// Rate floor used during the brief death slowdown tail.
    public static let deathPlaybackRate: Float = 0.78

    public static let normalLowPassHz: Float = 18_000
    public static let titleLowPassHz: Float = 12_500
    public static let slowMoLowPassHz: Float = 950
    public static let deathLowPassHz: Float = 480

    private static let timePitchBypassThreshold: Float = 0.015

    /// One effect voice: a player through a varispeed unit, so `rate` changes speed and pitch together.
    private final class Voice: @unchecked Sendable {
        let player = AVAudioPlayerNode()
        let speed = AVAudioUnitVarispeed()
        var busyUntil: CFTimeInterval = 0
    }

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx", qos: .userInteractive)

    private let engine = AVAudioEngine()
    private var voices: [Voice] = []
    /// Shared SFX bus so all effects share gentle warmth EQ without harsh digital highs.
    private let sfxMixer = AVAudioMixerNode()
    private let sfxEQ = AVAudioUnitEQ(numberOfBands: 2)
    private var isEngineRunning = false
    private var engineStartFailed = false
    private var configurationObserver: NSObjectProtocol?

    /// Decoded bundled effects in `highlightAudioFormat`, keyed by file name.
    private var sfxBuffers: [String: AVAudioPCMBuffer] = [:]
    private var missingSFX: Set<String> = []

    // MARK: - Adaptive Music Graph

    private let musicLayerNodes: [AVAudioPlayerNode] = (0..<AudioManager.musicLayerCount).map { _ in AVAudioPlayerNode() }
    private let musicMixer = AVAudioMixerNode()
    /// Gentle pitch-preserved tempo scaling (bypassed near 1.0x so drums stay crisp).
    private let musicSpeed = AVAudioUnitTimePitch()
    /// 3-band EQ: Band 0 Low-Pass, Band 1 High-Shelf (presence), Band 2 Low-Shelf (warmth).
    private let musicEQ = AVAudioUnitEQ(numberOfBands: 3)

    /// Decoded music sets, keyed by `bedKey(track:isTitle:)`.
    /// Title beds have 1 buffer; adaptive gameplay beds have up to 4 phase-locked stem buffers.
    private var musicLayerBuffers: [String: [AVAudioPCMBuffer]] = [:]
    private var musicLoadToken = 0
    private var currentMusicKey: String?
    private var loadingMusicKey: String?
    public private(set) var currentMusicTrack: MusicTrack?
    public private(set) var currentMusicIsTitle = true

    // MARK: - Music Pacing, EQ & Transition State

    public private(set) var musicRate: Float = 1
    private var musicTargetRate: Float = 1
    public private(set) var musicIntensity: Float = 0
    private var musicTargetIntensity: Float = 0
    public private(set) var layerGains: [Float] = [1, 0, 0, 0]

    public private(set) var currentLowPassFrequency: Float = AudioManager.normalLowPassHz
    private var targetLowPassFrequency: Float = AudioManager.normalLowPassHz
    public private(set) var currentHighShelfGain: Float = 0
    private var targetHighShelfGain: Float = 0
    public private(set) var currentLowShelfGain: Float = 0
    private var targetLowShelfGain: Float = 0
    public private(set) var currentMusicDuck: Float = 1
    private var targetMusicDuck: Float = 1

    public private(set) var activeAudioAbility: RunAbility?
    private var abilityWarningFired = false
    public private(set) var isInDeathTransition = false
    public private(set) var isInGameOver = false
    public private(set) var lastDeathReason: DeathReason?

    private var transitionFadeTask: Task<Void, Never>?

    /// Beats already played, including earlier rate changes.
    private var musicBeatsPlayed: Double = 0
    private var musicStartedAt: TimeInterval = 0
    private var musicElapsedBeforePause: TimeInterval = 0
    private var musicWasPaused = false
    private var didWarmUp = false
    /// Balanced music headroom so background groove stays present beneath SFX.
    private let musicVolume: Float = 0.72
    /// Warm attenuation on SFX voices so footsteps and impacts stay tactile without overpowering music.
    private static let sfxMasterGain: Float = 0.46

    // Coin/collectible musical streak state.
    private var collectibleStreak = 0
    private var lastCollectibleTime: CFTimeInterval = 0

    /// Procedural renderer for dedicated musical cues and fallback adaptive stems.
    public let synth = SynthAudioEngine()
    /// True while the current music is a synthesized bed rather than bundled `.m4a` stems.
    public private(set) var isPlayingSynthMusic = false

    /// Beat callback fired on the main actor at every beat boundary for both bundled and synth beds.
    public var onBeat: SynthAudioEngine.BeatHandler? {
        didSet { updateBeatMonitor() }
    }
    private var lastFiredBeatIndex = -1
    private var beatMonitorTask: Task<Void, Never>?

    /// True while `AVAudioUnitTimePitch` is bypassed (near 1.0x for crisp drum transients).
    public var isTimePitchBypassed: Bool { musicSpeed.bypass }

    /// Highest currently audible adaptive intensity layer (`0...3`).
    public var activeIntensityLayer: Int {
        for idx in stride(from: layerGains.count - 1, through: 0, by: -1) {
            if layerGains[idx] > 0.15 { return idx }
        }
        return 0
    }

    // Highlight capture tap state, read on the audio thread.
    private let tapState = HighlightTapState()
    private var tapInstalled = false

    public var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: Self.muteStorageKey)
            synth.setMuted(isMuted)
            updateMusicVolume()
        }
    }

    public init() {
        self.isMuted = UserDefaults.standard.bool(forKey: Self.muteStorageKey)
        configureAudioSession()
        configureMusicEQDefaults()
        synth.setMuted(isMuted)
    }

    /// Decodes the sound effects once, renders the synth cues, and starts the engine.
    public func warmUp() {
        guard !didWarmUp else { return }
        didWarmUp = true
        preloadAll()
        synth.renderCuesIfNeeded()
        startEngineIfNeeded()
    }

    // MARK: - Setup & Preloading

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Audio session setup can fail on headless simulators; fail softly.
        }
        #endif
    }

    private func configureMusicEQDefaults() {
        let lowPass = musicEQ.bands[0]
        lowPass.filterType = .lowPass
        lowPass.frequency = Self.normalLowPassHz
        lowPass.bandwidth = 0.7
        lowPass.bypass = false

        let highShelf = musicEQ.bands[1]
        highShelf.filterType = .highShelf
        highShelf.frequency = 3_500
        highShelf.gain = 0
        highShelf.bypass = false

        let lowShelf = musicEQ.bands[2]
        lowShelf.filterType = .lowShelf
        lowShelf.frequency = 200
        lowShelf.gain = 0
        lowShelf.bypass = false

        // Tame piercing high-frequency spikes on phone speakers (glass, jumps, chimes, footsteps).
        let sfxLowPass = sfxEQ.bands[0]
        sfxLowPass.filterType = .lowPass
        sfxLowPass.frequency = 6_500
        sfxLowPass.bandwidth = 0.8
        sfxLowPass.bypass = false

        let sfxPresenceCut = sfxEQ.bands[1]
        sfxPresenceCut.filterType = .parametric
        sfxPresenceCut.frequency = 3_200
        sfxPresenceCut.bandwidth = 1.4
        sfxPresenceCut.gain = -4.5
        sfxPresenceCut.bypass = false

        musicSpeed.pitch = 0
        musicSpeed.overlap = 8
        musicSpeed.rate = 1
        musicSpeed.bypass = true
    }

    public func preloadAll() {
        let names = [
            "jump1", "jump2", "jump3",
            "foot1", "foot2", "foot3", "foot4",
            "footc1", "footc2", "footc3", "footc4",
            "tumble", "wall", "glass1", "glass2",
            "obstacle1", "obstacle2", "obstacle3",
            "flap1", "flap2", "flap3",
            "bomb_pre", "bomb_launch", "bomb_explode", "bomb_hit",
            "crumble", "giant_leg", "giant_leg_release", "flyby",
        ]
        for name in names {
            _ = loadSFX(name)
        }
    }

    private func loadSFX(_ name: String) -> AVAudioPCMBuffer? {
        if let buffer = sfxBuffers[name] { return buffer }
        if missingSFX.contains(name) { return nil }
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "sound"),
              let buffer = Self.decode(url: url) else {
            missingSFX.insert(name)
            return nil
        }
        sfxBuffers[name] = buffer
        return buffer
    }

    // MARK: - Engine

    @discardableResult
    private func startEngineIfNeeded() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["VERGE_HEADLESS_AUDIO"] == "1" { return false }
        #endif
        if isEngineRunning, engine.isRunning { return true }
        if engineStartFailed { return false }

        if voices.isEmpty {
            let format = Self.highlightAudioFormat
            engine.attach(sfxMixer)
            engine.attach(sfxEQ)
            for _ in 0..<Self.voiceCount {
                let voice = Voice()
                engine.attach(voice.player)
                engine.attach(voice.speed)
                engine.connect(voice.player, to: voice.speed, format: format)
                engine.connect(voice.speed, to: sfxMixer, format: format)
                voices.append(voice)
            }
            engine.connect(sfxMixer, to: sfxEQ, format: format)
            engine.connect(sfxEQ, to: engine.mainMixerNode, format: format)

            engine.attach(musicMixer)
            engine.attach(musicSpeed)
            engine.attach(musicEQ)
            for node in musicLayerNodes {
                engine.attach(node)
                engine.connect(node, to: musicMixer, format: format)
            }
            engine.connect(musicMixer, to: musicSpeed, format: format)
            engine.connect(musicSpeed, to: musicEQ, format: format)
            engine.connect(musicEQ, to: engine.mainMixerNode, format: format)

            applyEQToHardware()
            applyMusicSpeedToHardware()

            configurationObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleConfigurationChange() }
            }
        }

        engine.mainMixerNode.outputVolume = isMuted ? 0 : 1
        engine.prepare()
        do {
            try engine.start()
        } catch {
            engineStartFailed = true
            isEngineRunning = false
            return false
        }
        isEngineRunning = true
        return true
    }

    private func handleConfigurationChange() {
        isEngineRunning = false
        for voice in voices { voice.busyUntil = 0 }
        guard startEngineIfNeeded() else { return }
        if tapInstalled {
            installTap()
        }
        if let key = currentMusicKey, !musicWasPaused, !isMuted, !isInGameOver,
           let buffers = musicLayerBuffers[key] {
            scheduleMusicLayers(buffers)
        }
    }

    // MARK: - Effect Playback

    private func playSFX(_ name: String, volume: Float = 0.75, rate: Float = 1.0, fallback: SynthAudioEngine.Cue) {
        guard !isMuted else { return }
        warmUp()
        if let buffer = loadSFX(name) {
            play(buffer: buffer, volume: volume, rate: rate)
        } else if let buffer = synth.nextCueBuffer(fallback) {
            play(buffer: buffer, volume: volume, rate: 1)
        }
    }

    private func playRandom(_ names: [String], volume: Float = 0.75, rate: Float = 1.0, fallback: SynthAudioEngine.Cue) {
        guard let pick = names.randomElement() else { return }
        playSFX(pick, volume: volume, rate: rate, fallback: fallback)
    }

    private func playSynth(_ cue: SynthAudioEngine.Cue, volume: Float, rate: Float = 1.0) {
        guard !isMuted else { return }
        warmUp()
        if let buffer = synth.nextCueBuffer(cue) {
            play(buffer: buffer, volume: volume, rate: rate)
        }
    }

    private func play(buffer source: AVAudioPCMBuffer, volume: Float, rate: Float) {
        guard startEngineIfNeeded(),
              let buffer = (source.format == Self.highlightAudioFormat ? source : Self.convert(source, to: Self.highlightAudioFormat)) else { return }
        let now = CACurrentMediaTime()
        let voice = voices.first(where: { $0.busyUntil <= now })
            ?? voices.min(by: { $0.busyUntil < $1.busyUntil })
        guard let voice else { return }
        let clampedRate = max(0.5, min(rate, 2.0))
        let clampedVol = max(0, min(volume * Self.sfxMasterGain, 1))
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate / Double(clampedRate)
        voice.busyUntil = now + duration
        // Offload AVAudioPlayerNode stop/schedule/play off the main thread so CoreAudio's
        // 21.3ms render quantum lock can never stall gameplay frames on landing or impact.
        let player = voice.player
        let speed = voice.speed
        Self.sfxQueue.async { [weak engine = self.engine] in
            guard let engine, engine.isRunning, player.engine === engine else { return }
            player.stop()
            speed.rate = clampedRate
            player.volume = clampedVol
            player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            player.play()
        }
    }

    // MARK: - Core Gameplay SFX

    public func playJump(isDouble: Bool = false) {
        if isDouble {
            // Dedicated buoyant harmonic double-jump cue (never harsh pitch-shifted jump).
            playSynth(.doubleJump, volume: 0.62)
        } else {
            playRandom(["jump1", "jump2", "jump3"], volume: 0.64, rate: Float.random(in: 0.97...1.03), fallback: .jump)
        }
    }

    public func playFootstep(onCrane: Bool = false) {
        if onCrane {
            playRandom(["footc1", "footc2", "footc3", "footc4"], volume: 0.50, rate: Float.random(in: 0.96...1.04), fallback: .footstepCrane)
        } else {
            playRandom(["foot1", "foot2", "foot3", "foot4"], volume: 0.46, rate: Float.random(in: 0.96...1.04), fallback: .footstepRoof)
        }
    }

    public func playStumble() {
        playSFX("tumble", volume: 0.80, rate: Float.random(in: 0.97...1.03), fallback: .stumble)
    }

    public func playWallHit() {
        playSFX("wall", volume: 0.86, rate: 1.0, fallback: .wallHit)
    }

    public func playWindowShatter() {
        playRandom(["glass1", "glass2"], volume: 0.74, rate: Float.random(in: 0.96...1.04), fallback: .glassShatter)
    }

    public func playObstacleHit() {
        playRandom(["obstacle1", "obstacle2", "obstacle3"], volume: 0.74, rate: Float.random(in: 0.96...1.04), fallback: .obstacleHit)
    }

    public func playFlap() {
        playRandom(["flap1", "flap2", "flap3"], volume: 0.42, rate: Float.random(in: 0.95...1.05), fallback: .flap)
    }

    public func playBombPre() {
        playSFX("bomb_pre", volume: 0.68, rate: 1.0, fallback: .bombPre)
    }

    public func playBombLaunch() {
        playSFX("bomb_launch", volume: 0.78, rate: 1.0, fallback: .bombLaunch)
    }

    public func playBombExplode() {
        playSFX("bomb_explode", volume: 0.88, rate: Float.random(in: 0.96...1.04), fallback: .bombExplode)
    }

    public func playBombHit() {
        playSFX("bomb_hit", volume: 0.84, rate: 1.0, fallback: .bombHit)
    }

    public func playCrumble() {
        playSFX("crumble", volume: 0.76, rate: Float.random(in: 0.96...1.04), fallback: .crumble)
    }

    public func playGiantLeg() {
        playSFX("giant_leg", volume: 0.86, rate: 1.0, fallback: .giantLeg)
    }

    public func playGiantLegRelease() {
        playSFX("giant_leg_release", volume: 0.80, rate: 1.0, fallback: .giantLegRelease)
    }

    public func playFlyby() {
        playSFX("flyby", volume: 0.68, rate: Float.random(in: 0.97...1.03), fallback: .flyby)
    }

    // MARK: - Dedicated Cohesive Musical Action Cues

    /// Satisfying warm harmonic fifth chime for perfect edge jumps and milestones.
    public func playPerfect() {
        playSynth(.perfect, volume: 0.74)
    }

    /// Crisp joyful coin/dollar pickup chime with a subtle pentatonic pitch step on rapid streaks.
    public func playCollectible() {
        let now = CACurrentMediaTime()
        if now - lastCollectibleTime < 0.85 {
            collectibleStreak = min(collectibleStreak + 1, 5)
        } else {
            collectibleStreak = 0
        }
        lastCollectibleTime = now
        // Pentatonic upward steps: 0, +2, +4, +7, +9, +12 semitones (capped gentle).
        let semitones: [Float] = [0, 2, 4, 7, 9, 12]
        let ratio = pow(2.0, semitones[collectibleStreak] / 12.0)
        playSynth(.collectible, volume: 0.56, rate: min(ratio, 1.35))
    }

    /// Smooth silky parkour swoosh (replaces old slow-crumble pitch hack).
    public func playSlide() {
        playSynth(.slide, volume: 0.58)
    }

    /// Punchy sub-thump + silky futuristic energy whoosh (replaces old pitched-flyby hack).
    public func playDash() {
        playSynth(.dash, volume: 0.76)
    }

    /// Crisp metallic deflection ring + triumphant ascending fifth chime for Boss Parry.
    public func playBossParry() {
        playSynth(.bossParry, volume: 0.80)
    }

    // MARK: - Ability-Active Audio State

    /// Backwards-compatible parameterless pickup cue.
    public func playAbilityPickup() {
        playSynth(.abilityPickup, volume: 0.76)
    }

    /// Tailored pickup cue that immediately engages the ability's ongoing audio filter/tempo state.
    public func playAbilityPickup(ability: RunAbility) {
        let cue: SynthAudioEngine.Cue
        switch ability {
        case .slowMotion:
            cue = .abilityPickupSlowMo
        case .rush, .grow:
            cue = .abilityPickupPower
        default:
            cue = .abilityPickup
        }
        playSynth(cue, volume: 0.78)
        setAbilityAudioState(ability, remaining: ability.duration)
    }

    /// Clean, gentle double-pulse warning cue for the final 1.5s of an active ability.
    public func playAbilityWarning() {
        playSynth(.abilityWarning, volume: 0.66)
    }

    /// Crisp soft power-down chime when an ability expires, restoring the normal music mix.
    public func playAbilityEnd() {
        let hadAbility = activeAudioAbility != nil
        activeAudioAbility = nil
        abilityWarningFired = false
        if !isInDeathTransition {
            refreshFilterTargets()
        }
        if hadAbility || !isInDeathTransition {
            playSynth(.abilityEnd, volume: 0.70)
        }
    }

    /// Updates ongoing ability filter/tempo state and triggers the 1.5s ending warning once.
    public func setAbilityAudioState(_ ability: RunAbility?, remaining: TimeInterval) {
        if ability != activeAudioAbility {
            activeAudioAbility = ability
            abilityWarningFired = false
        }
        if let ability {
            if remaining > 0, remaining <= RunAbility.endingWarning, !abilityWarningFired {
                abilityWarningFired = true
                playAbilityWarning()
            }
            if ability == .slowMotion, !isInDeathTransition {
                musicTargetRate = Self.slowMoPlaybackRate
            }
        }
        if !isInDeathTransition {
            refreshFilterTargets()
        }
    }

    // MARK: - Death & Game-Over Transitions

    /// Immediately ducks & low-pass muffles the music on death with a gentle slowdown
    /// and plays a cause-tailored impact/drop cue.
    public func beginDeathTransition(reason: DeathReason) {
        transitionFadeTask?.cancel()
        transitionFadeTask = nil
        isInDeathTransition = true
        isInGameOver = false
        lastDeathReason = reason
        activeAudioAbility = nil
        abilityWarningFired = false

        targetLowPassFrequency = Self.deathLowPassHz
        targetHighShelfGain = -6
        targetLowShelfGain = 1
        targetMusicDuck = 0.14
        musicTargetRate = Self.deathPlaybackRate

        let cue: SynthAudioEngine.Cue
        switch reason {
        case .fall: cue = .deathFall
        case .water: cue = .deathWater
        case .wall, .cityCast: cue = .deathImpact
        case .bomb, .bossProjectile, .bossCatch: cue = .deathDramatic
        }
        playSynth(cue, volume: 0.80)
    }

    /// Plays the musical game-over cadence and smoothly fades the muffled bed out.
    public func playGameOver(reason: DeathReason) {
        isInDeathTransition = true
        isInGameOver = true
        lastDeathReason = reason
        activeAudioAbility = nil
        abilityWarningFired = false

        targetLowPassFrequency = Self.deathLowPassHz
        targetHighShelfGain = -8
        targetLowShelfGain = 0
        targetMusicDuck = 0
        musicTargetRate = Self.deathPlaybackRate

        let cue: SynthAudioEngine.Cue
        switch reason {
        case .fall: cue = .gameOverFall
        case .water: cue = .gameOverWater
        case .wall, .cityCast: cue = .gameOverImpact
        case .bomb, .bossProjectile, .bossCatch: cue = .gameOverDramatic
        }
        playSynth(cue, volume: 0.82)
        startGameOverFadeTask()
    }

    private func startGameOverFadeTask() {
        transitionFadeTask?.cancel()
        // Smoothly finish the filter/duck fade even when GameScene stops calling followRunSpeed.
        transitionFadeTask = Task { @MainActor [weak self] in
            for _ in 0..<18 {
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard let self, !Task.isCancelled, self.isInGameOver else { return }
                self.stepMusicMix(dt: 0.03)
                if self.currentMusicDuck <= 0.005 {
                    self.currentMusicDuck = 0
                    self.applyLayerGainsToHardware()
                    if self.isEngineRunning {
                        for node in self.musicLayerNodes { node.pause() }
                    }
                    return
                }
            }
        }
    }

    // MARK: - Music Playback

    private static func bedKey(track: MusicTrack, isTitle: Bool) -> String {
        "\(track.rawValue)-\(isTitle ? "title" : "game")"
    }

    public func playMusic(track: MusicTrack, isTitle: Bool) {
        let key = Self.bedKey(track: track, isTitle: isTitle)
        let wasInDeathOrGameOver = isInDeathTransition || isInGameOver

        // Always clear death/game-over/ability state when transitioning music (e.g. menu or retry).
        transitionFadeTask?.cancel()
        transitionFadeTask = nil
        isInDeathTransition = false
        isInGameOver = false
        activeAudioAbility = nil
        abilityWarningFired = false
        collectibleStreak = 0
        targetMusicDuck = 1

        if currentMusicKey == key || loadingMusicKey == key, !wasInDeathOrGameOver {
            musicWasPaused = false
            refreshFilterTargets()
            updateMusicVolume()
            if !isMuted, isEngineRunning, let buffers = musicLayerBuffers[key] {
                let anyPlaying = musicLayerNodes.prefix(buffers.count).contains(where: \.isPlaying)
                if !anyPlaying {
                    scheduleMusicLayers(buffers)
                }
            }
            updateBeatMonitor()
            return
        }

        stopMusicNodes()
        currentMusicTrack = track
        currentMusicIsTitle = isTitle
        currentMusicKey = key
        musicWasPaused = false
        musicElapsedBeforePause = 0
        musicBeatsPlayed = 0
        lastFiredBeatIndex = -1
        musicRate = 1
        musicTargetRate = 1
        musicIntensity = 0
        musicTargetIntensity = 0
        layerGains = Self.layerWeights(forIntensity: 0, isTitle: isTitle)
        currentMusicDuck = 1
        targetMusicDuck = 1
        refreshFilterTargets()
        currentLowPassFrequency = targetLowPassFrequency
        currentHighShelfGain = targetHighShelfGain
        currentLowShelfGain = targetLowShelfGain
        applyEQToHardware()
        applyMusicSpeedToHardware()
        musicStartedAt = CACurrentMediaTime()

        if let cached = musicLayerBuffers[key] {
            isPlayingSynthMusic = false
            beginMusicLayers(key: key, buffers: cached, synth: false)
            return
        }

        let urls = Self.bundledMusicURLs(for: track, isTitle: isTitle)
        guard !urls.isEmpty else {
            warmUp()
            if isTitle, let bed = synth.musicBedBuffer(track: track, isTitle: true),
               let buffer = Self.convert(bed, to: Self.highlightAudioFormat) {
                musicLayerBuffers[key] = [buffer]
                beginMusicLayers(key: key, buffers: [buffer], synth: true)
            } else if !isTitle, let layers = synth.musicLayerBuffers(track: track) {
                let converted = layers.compactMap { Self.convert($0, to: Self.highlightAudioFormat) }
                if !converted.isEmpty {
                    musicLayerBuffers[key] = converted
                    beginMusicLayers(key: key, buffers: converted, synth: true)
                }
            }
            updateBeatMonitor()
            return
        }

        // Reset any lingering transition/death state whenever a track is explicitly started or switched.
        transitionFadeTask?.cancel()
        transitionFadeTask = nil
        isInDeathTransition = false
        isInGameOver = false
        activeAudioAbility = nil
        abilityWarningFired = false

        // Decode bundled stems off the main thread so scene transitions stay smooth.
        warmUp()
        musicLoadToken &+= 1
        let token = musicLoadToken
        loadingMusicKey = key
        isPlayingSynthMusic = false
        updateBeatMonitor()

        // Reuse the already-decoded buffer for the opposite mode (title <-> gameplay) when both
        // use the single master file, avoiding a huge redundant decode spike when tapping Play.
        let oppositeKey = Self.bedKey(track: track, isTitle: !isTitle)
        if urls.count == 1, let shared = musicLayerBuffers[oppositeKey], shared.count == 1 {
            loadingMusicKey = nil
            musicLayerBuffers[key] = shared
            beginMusicLayers(key: key, buffers: shared, synth: false)
            return
        }

        Task.detached(priority: .userInitiated) { [weak self] in
            let decoded = urls.compactMap { AudioManager.decode(url: $0) }
            let aligned = AudioManager.alignLoopBuffers(decoded)
            await MainActor.run {
                guard let manager = self else { return }
                guard manager.musicLoadToken == token, manager.loadingMusicKey == key else { return }
                manager.loadingMusicKey = nil
                guard !aligned.isEmpty else { return }
                // Keep both title and gameplay sets for the active track cached for instant switches.
                manager.musicLayerBuffers = manager.musicLayerBuffers.filter { $0.key.hasPrefix("\(track.rawValue)-") }
                manager.musicLayerBuffers[key] = aligned
                manager.beginMusicLayers(key: key, buffers: aligned, synth: false)
            }
        }
    }

    /// Resolves bundled `.m4a` URLs: title arrangement, or 4 adaptive gameplay stems (falling back to master `.m4a`).
    private static func bundledMusicURLs(for track: MusicTrack, isTitle: Bool) -> [URL] {
        if isTitle {
            let base = (track.titleFile as NSString).deletingPathExtension
            if let url = Bundle.main.url(forResource: base, withExtension: "m4a", subdirectory: "music") {
                return [url]
            }
            return []
        }
        let stemURLs = (0..<musicLayerCount).compactMap { idx in
            Bundle.main.url(forResource: "\(track.rawValue)-l\(idx)", withExtension: "m4a", subdirectory: "music")
        }
        if stemURLs.count == musicLayerCount {
            return stemURLs
        }
        let masterBase = (track.gameplayFile as NSString).deletingPathExtension
        if let url = Bundle.main.url(forResource: masterBase, withExtension: "m4a", subdirectory: "music") {
            return [url]
        }
        return []
    }

    /// Trims all stem buffers to the exact minimum frame count so multi-layer loops never drift.
    private nonisolated static func alignLoopBuffers(_ buffers: [AVAudioPCMBuffer]) -> [AVAudioPCMBuffer] {
        guard buffers.count > 1, let minFrames = buffers.map(\.frameLength).min(), minFrames > 0 else {
            return buffers
        }
        for buffer in buffers {
            buffer.frameLength = minFrames
        }
        return buffers
    }

    private func beginMusicLayers(key: String, buffers: [AVAudioPCMBuffer], synth isSynth: Bool) {
        currentMusicKey = key
        isPlayingSynthMusic = isSynth
        musicLayerBuffers[key] = buffers
        musicElapsedBeforePause = 0
        musicBeatsPlayed = 0
        lastFiredBeatIndex = -1
        musicStartedAt = CACurrentMediaTime()
        updateBeatMonitor()
        guard startEngineIfNeeded() else { return }
        scheduleMusicLayers(buffers)
    }

    private func scheduleMusicLayers(_ buffers: [AVAudioPCMBuffer]) {
        for node in musicLayerNodes { node.stop() }
        applyEQToHardware()
        applyMusicSpeedToHardware()
        applyLayerGainsToHardware()

        let activeCount = min(buffers.count, musicLayerNodes.count)
        guard activeCount > 0 else { return }

        // Always reset buffers and start cleanly without passing a stale `outputNode.lastRenderTime`
        // (on real iOS hardware, passing a stale/48kHz renderTime after `stop()` causes silent or
        // garbled delayed playback on AVAudioPlayerNode).
        for idx in 0..<activeCount {
            musicLayerNodes[idx].scheduleBuffer(buffers[idx], at: nil, options: [.loops], completionHandler: nil)
        }
        if !musicWasPaused, !isMuted {
            for idx in 0..<activeCount {
                musicLayerNodes[idx].play()
            }
        }
    }

    private func stopMusicNodes() {
        musicLoadToken &+= 1
        loadingMusicKey = nil
        if isEngineRunning || !voices.isEmpty {
            for node in musicLayerNodes { node.stop() }
        }
    }

    public func pauseMusic() {
        guard !musicWasPaused else { return }
        foldMusicClock()
        musicWasPaused = true
        if isEngineRunning {
            for node in musicLayerNodes { node.pause() }
        }
        updateBeatMonitor()
    }

    public func resumeMusic() {
        musicWasPaused = false
        musicStartedAt = CACurrentMediaTime()
        updateMusicVolume()
        if !isMuted, isEngineRunning, let key = currentMusicKey, let buffers = musicLayerBuffers[key] {
            let activeCount = min(buffers.count, musicLayerNodes.count)
            for idx in 0..<activeCount where !musicLayerNodes[idx].isPlaying {
                musicLayerNodes[idx].play()
            }
        }
        updateBeatMonitor()
    }

    public func stopMusic() {
        transitionFadeTask?.cancel()
        transitionFadeTask = nil
        musicWasPaused = false
        musicElapsedBeforePause = 0
        musicBeatsPlayed = 0
        lastFiredBeatIndex = -1
        musicRate = 1
        musicTargetRate = 1
        musicIntensity = 0
        musicTargetIntensity = 0
        layerGains = [1, 0, 0, 0]
        activeAudioAbility = nil
        abilityWarningFired = false
        isInDeathTransition = false
        isInGameOver = false
        currentMusicDuck = 1
        targetMusicDuck = 1
        currentLowPassFrequency = Self.normalLowPassHz
        targetLowPassFrequency = Self.normalLowPassHz
        currentHighShelfGain = 0
        targetHighShelfGain = 0
        currentLowShelfGain = 0
        targetLowShelfGain = 0
        applyEQToHardware()
        applyMusicSpeedToHardware()
        musicStartedAt = 0
        stopMusicNodes()
        currentMusicKey = nil
        currentMusicTrack = nil
        isPlayingSynthMusic = false
        updateBeatMonitor()
    }

    public func setMuted(_ muted: Bool) {
        isMuted = muted
    }

    // MARK: - Beat Clock & Rhythm Window

    /// Actual audible playback rate (1.0 whenever `AVAudioUnitTimePitch` is bypassed).
    private var effectivePlaybackRate: Double {
        musicSpeed.bypass ? 1.0 : Double(musicRate)
    }

    /// Beat clock of the active music track, mathematically locked to actual playback rate.
    public var beatPhase: SynthAudioEngine.BeatPhase {
        guard currentMusicKey != nil,
              !musicWasPaused,
              !isMuted,
              !isInGameOver,
              let track = currentMusicTrack else {
            return .idle
        }
        let baseBPM = SynthAudioEngine.tempo(for: track, isTitle: currentMusicIsTitle)
        let bpm = baseBPM * effectivePlaybackRate
        let live = max(0, CACurrentMediaTime() - musicStartedAt)
        let beatFloat = musicBeatsPlayed + live * bpm / 60.0
        let beatIndex = Int(floor(beatFloat))
        let phase = beatFloat - floor(beatFloat)
        let barFloat = beatFloat / 4.0
        let barPhase = barFloat - floor(barFloat)
        return SynthAudioEngine.BeatPhase(
            bpm: bpm,
            beatIndex: beatIndex,
            phase: phase,
            barPhase: barPhase,
            elapsed: musicElapsedBeforePause + live,
            isPlaying: true
        )
    }

    /// True when the active music beat clock is inside the rhythm bonus window.
    public func isInBeatWindow(tolerance: Double = 0.16) -> Bool {
        let bp = beatPhase
        guard bp.isPlaying else { return false }
        return bp.phase <= tolerance || bp.phase >= (1.0 - tolerance)
    }

    private func updateBeatMonitor() {
        guard onBeat != nil, currentMusicKey != nil, !musicWasPaused, !isMuted, !isInGameOver else {
            beatMonitorTask?.cancel()
            beatMonitorTask = nil
            return
        }
        guard beatMonitorTask == nil else { return }
        beatMonitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000)
                guard let self, !Task.isCancelled else { return }
                self.checkBeatCallback()
            }
        }
    }

    private func checkBeatCallback() {
        guard let handler = onBeat else { return }
        let bp = beatPhase
        guard bp.isPlaying, bp.beatIndex != lastFiredBeatIndex else { return }
        lastFiredBeatIndex = bp.beatIndex
        handler(bp.beatIndex, bp)
    }

    // MARK: - Dynamic Pacing, Layer Crossfades & EQ Smoothing

    /// Gentle, capped playback rate for a run speed & time scale.
    /// Normal gameplay scales smoothly from `1.00x` up to `1.10x` (`1.12x` max during `.rush`).
    /// Slow motion glides smoothly to `0.84x` with pitch preserved. Title stays at `1.00x`.
    public static func musicRate(
        forRunSpeed speed: CGFloat,
        timeScale: Double,
        isTitle: Bool,
        ability: RunAbility? = nil
    ) -> Float {
        guard !isTitle else { return 1.0 }
        let isSlowMo = timeScale < 0.95 || ability == .slowMotion
        if isSlowMo {
            let effectiveScale = ability == .slowMotion ? min(timeScale, RunAbility.slowMotion.timeScale) : timeScale
            let slowFactor = max(0.0, min(1.0, (1.0 - effectiveScale) / 0.4))
            return Float(1.0 - (1.0 - Double(slowMoPlaybackRate)) * slowFactor)
        }
        let start = 150.0
        let top = 700.0
        let t = min(1.0, max(0.0, (Double(speed) - start) / (top - start)))
        let eased = t * t * (3.0 - 2.0 * t)
        let rushBonus: Double = (ability == .rush) ? 0.02 : 0.0
        return min(maxPlaybackRate, Float(1.0 + 0.10 * eased + rushBonus))
    }

    /// Maps run speed (`150 → 650`) and ability state to normalized intensity (`0...1`).
    public static func musicIntensity(
        forRunSpeed speed: CGFloat,
        timeScale: Double,
        isTitle: Bool,
        ability: RunAbility? = nil
    ) -> Float {
        guard !isTitle else { return 0 }
        let t = min(1.0, max(0.0, (Double(speed) - 150.0) / 500.0))
        var intensity = Float(t)
        if timeScale < 0.95 || ability == .slowMotion {
            intensity *= 0.50
        } else if let ability {
            switch ability {
            case .rush: intensity = min(1, intensity + 0.22)
            case .grow: intensity = min(1, intensity + 0.18)
            case .magnet, .springShoes, .tripleJump, .briefcaseGuard: intensity = min(1, intensity + 0.15)
            case .umbrellaGlide, .shrink: intensity = min(1, intensity + 0.10)
            case .slowMotion: break
            }
        }
        return max(0, min(1, intensity))
    }

    /// Smooth 4-layer stem weights (Base, Groove, Drive, Climax) for a given intensity.
    public static func layerWeights(forIntensity intensity: Float, isTitle: Bool) -> [Float] {
        guard !isTitle else { return [1, 0, 0, 0] }
        let x = max(0, min(1, intensity))
        return [
            1.0,
            smoothstep(0.08, 0.32, x),
            smoothstep(0.32, 0.62, x),
            smoothstep(0.62, 0.90, x),
        ]
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ value: Float) -> Float {
        let t = max(0, min(1, (value - edge0) / max(edge1 - edge0, 1e-5)))
        return t * t * (3 - 2 * t)
    }

    /// Call once per gameplay frame. Drives adaptive stem layers, capped tempo easing,
    /// ability EQ sweeps, and death transition ducking smoothly.
    public func followRunSpeed(_ speed: CGFloat, timeScale: Double, dt: TimeInterval) {
        if isInDeathTransition {
            stepMusicMix(dt: dt)
            return
        }
        guard currentMusicKey != nil, !currentMusicIsTitle else {
            musicTargetRate = 1
            musicTargetIntensity = 0
            refreshFilterTargets()
            stepMusicMix(dt: dt)
            return
        }

        musicTargetRate = Self.musicRate(
            forRunSpeed: speed,
            timeScale: timeScale,
            isTitle: false,
            ability: activeAudioAbility
        )
        musicTargetIntensity = Self.musicIntensity(
            forRunSpeed: speed,
            timeScale: timeScale,
            isTitle: false,
            ability: activeAudioAbility
        )
        refreshFilterTargets()
        stepMusicMix(dt: dt)
        checkBeatCallback()
    }

    private func refreshFilterTargets() {
        if isInDeathTransition {
            targetLowPassFrequency = Self.deathLowPassHz
            targetHighShelfGain = isInGameOver ? -8 : -6
            targetLowShelfGain = isInGameOver ? 0 : 1
            targetMusicDuck = isInGameOver ? 0 : 0.14
            return
        }
        if currentMusicIsTitle {
            targetLowPassFrequency = Self.titleLowPassHz
            targetHighShelfGain = -1.5
            targetLowShelfGain = 1.0
            targetMusicDuck = 1.0
            return
        }
        guard let ability = activeAudioAbility else {
            targetLowPassFrequency = Self.normalLowPassHz
            targetHighShelfGain = 0
            targetLowShelfGain = 0
            targetMusicDuck = 1.0
            return
        }
        switch ability {
        case .slowMotion:
            targetLowPassFrequency = Self.slowMoLowPassHz
            targetHighShelfGain = -4.0
            targetLowShelfGain = 2.5
            targetMusicDuck = 0.85
        case .rush:
            targetLowPassFrequency = 20_000
            targetHighShelfGain = 3.5
            targetLowShelfGain = 1.5
            targetMusicDuck = 1.04
        case .grow:
            targetLowPassFrequency = 19_000
            targetHighShelfGain = 2.0
            targetLowShelfGain = 3.5
            targetMusicDuck = 1.02
        case .magnet, .springShoes, .tripleJump, .briefcaseGuard:
            targetLowPassFrequency = 20_000
            targetHighShelfGain = 2.8
            targetLowShelfGain = 0.5
            targetMusicDuck = 1.02
        case .umbrellaGlide, .shrink:
            targetLowPassFrequency = 19_500
            targetHighShelfGain = 2.5
            targetLowShelfGain = -1.5
            targetMusicDuck = 1.0
        }
    }

    private func stepMusicMix(dt: TimeInterval) {
        let clampedDt = max(0, min(dt, 0.25))
        foldMusicClock()

        let rateBlend = Float(min(1, clampedDt * (isInDeathTransition ? 5.5 : 3.2)))
        let clampedTargetRate = min(Self.maxPlaybackRate, max(0.74, musicTargetRate))
        musicRate += (clampedTargetRate - musicRate) * rateBlend
        if abs(musicRate - clampedTargetRate) < 0.0015 { musicRate = clampedTargetRate }
        applyMusicSpeedToHardware()

        let intensityBlend = Float(min(1, clampedDt * 2.8))
        musicIntensity += (musicTargetIntensity - musicIntensity) * intensityBlend
        if abs(musicIntensity - musicTargetIntensity) < 0.002 { musicIntensity = musicTargetIntensity }

        let targetWeights = Self.layerWeights(forIntensity: musicIntensity, isTitle: currentMusicIsTitle)
        let layerBlend = Float(min(1, clampedDt * 3.0))
        for i in 0..<Self.musicLayerCount {
            layerGains[i] += (targetWeights[i] - layerGains[i]) * layerBlend
            if abs(layerGains[i] - targetWeights[i]) < 0.002 { layerGains[i] = targetWeights[i] }
        }

        // Exponential frequency interpolation feels perceptually linear on low-pass sweeps.
        let eqBlend = Float(min(1, clampedDt * (isInDeathTransition ? 7.5 : 5.0)))
        let logCurr = log(max(200, currentLowPassFrequency))
        let logTarget = log(max(200, targetLowPassFrequency))
        currentLowPassFrequency = exp(logCurr + (logTarget - logCurr) * eqBlend)
        if abs(currentLowPassFrequency - targetLowPassFrequency) < 15 {
            currentLowPassFrequency = targetLowPassFrequency
        }
        currentHighShelfGain += (targetHighShelfGain - currentHighShelfGain) * eqBlend
        currentLowShelfGain += (targetLowShelfGain - currentLowShelfGain) * eqBlend

        let duckBlend = Float(min(1, clampedDt * (isInDeathTransition ? 6.5 : 4.0)))
        currentMusicDuck += (targetMusicDuck - currentMusicDuck) * duckBlend
        if abs(currentMusicDuck - targetMusicDuck) < 0.003 { currentMusicDuck = targetMusicDuck }

        applyEQToHardware()
        applyLayerGainsToHardware()
        musicStartedAt = CACurrentMediaTime()
    }

    private func applyMusicSpeedToHardware() {
        musicSpeed.pitch = 0
        musicSpeed.rate = musicRate
        musicSpeed.bypass = abs(musicRate - 1.0) < Self.timePitchBypassThreshold
    }

    private func applyEQToHardware() {
        musicEQ.bands[0].frequency = max(200, min(20_000, currentLowPassFrequency))
        musicEQ.bands[1].gain = max(-12, min(6, currentHighShelfGain))
        musicEQ.bands[2].gain = max(-6, min(6, currentLowShelfGain))
    }

    private func applyLayerGainsToHardware() {
        let baseVolume = isPlayingSynthMusic ? SynthAudioEngine.bedVolume : musicVolume
        let master = isMuted ? 0 : max(0, min(1.0, baseVolume * currentMusicDuck))
        musicMixer.outputVolume = master

        let activeCount = currentMusicKey.flatMap { musicLayerBuffers[$0]?.count } ?? 1
        for i in 0..<Self.musicLayerCount {
            if activeCount <= 1 {
                // Single-buffer mode (title or fallback master): Layer 0 carries the full bed.
                musicLayerNodes[i].volume = (i == 0) ? 1.0 : 0.0
            } else {
                musicLayerNodes[i].volume = layerGains[i]
            }
        }
    }

    private func foldMusicClock() {
        guard currentMusicKey != nil, !musicWasPaused, !isInGameOver, let track = currentMusicTrack else { return }
        let live = max(0, CACurrentMediaTime() - musicStartedAt)
        let bpm = SynthAudioEngine.tempo(for: track, isTitle: currentMusicIsTitle) * effectivePlaybackRate
        musicBeatsPlayed += live * bpm / 60.0
        musicElapsedBeforePause += live
    }

    private func updateMusicVolume() {
        synth.setMuted(isMuted)
        if isEngineRunning {
            engine.mainMixerNode.outputVolume = isMuted ? 0 : 1
        }
        applyLayerGainsToHardware()
        guard let key = currentMusicKey else { return }
        if isMuted {
            if isEngineRunning {
                for node in musicLayerNodes { node.pause() }
            }
        } else if !musicWasPaused, !isInGameOver, isEngineRunning,
                  let buffers = musicLayerBuffers[key] {
            let anyPlaying = musicLayerNodes.prefix(buffers.count).contains(where: \.isPlaying)
            if !anyPlaying {
                scheduleMusicLayers(buffers)
            }
        }
    }

    // MARK: - Highlight Capture

    /// Starts delivering the game's mixed output as `highlightAudioFormat` buffers.
    public func beginHighlightAudioTap(_ handler: @escaping @Sendable (AVAudioPCMBuffer, TimeInterval) -> Void) {
        warmUp()
        tapState.handler = handler
        guard startEngineIfNeeded() else { return }
        installTap()
    }

    public func endHighlightAudioTap() {
        if tapInstalled {
            engine.mainMixerNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        tapState.handler = nil
    }

    private func installTap() {
        let mixer = engine.mainMixerNode
        if tapInstalled {
            mixer.removeTap(onBus: 0)
            tapInstalled = false
        }
        let inputFormat = mixer.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else { return }
        let state = tapState
        state.converter = inputFormat == Self.highlightAudioFormat
            ? nil
            : AVAudioConverter(from: inputFormat, to: Self.highlightAudioFormat)
        let frames = AVAudioFrameCount(inputFormat.sampleRate * 0.02)
        mixer.installTap(onBus: 0, bufferSize: max(frames, 256), format: inputFormat) { buffer, time in
            state.deliver(buffer, time: time)
        }
        tapInstalled = true
    }

    // MARK: - Decoding

    /// Reads an audio file fully and converts it to `highlightAudioFormat`.
    nonisolated static func decode(url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let frames = AVAudioFrameCount(file.length)
        guard frames > 0,
              let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
              (try? file.read(into: source)) != nil else { return nil }
        return convert(source, to: highlightAudioFormat)
    }

    /// Converts sample rate and channel count. Returns `source` when it already matches.
    nonisolated static func convert(_ source: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if source.format == format { return source }
        guard let converter = AVAudioConverter(from: source.format, to: format) else { return nil }
        let ratio = format.sampleRate / source.format.sampleRate
        let capacity = AVAudioFrameCount((Double(source.frameLength) * ratio).rounded(.up)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        let feeder = ConverterFeeder(buffer: source)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            feeder.next(outStatus)
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }
}

/// Hands one buffer to an `AVAudioConverter` exactly once.
private final class ConverterFeeder: @unchecked Sendable {
    private let buffer: AVAudioPCMBuffer
    private let endStatus: AVAudioConverterInputStatus
    private var consumed = false

    init(buffer: AVAudioPCMBuffer, endStatus: AVAudioConverterInputStatus = .endOfStream) {
        self.buffer = buffer
        self.endStatus = endStatus
    }

    func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        if consumed {
            status.pointee = endStatus
            return nil
        }
        consumed = true
        status.pointee = .haveData
        return buffer
    }
}

/// Converts tapped mixer output to the highlight format and forwards it.
private final class HighlightTapState: @unchecked Sendable {
    private let lock = NSLock()
    private var storedHandler: (@Sendable (AVAudioPCMBuffer, TimeInterval) -> Void)?
    var converter: AVAudioConverter?

    var handler: (@Sendable (AVAudioPCMBuffer, TimeInterval) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedHandler }
        set { lock.lock(); storedHandler = newValue; lock.unlock() }
    }

    func deliver(_ buffer: AVAudioPCMBuffer, time: AVAudioTime) {
        guard let handler else { return }
        let startHost = time.isHostTimeValid ? AVAudioTime.seconds(forHostTime: time.hostTime) : CACurrentMediaTime()
        let endHost = startHost + Double(buffer.frameLength) / buffer.format.sampleRate
        guard let converter else {
            handler(buffer, endHost)
            return
        }
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return }
        let feeder = ConverterFeeder(buffer: buffer, endStatus: .noDataNow)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            feeder.next(outStatus)
        }
        guard status != .error, output.frameLength > 0 else { return }
        handler(output, endHost)
    }
}
