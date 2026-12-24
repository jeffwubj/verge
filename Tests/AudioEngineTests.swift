import AVFoundation
import XCTest
@testable import Verge

@MainActor
final class AudioEngineTests: XCTestCase {

    // MARK: - Capped Music Rate & TimePitch Bypass

    func testMusicRateIsGentlyCappedAndNeverChaotic() {
        // Title always stays at 1.0 regardless of speed/timeScale.
        XCTAssertEqual(AudioManager.musicRate(forRunSpeed: 700, timeScale: 1.0, isTitle: true), 1.0, accuracy: 0.0001)
        XCTAssertEqual(AudioManager.musicRate(forRunSpeed: 300, timeScale: 0.6, isTitle: true), 1.0, accuracy: 0.0001)

        // Normal gameplay starts at 1.0 and caps gently <= 1.12 even far past speed cap.
        let slowRate = AudioManager.musicRate(forRunSpeed: 150, timeScale: 1.0, isTitle: false)
        let midRate = AudioManager.musicRate(forRunSpeed: 420, timeScale: 1.0, isTitle: false)
        let fastRate = AudioManager.musicRate(forRunSpeed: 700, timeScale: 1.0, isTitle: false)
        let extremeRate = AudioManager.musicRate(forRunSpeed: 1_200, timeScale: 1.0, isTitle: false)
        let rushRate = AudioManager.musicRate(forRunSpeed: 900, timeScale: 1.0, isTitle: false, ability: .rush)

        XCTAssertEqual(slowRate, 1.0, accuracy: 0.001)
        XCTAssertGreaterThan(midRate, slowRate)
        XCTAssertGreaterThan(fastRate, midRate)
        XCTAssertLessThanOrEqual(fastRate, AudioManager.maxPlaybackRate)
        XCTAssertLessThanOrEqual(extremeRate, 1.12)
        XCTAssertLessThanOrEqual(rushRate, 1.12)
    }

    func testSlowMotionRateAndTimePitchBypass() {
        let slowMoRate = AudioManager.musicRate(forRunSpeed: 450, timeScale: RunAbility.slowMotion.timeScale, isTitle: false, ability: .slowMotion)
        XCTAssertEqual(slowMoRate, AudioManager.slowMoPlaybackRate, accuracy: 0.01)

        let audio = AudioManager()
        audio.setMuted(false)
        audio.playMusic(track: .run, isTitle: false)
        // Starting at base speed keeps TimePitch bypassed for crisp drum transients.
        audio.followRunSpeed(150, timeScale: 1.0, dt: 0.05)
        XCTAssertTrue(audio.isTimePitchBypassed)

        // High speed eases cleanly up to capped rate and engages TimePitch.
        for _ in 0..<40 {
            audio.followRunSpeed(700, timeScale: 1.0, dt: 0.05)
        }
        XCTAssertLessThanOrEqual(audio.musicRate, 1.12)
        XCTAssertGreaterThan(audio.musicRate, 1.05)
        XCTAssertFalse(audio.isTimePitchBypassed)

        // Returning to base speed re-bypasses TimePitch.
        for _ in 0..<60 {
            audio.followRunSpeed(150, timeScale: 1.0, dt: 0.05)
        }
        XCTAssertEqual(audio.musicRate, 1.0, accuracy: 0.01)
        XCTAssertTrue(audio.isTimePitchBypassed)
        audio.stopMusic()
    }

    // MARK: - Adaptive Multi-Layer Intensity Progression

    func testAdaptiveIntensityLayersProgressWithRunSpeed() {
        let titleWeights = AudioManager.layerWeights(forIntensity: 0.95, isTitle: true)
        XCTAssertEqual(titleWeights, [1, 0, 0, 0])

        let lowWeights = AudioManager.layerWeights(forIntensity: 0.0, isTitle: false)
        XCTAssertEqual(lowWeights[0], 1.0, accuracy: 0.001)
        XCTAssertEqual(lowWeights[1], 0.0, accuracy: 0.001)
        XCTAssertEqual(lowWeights[2], 0.0, accuracy: 0.001)
        XCTAssertEqual(lowWeights[3], 0.0, accuracy: 0.001)

        let midWeights = AudioManager.layerWeights(forIntensity: 0.50, isTitle: false)
        XCTAssertEqual(midWeights[0], 1.0, accuracy: 0.001)
        XCTAssertEqual(midWeights[1], 1.0, accuracy: 0.001)
        XCTAssertGreaterThan(midWeights[2], 0.4)
        XCTAssertEqual(midWeights[3], 0.0, accuracy: 0.001)

        let climaxWeights = AudioManager.layerWeights(forIntensity: 1.0, isTitle: false)
        XCTAssertEqual(climaxWeights, [1, 1, 1, 1])

        // Live state climbs smoothly across all 4 layers as speed ramps.
        let audio = AudioManager()
        audio.setMuted(false)
        audio.playMusic(track: .daringescape, isTitle: false)

        for _ in 0..<25 { audio.followRunSpeed(150, timeScale: 1.0, dt: 0.05) }
        XCTAssertEqual(audio.activeIntensityLayer, 0)

        for _ in 0..<30 { audio.followRunSpeed(320, timeScale: 1.0, dt: 0.05) }
        XCTAssertGreaterThanOrEqual(audio.activeIntensityLayer, 1)

        for _ in 0..<35 { audio.followRunSpeed(680, timeScale: 1.0, dt: 0.05) }
        XCTAssertEqual(audio.activeIntensityLayer, 3)
        XCTAssertGreaterThan(audio.layerGains[3], 0.8)
        audio.stopMusic()
    }

    // MARK: - Title vs Gameplay Separation & Bundled Stems

    func testTitleAndGameplayArrangementsAreDistinctForAllTracks() throws {
        let synth = SynthAudioEngine()
        for track in MusicTrack.allCases {
            let titleBPM = SynthAudioEngine.tempo(for: track, isTitle: true)
            let gameBPM = SynthAudioEngine.tempo(for: track, isTitle: false)
            XCTAssertLessThan(titleBPM, gameBPM, "\(track) title should be calmer than gameplay")

            // Synth fallback beds: title is stereo single bed, gameplay is 4 phase-locked stereo layers.
            let titleBed = try XCTUnwrap(synth.musicBedBuffer(track: track, isTitle: true))
            let layers = try XCTUnwrap(synth.musicLayerBuffers(track: track))
            XCTAssertEqual(layers.count, SynthAudioEngine.gameplayLayerCount)
            XCTAssertEqual(titleBed.format.channelCount, 2)
            let layerLengths = Set(layers.map(\.frameLength))
            XCTAssertEqual(layerLengths.count, 1, "\(track) synth layers must be sample-exact phase locked")
            XCTAssertGreaterThan(layers[0].frameLength, 0)

            // Bundled .m4a assets must exist, title != gameplay, and all 4 stems must exist.
            let titleBase = (track.titleFile as NSString).deletingPathExtension
            let gameBase = (track.gameplayFile as NSString).deletingPathExtension
            if let titleURL = Bundle.main.url(forResource: titleBase, withExtension: "m4a", subdirectory: "music"),
               let gameURL = Bundle.main.url(forResource: gameBase, withExtension: "m4a", subdirectory: "music") {
                let titleData = try Data(contentsOf: titleURL)
                let gameData = try Data(contentsOf: gameURL)
                XCTAssertNotEqual(titleData, gameData, "\(track) title and gameplay .m4a must not be identical copies")

                var stemFrameCounts: [AVAudioFrameCount] = []
                for idx in 0..<AudioManager.musicLayerCount {
                    let stemURL = try XCTUnwrap(
                        Bundle.main.url(forResource: "\(track.rawValue)-l\(idx)", withExtension: "m4a", subdirectory: "music"),
                        "Missing bundled stem \(track.rawValue)-l\(idx).m4a"
                    )
                    let file = try AVAudioFile(forReading: stemURL)
                    stemFrameCounts.append(AVAudioFrameCount(file.length))
                }
                XCTAssertEqual(Set(stemFrameCounts).count, 1, "\(track) bundled stems must share exact frame length")
            }
        }
    }

    // MARK: - Ability-Active Audio State

    func testSlowMoAndPowerAbilityAudioStatesAndExpiration() {
        let audio = AudioManager()
        audio.setMuted(false)
        audio.playMusic(track: .machrunner, isTitle: false)

        // Parameterless overload remains safe.
        audio.playAbilityPickup()

        // Normal open gameplay filter.
        for _ in 0..<25 { audio.followRunSpeed(450, timeScale: 1.0, dt: 0.05) }
        XCTAssertGreaterThan(audio.currentLowPassFrequency, 15_000)

        // Engage slow-motion ability: low-pass sweeps warmly down & rate slows to ~0.84x.
        audio.playAbilityPickup(ability: .slowMotion)
        XCTAssertEqual(audio.activeAudioAbility, .slowMotion)
        for _ in 0..<40 {
            audio.setAbilityAudioState(.slowMotion, remaining: 5.0)
            audio.followRunSpeed(450, timeScale: RunAbility.slowMotion.timeScale, dt: 0.05)
        }
        XCTAssertLessThan(audio.currentLowPassFrequency, 1_300)
        XCTAssertEqual(audio.musicRate, AudioManager.slowMoPlaybackRate, accuracy: 0.02)

        // Warning window + clean expiration restores open EQ.
        audio.setAbilityAudioState(.slowMotion, remaining: 1.2)
        audio.playAbilityEnd()
        XCTAssertNil(audio.activeAudioAbility)
        for _ in 0..<45 { audio.followRunSpeed(450, timeScale: 1.0, dt: 0.05) }
        XCTAssertGreaterThan(audio.currentLowPassFrequency, 15_000)
        XCTAssertGreaterThan(audio.musicRate, 1.0)

        // High-energy Rush ability lifts high-shelf presence while staying capped <= 1.12x.
        audio.playAbilityPickup(ability: .rush)
        for _ in 0..<40 {
            audio.setAbilityAudioState(.rush, remaining: 4.0)
            audio.followRunSpeed(680, timeScale: 1.0, dt: 0.05)
        }
        XCTAssertGreaterThan(audio.currentHighShelfGain, 2.5)
        XCTAssertLessThanOrEqual(audio.musicRate, 1.12)

        audio.playAbilityEnd()
        for _ in 0..<40 { audio.followRunSpeed(400, timeScale: 1.0, dt: 0.05) }
        XCTAssertEqual(audio.currentHighShelfGain, 0, accuracy: 0.25)
        audio.stopMusic()
    }

    // MARK: - Death & Game-Over Transition + Menu Reset

    func testDeathAndGameOverTransitionsAndCleanResetToMenu() {
        let audio = AudioManager()
        audio.setMuted(false)
        audio.playMusic(track: .run, isTitle: false)
        for _ in 0..<25 { audio.followRunSpeed(520, timeScale: 1.0, dt: 0.05) }

        let allReasons: [DeathReason] = [.fall, .wall, .water, .bomb, .bossProjectile, .cityCast, .bossCatch]
        for reason in allReasons {
            audio.playMusic(track: .run, isTitle: false)
            for _ in 0..<15 { audio.followRunSpeed(480, timeScale: 1.0, dt: 0.05) }

            audio.beginDeathTransition(reason: reason)
            XCTAssertTrue(audio.isInDeathTransition)
            XCTAssertFalse(audio.isInGameOver)
            XCTAssertEqual(audio.lastDeathReason, reason)

            for _ in 0..<25 { audio.followRunSpeed(0, timeScale: 1.0, dt: 0.04) }
            XCTAssertLessThan(audio.currentLowPassFrequency, 900, "Death should muffle music (\(reason))")
            XCTAssertLessThan(audio.currentMusicDuck, 0.30, "Death should duck music (\(reason))")
            XCTAssertLessThan(audio.musicRate, 0.90, "Death should slow music (\(reason))")

            audio.playGameOver(reason: reason)
            XCTAssertTrue(audio.isInGameOver)
            XCTAssertFalse(audio.beatPhase.isPlaying)
        }

        // Returning to menu resets death/game-over state cleanly back to title arrangement.
        audio.playMusic(track: .run, isTitle: true)
        XCTAssertFalse(audio.isInDeathTransition)
        XCTAssertFalse(audio.isInGameOver)
        XCTAssertTrue(audio.currentMusicIsTitle)
        XCTAssertEqual(audio.musicRate, 1.0, accuracy: 0.001)
        XCTAssertEqual(audio.currentMusicDuck, 1.0, accuracy: 0.001)
        XCTAssertEqual(audio.currentLowPassFrequency, AudioManager.titleLowPassHz, accuracy: 1.0)
        XCTAssertTrue(audio.beatPhase.isPlaying)
        audio.stopMusic()
    }

    // MARK: - Beat Clock & Rhythm Window Consistency

    func testBeatPhaseAndBeatWindowConsistency() {
        let audio = AudioManager()
        audio.setMuted(false)
        audio.playMusic(track: .daringescape, isTitle: false)

        let baseBPM = SynthAudioEngine.tempo(for: .daringescape, isTitle: false)
        let bp1 = audio.beatPhase
        XCTAssertTrue(bp1.isPlaying)
        XCTAssertEqual(bp1.bpm, baseBPM, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(bp1.phase, 0)
        XCTAssertLessThan(bp1.phase, 1)
        XCTAssertGreaterThanOrEqual(bp1.barPhase, 0)
        XCTAssertLessThan(bp1.barPhase, 1)

        // Window helper must match phase mathematically.
        let tol = 0.16
        let expectedInWindow = bp1.phase <= tol || bp1.phase >= (1.0 - tol)
        XCTAssertEqual(audio.isInBeatWindow(tolerance: tol), expectedInWindow)

        // When rate changes (e.g. slow-mo), beatPhase BPM scales with actual playback rate
        // and elapsed remains monotonic.
        audio.playAbilityPickup(ability: .slowMotion)
        for _ in 0..<40 {
            audio.followRunSpeed(450, timeScale: RunAbility.slowMotion.timeScale, dt: 0.05)
        }
        let bpSlow = audio.beatPhase
        XCTAssertTrue(bpSlow.isPlaying)
        XCTAssertEqual(bpSlow.bpm, baseBPM * Double(audio.musicRate), accuracy: 0.2)
        XCTAssertGreaterThanOrEqual(bpSlow.elapsed, bp1.elapsed)

        // Paused or muted music reports idle / out-of-window.
        audio.pauseMusic()
        XCTAssertFalse(audio.beatPhase.isPlaying)
        XCTAssertFalse(audio.isInBeatWindow())
        audio.resumeMusic()
        XCTAssertTrue(audio.beatPhase.isPlaying)
        audio.setMuted(true)
        XCTAssertFalse(audio.beatPhase.isPlaying)
        XCTAssertFalse(audio.isInBeatWindow())
        audio.setMuted(false)
        audio.stopMusic()
    }

    func testOnBeatCallbackFiresReliably() async {
        let audio = AudioManager()
        audio.setMuted(false)
        var firedBeats: [Int] = []
        audio.onBeat = { beatIndex, phase in
            XCTAssertTrue(phase.isPlaying)
            firedBeats.append(beatIndex)
        }
        // 160 BPM = 0.375s per beat; waiting ~0.55s guarantees >= 2 distinct beat indices.
        audio.playMusic(track: .run, isTitle: false)
        try? await Task.sleep(nanoseconds: 550_000_000)
        audio.onBeat = nil
        audio.stopMusic()
        XCTAssertGreaterThanOrEqual(firedBeats.count, 2, "onBeat should fire across beat boundaries")
        XCTAssertEqual(Set(firedBeats).count, firedBeats.count, "onBeat should not duplicate the same beatIndex")
    }

    // MARK: - Cohesive Synth Cues Integrity

    func testAllSynthCuesRenderCleanBoundedNonSilentPCM() {
        let synth = SynthAudioEngine()
        synth.renderCuesIfNeeded()
        for cue in SynthAudioEngine.Cue.allCases {
            XCTAssertGreaterThanOrEqual(synth.renderedBufferCount(for: cue), 2, "\(cue) needs >= 2 variants")
            guard let buf = synth.nextCueBuffer(cue), let chL = buf.floatChannelData?[0] else {
                XCTFail("Failed to fetch buffer for \(cue)")
                continue
            }
            XCTAssertEqual(buf.format.channelCount, 2)
            XCTAssertGreaterThan(buf.frameLength, 100, "\(cue) buffer too short")
            var peak: Float = 0
            for i in 0..<Int(buf.frameLength) {
                let s = chL[i]
                XCTAssertTrue(s.isFinite, "Non-finite sample in \(cue)")
                peak = max(peak, abs(s))
            }
            XCTAssertGreaterThan(peak, 0.05, "\(cue) is silent")
            XCTAssertLessThanOrEqual(peak, 1.0, "\(cue) clips above 1.0")
        }
    }
}
