import AVFoundation
import Foundation

/// Pooled sound-effect and looping music manager for Verge.
///
/// Loads `.caf` sound effects from `Bundle.main/sound/` and `.mp3` tracks from
/// `Bundle.main/music/` when they are present. Any cue or track whose file is
/// missing is played from `SynthAudioEngine` instead, so a fresh clone without
/// `BundleAssets` still has a complete, original soundscape. Modded action cues
/// (perfect edge jump, slide, surge/dash) pitch-shift the bundled effects via
/// `AVAudioPlayer.rate`, and use dedicated synth voices when those are absent.
@MainActor
public final class AudioManager {
    public static let shared = AudioManager()

    private static let muteStorageKey = "verge.isMuted"

    private static let sfxQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.sfx", qos: .userInteractive)

    private final class VoicePool: @unchecked Sendable {
        let players: [AVAudioPlayer]
        private var cursor = 0

        init(url: URL, voiceCount: Int) {
            var created: [AVAudioPlayer] = []
            created.reserveCapacity(voiceCount)
            for _ in 0..<voiceCount {
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    player.enableRate = true
                    player.prepareToPlay()
                    created.append(player)
                }
            }
            self.players = created
        }

        func play(volume: Float, rate: Float = 1.0) {
            guard !players.isEmpty else { return }
            let clampedRate = max(0.5, min(rate, 2.0))
            // Run AVAudioPlayer IPC/lock calls off the main thread so footsteps,
            // jumps, glass shatters, and explosions never stall the render loop.
            AudioManager.sfxQueue.async { [weak self] in
                guard let self else { return }
                let player: AVAudioPlayer
                if let idle = self.players.first(where: { !$0.isPlaying }) {
                    player = idle
                } else {
                    player = self.players[self.cursor % self.players.count]
                    self.cursor &+= 1
                    player.stop()
                }
                player.currentTime = 0
                player.volume = volume
                player.rate = clampedRate
                player.play()
            }
        }
    }

    private var sfxPools: [String: VoicePool] = [:]
    private var musicPlayer: AVAudioPlayer?
    private var currentMusicKey: String?
    private var currentMusicTrack: MusicTrack?
    private var currentMusicIsTitle = true
    private var musicStartedAt: TimeInterval = 0
    private var musicElapsedBeforePause: TimeInterval = 0
    private var musicWasPaused = false
    private var didWarmUp = false
    private let musicVolume: Float = 0.58

    /// Procedural fallback used whenever a bundled sound or track is missing.
    public let synth = SynthAudioEngine()
    /// True while the current music is the synthesized bed rather than an `.mp3`.
    public private(set) var isPlayingSynthMusic = false
    /// Beat callback for the synth music bed (Milestone 3 hook). Not fired for `.mp3` playback.
    public var onBeat: SynthAudioEngine.BeatHandler? {
        get { synth.onBeat }
        set { synth.onBeat = newValue }
    }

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
        synth.setMuted(isMuted)
        // Sound pools are built in `warmUp()` after the first frame.
    }

    /// Builds the sound-effect voice pools once, then renders the synth cues and
    /// starts the synth engine. Missing files fall back to synthesized voices.
    public func warmUp() {
        guard !didWarmUp else { return }
        didWarmUp = true
        preloadAll()
        synth.prepare()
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

    public func preloadAll() {
        let specs: [(name: String, voices: Int)] = [
            ("jump1", 3), ("jump2", 3), ("jump3", 3),
            ("foot1", 3), ("foot2", 3), ("foot3", 3), ("foot4", 3),
            ("footc1", 3), ("footc2", 3), ("footc3", 3), ("footc4", 3),
            ("tumble", 2),
            ("wall", 2),
            ("glass1", 3), ("glass2", 3),
            ("obstacle1", 2), ("obstacle2", 2), ("obstacle3", 2),
            ("flap1", 3), ("flap2", 3), ("flap3", 3),
            ("bomb_pre", 2), ("bomb_launch", 2), ("bomb_explode", 2), ("bomb_hit", 2),
            ("crumble", 2),
            ("giant_leg", 2), ("giant_leg_release", 2),
            ("flyby", 2),
        ]

        for spec in specs {
            if let url = Bundle.main.url(forResource: spec.name, withExtension: "caf", subdirectory: "sound") {
                sfxPools[spec.name] = VoicePool(url: url, voiceCount: spec.voices)
            }
        }
    }

    /// True when a bundled `.caf` for `name` was loaded into a playable pool.
    private func hasFile(_ name: String) -> Bool {
        guard let pool = sfxPools[name] else { return false }
        return !pool.players.isEmpty
    }

    private func hasAnyFile(_ names: [String]) -> Bool {
        names.contains(where: hasFile)
    }

    /// Plays the bundled effect when present, otherwise the synthesized `fallback` cue.
    private func playSFX(_ name: String, volume: Float = 0.75, rate: Float = 1.0, fallback: SynthAudioEngine.Cue) {
        guard !isMuted else { return }
        warmUp()
        if sfxPools[name] == nil,
           let url = Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "sound") {
            sfxPools[name] = VoicePool(url: url, voiceCount: 2)
        }
        if hasFile(name) {
            sfxPools[name]?.play(volume: volume, rate: rate)
        } else {
            synth.play(fallback, volume: volume)
        }
    }

    /// Picks a random bundled variant when any exist; otherwise plays the synth cue.
    private func playRandom(_ names: [String], volume: Float = 0.75, rate: Float = 1.0, fallback: SynthAudioEngine.Cue) {
        guard let pick = names.randomElement() else { return }
        playSFX(pick, volume: volume, rate: rate, fallback: fallback)
    }

    /// Plays a synthesized cue directly (used for dedicated modded-action voices).
    private func playSynth(_ cue: SynthAudioEngine.Cue, volume: Float) {
        guard !isMuted else { return }
        warmUp()
        synth.play(cue, volume: volume)
    }

    // MARK: - Core Gameplay SFX

    public func playJump(isDouble: Bool = false) {
        let names = ["jump1", "jump2", "jump3"]
        if isDouble {
            warmUp()
            if hasAnyFile(names) {
                // Bundled effects are pitched up for the second jump.
                playRandom(names, volume: 0.72, rate: 1.32, fallback: .doubleJump)
            } else {
                playSynth(.doubleJump, volume: 0.72)
            }
        } else {
            playRandom(names, volume: 0.78, rate: Float.random(in: 0.96...1.04), fallback: .jump)
        }
    }

    public func playFootstep(onCrane: Bool = false) {
        if onCrane {
            playRandom(["footc1", "footc2", "footc3", "footc4"], volume: 0.62, rate: Float.random(in: 0.95...1.05), fallback: .footstepCrane)
        } else {
            playRandom(["foot1", "foot2", "foot3", "foot4"], volume: 0.56, rate: Float.random(in: 0.95...1.05), fallback: .footstepRoof)
        }
    }

    public func playStumble() {
        playSFX("tumble", volume: 0.85, rate: Float.random(in: 0.96...1.04), fallback: .stumble)
    }

    public func playWallHit() {
        playSFX("wall", volume: 0.92, rate: 1.0, fallback: .wallHit)
    }

    public func playWindowShatter() {
        playRandom(["glass1", "glass2"], volume: 0.82, rate: Float.random(in: 0.94...1.06), fallback: .glassShatter)
    }

    public func playObstacleHit() {
        playRandom(["obstacle1", "obstacle2", "obstacle3"], volume: 0.78, rate: Float.random(in: 0.95...1.05), fallback: .obstacleHit)
    }

    public func playFlap() {
        playRandom(["flap1", "flap2", "flap3"], volume: 0.55, rate: Float.random(in: 0.94...1.08), fallback: .flap)
    }

    public func playBombPre() {
        playSFX("bomb_pre", volume: 0.72, rate: 1.0, fallback: .bombPre)
    }

    public func playBombLaunch() {
        playSFX("bomb_launch", volume: 0.85, rate: 1.0, fallback: .bombLaunch)
    }

    public func playBombExplode() {
        playSFX("bomb_explode", volume: 0.95, rate: Float.random(in: 0.95...1.05), fallback: .bombExplode)
    }

    public func playBombHit() {
        playSFX("bomb_hit", volume: 0.88, rate: 1.0, fallback: .bombHit)
    }

    public func playCrumble() {
        playSFX("crumble", volume: 0.80, rate: Float.random(in: 0.94...1.04), fallback: .crumble)
    }

    public func playGiantLeg() {
        playSFX("giant_leg", volume: 0.90, rate: 1.0, fallback: .giantLeg)
    }

    public func playGiantLegRelease() {
        playSFX("giant_leg_release", volume: 0.85, rate: 1.0, fallback: .giantLegRelease)
    }

    public func playFlyby() {
        playSFX("flyby", volume: 0.75, rate: Float.random(in: 0.96...1.06), fallback: .flyby)
    }

    // MARK: - Modded Action Cues (Pitch-shifted bundled .caf, or dedicated synth voices)

    public func playPerfect() {
        warmUp()
        if hasFile("jump2") || hasFile("glass1") {
            playSFX("jump2", volume: 0.72, rate: 1.55, fallback: .perfect)
            playSFX("glass1", volume: 0.24, rate: 1.85, fallback: .perfect)
        } else {
            playSynth(.perfect, volume: 0.72)
        }
    }

    public func playSlide() {
        warmUp()
        if hasFile("crumble") {
            playSFX("crumble", volume: 0.42, rate: 0.74, fallback: .slide)
        } else {
            playSynth(.slide, volume: 0.6)
        }
    }

    public func playDash() {
        warmUp()
        if hasFile("flyby") {
            playSFX("flyby", volume: 0.78, rate: 1.55, fallback: .dash)
        } else {
            playSynth(.dash, volume: 0.8)
        }
    }

    // MARK: - Music Playback

    public func playMusic(track: MusicTrack, isTitle: Bool) {
        let filename = isTitle ? track.titleFile : track.gameplayFile
        let baseName = filename.hasSuffix(".mp3") ? String(filename.dropLast(4)) : filename

        if currentMusicKey == baseName {
            musicWasPaused = false
            if isPlayingSynthMusic {
                synth.playMusic(track: track, isTitle: isTitle)
            } else if let player = musicPlayer {
                updateMusicVolume()
                if !player.isPlaying {
                    player.play()
                }
            }
            return
        }

        musicPlayer?.stop()
        musicPlayer = nil
        currentMusicKey = nil
        musicWasPaused = false
        if isPlayingSynthMusic {
            synth.stopMusic()
            isPlayingSynthMusic = false
        }

        guard let url = Bundle.main.url(forResource: baseName, withExtension: "mp3", subdirectory: "music"),
              let player = try? AVAudioPlayer(contentsOf: url) else {
            // No bundled track: fall back to the synthesized bed.
            warmUp()
            synth.playMusic(track: track, isTitle: isTitle)
            isPlayingSynthMusic = synth.isMusicActive
            currentMusicKey = isPlayingSynthMusic ? baseName : nil
            return
        }

        player.numberOfLoops = -1
        player.volume = isMuted ? 0 : musicVolume
        player.prepareToPlay()
        player.play()

        musicPlayer = player
        currentMusicKey = baseName
        currentMusicTrack = track
        currentMusicIsTitle = isTitle
        musicElapsedBeforePause = 0
        musicStartedAt = CACurrentMediaTime()
    }

    public func pauseMusic() {
        guard !musicWasPaused else { return }
        musicWasPaused = true
        musicElapsedBeforePause += max(0, CACurrentMediaTime() - musicStartedAt)
        musicPlayer?.pause()
        if isPlayingSynthMusic { synth.pauseMusic() }
    }

    public func resumeMusic() {
        musicWasPaused = false
        musicStartedAt = CACurrentMediaTime()
        updateMusicVolume()
        musicPlayer?.play()
        if isPlayingSynthMusic { synth.resumeMusic() }
    }

    public func stopMusic() {
        musicWasPaused = false
        musicElapsedBeforePause = 0
        musicStartedAt = 0
        musicPlayer?.stop()
        musicPlayer = nil
        currentMusicKey = nil
        currentMusicTrack = nil
        if isPlayingSynthMusic {
            synth.stopMusic()
            isPlayingSynthMusic = false
        }
    }

    public func setMuted(_ muted: Bool) {
        isMuted = muted
    }

    /// Beat clock of the active music track. Uses the sample-accurate synth clock
    /// when synthesized music is playing, or pure monotonic time (`CACurrentMediaTime`)
    /// so we never block the main thread on `AVAudioPlayer.currentTime` every frame.
    public var beatPhase: SynthAudioEngine.BeatPhase {
        if isPlayingSynthMusic {
            return synth.beatPhase
        }
        guard musicPlayer != nil,
              !musicWasPaused,
              !isMuted,
              let track = currentMusicTrack else {
            return .idle
        }
        let bpm = SynthAudioEngine.tempo(for: track, isTitle: currentMusicIsTitle)
        let secondsPerBeat = 60.0 / bpm
        let elapsed = max(0, musicElapsedBeforePause + (CACurrentMediaTime() - musicStartedAt))
        let beatFloat = elapsed / secondsPerBeat
        let beatIndex = Int(floor(beatFloat))
        let phase = beatFloat - floor(beatFloat)
        let barFloat = beatFloat / 4.0
        let barPhase = barFloat - floor(barFloat)
        return SynthAudioEngine.BeatPhase(
            bpm: bpm,
            beatIndex: beatIndex,
            phase: phase,
            barPhase: barPhase,
            elapsed: elapsed,
            isPlaying: true
        )
    }

    /// True when the active music beat clock is inside the rhythm bonus window.
    public func isInBeatWindow(tolerance: Double = 0.16) -> Bool {
        let bp = beatPhase
        guard bp.isPlaying else { return false }
        return bp.phase <= tolerance || bp.phase >= (1.0 - tolerance)
    }

    private func updateMusicVolume() {
        synth.setMuted(isMuted)
        guard let player = musicPlayer else { return }
        player.volume = isMuted ? 0 : musicVolume
        if isMuted {
            player.pause()
        } else if !musicWasPaused && !player.isPlaying {
            player.play()
        }
    }
}
