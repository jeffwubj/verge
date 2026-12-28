import CoreGraphics
import SpriteKit
import UIKit

/// Visual `SKNode` wrapper for the Verge runner sprite and movement VFX.
///
/// Consumes sliced 30×30 `.nearest` textures from `AssetManifest.shared.playerFrames`
/// and mirrors original Canabalt animation indices while adding slide crouch/sparks,
/// double-jump tuck flip + ring, and Surge Dash tint + afterimage ghosts.
@MainActor
public final class PlayerNode: SKNode {
    // MARK: - Animation Definitions

    private enum AnimState: Equatable {
        case run(tier: Int)
        case jump
        case fall
        case stumble(tier: Int)
        case slide
        case dash
        case fly
        case swim
    }

    private static let runFrames = Array(0...15)
    private static let runFastFrames = [0, 2, 4, 6, 8, 10, 12, 14]
    private static let jumpFrames = Array(16...19)
    private static let fallFrames = Array(20...26)
    private static let stumbleFrames = Array(27...37)
    private static let slideFrameIndex = 28

    // Original Canabalt hitbox 16×18 inside 30×30 sprite with offset (6, 12) top-left.
    // Feet touch the bottom edge of both the hitbox and the 30×30 frame.
    private static let standingSpriteOffset = CGPoint(x: 1, y: 6)
    private static let slidingSpriteOffset = CGPoint(x: 0, y: 2.8)
    private static let slideScaleX: CGFloat = 1.25
    private static let slideScaleY: CGFloat = 0.62
    private static let slideRotation: CGFloat = 0.22

    private static let afterimageInterval: TimeInterval = 0.024
    private static let slideSparkInterval: TimeInterval = 0.040
    private static let flipDuration: TimeInterval = 0.22
    private static let landSquashDuration: TimeInterval = 0.10
    private static let jumpStretchDuration: TimeInterval = 0.11

    /// Shortest-angle interpolation so rotations never unwind backwards across ±2π.
    private static func lerpAngle(from current: CGFloat, to target: CGFloat, t: CGFloat) -> CGFloat {
        let diff = atan2(sin(target - current), cos(target - current))
        return current + diff * t
    }

    private static func normalizedAngle(_ angle: CGFloat) -> CGFloat {
        atan2(sin(angle), cos(angle))
    }

    private static let prismColors: [UIColor] = [
        UIColor(red: 0.00, green: 0.96, blue: 1.00, alpha: 1.0), // cyan
        UIColor(red: 0.56, green: 0.27, blue: 1.00, alpha: 1.0), // violet
        UIColor(red: 1.00, green: 0.18, blue: 0.65, alpha: 1.0), // magenta
        UIColor(red: 1.00, green: 0.84, blue: 0.20, alpha: 1.0), // gold
        UIColor(red: 0.45, green: 1.00, blue: 0.30, alpha: 1.0)  // lime
    ]

    private static let emberColors: [UIColor] = [
        UIColor(red: 1.00, green: 0.72, blue: 0.18, alpha: 1.0),
        UIColor(red: 1.00, green: 0.45, blue: 0.12, alpha: 1.0),
        UIColor(red: 1.00, green: 0.28, blue: 0.08, alpha: 1.0)
    ]

    // MARK: - Nodes & State

    public let sprite: SKSpriteNode
    private let styleContactShadow = SKShapeNode(ellipseOf: CGSize(width: 18, height: 4.5))
    private let waterCrop = SKCropNode()
    private let waterMask = SKSpriteNode(color: .white, size: CGSize(width: 120, height: 240))
    private let flightOverlay: SKSpriteNode
    private let flightFlame: SKSpriteNode
    private let shieldRingNode: SKShapeNode
    private let shieldTicksNode: SKShapeNode
    private let abilityAuraNode: SKShapeNode
    public let abilityRig = PlayerAbilityRig()
    private let dashSlashNode: SKNode
    private let dashSlashOuter: SKShapeNode
    private let dashSlashCore: SKShapeNode
    private let dashSlashWisps: SKShapeNode
    private let swimRig = SKNode()
    private let swimFrontArm = SKNode()
    private let swimBackArm = SKNode()
    private let swimWakeStrip = SKSpriteNode(color: UIColor(white: 0.96, alpha: 0.78), size: CGSize(width: 14, height: 2))
    private var coatWingTexture: SKTexture
    private var paperPlaneTexture: SKTexture
    private var jetChairTexture: SKTexture
    private var flameFrames: [SKTexture]
    public var trailSkin: TrailSkin = TrailSkin.loadSaved()
    public var playerAura: PlayerAura = PlayerAura.loadSaved() {
        didSet {
            if playerAura != oldValue {
                updateAuraVisual()
            }
        }
    }
    public var playerTint: PlayerTint = PlayerTint.loadSaved() {
        didSet {
            if playerTint != oldValue {
                applyPlayerTint()
            }
        }
    }
    private let cosmeticAuraNode = SKShapeNode(circleOfRadius: 15)
    /// Fired when the salaryman sheds office gear. Argument is the new outfit stage (`1...4`).
    public var onOutfitShed: ((Int) -> Void)?
    public private(set) var outfitStage: Int = 0
    private var stageFrames: [[SKTexture]?]
    private var frames: [SKTexture] {
        let idx = min(max(outfitStage, 0), stageFrames.count - 1)
        if let cached = stageFrames[idx] {
            return cached
        }
        let built = buildStageFrames(stage: idx)
        stageFrames[idx] = built
        return built
    }

    private var prewarmToken: Int = 0

    private func buildStageFrames(stage: Int) -> [SKTexture] {
        let assets = AssetManifest.shared
        let style = ArtStyle.current
        let cityKey = assets.activeCity.rawValue
        let base = assets.playerFrames(stage: stage)
        base.forEach { $0.filteringMode = .nearest }
        return UnifiedRunnerStyleArt.frames(for: base, style: style, stageKey: "\(cityKey):s\(stage)")
    }

    /// Gently pre-warms remaining outfit stages (1...4) off the impact frame so hitting
    /// an obstacle and shedding a coat never triggers a synchronous CoreGraphics stall.
    private func scheduleStagePrewarm() {
        prewarmToken &+= 1
        let token = prewarmToken
        let style = ArtStyle.current
        guard style != .classic else { return }
        for stage in 1...4 {
            let delay = Double(stage) * 0.14
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.prewarmToken == token, self.stageFrames[stage] == nil else { return }
                self.stageFrames[stage] = self.buildStageFrames(stage: stage)
            }
        }
    }

    private var currentState: AnimState = .run(tier: 1)
    private var animTime: TimeInterval = 0
    private var shieldPulseTime: TimeInterval = 0
    private var abilityAuraTime: TimeInterval = 0
    private var dashSlashTime: TimeInterval = 0
    private var dashImpactFlashTimer: TimeInterval = 0
    private var squashTimer: TimeInterval = 0
    private var squashDuration: TimeInterval = 0
    private var squashStartX: CGFloat = 1.0
    private var squashStartY: CGFloat = 1.0
    private var currentFrameIndex: Int = 0
    private var afterimageTimer: TimeInterval = 0
    private var afterimageToggle: Bool = false
    private var afterimageStep: Int = 0
    private var slideSparkTimer: TimeInterval = 0
    private var slideSparkStep: Int = 0
    private var flightTrailTimer: TimeInterval = 0
    private var flightFlameTimer: TimeInterval = 0
    private var flightFlameIndex: Int = 0
    private var flipRemaining: TimeInterval = 0
    private var flipStartRotation: CGFloat = 0
    private var lastDoubleJumpCounter: Int = 0
    private var lastDashCounter: Int = 0
    private var lastFlightCounter: Int = 0
    private var wasOnFloor: Bool = true
    private var wasDead: Bool = false
    private var hasSynced: Bool = false

    // MARK: - Initialization

    public override init() {
        let assets = AssetManifest.shared
        let style = ArtStyle.current
        let cityKey = assets.activeCity.rawValue
        let base0 = assets.playerFrames(stage: 0)
        base0.forEach { $0.filteringMode = .nearest }
        let stage0 = UnifiedRunnerStyleArt.frames(for: base0, style: style, stageKey: "\(cityKey):s0")
        self.stageFrames = [stage0, nil, nil, nil, nil]
        let initialTexture = stage0.first
        self.sprite = SKSpriteNode(
            texture: initialTexture,
            color: .white,
            size: CGSize(width: 30, height: 30)
        )
        self.coatWingTexture = assets.texture(named: "flight-coat-wing")
        self.coatWingTexture.filteringMode = .nearest
        self.paperPlaneTexture = assets.texture(named: "flight-paper-plane")
        self.paperPlaneTexture.filteringMode = .nearest
        self.jetChairTexture = assets.texture(named: "flight-jet-chair")
        self.jetChairTexture.filteringMode = .nearest
        let slicedFlames = assets.sliceHorizontalSheet(named: "flight-flame", frameWidth: 16, frameHeight: 14)
        slicedFlames.forEach { $0.filteringMode = .nearest }
        self.flameFrames = slicedFlames
        self.flightOverlay = SKSpriteNode(texture: self.coatWingTexture, color: .white, size: CGSize(width: 36, height: 22))
        self.flightFlame = SKSpriteNode(texture: slicedFlames.first, color: .white, size: CGSize(width: 16, height: 14))

        // Segmented octagonal translucent barrier ring with dark contrast edge + corner glint ticks.
        let shieldRing = SKShapeNode(path: Self.octagonPath(radius: 17.0))
        shieldRing.name = "player.shieldRing"
        shieldRing.strokeColor = UIColor(red: 0.35, green: 0.94, blue: 1.0, alpha: 0.90)
        shieldRing.fillColor = UIColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 0.14)
        shieldRing.lineWidth = 1.8
        shieldRing.lineJoin = .round
        shieldRing.glowWidth = 1.5
        shieldRing.position = CGPoint(x: 0, y: 1)
        shieldRing.zPosition = 2
        shieldRing.isHidden = true

        let shieldBacking = SKShapeNode(path: Self.octagonPath(radius: 18.2))
        shieldBacking.strokeColor = UIColor(white: 0.04, alpha: 0.55)
        shieldBacking.fillColor = .clear
        shieldBacking.lineWidth = 1.2
        shieldBacking.zPosition = -0.1
        shieldRing.addChild(shieldBacking)

        let shieldSegments = SKShapeNode(path: Self.segmentedOctagonPath(radius: 14.5))
        shieldSegments.strokeColor = UIColor(white: 1.0, alpha: 0.55)
        shieldSegments.fillColor = .clear
        shieldSegments.lineWidth = 1.0
        shieldSegments.lineCap = .round
        shieldSegments.zPosition = 0.1
        shieldRing.addChild(shieldSegments)

        let shieldTicks = SKShapeNode(path: Self.shieldCornerTicksPath(radius: 17.5))
        shieldTicks.name = "player.shieldTicks"
        shieldTicks.strokeColor = .white
        shieldTicks.fillColor = .clear
        shieldTicks.lineWidth = 1.8
        shieldTicks.lineCap = .round
        shieldTicks.zPosition = 0.2
        shieldRing.addChild(shieldTicks)
        self.shieldRingNode = shieldRing
        self.shieldTicksNode = shieldTicks

        // Subtle ability-active aura ring behind the runner when a city power-up is active.
        let aura = SKShapeNode(path: Self.segmentedOctagonPath(radius: 15.5))
        aura.name = "player.abilityAura"
        aura.strokeColor = UIColor(red: 0.82, green: 0.52, blue: 1.0, alpha: 0.85)
        aura.fillColor = .clear
        aura.lineWidth = 1.6
        aura.lineCap = .round
        aura.glowWidth = 1.2
        aura.position = CGPoint(x: 0, y: 1)
        aura.zPosition = -0.3
        aura.isHidden = true
        self.abilityAuraNode = aura

        // Crisp forward dash crescent slash / aerodynamic attack cone ahead of the runner.
        let slashRoot = SKNode()
        slashRoot.name = "player.dashSlash"
        slashRoot.position = CGPoint(x: 5, y: 1)
        slashRoot.zPosition = 2.2
        slashRoot.isHidden = true

        let slashOuter = SKShapeNode(path: Self.dashCrescentPath())
        slashOuter.name = "player.dashSlashOuter"
        slashOuter.fillColor = UIColor(red: 0.25, green: 0.94, blue: 1.0, alpha: 0.68)
        slashOuter.strokeColor = UIColor(white: 0.06, alpha: 0.55)
        slashOuter.lineWidth = 1.1
        slashOuter.glowWidth = 1.6
        slashRoot.addChild(slashOuter)

        let slashCore = SKShapeNode(path: Self.dashCrescentCorePath())
        slashCore.name = "player.dashSlashCore"
        slashCore.strokeColor = .white
        slashCore.fillColor = .clear
        slashCore.lineWidth = 2.1
        slashCore.lineCap = .round
        slashCore.zPosition = 0.2
        slashRoot.addChild(slashCore)

        let slashWisps = SKShapeNode(path: Self.dashWindWispsPath())
        slashWisps.name = "player.dashSlashWisps"
        slashWisps.strokeColor = UIColor(white: 1.0, alpha: 0.78)
        slashWisps.fillColor = .clear
        slashWisps.lineWidth = 1.3
        slashWisps.lineCap = .round
        slashWisps.zPosition = 0.1
        slashRoot.addChild(slashWisps)

        self.dashSlashNode = slashRoot
        self.dashSlashOuter = slashOuter
        self.dashSlashCore = slashCore
        self.dashSlashWisps = slashWisps

        super.init()

        flightOverlay.isHidden = true
        flightOverlay.zPosition = -1
        addChild(flightOverlay)

        flightFlame.isHidden = true
        flightFlame.zPosition = -0.5
        addChild(flightFlame)

        addChild(abilityAuraNode)

        sprite.texture?.filteringMode = ArtStyle.current == .classic ? .nearest : .linear
        sprite.position = Self.standingSpriteOffset
        sprite.zPosition = 0
        // Grounded contact shadow sits right at the planted-foot baseline (hitbox bottom y = -9).
        styleContactShadow.name = "player.styleContactShadow"
        styleContactShadow.strokeColor = .clear
        styleContactShadow.position = CGPoint(x: 1.5, y: -9.0)
        styleContactShadow.zPosition = -0.8
        addChild(styleContactShadow)
        updateStyleContactShadowAppearance()
        // The crop stays open in normal play. A canal death closes it at the water line
        // so the body disappears under the surface instead of drawing on top of it.
        waterMask.color = .white
        waterMask.size = CGSize(width: 120, height: 240)
        waterCrop.maskNode = waterMask
        waterCrop.zPosition = 0
        waterCrop.addChild(sprite)
        addChild(waterCrop)

        addChild(shieldRingNode)
        addChild(abilityRig)
        addChild(dashSlashNode)

        // Dedicated freestyle swim arms & trailing wake overlay (shown only while swimming).
        swimRig.name = "player.swimRig"
        swimRig.zPosition = 0.8
        swimRig.isHidden = true

        func buildSwimArm(tint: UIColor) -> SKNode {
            let pivot = SKNode()
            let upper = SKSpriteNode(color: tint, size: CGSize(width: 10, height: 3))
            upper.anchorPoint = CGPoint(x: 0.1, y: 0.5)
            upper.position = .zero
            pivot.addChild(upper)
            let hand = SKSpriteNode(color: UIColor(red: 0.96, green: 0.82, blue: 0.70, alpha: 1), size: CGSize(width: 3, height: 3))
            hand.position = CGPoint(x: 10, y: 0)
            pivot.addChild(hand)
            return pivot
        }

        swimBackArm.position = CGPoint(x: 3, y: 2)
        swimBackArm.zPosition = -0.3
        swimBackArm.addChild(buildSwimArm(tint: UIColor(red: 0.16, green: 0.42, blue: 0.62, alpha: 0.9)))
        swimRig.addChild(swimBackArm)

        swimFrontArm.position = CGPoint(x: 4, y: 2)
        swimFrontArm.zPosition = 0.6
        swimFrontArm.addChild(buildSwimArm(tint: UIColor(red: 0.24, green: 0.58, blue: 0.80, alpha: 1)))
        swimRig.addChild(swimFrontArm)

        swimWakeStrip.position = CGPoint(x: -16, y: 1)
        swimWakeStrip.zPosition = -0.2
        swimRig.addChild(swimWakeStrip)
        addChild(swimRig)
    }

    @available(*, unavailable)
    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Reset

    /// Reloads the active player outfit stage and flight overlay textures lazily so city/style switches stay fast.
    public func reloadCityTextures() {
        let assets = AssetManifest.shared
        let activeIdx = min(max(outfitStage, 0), 4)
        var nextStages: [[SKTexture]?] = [nil, nil, nil, nil, nil]
        nextStages[activeIdx] = buildStageFrames(stage: activeIdx)
        stageFrames = nextStages
        coatWingTexture = assets.texture(named: "flight-coat-wing")
        coatWingTexture.filteringMode = .nearest
        paperPlaneTexture = assets.texture(named: "flight-paper-plane")
        paperPlaneTexture.filteringMode = .nearest
        jetChairTexture = assets.texture(named: "flight-jet-chair")
        jetChairTexture.filteringMode = .nearest
        let slicedFlames = assets.sliceHorizontalSheet(named: "flight-flame", frameWidth: 16, frameHeight: 14)
        slicedFlames.forEach { $0.filteringMode = .nearest }
        flameFrames = slicedFlames

        updateStyleContactShadowAppearance()
        applyFrame(index: currentFrameIndex, force: true)
        scheduleStagePrewarm()
        switch outfitStage {
        case 3:
            flightOverlay.texture = paperPlaneTexture
        case 4...:
            flightOverlay.texture = jetChairTexture
        default:
            flightOverlay.texture = coatWingTexture
        }
        if !flameFrames.isEmpty {
            let safeFlameIdx = flightFlameIndex % flameFrames.count
            flightFlame.texture = flameFrames[safeFlameIdx]
        }
    }

    /// Re-applies the active `ArtStyle` die-cut treatment and contact shadow without touching pose timing.
    public func reloadArtStyle() {
        reloadCityTextures()
    }

    private func updateStyleContactShadowAppearance() {
        switch ArtStyle.current {
        case .classic:
            styleContactShadow.isHidden = true
        case .diorama:
            styleContactShadow.isHidden = false
            styleContactShadow.fillColor = UIColor(red: 0.34, green: 0.21, blue: 0.12, alpha: 0.42)
        case .lightbox:
            styleContactShadow.isHidden = false
            styleContactShadow.fillColor = UIColor(red: 0.04, green: 0.08, blue: 0.16, alpha: 0.48)
        case .cardboard:
            styleContactShadow.isHidden = false
            styleContactShadow.fillColor = UIColor(red: 0.22, green: 0.15, blue: 0.09, alpha: 0.42)
        }
    }

    /// Clears transient pose/VFX counters when starting a new run.
    public func resetVisuals() {
        currentState = .run(tier: 1)
        animTime = 0
        shieldPulseTime = 0
        abilityAuraTime = 0
        dashSlashTime = 0
        dashImpactFlashTimer = 0
        squashTimer = 0
        squashDuration = 0
        squashStartX = 1.0
        squashStartY = 1.0
        currentFrameIndex = 0
        afterimageTimer = 0
        afterimageToggle = false
        afterimageStep = 0
        slideSparkTimer = 0
        slideSparkStep = 0
        flightTrailTimer = 0
        flightFlameTimer = 0
        flightFlameIndex = 0
        flipRemaining = 0
        flipStartRotation = 0
        lastDoubleJumpCounter = 0
        lastDashCounter = 0
        lastFlightCounter = 0
        wasOnFloor = true
        wasDead = false
        hasSynced = false
        outfitStage = 0

        flightOverlay.isHidden = true
        flightOverlay.zRotation = 0
        flightOverlay.xScale = 1.0
        flightOverlay.yScale = 1.0
        flightOverlay.alpha = 1.0
        flightFlame.isHidden = true
        flightFlame.alpha = 1.0
        shieldRingNode.isHidden = true
        shieldRingNode.setScale(1.0)
        shieldRingNode.alpha = 1.0
        shieldTicksNode.zRotation = 0
        abilityAuraNode.isHidden = true
        abilityAuraNode.setScale(1.0)
        abilityAuraNode.alpha = 1.0
        abilityAuraNode.zRotation = 0
        abilityRig.reset()
        dashSlashNode.isHidden = true
        dashSlashNode.setScale(1.0)
        dashSlashNode.alpha = 1.0
        dashSlashNode.position = CGPoint(x: 5, y: 1)
        swimRig.isHidden = true
        swimFrontArm.zRotation = 0
        swimBackArm.zRotation = .pi

        sprite.xScale = 1.0
        sprite.yScale = 1.0
        sprite.zRotation = 0
        sprite.alpha = 1.0
        applyPlayerTint()
        updateAuraVisual()
        sprite.position = Self.standingSpriteOffset
        waterMask.size = CGSize(width: 120, height: 240)
        waterMask.position = .zero
        applyFrame(index: 0, force: true)
    }

    // MARK: - Scenario Death Choreography

    private func applyDeathPose(controller: PlayerController, dt: TimeInterval) {
        let cause = controller.deathVisualCause ?? controller.deathReason.map(DeathVisualCause.from) ?? .fall
        let t = controller.deathElapsed
        let fdt = CGFloat(dt)
        sprite.xScale = 1.0
        sprite.yScale = 1.0
        sprite.position = Self.standingSpriteOffset
        sprite.alpha = 0.96

        switch cause {
        case .wall:
            if t < 0.09 {
                // Brief impact flatten against the concrete wall.
                sprite.xScale = 0.72
                sprite.yScale = 1.24
                sprite.color = .white
                sprite.colorBlendFactor = 0.75
                sprite.zRotation = 0.14
            } else {
                applyPlayerTint()
                sprite.zRotation += fdt * -8.0
            }
        case .fall:
            applyPlayerTint()
            sprite.zRotation += fdt * -9.5
            sprite.alpha = max(0.35, 1.0 - CGFloat(t) * 0.9)
        case .bomb:
            if t < 0.10 {
                sprite.xScale = 1.22
                sprite.yScale = 0.84
                sprite.color = UIColor(red: 1.0, green: 0.76, blue: 0.25, alpha: 1)
                sprite.colorBlendFactor = 0.90
            } else {
                sprite.color = UIColor(red: 0.16, green: 0.14, blue: 0.14, alpha: 1)
                sprite.colorBlendFactor = 0.62
            }
            sprite.zRotation += fdt * 11.0
        case .water:
            let sinkBob = sin(CGFloat(t) * 5.2) * 1.4
            let targetAngle: CGFloat = min(-0.85, -0.85 - CGFloat(t) * 0.42)
            sprite.zRotation = max(-1.22, targetAngle)
            sprite.position = CGPoint(x: Self.standingSpriteOffset.x, y: Self.standingSpriteOffset.y + sinkBob)
            sprite.color = UIColor(red: 0.35, green: 0.62, blue: 0.78, alpha: 1)
            sprite.colorBlendFactor = 0.45
            sprite.alpha = 1.0
        case .bossProjectile:
            if t < 0.09 {
                sprite.color = .white
                sprite.colorBlendFactor = 0.82
                sprite.xScale = 0.86
                sprite.yScale = 1.14
            } else {
                applyPlayerTint()
            }
            sprite.zRotation += fdt * 7.6
        case .cityCast:
            if t < 0.09 {
                sprite.color = UIColor(red: 1.0, green: 0.92, blue: 0.68, alpha: 1)
                sprite.colorBlendFactor = 0.75
                sprite.xScale = 1.16
                sprite.yScale = 0.86
            } else {
                applyPlayerTint()
            }
            sprite.zRotation += fdt * 8.2
        case .bossCatch:
            // Grabbed, hoisted sideways overhead, and flailing helplessly while the boss laughs!
            if controller.bossCatchAnchor != nil {
                if t < 0.18 {
                    sprite.color = .white
                    sprite.colorBlendFactor = 0.72
                    sprite.xScale = 1.16
                    sprite.yScale = 0.84
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: 0.35, t: min(1.0, fdt * 14.0))
                } else if t < 0.46 {
                    applyPlayerTint()
                    let raw = CGFloat((t - 0.18) / 0.28)
                    let targetAngle: CGFloat = 0.35 + (1.56 - 0.35) * raw
                    sprite.zRotation = targetAngle
                    sprite.xScale = 0.94
                    sprite.yScale = 1.06
                } else {
                    sprite.color = UIColor(red: 0.78, green: 0.82, blue: 0.92, alpha: 1)
                    sprite.colorBlendFactor = 0.22
                    let wiggle: CGFloat = MotionEffectsPolicy.prefersReducedMotion ? 0 : sin(CGFloat(t - 0.46) * 20.0) * 0.16
                    sprite.zRotation = 1.56 + wiggle
                    sprite.xScale = 0.96
                    sprite.yScale = 1.04
                }
                sprite.position = Self.standingSpriteOffset
                sprite.alpha = 1.0
            } else {
                // Fallback when no boss anchor is supplied (e.g. standalone tests).
                if t < 0.10 {
                    sprite.color = .white
                    sprite.colorBlendFactor = 0.70
                    sprite.xScale = 1.10
                    sprite.yScale = 0.92
                } else {
                    sprite.color = UIColor(red: 0.42, green: 0.44, blue: 0.50, alpha: 1)
                    sprite.colorBlendFactor = 0.38
                    sprite.xScale = 1.06
                    sprite.yScale = 0.86
                }
                let shake: CGFloat = (t < 0.25 && !MotionEffectsPolicy.prefersReducedMotion) ? sin(CGFloat(t) * 65.0) * 1.4 : 0
                sprite.position = CGPoint(x: Self.standingSpriteOffset.x + shake, y: Self.standingSpriteOffset.y - CGFloat(min(4.0, t * 8.0)))
                sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: 0.28, t: min(1.0, fdt * 10.0))
            }
        case .subwayExpress:
            if t < 0.11 {
                sprite.color = UIColor(red: 1.0, green: 0.95, blue: 0.60, alpha: 1)
                sprite.colorBlendFactor = 0.92
                sprite.xScale = 0.70
                sprite.yScale = 1.32
            } else {
                applyPlayerTint()
            }
            sprite.zRotation += fdt * -12.5
        case .thirdRail:
            if t < 0.34 {
                // High-voltage strobe X-ray flicker + violent micro-jitter on the rail.
                let phase = Int(t * 25.0) % 3
                if phase == 0 {
                    sprite.color = UIColor(red: 0.62, green: 0.98, blue: 1.0, alpha: 1)
                    sprite.colorBlendFactor = 0.95
                } else if phase == 1 {
                    sprite.color = .white
                    sprite.colorBlendFactor = 0.92
                } else {
                    sprite.color = UIColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 1)
                    sprite.colorBlendFactor = 0.88
                }
                let jitterX: CGFloat = MotionEffectsPolicy.prefersReducedMotion ? 0 : sin(CGFloat(t) * 90.0) * 2.4
                let jitterY: CGFloat = MotionEffectsPolicy.prefersReducedMotion ? 0 : cos(CGFloat(t) * 110.0) * 1.8
                sprite.position = CGPoint(x: Self.standingSpriteOffset.x + jitterX, y: Self.standingSpriteOffset.y + jitterY)
                sprite.xScale = phase == 1 ? 1.12 : 0.94
                sprite.yScale = phase == 1 ? 0.92 : 1.08
                sprite.zRotation = phase == 0 ? 0.10 : -0.10
            } else {
                // Charred collapse.
                sprite.color = UIColor(red: 0.14, green: 0.14, blue: 0.16, alpha: 1)
                sprite.colorBlendFactor = 0.68
                sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: -1.45, t: min(1.0, fdt * 9.0))
            }
        }
    }

    private func spawnDeathBurst(cause: DeathVisualCause, at origin: CGPoint, in parent: SKNode) {
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        switch cause {
        case .wall:
            spawnDustPuff(at: origin, count: MotionEffectsPolicy.scaledParticleCount(12), in: parent, color: UIColor(white: 0.90, alpha: 0.92))
            if !reduced {
                for i in 0..<6 {
                    let chip = SKSpriteNode(color: i.isMultiple(of: 2) ? UIColor(white: 0.36, alpha: 1) : UIColor(white: 0.72, alpha: 1), size: CGSize(width: 4, height: 4))
                    chip.position = CGPoint(x: origin.x + 6, y: origin.y + CGFloat.random(in: -6...10))
                    chip.zPosition = zPosition + 1.5
                    if MotionEffectsPolicy.attachTransient(chip, to: parent) {
                        let out = SKAction.moveBy(x: -CGFloat.random(in: 24...56), y: CGFloat.random(in: 18...44), duration: 0.24)
                        out.timingMode = .easeOut
                        let drop = SKAction.moveBy(x: -18, y: -58, duration: 0.30)
                        drop.timingMode = .easeIn
                        chip.run(.sequence([.group([.sequence([out, drop]), .rotate(byAngle: 4.5, duration: 0.54)]), .fadeOut(withDuration: 0.12), .removeFromParent()]))
                    }
                }
            }
        case .fall:
            if !reduced {
                for _ in 0..<5 {
                    let line = SKShapeNode(rect: CGRect(x: -1, y: -12, width: 2, height: 24), cornerRadius: 1)
                    line.fillColor = UIColor(white: 1.0, alpha: 0.65)
                    line.strokeColor = .clear
                    line.position = CGPoint(x: origin.x + CGFloat.random(in: -14...14), y: origin.y + 12)
                    line.zPosition = zPosition - 0.5
                    if MotionEffectsPolicy.attachTransient(line, to: parent) {
                        line.run(.sequence([.group([.moveBy(x: 0, y: 54, duration: 0.32), .fadeOut(withDuration: 0.32)]), .removeFromParent()]))
                    }
                }
            }
        case .bomb:
            spawnJumpRing(at: origin, in: parent, color: UIColor(red: 1.0, green: 0.65, blue: 0.16, alpha: 1))
            spawnDustPuff(at: origin, count: MotionEffectsPolicy.scaledParticleCount(16), in: parent, color: UIColor(red: 0.22, green: 0.20, blue: 0.20, alpha: 0.95))
            if !reduced {
                for i in 0..<8 {
                    let angle = CGFloat(i) * (.pi / 4.0)
                    let ember = SKSpriteNode(color: i.isMultiple(of: 2) ? UIColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1) : UIColor(red: 1.0, green: 0.38, blue: 0.12, alpha: 1), size: CGSize(width: 6, height: 3))
                    ember.position = origin
                    ember.zRotation = angle
                    ember.zPosition = zPosition + 1.6
                    if MotionEffectsPolicy.attachTransient(ember, to: parent) {
                        ember.run(.sequence([.group([.moveBy(x: cos(angle) * 58, y: sin(angle) * 58, duration: 0.34), .fadeOut(withDuration: 0.34)]), .removeFromParent()]))
                    }
                }
            }
        case .water:
            if !reduced {
                for i in 0..<7 {
                    let b = SKShapeNode(circleOfRadius: CGFloat.random(in: 2.0...3.8))
                    b.strokeColor = .white
                    b.fillColor = UIColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 0.40)
                    b.lineWidth = 1.0
                    b.position = CGPoint(x: origin.x + CGFloat.random(in: -12...12), y: origin.y - 6)
                    b.zPosition = zPosition + 1.2
                    if MotionEffectsPolicy.attachTransient(b, to: parent) {
                        let delay = SKAction.wait(forDuration: Double(i) * 0.06)
                        b.run(.sequence([delay, .group([.moveBy(x: CGFloat.random(in: -6...6), y: 28, duration: 0.48), .fadeOut(withDuration: 0.48)]), .removeFromParent()]))
                    }
                }
            }
        case .bossProjectile:
            spawnJumpRing(at: origin, in: parent, color: .white)
            if !reduced {
                // Scattering white office paper sheets on hit!
                for _ in 0..<6 {
                    let sheet = SKSpriteNode(color: UIColor(white: 0.98, alpha: 0.95), size: CGSize(width: 7, height: 5))
                    sheet.position = origin
                    sheet.zPosition = zPosition + 1.5
                    if MotionEffectsPolicy.attachTransient(sheet, to: parent) {
                        let move = SKAction.moveBy(x: CGFloat.random(in: -48...22), y: CGFloat.random(in: 18...52), duration: 0.48)
                        move.timingMode = .easeOut
                        sheet.run(.sequence([.group([move, .rotate(byAngle: CGFloat.random(in: -5...5), duration: 0.48), .fadeOut(withDuration: 0.48)]), .removeFromParent()]))
                    }
                }
            }
        case .cityCast:
            spawnJumpRing(at: origin, in: parent, color: UIColor(red: 1.0, green: 0.88, blue: 0.45, alpha: 1))
            spawnDustPuff(at: origin, count: MotionEffectsPolicy.scaledParticleCount(12), in: parent, color: UIColor(white: 0.94, alpha: 0.90))
        case .bossCatch:
            if !reduced {
                let mark = SKShapeNode(rect: CGRect(x: -2, y: -6, width: 4, height: 12), cornerRadius: 2)
                mark.fillColor = UIColor(red: 1.0, green: 0.28, blue: 0.22, alpha: 1)
                mark.strokeColor = .white
                mark.lineWidth = 1.0
                mark.position = CGPoint(x: origin.x + 2, y: origin.y + 24)
                mark.zPosition = zPosition + 2.0
                if MotionEffectsPolicy.attachTransient(mark, to: parent) {
                    mark.run(.sequence([.group([.moveBy(x: 0, y: 14, duration: 0.36), .scale(to: 1.35, duration: 0.16), .fadeOut(withDuration: 0.36)]), .removeFromParent()]))
                }
            }
        case .subwayExpress:
            spawnJumpRing(at: origin, in: parent, color: UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1))
            if !reduced {
                for _ in 0..<12 {
                    let spark = SKSpriteNode(color: Bool.random() ? .white : UIColor(red: 1.0, green: 0.72, blue: 0.14, alpha: 1), size: CGSize(width: 9, height: 2.5))
                    spark.position = origin
                    let angle = CGFloat.random(in: (.pi * 0.62)...(.pi * 1.18))
                    spark.zRotation = angle
                    spark.zPosition = zPosition + 1.8
                    if MotionEffectsPolicy.attachTransient(spark, to: parent) {
                        spark.run(.sequence([.group([.moveBy(x: cos(angle) * CGFloat.random(in: 45...95), y: sin(angle) * CGFloat.random(in: 35...75), duration: 0.36), .fadeOut(withDuration: 0.36)]), .removeFromParent()]))
                    }
                }
            }
        case .thirdRail:
            spawnJumpRing(at: origin, in: parent, color: UIColor(red: 0.45, green: 0.96, blue: 1.0, alpha: 1))
            spawnDustPuff(at: origin, count: MotionEffectsPolicy.scaledParticleCount(10), in: parent, color: UIColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 0.88))
            if !reduced {
                for i in 0..<10 {
                    let arc = SKSpriteNode(color: i.isMultiple(of: 2) ? .white : UIColor(red: 0.42, green: 0.96, blue: 1.0, alpha: 1), size: CGSize(width: 11, height: 2.2))
                    let angle = CGFloat(i) * (.pi / 5.0)
                    arc.position = origin
                    arc.zRotation = angle + 0.35
                    arc.zPosition = zPosition + 1.9
                    if MotionEffectsPolicy.attachTransient(arc, to: parent) {
                        let blink = SKAction.sequence([.fadeAlpha(to: 0.1, duration: 0.05), .fadeAlpha(to: 1.0, duration: 0.05)])
                        arc.run(.sequence([.group([.moveBy(x: cos(angle) * 34, y: sin(angle) * 34, duration: 0.32), .repeat(blink, count: 3)]), .fadeOut(withDuration: 0.08), .removeFromParent()]))
                    }
                }
            }
        }
    }

    /// Hides whatever part of the runner has gone under the canal or translucent swim water.
    private func updateWaterClip(_ controller: PlayerController) {
        if controller.deathReason == .water, let surface = controller.waterSurfaceY {
            let line = surface - controller.position.y
            let height: CGFloat = 240
            waterMask.size = CGSize(width: 120, height: height)
            waterMask.position = CGPoint(x: 0, y: line + height / 2)
            return
        }
        if controller.isSwimming {
            // Swim water is bright and translucent: keep the full runner visible (tinted cyan with bubbles)
            // so diving deep underwater stays clearly readable instead of clipping the runner away.
            waterMask.size = CGSize(width: 120, height: 240)
            waterMask.position = .zero
            return
        }
        waterMask.size = CGSize(width: 120, height: 240)
        waterMask.position = .zero
    }

    /// Switches the salaryman's progressive outfit stage (`0`..`4`).
    /// When `animated` is true and advancing forward, spawns tumbling lost items.
    public func setOutfitStage(_ stage: Int, animated: Bool) {
        let clamped = max(0, min(stageFrames.count - 1, stage))
        guard clamped != outfitStage else { return }
        let previous = outfitStage
        outfitStage = clamped
        applyFrame(index: currentFrameIndex, force: true)
        if animated && clamped > previous {
            for step in (previous + 1)...clamped {
                onOutfitShed?(step)
                if let parent {
                    spawnShedItem(forStage: step, in: parent)
                }
            }
        }
    }

    // MARK: - Per-Frame Sync

    /// Synchronizes transform, sprite animation, outfit shedding, tints, and VFX with `controller`.
    public func sync(
        with controller: PlayerController,
        theme: ThemePalette,
        dt: TimeInterval,
        distanceMeters: Int = 0,
        forcedOutfitStage: Int? = nil
    ) {
        let safeDt = max(0, dt)
        position = controller.position
        updateWaterClip(controller)
        // Dynamic contact shadow tracks ground contact accurately: crisp on roof, softer when airborne.
        if !styleContactShadow.isHidden {
            let grounded = controller.isOnFloor && !controller.isDead && !controller.isFlying
            let targetAlpha: CGFloat = grounded ? 1.0 : (controller.isFlying ? 0.0 : 0.28)
            let targetScale: CGFloat = grounded ? (controller.isSliding ? 1.18 : 1.0) : 0.58
            styleContactShadow.alpha += (targetAlpha - styleContactShadow.alpha) * min(1, CGFloat(safeDt) * 18)
            styleContactShadow.xScale += (targetScale - styleContactShadow.xScale) * min(1, CGFloat(safeDt) * 18)
            styleContactShadow.yScale = grounded ? 1.0 : 0.72
        }
        // Ability size. The sprite grows from the feet so a giant runner still stands on the roof.
        let abilityScale = controller.isDead ? 1 : controller.abilityVisualScale
        if abs(xScale - abilityScale) > 0.001 {
            setScale(abilityScale)
        }
        if abilityScale != 1, !controller.isDead {
            position.y += (abilityScale - 1) * (controller.size.height * 0.5 + Self.standingSpriteOffset.y)
        }

        if let forced = forcedOutfitStage {
            setOutfitStage(forced, animated: false)
        } else if controller.outfitStage != outfitStage {
            setOutfitStage(controller.outfitStage, animated: controller.outfitStage > outfitStage && !controller.isDead)
        }

        if !hasSynced {
            hasSynced = true
            lastDoubleJumpCounter = controller.doubleJumpCounter
            lastDashCounter = controller.dashCounter
            lastFlightCounter = controller.flightCounter
            wasOnFloor = controller.isOnFloor
        }

        // Detect double-jump trigger: snappy single forward tuck flip (never reverses direction!)
        // with dual shockwave rings, crisp kick streaks, and puff.
        if controller.doubleJumpCounter != lastDoubleJumpCounter {
            lastDoubleJumpCounter = controller.doubleJumpCounter
            flipStartRotation = Self.normalizedAngle(sprite.zRotation)
            flipRemaining = Self.flipDuration
            if controller.activeAbility == .tripleJump {
                abilityRig.triggerTripleJumpFlap()
            }
            triggerSquash(xScale: 0.84, yScale: 1.18, duration: Self.jumpStretchDuration)
            if let parent {
                let feetPoint = CGPoint(x: position.x, y: position.y - controller.size.height * 0.5)
                spawnJumpRing(at: feetPoint, in: parent, color: .white.withAlphaComponent(0.92))
                spawnDoubleJumpWindRing(at: feetPoint, in: parent, color: theme.accent)
                spawnDustPuff(at: feetPoint, count: 8, in: parent, color: theme.accent.withAlphaComponent(0.92))
                if MotionEffectsPolicy.allowsSpeedLines {
                    for dx: CGFloat in [-8, 0, 8] {
                        let streak = SKSpriteNode(
                            color: UIColor.white.withAlphaComponent(0.85),
                            size: CGSize(width: 1.5, height: 9)
                        )
                        streak.position = CGPoint(x: feetPoint.x + dx, y: feetPoint.y + 1)
                        streak.zRotation = dx * -0.04
                        streak.zPosition = GameConfig.playerZ - 1
                        parent.addChild(streak)
                        streak.run(.sequence([
                            .group([
                                .moveBy(x: dx * 0.4, y: -12, duration: 0.16),
                                .fadeOut(withDuration: 0.16)
                            ]),
                            .removeFromParent()
                        ]))
                    }
                }
            }
        }

        // Detect dash start burst VFX + attack slash pop (distinct aqua torpedo burst when swimming).
        if controller.dashCounter != lastDashCounter {
            lastDashCounter = controller.dashCounter
            afterimageTimer = Self.afterimageInterval
            dashSlashTime = 0
            if let parent {
                if controller.isSwimming {
                    let aqua = UIColor(red: 0.25, green: 0.94, blue: 1.0, alpha: 1.0)
                    let foam = UIColor(red: 0.88, green: 0.99, blue: 1.0, alpha: 1.0)
                    spawnJumpRing(at: position, in: parent, color: foam)
                    spawnDashSlashWave(at: CGPoint(x: position.x + 12, y: position.y), in: parent, color: aqua)
                    spawnDustPuff(at: CGPoint(x: position.x - 10, y: position.y), count: 10, in: parent, color: foam)
                } else {
                    let dashTint = dashSlashTint(theme: theme)
                    spawnJumpRing(at: position, in: parent, color: theme.secondaryAccent)
                    spawnDashSlashWave(at: CGPoint(x: position.x + 10, y: position.y + 1), in: parent, color: dashTint)
                    spawnDustPuff(at: position, count: 8, in: parent, color: theme.accent)
                }
            }
        }

        // Detect flight start double-ring golden launch burst VFX.
        if controller.flightCounter != lastFlightCounter {
            lastFlightCounter = controller.flightCounter
            flightTrailTimer = 0
            flightFlameTimer = 0
            if let parent {
                let gold = UIColor(red: 1.0, green: 0.85, blue: 0.28, alpha: 1.0)
                let white = UIColor(red: 1.0, green: 0.98, blue: 0.88, alpha: 1.0)
                spawnJumpRing(at: position, in: parent, color: gold)
                spawnJumpRing(at: CGPoint(x: position.x - 4, y: position.y - 3), in: parent, color: white)
                spawnDustPuff(at: position, count: 14, in: parent, color: gold)
            }
        }

        // Cancel flip when grounded, dashing, or flying.
        if controller.isOnFloor || controller.isDashing || controller.isFlying {
            if flipRemaining > 0 {
                flipRemaining = 0
                sprite.zRotation = 0
            }
        }

        // Landing squash + subtle landing dust when touching down.
        if controller.isOnFloor && !wasOnFloor {
            if !controller.isDead && !controller.isFlying && !controller.isDashing && !controller.isSliding {
                triggerSquash(xScale: 1.22, yScale: 0.80, duration: Self.landSquashDuration)
            }
            if let parent {
                let feetPoint = CGPoint(x: position.x, y: position.y - controller.size.height * 0.5)
                spawnDustPuff(
                    at: feetPoint,
                    count: controller.isStumbling ? 8 : 5,
                    in: parent,
                    color: UIColor(white: 0.92, alpha: 0.85)
                )
            }
        } else if !controller.isOnFloor && wasOnFloor && controller.velocity.y > 60 {
            // Crisp vertical takeoff stretch + faint upward air streak on a regular jump.
            if !controller.isDead && !controller.isFlying && !controller.isDashing {
                triggerSquash(xScale: 0.84, yScale: 1.22, duration: Self.jumpStretchDuration)
                if let parent, MotionEffectsPolicy.allowsSpeedLines {
                    let feetPoint = CGPoint(x: position.x, y: position.y - controller.size.height * 0.5)
                    spawnDustPuff(at: feetPoint, count: 4, in: parent, color: UIColor(white: 0.95, alpha: 0.72))
                }
            }
        }
        wasOnFloor = controller.isOnFloor

        // Advance squash-and-stretch recovery and impact flash timers.
        var squashX: CGFloat = 1.0
        var squashY: CGFloat = 1.0
        if squashTimer > 0 && squashDuration > 0 && !MotionEffectsPolicy.prefersReducedMotion {
            let progress = CGFloat(1.0 - (squashTimer / squashDuration))
            let eased = 1.0 - (1.0 - progress) * (1.0 - progress)
            squashX = squashStartX + (1.0 - squashStartX) * eased
            squashY = squashStartY + (1.0 - squashStartY) * eased
            squashTimer = max(0, squashTimer - safeDt)
        } else {
            squashTimer = 0
        }
        if dashImpactFlashTimer > 0 {
            dashImpactFlashTimer = max(0, dashImpactFlashTimer - safeDt)
        }

        // Trigger a one-shot scenario-specific death VFX burst on the frame the runner dies.
        if controller.isDead && !wasDead, let parent {
            let cause = controller.deathVisualCause ?? controller.deathReason.map(DeathVisualCause.from) ?? .fall
            spawnDeathBurst(cause: cause, at: controller.position, in: parent)
        }
        wasDead = controller.isDead

        // Determine target animation state.
        let targetState = resolvedState(for: controller)
        if targetState != currentState {
            currentState = targetState
            animTime = 0
        } else {
            animTime += safeDt
        }

        // Advance frame animation.
        let frameIndex = frameIndexFor(state: currentState, elapsed: animTime)
        applyFrame(index: frameIndex)

        // Apply pose, scale, rotation, tint, and stage-specific flight overlays.
        let invulnFlicker: CGFloat = (!controller.isDead && !controller.isFlying && controller.shedInvulnTimer > 0)
            ? MotionEffectsPolicy.blinkAlpha(timer: controller.shedInvulnTimer, frequency: 44.0, dimmed: 0.55)
            : 1.0

        if controller.isFlying {
            swimRig.isHidden = true
            dashSlashNode.isHidden = true
            dashSlashTime = 0
            updateFlightVisuals(controller: controller, dt: safeDt, theme: theme, parent: parent)
        } else {
            flightOverlay.isHidden = true
            flightFlame.isHidden = true
            flightTrailTimer = 0
            swimRig.isHidden = !controller.isSwimming || controller.isDead
            if controller.isDashing {
                let dashTint = dashSlashTint(theme: theme)
                let impactFlash = dashImpactFlashTimer > 0
                sprite.position = CGPoint(x: Self.standingSpriteOffset.x + 1.5, y: Self.standingSpriteOffset.y - 1.2)
                sprite.xScale = 1.24
                sprite.yScale = 0.88
                sprite.zRotation = -0.14
                sprite.color = impactFlash ? .white : dashTint
                sprite.colorBlendFactor = impactFlash ? 0.88 : 0.72
                sprite.alpha = 1.0

                updateDashSlashNode(dt: safeDt, tint: dashTint, impactFlash: impactFlash)
            } else if controller.isSliding {
                dashSlashNode.isHidden = true
                dashSlashTime = 0
                sprite.position = Self.slidingSpriteOffset
                sprite.xScale = Self.slideScaleX
                sprite.yScale = Self.slideScaleY
                sprite.zRotation = Self.slideRotation
                sprite.color = theme.accent
                sprite.colorBlendFactor = 0.14
                sprite.alpha = invulnFlicker
            } else {
                dashSlashNode.isHidden = true
                dashSlashTime = 0
                // Anchor feet cleanly at the roof edge when squash-and-stretch scales the 30x30 sprite.
                sprite.position = CGPoint(
                    x: Self.standingSpriteOffset.x,
                    y: Self.standingSpriteOffset.y + (squashY - 1.0) * 15.0
                )
                sprite.xScale = squashX
                sprite.yScale = squashY
                applyPlayerTint()
                sprite.alpha = controller.isDead ? 0.85 : invulnFlicker

                if flipRemaining > 0 {
                    flipRemaining = max(0, flipRemaining - safeDt)
                    if MotionEffectsPolicy.allowsFullBodySpin {
                        if flipRemaining <= 0 {
                            // Snap cleanly to upright 0 — NEVER let a -2π angle lerp backwards!
                            sprite.zRotation = 0
                        } else {
                            let progress = CGFloat(1.0 - (flipRemaining / Self.flipDuration))
                            let inv = 1.0 - progress
                            let eased = 1.0 - inv * inv * inv
                            sprite.zRotation = flipStartRotation - eased * .pi * 2.0
                            let tuck = sin(progress * .pi)
                            sprite.xScale = squashX * (1.0 - tuck * 0.10)
                            sprite.yScale = squashY * (1.0 + tuck * 0.04)
                        }
                    } else {
                        // Keep a short tuck so the double-jump still reads without a 360 spin.
                        sprite.zRotation = 0
                        sprite.xScale = 0.90
                        sprite.yScale = 1.08
                        sprite.position = Self.standingSpriteOffset
                    }
                } else if controller.isFastFalling {
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: -0.22, t: min(1, CGFloat(safeDt) * 16))
                    sprite.xScale = 0.90
                    sprite.yScale = 1.12
                    sprite.position = Self.standingSpriteOffset
                } else if controller.isDead {
                    applyDeathPose(controller: controller, dt: safeDt)
                } else if controller.isSwimming {
                    // Dedicated horizontal freestyle swimming pose + explosive aqua-jet torpedo VFX on hydro dash.
                    let hydro = controller.isHydroDashing
                    sprite.color = hydro
                        ? UIColor(red: 0.65, green: 0.98, blue: 1.0, alpha: 1)
                        : UIColor(red: 0.25, green: 0.88, blue: 0.98, alpha: 1)
                    sprite.colorBlendFactor = hydro ? 0.56 : (controller.isDiving ? 0.42 : 0.22)
                    let bob = (controller.isDiving || hydro) ? CGFloat(0) : sin(CGFloat(animTime) * 9.5) * 1.8
                    sprite.position = CGPoint(x: Self.standingSpriteOffset.x + (hydro ? 2.5 : 1), y: (controller.isDiving ? 2.5 : 4.0) + bob)
                    sprite.xScale = hydro ? 1.08 : 0.92
                    sprite.yScale = hydro ? 0.88 : 1.08
                    let targetAngle: CGFloat = controller.isDiving ? -1.48 : (hydro ? -1.42 : -1.22)
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: targetAngle, t: min(1, CGFloat(safeDt) * 16))

                    let baseStrokeRate = max(7.5, min(16.0, controller.velocity.x * 0.042))
                    let strokePhase = CGFloat(animTime) * (hydro ? baseStrokeRate * 1.9 : baseStrokeRate)
                    swimRig.position = CGPoint(x: 0, y: bob)
                    // Rotate forward (clockwise) freestyle arms 180° out of phase.
                    swimFrontArm.zRotation = -strokePhase
                    swimBackArm.zRotation = -(strokePhase + .pi)
                    let wakePulse = (hydro ? 1.85 : 0.75) + 0.35 * sin(CGFloat(animTime) * (hydro ? 28.0 : 16.0))
                    swimWakeStrip.isHidden = controller.isDiving && !hydro
                    swimWakeStrip.xScale = wakePulse
                    swimWakeStrip.alpha = hydro ? 0.95 : (0.68 + 0.22 * sin(CGFloat(animTime) * 14.0))

                    if hydro {
                        // Crisp aqua bow-wave crescent ahead of the swimmer during right-swipe hydro dash.
                        updateDashSlashNode(dt: safeDt, tint: UIColor(red: 0.24, green: 0.94, blue: 1.0, alpha: 1), impactFlash: true)
                        dashSlashNode.position = CGPoint(x: 11, y: bob + 1)
                        dashSlashNode.setScale(0.92)
                    } else {
                        dashSlashNode.isHidden = true
                    }

                    if let parent, !MotionEffectsPolicy.prefersReducedMotion, (hydro || Int(animTime * 30) % 3 == 0) {
                        let bubbleCount = hydro ? 2 : 1
                        for _ in 0..<bubbleCount {
                            let bubble = SKShapeNode(circleOfRadius: hydro ? 2.1 : (controller.isDiving ? 1.9 : 1.5))
                            bubble.strokeColor = UIColor(white: 1.0, alpha: 0.95)
                            bubble.fillColor = hydro
                                ? UIColor(red: 0.80, green: 0.99, blue: 1.0, alpha: 0.72)
                                : UIColor(red: 0.72, green: 0.97, blue: 1.0, alpha: 0.56)
                            bubble.lineWidth = 0.7
                            bubble.position = CGPoint(
                                x: controller.position.x - CGFloat.random(in: 10...(hydro ? 24 : 18)),
                                y: controller.position.y + CGFloat.random(in: -4...4)
                            )
                            bubble.zPosition = GameConfig.playerZ + 1.5
                            parent.addChild(bubble)
                            bubble.run(.sequence([
                                .group([
                                    .moveBy(x: hydro ? -28 : -16, y: controller.isDiving ? 14 : (hydro ? CGFloat.random(in: -3...5) : 5), duration: hydro ? 0.26 : 0.36),
                                    .fadeOut(withDuration: hydro ? 0.26 : 0.36)
                                ]),
                                .removeFromParent()
                            ]))
                        }
                        if hydro {
                            let jet = SKSpriteNode(
                                color: UIColor(red: 0.86, green: 0.99, blue: 1.0, alpha: 0.85),
                                size: CGSize(width: 14, height: 2)
                            )
                            jet.position = CGPoint(
                                x: controller.position.x - 16,
                                y: controller.position.y + CGFloat.random(in: -5...5)
                            )
                            jet.zPosition = GameConfig.playerZ + 1.2
                            parent.addChild(jet)
                            jet.run(.sequence([
                                .group([.moveBy(x: -24, y: 0, duration: 0.18), .fadeOut(withDuration: 0.18)]),
                                .removeFromParent()
                            ]))
                        }
                    }
                } else if controller.isOnSlope {
                    applyPlayerTint()
                    let clampedSlope = max(-0.55, min(0.55, controller.currentSlopeAngle))
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: clampedSlope, t: min(1, CGFloat(safeDt) * 14))
                } else if !controller.isOnFloor {
                    // Clean athletic pitch arc on regular jumps: slight lean rising, level at apex, prep tilt falling.
                    applyPlayerTint()
                    let normVy = max(-1.0, min(1.0, controller.velocity.y / max(1, GameConfig.maxJumpSpeed)))
                    let pitch: CGFloat = normVy > 0 ? -0.14 * normVy : 0.08 * (-normVy)
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: pitch, t: min(1, CGFloat(safeDt) * 12))
                } else {
                    applyPlayerTint()
                    sprite.zRotation = Self.lerpAngle(from: sprite.zRotation, to: 0, t: min(1, CGFloat(safeDt) * 16))
                }
            }
        }

        // Spawn Surge Dash afterimages + trailing speed streaks in parent space.
        if controller.isDashing, let parent {
            afterimageTimer += safeDt
            let afterimageInterval = MotionEffectsPolicy.spawnInterval(Self.afterimageInterval)
            if afterimageTimer >= afterimageInterval {
                afterimageTimer = 0
                afterimageToggle.toggle()
                spawnTrailEffect(in: parent, theme: theme)
                if MotionEffectsPolicy.allowsSpeedLines && afterimageStep.isMultiple(of: 2) {
                    spawnDashSpeedStreak(near: position, in: parent, color: dashSlashTint(theme: theme))
                }
                afterimageStep += 1
            }
        } else {
            afterimageTimer = 0
        }

        // Spawn slide ground sparks + sleek aerodynamic wind ribbons in parent space.
        if controller.isSliding && controller.isOnFloor && !controller.isDead, let parent {
            slideSparkTimer += safeDt
            let sparkInterval = MotionEffectsPolicy.spawnInterval(Self.slideSparkInterval)
            if slideSparkTimer >= sparkInterval {
                slideSparkTimer = 0
                slideSparkStep += 1
                let sparkOrigin = CGPoint(
                    x: position.x - 6,
                    y: position.y - controller.size.height * 0.5 + 1
                )
                spawnSlideSpark(at: sparkOrigin, in: parent, color: theme.accent)
                if MotionEffectsPolicy.allowsSpeedLines && MotionEffectsPolicy.allowsDecorativeTrails && slideSparkStep.isMultiple(of: 2) {
                    spawnSlideWindRibbon(near: position, feetY: position.y - controller.size.height * 0.5, in: parent, color: theme.accent)
                }
            }
        } else {
            slideSparkTimer = 0
            slideSparkStep = 0
        }

        // Segmented octagonal barrier ring applies only to one-time theme shield charges.
        // Beijing's briefcase guard is communicated directly by the held pixel-art briefcase + front buckler.
        let hasShield = controller.shieldCharges > 0
        if hasShield && !controller.isDead {
            let barrierColor = UIColor(red: 0.35, green: 0.94, blue: 1.0, alpha: 0.90)
            shieldRingNode.strokeColor = barrierColor
            shieldRingNode.fillColor = barrierColor.withAlphaComponent(0.14)
            shieldRingNode.isHidden = false
            if MotionEffectsPolicy.prefersReducedMotion {
                shieldRingNode.setScale(1.0)
                shieldRingNode.alpha = 0.82
                shieldTicksNode.zRotation = 0
            } else {
                shieldPulseTime += safeDt
                let pulse = 0.5 + 0.5 * CGFloat(sin(shieldPulseTime * 4.4))
                shieldRingNode.setScale(0.95 + pulse * 0.09)
                shieldRingNode.alpha = 0.68 + pulse * 0.28
                shieldTicksNode.zRotation = CGFloat(shieldPulseTime * 0.95)
            }
        } else {
            shieldRingNode.isHidden = true
            shieldPulseTime = 0
        }

        // Keep generic rotating ability circle hidden; body-anchored PlayerAbilityRig conveys each ability directly.
        abilityAuraNode.isHidden = true
        abilityAuraTime = 0

        // Sync body-anchored, outfit-aware gear and animations for all 9 run abilities.
        abilityRig.sync(
            with: controller,
            outfitStage: outfitStage,
            sprite: sprite,
            dt: safeDt,
            parentForParticles: parent,
            playerWorldPos: position
        )
    }

    // MARK: - Public Ability Rig Triggers

    /// Triggers the spring-shoe compression/rebound animation on landing bounce.
    public func triggerSpringBounce() {
        abilityRig.triggerSpringBounce()
    }

    /// Triggers the briefcase guard bash/deflect animation when blocking a hit or repelling the boss.
    public func triggerBriefcaseBlock(big: Bool = false) {
        abilityRig.triggerBriefcaseBlock(big: big)
    }

    /// Throws the pixel-art briefcase backward at the chasing boss, impacts with a golden burst, and returns to hand.
    public func throwBriefcaseAtBoss(bossWorldPos: CGPoint, into parent: SKNode) {
        abilityRig.throwBriefcaseAtBoss(bossWorldPos: bossWorldPos, into: parent, from: self)
    }

    /// Clones and launches the held briefcase into `parent` when the guard ends.
    public func ejectAbilityBriefcase(into parent: SKNode) {
        abilityRig.ejectBriefcase(into: parent, from: self)
    }

    // MARK: - Public VFX Helpers

    /// Spawns a comedic burst of fluttering memo papers & dust when pushing open the office door.
    public func spawnOfficeDoorBurst(in parent: SKNode, origin: CGPoint) {
        let paperTex = AssetManifest.shared.texture(named: "shed-paper")
        paperTex.filteringMode = .nearest
        let paperCount = MotionEffectsPolicy.scaledParticleCount(5)
        for i in 0..<paperCount {
            let paper = SKSpriteNode(texture: paperTex, size: CGSize(width: 8, height: 6))
            paper.position = CGPoint(x: origin.x - 10 + CGFloat.random(in: -6...2), y: origin.y + CGFloat.random(in: -4...10))
            paper.zPosition = zPosition + 1
            paper.alpha = 0.95
            guard addTransient(paper, to: parent) else { break }

            let driftX = CGFloat.random(in: 24...68)
            let driftY = CGFloat.random(in: -6...28)
            let duration = TimeInterval.random(in: 0.55...0.95)
            let delay = Double(i) * 0.03
            let move = SKAction.moveBy(x: driftX, y: driftY, duration: duration)
            move.timingMode = .easeOut
            var motion: [SKAction] = [move]
            if MotionEffectsPolicy.allowsParticleSpin {
                motion.append(SKAction.rotate(byAngle: CGFloat.random(in: -5...5), duration: duration))
            }
            let fade = SKAction.fadeOut(withDuration: 0.25)
            paper.run(.sequence([.wait(forDuration: delay), .group(motion), fade, .removeFromParent()]))
        }
        spawnDustPuff(at: CGPoint(x: origin.x - 12, y: origin.y - 4), count: 5, in: parent, color: UIColor(white: 0.95, alpha: 0.85))
    }

    /// Spawns a crisp pixel dust puff burst at `position` inside `parent`.
    public func spawnDustPuff(at position: CGPoint, count: Int, in parent: SKNode, color: UIColor) {
        let count = min(
            MotionEffectsPolicy.scaledParticleCount(count),
            MotionEffectsPolicy.remainingBudget(in: parent)
        )
        guard count > 0 else { return }

        for index in 0..<count {
            let side = CGFloat.random(in: 2.0...4.0)
            let speck = SKSpriteNode(color: color, size: CGSize(width: side, height: side))
            speck.position = CGPoint(
                x: position.x + CGFloat.random(in: -5...5),
                y: position.y + CGFloat.random(in: -1...3)
            )
            speck.zPosition = max(zPosition - 1, 0)
            speck.alpha = CGFloat.random(in: 0.72...0.95)
            guard addTransient(speck, to: parent) else { break }

            let angleBase = CGFloat(index) / CGFloat(max(count, 1)) * .pi
            let driftX = cos(angleBase) * CGFloat.random(in: 12...28) - CGFloat.random(in: 6...16)
            let driftY = sin(angleBase) * CGFloat.random(in: 8...22) + CGFloat.random(in: 2...8)
            let duration = TimeInterval.random(in: 0.24...0.42)

            let move = SKAction.moveBy(x: driftX, y: driftY, duration: duration)
            move.timingMode = .easeOut
            let scale = SKAction.scale(to: 0.25, duration: duration)
            let fade = SKAction.fadeOut(withDuration: duration)
            speck.run(.sequence([.group([move, scale, fade]), .removeFromParent()]))
        }
    }

    /// Spawns an expanding theme-tinted ring shockwave at `position` inside `parent`.
    private static let cachedJumpRingTexture: SKTexture = {
        let size = CGSize(width: 40, height: 40)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { rc in
            let ctx = rc.cgContext
            let rect = CGRect(x: 4, y: 4, width: 32, height: 32)
            ctx.setStrokeColor(UIColor.white.cgColor)
            ctx.setLineWidth(4.0)
            ctx.strokeEllipse(in: rect)
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }()

    public static func prewarmEffects() {
        SKTexture.preload([cachedJumpRingTexture]) { }
    }

    /// Synchronously builds and GPU-preloads all 5 outfit stages (0...4) for the active art style
    /// during the splash screen so Run #1 obstacle impacts never stall on stage generation.
    public func prewarmAllOutfitStagesForSplash() {
        prewarmToken &+= 1
        var allTextures: [SKTexture] = []
        for stage in 0...4 {
            if stageFrames[stage] == nil {
                stageFrames[stage] = buildStageFrames(stage: stage)
            }
            if let list = stageFrames[stage] {
                allTextures.append(contentsOf: list)
            }
        }
        if !allTextures.isEmpty {
            SKTexture.preload(allTextures) { }
        }
    }

    public func spawnJumpRing(at position: CGPoint, in parent: SKNode, color: UIColor) {
        let ring = SKSpriteNode(texture: Self.cachedJumpRingTexture, size: CGSize(width: 20, height: 20))
        ring.color = color
        ring.colorBlendFactor = 1.0
        ring.position = position
        ring.alpha = 0.95
        ring.zPosition = max(zPosition - 0.5, 0)
        if MotionEffectsPolicy.allowsExpandingRings {
            ring.setScale(0.6)
        } else {
            // Hold a still ring so jump / dash / bump cues remain visible without a zoom burst.
            ring.setScale(1.0)
        }
        guard addTransient(ring, to: parent) else { return }

        let duration: TimeInterval = MotionEffectsPolicy.allowsExpandingRings ? 0.28 : 0.18
        if MotionEffectsPolicy.allowsExpandingRings {
            let expand = SKAction.scale(to: 2.6, duration: duration)
            expand.timingMode = .easeOut
            let fade = SKAction.fadeOut(withDuration: duration)
            ring.run(.sequence([.group([expand, fade]), .removeFromParent()]))
        } else {
            ring.run(.sequence([.fadeOut(withDuration: duration), .removeFromParent()]))
        }
    }

    /// Spawns a crisp directional smash impact burst (radial wedge, hit-spark cross, shock ring,
    /// and flying splinter streaks) when the runner smashes through an obstacle.
    public func spawnSmashBurst(at position: CGPoint, in parent: SKNode, color: UIColor) {
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        dashImpactFlashTimer = reduced ? 0 : 0.08

        let burst = SKNode()
        burst.position = position
        burst.zPosition = zPosition + 2.5
        guard addTransient(burst, to: parent) else { return }

        // Crisp 4-point white hit-spark cross with dark rim for sky readability.
        let cross = SKShapeNode(path: Self.hitSparkCrossPath(radius: reduced ? 13 : 16))
        cross.fillColor = .white
        cross.strokeColor = UIColor(white: 0.06, alpha: 0.70)
        cross.lineWidth = 1.2
        cross.zPosition = 2
        burst.addChild(cross)

        // Forward-directed impact shock wedge crescent.
        let wedge = SKShapeNode(path: Self.smashWedgePath())
        wedge.fillColor = color.withAlphaComponent(0.75)
        wedge.strokeColor = .white
        wedge.lineWidth = 1.4
        wedge.zPosition = 1
        burst.addChild(wedge)

        // Crisp shock ring.
        let ring = SKShapeNode(circleOfRadius: reduced ? 16 : 9)
        ring.strokeColor = color
        ring.fillColor = .clear
        ring.lineWidth = 2.2
        ring.zPosition = 0.5
        burst.addChild(ring)

        if reduced {
            cross.run(.fadeOut(withDuration: 0.18))
            wedge.run(.fadeOut(withDuration: 0.20))
            ring.run(.fadeOut(withDuration: 0.20))
            burst.run(.sequence([.wait(forDuration: 0.24), .removeFromParent()]))
            return
        }

        cross.setScale(0.55)
        let crossPop = SKAction.scale(to: 1.35, duration: 0.07)
        crossPop.timingMode = .easeOut
        cross.run(.sequence([crossPop, .group([.scale(to: 0.4, duration: 0.15), .fadeOut(withDuration: 0.15)])]))

        wedge.setScale(0.65)
        let wedgeExpand = SKAction.group([
            SKAction.scaleX(to: 1.75, y: 1.55, duration: 0.18),
            SKAction.moveBy(x: 10, y: 0, duration: 0.18),
            SKAction.fadeOut(withDuration: 0.18)
        ])
        wedgeExpand.timingMode = .easeOut
        wedge.run(wedgeExpand)

        let ringExpand = SKAction.scale(to: 2.8, duration: 0.22)
        ringExpand.timingMode = .easeOut
        ring.run(.group([ringExpand, .fadeOut(withDuration: 0.22)]))

        burst.run(.sequence([.wait(forDuration: 0.26), .removeFromParent()]))

        // Sharp flying splinter streaks radiating forward & outward.
        let splinterCount = min(
            MotionEffectsPolicy.scaledParticleCount(7),
            MotionEffectsPolicy.remainingBudget(in: parent)
        )
        for index in 0..<splinterCount {
            let spread = CGFloat(index) / CGFloat(max(splinterCount - 1, 1)) - 0.5
            let angle = spread * 1.65 + CGFloat.random(in: -0.14...0.14)
            let length = CGFloat.random(in: 8...15)
            let thickness = CGFloat.random(in: 1.6...2.6)
            let splinter = SKSpriteNode(
                color: index.isMultiple(of: 2) ? .white : color,
                size: CGSize(width: length, height: thickness)
            )
            splinter.position = CGPoint(
                x: position.x + cos(angle) * 6,
                y: position.y + sin(angle) * 6
            )
            splinter.zRotation = angle
            splinter.zPosition = zPosition + 2.2
            guard addTransient(splinter, to: parent) else { break }

            let dist = CGFloat.random(in: 24...50)
            let duration = TimeInterval.random(in: 0.16...0.26)
            let move = SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist, duration: duration)
            move.timingMode = .easeOut
            let shrink = SKAction.scaleX(to: 0.25, y: 0.6, duration: duration)
            let fade = SKAction.fadeOut(withDuration: duration)
            splinter.run(.sequence([.group([move, shrink, fade]), .removeFromParent()]))
        }
    }

    @discardableResult
    private func addTransient(_ node: SKNode, to parent: SKNode) -> Bool {
        MotionEffectsPolicy.attachTransient(node, to: parent)
    }

    // MARK: - Private Animation Helpers

    private func resolvedState(for controller: PlayerController) -> AnimState {
        if controller.isFlying {
            return .fly
        }
        if controller.isSwimming {
            return .swim
        }
        if controller.isDashing {
            return .dash
        }
        if controller.isSliding {
            return .slide
        }
        if controller.isOnFloor {
            if controller.isStumbling {
                return .stumble(tier: controller.speedTier)
            }
            return .run(tier: controller.speedTier)
        }
        // In SpriteKit Y-up, original Y-down `velocity.y < -140` maps to `velocity.y > 140`.
        if controller.velocity.y > 140 {
            return .jump
        }
        return .fall
    }

    private func frameIndexFor(state: AnimState, elapsed: TimeInterval) -> Int {
        switch state {
        case .run(let tier):
            switch tier {
            case 1:
                let idx = Int(elapsed * 15.0) % Self.runFrames.count
                return Self.runFrames[idx]
            case 2:
                let idx = Int(elapsed * 28.0) % Self.runFrames.count
                return Self.runFrames[idx]
            case 3:
                let idx = Int(elapsed * 40.0) % Self.runFrames.count
                return Self.runFrames[idx]
            default:
                let idx = Int(elapsed * 30.0) % Self.runFastFrames.count
                return Self.runFastFrames[idx]
            }

        case .jump:
            let idx = min(Self.jumpFrames.count - 1, Int(elapsed * 12.0))
            return Self.jumpFrames[idx]

        case .fall:
            let idx = Int(elapsed * 14.0) % Self.fallFrames.count
            return Self.fallFrames[idx]

        case .stumble(let tier):
            let fps: Double
            switch tier {
            case 1: fps = 14
            case 2: fps = 21
            case 3: fps = 28
            default: fps = 35
            }
            let idx = min(Self.stumbleFrames.count - 1, Int(elapsed * fps))
            return Self.stumbleFrames[idx]

        case .slide:
            return Self.slideFrameIndex

        case .dash:
            return Self.runFastFrames[Int(elapsed * 32.0) % Self.runFastFrames.count]

        case .swim:
            // Rhythmic flutter-kick leg cycle paired with horizontal orientation & freestyle arms.
            let kickFrames = [2, 6, 10, 14]
            return kickFrames[Int(elapsed * 10.0) % kickFrames.count]

        case .fly:
            if outfitStage == 2 {
                // Barefoot wind-kicking glide!
                return Self.runFastFrames[Int(elapsed * 22.0) % Self.runFastFrames.count]
            } else if outfitStage >= 3 {
                // Riding giant paper plane / jet office chair.
                return Self.jumpFrames[1]
            }
            return Self.jumpFrames[2]
        }
    }

    private func updateFlightVisuals(
        controller: PlayerController,
        dt: TimeInterval,
        theme: ThemePalette,
        parent: SKNode?
    ) {
        let gold = UIColor(red: 1.0, green: 0.86, blue: 0.30, alpha: 1.0)
        let warnBlink: CGFloat = controller.isFlightWarning
            ? MotionEffectsPolicy.blinkAlpha(timer: controller.flightTimer, frequency: 28.0, dimmed: 0.58)
            : 1.0
        let bob = MotionEffectsPolicy.prefersReducedMotion ? 0 : CGFloat(sin(animTime * 9.0)) * 1.6

        // Takeoff burst punch (0.0 -> 0.38s): dramatic squash-stretch + upward nose pitch!
        let launchT = min(1.0, max(0.0, CGFloat(controller.flightElapsed / 0.38)))
        let launchPop = (launchT < 1.0 && !MotionEffectsPolicy.prefersReducedMotion) ? sin(launchT * .pi) : 0.0
        // Smooth dynamic pitch responding to vertical steering (hold = nose up, release = nose down).
        let steerTilt = max(-0.26, min(0.28, controller.velocity.y / 900.0))
        // Wall-bump recoil wobble + bright flash. Color stays as the bump telegraph.
        let bumpActive = controller.flightWallBumpTimer > 0
        let bumpJitter: CGFloat = (bumpActive && !MotionEffectsPolicy.prefersReducedMotion)
            ? CGFloat(sin(controller.flightWallBumpTimer * 58.0)) * 2.4
            : 0.0
        let bumpAlpha: CGFloat = bumpActive
            ? MotionEffectsPolicy.blinkAlpha(timer: controller.flightWallBumpTimer, frequency: 44.0, dimmed: 0.62)
            : 1.0

        // Advance exhaust flame animation.
        if !flameFrames.isEmpty {
            flightFlameTimer += dt
            if flightFlameTimer >= 0.045 {
                flightFlameTimer = 0
                flightFlameIndex = (flightFlameIndex + 1) % flameFrames.count
                flightFlame.texture = flameFrames[flightFlameIndex]
            }
        }

        flightOverlay.isHidden = false
        flightOverlay.alpha = warnBlink * bumpAlpha
        sprite.alpha = warnBlink * bumpAlpha
        if bumpActive {
            sprite.color = UIColor(red: 1.0, green: 0.42, blue: 0.25, alpha: 1.0)
            sprite.colorBlendFactor = 0.48
        } else if controller.isFlightWarning {
            sprite.color = UIColor(red: 1.0, green: 0.58, blue: 0.25, alpha: 1.0)
            sprite.colorBlendFactor = 0.28
        } else {
            sprite.color = gold
            sprite.colorBlendFactor = 0.14 + launchPop * 0.22
        }

        switch outfitStage {
        case 0:
            // Stage 0: Trench coat wing snaps wide open + briefcase boost flame!
            let wingPop: CGFloat = launchT < 1.0 ? (0.55 + launchT * 0.45 + launchPop * 0.22) : 1.0
            flightOverlay.texture = coatWingTexture
            flightOverlay.size = CGSize(width: 40, height: 24)
            flightOverlay.xScale = wingPop
            flightOverlay.yScale = wingPop + CGFloat(sin(animTime * 11.0)) * 0.06
            flightOverlay.position = CGPoint(x: -5 + bumpJitter, y: 11 + bob)
            flightOverlay.zRotation = -0.10 + steerTilt + launchPop * 0.22
            flightOverlay.zPosition = -1

            flightFlame.isHidden = flameFrames.isEmpty
            let fScale: CGFloat = 1.0 + launchPop * 0.45
            flightFlame.size = CGSize(width: 18 * fScale, height: 14 * fScale)
            flightFlame.position = CGPoint(x: -14 + bumpJitter, y: 4 + bob)
            flightFlame.zRotation = steerTilt * 0.7
            flightFlame.alpha = 0.94 * warnBlink

            sprite.position = CGPoint(x: 2 + bumpJitter, y: 8 + bob)
            sprite.xScale = 1.06 + launchPop * 0.20
            sprite.yScale = 0.96 - launchPop * 0.12
            sprite.zRotation = -0.34 + steerTilt + launchPop * 0.20

        case 1:
            // Stage 1: Wingsuit trench coat glide (no briefcase).
            let wingPop: CGFloat = launchT < 1.0 ? (0.55 + launchT * 0.45 + launchPop * 0.24) : 1.0
            flightOverlay.texture = coatWingTexture
            flightOverlay.size = CGSize(width: 44, height: 25)
            flightOverlay.xScale = wingPop
            flightOverlay.yScale = wingPop + CGFloat(sin(animTime * 10.0)) * 0.08
            flightOverlay.position = CGPoint(x: -3 + bumpJitter, y: 12 + bob)
            flightOverlay.zRotation = -0.06 + steerTilt + launchPop * 0.20
            flightOverlay.zPosition = -1
            flightFlame.isHidden = true

            sprite.position = CGPoint(x: 1 + bumpJitter, y: 8 + bob)
            sprite.xScale = 1.04 + launchPop * 0.18
            sprite.yScale = 0.98 - launchPop * 0.10
            sprite.zRotation = -0.28 + steerTilt + launchPop * 0.18

        case 2:
            // Stage 2: Barefoot coat glider frantically kicking air rings!
            let wingPop: CGFloat = launchT < 1.0 ? (0.55 + launchT * 0.45 + launchPop * 0.20) : 1.0
            flightOverlay.texture = coatWingTexture
            flightOverlay.size = CGSize(width: 42, height: 24)
            flightOverlay.xScale = wingPop
            flightOverlay.yScale = wingPop + CGFloat(sin(animTime * 14.0)) * 0.10
            flightOverlay.position = CGPoint(x: -4 + bumpJitter, y: 12 + bob)
            flightOverlay.zRotation = 0.04 + steerTilt
            flightOverlay.zPosition = -1
            flightFlame.isHidden = true

            sprite.position = CGPoint(x: bumpJitter, y: 7 + bob)
            sprite.xScale = 1.0 + launchPop * 0.14
            sprite.yScale = 1.0 - launchPop * 0.08
            sprite.zRotation = -0.14 + steerTilt

        case 3:
            // Stage 3: Giant folded A4 paper plane swoops in from below with pitch-up!
            let swoopY: CGFloat = (1.0 - launchT) * -14.0
            flightOverlay.texture = paperPlaneTexture
            flightOverlay.size = CGSize(width: 44, height: 26)
            flightOverlay.xScale = -(1.0 + launchPop * 0.16)
            flightOverlay.yScale = 1.0 + launchPop * 0.12
            flightOverlay.position = CGPoint(x: 2 + bumpJitter, y: -3 + bob + swoopY)
            flightOverlay.zRotation = 0.06 + steerTilt + launchPop * 0.24 + CGFloat(sin(animTime * 7.0)) * 0.04
            flightOverlay.zPosition = -1
            flightFlame.isHidden = true

            sprite.position = CGPoint(x: bumpJitter, y: 12 + bob + swoopY * 0.4)
            sprite.xScale = 1.0 + launchPop * 0.14
            sprite.yScale = 1.0 - launchPop * 0.08
            sprite.zRotation = -0.06 + steerTilt * 0.7

        default:
            // Stage 4: Jet-powered spinning office chair pops a wheelie on ignition!
            let wheelie: CGFloat = launchPop * 0.34
            flightOverlay.texture = jetChairTexture
            flightOverlay.size = CGSize(width: 36, height: 28)
            flightOverlay.xScale = 1.0 + launchPop * 0.12
            flightOverlay.yScale = 1.0 + launchPop * 0.08
            flightOverlay.position = CGPoint(x: -1 + bumpJitter, y: -4 + bob)
            flightOverlay.zRotation = -0.12 + steerTilt + wheelie
            flightOverlay.zPosition = -0.8

            flightFlame.isHidden = flameFrames.isEmpty
            let fScale: CGFloat = 1.0 + launchPop * 0.65
            flightFlame.size = CGSize(width: 24 * fScale, height: 18 * fScale)
            flightFlame.position = CGPoint(x: -20 + bumpJitter - launchPop * 4, y: -9 + bob)
            flightFlame.zRotation = 0.06 + steerTilt + wheelie * 0.6
            flightFlame.alpha = 1.0 * warnBlink

            sprite.position = CGPoint(x: 2 + bumpJitter, y: 11 + bob)
            sprite.xScale = 1.02 + launchPop * 0.16
            sprite.yScale = 1.02 - launchPop * 0.10
            sprite.zRotation = -0.10 + steerTilt + wheelie * 0.6
        }

        // Stage-flavored flight trail particles + speed lines.
        guard let parent else { return }
        flightTrailTimer += dt
        let baseInterval: TimeInterval = (outfitStage == 4 || outfitStage == 0) ? 0.04 : 0.058
        let interval = MotionEffectsPolicy.spawnInterval(baseInterval)
        if flightTrailTimer >= interval {
            flightTrailTimer = 0
            // Crisp horizontal speed streak behind the runner for exhilarating motion feel.
            if MotionEffectsPolicy.allowsSpeedLines {
                spawnFlightSpeedLine(near: position, in: parent, color: gold)
            }
            switch outfitStage {
            case 0:
                let p = CGPoint(x: position.x - 16, y: position.y + 4 + bob)
                spawnSlideSpark(at: p, in: parent, color: gold)
                if MotionEffectsPolicy.allowsDecorativeTrails && Bool.random() {
                    spawnFlightPaper(at: p, in: parent)
                }
            case 1:
                let p = CGPoint(x: position.x - 18, y: position.y + 8 + bob)
                spawnSlideSpark(at: p, in: parent, color: UIColor(red: 1.0, green: 0.68, blue: 0.25, alpha: 0.95))
            case 2:
                let feet = CGPoint(x: position.x - 10, y: position.y - 4 + bob)
                spawnDustPuff(at: feet, count: 2, in: parent, color: UIColor(white: 0.98, alpha: 0.82))
            case 3:
                let tail = CGPoint(x: position.x - 18, y: position.y - 2 + bob)
                spawnFlightPaper(at: tail, in: parent)
            default:
                let nozzle = CGPoint(x: position.x - 24, y: position.y - 9 + bob)
                spawnSlideSpark(at: nozzle, in: parent, color: theme.secondaryAccent)
                if MotionEffectsPolicy.allowsDecorativeTrails {
                    spawnSlideSpark(at: nozzle, in: parent, color: gold)
                }
            }
        }
    }

    private func spawnFlightSpeedLine(near origin: CGPoint, in parent: SKNode, color: UIColor) {
        let len = CGFloat.random(in: 22...54)
        let line = SKSpriteNode(color: color.withAlphaComponent(CGFloat.random(in: 0.25...0.52)), size: CGSize(width: len, height: 1.4))
        line.position = CGPoint(
            x: origin.x + CGFloat.random(in: -10...22),
            y: origin.y + CGFloat.random(in: -22...22)
        )
        line.zPosition = zPosition - 2
        guard addTransient(line, to: parent) else { return }
        let move = SKAction.moveBy(x: -CGFloat.random(in: 85...150), y: 0, duration: 0.24)
        line.run(.sequence([.group([move, .fadeOut(withDuration: 0.24)]), .removeFromParent()]))
    }

    private func spawnFlightPaper(at origin: CGPoint, in parent: SKNode) {
        let tex = AssetManifest.shared.texture(named: "shed-paper")
        tex.filteringMode = .nearest
        let node = SKSpriteNode(texture: tex, size: CGSize(width: 8, height: 6))
        node.position = CGPoint(x: origin.x, y: origin.y + CGFloat.random(in: -5...5))
        node.zPosition = zPosition - 1
        node.alpha = 0.92
        guard addTransient(node, to: parent) else { return }
        let move = SKAction.moveBy(x: CGFloat.random(in: -62 ... -34), y: CGFloat.random(in: -18...14), duration: 0.55)
        move.timingMode = .easeOut
        var motion: [SKAction] = [move, .fadeOut(withDuration: 0.55)]
        if MotionEffectsPolicy.allowsParticleSpin {
            motion.append(SKAction.rotate(byAngle: CGFloat.random(in: -5...5), duration: 0.55))
        }
        node.run(.sequence([.group(motion), .removeFromParent()]))
    }

    private func applyFrame(index: Int, force: Bool = false) {
        guard !frames.isEmpty else { return }
        let safeIndex = min(max(index, 0), frames.count - 1)
        if force || safeIndex != currentFrameIndex || sprite.texture == nil {
            currentFrameIndex = safeIndex
            let texture = frames[safeIndex]
            texture.filteringMode = ArtStyle.current == .classic ? .nearest : .linear
            texture.filteringMode = .nearest
            sprite.texture = texture
        }
    }

    /// Spawns comedic tumbling office gear when the salaryman loses each piece.
    private func spawnShedItem(forStage stage: Int, in parent: SKNode) {
        let assets = AssetManifest.shared
        let launch: (String, CGSize, CGPoint, CGVector, CGFloat, TimeInterval) -> Void = {
            name, size, offset, impulse, spin, duration in
            let tex = assets.texture(named: name)
            tex.filteringMode = .nearest
            let node = SKSpriteNode(texture: tex, size: size)
            node.position = CGPoint(x: self.position.x + offset.x, y: self.position.y + offset.y)
            node.zPosition = self.zPosition + 1
            // Outfit pieces stay as the shed telegraph even when the decorative budget is full.
            MotionEffectsPolicy.markTransient(node)
            parent.addChild(node)

            let gravity: CGFloat = name == "shed-paper" ? -65 : -290
            let steps = 18
            let stepDt = duration / Double(steps)
            var vx = impulse.dx
            var vy = impulse.dy
            let spinAmount = MotionEffectsPolicy.allowsParticleSpin ? spin : 0
            var actions: [SKAction] = []
            for _ in 0..<steps {
                vy += gravity * CGFloat(stepDt)
                let move = SKAction.moveBy(x: vx * CGFloat(stepDt), y: vy * CGFloat(stepDt), duration: stepDt)
                if spinAmount == 0 {
                    actions.append(move)
                } else {
                    let rot = SKAction.rotate(byAngle: spinAmount * CGFloat(stepDt), duration: stepDt)
                    actions.append(.group([move, rot]))
                }
                if name == "shed-paper" {
                    vx *= 0.94
                }
            }
            let fade = SKAction.fadeOut(withDuration: 0.25)
            node.run(.sequence([.sequence(actions), fade, .removeFromParent()]))
        }

        switch stage {
        case 1:
            // Briefcase + fluttering white office papers!
            launch("shed-briefcase", CGSize(width: 12, height: 10), CGPoint(x: -2, y: -1), CGVector(dx: -78, dy: 128), 9.5, 1.05)
            let paperCount = MotionEffectsPolicy.scaledParticleCount(5)
            for i in 0..<paperCount {
                let jitterX = CGFloat.random(in: -95 ... -30)
                let jitterY = CGFloat.random(in: 75...145)
                let spin = CGFloat.random(in: -11...11)
                let delay = Double(i) * 0.04
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak parent] in
                    guard self != nil, let parent else { return }
                    launch("shed-paper", CGSize(width: 8, height: 6), CGPoint(x: -4, y: 2), CGVector(dx: jitterX, dy: jitterY), spin, 1.15)
                }
            }
        case 2:
            // Both leather dress shoes popping off in opposite arcs!
            launch("shed-shoe", CGSize(width: 8, height: 5), CGPoint(x: -2, y: -7), CGVector(dx: -62, dy: 112), -14.0, 0.95)
            launch("shed-shoe", CGSize(width: 8, height: 5), CGPoint(x: 4, y: -6), CGVector(dx: -18, dy: 138), 16.0, 1.05)
        case 3:
            // Suit jacket peeling off backward!
            launch("shed-jacket", CGSize(width: 14, height: 12), CGPoint(x: -3, y: 4), CGVector(dx: -92, dy: 115), -7.5, 1.1)
        case 4:
            // Dress shirt & red tie fluttering away!
            launch("shed-shirt", CGSize(width: 14, height: 12), CGPoint(x: -3, y: 5), CGVector(dx: -84, dy: 122), 8.2, 1.15)
        default:
            break
        }
    }

    // MARK: - Private VFX Spawners

    private func spawnTrailEffect(in parent: SKNode, theme: ThemePalette) {
        let origin = parent.convert(sprite.position, from: self)

        if !MotionEffectsPolicy.allowsDecorativeTrails {
            // Keep one ghost so Surge Dash still has a readable trail without extra streaks.
            spawnAfterimage(in: parent, color: theme.accent)
            return
        }

        switch trailSkin {
        case .classic:
            let ghostColor = afterimageToggle ? theme.accent : theme.secondaryAccent
            spawnAfterimage(in: parent, color: ghostColor)

        case .prism:
            let color = Self.prismColors[afterimageStep % Self.prismColors.count]
            spawnAfterimage(in: parent, color: color, alpha: 0.68, driftX: -12, duration: 0.24)

        case .neonDual:
            spawnAfterimage(in: parent, color: theme.accent, alpha: 0.56, driftX: -10, duration: 0.20)
            spawnNeonStreak(at: CGPoint(x: origin.x - 10, y: origin.y + 7), in: parent, color: theme.accent)
            spawnNeonStreak(at: CGPoint(x: origin.x - 10, y: origin.y - 7), in: parent, color: theme.secondaryAccent)

        case .sunset:
            let coral = UIColor(red: 1.0, green: 0.48, blue: 0.33, alpha: 1.0)
            let peach = UIColor(red: 1.0, green: 0.70, blue: 0.42, alpha: 1.0)
            spawnAfterimage(in: parent, color: afterimageToggle ? coral : peach, alpha: 0.46, driftX: -10, duration: 0.20)
            spawnNeonStreak(at: CGPoint(x: origin.x - 8, y: origin.y + 4), in: parent, color: coral)
            spawnNeonStreak(at: CGPoint(x: origin.x - 12, y: origin.y - 6), in: parent, color: peach)

        case .ember:
            let warmGhost = UIColor(red: 1.0, green: 0.54, blue: 0.14, alpha: 1.0)
            spawnAfterimage(in: parent, color: warmGhost, alpha: 0.36, driftX: -8, duration: 0.18)
            spawnEmberSparks(at: origin, in: parent)

        case .arc:
            let arcColor = UIColor(red: 0.56, green: 0.92, blue: 1.0, alpha: 1.0)
            spawnAfterimage(in: parent, color: arcColor, alpha: 0.50, driftX: -10, duration: 0.18)
            spawnLightningArc(at: origin, in: parent)

        case .sakura:
            let blush = UIColor(red: 1.0, green: 0.76, blue: 0.83, alpha: 1.0)
            let petal = UIColor(red: 1.0, green: 0.56, blue: 0.67, alpha: 1.0)
            spawnAfterimage(in: parent, color: blush, alpha: 0.48, driftX: -11, duration: 0.22)
            spawnNeonStreak(at: CGPoint(x: origin.x - 9, y: origin.y + 6), in: parent, color: petal)
            spawnEmberSparks(at: origin, in: parent)

        case .goldRush:
            let goldColor = UIColor(red: 1.0, green: 0.84, blue: 0.24, alpha: 1.0)
            spawnAfterimage(in: parent, color: goldColor, alpha: 0.58, driftX: -12, duration: 0.24)
            spawnEmberSparks(at: origin, in: parent)
            spawnNeonStreak(at: CGPoint(x: origin.x - 8, y: origin.y + 4), in: parent, color: UIColor(red: 1.0, green: 0.95, blue: 0.65, alpha: 1.0))

        case .aurora:
            let teal = UIColor(red: 0.18, green: 0.77, blue: 0.71, alpha: 1.0)
            let violet = UIColor(red: 0.37, green: 0.38, blue: 0.81, alpha: 1.0)
            let mint = UIColor(red: 0.50, green: 1.0, blue: 0.86, alpha: 1.0)
            spawnAfterimage(in: parent, color: afterimageToggle ? teal : violet, alpha: 0.52, driftX: -12, duration: 0.24)
            spawnNeonStreak(at: CGPoint(x: origin.x - 8, y: origin.y + 6), in: parent, color: mint)
            spawnNeonStreak(at: CGPoint(x: origin.x - 11, y: origin.y - 6), in: parent, color: violet)
        }
    }

    private func spawnAfterimage(
        in parent: SKNode,
        color: UIColor,
        alpha: CGFloat = 0.62,
        driftX: CGFloat = -10,
        duration: TimeInterval = 0.20
    ) {
        let ghost = SKSpriteNode(texture: sprite.texture, color: color, size: sprite.size)
        ghost.texture?.filteringMode = .nearest
        ghost.position = parent.convert(sprite.position, from: self)
        ghost.xScale = sprite.xScale
        ghost.yScale = sprite.yScale
        ghost.zRotation = sprite.zRotation
        ghost.color = color
        ghost.colorBlendFactor = 0.88
        ghost.alpha = alpha
        ghost.zPosition = zPosition - 1
        guard addTransient(ghost, to: parent) else { return }

        let scale = SKAction.scaleX(to: sprite.xScale * 1.12, y: sprite.yScale * 1.06, duration: duration)
        let drift = SKAction.moveBy(x: driftX, y: 0, duration: duration)
        let fade = SKAction.fadeOut(withDuration: duration)
        ghost.run(.sequence([.group([scale, drift, fade]), .removeFromParent()]))
    }

    private func spawnNeonStreak(at origin: CGPoint, in parent: SKNode, color: UIColor) {
        let streak = SKSpriteNode(color: color, size: CGSize(width: 24, height: 1.8))
        streak.position = origin
        streak.alpha = 0.92
        streak.zPosition = zPosition - 0.5
        guard addTransient(streak, to: parent) else { return }

        let duration: TimeInterval = 0.19
        let move = SKAction.moveBy(x: -22, y: 0, duration: duration)
        let stretch = SKAction.scaleX(to: 1.6, y: 0.5, duration: duration)
        let fade = SKAction.fadeOut(withDuration: duration)
        streak.run(.sequence([.group([move, stretch, fade]), .removeFromParent()]))
    }

    private func spawnEmberSparks(at origin: CGPoint, in parent: SKNode) {
        let count = afterimageToggle ? 3 : 2
        for _ in 0..<count {
            let size = CGFloat.random(in: 2.0...3.6)
            let color = Self.emberColors.randomElement() ?? .orange
            let spark = SKSpriteNode(color: color, size: CGSize(width: size, height: size))
            spark.position = CGPoint(
                x: origin.x + CGFloat.random(in: -8...2),
                y: origin.y + CGFloat.random(in: -10...10)
            )
            spark.alpha = CGFloat.random(in: 0.80...1.0)
            spark.zPosition = zPosition - 0.5
            guard addTransient(spark, to: parent) else { break }

            let duration = TimeInterval.random(in: 0.22...0.36)
            let move = SKAction.moveBy(
                x: CGFloat.random(in: -44 ... -22),
                y: CGFloat.random(in: -8...12),
                duration: duration
            )
            move.timingMode = .easeOut
            let scale = SKAction.scale(to: 0.25, duration: duration)
            let fade = SKAction.fadeOut(withDuration: duration)
            spark.run(.sequence([.group([move, scale, fade]), .removeFromParent()]))
        }
    }

    private func spawnLightningArc(at origin: CGPoint, in parent: SKNode) {
        let path = CGMutablePath()
        var currentX = origin.x - 2
        let baseY = origin.y + CGFloat.random(in: -6...6)
        path.move(to: CGPoint(x: currentX, y: baseY))

        let segments = 4
        for i in 1...segments {
            currentX -= CGFloat.random(in: 6.5...9.5)
            let jitterY = (i == segments) ? CGFloat.random(in: -4...4) : CGFloat.random(in: -8...8)
            path.addLine(to: CGPoint(x: currentX, y: baseY + jitterY))
        }

        let bolt = SKShapeNode(path: path)
        bolt.strokeColor = UIColor(red: 0.72, green: 0.96, blue: 1.0, alpha: 1.0)
        bolt.fillColor = .clear
        bolt.lineWidth = 1.8
        bolt.glowWidth = 1.5
        bolt.alpha = 0.95
        bolt.zPosition = zPosition - 0.5
        guard addTransient(bolt, to: parent) else { return }

        let duration: TimeInterval = 0.14
        let drift = SKAction.moveBy(x: -10, y: 0, duration: duration)
        let fade = SKAction.fadeOut(withDuration: duration)
        bolt.run(.sequence([.group([drift, fade]), .removeFromParent()]))
    }

    private func spawnSlideSpark(at origin: CGPoint, in parent: SKNode, color: UIColor) {
        let spark = SKSpriteNode(color: color, size: CGSize(width: 3, height: 1.5))
        spark.position = origin
        spark.alpha = 0.95
        spark.zPosition = zPosition + 1
        guard addTransient(spark, to: parent) else { return }

        let driftX = CGFloat.random(in: -28 ... -12)
        let driftY = CGFloat.random(in: 4...14)
        let duration: TimeInterval = 0.18
        let move = SKAction.moveBy(x: driftX, y: driftY, duration: duration)
        move.timingMode = .easeOut
        let fade = SKAction.fadeOut(withDuration: duration)
        spark.run(.sequence([.group([move, fade]), .removeFromParent()]))
    }

    private func spawnSlideWindRibbon(near origin: CGPoint, feetY: CGFloat, in parent: SKNode, color: UIColor) {
        let ribbonPath = CGMutablePath()
        let len = CGFloat.random(in: 18...30)
        ribbonPath.move(to: CGPoint(x: 0, y: 0))
        ribbonPath.addQuadCurve(to: CGPoint(x: -len, y: 2.5), control: CGPoint(x: -len * 0.5, y: -1.5))
        let ribbon = SKShapeNode(path: ribbonPath)
        ribbon.strokeColor = color.withAlphaComponent(0.75)
        ribbon.fillColor = .clear
        ribbon.lineWidth = 1.6
        ribbon.lineCap = .round
        ribbon.position = CGPoint(x: origin.x - 4, y: feetY + CGFloat.random(in: 2...8))
        ribbon.zPosition = zPosition - 0.5
        guard addTransient(ribbon, to: parent) else { return }

        let duration: TimeInterval = 0.20
        let drift = SKAction.moveBy(x: -CGFloat.random(in: 26...42), y: 2, duration: duration)
        drift.timingMode = .easeOut
        ribbon.run(.sequence([.group([drift, .fadeOut(withDuration: duration)]), .removeFromParent()]))
    }

    private func spawnDoubleJumpWindRing(at origin: CGPoint, in parent: SKNode, color: UIColor) {
        guard MotionEffectsPolicy.allowsExpandingRings else { return }
        let container = SKNode()
        container.position = CGPoint(x: origin.x, y: origin.y + 1)
        container.zRotation = -0.14
        container.zPosition = max(zPosition - 0.4, 0)
        guard addTransient(container, to: parent) else { return }

        let outer = SKShapeNode(ellipseOf: CGSize(width: 24, height: 8))
        outer.strokeColor = .white
        outer.fillColor = .clear
        outer.lineWidth = 1.8
        container.addChild(outer)

        let inner = SKShapeNode(ellipseOf: CGSize(width: 14, height: 4.5))
        inner.strokeColor = color
        inner.fillColor = .clear
        inner.lineWidth = 1.4
        container.addChild(inner)

        container.setScale(0.55)
        let expand = SKAction.scaleX(to: 2.1, y: 1.5, duration: 0.24)
        expand.timingMode = .easeOut
        let drift = SKAction.moveBy(x: -6, y: -4, duration: 0.24)
        container.run(.sequence([.group([expand, drift, .fadeOut(withDuration: 0.24)]), .removeFromParent()]))
    }

    private func spawnDashSlashWave(at origin: CGPoint, in parent: SKNode, color: UIColor) {
        guard !MotionEffectsPolicy.prefersReducedMotion else { return }
        let wave = SKShapeNode(path: Self.dashCrescentPath())
        wave.fillColor = color.withAlphaComponent(0.55)
        wave.strokeColor = .white
        wave.lineWidth = 1.5
        wave.position = origin
        wave.zPosition = zPosition + 1.8
        wave.setScale(0.85)
        guard addTransient(wave, to: parent) else { return }

        let thrust = SKAction.moveBy(x: 18, y: 0, duration: 0.16)
        thrust.timingMode = .easeOut
        let expand = SKAction.scaleX(to: 1.45, y: 1.25, duration: 0.16)
        expand.timingMode = .easeOut
        wave.run(.sequence([.group([thrust, expand, .fadeOut(withDuration: 0.16)]), .removeFromParent()]))
    }

    private func spawnDashSpeedStreak(near origin: CGPoint, in parent: SKNode, color: UIColor) {
        let len = CGFloat.random(in: 20...38)
        let streak = SKSpriteNode(
            color: color.withAlphaComponent(0.75),
            size: CGSize(width: len, height: 1.5)
        )
        streak.position = CGPoint(
            x: origin.x - CGFloat.random(in: 4...12),
            y: origin.y + CGFloat.random(in: -11...11)
        )
        streak.zPosition = zPosition - 0.8
        guard addTransient(streak, to: parent) else { return }

        let duration: TimeInterval = 0.16
        let move = SKAction.moveBy(x: -CGFloat.random(in: 45...78), y: 0, duration: duration)
        streak.run(.sequence([.group([move, .fadeOut(withDuration: duration)]), .removeFromParent()]))
    }

    // MARK: - Squash, Slash & Barrier Helpers

    private func triggerSquash(xScale: CGFloat, yScale: CGFloat, duration: TimeInterval) {
        guard !MotionEffectsPolicy.prefersReducedMotion else { return }
        squashStartX = xScale
        squashStartY = yScale
        squashDuration = duration
        squashTimer = duration
    }

    private func dashSlashTint(theme: ThemePalette) -> UIColor {
        switch trailSkin {
        case .classic:
            return theme.accent
        case .prism:
            return Self.prismColors[afterimageStep % Self.prismColors.count]
        case .neonDual:
            return afterimageToggle ? theme.accent : theme.secondaryAccent
        case .sunset:
            return UIColor(red: 1.0, green: 0.54, blue: 0.36, alpha: 1.0)
        case .ember:
            return UIColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 1.0)
        case .arc:
            return UIColor(red: 0.56, green: 0.94, blue: 1.0, alpha: 1.0)
        case .sakura:
            return UIColor(red: 1.0, green: 0.68, blue: 0.78, alpha: 1.0)
        case .goldRush:
            return UIColor(red: 1.0, green: 0.85, blue: 0.28, alpha: 1.0)
        case .aurora:
            return UIColor(red: 0.36, green: 0.88, blue: 0.80, alpha: 1.0)
        }
    }

    private func applyPlayerTint() {
        let hex = playerTint.tintHex
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        sprite.color = UIColor(red: r, green: g, blue: b, alpha: 1.0)
        sprite.colorBlendFactor = CGFloat(playerTint.blendFactor)
    }

    private func updateAuraVisual() {
        if cosmeticAuraNode.parent == nil {
            cosmeticAuraNode.lineWidth = 1.8
            cosmeticAuraNode.glowWidth = 1.4
            cosmeticAuraNode.isAntialiased = true
            cosmeticAuraNode.zPosition = -1
            cosmeticAuraNode.position = CGPoint(x: 0, y: 2)
            addChild(cosmeticAuraNode)
        }
        cosmeticAuraNode.removeAction(forKey: "cosmeticAura")
        cosmeticAuraNode.removeAction(forKey: "cosmeticAuraHue")
        cosmeticAuraNode.setScale(1.0)
        guard playerAura != .none else {
            cosmeticAuraNode.isHidden = true
            return
        }
        cosmeticAuraNode.isHidden = false
        switch playerAura {
        case .none:
            break
        case .mintBreeze:
            cosmeticAuraNode.strokeColor = UIColor(red: 0.45, green: 0.95, blue: 0.88, alpha: 0.78)
            cosmeticAuraNode.fillColor = UIColor(red: 0.39, green: 0.87, blue: 0.87, alpha: 0.14)
        case .frostGlow:
            cosmeticAuraNode.strokeColor = UIColor(red: 0.56, green: 0.88, blue: 0.94, alpha: 0.84)
            cosmeticAuraNode.fillColor = UIColor(red: 0.79, green: 0.94, blue: 0.97, alpha: 0.16)
        case .amberSpark:
            cosmeticAuraNode.strokeColor = UIColor(red: 1.0, green: 0.78, blue: 0.34, alpha: 0.82)
            cosmeticAuraNode.fillColor = UIColor(red: 1.0, green: 0.55, blue: 0.20, alpha: 0.15)
        case .violetMist:
            cosmeticAuraNode.strokeColor = UIColor(red: 0.78, green: 0.49, blue: 1.0, alpha: 0.82)
            cosmeticAuraNode.fillColor = UIColor(red: 0.61, green: 0.36, blue: 0.90, alpha: 0.16)
        case .overtimeRed:
            cosmeticAuraNode.strokeColor = UIColor(red: 1.0, green: 0.30, blue: 0.42, alpha: 0.86)
            cosmeticAuraNode.fillColor = UIColor(red: 1.0, green: 0.24, blue: 0.36, alpha: 0.16)
        case .solarFlare:
            cosmeticAuraNode.strokeColor = UIColor(red: 1.0, green: 0.72, blue: 0.01, alpha: 0.90)
            cosmeticAuraNode.fillColor = UIColor(red: 0.98, green: 0.52, blue: 0.0, alpha: 0.18)
        case .rainbowHalo:
            cosmeticAuraNode.strokeColor = UIColor(red: 1.0, green: 0.44, blue: 0.65, alpha: 0.88)
            cosmeticAuraNode.fillColor = UIColor(red: 0.70, green: 0.55, blue: 1.0, alpha: 0.16)
            if !MotionEffectsPolicy.prefersReducedMotion {
                let hues: [UInt32] = [0xFF70A6, 0xFFD670, 0x70D6FF, 0x99F2B8]
                var index = 0
                let cycle = SKAction.repeatForever(.sequence([
                    .wait(forDuration: 0.35),
                    .run { [weak self] in
                        index = (index + 1) % hues.count
                        let h = hues[index]
                        self?.cosmeticAuraNode.strokeColor = UIColor(
                            red: CGFloat((h >> 16) & 0xFF) / 255.0,
                            green: CGFloat((h >> 8) & 0xFF) / 255.0,
                            blue: CGFloat(h & 0xFF) / 255.0,
                            alpha: 0.88
                        )
                    }
                ]))
                cosmeticAuraNode.run(cycle, withKey: "cosmeticAuraHue")
            }
        case .auroraRing:
            cosmeticAuraNode.strokeColor = UIColor(red: 0.28, green: 0.75, blue: 0.89, alpha: 0.90)
            cosmeticAuraNode.fillColor = UIColor(red: 0.45, green: 0.94, blue: 0.87, alpha: 0.18)
            if !MotionEffectsPolicy.prefersReducedMotion {
                let hues: [UIColor] = [
                    UIColor(red: 0.28, green: 0.75, blue: 0.89, alpha: 0.90),
                    UIColor(red: 0.45, green: 0.94, blue: 0.87, alpha: 0.90),
                    UIColor(red: 0.37, green: 0.38, blue: 0.81, alpha: 0.90)
                ]
                var index = 0
                let cycle = SKAction.repeatForever(.sequence([
                    .wait(forDuration: 0.42),
                    .run { [weak self] in
                        index = (index + 1) % hues.count
                        self?.cosmeticAuraNode.strokeColor = hues[index]
                    }
                ]))
                cosmeticAuraNode.run(cycle, withKey: "cosmeticAuraHue")
            }
        }
        if !MotionEffectsPolicy.prefersReducedMotion {
            let pulse = SKAction.sequence([
                .scale(to: 1.12, duration: 0.55),
                .scale(to: 0.94, duration: 0.55)
            ])
            cosmeticAuraNode.run(.repeatForever(pulse), withKey: "cosmeticAura")
        }
    }

    private func updateDashSlashNode(dt: TimeInterval, tint: UIColor, impactFlash: Bool) {
        dashSlashNode.isHidden = false
        dashSlashOuter.fillColor = (impactFlash ? UIColor.white : tint).withAlphaComponent(impactFlash ? 0.92 : 0.66)
        dashSlashCore.strokeColor = .white
        dashSlashWisps.strokeColor = tint.withAlphaComponent(0.86)

        if MotionEffectsPolicy.prefersReducedMotion {
            dashSlashNode.position = CGPoint(x: 5, y: 1)
            dashSlashNode.setScale(1.0)
            dashSlashNode.alpha = 0.80
            return
        }

        dashSlashTime += dt
        let entryT = min(1.0, CGFloat(dashSlashTime / 0.06))
        let flutter = CGFloat(sin(dashSlashTime * 54.0))
        let scaleX = (0.78 + entryT * 0.28) + flutter * 0.06 + (impactFlash ? 0.16 : 0)
        let scaleY = (0.85 + entryT * 0.18) - flutter * 0.04 + (impactFlash ? 0.12 : 0)
        dashSlashNode.xScale = scaleX
        dashSlashNode.yScale = scaleY
        dashSlashNode.position = CGPoint(x: 5.5 + flutter * 1.4, y: 1)
        dashSlashNode.alpha = impactFlash ? 1.0 : (0.86 + flutter * 0.10)
    }

    private static func abilityAuraColor(for ability: RunAbility) -> UIColor {
        switch ability {
        case .grow:           return UIColor(red: 1.00, green: 0.78, blue: 0.34, alpha: 0.88)
        case .shrink:         return UIColor(red: 0.82, green: 0.44, blue: 1.00, alpha: 0.88)
        case .slowMotion:     return UIColor(red: 0.58, green: 0.88, blue: 1.00, alpha: 0.88)
        case .springShoes:    return UIColor(red: 1.00, green: 0.42, blue: 0.42, alpha: 0.88)
        case .umbrellaGlide:  return UIColor(red: 0.64, green: 0.78, blue: 0.98, alpha: 0.85)
        case .tripleJump:     return UIColor(red: 0.26, green: 0.86, blue: 0.90, alpha: 0.88)
        case .briefcaseGuard: return UIColor(red: 1.00, green: 0.82, blue: 0.36, alpha: 0.88)
        case .magnet:         return UIColor(red: 0.32, green: 0.96, blue: 1.00, alpha: 0.90)
        case .rush:           return UIColor(red: 1.00, green: 0.56, blue: 0.18, alpha: 0.92)
        }
    }

    private static func octagonPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4 + .pi / 8
            let pt = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private static func segmentedOctagonPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<8 {
            let a0 = CGFloat(i) * .pi / 4 + .pi / 8 + 0.10
            let a1 = CGFloat(i + 1) * .pi / 4 + .pi / 8 - 0.10
            path.move(to: CGPoint(x: cos(a0) * radius, y: sin(a0) * radius))
            path.addLine(to: CGPoint(x: cos(a1) * radius, y: sin(a1) * radius))
        }
        return path
    }

    private static func shieldCornerTicksPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<4 {
            let angle = CGFloat(i) * .pi / 2
            let inner = CGPoint(x: cos(angle) * (radius - 2.5), y: sin(angle) * (radius - 2.5))
            let outer = CGPoint(x: cos(angle) * (radius + 3.0), y: sin(angle) * (radius + 3.0))
            path.move(to: inner)
            path.addLine(to: outer)
        }
        return path
    }

    /// Forward-curved crescent slash blade ahead of the dashing runner.
    private static func dashCrescentPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 15))
        path.addQuadCurve(to: CGPoint(x: 18, y: 0), control: CGPoint(x: 15, y: 11))
        path.addQuadCurve(to: CGPoint(x: 0, y: -15), control: CGPoint(x: 15, y: -11))
        path.addQuadCurve(to: CGPoint(x: 10.5, y: 0), control: CGPoint(x: 10, y: -8))
        path.addQuadCurve(to: CGPoint(x: 0, y: 15), control: CGPoint(x: 10, y: 8))
        path.closeSubpath()
        return path
    }

    /// Bright leading edge highlight running along the tip of the crescent slash.
    private static func dashCrescentCorePath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 5, y: 12.5))
        path.addQuadCurve(to: CGPoint(x: 17.5, y: 0), control: CGPoint(x: 15.5, y: 8.5))
        path.addQuadCurve(to: CGPoint(x: 5, y: -12.5), control: CGPoint(x: 15.5, y: -8.5))
        return path
    }

    /// Upper and lower wind-cone whiskers framing the dash attack.
    private static func dashWindWispsPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 7, y: 13))
        path.addLine(to: CGPoint(x: -10, y: 14.5))
        path.move(to: CGPoint(x: 7, y: -13))
        path.addLine(to: CGPoint(x: -10, y: -14.5))
        return path
    }

    private static func smashWedgePath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -3, y: 14))
        path.addQuadCurve(to: CGPoint(x: 16, y: 0), control: CGPoint(x: 13, y: 10))
        path.addQuadCurve(to: CGPoint(x: -3, y: -14), control: CGPoint(x: 13, y: -10))
        path.addQuadCurve(to: CGPoint(x: 8, y: 0), control: CGPoint(x: 8, y: -7))
        path.addQuadCurve(to: CGPoint(x: -3, y: 14), control: CGPoint(x: 8, y: 7))
        path.closeSubpath()
        return path
    }

    private static func hitSparkCrossPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4
            let r = i.isMultiple(of: 2) ? radius : radius * 0.28
            let pt = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}
