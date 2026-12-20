import AVFoundation
import Foundation

/// Pooled sound-effect and looping music manager for Verge.
///
/// Loads `.caf` sound effects from `Bundle.main/sound/` and `.mp3` tracks from
/// `Bundle.main/music/`. Modded action cues (perfect edge jump, slide, surge/dash)
/// pitch-shift existing effects via `AVAudioPlayer.rate` for zero missing-asset errors.
@MainActor
public final class AudioManager {
    public static let shared = AudioManager()

    private static let muteStorageKey = "verge.isMuted"

    private final class VoicePool {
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
            let player: AVAudioPlayer
            if let idle = players.first(where: { !$0.isPlaying }) {
                player = idle
            } else {
                player = players[cursor % players.count]
                cursor &+= 1
                player.stop()
            }
            player.currentTime = 0
            player.volume = volume
            player.rate = max(0.5, min(rate, 2.0))
            player.play()
        }
    }

    private var sfxPools: [String: VoicePool] = [:]
    private var musicPlayer: AVAudioPlayer?
    private var currentMusicKey: String?
    private var musicWasPaused = false
    private var didWarmUp = false
    private let musicVolume: Float = 0.58

    public var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: Self.muteStorageKey)
            updateMusicVolume()
        }
    }

    public init() {
        self.isMuted = UserDefaults.standard.bool(forKey: Self.muteStorageKey)
        configureAudioSession()
        // Sound pools are built in `warmUp()` after the first frame.
    }

    /// Builds the sound-effect voice pools once. Missing files stay silent.
    public func warmUp() {
        guard !didWarmUp else { return }
        didWarmUp = true
        preloadAll()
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

    private func playSFX(_ name: String, volume: Float = 0.75, rate: Float = 1.0) {
        guard !isMuted else { return }
        warmUp()
        if sfxPools[name] == nil,
           let url = Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "sound") {
            sfxPools[name] = VoicePool(url: url, voiceCount: 2)
        }
        sfxPools[name]?.play(volume: volume, rate: rate)
    }

    private func playRandom(_ names: [String], volume: Float = 0.75, rate: Float = 1.0) {
        guard let pick = names.randomElement() else { return }
        playSFX(pick, volume: volume, rate: rate)
    }

    // MARK: - Core Gameplay SFX

    public func playJump(isDouble: Bool = false) {
        if isDouble {
            playRandom(["jump1", "jump2", "jump3"], volume: 0.72, rate: 1.32)
        } else {
            playRandom(["jump1", "jump2", "jump3"], volume: 0.78, rate: Float.random(in: 0.96...1.04))
        }
    }

    public func playFootstep(onCrane: Bool = false) {
        if onCrane {
            playRandom(["footc1", "footc2", "footc3", "footc4"], volume: 0.62, rate: Float.random(in: 0.95...1.05))
        } else {
            playRandom(["foot1", "foot2", "foot3", "foot4"], volume: 0.56, rate: Float.random(in: 0.95...1.05))
        }
    }

    public func playStumble() {
        playSFX("tumble", volume: 0.85, rate: Float.random(in: 0.96...1.04))
    }

    public func playWallHit() {
        playSFX("wall", volume: 0.92, rate: 1.0)
    }

    public func playWindowShatter() {
        playRandom(["glass1", "glass2"], volume: 0.82, rate: Float.random(in: 0.94...1.06))
    }

    public func playObstacleHit() {
        playRandom(["obstacle1", "obstacle2", "obstacle3"], volume: 0.78, rate: Float.random(in: 0.95...1.05))
    }

    public func playFlap() {
        playRandom(["flap1", "flap2", "flap3"], volume: 0.55, rate: Float.random(in: 0.94...1.08))
    }

    public func playBombPre() {
        playSFX("bomb_pre", volume: 0.72, rate: 1.0)
    }

    public func playBombLaunch() {
        playSFX("bomb_launch", volume: 0.85, rate: 1.0)
    }

    public func playBombExplode() {
        playSFX("bomb_explode", volume: 0.95, rate: Float.random(in: 0.95...1.05))
    }

    public func playBombHit() {
        playSFX("bomb_hit", volume: 0.88, rate: 1.0)
    }

    public func playCrumble() {
        playSFX("crumble", volume: 0.80, rate: Float.random(in: 0.94...1.04))
    }

    public func playGiantLeg() {
        playSFX("giant_leg", volume: 0.90, rate: 1.0)
    }

    public func playGiantLegRelease() {
        playSFX("giant_leg_release", volume: 0.85, rate: 1.0)
    }

    public func playFlyby() {
        playSFX("flyby", volume: 0.75, rate: Float.random(in: 0.96...1.06))
    }

    // MARK: - Modded Action Cues (Pitch-shifted existing .caf assets)

    public func playPerfect() {
        playSFX("jump2", volume: 0.72, rate: 1.55)
        playSFX("glass1", volume: 0.24, rate: 1.85)
    }

    public func playSlide() {
        playSFX("crumble", volume: 0.42, rate: 0.74)
    }

    public func playDash() {
        playSFX("flyby", volume: 0.78, rate: 1.55)
    }

    // MARK: - Music Playback

    public func playMusic(track: MusicTrack, isTitle: Bool) {
        let filename = isTitle ? track.titleFile : track.gameplayFile
        let baseName = filename.hasSuffix(".mp3") ? String(filename.dropLast(4)) : filename

        if currentMusicKey == baseName, let player = musicPlayer {
            musicWasPaused = false
            updateMusicVolume()
            if !player.isPlaying {
                player.play()
            }
            return
        }

        musicPlayer?.stop()
        musicPlayer = nil
        currentMusicKey = nil
        musicWasPaused = false

        guard let url = Bundle.main.url(forResource: baseName, withExtension: "mp3", subdirectory: "music"),
              let player = try? AVAudioPlayer(contentsOf: url) else {
            return
        }

        player.numberOfLoops = -1
        player.volume = isMuted ? 0 : musicVolume
        player.prepareToPlay()
        player.play()

        musicPlayer = player
        currentMusicKey = baseName
    }

    public func pauseMusic() {
        musicWasPaused = true
        musicPlayer?.pause()
    }

    public func resumeMusic() {
        musicWasPaused = false
        updateMusicVolume()
        musicPlayer?.play()
    }

    public func stopMusic() {
        musicWasPaused = false
        musicPlayer?.stop()
        musicPlayer = nil
        currentMusicKey = nil
    }

    public func setMuted(_ muted: Bool) {
        isMuted = muted
    }

    private func updateMusicVolume() {
        guard let player = musicPlayer else { return }
        player.volume = isMuted ? 0 : musicVolume
        if isMuted {
            player.pause()
        } else if !musicWasPaused && !player.isPlaying {
            player.play()
        }
    }
}
