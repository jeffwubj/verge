import CoreGraphics
import Foundation
#if DEBUG
import os
#endif
import SpriteKit
import UIKit

/// Main SpriteKit gameplay scene coordinating physics, procedural generation,
/// camera feel, theme switching, audio, haptics, and throttled HUD updates.
@MainActor
public final class GameScene: SKScene {
    // MARK: - Dependencies

    public let hud: HUDState
    private let audio = AudioManager.shared
    private let telemetry = RunTelemetry.shared
    private var telemetryRunID: UUID?
    private var telemetryRunSeed: UInt64 = 0
    private var telemetryDeathDate: Date?
    /// Records the run and prepares the post-run highlight clip. Never affects gameplay.
    public let highlights: HighlightDirector
    /// Previous best distance when the run started, for logging a new record mid-run.
    private var highlightPreviousBestDistance = 0

    // MARK: - Scene Graph

    private let cameraNode = SKCameraNode()
    private let worldLayer = SKNode()
    private let foregroundLayer = SKNode()
    private let playerNode = PlayerNode()
    private let flashOverlay = SKSpriteNode(color: .white, size: CGSize(width: 1200, height: 600))
    private let spotlightOverlay = SKSpriteNode()
    /// Night lighting stays readable without crushing hallway and rooftop contrast.
    private static let nightSpotlightAlpha: CGFloat = 0.50
    private var activeModifiers = RunModifiers.combine(city: .beijing, theme: .day)
    private var windCycleElapsed: TimeInterval = 0
    private var currentWindDirection: Int = 0
    private var currentWindFactor: CGFloat = 0
    private var scenery = DistrictScenery()
    private var announcements = DistrictAnnouncements()
    private var districts: [CityDistrict] = []

    private var parallax: ParallaxBackground!
    private var weather: WeatherEffects!
    private var levelBuilder: LevelBuilder!
    private let controller = PlayerController()
    /// Optional rooftop canopy bounce and its high reward. Endless runs only.
    private let canopyBounce = CanopyBounceSystem()
    /// The boss in a suit who chases a runner that stays slow. Endless runs only.
    private let chaseBoss = ChaseBossSystem()

    // MARK: - Viewport & Camera State

    private var viewportSize = CGSize(width: GameConfig.baseWorldWidth, height: GameConfig.worldHeight)
    private var safeLeftWorldInset: CGFloat = 0
    private var currentCameraX: CGFloat = 240
    private var currentCameraY: CGFloat = 208
    private var currentZoom: CGFloat = 1.0
    private var currentCameraTilt: CGFloat = 0
    private var dashZoomPunch: CGFloat = 0
    private var quakeIntensity: CGFloat = 0
    private var flashAlpha: CGFloat = 0

    // MARK: - Simulation & Timers

    private var lastUpdateTime: TimeInterval = 0
    private var hitstopTimer: TimeInterval = 0
    private var deathDelayTimer: TimeInterval = -1
    private var comboTimer: TimeInterval = 0
    private var menuScrollX: CGFloat = 0
    private var menuSmoothedY: CGFloat = 208

    private var isFirstPhysicsTickAfterReset = false
    private var hasCompletedInitialSetup = false

    // MARK: - Input State

    private var jumpHeld = false
    private var flightClimbHeld = false
    private var jumpQueued = false
    private var slideHeld = false
    private var slideQueued = false
    private var swipeSlideTimer: TimeInterval = 0
    private var dashQueued = false
    private var flightQueued = false

    // MARK: - Gesture Coach State (per run)

    /// Seconds before the runner reaches the first beam at which the slide cue appears.
    private static let slideCueLeadTime: TimeInterval = 1.1
    /// Slide cue lingers this long after the runner passes the beam without sliding.
    private static let slideCueLingerAfterBeam: TimeInterval = 1.5
    private static let dashCueDuration: TimeInterval = 4.0
    private static let flightCueDuration: TimeInterval = 4.5
    private static let fumbleHintDuration: TimeInterval = 1.8
    /// The dash / flight lessons are shown in at most this many runs before retiring on their own.
    private static let dashCueMaxRuns = 2
    private static let flightCueMaxRuns = 2
    /// Gentle early-run slide prompt window after the runner starts moving.
    private static let earlySlideCueStart: TimeInterval = 0.25
    private static let earlySlideCueEnd: TimeInterval = 4.8

    private var runElapsed: TimeInterval = 0
    private var coachSlideDone = false
    private var coachDashDone = false
    private var coachFlightDone = false
    /// Beam the current slide lesson is about; nil until the cue has been shown this run.
    private var slideCueBeamID: UUID?
    private var slideCueShownThisRun = false
    private var slideCueActive = false
    private var earlySlideCueActive = false
    private var earlySlideCueShownThisRun = false
    /// Countdown after passing the coached beam without sliding; negative when idle.
    private var slideCueHideTimer: TimeInterval = -1
    /// The coached beam was hit without sliding (drives the game-over tip).
    private var slideCueBeamHit = false
    private var dashCueShownThisRun = false
    private var dashCueTimer: TimeInterval = 0
    private var flightCueShownThisRun = false
    private var flightCueTimer: TimeInterval = 0
    private var fumbleHintShownThisRun = false
    private var stumbleCount = 0
    private var fumbleHintTimer: TimeInterval = 0
    #if DEBUG
    /// `--show-coach=slide|dash|flight` pins a cue on screen for screenshots.
    private var debugForcedCoachCue: CoachCue?
    private var debugForcedMilestone: Milestone?
    private var debugForcedScorePopup: Int?
    /// `--outfit-stage=0..4` pins the salaryman's shedding stage for screenshots.
    private var debugForcedOutfitStage: Int?
    /// `--surge=75` pins surge energy at 75% for charge-meter screenshots.
    private var debugForcedSurgeEnergy: Double?
    /// `--flight-demo` fills energy to 100% and auto-triggers flight after launch for screenshots.
    private var debugFlightDemo = false
    private var debugFlightDemoTriggered = false
    /// `--pause-demo` pauses shortly after launch so pause freeze can be screenshotted.
    private var debugPauseDemo = false
    private var debugPauseDemoTriggered = false
    #endif

    // MARK: - Run Scoring

    private var score = 0
    private var combo = 0
    private var maxCombo = 0
    private var perfectJumps = 0
    private var slidesCount = 0
    private var dashesCount = 0
    private var flightsCount = 0
    private var flightPickupNodes: [SKSpriteNode] = []
    private var flightPickupFrames: [SKTexture] = []
    private var flightPickupSpawnTimer: TimeInterval = 0
    private var flightPickupIndex: Int = 0

    // MARK: - Last-train event (optional, once per run)

    private var lastTrainEvent = LastTrainEvent()
    /// Endless-mode boss return-to-sender parry for the encounter in flight.
    private let bossParry = BossParryEncounter()
    private var lastTrainTicketNodes: [SKSpriteNode] = []
    private var ticketRoof: Int?

    // MARK: - City ability (endless only)

    /// Scene-side mirror of `controller.activeAbility`, kept for the timer and visuals.
    private var activeAbility: RunAbility?
    private var abilityRemaining: TimeInterval = 0
    private var abilityGuardFeedbackRemaining: TimeInterval = 0
    private let abilityEffectsLayer = SKNode()
    private let slowMotionTint = SKSpriteNode()
    /// Optional rooftop pigeon reward arcs; endless runs only.
    private let rooftopPigeonGuide = RooftopPigeonGuide()
    /// City-specific rooftop pigeon word formations that scatter as the runner passes.
    private let pigeonWordFormation = PigeonWordFormationSystem()
    private let cityEncounter = CityEncounter()
    private let citySignature = CitySignatureTraversal()
    private var lastDistanceMeters = 0
    /// Dollars already paid for distance this run. $1 is awarded every `salaryMetersPerDollar`.
    private var paidDistanceSalary = 0

    // MARK: - Crane charge rails (optional, endless only)

    private var craneRails = CraneChargeRailTracker()
    private var craneRailNodes: [Int: SKNode] = [:]
    /// Distance / score thresholds celebrated with the top banner.
    private var milestones = RunMilestones()
    /// A score mark reached in the same moment as a distance mark waits for the next frame group.
    private var pendingScoreMilestone: Milestone?
    private var pendingScoreMilestoneDelay: TimeInterval = 0

    // MARK: - HUD Throttling

    private var hudSyncTimer: TimeInterval = 0
    private var lastPushedStats = RunStats()
    private var lastPushedComboRatio: Double = 0
    private var missionToastTimer: TimeInterval = 0
    private var lastMissionUpdateDistance: Int = 0
    private var lastMissionUpdateCombo: Int = 0

    #if DEBUG
    var routeRunner: PlayerController { controller }
    var routeChunks: [SequenceChunk] { levelBuilder.chunks }
    private static let perfLog = Logger(subsystem: "net.hyperpurity.offtheclock", category: "perf")
    private let perfLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private var perfFrames: Int = 0
    private var perfWindowStart: TimeInterval = 0
    private var perfMaxGapMs: Double = 0
    private var perfLastCause: String = "ok"
    private var perfLastDisplayTime: TimeInterval = 0
    #endif

    // MARK: - Haptics

    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let rigidHaptic = UIImpactFeedbackGenerator(style: .rigid)

    // MARK: - Init

    public init(hud: HUDState) {
        self.hud = hud
        self.highlights = HighlightDirector(hud: hud)
        super.init(size: CGSize(width: GameConfig.baseWorldWidth, height: GameConfig.worldHeight))
        self.scaleMode = .aspectFill
        self.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        self.backgroundColor = hud.selectedTheme.palette.skyTop
        setupSceneGraph()
        applyLaunchArgumentsIfPresent()
    }

    @available(*, unavailable)
    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupSceneGraph() {
        AssetManifest.shared.setActiveCity(hud.selectedCity)
        activeModifiers = RunModifiers.combine(city: hud.selectedCity, theme: hud.selectedTheme)
        controller.modifiers = activeModifiers
        controller.onTerrainEvent = { [weak self] event in
            self?.handleTerrainEvent(event)
        }
        let palette = hud.selectedTheme.palette

        worldLayer.zPosition = 0
        addChild(worldLayer)

        playerNode.zPosition = GameConfig.playerZ
        playerNode.onOutfitShed = { [weak self] stage in
            self?.showOutfitShedCallout(stage)
        }
        addChild(playerNode)

        abilityEffectsLayer.zPosition = GameConfig.playerZ + 1
        addChild(abilityEffectsLayer)

        foregroundLayer.zPosition = 20
        addChild(foregroundLayer)

        cameraNode.zPosition = 0
        addChild(cameraNode)
        self.camera = cameraNode

        parallax = ParallaxBackground(viewportSize: viewportSize, theme: palette)
        parallax.zPosition = -100
        parallax.onJetFlyby = { [weak self] in
            self?.audio.playFlyby()
        }
        cameraNode.addChild(parallax)

        spotlightOverlay.zPosition = 95
        spotlightOverlay.texture = Self.makeSpotlightTexture(size: CGSize(width: 512, height: 256))
        spotlightOverlay.alpha = activeModifiers.isSpotlightNight ? Self.nightSpotlightAlpha : 0.0
        spotlightOverlay.isHidden = !activeModifiers.isSpotlightNight
        cameraNode.addChild(spotlightOverlay)

        // Slow motion: a cool wash over the whole view while the world plays back slower.
        slowMotionTint.color = UIColor(red: 0.30, green: 0.55, blue: 1.0, alpha: 1)
        slowMotionTint.colorBlendFactor = 1
        slowMotionTint.blendMode = .add
        slowMotionTint.zPosition = 90
        slowMotionTint.alpha = 0
        slowMotionTint.isHidden = true
        slowMotionTint.size = ViewportCamera.fullScreenOverlaySize(viewportSize: viewportSize, baseScale: 1.4)
        cameraNode.addChild(slowMotionTint)
        refreshCameraOverlays()

        weather = WeatherEffects(viewportSize: viewportSize, theme: palette)
        weather.zPosition = GameConfig.weatherZ
        cameraNode.addChild(weather)

        flashOverlay.zPosition = 120
        flashOverlay.alpha = 0
        flashOverlay.blendMode = .add
        flashOverlay.size = ViewportCamera.fullScreenOverlaySize(viewportSize: viewportSize, baseScale: 1.4)
        cameraNode.addChild(flashOverlay)

        #if DEBUG
        perfLabel.fontSize = 9.5
        perfLabel.fontColor = UIColor(red: 0.25, green: 1.0, blue: 0.85, alpha: 0.92)
        perfLabel.horizontalAlignmentMode = .center
        perfLabel.verticalAlignmentMode = .bottom
        perfLabel.position = CGPoint(x: 0, y: -viewportSize.height * 0.5 + 8)
        perfLabel.zPosition = 200
        perfLabel.text = "PERF: warming..."
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--hide-perf") {
            perfLabel.isHidden = true
        }
        #endif
        cameraNode.addChild(perfLabel)
        #endif

        levelBuilder = LevelBuilder(worldLayer: worldLayer, foregroundLayer: foregroundLayer, theme: palette)

        audio.setMuted(hud.isMuted)
        resetMenuBackdrop()
        // Title music and the SFX pool are warmed after the first frame so cold launch
        // can paint the sky gradient and menu before any audio file I/O.

        lightHaptic.prepare()
        mediumHaptic.prepare()
        rigidHaptic.prepare()
        hasCompletedInitialSetup = true
    }

    private func applyLaunchArgumentsIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        if args.contains("--reset-coach") {
            CoachStore.reset()
        }
        if args.contains("--show-coach=slide") {
            debugForcedCoachCue = .slide
        } else if args.contains("--show-coach=dash") {
            debugForcedCoachCue = .dash
        } else if args.contains("--show-coach=flight") {
            debugForcedCoachCue = .flight
        }
        if args.contains("--flight-demo") {
            debugFlightDemo = true
            debugForcedSurgeEnergy = 1.0
        }
        if args.contains("--pause-demo") {
            debugPauseDemo = true
        }
        // `--show-milestone=1000` pins the distance banner, `--show-milestone=score:10000` the score banner.
        if let flag = args.first(where: { $0.hasPrefix("--show-milestone=") }) {
            let raw = String(flag.dropFirst("--show-milestone=".count))
            if raw.hasPrefix("score:"), let value = Int(raw.dropFirst("score:".count)) {
                debugForcedMilestone = Milestone(kind: .score, value: value, isMajor: value % RunMilestones.majorScoreStep == 0)
            } else if let value = Int(raw) {
                debugForcedMilestone = Milestone(kind: .distance, value: value, isMajor: value % RunMilestones.majorDistanceStep == 0)
            }
        }
        // `--show-score-popup=240` pins a "+240" popup with a x3 multiplier.
        if let flag = args.first(where: { $0.hasPrefix("--show-score-popup=") }),
           let amount = Int(flag.dropFirst("--show-score-popup=".count)) {
            debugForcedScorePopup = amount
        }
        // `--outfit-stage=0..4` pins the salaryman's shedding stage for screenshots.
        if let flag = args.first(where: { $0.hasPrefix("--outfit-stage=") }),
           let stage = Int(flag.dropFirst("--outfit-stage=".count)) {
            debugForcedOutfitStage = max(0, min(4, stage))
        }
        // `--game-over-demo[=meters]` shows the payslip card with a sample run, e.g. for screenshots.
        if let flag = args.first(where: { $0.hasPrefix("--game-over-demo") }) {
            let meters = Int(flag.dropFirst("--game-over-demo".count).drop(while: { $0 == "=" })) ?? 1284
            showDebugGameOver(distanceMeters: meters)
        }
        // `--surge=75` pins surge energy so the charge meter and right-swipe cue can be captured.
        if let flag = args.first(where: { $0.hasPrefix("--surge=") }),
           let percent = Int(flag.dropFirst("--surge=".count)) {
            debugForcedSurgeEnergy = Double(min(max(percent, 0), 100)) / 100.0
        }
        #endif
        if let cityFlagIdx = args.firstIndex(of: "--city"),
           cityFlagIdx + 1 < args.count,
           let requestedCity = GameCity(rawValue: args[cityFlagIdx + 1]) ?? GameCity.allCases.first(where: { $0.rawValue.lowercased() == args[cityFlagIdx + 1].lowercased() }) {
            applyCity(requestedCity, recommendTheme: true)
        }
        if let themeFlagIdx = args.firstIndex(of: "--theme"),
           themeFlagIdx + 1 < args.count,
           let requestedTheme = GameTheme(rawValue: args[themeFlagIdx + 1].lowercased()) {
            applyTheme(requestedTheme)
        }
        if args.contains("--autostart") {
            startRun()
        }
        #if DEBUG
        // `--ability-demo[=ability]` starts the city's ability (or the named one) so it can be captured.
        if let flag = args.first(where: { $0.hasPrefix("--ability-demo") }), hud.phase == .playing {
            let named = String(flag.dropFirst("--ability-demo".count).drop(while: { $0 == "=" }))
            let ability = RunAbility(rawValue: named) ?? RunAbility.ability(for: hud.selectedCity)
            startAbility(ability, at: controller.position)
        }
        #endif
        #if DEBUG
        // `--death-demo=citycast|water` ends a staged run on that cause so the payslip can be captured.
        if let flag = args.first(where: { $0.hasPrefix("--death-demo=") }) {
            showDebugDeath(kind: String(flag.dropFirst("--death-demo=".count)))
        }
        #endif
    }

    #if DEBUG
    /// Screenshot hook: generates an endless stretch, stands the runner where the chosen cause
    /// would strike, and ends the run through the normal death path. Gameplay is unchanged
    /// unless the flag is passed.
    private func showDebugDeath(kind: String) {
        if hud.phase != .playing {
            startRun()
        }
        var probe: CGFloat = 0
        var deathPoint: CGPoint?
        while probe < 30_000, deathPoint == nil {
            _ = levelBuilder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 220), playerVelocityX: 360,
                                    isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 600)
            if kind == "water", let water = levelBuilder.chunks.flatMap(\.waterRects).first {
                // Drop into the open gap before the boat, not the middle of the canal
                // where the body would already be under the street.
                deathPoint = CGPoint(x: water.minX + 22, y: water.maxY + 54)
            } else if kind == "citycast", let cast = levelBuilder.chunks.compactMap(\.cityCast).first {
                deathPoint = CGPoint(x: cast.hazardRect.midX, y: cast.figure.position.y + GameConfig.playerHeight / 2)
            }
            probe += 300
        }
        guard let point = deathPoint else { return }
        // One more pass with the runner on the spot so the character's warning and strike play out.
        for _ in 0..<90 {
            let events = levelBuilder.update(dt: 1 / 60, playerPosition: point, playerVelocityX: 0,
                                             isPlayerDashing: false, cameraLeftX: 0, cameraRightX: point.x + 600,
                                             groundedFeetY: kind == "citycast" ? point.y - GameConfig.playerHeight / 2 : nil)
            handleLevelEvents(events)
        }
        if kind == "water" {
            // Let the fall, the splash and the sink play through the normal update.
            controller.debugHang(at: point)
        } else {
            controller.reset(at: point)
        }
        if kind != "water" {
            let reason: DeathReason = kind == "citycast" ? .cityCast : .fall
            if !controller.isDead {
                handlePlayerEvents(controller.kill(reason: reason))
            }
        }
        currentCameraX = computeTargetCameraX(for: point.x)
        currentCameraY = computeTargetCameraY(for: point.y, isOnFloor: true)
        applyCameraTransform()
        refreshCameraOverlays()
        // Let the canal sink play before the card, the same delay a real miss uses.
        if kind == "water" { return }
        // The staged run skipped the real distance counter; show the staged distance on the card.
        lastDistanceMeters = max(0, Int((point.x / 10).rounded()))
        pushHUDStats(force: true)
        // Same card as a real death, but records and missions are left untouched.
        let epitaph = levelBuilder.epitaph(for: controller.epitaphKey, distanceMeters: lastDistanceMeters, nearX: point.x)
        var stats = currentStatsSnapshot()
        stats.distanceMeters = lastDistanceMeters
        stats.epitaph = epitaph.title
        stats.epitaphSub = epitaph.subtitle
        hud.stats = stats
        hud.phase = .gameOver
    }
    #endif

    // MARK: - Viewport Sizing

    public func resize(to viewSize: CGSize, safeAreaInsets: UIEdgeInsets = .zero) {
        guard viewSize.width > 1, viewSize.height > 1 else { return }

        let newSize = ViewportCamera.logicalSize(forViewSize: viewSize)
        let newInset = ViewportCamera.leadingSafeInset(
            viewSize: viewSize,
            safeAreaInsets: safeAreaInsets,
            logicalWidth: newSize.width
        )

        let sizeChanged = abs(newSize.width - viewportSize.width) > 0.01 ||
            abs(newSize.height - viewportSize.height) > 0.01
        let insetChanged = abs(newInset - safeLeftWorldInset) > 0.01

        safeLeftWorldInset = newInset
        viewportSize = newSize
        if sizeChanged {
            self.size = newSize
            parallax?.resize(to: newSize)
            weather?.resize(to: newSize)
            #if DEBUG
            perfLabel.position = CGPoint(x: 0, y: -newSize.height * 0.5 + 8)
            #endif
        }

        if (sizeChanged || insetChanged), hud.phase == .playing || hud.phase == .paused {
            currentCameraX = ViewportCamera.targetCameraX(
                playerX: controller.position.x,
                viewportWidth: viewportSize.width,
                safeLeftInset: safeLeftWorldInset
            )
            cameraNode.position = CGPoint(x: currentCameraX, y: currentCameraY)
        }
        if sizeChanged || insetChanged {
            refreshCameraOverlays()
        }
    }

    // MARK: - Lifecycle & Transitions

    /// Preloads sound pools and starts title music. Safe to call more than once.
    /// Invoked after the first frame so launch is not blocked on audio I/O.
    public func warmAudioAfterFirstFrame() {
        audio.warmUp()
        CitySetPieceSynth.shared.prepare()
        ChaseBossSynth.shared.prepare()
        TerrainSynth.shared.prepare()
        AssetManifest.shared.prewarmGameplayTextures()
        PlayerNode.prewarmEffects()
        // Pre-build and GPU-upload all active art-style textures and every player outfit stage
        // during the splash screen so Run #1 feels identically smooth to Run #2.
        ArtStyle.prewarmActiveStyle(theme: hud.selectedTheme.palette, city: hud.selectedCity)
        playerNode.prewarmAllOutfitStagesForSplash()
        // Pre-upload hot Run #1 textures to Metal GPU memory and wake the Taptic Engine
        // behind the studio splash screen so the very first landing and impact never stall.
        lightHaptic.prepare()
        mediumHaptic.prepare()
        rigidHaptic.prepare()
        let shedNames = ["shed-briefcase", "shed-paper", "shed-shoe", "shed-jacket", "shed-shirt"]
        let hotTextures = AssetManifest.shared.obstacles1
            + AssetManifest.shared.obstacles2
            + AssetManifest.shared.glassShards
            + AssetManifest.shared.playerFrames(stage: 0)
            + shedNames.map { AssetManifest.shared.texture(named: $0) }
        SKTexture.preload(hotTextures) { }
        guard hud.phase == .menu else { return }
        audio.playMusic(track: hud.selectedTrack, isTitle: true)
    }

    public func startRun() {
        lightHaptic.prepare()
        mediumHaptic.prepare()
        rigidHaptic.prepare()
        guard hasCompletedInitialSetup else { return }
        audio.playMusic(track: hud.selectedTrack, isTitle: false)
        beginFreshRun()
    }

    public func restartRun() {
        guard hasCompletedInitialSetup else { return }
        audio.playMusic(track: hud.selectedTrack, isTitle: false)
        beginFreshRun()
    }

    public func returnToMenu() {
        // Quitting mid-run or leaving the result card deletes the recording and clip.
        if hud.phase == .gameOver {
            highlights.resultCardDismissed()
        } else {
            highlights.returnToMenu()
        }
        clearInputs()
        endAbility()
        clearFlightPickups()
        lastTrainEvent.cancel()
        removeLastTrainTickets()
        bossParry.reset()
        clearCraneRails()
        rooftopPigeonGuide.clear()
        pigeonWordFormation.clear()
        cityEncounter.clear()
        citySignature.clear()
        chaseBoss.reset()
        canopyBounce.removeAll()
        controller.setCanopyPads([])
        hud.phase = .menu
        hud.clearCallout()
        hud.hideCoachCue()
        isPaused = false
        deathDelayTimer = -1
        hitstopTimer = 0
        quakeIntensity = 0
        flashAlpha = 0
        flashOverlay.alpha = 0
        dashZoomPunch = 0
        currentZoom = 1.0
        currentCameraTilt = 0
        cameraNode.setScale(1.0)
        cameraNode.zRotation = 0
        resetMenuBackdrop()
        audio.playMusic(track: hud.selectedTrack, isTitle: true)
    }

    public func togglePause() {
        switch hud.phase {
        case .playing:
            pauseIfPlaying()
        case .paused:
            resumeGame()
        default:
            break
        }
    }

    public func pauseIfPlaying() {
        guard hud.phase == .playing else { return }
        clearInputs()
        hud.phase = .paused
        highlights.pause()
        audio.pauseMusic()
        // Freeze SpriteKit actions (weather-independent VFX, pulses, debris) together
        // with the simulation. `update` already no-ops while `hud.phase == .paused`.
        isPaused = true
    }

    public func resumeGame() {
        guard hud.phase == .paused else { return }
        isPaused = false
        hud.phase = .playing
        lastUpdateTime = 0
        highlights.resume()
        audio.resumeMusic()
    }

    public func applyCity(_ city: GameCity, recommendTheme: Bool = true) {
        // The menu opens the paywall for locked cities; this guard also covers launch flags.
        guard city.isPlayable(ownsCityPack: CityAccess.ownsCityPack) else { return }
        if hud.selectedCity != city {
            hud.selectedCity = city
        }
        AssetManifest.shared.setActiveCity(city)
        bossParry.reset()
        flightPickupFrames.removeAll()
        levelBuilder?.reloadCityTextures()
        playerNode.reloadCityTextures()
        parallax?.reloadCityTextures()

        if recommendTheme {
            applyTheme(city.recommendedTheme)
        } else {
            refreshActiveModifiers()
        }
        if hud.phase == .menu {
            resetMenuBackdrop()
        }
    }

    public func applyArtStyle(_ style: ArtStyle) {
        if hud.selectedArtStyle != style {
            hud.selectedArtStyle = style
        }
        ArtStyle.current = style
        parallax?.applyArtStyle(style)
        playerNode.reloadArtStyle()
        if hud.phase == .menu {
            resetMenuBackdrop()
        }
    }

    public func applyTheme(_ theme: GameTheme) {
        if hud.selectedTheme != theme {
            hud.selectedTheme = theme
        }
        let palette = theme.palette
        backgroundColor = palette.skyTop
        parallax?.applyTheme(palette)
        weather?.applyTheme(palette)
        levelBuilder?.applyTheme(palette)
        refreshActiveModifiers()
    }

    private func refreshActiveModifiers() {
        activeModifiers = RunModifiers.combine(city: hud.selectedCity, theme: hud.selectedTheme)
        controller.modifiers = activeModifiers
        controller.onTerrainEvent = { [weak self] event in
            self?.handleTerrainEvent(event)
        }
        spotlightOverlay.isHidden = !activeModifiers.isSpotlightNight
        spotlightOverlay.alpha = activeModifiers.isSpotlightNight ? Self.nightSpotlightAlpha : 0.0
        refreshCameraOverlays()
        if !activeModifiers.hasWindCycles {
            windCycleElapsed = 0
            currentWindDirection = 0
            currentWindFactor = 0
            controller.windSpeedBias = 0
            weather?.windFactor = 0
            hud.windDirection = 0
        }
        hud.shieldActive = activeModifiers.hasOneTimeShield && (hud.phase == .menu || controller.shieldCharges > 0)
    }

    public func cycleTheme() {
        let all = GameTheme.allCases
        guard let idx = all.firstIndex(of: hud.selectedTheme) else { return }
        let next = all[(idx + 1) % all.count]
        applyTheme(next)
    }

    public func selectTrack(_ track: MusicTrack) {
        hud.selectedTrack = track
        let isTitle = (hud.phase == .menu)
        audio.playMusic(track: track, isTitle: isTitle)
    }

    public func toggleMute() {
        let next = !hud.isMuted
        hud.isMuted = next
        audio.setMuted(next)
    }

    // MARK: - Player Input API

    public func setJumpPressed(_ pressed: Bool) {
        guard hud.phase == .playing else {
            jumpHeld = false
            return
        }
        if pressed && !jumpHeld {
            jumpQueued = true
        }
        jumpHeld = pressed
    }

    public func setSlidePressed(_ pressed: Bool) {
        guard hud.phase == .playing else {
            slideHeld = false
            return
        }
        if pressed && !slideHeld {
            slideQueued = true
        }
        slideHeld = pressed
    }

    public func triggerSwipeSlide() {
        guard hud.phase == .playing else { return }
        slideQueued = true
        // A second finger that is holding a jump keeps the slide short, so lifting it still
        // cuts the jump instead of the swipe tail holding the slide open underneath it.
        let tail = jumpHeld ? GameConfig.slideDuration * 0.35 : GameConfig.slideDuration
        swipeSlideTimer = max(swipeSlideTimer, tail)
    }

    public func triggerDash() {
        guard hud.phase == .playing else { return }
        dashQueued = true
    }

    /// Returns true when the flight was queued, so the touch view knows the held finger should steer.
    @discardableResult
    public func triggerFlight() -> Bool {
        guard hud.phase == .playing else { return false }
        if controller.isFlightReady {
            flightQueued = true
            return true
        } else {
            // Brief visual pulse on the surge gauge reminding player flight unlocks at 100%.
            hud.flightBlockedPulseID &+= 1
            lightHaptic.impactOccurred()
            return false
        }
    }

    /// The finger that swiped up stayed down. While flying it climbs; otherwise nothing happens,
    /// so a swipe up with too little energy never turns into a jump.
    public func setFlightClimbHeld(_ held: Bool) {
        guard hud.phase == .playing else {
            flightClimbHeld = false
            return
        }
        flightClimbHeld = held
    }

    /// Called by the touch view when a swipe matched neither slide, dash, nor flight. Shows the
    /// valid directions once per run; purely informational.
    public func noteAmbiguousSwipe() {
        guard hud.phase == .playing, !fumbleHintShownThisRun else { return }
        // Don't stomp an active lesson cue; the hint can wait for a later run.
        guard hud.coachCue == nil else { return }
        fumbleHintShownThisRun = true
        stumbleCount += 1
        fumbleHintTimer = Self.fumbleHintDuration
        hud.showCoachCue(.fumble)
    }

    private func clearInputs() {
        jumpHeld = false
        flightClimbHeld = false
        jumpQueued = false
        slideHeld = false
        slideQueued = false
        swipeSlideTimer = 0
        dashQueued = false
        flightQueued = false
    }

    // MARK: - Run Reset Helpers

    private func beginFreshRun(seed: UInt64? = nil) {
        if let runID = telemetryRunID, let deathDate = telemetryDeathDate {
            _ = telemetry.markRestarted(runID: runID, at: Date(), after: deathDate)
        }
        clearInputs()
        // Leaving the result card for a new run deletes the previous clip unless it was saved to Photos.
        highlights.runWillStart()
        highlightPreviousBestDistance = hud.runMode.isDaily ? hud.dailyBestDistance : hud.bestDistance
        hud.resetForNewRun()
        hud.phase = .playing

        isPaused = false
        foregroundLayer.removeAllChildren()
        hitstopTimer = 0
        deathDelayTimer = -1
        comboTimer = 0
        quakeIntensity = 0
        flashAlpha = 0
        flashOverlay.alpha = 0
        dashZoomPunch = 0
        currentZoom = 1.0
        currentCameraTilt = 0
        cameraNode.setScale(1.0)
        cameraNode.zRotation = 0
        lastUpdateTime = 0

        score = 0
        combo = 0
        maxCombo = 0
        perfectJumps = 0
        slidesCount = 0
        dashesCount = 0
        flightsCount = 0
        flightPickupNodes.removeAll()
        removeLastTrainTickets()
        lastTrainEvent.reset()
        bossParry.reset()
        endAbility()
        clearCraneRails()
        rooftopPigeonGuide.clear()
        pigeonWordFormation.clear()
        // The previous level's canopy nodes leave with the level reset below;
        // drop the bookkeeping now so nothing stale stays armed.
        canopyBounce.removeAll()
        controller.setCanopyPads([])
        flightPickupSpawnTimer = 0
        flightPickupIndex = 0
        #if DEBUG
        debugFlightDemoTriggered = false
        debugPauseDemoTriggered = false
        #endif
        lastDistanceMeters = 0
        paidDistanceSalary = 0
        runElapsed = 0
        stumbleCount = 0
        telemetryDeathDate = nil
        telemetryRunID = UUID()
        telemetryRunSeed = seed ?? hud.runMode.makeSeed()
        milestones.reset()
        pendingScoreMilestone = nil
        pendingScoreMilestoneDelay = 0
        hudSyncTimer = 0
        lastPushedStats = RunStats()
        lastPushedComboRatio = 0

        let palette = hud.selectedTheme.palette
        activeModifiers = RunModifiers.combine(city: hud.selectedCity, theme: hud.selectedTheme)
        controller.modifiers = activeModifiers
        controller.onTerrainEvent = { [weak self] event in
            self?.handleTerrainEvent(event)
        }
        // Live-run mode gate: only endless dashes earn the capped smash refund; daily keeps legacy rules.
        controller.endlessPacingEnabled = !hud.runMode.isDaily
        controller.dashSmashRefundEnabled = !hud.runMode.isDaily
        windCycleElapsed = 0
        currentWindDirection = 0
        currentWindFactor = 0
        scenery = DistrictScenery()
        announcements = DistrictAnnouncements()
        districts = CityDistrictCatalog.districts(for: hud.selectedCity)
        hud.districtBanner = nil
        weather?.windFactor = 0
        spotlightOverlay.isHidden = !activeModifiers.isSpotlightNight
        spotlightOverlay.alpha = activeModifiers.isSpotlightNight ? Self.nightSpotlightAlpha : 0.0
        levelBuilder.stampInkEnabled = !hud.runMode.isDaily
        levelBuilder.reset(theme: palette, seed: telemetryRunSeed, modifiers: activeModifiers, mode: hud.runMode.isDaily ? .legacy : .endless)
        rooftopPigeonGuide.reset(seed: telemetryRunSeed, endless: !hud.runMode.isDaily, worldLayer: worldLayer)
        pigeonWordFormation.reset(seed: telemetryRunSeed, city: hud.selectedCity, endless: !hud.runMode.isDaily, worldLayer: worldLayer)
        hud.missions.startNewRun()
        missionToastTimer = 0
        lastMissionUpdateDistance = 0
        lastMissionUpdateCombo = 0
        resetCoachForNewRun()
        CoachStore.runsPlayed += 1
        parallax.reset()
        weather.setSpeedIntensity(0)

        let startPos = levelBuilder.startingPlayerPosition
        controller.reset(at: startPos)
        cityEncounter.reset(seed: telemetryRunSeed, mode: hud.runMode, startX: controller.startX)
        citySignature.reset(city: hud.selectedCity, mode: hud.runMode, startX: controller.startX)
        chaseBoss.reset()
        canopyBounce.reset(
            seed: telemetryRunSeed,
            isDaily: hud.runMode.isDaily,
            city: hud.selectedCity,
            gravityScale: activeModifiers.gravityScale,
            startX: startPos.x
        )
        controller.canopyBounceVelocity = CanopyTuning.bounceVelocity(
            gravity: GameConfig.gravity * CGFloat(activeModifiers.gravityScale)
        )
        hud.shieldActive = controller.shieldCharges > 0
        hud.windDirection = 0
        #if DEBUG
        applyDebugSurgePinIfNeeded()
        #endif
        playerNode.isHidden = false
        // Ensure owned defaults stay synced BEFORE applying cosmetics to the node.
        if !hud.missions.isOwned(trail: hud.selectedTrailSkin) {
            hud.selectedTrailSkin = .classic
        }
        if !hud.missions.isOwned(aura: hud.selectedAura) {
            hud.selectedAura = .none
        }
        if !hud.missions.isOwned(tint: hud.selectedTint) {
            hud.selectedTint = .original
        }
        playerNode.trailSkin = hud.selectedTrailSkin
        playerNode.playerAura = hud.selectedAura
        playerNode.playerTint = hud.selectedTint
        playerNode.resetVisuals()
        playerNode.sync(with: controller, theme: palette, dt: 0)
        // Comedic office door push-out puff & fluttering memo sheets behind the runner!
        playerNode.spawnOfficeDoorBurst(in: foregroundLayer, origin: startPos)

        currentCameraX = computeTargetCameraX(for: controller.position.x)
        currentCameraY = computeTargetCameraY(for: controller.position.y, isOnFloor: true)
        cameraNode.position = CGPoint(x: currentCameraX, y: currentCameraY)
        refreshCameraOverlays()
        parallax.update(dt: 0, cameraX: currentCameraX, cameraY: currentCameraY, worldSpeedX: controller.velocity.x)

        isFirstPhysicsTickAfterReset = true
        pushHUDStats(force: true)
    }

    private var debugForcedOutfitStageValue: Int? {
        #if DEBUG
        return debugForcedOutfitStage
        #else
        return nil
        #endif
    }

    private func resetMenuBackdrop() {
        bossParry.reset()
        foregroundLayer.removeAllChildren()
        let palette = hud.selectedTheme.palette
        activeModifiers = RunModifiers.combine(city: hud.selectedCity, theme: hud.selectedTheme)
        levelBuilder.stampInkEnabled = !hud.runMode.isDaily
        levelBuilder.reset(theme: palette, seed: hud.runMode.makeSeed(), modifiers: activeModifiers, mode: hud.runMode.isDaily ? .legacy : .endless)
        spotlightOverlay.isHidden = !activeModifiers.isSpotlightNight
        spotlightOverlay.alpha = activeModifiers.isSpotlightNight ? Self.nightSpotlightAlpha : 0.0
        weather?.windFactor = 0
        hud.shieldActive = activeModifiers.hasOneTimeShield
        hud.windDirection = 0
        parallax.reset()
        weather.setSpeedIntensity(0)

        // Start menu attract camera past the launch hallway so the live skyline,
        // sky gradient, walkers, doves, and rooftop silhouettes shine immediately.
        let openStartX = (levelBuilder.chunks.first?.frame.maxX ?? 544) + viewportSize.width * 0.42
        menuScrollX = openStartX
        menuSmoothedY = 176

        playerNode.isHidden = true

        currentCameraX = menuScrollX
        currentCameraY = menuSmoothedY
        cameraNode.position = CGPoint(x: currentCameraX, y: currentCameraY)
        refreshCameraOverlays()

        _ = levelBuilder.update(
            dt: 0,
            playerPosition: CGPoint(x: currentCameraX - 60, y: 120),
            playerVelocityX: 160,
            isPlayerDashing: false,
            cameraLeftX: currentCameraX - viewportSize.width * 0.5,
            cameraRightX: currentCameraX + viewportSize.width * 0.5
        )
        parallax.update(dt: 0, cameraX: currentCameraX, cameraY: currentCameraY, worldSpeedX: 40)
    }

    // MARK: - Main Frame Loop

    public override func update(_ currentTime: TimeInterval) {
        let rawDt: TimeInterval
        if lastUpdateTime == 0 {
            rawDt = 1.0 / 60.0
        } else {
            rawDt = currentTime - lastUpdateTime
        }
        lastUpdateTime = currentTime

        let dt = min(max(rawDt, 0), 1.0 / 30.0)

        #if DEBUG
        perfFrames += 1
        let gapMs = rawDt * 1000.0
        if gapMs > perfMaxGapMs && rawDt < 0.25 {
            perfMaxGapMs = gapMs
        }
        let nowWall = CACurrentMediaTime()
        if perfWindowStart == 0 {
            perfWindowStart = nowWall
            perfLastDisplayTime = nowWall
        }
        #endif

        switch hud.phase {
        case .menu:
            updateMenuAttract(dt: dt)
        case .playing:
            updatePlaying(dt: dt, rawGapMs: rawDt * 1000.0)
            highlights.update()
        case .paused:
            // Freeze simulation cleanly while paused.
            break
        case .gameOver:
            updateGameOverBackdrop(dt: dt)
        }

        #if DEBUG
        if nowWall - perfLastDisplayTime >= 0.5 {
            let elapsed = max(0.001, nowWall - perfWindowStart)
            let fps = Int((Double(perfFrames) / elapsed).rounded())
            perfLabel.text = String(format: "%dfps | max %.0fms | %@ | n=%d", fps, perfMaxGapMs, perfLastCause, levelBuilder.chunks.count)
            perfFrames = 0
            perfWindowStart = nowWall
            perfMaxGapMs = 0
            perfLastDisplayTime = nowWall
        }
        #endif
    }

    // MARK: - Menu Live Attract Mode

    private func updateMenuAttract(dt: TimeInterval) {
        let scrollSpeed: CGFloat = 42
        menuScrollX += scrollSpeed * CGFloat(dt)

        let camX = menuScrollX
        let camLeft = camX - viewportSize.width * 0.5
        let camRight = camX + viewportSize.width * 0.5

        // Track roofline height gently so buildings stay framed under the title overlay
        // while keeping the upper skyline and sky gradient wide open.
        let sampleChunk = levelBuilder.chunks.first(where: { camX >= $0.frame.minX && camX <= $0.frame.maxX })
            ?? levelBuilder.chunks.first(where: { $0.frame.maxX >= camX })
        let rawTargetY: CGFloat
        if let chunk = sampleChunk {
            if chunk.type == .hallway {
                rawTargetY = min(200, max(150, chunk.frame.maxY - 40))
            } else {
                rawTargetY = min(210, max(145, chunk.frame.maxY + 66))
            }
        } else {
            rawTargetY = 176
        }
        let blend = min(1.0, CGFloat(dt) * 1.4)
        menuSmoothedY += (rawTargetY - menuSmoothedY) * blend

        currentCameraX = camX
        currentCameraY = menuSmoothedY
        cameraNode.position = CGPoint(x: currentCameraX, y: currentCameraY)
        cameraNode.setScale(1.0)
        refreshCameraOverlays()

        // Advance background chunks & flush doves softly far ahead so the city feels alive.
        _ = levelBuilder.update(
            dt: dt,
            playerPosition: CGPoint(x: camX - 40, y: 120),
            playerVelocityX: 160,
            isPlayerDashing: false,
            cameraLeftX: camLeft,
            cameraRightX: camRight
        )

        playerNode.isHidden = true

        parallax.update(dt: dt, cameraX: currentCameraX, cameraY: currentCameraY, worldSpeedX: scrollSpeed * 1.5)
        weather.update(dt: dt, worldSpeedX: 90, isDashing: false)
    }

    // MARK: - Active Gameplay Update

    private func updatePlaying(dt wallDt: TimeInterval, rawGapMs: Double) {
        let palette = hud.selectedTheme.palette
        // Slow motion plays the whole simulation back slower, wall-clock timers excepted.
        updateAbility(wallDt: wallDt)
        let dt = wallDt * (activeAbility?.timeScale ?? 1)

        #if DEBUG
        let tStart = CACurrentMediaTime()
        let wasHitstop = hitstopTimer > 0
        #endif

        // Decay screen flash & quake even during hitstop frames for crisp impact feel.
        updateCameraEffects(dt: dt)
        updateBeatAndMissionToasts(dt: dt)
        #if DEBUG
        let tAfterHud = CACurrentMediaTime()
        #endif
        // Ensure owned defaults stay synced BEFORE assigning so `didSet` only fires on real changes.
        if !hud.missions.isOwned(trail: hud.selectedTrailSkin) {
            hud.selectedTrailSkin = .classic
        }
        if !hud.missions.isOwned(aura: hud.selectedAura) {
            hud.selectedAura = .none
        }
        if !hud.missions.isOwned(tint: hud.selectedTint) {
            hud.selectedTint = .original
        }
        if playerNode.trailSkin != hud.selectedTrailSkin {
            playerNode.trailSkin = hud.selectedTrailSkin
        }
        if playerNode.playerAura != hud.selectedAura {
            playerNode.playerAura = hud.selectedAura
        }
        if playerNode.playerTint != hud.selectedTint {
            playerNode.playerTint = hud.selectedTint
        }

        if hitstopTimer > 0 {
            hitstopTimer = max(0, hitstopTimer - dt)
            #if DEBUG
            applyDebugSurgePinIfNeeded()
            #endif
            applyCameraTransform()
            refreshCameraOverlays()
            #if DEBUG
            perfLastCause = "hitstop"
            #endif
            return
        }

        runElapsed += dt

        #if DEBUG
        if debugPauseDemo && !debugPauseDemoTriggered && runElapsed >= 1.2 {
            debugPauseDemoTriggered = true
            pauseIfPlaying()
            return
        }
        #endif

        // Advance swipe-slide impulse timer.
        if swipeSlideTimer > 0 {
            swipeSlideTimer = max(0, swipeSlideTimer - dt)
        }
        // A tap during the swipe's slide tail is a jump. Drop the tail so the jump is not
        // dived or turned back into a slide. Flight still dives on swipe down.
        if jumpQueued && !controller.isFlying {
            swipeSlideTimer = 0
        }
        let effectiveSlideHeld = slideHeld || (swipeSlideTimer > 0)

        // Build single-frame input snapshot.
        #if DEBUG
        if debugFlightDemo && !debugFlightDemoTriggered && runElapsed >= 0.35 && controller.isFlightReady {
            debugFlightDemoTriggered = true
            flightQueued = true
        }
        #endif
        var frameInput = PlayerInput(
            jumpHeld: jumpHeld || (flightClimbHeld && (controller.isFlying || flightQueued)),
            jumpJustPressed: jumpQueued,
            slideHeld: effectiveSlideHeld,
            slideJustPressed: slideQueued,
            dashJustPressed: dashQueued,
            flightJustPressed: flightQueued
        )
        jumpQueued = false
        slideQueued = false
        dashQueued = false
        flightQueued = false

        // Downhill slopes slide on their own. A jump is legal only on the marked lip.
        let downhill = levelBuilder.downhillControl(playerX: controller.position.x, grounded: controller.isOnFloor)
        controller.forcedSlide = downhill.forceSlide && !controller.isFlying
        if downhill.blockJump {
            // A jump that already left the lip may keep its hold. A new jump may not start.
            frameInput.jumpJustPressed = false
            if controller.isOnFloor {
                frameInput.jumpHeld = false
            }
        }

        // Decay combo timer (much slower while swimming so long pools never unfairly drop streaks).
        if combo > 0 && !controller.isDead {
            let swimDecayScale = controller.isSwimming ? 0.25 : 1.0
            comboTimer -= dt * activeModifiers.comboDecayScale * swimDecayScale
            if comboTimer <= 0 {
                combo = 0
                comboTimer = 0
            }
        }

        // Typhoon wind gusts cycle smoothly between tailwind (+1) and headwind (-1).
        updateWindCycle(dt: dt)
        if activeModifiers.isSpotlightNight {
            let pulse = 0.46 + 0.04 * sin(runElapsed * 2.2)
            spotlightOverlay.alpha = CGFloat(pulse)
        }

        // Check takeoff-edge proximity before physics step.
        let nearEdge = levelBuilder.isPlayerNearTakeoffEdge(
            playerX: controller.position.x,
            playerBottomY: controller.hitbox.minY
        )

        // Arm canopy pads for this step; a pad disarms itself when the run is too fast to land safely.
        controller.setCanopyPads(controller.isDead ? [] : canopyBounce.armedPads(speed: controller.velocity.x))

        let signatureCameraRight = currentCameraX + (viewportSize.width * currentZoom) * 0.5
        citySignature.sync(chunks: levelBuilder.chunks, cameraRight: signatureCameraRight, runner: controller,
                           nextBossX: levelBuilder.nextBossWorldX, reserved: reservedRoofs(for: .signature).contains,
                           cameraLeft: currentCameraX - (viewportSize.width * currentZoom) * 0.5)
        let signaturePlatforms = citySignature.platforms(nearX: controller.position.x)
        let subwayDecks = levelBuilder.subwayDecks(nearX: controller.position.x)
        controller.setCityPlatforms(signaturePlatforms + subwayDecks)
        controller.setSlopeSurfaces(levelBuilder.slopeSurfaces(nearX: controller.position.x))
        controller.setSwimWaters(levelBuilder.swimWaters(nearX: controller.position.x))
        controller.splitRoute = levelBuilder.splitRoute(nearX: controller.position.x)
        if activeAbility?.pullsDollars == true, !controller.isDead {
            levelBuilder.pullDollars(toward: controller.position, dt: dt)
            pullFlightDollars(toward: controller.position, dt: dt)
        }
        let previousHitbox = controller.hitbox
        let wasGrounded = controller.isOnFloor
        let playerEvents = controller.advance(
            dt: dt,
            input: frameInput,
            solidRects: levelBuilder.solidRects(nearX: controller.position.x),
            isNearTakeoffEdge: nearEdge
        )
        handlePlayerEvents(playerEvents)
        // Music rate follows the speed the runner is actually covering, including slow motion.
        audio.followRunSpeed(
            controller.velocity.x,
            timeScale: activeAbility?.timeScale ?? 1,
            dt: wallDt
        )
        // Water is a fail surface. Touching it ends the run immediately; there is no swimming.
        if !controller.isDead, !controller.isFlying, let water = levelBuilder.waterHit(controller.hitbox) {
            CitySetPieceSynth.shared.play(.waterFail)
            splashIntoWater(at: CGPoint(x: controller.position.x, y: water.maxY))
            handlePlayerEvents(controller.drown(surfaceY: water.maxY))
        }
        #if DEBUG
        applyDebugSurgePinIfNeeded()
        let tAfterPhys = CACurrentMediaTime()
        #endif

        // Update level set-pieces, windows, doves, recycling & lookahead.
        let camLeft = currentCameraX - (viewportSize.width * currentZoom) * 0.5
        let camRight = currentCameraX + (viewportSize.width * currentZoom) * 0.5
        let levelEvents = levelBuilder.update(
            dt: dt,
            playerPosition: controller.position,
            playerVelocityX: controller.velocity.x,
            isPlayerDashing: controller.isDashing,
            isPlayerSliding: controller.isSliding,
            cameraLeftX: camLeft,
            cameraRightX: camRight,
            previousPickupRect: previousHitbox,
            groundedFeetY: controller.isOnFloor ? controller.hitbox.minY : nil,
            isPlayerFlying: controller.isFlying
        )
        handleLevelEvents(levelEvents)
        // Advance active 3-tier subway theatres and sync sprite positions / warning lights.
        if !controller.isDead {
            let subwayEvents = levelBuilder.updateSubways(
                dt: dt,
                runnerHitbox: controller.hitbox,
                runnerVelocityX: controller.velocity.x,
                runnerOnFloor: controller.isOnFloor
            )
            if !subwayEvents.isEmpty {
                handleSubwayEvents(subwayEvents)
            }
        }
        levelBuilder.syncSubwayVisuals(time: runElapsed)
        // A roof or deck that moved this frame carries a runner who is still standing on it.
        if controller.isOnFloor, !controller.isDead,
           let shift = levelBuilder.supportShift(playerX: controller.position.x, feetY: controller.hitbox.minY) {
            controller.rideSupport(deltaY: shift)
        }
        // Riding down can meet the canal. Check again after the support has moved.
        if !controller.isDead, !controller.isFlying, let water = levelBuilder.waterHit(controller.hitbox) {
            CitySetPieceSynth.shared.play(.waterFail)
            splashIntoWater(at: CGPoint(x: controller.position.x, y: water.maxY))
            handlePlayerEvents(controller.drown(surfaceY: water.maxY))
        }
        if citySignature.update(runner: controller, input: frameInput, cameraRight: camRight) {
            audio.playPerfect()
            lightHaptic.impactOccurred()
        }
        updateBossParryReturn(dt: dt)
        updateChaseBoss(dt: dt, cameraLeft: camLeft)
        #if DEBUG
        let tAfterBuild = CACurrentMediaTime()
        #endif

        // Obstacle collisions & clean overhead slide rewards.
        if !controller.isDead {
            evaluateObstacles()
            updateFlightPickups(dt: dt, previous: previousHitbox, cameraLeft: camLeft)
            updateRooftopEvents(dt: dt, cameraLeft: camLeft, previous: previousHitbox,
                                playerEvents: playerEvents, previousGrounded: wasGrounded)
        }
        #if DEBUG
        let tAfterObs = CACurrentMediaTime()
        #endif

        // Gesture lessons: show each cue at the moment the move first matters.
        updateCoach(dt: dt)

        // Award distance pay: $1 for every 10 m, without dropping a partial stretch.
        if controller.distanceMeters > lastDistanceMeters {
            lastDistanceMeters = controller.distanceMeters
            let due = lastDistanceMeters / GameConfig.salaryMetersPerDollar
            if due > paidDistanceSalary {
                score += due - paidDistanceSalary
                paidDistanceSalary = due
            }
            highlights.logRecordIfPassed(distance: lastDistanceMeters, previousBest: highlightPreviousBestDistance)
        }
        updateMilestones(dt: dt)
        updateDistrict(dt: dt, left: camLeft, right: camRight)

        // Sync runner visuals & VFX.
        playerNode.sync(with: controller, theme: palette, dt: dt, distanceMeters: lastDistanceMeters, forcedOutfitStage: debugForcedOutfitStageValue)

        // Update camera target smoothly.
        updateCameraTracking(dt: dt)
        applyCameraTransform()
        let visible = CGRect(x: currentCameraX - viewportSize.width * currentZoom / 2,
                             y: currentCameraY - viewportSize.height * currentZoom / 2,
                             width: viewportSize.width * currentZoom, height: viewportSize.height * currentZoom)
        for chunk in levelBuilder.chunks {
            guard let route = chunk.splitRoute, route.kind != .stamp else { continue }
            route.guide(runner: controller, camera: visible)
        }
        refreshCameraOverlays()
        #if DEBUG
        let tAfterPlayer = CACurrentMediaTime()
        #endif

        // Update parallax & weather in camera space.
        let worldSpeed = controller.isDead ? 0 : controller.velocity.x
        parallax.update(dt: dt, cameraX: currentCameraX, cameraY: currentCameraY, worldSpeedX: worldSpeed)
        weather.update(dt: dt, worldSpeedX: worldSpeed, isDashing: controller.isDashing)
        #if DEBUG
        let tAfterBG = CACurrentMediaTime()
        #endif

        // Delayed transition into gameOver card so each scenario's death outro plays cleanly.
        if controller.isDead {
            if deathDelayTimer < 0 {
                let cause = controller.deathVisualCause ?? controller.deathReason.map(DeathVisualCause.from) ?? .fall
                switch cause {
                case .fall:           deathDelayTimer = 0.55
                case .wall:           deathDelayTimer = 0.78
                case .bomb:           deathDelayTimer = 0.85
                case .water:          deathDelayTimer = 0.95
                case .bossProjectile: deathDelayTimer = 0.78
                case .cityCast:       deathDelayTimer = 0.78
                case .bossCatch:      deathDelayTimer = 1.45
                case .subwayExpress:  deathDelayTimer = 0.90
                case .thirdRail:      deathDelayTimer = 0.95
                }
            } else {
                deathDelayTimer -= dt
                if deathDelayTimer <= 0 {
                    finalizeRunAndShowGameOver()
                    return
                }
            }
        }

        isFirstPhysicsTickAfterReset = false

        hudSyncTimer += dt
        if hudSyncTimer >= 1.0 / 15.0 {
            hudSyncTimer = 0
            pushHUDStats(force: false)
        }

        #if DEBUG
        let hudMs = (tAfterHud - tStart) * 1000.0
        let physMs = (tAfterPhys - tAfterHud) * 1000.0
        let buildMs = (tAfterBuild - tAfterPhys) * 1000.0
        let obsMs = (tAfterObs - tAfterBuild) * 1000.0
        let playerMs = (tAfterPlayer - tAfterObs) * 1000.0
        let bgMs = (tAfterBG - tAfterPlayer) * 1000.0
        let totalCpuMs = (tAfterBG - tStart) * 1000.0
        if rawGapMs > 20.0 || totalCpuMs > 6.0 {
            let phases: [(String, Double)] = [
                ("build", buildMs), ("bg", bgMs), ("player", playerMs),
                ("phys", physMs), ("hud", hudMs), ("obs", obsMs)
            ]
            let top = phases.max(by: { $0.1 < $1.1 }) ?? ("gpu", 0)
            let cause = totalCpuMs < 3.0 ? "gpu/sys" : String(format: "%@ %.1fms", top.0, top.1)
            perfLastCause = wasHitstop ? "hitstop" : cause
            Self.perfLog.notice("[HITCH] gap=\(rawGapMs, format: .fixed(precision: 1)) cpu=\(totalCpuMs, format: .fixed(precision: 1)) build=\(buildMs, format: .fixed(precision: 1)) bg=\(bgMs, format: .fixed(precision: 1)) player=\(playerMs, format: .fixed(precision: 1)) phys=\(physMs, format: .fixed(precision: 1)) hud=\(hudMs, format: .fixed(precision: 1)) obs=\(obsMs, format: .fixed(precision: 1)) chunks=\(self.levelBuilder.chunks.count) dist=\(self.controller.distanceMeters)")
            let line = String(format: "gap=%.1f cpu=%.1f build=%.1f bg=%.1f player=%.1f phys=%.1f hud=%.1f obs=%.1f chunks=%d dist=%d hs=%d cause=%@\n", rawGapMs, totalCpuMs, buildMs, bgMs, playerMs, physMs, hudMs, obsMs, levelBuilder.chunks.count, controller.distanceMeters, wasHitstop ? 1 : 0, cause)
            Self.hitchLogQueue.async {
                Self.appendHitchLog(line)
            }
        }
        #endif
    }

    #if DEBUG
    private static let hitchLogQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.hitchlog", qos: .utility)
    private nonisolated static func appendHitchLog(_ line: String) {
        guard let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("hitch.log"),
              let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            }
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
    #endif

    private func updateGameOverBackdrop(dt: TimeInterval) {
        updateCameraEffects(dt: dt)
        if controller.isDead {
            controller.advance(
                dt: dt,
                input: PlayerInput(),
                solidRects: levelBuilder.solidRects(nearX: controller.position.x),
                isNearTakeoffEdge: false
            )
            playerNode.sync(with: controller, theme: hud.selectedTheme.palette, dt: dt, distanceMeters: lastDistanceMeters, forcedOutfitStage: debugForcedOutfitStageValue)
        }
        applyCameraTransform()
        refreshCameraOverlays()
        parallax.update(dt: dt, cameraX: currentCameraX, cameraY: currentCameraY, worldSpeedX: 18)
        weather.update(dt: dt, worldSpeedX: 40, isDashing: false)
    }

    // MARK: - Event Handlers

    private func handlePlayerEvents(_ events: [PlayerEvent]) {
        let palette = hud.selectedTheme.palette

        for event in events {
            switch event {
            case .jumped(let isDouble, let isPerfect):
                highlights.log(.jump(isDouble: isDouble, isPerfect: isPerfect))
                if isDouble {
                    audio.playJump(isDouble: true)
                    awardBonus(GameConfig.doubleJumpPay * max(1, combo))
                    if activeAbility == .tripleJump {
                        let feet = CGPoint(x: controller.position.x, y: controller.hitbox.minY)
                        RoofCollectibleVisualBuilder.playAbilityTakeoff(at: feet, spring: false, in: abilityEffectsLayer)
                    } else {
                        hud.triggerCallout(L10n.calloutDoubleJump, kind: .doubleJump)
                    }
                    lightHaptic.impactOccurred()
                } else if isPerfect {
                    audio.playJump(isDouble: false)
                    audio.playPerfect()
                    perfectJumps += 1
                    hud.missions.recordPerfectJump()
                    let onBeat = audio.isInBeatWindow()
                    incrementCombo()
                    if onBeat {
                        incrementCombo()
                        if activeModifiers.hasBeatBonus {
                            controller.addEnergy(activeModifiers.beatBonusEnergy)
                        }
                    }
                    awardBonus(GameConfig.perfectJumpPay * combo)
                    quake(0.014)
                    let callout = (onBeat && activeModifiers.hasBeatBonus) ? L10n.beatBonusCallout : (onBeat ? L10n.calloutBeatPerfect : L10n.calloutPerfect)
                    hud.triggerCallout(callout, kind: .perfect)
                    let feet = CGPoint(x: controller.position.x, y: controller.hitbox.minY)
                    playerNode.spawnJumpRing(at: feet, in: self, color: palette.accent)
                    playerNode.spawnDustPuff(at: feet, count: 6, in: self, color: palette.accent)
                    mediumHaptic.impactOccurred()
                } else {
                    audio.playJump(isDouble: false)
                    let feet = CGPoint(x: controller.position.x, y: controller.hitbox.minY)
                    playerNode.spawnDustPuff(at: feet, count: 3, in: self, color: UIColor(white: 0.92, alpha: 0.8))
                }

            case .landed(let hard, _):
                if isFirstPhysicsTickAfterReset { break }
                highlights.log(.landed(hard: hard))
                audio.playFootstep(onCrane: controller.onCrane)
                if hard {
                    quake(0.018)
                    mediumHaptic.impactOccurred()
                    mediumHaptic.prepare()
                } else {
                    lightHaptic.prepare()
                }

            case .springBounced:
                let feet = CGPoint(x: controller.position.x, y: controller.hitbox.minY)
                playerNode.triggerSpringBounce()
                RoofCollectibleVisualBuilder.playAbilityTakeoff(at: feet, spring: true, in: abilityEffectsLayer)
                lightHaptic.impactOccurred()
                lightHaptic.prepare()

            case .footstep(let onCrane):
                audio.playFootstep(onCrane: onCrane)

            case .stumbled:
                // Endless runs ease the next few not-yet-generated chunks; daily layouts never change.
                levelBuilder.signalPlayerStumble()
                highlights.log(.stumbled)
                audio.playStumble()
                quake(0.015)

            case .slideStarted:
                highlights.log(.slideStarted)
                audio.playSlide()
                lightHaptic.impactOccurred()
                // Any slide dismisses the slide lesson; the lesson itself completes on a clean beam slide.
                if earlySlideCueActive {
                    hideEarlySlideCue()
                }
                if slideCueActive {
                    hideSlideCue()
                }

            case .slideEnded:
                highlights.log(.slideEnded)

            case .dashStarted:
                highlights.log(.dashStarted)
                audio.playDash()
                dashesCount += 1
                let onBeat = audio.isInBeatWindow()
                incrementCombo()
                if onBeat {
                    incrementCombo()
                    if activeModifiers.hasBeatBonus {
                        controller.addEnergy(activeModifiers.beatBonusEnergy)
                    }
                }
                awardBonus(GameConfig.dashPay * combo)
                dashZoomPunch = -0.028
                flashAlpha = max(flashAlpha, 0.16)
                quake(0.028)
                weather.setSpeedIntensity(1.0)
                let dashCallout = (onBeat && activeModifiers.hasBeatBonus) ? L10n.beatBonusCallout : (onBeat ? L10n.calloutBeatSurge : L10n.calloutSurge)
                hud.triggerCallout(dashCallout, kind: .surge)
                rigidHaptic.impactOccurred()
                if hud.isDashing != true {
                    hud.isDashing = true
                }
                pushHUDStats(force: true)
                if !coachDashDone {
                    coachDashDone = true
                    CoachStore.dashDone = true
                }
                hud.hideCoachCue(.dash)
                dashCueTimer = 0

            case .smashedObstacle:
                highlights.log(.smashedObstacle)
                playerNode.spawnSmashBurst(
                    at: CGPoint(x: controller.hitbox.maxX + 4, y: controller.position.y),
                    in: foregroundLayer,
                    color: palette.accent
                )
                hitstopTimer = 0.016
                quake(0.024)
                incrementCombo()
                hud.missions.recordDashSmash()
                awardBonus(GameConfig.smashPay * combo)
                audio.playObstacleHit()
                mediumHaptic.impactOccurred()
                mediumHaptic.prepare()

            case .flightStarted:
                lastTrainEvent.cancel()
                // Uncollected tickets stay drawn; the ticket update retires them off screen.
                highlights.log(.flightStarted)
                audio.playDash()
                audio.playPerfect()
                flightsCount += 1
                let onBeat = audio.isInBeatWindow()
                incrementCombo()
                if onBeat { incrementCombo() }
                awardBonus(GameConfig.flightPay * combo)
                dashZoomPunch = -0.042
                flashAlpha = max(flashAlpha, 0.20)
                quake(0.032)
                weather.setSpeedIntensity(1.0)
                hud.triggerCallout(L10n.gestureFlightDetailShort, kind: .flight)
                rigidHaptic.impactOccurred()
                hud.isFlying = true
                hud.isFlightWarning = false
                if !coachFlightDone {
                    coachFlightDone = true
                    CoachStore.flightDone = true
                }
                hud.hideCoachCue(.flight)
                flightCueTimer = 0
                pushHUDStats(force: true)

            case .flightEnded:
                // Missed flight pickups stay drawn until they scroll off the left edge.
                highlights.log(.flightEnded)
                hud.isFlying = false
                hud.isFlightWarning = false
                audio.playFlap()
                lightHaptic.impactOccurred()
                pushHUDStats(force: true)

            case .flightWallBump:
                highlights.log(.flightWallBump)
                audio.playWallHit()
                quake(0.032)
                flashAlpha = max(flashAlpha, 0.16)
                rigidHaptic.impactOccurred()
                rigidHaptic.prepare()
                let bumpOrigin = CGPoint(x: controller.hitbox.maxX + 2, y: controller.position.y)
                playerNode.spawnDustPuff(at: bumpOrigin, count: 10, in: foregroundLayer, color: UIColor(red: 1.0, green: 0.72, blue: 0.34, alpha: 0.95))
                playerNode.spawnJumpRing(at: bumpOrigin, in: foregroundLayer, color: UIColor(red: 1.0, green: 0.48, blue: 0.24, alpha: 1.0))

            case .outfitShed(let stage):
                highlights.log(.outfitShed(stage: stage))
                // Visual tumbling item + callout are triggered via PlayerNode.onOutfitShed.
                mediumHaptic.impactOccurred()
                pushHUDStats(force: true)

            case .shieldSaved:
                highlights.log(.shieldSaved)
                audio.playPerfect()
                quake(0.032)
                if !controller.lastGuardWasAbility {
                    chaseBoss.noteRevive()
                    flashAlpha = max(flashAlpha, 0.22)
                }
                mediumHaptic.impactOccurred()
                hud.shieldActive = controller.shieldCharges > 0
                if controller.lastGuardWasAbility {
                    // Continuous briefcase guard: keep the ability running and play a punchy block strike.
                    playBriefcaseStrike(at: CGPoint(x: controller.position.x + 14, y: controller.position.y + 4))
                    abilityGuardFeedbackRemaining = 1.0
                    hud.abilityGuardJustBlocked = true
                    hud.triggerCallout(L10n.abilityGuardSaved, kind: .surge)
                    if activeAbility != .briefcaseGuard {
                        ejectAbilityBriefcase()
                        endAbility()
                    }
                } else {
                    hud.triggerCallout(L10n.shieldSavedCallout, kind: .surge)
                }
                let shieldColor = UIColor(red: 0.24, green: 0.95, blue: 0.78, alpha: 0.95)
                if !controller.lastGuardWasAbility {
                    playerNode.spawnJumpRing(at: controller.position, in: foregroundLayer, color: shieldColor)
                    playerNode.spawnDustPuff(at: controller.position, count: 10, in: foregroundLayer, color: shieldColor)
                }
                pushHUDStats(force: true)

            case .canopyBounced(let id):
                canopyBounce.noteLaunch(padID: id, reduceMotion: MotionEffectsPolicy.prefersReducedMotion)
                audio.playFlap()
                lightHaptic.impactOccurred()
                let feet = CGPoint(x: controller.position.x, y: controller.hitbox.minY)
                playerNode.spawnDustPuff(at: feet, count: MotionEffectsPolicy.scaledParticleCount(8), in: foregroundLayer, color: UIColor(red: 1.0, green: 0.86, blue: 0.40, alpha: 0.95))

            case .died(let reason):
                endAbility()
                audio.beginDeathTransition(reason: reason)
                clearFlightPickups()
                lastTrainEvent.cancel()
                removeLastTrainTickets()
                updateCraneRails()
                clearCraneRails()
                rooftopPigeonGuide.dismiss()
                pigeonWordFormation.dismiss()
                cityEncounter.clear()
                citySignature.clear()
                canopyBounce.removeAll()
                controller.setCanopyPads([])
                let cause = HighlightDeathCause(rawValue: reason.rawValue) ?? (reason == .water ? .fall : .wall)
                highlights.noteDeath(cause: cause)
                clearInputs()
                let visualCause = controller.deathVisualCause ?? DeathVisualCause.from(reason)
                switch visualCause {
                case .subwayExpress:
                    audio.playWallHit()
                    hitstopTimer = max(hitstopTimer, 0.055)
                    flashAlpha = max(flashAlpha, 0.55)
                    quake(0.12)
                case .thirdRail:
                    audio.playWallHit()
                    flashAlpha = max(flashAlpha, 0.48)
                    quake(0.09)
                case .wall:
                    audio.playWallHit()
                    hitstopTimer = max(hitstopTimer, 0.035)
                    quake(0.065)
                case .bomb:
                    audio.playBombHit()
                    hitstopTimer = max(hitstopTimer, 0.04)
                    quake(0.09)
                    flashAlpha = max(flashAlpha, 0.45)
                case .bossProjectile:
                    audio.playWallHit()
                    quake(0.055)
                case .cityCast:
                    audio.playWallHit()
                    quake(0.06)
                case .bossCatch:
                    audio.playWallHit()
                    quake(0.07)
                case .water:
                    // The splash is the impact. A fall off the building keeps the short drop.
                    quake(0.02)
                case .fall:
                    quake(0.03)
                }
                rigidHaptic.impactOccurred()
                pushHUDStats(force: true)
            }
        }
    }

    private func handleLevelEvents(_ events: [LevelBuilder.LevelEvent]) {
        for event in events {
            guard !controller.isDead else { return }
            switch event {
            case .windowShattered:
                audio.playWindowShatter()
                quake(0.018)
                lightHaptic.impactOccurred()
                lightHaptic.prepare()

            case .buildingCollapsed:
                audio.playCrumble()
                // Reduce Motion keeps the cracks and the sink but softens the jolt.
                quake(MotionEffectsPolicy.prefersReducedMotion ? 0.012 : 0.045)

            case .bombLaunched:
                audio.playBombLaunch()

            case .bombExploded:
                audio.playBombExplode()
                quake(0.075)
                flashAlpha = max(flashAlpha, 0.38)
                hitstopTimer = max(hitstopTimer, 0.016)
                rigidHaptic.impactOccurred()
                rigidHaptic.prepare()

            case .bombKilledPlayer:
                if controller.smashBombIfInvulnerable() {
                    awardBonus(GameConfig.bombSmashPay * max(1, combo))
                    flashAlpha = max(flashAlpha, 0.18)
                    handlePlayerEvents([.smashedObstacle])
                } else {
                    let events = controller.kill(reason: .bomb)
                    handlePlayerEvents(events)
                }

            case .giantLegStomp:
                audio.playGiantLeg()
                quake(0.065)
                mediumHaptic.impactOccurred()

            case .bossTelegraph:
                audio.playBombLaunch()
                quake(0.025)
                beginBossParryTelegraph()
            case .bossProjectileLaunched:
                audio.playBombLaunch()
                bossParry.noteLaunch()
            case .bossProjectileMissed(let at):
                audio.playBombExplode()
                playerNode.spawnDustPuff(at: at, count: 12, in: foregroundLayer, color: .red)
                bossParry.endWithoutParry()
            case .bossProjectileHit:
                handleBossProjectileContact()

            case .stampRaised:
                audio.playGiantLegRelease()

            case .giantLegCrushedPlayer:
                if controller.smashBombIfInvulnerable() {
                    flashAlpha = max(flashAlpha, 0.18)
                    handlePlayerEvents([.smashedObstacle])
                } else {
                    let events = controller.kill(reason: .wall, epitaphKey: "stamp")
                    handlePlayerEvents(events)
                }

            case .dovesFlushed:
                audio.playFlap()

            case .enteredCrane(let onCrane):
                controller.onCrane = onCrane

            case .routeWallHit:
                handlePlayerEvents(controller.applyObstacleClip(kind: .low))

            case .edgePassed:
                break

            case .icedCoffeeCollected(let percent):
                guard !hud.runMode.isDaily else { break }
                // The preceding collectible already supplied the salary popup, sound and haptic.
                controller.addEnergy(Double(percent) / 100)
                pushHUDStats(force: true)

            case .paidLeaveCollected(let pay):
                guard !hud.runMode.isDaily else { break }
                score += pay
                if !MotionEffectsPolicy.prefersReducedMotion {
                    hud.addScorePopup(pay, multiplier: 1)
                }
                audio.playPerfect()
                lightHaptic.impactOccurred()
                pushHUDStats(force: true)

            case .stampInkCollected(let at):
                // Endless-only wet ink. Energy only: no speed change, no compulsory follow-up.
                guard !hud.runMode.isDaily else { break }
                controller.addEnergy(StampInkBonus.energyGain * activeModifiers.energyGainScale)
                hud.triggerCallout(L10n.calloutStampInk, kind: .slide)
                audio.playSlide()
                lightHaptic.impactOccurred()
                playerNode.spawnDustPuff(at: at, count: 6, in: foregroundLayer, color: UIColor(red: 0.72, green: 0.16, blue: 0.18, alpha: 1))
                pushHUDStats(force: true)

            case .collectibleCollected(let value, let at):
                let scaled = max(1, Int((Double(value) * activeModifiers.salaryMultiplier).rounded()))
                score += scaled
                hud.addScorePopup(scaled, multiplier: max(1, combo))
                hud.triggerCallout("+\(scaled)", kind: .perfect)
                audio.playCollectible()
                lightHaptic.impactOccurred()
                playerNode.spawnDustPuff(at: at, count: 5, in: foregroundLayer, color: UIColor(red: 1.0, green: 0.88, blue: 0.34, alpha: 1.0))

            case .abilityCollected(let at):
                startAbility(RunAbility.ability(for: hud.selectedCity), at: at)

            case .citySetPieceEntered(let kind):
                if let cue = CitySetPieceSynth.Cue.enter(for: CitySetPieceVisuals.artPiece(kind: kind, city: hud.selectedCity)) {
                    CitySetPieceSynth.shared.play(cue)
                }
            case .cityCastTelegraph:
                CitySetPieceSynth.shared.play(.characterTelegraph)
            case .cityCastAttack:
                CitySetPieceSynth.shared.play(.characterAttack)
            case .cityCastDodged:
                CitySetPieceSynth.shared.play(.successfulDodge)
            case .cityCastHit:
                CitySetPieceSynth.shared.play(.characterAttack)
                let death = controller.kill(reason: .cityCast)
                handlePlayerEvents(death)
            }
        }
    }

    // MARK: - Boss Parry

    /// Endless runs mark the boss throw as returnable. Daily only prompts for a slide.
    private func beginBossParryTelegraph() {
        guard let boss = levelBuilder.activeBossState else { return }
        let parryEnabled = !hud.runMode.isDaily
        bossParry.beginTelegraph(boss: boss, parryEnabled: parryEnabled)
        if parryEnabled {
            BossParryVisuals.showParryTelegraph(on: boss.bossNode, city: hud.selectedCity)
            hud.triggerCallout(BossParryCopy.telegraphCallout, kind: .surge)
        } else {
            hud.triggerCallout(L10n.bossLockWarning, kind: .warning)
        }
    }

    /// The level holds the device at the contact point until this decides the outcome, once.
    private func handleBossProjectileContact() {
        let outcome = BossParryRules.contact(
            parryEnabled: !hud.runMode.isDaily,
            isDashing: controller.isDashing,
            isFlying: controller.isFlying,
            dashRemaining: controller.dashTimer
        )
        switch outcome {
        case .parried:
            // Exactly one outcome per contact: a repeated event finds nothing pending.
            guard levelBuilder.resolveBossProjectileContact(.parried) else { return }
            // The telegraph normally arms the encounter; re-arm from the live boss if it did not.
            if bossParry.boss == nil, let boss = levelBuilder.chunks.lazy.compactMap({ $0.bossState }).first(where: { $0.phase == .returned }) {
                bossParry.beginTelegraph(boss: boss, parryEnabled: true)
            }
            guard bossParry.beginReturn() else {
                // Already returned this throw: the device is simply spent, nothing pays twice.
                levelBuilder.finishBossReturn()
                if let boss = bossParry.boss { BossVisualBuilders.settleProjectile(boss.projectileNode) }
                return
            }
            if bossParry.claimBonus() {
                awardBonus(BossParryRules.bonusPay * max(1, combo))
            }
            hud.triggerCallout(BossParryCopy.parryCallout, kind: .perfect)
            audio.playBossParry()
            quake(0.05)
            rigidHaptic.impactOccurred()
        case .smashed:
            guard levelBuilder.resolveBossProjectileContact(.smashed) else { return }
            bossParry.endWithoutParry()
            awardBonus(GameConfig.bombSmashPay * max(1, combo))
            handlePlayerEvents([.smashedObstacle])
            audio.playDash()
            quake(0.045)
        case .struck:
            guard levelBuilder.resolveBossProjectileContact(.struck) else { return }
            bossParry.endWithoutParry()
            let events = controller.kill(reason: .bossProjectile)
            handlePlayerEvents(events)
            audio.playBombHit()
            quake(0.09)
        }
    }

    /// Flies a parried device back; the bonus was already paid once at the parry.
    /// Steps the chasing boss. He holds off during encounters, set pieces, splits, and flight,
    /// and a catch ends the run with the boss-catch epitaph.
    private func updateChaseBoss(dt: TimeInterval, cameraLeft: CGFloat) {
        let exclusion = ChaseBossSystem.exclusion(
            isDaily: hud.runMode.isDaily, runner: controller, chunks: levelBuilder.chunks,
            activeBoss: levelBuilder.activeBossState != nil, onSplit: controller.splitRoute != nil
        )
        let events = chaseBoss.update(
            ChaseBossSceneState(
                dt: dt, isEndless: !hud.runMode.isDaily, distanceMeters: controller.distanceMeters,
                runnerX: controller.position.x, runnerSpeed: controller.isDead ? 0 : controller.velocity.x,
                runnerFeetY: controller.hitbox.minY, runnerHeight: controller.hitbox.height,
                runnerAlive: !controller.isDead, exclusion: exclusion,
                briefcaseActive: activeAbility == .briefcaseGuard
            ),
            levelBuilder: levelBuilder, worldLayer: worldLayer, cameraLeft: cameraLeft,
            cameraY: currentCameraY, viewHeight: viewportSize.height * currentZoom
        )
        for event in events {
            switch event {
            case .warned:
                hud.triggerCallout(L10n.chaseBossWarning, kind: .warning)
                mediumHaptic.impactOccurred()
            case .appeared:
                hud.triggerCallout(L10n.chaseBossAppeared, kind: .warning)
                quake(0.02)
            case .repelled:
                hitstopTimer = 0.024
                quake(0.042)
                flashAlpha = max(flashAlpha, 0.18)
                rigidHaptic.impactOccurred()
                audio.playObstacleHit()
                audio.playPerfect()
                let bossPos = CGPoint(x: chaseBoss.chase.boss.x, y: chaseBoss.chase.boss.y + 10)
                playerNode.throwBriefcaseAtBoss(bossWorldPos: bossPos, into: foregroundLayer)
                hud.triggerCallout(L10n.abilityGuardRepelledBoss, kind: .surge)
                abilityGuardFeedbackRemaining = 1.2
                hud.abilityGuardJustBlocked = true
            case .caught:
                guard !controller.isDead else { break }
                quake(0.06)
                controller.setBossCatchAnchor(CGPoint(x: chaseBoss.chase.boss.x, y: chaseBoss.chase.boss.y))
                handlePlayerEvents(controller.kill(reason: .bossCatch))
            case .closing, .gaveUp, .warningCancelled, .calledOff:
                break
            }
        }
    }

    private func updateBossParryReturn(dt: TimeInterval) {
        guard bossParry.isReturning else { return }
        guard let boss = bossParry.boss, boss.bossNode.parent != nil else {
            // Chunk recycled mid-flight: drop the return without paying again.
            levelBuilder.finishBossReturn()
            bossParry.reset()
            return
        }
        if bossParry.advanceReturn(dt: dt) {
            levelBuilder.finishBossReturn()
            audio.playBombHit()
            quake(0.035)
            mediumHaptic.impactOccurred()
        }
    }

    // MARK: - Obstacles Evaluation

    private func evaluateObstacles() {
        // Re-assert the live mode gate every evaluation so a daily run never carries the refund.
        controller.dashSmashRefundEnabled = !hud.runMode.isDaily
        let playerRect = controller.hitbox

        let playerX = controller.position.x
        for chunk in levelBuilder.chunks {
            // A beam just behind the runner still needs its clean-slide check.
            if chunk.frame.maxX < playerX - 80 || chunk.frame.minX > playerX + 320 { continue }
            for obstacle in chunk.obstacles {
                if !obstacle.triggered && playerRect.intersects(obstacle.rect) {
                    let clipEvents = controller.applyObstacleClip(
                        kind: obstacle.kind,
                        obstacleID: obstacle.id,
                        isBreakable: obstacle.isBreakable
                    )
                    if clipEvents.contains(.smashedObstacle) {
                        levelBuilder.triggerObstacle(
                            id: obstacle.id,
                            playerVelocityX: controller.velocity.x,
                            smashed: true
                        )
                        handlePlayerEvents(clipEvents)
                    } else if clipEvents.contains(.shieldSaved) {
                        levelBuilder.triggerObstacle(
                            id: obstacle.id,
                            playerVelocityX: controller.velocity.x,
                            smashed: true
                        )
                        handlePlayerEvents(clipEvents)
                    } else if clipEvents.contains(.stumbled) {
                        levelBuilder.triggerObstacle(
                            id: obstacle.id,
                            playerVelocityX: controller.velocity.x,
                            smashed: false
                        )
                        audio.playObstacleHit()
                        handlePlayerEvents(clipEvents)
                        if obstacle.id == slideCueBeamID && !controller.isSliding {
                            // Hit the coached beam without sliding; if the run ends here the
                            // game-over card repeats the lesson.
                            slideCueBeamHit = true
                        }
                    } else if obstacle.kind == .overhead && controller.isSliding {
                        // Clean slide while underneath the beam — handled below when cleared.
                    }
                    continue
                }

                // Reward clean slide underneath an overhead hazard beam.
                if obstacle.kind == .overhead && !obstacle.triggered && !obstacle.clearedRewarded {
                    let passedRight = playerRect.minX > obstacle.rect.maxX
                    if chunk.splitRoute != nil, passedRight, playerRect.minY >= obstacle.rect.maxY {
                        levelBuilder.markObstacleCleared(id: obstacle.id)
                        continue
                    }
                    let stayedBelow = playerRect.maxY <= obstacle.rect.minY + 2
                    let onSameRoof = playerRect.minY >= obstacle.rect.minY - ObstacleNodeBuilder.overheadClearance - 10
                    if passedRight && stayedBelow && onSameRoof {
                        levelBuilder.markObstacleCleared(id: obstacle.id)
                        slidesCount += 1
                        hud.missions.recordOverheadSlide()
                        incrementCombo()
                        awardBonus(GameConfig.slidePay * combo)
                        controller.addEnergy(GameConfig.slideEnergyGain * activeModifiers.energyGainScale)
                        hud.triggerCallout(L10n.calloutSlide, kind: .slide)
                        lightHaptic.impactOccurred()
                        pushHUDStats(force: true)
                        if !coachSlideDone {
                            // First clean beam slide: the lesson is learned for good.
                            coachSlideDone = true
                            CoachStore.slideDone = true
                            hideSlideCue()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Gesture Coach

    private func resetCoachForNewRun() {
        coachSlideDone = CoachStore.slideDone
        coachDashDone = CoachStore.dashDone
        slideCueBeamID = nil
        slideCueShownThisRun = false
        slideCueActive = false
        earlySlideCueActive = false
        earlySlideCueShownThisRun = false
        slideCueHideTimer = -1
        slideCueBeamHit = false
        dashCueShownThisRun = false
        dashCueTimer = 0
        fumbleHintShownThisRun = false
        fumbleHintTimer = 0
        flightCueShownThisRun = false
        flightCueTimer = 0
        coachFlightDone = CoachStore.flightDone
        hud.hideCoachCue()

        #if DEBUG
        if let forced = debugForcedCoachCue {
            hud.showCoachCue(forced, slideStartHint: forced == .slide)
            if forced == .slide {
                slideCueShownThisRun = true
                slideCueActive = true
            } else if forced == .dash {
                dashCueShownThisRun = true
                dashCueTimer = .infinity
            } else if forced == .flight {
                flightCueShownThisRun = true
                flightCueTimer = .infinity
            }
        }
        #endif
    }

    private func updateCoach(dt: TimeInterval) {
        #if DEBUG
        // Forced cues stay pinned until the matching move happens.
        if debugForcedCoachCue != nil {
            if debugForcedCoachCue == .slide && !slideCueActive { hud.hideCoachCue(.slide) }
            if debugForcedCoachCue == .dash && coachDashDone { hud.hideCoachCue(.dash) }
            return
        }
        #endif

        guard !controller.isDead else {
            hud.hideCoachCue()
            return
        }

        updateEarlySlideCue()
        updateSlideLesson(dt: dt)
        updateFlightLesson(dt: dt)
        updateDashLesson(dt: dt)

        if fumbleHintTimer > 0 {
            fumbleHintTimer -= dt
            if fumbleHintTimer <= 0 {
                fumbleHintTimer = 0
                hud.hideCoachCue(.fumble)
            }
        }
    }

    private func updateEarlySlideCue() {
        let shouldTeach = CoachStore.needsSlideLesson || CoachStore.isEarlyRun
        guard shouldTeach, !coachSlideDone || CoachStore.isEarlyRun else {
            if earlySlideCueActive {
                hideEarlySlideCue()
            }
            return
        }

        if earlySlideCueActive {
            if runElapsed > Self.earlySlideCueEnd {
                hideEarlySlideCue()
            }
            return
        }

        guard !earlySlideCueShownThisRun else { return }
        guard runElapsed >= Self.earlySlideCueStart, runElapsed <= Self.earlySlideCueEnd else { return }
        guard hud.coachCue == nil else { return }
        earlySlideCueShownThisRun = true
        earlySlideCueActive = true
        hud.showCoachCue(.slide, slideStartHint: true)
    }

    private func updateSlideLesson(dt: TimeInterval) {
        guard !coachSlideDone else { return }

        if slideCueActive {
            // Hide 1.5 s after the runner has fully passed the coached beam.
            if slideCueHideTimer < 0, let beam = coachedBeam(), controller.hitbox.minX > beam.rect.maxX {
                slideCueHideTimer = Self.slideCueLingerAfterBeam
            }
            if slideCueHideTimer >= 0 {
                slideCueHideTimer -= dt
                if slideCueHideTimer < 0 {
                    hideSlideCue()
                }
            }
            return
        }

        // One lesson per run: pick the first untriggered beam ahead and cue ~1.1 s before it.
        guard !slideCueShownThisRun else { return }
        let speed = controller.velocity.x
        guard speed > 1 else { return }
        let frontX = controller.hitbox.maxX
        var nearest: ObstacleInstance?
        for chunk in levelBuilder.chunks {
            if let route = chunk.splitRoute, route.kind != .stamp, route.launched { continue }
            for obstacle in chunk.obstacles where obstacle.kind == .overhead && !obstacle.triggered {
                guard obstacle.rect.minX > frontX else { continue }
                if nearest == nil || obstacle.rect.minX < nearest!.rect.minX {
                    nearest = obstacle
                }
            }
        }
        guard let beam = nearest else { return }
        let timeToBeam = TimeInterval((beam.rect.minX - frontX) / speed)
        if timeToBeam <= Self.slideCueLeadTime {
            if earlySlideCueActive {
                hideEarlySlideCue()
            }
            slideCueBeamID = beam.id
            slideCueShownThisRun = true
            slideCueActive = true
            hud.showCoachCue(.slide)
        }
    }

    private func coachedBeam() -> ObstacleInstance? {
        guard let id = slideCueBeamID else { return nil }
        for chunk in levelBuilder.chunks {
            if let found = chunk.obstacles.first(where: { $0.id == id }) {
                return found
            }
        }
        return nil
    }

    private func hideSlideCue() {
        slideCueActive = false
        slideCueHideTimer = -1
        hud.hideCoachCue(.slide)
    }

    private func hideEarlySlideCue() {
        earlySlideCueActive = false
        hud.hideCoachCue(.slide)
    }

    private func showOutfitShedCallout(_ stage: Int) {
        guard hud.phase == .playing, let text = L10n.shedCallout(forStage: stage) else { return }
        hud.triggerCallout(text, kind: .surge)
    }

    #if DEBUG
    private func applyDebugSurgePinIfNeeded() {
        guard let pinned = debugForcedSurgeEnergy, !controller.isDashing, !controller.isFlying else { return }
        let delta = pinned - controller.energy
        if abs(delta) > 0.0005 {
            controller.addEnergy(delta)
        }
    }
    #endif

    private func updateFlightLesson(dt: TimeInterval) {
        guard !coachFlightDone else { return }

        if flightCueTimer > 0 {
            flightCueTimer -= dt
            if flightCueTimer <= 0 || !hud.flightReady {
                flightCueTimer = 0
                hud.hideCoachCue(.flight)
            }
            return
        }

        guard !flightCueShownThisRun, hud.flightReady, !controller.isFlying else { return }
        guard hud.coachCue == nil || hud.coachCue == .dash else { return }
        guard CoachStore.flightShownRuns < Self.flightCueMaxRuns else { return }
        flightCueShownThisRun = true
        CoachStore.flightShownRuns += 1
        flightCueTimer = Self.flightCueDuration
        hud.showCoachCue(.flight)
    }

    // Level generation uses the previous camera. Rewards must also clear the
    // camera that will render this step, including the incoming flight zoom.
    private var rewardRightEdge: CGFloat {
        let zoom = ViewportCamera.targetZoom(velocityX: controller.velocity.x,
                                             isFlying: controller.isFlying, dashZoomPunch: 0)
        return max(currentCameraX, computeTargetCameraX(for: controller.position.x))
            + viewportSize.width * max(currentZoom, zoom) * 0.5
    }

    private func clearFlightPickups() {
        flightPickupSpawnTimer = 0
        for node in flightPickupNodes {
            node.removeAllActions()
            node.run(.sequence([.fadeOut(withDuration: 0.1), .removeFromParent()]))
        }
        flightPickupNodes.removeAll()
    }

    private func spawnFlightPickup() {
        let edge = rewardRightEdge
        let x = edge + FlightRewardPlacement.edgeClearance
        var blockers = levelBuilder.rewardBlockers(atX: x)
        for chunk in levelBuilder.chunks {
            blockers += chunk.collectibles.map { $0.worldRect.insetBy(dx: -30, dy: -30) }
        }
        blockers += canopyBounce.active.values.map { $0.placement.rewardRect.insetBy(dx: -30, dy: -30) }
        blockers += rooftopPigeonGuide.activeRewardRects.map { $0.insetBy(dx: -30, dy: -30) }
        guard let point = FlightRewardPlacement.next(
            player: controller.position, velocity: controller.velocity, remaining: controller.flightTimer,
            rightEdge: edge, previous: flightPickupNodes.last?.position,
            solids: levelBuilder.allSolidRects, blockers: blockers
        ) else { return }
        guard let tex = dollarTexture() else { return }
        flightPickupIndex &+= 1
        tex.filteringMode = .nearest
        let node = SKSpriteNode(texture: tex, size: dollarIconSize)
        node.position = point
        node.zPosition = GameConfig.playerZ - 0.5
        foregroundLayer.addChild(node)
        let bob = SKAction.repeatForever(.sequence([
            .moveBy(x: 0, y: 3, duration: 0.25),
            .moveBy(x: 0, y: -3, duration: 0.25)
        ]))
        node.run(bob)
        flightPickupNodes.append(node)
    }

    private func updateFlightPickups(dt: TimeInterval, previous: CGRect, cameraLeft: CGFloat) {
        // Pickups the flight left behind stay on screen, inert, until they scroll off.
        guard controller.isFlying else {
            flightPickupNodes.removeAll { node in
                guard node.frame.maxX < cameraLeft else { return false }
                node.removeAllActions()
                node.removeFromParent()
                return true
            }
            return
        }
        flightPickupSpawnTimer -= dt
        if flightPickupSpawnTimer <= 0 {
            flightPickupSpawnTimer = max(0.14 / activeModifiers.flightPickupDensityScale,
                                         Double(FlightRewardPlacement.minimumSpacing / max(1, controller.velocity.x)))
            spawnFlightPickup()
        }
        guard !flightPickupNodes.isEmpty else { return }
        var remaining: [SKSpriteNode] = []
        remaining.reserveCapacity(flightPickupNodes.count)

        for node in flightPickupNodes {
            if PickupContact.intersects(node.frame.insetBy(dx: -5, dy: -7), from: previous, to: controller.hitbox) {
                let rawPickup = Double(GameConfig.flightPickupScore * max(1, combo))
                let pickupAward = max(1, Int((rawPickup * activeModifiers.flightPickupValueScale * activeModifiers.salaryMultiplier).rounded()))
                score += pickupAward
                hud.addScorePopup(pickupAward, multiplier: max(1, combo))
                audio.playPerfect()
                lightHaptic.impactOccurred()
                playerNode.spawnDustPuff(
                    at: node.position,
                    count: 5,
                    in: foregroundLayer,
                    color: UIColor(red: 1.0, green: 0.88, blue: 0.34, alpha: 1.0)
                )
                node.removeAllActions()
                node.run(.sequence([.group([.scale(to: 1.8, duration: 0.12), .fadeOut(withDuration: 0.12)]), .removeFromParent()]))
            } else if node.frame.maxX < cameraLeft {
                node.removeAllActions()
                node.removeFromParent()
            } else {
                remaining.append(node)
            }
        }
        flightPickupNodes = remaining
    }

    private enum RoofUse { case tickets, canopy, flock, pigeonWord, encounter, rail, signature }

    // Re-read live owners after each planner. Existing offers keep priority across frames.
    private func reservedRoofs(for use: RoofUse) -> Set<Int> {
        var ids = Set<Int>()
        if use != .tickets, let ticketRoof { ids.insert(ticketRoof) }
        if use != .signature, let index = citySignature.reservedIndex { ids.insert(index) }
        if use != .canopy { ids.formUnion(canopyBounce.active.keys) }
        if use != .flock, let flock = rooftopPigeonGuide.activeChunkIndex { ids.insert(flock) }
        if use != .pigeonWord, let wordRoof = pigeonWordFormation.activeChunkIndex { ids.insert(wordRoof) }
        if use != .encounter {
            if let index = cityEncounter.index { ids.insert(index) }
            if let crane = cityEncounter.reservedCrane { ids.insert(crane) }
        }
        if use != .rail { ids.formUnion(craneRailNodes.keys) }
        return ids
    }

    private func updateRooftopEvents(dt: TimeInterval, cameraLeft: CGFloat, previous: CGRect,
                                     playerEvents: [PlayerEvent] = [], previousGrounded: Bool = false) {
        guard !controller.isDead, !hud.runMode.isDaily else { return }
        if let ticketRoof, !levelBuilder.chunks.contains(where: { $0.index == ticketRoof }) {
            // The roof is recycled, so anything still drawn is already off screen.
            removeLastTrainTickets()
        }
        let wasOnTrain = trainActive
        updateLastTrainEvent(dt: dt, previous: previous, cameraLeft: cameraLeft)
        // Include the ticket payout frame. Synchronize new rails only after encounters
        // have had a chance to claim a newly generated crane.
        let busy = wasOnTrain || trainActive || levelBuilder.activeBossState != nil
        updateCanopyBounce(suspended: busy, previous: previous)
        if busy {
            rooftopPigeonGuide.dismiss()
            pigeonWordFormation.dismiss()
        } else {
            updateRooftopPigeonGuide(dt: dt, cameraLeftX: cameraLeft, previous: previous)
            updatePigeonWordFormation(dt: dt, cameraLeftX: cameraLeft)
        }
        let reserved = reservedRoofs(for: .encounter)
        if let bonus = cityEncounter.update(
            chunks: levelBuilder.chunks, runner: controller, previous: previous,
            city: hud.selectedCity, theme: hud.selectedTheme, camera: cameraLeft...rewardRightEdge,
            nextBossX: levelBuilder.nextBossWorldX, suspended: busy, reserved: reserved.contains
        ) {
            awardBonus(bonus)
            audio.playPerfect()
            lightHaptic.impactOccurred()
        }
        updateCraneRails(suspended: busy)
    }

    // MARK: - Rooftop pigeon reward arcs (optional, endless only)

    private func updateRooftopPigeonGuide(dt: TimeInterval, cameraLeftX: CGFloat, previous: CGRect) {
        guard rooftopPigeonGuide.isEnabled else { return }
        var frame = RooftopPigeonFrame(
            dt: dt,
            playerRect: controller.hitbox,
            playerX: controller.position.x,
            playerSpeed: controller.velocity.x,
            isPlayerOnFloor: controller.isOnFloor,
            distanceMeters: controller.distanceMeters,
            chunks: levelBuilder.chunks.map { PigeonChunkSnapshot(chunk: $0) },
            nextBossWorldX: levelBuilder.nextBossWorldX,
            attentionBusy: hud.coachCue != nil || hud.districtBanner != nil || controller.isFlying,
            cameraLeftX: cameraLeftX
        )
        frame.cameraRightX = rewardRightEdge
        frame.previousPlayerRect = previous
        let reserved = reservedRoofs(for: .flock)
        for event in rooftopPigeonGuide.update(frame, reservedRoofs: reserved) {
            switch event {
            case .flockAppeared:
                break
            case .flockFlushed:
                audio.playFlap()
            case .pickupCollected(let value, let at):
                let scaled = max(1, Int((Double(value) * activeModifiers.salaryMultiplier).rounded()))
                score += scaled
                hud.addScorePopup(scaled, multiplier: max(1, combo))
                hud.triggerCallout(L10n.salaryGainText(scaled), kind: .perfect)
                audio.playCollectible()
                lightHaptic.impactOccurred()
                playerNode.spawnDustPuff(at: at, count: 5, in: foregroundLayer, color: UIColor(red: 1.0, green: 0.88, blue: 0.34, alpha: 1.0))
            }
        }
    }

    // MARK: - City rooftop pigeon word formations (endless only)

    private func updatePigeonWordFormation(dt: TimeInterval, cameraLeftX: CGFloat) {
        guard pigeonWordFormation.isEnabled else { return }
        var frame = RooftopPigeonFrame(
            dt: dt,
            playerRect: controller.hitbox,
            playerX: controller.position.x,
            playerSpeed: controller.velocity.x,
            isPlayerOnFloor: controller.isOnFloor,
            distanceMeters: controller.distanceMeters,
            chunks: levelBuilder.chunks.map { PigeonChunkSnapshot(chunk: $0) },
            nextBossWorldX: levelBuilder.nextBossWorldX,
            attentionBusy: hud.coachCue != nil || hud.districtBanner != nil || controller.isFlying,
            cameraLeftX: cameraLeftX
        )
        frame.cameraRightX = rewardRightEdge
        let reserved = reservedRoofs(for: .pigeonWord)
        for event in pigeonWordFormation.update(frame, reservedRoofs: reserved) {
            switch event {
            case .formationAppeared, .formationCleared:
                break
            case .formationScatterStarted(_, let at):
                audio.playFlap()
                playerNode.spawnDustPuff(
                    at: at,
                    count: MotionEffectsPolicy.scaledParticleCount(5),
                    in: foregroundLayer,
                    color: UIColor(white: 0.96, alpha: 0.85)
                )
            }
        }
    }

    // MARK: - Canopy bounce (optional, endless only)

    /// Plans canopies on newly generated safe roofs and pays the high reward once.
    private func updateCanopyBounce(suspended: Bool, previous: CGRect) {
        guard canopyBounce.isEnabled else { return }
        canopyBounce.sync(
            chunks: levelBuilder.chunks,
            solids: levelBuilder.allSolidRects,
            speed: controller.velocity.x,
            lastTrainPending: !hud.runMode.isDaily && !lastTrainEvent.hasEnded,
            cameraRightX: rewardRightEdge, reservedRoofs: reservedRoofs(for: .canopy)
        )
        canopyBounce.setSuspended(suspended, cameraRightX: rewardRightEdge)
        guard let reward = canopyBounce.collectReward(playerRect: controller.hitbox, previous: previous) else { return }
        let scaled = max(1, Int((Double(reward.value) * activeModifiers.salaryMultiplier).rounded()))
        score += scaled
        hud.addScorePopup(scaled, multiplier: max(1, combo))
        hud.triggerCallout("+\(scaled)", kind: .perfect)
        audio.playPerfect()
        lightHaptic.impactOccurred()
        playerNode.spawnDustPuff(
            at: reward.at,
            count: MotionEffectsPolicy.scaledParticleCount(6),
            in: foregroundLayer,
            color: UIColor(red: 1.0, green: 0.88, blue: 0.34, alpha: 1.0)
        )
    }

    // MARK: - City ability

    /// Starts the city's ability and presents its pickup feedback.
    private func startAbility(_ ability: RunAbility, at point: CGPoint) {
        guard !controller.isDead else { return }
        activeAbility = ability
        abilityRemaining = ability.duration
        abilityGuardFeedbackRemaining = 0
        hud.abilityGuardJustBlocked = false
        controller.setAbility(ability)
        hud.activeAbility = ability
        hud.abilitySecondsLeft = Int(ability.duration.rounded(.up))
        hud.abilityJustAcquired = true
        hud.abilityEnding = false
        audio.playAbilityPickup(ability: ability)
        mediumHaptic.impactOccurred()
        abilityEffectsLayer.removeAllChildren()
        RoofCollectibleVisualBuilder.playAbilityBurst(at: point, in: abilityEffectsLayer)
        if ability.timeScale < 1 {
            slowMotionTint.isHidden = false
            slowMotionTint.run(.fadeAlpha(to: 0.16, duration: 0.2))
        }
        playerNode.sync(with: controller, theme: hud.selectedTheme.palette, dt: 0)
        pushHUDStats(force: true)
    }

    /// Uses wall-clock time so slow motion keeps the advertised duration.
    private func updateAbility(wallDt: TimeInterval) {
        if abilityGuardFeedbackRemaining > 0 {
            abilityGuardFeedbackRemaining -= wallDt
            if abilityGuardFeedbackRemaining <= 0 { hud.abilityGuardJustBlocked = false }
        }
        guard let ability = activeAbility else { return }
        guard !controller.isDead else { endAbility(); return }
        abilityRemaining -= wallDt
        if abilityRemaining <= 0 {
            endAbility()
            return
        }
        let ending = abilityRemaining < RunAbility.endingWarning
        if hud.abilityEnding != ending { hud.abilityEnding = ending }
        audio.setAbilityAudioState(ability, remaining: abilityRemaining)
        let justAcquired = ability.duration - abilityRemaining < RunAbility.pickupNoticeDuration
        if hud.abilityJustAcquired != justAcquired { hud.abilityJustAcquired = justAcquired }
        let secondsLeft = Int(abilityRemaining.rounded(.up))
        if hud.abilitySecondsLeft != secondsLeft { hud.abilitySecondsLeft = secondsLeft }
    }

    /// Clears the ability and every visual that came with it. Safe to call when none is running.
    private func endAbility() {
        let hadAbility = activeAbility != nil
        activeAbility = nil
        abilityRemaining = 0
        abilityGuardFeedbackRemaining = 0
        controller.setAbility(nil)
        abilityEffectsLayer.removeAllChildren()
        slowMotionTint.removeAllActions()
        slowMotionTint.alpha = 0
        slowMotionTint.isHidden = true
        if hud.activeAbility != nil { hud.activeAbility = nil }
        if hud.abilitySecondsLeft != 0 { hud.abilitySecondsLeft = 0 }
        if hud.abilityJustAcquired { hud.abilityJustAcquired = false }
        if hud.abilityEnding { hud.abilityEnding = false }
        if hud.abilityAirJumpsLeft != 0 { hud.abilityAirJumpsLeft = 0 }
        if hud.abilityGuardJustBlocked { hud.abilityGuardJustBlocked = false }
        if hadAbility, hud.phase == .playing {
            if !controller.isDead {
                audio.playAbilityEnd()
            } else {
                audio.setAbilityAudioState(nil, remaining: 0)
            }
            hud.shieldActive = controller.shieldCharges > 0
            playerNode.sync(with: controller, theme: hud.selectedTheme.palette, dt: 0)
        } else if hadAbility {
            audio.setAbilityAudioState(nil, remaining: 0)
        }
    }

    private func playBriefcaseStrike(at point: CGPoint, big: Bool = false) {
        let gold = UIColor(red: 1.0, green: 0.82, blue: 0.34, alpha: 0.96)
        playerNode.triggerBriefcaseBlock(big: big)
        playerNode.spawnJumpRing(at: point, in: foregroundLayer, color: gold)
        playerNode.spawnDustPuff(
            at: point,
            count: MotionEffectsPolicy.scaledParticleCount(big ? 12 : 6),
            in: foregroundLayer,
            color: gold
        )
    }

    private func ejectAbilityBriefcase() {
        playerNode.ejectAbilityBriefcase(into: foregroundLayer)
    }

    /// Magnet ability: pull in-flight dollars and last-train dollars toward the runner.
    private func pullFlightDollars(toward target: CGPoint, dt: TimeInterval) {
        let nodes = controller.isFlying ? flightPickupNodes : flightPickupNodes + lastTrainTicketNodes
        for node in nodes {
            let dx = target.x - node.position.x
            let dy = target.y - node.position.y
            let distance = (dx * dx + dy * dy).squareRoot()
            guard distance > 1, distance <= RunAbility.magnetRadius else { continue }
            let step = min(distance, RunAbility.magnetPullSpeed * CGFloat(dt))
            RoofCollectibleVisualBuilder.showMagnetTrail(on: node, dx: dx, dy: dy)
            node.position = CGPoint(x: node.position.x + dx / distance * step, y: node.position.y + dy / distance * step)
        }
    }

    /// Dollar frames shared by roof, flight, last-train and pigeon rewards.
    private func dollarTexture(bundle: Bool = false) -> SKTexture? {
        if flightPickupFrames.isEmpty {
            flightPickupFrames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
        }
        guard !flightPickupFrames.isEmpty else { return nil }
        return flightPickupFrames[bundle && flightPickupFrames.count > 1 ? 1 : 0]
    }

    // MARK: - Last-train event (optional, once per run)

    private var trainActive: Bool {
        lastTrainEvent.state == .warning || lastTrainEvent.state == .collecting
    }

    private func updateLastTrainEvent(dt: TimeInterval, previous: CGRect, cameraLeft: CGFloat) {
        let canStart = levelBuilder.activeBossState == nil && hud.coachCue == nil && !controller.isFlying && !controller.isDashing &&
            hud.districtBanner == nil && announcements.remaining <= 0
        let action = lastTrainEvent.update(distanceMeters: controller.distanceMeters, dt: dt, canStart: canStart)
        switch action {
        case .started:
            hud.triggerCallout(L10n.calloutSurge, kind: .warning)
        case .completed(let success, let bonus):
            // Missed tickets stay drawn until they scroll off; only new collection stops.
            if success {
                awardBonus(bonus)
                hud.triggerCallout(L10n.salaryGainText(bonus), kind: .perfect)
            }
        case .skipped, .cancelled:
            break
        case .none:
            break
        }

        if lastTrainEvent.state == .collecting && !lastTrainEvent.ticketsPlaced {
            spawnLastTrainTickets()
        }
        guard !lastTrainTicketNodes.isEmpty else { return }
        let collecting = lastTrainEvent.state == .collecting
        var remaining: [SKSpriteNode] = []
        for node in lastTrainTicketNodes {
            if collecting, PickupContact.intersects(node.frame.insetBy(dx: -5, dy: -7), from: previous, to: controller.hitbox) {
                if lastTrainEvent.collectTicket(0) {
                    score += 1
                    hud.addScorePopup(1, multiplier: 1)
                    audio.playPerfect()
                    node.removeAllActions()
                    node.run(.sequence([.group([.scale(to: 1.7, duration: 0.1), .fadeOut(withDuration: 0.1)]), .removeFromParent()]))
                }
            } else if node.frame.maxX < cameraLeft {
                node.removeAllActions()
                node.removeFromParent()
            } else {
                remaining.append(node)
            }
        }
        lastTrainTicketNodes = remaining
        if !collecting, lastTrainTicketNodes.isEmpty { ticketRoof = nil }
    }

    private func spawnLastTrainTickets() {
        guard dollarTexture() != nil else { return }
        let edge = rewardRightEdge
        var origin: CGPoint?
        let reserved = reservedRoofs(for: .tickets)
        for chunk in levelBuilder.chunks where !reserved.contains(chunk.index) && chunk.splitRoute == nil &&
            chunk.citySetPiece == nil && chunk.slopeSurface == nil && chunk.swimWater == nil && chunk.subwaySection == nil &&
            chunk.frame.maxX > edge &&
            ((chunk.type == .roof && chunk.solidRects.count == 1) || chunk.type == .hallway) {
            let exclusions = chunk.obstacles.map(\.rect) + chunk.collectibles.map(\.worldRect)
            origin = lastTrainEvent.reserveRow(roof: chunk.frame, exclusions: exclusions, rightEdge: edge,
                                               playerX: controller.position.x, speed: controller.velocity.x)
            if origin != nil { ticketRoof = chunk.index; break }
        }
        guard let origin else { return }
        for index in 0..<LastTrainEvent.ticketCount {
            let texture = flightPickupFrames[0]
            texture.filteringMode = .nearest
            let node = SKSpriteNode(texture: texture, size: dollarIconSize)
            node.position = CGPoint(x: origin.x + CGFloat(index) * LastTrainEvent.spacing, y: origin.y)
            node.zPosition = GameConfig.playerZ - 0.5
            foregroundLayer.addChild(node)
            node.run(.repeatForever(.sequence([.moveBy(x: 0, y: 3, duration: 0.22), .moveBy(x: 0, y: -3, duration: 0.22)])))
            lastTrainTicketNodes.append(node)
        }
    }

    private func removeLastTrainTickets() {
        lastTrainTicketNodes.forEach { $0.removeFromParent() }
        lastTrainTicketNodes.removeAll()
        ticketRoof = nil
    }

    // MARK: - Crane charge rails

    /// Endless runs only. Daily challenges keep their existing rules, so no rail is ever marked there.
    private var craneRailsEnabled: Bool {
        CraneChargeRailRules.isEnabled(for: hud.runMode)
    }

    private func updateCraneRails(suspended: Bool = false) {
        let reserved = reservedRoofs(for: .rail)
        let decks = levelBuilder.chunks.compactMap { chunk -> CraneRailDeck? in
            guard chunk.isCrane, chunk.splitRoute == nil, !reserved.contains(chunk.index), let slab = chunk.solidRects.first else { return nil }
            // The slab top is the walkable deck; the chunk frame can extend a few points past it.
            return CraneRailDeck(
                id: chunk.index,
                deckMinX: chunk.frame.minX,
                deckMaxX: chunk.frame.maxX,
                deckTopY: slab.maxY
            )
        }
        let sync = craneRails.sync(decks: decks, enabled: craneRailsEnabled)
        for id in sync.retired {
            craneRailNodes.removeValue(forKey: id)?.removeFromParent()
        }
        for id in sync.marked {
            guard let span = craneRails.span(of: id) else { continue }
            let node = CraneChargeRailVisuals.makeRail(
                deckID: id,
                span: span,
                reducedMotion: MotionEffectsPolicy.prefersReducedMotion
            )
            worldLayer.addChild(node)
            craneRailNodes[id] = node
        }

        let sample = CraneRailRunnerSample(
            feetX: controller.position.x,
            feetY: controller.hitbox.minY,
            isOnFloor: controller.isOnFloor,
            isSliding: controller.isSliding,
            isDashing: controller.isDashing,
            isFlying: controller.isFlying,
            isDead: controller.isDead,
            attentionBusy: suspended
        )
        let events = craneRails.update(
            sample: sample,
            energyGainScale: activeModifiers.energyGainScale,
            railsEnabled: craneRailsEnabled
        )
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        for event in events {
            switch event {
            case .chargeBegan(let id):
                if let node = craneRailNodes[id] {
                    CraneChargeRailVisuals.apply(.charging, to: node, reducedMotion: reduced)
                }
            case .charged(let id, let energy):
                let state = craneRails.state(of: id) ?? .charged
                if let node = craneRailNodes[id] {
                    CraneChargeRailVisuals.apply(state, to: node, reducedMotion: reduced)
                }
                guard energy > 0 else { break }
                controller.addEnergy(energy)
                let percent = Int((energy * 100).rounded())
                hud.triggerCallout(L10n.craneRailChargeCallout(percent), kind: .surge)
                audio.playPerfect()
                lightHaptic.impactOccurred()
                if let span = craneRails.span(of: id) {
                    CraneChargeRailVisuals.playChargeBurst(
                        at: CGPoint(x: span.endX, y: span.deckTopY + 8),
                        in: foregroundLayer,
                        reducedMotion: reduced
                    )
                }
                pushHUDStats(force: true)
            case .missed(let id), .broken(let id), .withdrawn(let id):
                if let node = craneRailNodes[id], let state = craneRails.state(of: id) {
                    CraneChargeRailVisuals.apply(state, to: node, reducedMotion: reduced)
                }
            case .retired(let id):
                craneRailNodes.removeValue(forKey: id)?.removeFromParent()
            }
        }
    }

    private func clearCraneRails() {
        craneRailNodes.values.forEach { $0.removeFromParent() }
        craneRailNodes.removeAll()
        craneRails.reset()
    }

    private func updateDashLesson(dt: TimeInterval) {
        guard !coachDashDone else { return }

        if dashCueTimer > 0 {
            dashCueTimer -= dt
            if dashCueTimer <= 0 {
                dashCueTimer = 0
                hud.hideCoachCue(.dash)
            }
            return
        }

        guard !dashCueShownThisRun, hud.energyReady, !hud.flightReady, hud.coachCue == nil else { return }
        guard CoachStore.dashShownRuns < Self.dashCueMaxRuns else { return }
        dashCueShownThisRun = true
        CoachStore.dashShownRuns += 1
        dashCueTimer = Self.dashCueDuration
        hud.showCoachCue(.dash)
    }

    // MARK: - Score Popups & Milestones

    /// Adds a trick bonus scaled by the active theme salary multiplier and shows it as "+N".
    private func awardBonus(_ amount: Int) {
        let scaled = max(1, Int((Double(amount) * activeModifiers.salaryMultiplier).rounded()))
        score += scaled
        hud.addScorePopup(scaled, multiplier: combo)
    }

    private func updateWindCycle(dt: TimeInterval) {
        guard activeModifiers.hasWindCycles else {
            if currentWindDirection != 0 || abs(currentWindFactor) > 0.001 {
                currentWindDirection = 0
                currentWindFactor = 0
                controller.windSpeedBias = 0
                weather?.windFactor = 0
                hud.windDirection = 0
            }
            return
        }
        windCycleElapsed += dt
        let period: TimeInterval = 13.0
        let phase = Int(windCycleElapsed / period) % 2
        let targetDir = (phase == 0) ? 1 : -1
        let targetFactor = CGFloat(targetDir)
        let blend = CGFloat(min(1.0, dt * 1.8))
        currentWindFactor += (targetFactor - currentWindFactor) * blend
        weather?.windFactor = currentWindFactor
        controller.windSpeedBias = currentWindFactor * CGFloat(activeModifiers.windSpeedAmplitude)

        if targetDir != currentWindDirection {
            currentWindDirection = targetDir
            hud.windDirection = targetDir
            if windCycleElapsed > 1.0 {
                let label = targetDir > 0 ? L10n.windTailwindLabel : L10n.windHeadwindLabel
                hud.triggerCallout(label, kind: .warning)
            }
        }
    }

    private static func makeSpotlightTexture(size: CGSize) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.36, y: size.height * 0.50)
            let colors = [
                UIColor(red: 0.02, green: 0.05, blue: 0.14, alpha: 0.0).cgColor,
                UIColor(red: 0.02, green: 0.05, blue: 0.14, alpha: 0.08).cgColor,
                UIColor(red: 0.02, green: 0.05, blue: 0.14, alpha: 0.34).cgColor,
                UIColor(red: 0.01, green: 0.03, blue: 0.10, alpha: 0.58).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.38, 0.72, 1.0]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: size.height * 0.16,
                    endCenter: center,
                    endRadius: size.width * 0.62,
                    options: [.drawsAfterEndLocation]
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private func updateDistrict(dt: TimeInterval, left: CGFloat, right: CGFloat) {
        guard !districts.isEmpty else { return }
        let index = CityDistrictCatalog.districtIndex(for: lastDistanceMeters)
        let district = districts[index % districts.count]
        let height = viewportSize.height * currentZoom
        let view = CGRect(x: left, y: currentCameraY - height / 2, width: right - left, height: height)
        let visible = scenery.update(chunks: levelBuilder.chunks, city: hud.selectedCity, startX: controller.startX,
                                     index: index, runnerX: controller.position.x, view: view)
        let busy = controller.isDead || controller.isFlying || controller.isDashing || trainActive ||
            hud.coachCue != nil || hud.milestoneBanner != nil || hud.missionToast != nil || hud.scorePopup != nil ||
            rooftopPigeonGuide.hasActiveFlock || bossParry.boss != nil
        if index > 0, index != announcements.index { highlights.log(.districtChanged) }
        if let key = announcements.update(dt: dt, meters: lastDistanceMeters, district: district,
                                          placeVisible: visible.place, trafficVisible: visible.traffic, busy: busy) {
            let lap = CityDistrictCatalog.lap(for: lastDistanceMeters)
            let title = L10n.districtTitle(key: key)
            hud.showDistrictBanner(lap >= 2 ? "\(title) · L\(lap)" : title)
            if index > 0, key == district.nameKey { audio.playPerfect() }
        } else if announcements.remaining <= 0, hud.districtBanner != nil {
            hud.districtBanner = nil
        }
    }

    private func updateMilestones(dt: TimeInterval) {
        #if DEBUG
        if let amount = debugForcedScorePopup, hud.scorePopup == nil {
            hud.addScorePopup(amount, multiplier: 3, now: -10)
        }
        if let forced = debugForcedMilestone {
            if hud.milestoneBanner == nil {
                hud.showMilestone(
                    forced,
                    isNewRecord: false,
                    nextDistanceMark: forced.kind == .distance ? RunMilestones.nextDistanceMark(after: forced.value) : nil
                )
            }
            return
        }
        #endif

        guard !controller.isDead else { return }

        if let distanceMark = milestones.updateDistance(controller.distanceMeters) {
            celebrate(distanceMark)
        }

        if let scoreMark = milestones.updateScore(score) {
            if hud.milestoneBanner?.milestone.kind == .distance {
                // Let the distance banner land first; the score banner follows.
                pendingScoreMilestone = scoreMark
                pendingScoreMilestoneDelay = 1.4
            } else {
                celebrate(scoreMark)
            }
        }

        if let pending = pendingScoreMilestone {
            pendingScoreMilestoneDelay -= dt
            if pendingScoreMilestoneDelay <= 0 {
                pendingScoreMilestone = nil
                celebrate(pending)
            }
        }
    }

    private func celebrate(_ milestone: Milestone) {
        let isNewRecord = milestone.kind == .distance
            && hud.bestDistance > 0
            && milestone.value > hud.bestDistance
        hud.showMilestone(
            milestone,
            isNewRecord: isNewRecord,
            nextDistanceMark: milestone.kind == .distance
                ? RunMilestones.nextDistanceMark(after: milestone.value)
                : nil
        )
        if milestone.kind == .distance {
            highlights.logMilestone(meters: milestone.value, isNewRecord: isNewRecord)
        }
        // Reward keeping outfit intact across distance milestones!
        if milestone.kind == .distance && controller.outfitStage <= 1 {
            let bonus = controller.outfitStage == 0 ? GameConfig.dignityPayIntact : GameConfig.dignityPayScuffed
            awardBonus(bonus)
            hud.triggerCallout("\(L10n.dignityBonus) \(L10n.salaryGainText(bonus))", kind: .perfect)
        }
        audio.playPerfect()
        if milestone.isMajor {
            flashAlpha = max(flashAlpha, 0.10)
            quake(0.012)
            rigidHaptic.impactOccurred()
        } else {
            mediumHaptic.impactOccurred()
        }
    }

    // MARK: - Combo & Game Over

    #if DEBUG
    /// Fills the HUD with a plausible finished run and shows the payslip card, without saving records.
    private func showDebugGameOver(distanceMeters: Int) {
        let epitaph = levelBuilder.epitaph(for: controller.epitaphKey, distanceMeters: distanceMeters, nearX: controller.position.x)
        hud.stats = RunStats(
            distanceMeters: distanceMeters,
            score: distanceMeters + 64,
            combo: 6,
            maxCombo: 9,
            speedKMH: 0,
            perfectJumps: 7,
            slides: 5,
            dashes: 3,
            energy: 0.3,
            isNewRecord: distanceMeters >= 1000,
            epitaph: epitaph.title,
            epitaphSub: epitaph.subtitle,
            flights: 1,
            outfitStage: 2
        )
        hud.outfitStage = 2
        hud.phase = .gameOver
    }
    #endif

    private func incrementCombo() {
        combo += 1
        maxCombo = max(maxCombo, combo)
        comboTimer = GameConfig.comboDecayTime
    }

    private func finalizeRunAndShowGameOver() {
        let reasonKey = controller.epitaphKey
        let epitaph = levelBuilder.epitaph(
            for: reasonKey,
            distanceMeters: controller.distanceMeters,
            nearX: controller.position.x
        )

        var finalStats = currentStatsSnapshot()
        finalStats.epitaph = epitaph.title
        finalStats.epitaphSub = epitaph.subtitle
        hud.stats = finalStats
        hud.comboTimeRemaining = 0
        hud.isDashing = false
        hud.isFlying = false
        hud.isFlightWarning = false
        hud.outfitStage = controller.outfitStage
        hud.hideCoachCue()
        // Show the tip when the coached beam was hit, or when the lesson cue was on screen
        // and the run ended before the player ever slid cleanly under a beam.
        hud.showSlideTipOnGameOver = !coachSlideDone && (slideCueBeamHit || slideCueShownThisRun)

        hud.missions.depositSalary(score)
        hud.missions.finishRun(
            distanceMeters: controller.distanceMeters,
            maxCombo: maxCombo,
            perfectJumps: perfectJumps,
            slides: slidesCount,
            dashes: dashesCount,
            theme: hud.selectedTheme
        )
        let isNew = hud.recordRunCompletion()
        if isNew {
            hud.triggerCallout(L10n.milestoneNewRecord, kind: .newRecord)
        }
        // Local records above stay the source of truth. Game Center is best effort: it skips
        // signed-out or offline players and never throws back into the game.
        GameCenterManager.shared.submit(distance: controller.distanceMeters, mode: hud.runMode)
        // Stop the recording on the death itself. The result card is not part of the clip.
        highlights.resultCardWillAppear()
        hud.phase = .gameOver
        telemetryDeathDate = Date()
        let recentPattern = levelBuilder.chunks.last(where: { $0.frame.minX <= controller.position.x }).map { String($0.type.rawValue) }
        let snapshot = RunTelemetrySnapshot(
            id: telemetryRunID ?? UUID(), seed: telemetryRunSeed, mode: hud.runMode,
            city: hud.selectedCity, theme: hud.selectedTheme, distance: controller.distanceMeters,
            deathReason: controller.deathReason?.rawValue ?? reasonKey, directorPhase: hud.phase.rawValue,
            recentPatternIdentifier: recentPattern, stumbleCount: stumbleCount
        )
        telemetryRunID = snapshot.id
        _ = telemetry.record(snapshot)
        audio.playGameOver(reason: controller.deathReason ?? .fall)
        // The replay on the card carries the run's own sound, so the live music steps aside.
        if hud.highlightCard == .preparing {
            audio.pauseMusic()
        }
    }

    private func updateBeatAndMissionToasts(dt: TimeInterval) {
        let bp = audio.beatPhase
        if bp.isPlaying {
            // Discrete 2-state beat pulse (~2-4Hz instead of 60-120Hz) so SwiftUI HUD
            // stays razor-responsive without recomputing every frame.
            let targetPulse: Double = bp.phase < 0.14 ? 1.0 : 0.0
            if hud.beatPulse != targetPulse {
                hud.beatPulse = targetPulse
            }
        } else if hud.beatPulse != 0 {
            hud.beatPulse = 0
        }

        // Throttle in-run mission updates and skip synchronous UserDefaults JSON writes
        // during gameplay; completion & finishRun still persist immediately.
        let dist = controller.distanceMeters
        if dist - lastMissionUpdateDistance >= 10 || combo > lastMissionUpdateCombo {
            lastMissionUpdateDistance = dist
            lastMissionUpdateCombo = combo
            hud.missions.recordRunUpdate(
                distanceMeters: dist,
                combo: combo,
                theme: hud.selectedTheme,
                persist: false
            )
        }

        if missionToastTimer > 0 {
            missionToastTimer = max(0, missionToastTimer - dt)
            if missionToastTimer == 0 {
                hud.missionToast = nil
            }
        } else if let next = hud.missions.popNextToast() {
            hud.missionToast = next
            missionToastTimer = 2.6
        }
    }

    // MARK: - Camera & Effects

    private func computeTargetCameraX(for playerX: CGFloat) -> CGFloat {
        ViewportCamera.targetCameraX(
            playerX: playerX,
            viewportWidth: viewportSize.width,
            safeLeftInset: safeLeftWorldInset
        )
    }

    private func computeTargetCameraY(for playerY: CGFloat, isOnFloor: Bool) -> CGFloat {
        ViewportCamera.targetCameraY(
            playerY: playerY,
            isOnFloor: isOnFloor,
            velocityX: controller.velocity.x,
            collapseSink: controller.isDead ? nil : levelBuilder.collapseSinkNear(playerX: controller.position.x),
            terrainHint: controller.isDead ? .none : levelBuilder.terrainCameraHint(playerX: controller.position.x)
        )
    }

    private func handleTerrainEvent(_ event: TerrainEvent) {
        switch event {
        case .enteredSlope(let uphill):
            if !uphill {
                TerrainSynth.shared.play(.downhillWind)
            }
        case .kickerBoost:
            TerrainSynth.shared.play(.kickerLaunch)
            lightHaptic.impactOccurred()
        case .apexLaunch:
            TerrainSynth.shared.play(.apexLaunch)
            lightHaptic.impactOccurred()
        case .enteredWater(let impactSpeed):
            TerrainSynth.shared.play(.waterPlunge)
            let surfaceY = controller.activeSwimWater?.surfaceY ?? controller.position.y
            let intensity = min(1.8, max(0.8, impactSpeed / 220))
            splashIntoWater(at: CGPoint(x: controller.position.x, y: surfaceY), intensity: intensity)
            quakeIntensity = max(quakeIntensity, min(0.055, 0.025 * intensity))
            mediumHaptic.impactOccurred()
        case .exitedWater:
            TerrainSynth.shared.play(.waterExit)
        case .dolphinLeaped:
            TerrainSynth.shared.play(.dolphinLeap)
            lightHaptic.impactOccurred()
        case .diveStarted:
            TerrainSynth.shared.play(.diveSubmerge)
        case .diveEnded:
            break
        case .hydroDash:
            TerrainSynth.shared.play(.hydroDash)
            dashZoomPunch = min(dashZoomPunch, -0.028)
            quakeIntensity = max(quakeIntensity, 0.026)
            mediumHaptic.impactOccurred()
        }
    }

    private func handleSubwayEvents(_ events: [SubwayEvent]) {
        for event in events {
            switch event {
            case .enteredSection:
                TerrainSynth.shared.play(.subwayClack, volume: 0.5)
            case .expressWarningStarted:
                TerrainSynth.shared.play(.subwayHorn)
                lightHaptic.impactOccurred()
            case .expressPassed(let nearMiss):
                if nearMiss {
                    audio.playPerfect()
                    score += 5
                    combo += 1
                    comboTimer = GameConfig.comboDecayTime
                    maxCombo = max(maxCombo, combo)
                    lightHaptic.impactOccurred()
                }
            case .expressHitBounce(let suggestedLiftY):
                let hitEvents = controller.applySubwayExpressHit(liftY: suggestedLiftY)
                handlePlayerEvents(hitEvents)
                flashAlpha = max(flashAlpha, 0.45)
                quakeIntensity = max(quakeIntensity, 0.11)
                mediumHaptic.impactOccurred()
            case .thirdRailShock:
                let shockEvents = controller.applySubwayShock()
                if !shockEvents.isEmpty {
                    handlePlayerEvents(shockEvents)
                    flashAlpha = max(flashAlpha, 0.40)
                    quakeIntensity = max(quakeIntensity, 0.09)
                    TerrainSynth.shared.play(.steamHiss, volume: 0.9)
                    mediumHaptic.impactOccurred()
                }
            case .steamGrateBoost(let velocityY):
                controller.applySteamBoost(velocityY: velocityY)
                TerrainSynth.shared.play(.steamHiss)
                lightHaptic.impactOccurred()
            case .railClack:
                TerrainSynth.shared.play(.subwayClack, volume: 0.35)
            }
        }
    }

    /// Splash at the canal or swim surface: expanding crown rings, droplets, and rising bubbles.
    private func splashIntoWater(at surface: CGPoint, intensity: CGFloat = 1.0) {
        let clamped = max(0.8, min(1.8, intensity))
        let ring = SKShapeNode(circleOfRadius: 6 * clamped)
        ring.strokeColor = UIColor(red: 0.85, green: 0.98, blue: 1.0, alpha: 0.95)
        ring.lineWidth = 1.8
        ring.fillColor = UIColor(red: 0.45, green: 0.92, blue: 1.0, alpha: 0.22)
        ring.position = surface
        ring.zPosition = GameConfig.playerZ + 2
        worldLayer.addChild(ring)
        ring.run(.sequence([
            .group([.scale(to: 3.4 * clamped, duration: 0.30), .fadeOut(withDuration: 0.30)]),
            .removeFromParent()
        ]))
        let dropCount = clamped > 1.05 ? 14 : 7
        for index in 0..<dropCount {
            let spread = CGFloat(index) - CGFloat(dropCount - 1) * 0.5
            let drop = SKSpriteNode(
                color: index % 2 == 0
                    ? UIColor(red: 0.92, green: 0.99, blue: 1.0, alpha: 1)
                    : UIColor(red: 0.40, green: 0.88, blue: 0.98, alpha: 1),
                size: CGSize(width: 2.5, height: 3.5)
            )
            drop.position = surface
            drop.zPosition = GameConfig.playerZ + 2
            worldLayer.addChild(drop)
            let dx = spread * (clamped > 1.05 ? 5.5 : 7)
            let dy = (18 + CGFloat(index % 4) * 5) * clamped
            drop.run(.sequence([
                .group([
                    .moveBy(x: dx, y: dy, duration: 0.22),
                    .fadeOut(withDuration: 0.36)
                ]),
                .removeFromParent()
            ]))
        }
        // Bubbles come up after the body goes under. A fall off the roof has none.
        for index in 0..<4 {
            let bubble = SKShapeNode(circleOfRadius: 1.6 + CGFloat(index % 2))
            bubble.strokeColor = UIColor(white: 0.9, alpha: 0.8)
            bubble.fillColor = UIColor(red: 0.7, green: 0.86, blue: 0.95, alpha: 0.35)
            bubble.lineWidth = 0.6
            bubble.position = CGPoint(x: surface.x + CGFloat(index - 1) * 5, y: surface.y - 8)
            bubble.zPosition = GameConfig.playerZ + 2
            bubble.alpha = 0
            worldLayer.addChild(bubble)
            bubble.run(.sequence([
                .wait(forDuration: 0.28 + Double(index) * 0.08),
                .fadeIn(withDuration: 0.06),
                .group([
                    .moveBy(x: CGFloat(index - 1) * 2, y: 14, duration: 0.42),
                    .fadeOut(withDuration: 0.42)
                ]),
                .removeFromParent()
            ]))
        }
    }

    private func updateCameraTracking(dt: TimeInterval) {
        let targetX = computeTargetCameraX(for: controller.position.x)
        let targetY = computeTargetCameraY(for: controller.position.y, isOnFloor: controller.isOnFloor)

        if controller.isDead && (controller.deathReason == .fall || controller.deathReason == .water) {
            // A fall holds the skyline. A canal death holds the surface the body sank under.
            currentCameraX += (targetX - currentCameraX) * min(1, CGFloat(dt) * 2.0)
            return
        }

        currentCameraX = targetX
        let yBlend = min(1.0, CGFloat(dt) * (controller.isOnFloor ? 7.5 : 5.2))
        currentCameraY += (targetY - currentCameraY) * yBlend

        // Subtle speed-based zoom out (1.00 -> 1.06), wider aerial framing while flying, + terrain framing + dash zoom punch.
        let terrainHint = controller.isDead ? TerrainCameraHint.none : levelBuilder.terrainCameraHint(playerX: controller.position.x)
        let targetZoom = ViewportCamera.targetZoom(
            velocityX: controller.velocity.x,
            isFlying: controller.isFlying,
            dashZoomPunch: dashZoomPunch,
            terrainHint: terrainHint
        )
        let zoomBlend = min(1.0, CGFloat(dt) * (controller.isFlying ? 4.5 : 6.5))
        currentZoom += (targetZoom - currentZoom) * zoomBlend

        let targetTilt = ViewportCamera.targetTiltRadians(
            slopeAngle: controller.currentSlopeAngle,
            terrainHint: terrainHint,
            reduceMotion: MotionEffectsPolicy.prefersReducedMotion
        )
        currentCameraTilt += (targetTilt - currentCameraTilt) * min(1.0, CGFloat(dt) * 6.0)
    }

    private func updateCameraEffects(dt: TimeInterval) {
        if quakeIntensity > 0 {
            quakeIntensity = max(0, quakeIntensity - CGFloat(dt) * 0.14)
        }
        if dashZoomPunch < 0 {
            dashZoomPunch = min(0, dashZoomPunch + CGFloat(dt) * 0.12)
        }
        if flashAlpha > 0 {
            flashAlpha = max(0, flashAlpha - CGFloat(dt) * 2.2)
            flashOverlay.alpha = flashAlpha
        }
    }

    private func applyCameraTransform() {
        var shakeX: CGFloat = 0
        var shakeY: CGFloat = 0
        if quakeIntensity > 0.001 {
            let amp = quakeIntensity * 110
            shakeX = CGFloat.random(in: -amp...amp)
            shakeY = CGFloat.random(in: -amp...amp)
        }
        cameraNode.position = CGPoint(x: currentCameraX + shakeX, y: currentCameraY + shakeY)
        cameraNode.setScale(currentZoom)
        cameraNode.zRotation = currentCameraTilt
    }

    /// Keeps night spotlight and hit-flash covering the live camera, with the
    /// authored spotlight hole tracking the runner in camera space.
    private func refreshCameraOverlays() {
        flashOverlay.size = ViewportCamera.fullScreenOverlaySize(viewportSize: viewportSize, baseScale: 1.4)

        let focusWorld: CGPoint
        if playerNode.isHidden {
            let menuFocusX = currentCameraX - viewportSize.width * 0.5 + safeLeftWorldInset + ViewportCamera.runnerLeadingMargin
            focusWorld = CGPoint(x: menuFocusX, y: currentCameraY - 12)
        } else {
            focusWorld = playerNode.position
        }
        let focus = ViewportCamera.pointInCameraSpace(world: focusWorld, cameraPosition: cameraNode.position)
        let layout = ViewportCamera.spotlightLayout(viewportSize: viewportSize, focusInCamera: focus)
        spotlightOverlay.size = layout.size
        spotlightOverlay.position = layout.position
        slowMotionTint.size = ViewportCamera.fullScreenOverlaySize(viewportSize: viewportSize, baseScale: currentZoom * 1.4)
    }

    private func quake(_ intensity: CGFloat) {
        quakeIntensity = max(quakeIntensity, intensity)
    }

    // MARK: - HUD Sync

    private func currentStatsSnapshot() -> RunStats {
        let kmh = max(0, Int((controller.velocity.x / 10.0 * 3.6).rounded()))
        return RunStats(
            distanceMeters: controller.distanceMeters,
            score: score,
            combo: combo,
            maxCombo: maxCombo,
            speedKMH: kmh,
            perfectJumps: perfectJumps,
            slides: slidesCount,
            dashes: dashesCount,
            energy: controller.energy,
            isNewRecord: hud.stats.isNewRecord,
            epitaph: hud.stats.epitaph,
            epitaphSub: hud.stats.epitaphSub,
            flights: flightsCount,
            outfitStage: debugForcedOutfitStageValue ?? controller.outfitStage
        )
    }

    private func pushHUDStats(force: Bool) {
        let snapshot = currentStatsSnapshot()
        let comboRatio = combo > 0 ? min(max(comboTimer / GameConfig.comboDecayTime, 0), 1) : 0

        if force || snapshot != lastPushedStats {
            lastPushedStats = snapshot
            hud.stats = snapshot
        }
        if hud.isDashing != controller.isDashing {
            hud.isDashing = controller.isDashing
        }
        if hud.isFlying != controller.isFlying {
            hud.isFlying = controller.isFlying
        }
        if hud.isFlightWarning != controller.isFlightWarning {
            hud.isFlightWarning = controller.isFlightWarning
        }
        let visibleStage = debugForcedOutfitStageValue ?? controller.outfitStage
        if hud.outfitStage != visibleStage {
            hud.outfitStage = visibleStage
        }
        if activeAbility == .tripleJump {
            let jumps = controller.isOnFloor ? RunAbility.tripleJump.airJumps : controller.airJumpsRemaining
            if hud.abilityAirJumpsLeft != jumps { hud.abilityAirJumpsLeft = jumps }
        }
        let hasShield = controller.shieldCharges > 0
        if hud.shieldActive != hasShield {
            hud.shieldActive = hasShield
        }
        if force || abs(comboRatio - lastPushedComboRatio) > 0.015 {
            lastPushedComboRatio = comboRatio
            hud.comboTimeRemaining = comboRatio
        }
    }
}

#if DEBUG
// Drive the scene's normal reward pass on a controlled runway in integration tests.
extension GameScene {
    func startRoofSample(seed: UInt64) -> (PlayerController, LevelBuilder) {
        beginFreshRun(seed: seed)
        hud.hideCoachCue()
        return (controller, levelBuilder)
    }

    var sampleRightEdge: CGFloat { rewardRightEdge }

    var sampleRoofOwners: [Int] {
        var ids = Array(canopyBounce.active.keys)
        ids.append(contentsOf: craneRailNodes.keys)
        ids.append(contentsOf: [ticketRoof, rooftopPigeonGuide.activeChunkIndex, pigeonWordFormation.activeChunkIndex, cityEncounter.index].compactMap { $0 })
        if let crane = cityEncounter.reservedCrane, crane != cityEncounter.index { ids.append(crane) }
        return ids
    }

    func stepRoofSample(previous: CGRect, left: CGFloat) {
        updateRooftopEvents(dt: 0.05, cameraLeft: left, previous: previous)
    }

    func settleRoofSample(_ events: [LevelBuilder.LevelEvent]) -> Int {
        handleLevelEvents(events)
        return score
    }

    func endRoofSample() {
        handlePlayerEvents(controller.kill(reason: .fall))
    }
}
#endif
