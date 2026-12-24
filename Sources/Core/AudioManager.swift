import AVFoundation
import Foundation

/// Sound-effect and looping music manager for Verge.
///
/// Loads `.caf` sound effects from `Bundle.main/sound/` and `.m4a` tracks from
/// `Bundle.main/music/` when they are present. Any cue or track whose file is
/// missing is played from buffers rendered by `SynthAudioEngine` instead, so a build
/// without the bundled audio still has a complete, original soundscape.
///
/// Every sound plays through one `AVAudioEngine`: a pool of varispeed voices for effects
/// (pitch-shifted like the old `AVAudioPlayer.rate`) and one looping node per music source.
/// One engine means one mix, which highlight recording taps to put game audio in the clip
/// without any screen-recording permission.
///
/// All engine failures are soft: if the engine cannot start, play calls become no-ops.
@MainActor
public final class AudioManager {
    public static let shared = AudioManager()

    private static let muteStorageKey = "verge.isMuted"
    private static let voiceCount = 20
    /// Format every buffer is converted to and the highlight tap delivers.
    public nonisolated static let highlightAudioFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    /// One effect voice: a player through a varispeed unit, so `rate` changes speed and pitch together.
    private final class Voice {
        let player = AVAudioPlayerNode()
        let speed = AVAudioUnitVarispeed()
        var busyUntil: CFTimeInterval = 0
    }

    private let engine = AVAudioEngine()
    private var voices: [Voice] = []
    private var isEngineRunning = false
    private var engineStartFailed = false
    private var configurationObserver: NSObjectProtocol?

    /// Decoded effects in `highlightAudioFormat`, keyed by file name.
    private var sfxBuffers: [String: AVAudioPCMBuffer] = [:]
    private var missingSFX: Set<String> = []

    private let musicNode = AVAudioPlayerNode()
    /// Speeds the looping bed up with the run without raising its pitch.
    private let musicSpeed = AVAudioUnitTimePitch()
    private var musicRate: Float = 1
    private var musicTargetRate: Float = 1
    /// Beats already played, including earlier rate changes. The live tail is added in `beatPhase`.
    private var musicBeatsPlayed: Double = 0
    /// Decoded music beds, keyed by file base name. Title beds are short; gameplay beds are
    /// decoded once per track change on a background queue.
    private var musicBuffers: [String: AVAudioPCMBuffer] = [:]
    private var musicLoadToken = 0
    private var currentMusicKey: String?
    /// Track whose file is still being decoded; the beat clock waits until it plays.
    private var loadingMusicKey: String?
    private var currentMusicTrack: MusicTrack?
    private var currentMusicIsTitle = true
    private var musicStartedAt: TimeInterval = 0
    private var musicElapsedBeforePause: TimeInterval = 0
    private var musicWasPaused = false
    private var didWarmUp = false
    /// Bundled beds are mastered near full scale, so the bed sits under the effects.
    private let musicVolume: Float = 0.32

    /// Procedural fallback renderer, used whenever a bundled sound or track is missing.
    public let synth = SynthAudioEngine()
    /// True while the current music is a synthesized bed rather than a bundled track.
    public private(set) var isPlayingSynthMusic = false
    /// Beat callback for the synth music bed (Milestone 3 hook). Not fired for bundled-track playback.
    public var onBeat: SynthAudioEngine.BeatHandler? {
        get { synth.onBeat }
        set { synth.onBeat = newValue }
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
        synth.setMuted(isMuted)
        // Sound buffers are decoded in `warmUp()` after the first frame.
    }

    /// Decodes the sound effects once, then renders the synth cues and starts the engine.
    /// Missing files fall back to synthesized voices.
    public func warmUp() {
        guard !didWarmUp else { return }
        didWarmUp = true
        preloadAll()
        synth.prepare()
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

    /// Decoded buffer for a bundled effect, loading it on first use. Nil when the file is missing.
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

    /// True when a bundled `.caf` for `name` was loaded.
    private func hasFile(_ name: String) -> Bool {
        loadSFX(name) != nil
    }

    private func hasAnyFile(_ names: [String]) -> Bool {
        names.contains(where: hasFile)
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
            for _ in 0..<Self.voiceCount {
                let voice = Voice()
                engine.attach(voice.player)
                engine.attach(voice.speed)
                engine.connect(voice.player, to: voice.speed, format: format)
                engine.connect(voice.speed, to: engine.mainMixerNode, format: format)
                voices.append(voice)
            }
            engine.attach(musicNode)
            engine.attach(musicSpeed)
            engine.connect(musicNode, to: musicSpeed, format: format)
            engine.connect(musicSpeed, to: engine.mainMixerNode, format: format)
            musicSpeed.pitch = 0
            musicSpeed.overlap = 8
            musicSpeed.rate = musicRate
            // At normal speed the time-pitch unit smears the drums, so leave it out of the path.
            musicSpeed.bypass = true
            // The media server can reset (route change, interruption); rebuild on the next play.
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

    /// Nodes stop on a configuration change. Restart and resume music from where it was.
    private func handleConfigurationChange() {
        isEngineRunning = false
        for voice in voices { voice.busyUntil = 0 }
        guard startEngineIfNeeded() else { return }
        if tapInstalled {
            installTap()
        }
        if currentMusicKey != nil, !musicWasPaused, !isMuted, let key = currentMusicKey, let buffer = musicBuffers[key] {
            scheduleMusic(buffer, volume: isPlayingSynthMusic ? SynthAudioEngine.bedVolume : musicVolume)
        }
    }

    // MARK: - Effect playback

    /// Plays the bundled effect when present, otherwise the synthesized `fallback` cue.
    private func playSFX(_ name: String, volume: Float = 0.75, rate: Float = 1.0, fallback: SynthAudioEngine.Cue) {
        guard !isMuted else { return }
        warmUp()
        if let buffer = loadSFX(name) {
            play(buffer: buffer, volume: volume, rate: rate)
        } else if let buffer = synth.nextCueBuffer(fallback) {
            play(buffer: buffer, volume: volume, rate: 1)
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
        if let buffer = synth.nextCueBuffer(cue) {
            play(buffer: buffer, volume: volume, rate: 1)
        }
    }

    /// Schedules `buffer` on a free voice, or steals the one that finishes soonest.
    private func play(buffer source: AVAudioPCMBuffer, volume: Float, rate: Float) {
        guard startEngineIfNeeded(),
              let buffer = Self.convert(source, to: Self.highlightAudioFormat) else { return }
        let now = CACurrentMediaTime()
        let voice = voices.first(where: { $0.busyUntil <= now })
            ?? voices.min(by: { $0.busyUntil < $1.busyUntil })
        guard let voice else { return }
        let clampedRate = max(0.5, min(rate, 2.0))
        voice.player.stop()
        voice.speed.rate = clampedRate
        voice.player.volume = max(0, min(volume, 1))
        voice.player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        voice.player.play()
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate / Double(clampedRate)
        voice.busyUntil = now + duration
    }

    // MARK: - Core Gameplay SFX

    public func playJump(isDouble: Bool = false) {
        let names = ["jump1", "jump2", "jump3"]
        if isDouble {
            warmUp()
            if hasAnyFile(names) {
                // Bundled effects are pitched up for the second jump.
                playRandom(names, volume: 0.72, rate: 1.12, fallback: .doubleJump)
            } else {
                playSynth(.doubleJump, volume: 0.72)
            }
        } else {
            playRandom(names, volume: 0.78, rate: Float.random(in: 0.96...1.04), fallback: .jump)
        }
    }

    public func playFootstep(onCrane: Bool = false) {
        if onCrane {
            playRandom(["footc1", "footc2", "footc3", "footc4"], volume: 0.78, rate: Float.random(in: 0.95...1.05), fallback: .footstepCrane)
        } else {
            playRandom(["foot1", "foot2", "foot3", "foot4"], volume: 0.74, rate: Float.random(in: 0.95...1.05), fallback: .footstepRoof)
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

    public func playAbilityPickup() {
        warmUp()
        playSynth(.abilityPickup, volume: 0.72)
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
        let baseName = (filename as NSString).deletingPathExtension

        if currentMusicKey == baseName || loadingMusicKey == baseName {
            musicWasPaused = false
            updateMusicVolume()
            if !isMuted, isEngineRunning, !musicNode.isPlaying, musicBuffers[baseName] != nil {
                musicNode.play()
            }
            return
        }

        stopMusicNode()
        currentMusicKey = nil
        musicWasPaused = false
        currentMusicTrack = track
        currentMusicIsTitle = isTitle
        musicElapsedBeforePause = 0
        musicStartedAt = CACurrentMediaTime()

        if let cached = musicBuffers[baseName] {
            beginMusic(key: baseName, buffer: cached, synth: false)
            return
        }
        guard let url = Bundle.main.url(forResource: baseName, withExtension: "m4a", subdirectory: "music") else {
            // No bundled track: fall back to the synthesized bed.
            warmUp()
            if let bed = synth.musicBedBuffer(track: track, isTitle: isTitle),
               let buffer = Self.convert(bed, to: Self.highlightAudioFormat) {
                musicBuffers[baseName] = buffer
                beginMusic(key: baseName, buffer: buffer, synth: true)
            }
            return
        }

        // Decoding a full gameplay track takes a moment; keep it off the main thread.
        warmUp()
        musicLoadToken &+= 1
        let token = musicLoadToken
        loadingMusicKey = baseName
        isPlayingSynthMusic = false
        Task.detached(priority: .userInitiated) {
            let decoded = AudioManager.decode(url: url)
            await MainActor.run {
                let manager = AudioManager.shared
                guard manager.musicLoadToken == token, manager.loadingMusicKey == baseName else { return }
                manager.loadingMusicKey = nil
                guard let decoded else { return }
                manager.musicBuffers = [baseName: decoded]
                manager.beginMusic(key: baseName, buffer: decoded, synth: false)
            }
        }
    }

    private func beginMusic(key: String, buffer: AVAudioPCMBuffer, synth isSynth: Bool) {
        currentMusicKey = key
        isPlayingSynthMusic = isSynth
        musicBuffers[key] = buffer
        musicElapsedBeforePause = 0
        musicBeatsPlayed = 0
        musicRate = 1
        musicTargetRate = 1
        musicSpeed.pitch = 0
        musicSpeed.rate = 1
        musicSpeed.bypass = true
        musicStartedAt = CACurrentMediaTime()
        guard startEngineIfNeeded() else { return }
        scheduleMusic(buffer, volume: isSynth ? SynthAudioEngine.bedVolume : musicVolume)
    }

    private func scheduleMusic(_ buffer: AVAudioPCMBuffer, volume: Float) {
        musicNode.stop()
        musicNode.volume = isMuted ? 0 : volume
        musicNode.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        if !musicWasPaused, !isMuted {
            musicNode.play()
        }
    }

    private func stopMusicNode() {
        musicLoadToken &+= 1
        loadingMusicKey = nil
        if isEngineRunning || !voices.isEmpty {
            musicNode.stop()
        }
    }

    public func pauseMusic() {
        guard !musicWasPaused else { return }
        foldMusicClock()
        musicWasPaused = true
        musicElapsedBeforePause += max(0, CACurrentMediaTime() - musicStartedAt)
        if isEngineRunning { musicNode.pause() }
    }

    public func resumeMusic() {
        musicWasPaused = false
        musicStartedAt = CACurrentMediaTime()
        updateMusicVolume()
    }

    public func stopMusic() {
        musicWasPaused = false
        musicElapsedBeforePause = 0
        musicBeatsPlayed = 0
        musicRate = 1
        musicTargetRate = 1
        musicSpeed.pitch = 0
        musicSpeed.rate = 1
        musicSpeed.bypass = true
        musicStartedAt = 0
        stopMusicNode()
        currentMusicKey = nil
        currentMusicTrack = nil
        isPlayingSynthMusic = false
    }

    public func setMuted(_ muted: Bool) {
        isMuted = muted
    }

    /// Beat clock of the active music track from monotonic time (`CACurrentMediaTime`).
    /// Every bed loops gaplessly from its scheduled start, so wall time stays aligned with it.
    public var beatPhase: SynthAudioEngine.BeatPhase {
        guard currentMusicKey != nil,
              !musicWasPaused,
              !isMuted,
              let track = currentMusicTrack else {
            return .idle
        }
        let baseBPM = SynthAudioEngine.tempo(for: track, isTitle: currentMusicIsTitle)
        let bpm = baseBPM * Double(musicRate)
        let live = musicWasPaused ? 0 : max(0, CACurrentMediaTime() - musicStartedAt)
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
            elapsed: beatFloat * 60.0 / max(bpm, 1),
            isPlaying: true
        )
    }

    /// True when the active music beat clock is inside the rhythm bonus window.
    public func isInBeatWindow(tolerance: Double = 0.16) -> Bool {
        let bp = beatPhase
        guard bp.isPlaying else { return false }
        return bp.phase <= tolerance || bp.phase >= (1.0 - tolerance)
    }

    /// Playback rate for a run speed. Title music stays at 1. The top of the curve is
    /// reached before the absolute speed cap, so the late run already feels urgent.
    public static func musicRate(forRunSpeed speed: CGFloat, timeScale: Double, isTitle: Bool) -> Float {
        guard !isTitle else { return 1 }
        let felt = Double(speed) * max(0.2, timeScale)
        let start = 150.0
        let urgent = 620.0
        let t = min(1, max(0, (felt - start) / (urgent - start)))
        let eased = t * t * (3 - 2 * t)
        return Float(1 + 0.36 * eased)
    }

    /// Call once per gameplay frame. Eases the bed toward the rate that matches the runner.
    public func followRunSpeed(_ speed: CGFloat, timeScale: Double, dt: TimeInterval) {
        guard currentMusicKey != nil, !currentMusicIsTitle else {
            setMusicRate(1, dt: dt)
            return
        }
        let target = Self.musicRate(forRunSpeed: speed, timeScale: timeScale, isTitle: false)
        setMusicRate(target, dt: dt)
    }

    private func setMusicRate(_ target: Float, dt: TimeInterval) {
        foldMusicClock()
        musicTargetRate = min(1.4, max(0.7, target))
        let blend = Float(min(1, max(0, dt) * 3.2))
        musicRate += (musicTargetRate - musicRate) * blend
        if abs(musicRate - musicTargetRate) < 0.002 { musicRate = musicTargetRate }
        musicSpeed.pitch = 0
        musicSpeed.rate = musicRate
        musicSpeed.bypass = abs(musicRate - 1) < 0.02
        musicStartedAt = CACurrentMediaTime()
    }

    private func foldMusicClock() {
        guard currentMusicKey != nil, !musicWasPaused, let track = currentMusicTrack else { return }
        let live = max(0, CACurrentMediaTime() - musicStartedAt)
        let bpm = SynthAudioEngine.tempo(for: track, isTitle: currentMusicIsTitle) * Double(musicRate)
        musicBeatsPlayed += live * bpm / 60.0
    }

    private func updateMusicVolume() {
        synth.setMuted(isMuted)
        if isEngineRunning {
            engine.mainMixerNode.outputVolume = isMuted ? 0 : 1
        }
        guard currentMusicKey != nil else { return }
        let volume = isPlayingSynthMusic ? SynthAudioEngine.bedVolume : musicVolume
        musicNode.volume = isMuted ? 0 : volume
        if isMuted {
            if isEngineRunning { musicNode.pause() }
        } else if !musicWasPaused, isEngineRunning, !musicNode.isPlaying, musicNode.volume > 0 {
            // Only resume a node that has a bed scheduled.
            if let key = currentMusicKey, let buffer = musicBuffers[key] {
                scheduleMusic(buffer, volume: volume)
            }
        }
    }

    // MARK: - Highlight capture

    /// Starts delivering the game's mixed output as `highlightAudioFormat` buffers.
    /// `handler` runs on the audio thread with the host time (`CACurrentMediaTime` base) at
    /// which the buffer's last sample was rendered.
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

/// Converts tapped mixer output to the highlight format and forwards it. Audio thread only
/// for `deliver`; the handler is swapped on the main thread under a lock.
private final class HighlightTapState: @unchecked Sendable {
    private let lock = NSLock()
    private var storedHandler: (@Sendable (AVAudioPCMBuffer, TimeInterval) -> Void)?
    /// Touched only on the audio thread while the tap runs, and on the main thread while it does not.
    var converter: AVAudioConverter?

    var handler: (@Sendable (AVAudioPCMBuffer, TimeInterval) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedHandler }
        set { lock.lock(); storedHandler = newValue; lock.unlock() }
    }

    func deliver(_ buffer: AVAudioPCMBuffer, time: AVAudioTime) {
        guard let handler else { return }
        // The tap time marks the first sample; the recorder wants the end of the buffer.
        let startHost = time.isHostTimeValid ? AVAudioTime.seconds(forHostTime: time.hostTime) : CACurrentMediaTime()
        let endHost = startHost + Double(buffer.frameLength) / buffer.format.sampleRate
        guard let converter else {
            handler(buffer, endHost)
            return
        }
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return }
        // A live stream never ends: report "no data now" after this buffer so the converter
        // stays open for the next tap callback.
        let feeder = ConverterFeeder(buffer: buffer, endStatus: .noDataNow)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            feeder.next(outStatus)
        }
        guard status != .error, output.frameLength > 0 else { return }
        handler(output, endHost)
    }
}
