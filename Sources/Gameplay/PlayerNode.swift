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
    private static let flipDuration: TimeInterval = 0.30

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
    private let waterCrop = SKCropNode()
    private let waterMask = SKSpriteNode(color: .white, size: CGSize(width: 120, height: 240))
    private let flightOverlay: SKSpriteNode
    private let flightFlame: SKSpriteNode
    private let shieldRingNode: SKShapeNode
    private var coatWingTexture: SKTexture
    private var paperPlaneTexture: SKTexture
    private var jetChairTexture: SKTexture
    private var flameFrames: [SKTexture]
    public var trailSkin: TrailSkin = TrailSkin.loadSaved()
    /// Fired when the salaryman sheds office gear. Argument is the new outfit stage (`1...4`).
    public var onOutfitShed: ((Int) -> Void)?
    public private(set) var outfitStage: Int = 0
    private var stageFrames: [[SKTexture]]
    private var frames: [SKTexture] { stageFrames[min(max(outfitStage, 0), stageFrames.count - 1)] }

    private var currentState: AnimState = .run(tier: 1)
    private var animTime: TimeInterval = 0
    private var shieldPulseTime: TimeInterval = 0
    private var currentFrameIndex: Int = 0
    private var afterimageTimer: TimeInterval = 0
    private var afterimageToggle: Bool = false
    private var afterimageStep: Int = 0
    private var slideSparkTimer: TimeInterval = 0
    private var flightTrailTimer: TimeInterval = 0
    private var flightFlameTimer: TimeInterval = 0
    private var flightFlameIndex: Int = 0
    private var flipRemaining: TimeInterval = 0
    private var lastDoubleJumpCounter: Int = 0
    private var lastDashCounter: Int = 0
    private var lastFlightCounter: Int = 0
    private var wasOnFloor: Bool = true
    private var hasSynced: Bool = false

    // MARK: - Initialization

    public override init() {
        let assets = AssetManifest.shared
        let allStages = (0...4).map { assets.playerFrames(stage: $0) }
        self.stageFrames = allStages
        let initialTexture = allStages.first?.first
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
        let shieldRing = SKShapeNode(circleOfRadius: 16)
        shieldRing.strokeColor = UIColor(red: 0.35, green: 0.94, blue: 1.0, alpha: 0.85)
        shieldRing.fillColor = UIColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 0.14)
        shieldRing.lineWidth = 1.6
        shieldRing.glowWidth = 2.0
        shieldRing.position = CGPoint(x: 0, y: 1)
        shieldRing.zPosition = 2
        shieldRing.isHidden = true
        self.shieldRingNode = shieldRing
        super.init()

        flightOverlay.isHidden = true
        flightOverlay.zPosition = -1
        addChild(flightOverlay)

        flightFlame.isHidden = true
        flightFlame.zPosition = -0.5
        addChild(flightFlame)

        sprite.texture?.filteringMode = .nearest
        sprite.position = Self.standingSpriteOffset
        sprite.zPosition = 0
        // The crop stays open in normal play. A canal death closes it at the water line
        // so the body disappears under the surface instead of drawing on top of it.
        waterMask.color = .white
        waterMask.size = CGSize(width: 120, height: 240)
        waterCrop.maskNode = waterMask
        waterCrop.zPosition = 0
        waterCrop.addChild(sprite)
        addChild(waterCrop)

        addChild(shieldRingNode)
    }

    @available(*, unavailable)
    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Reset

    /// Reloads all player outfit-stage and flight overlay textures for the active city pack.
    public func reloadCityTextures() {
        let assets = AssetManifest.shared
        stageFrames = (0...4).map { stage in
            let list = assets.playerFrames(stage: stage)
            list.forEach { $0.filteringMode = .nearest }
            return list
        }
        coatWingTexture = assets.texture(named: "flight-coat-wing")
        coatWingTexture.filteringMode = .nearest
        paperPlaneTexture = assets.texture(named: "flight-paper-plane")
        paperPlaneTexture.filteringMode = .nearest
        jetChairTexture = assets.texture(named: "flight-jet-chair")
        jetChairTexture.filteringMode = .nearest
        let slicedFlames = assets.sliceHorizontalSheet(named: "flight-flame", frameWidth: 16, frameHeight: 14)
        slicedFlames.forEach { $0.filteringMode = .nearest }
        flameFrames = slicedFlames

        applyFrame(index: currentFrameIndex, force: true)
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

    /// Clears transient pose/VFX counters when starting a new run.
    public func resetVisuals() {
        currentState = .run(tier: 1)
        animTime = 0
        shieldPulseTime = 0
        currentFrameIndex = 0
        afterimageTimer = 0
        afterimageToggle = false
        afterimageStep = 0
        slideSparkTimer = 0
        flightTrailTimer = 0
        flightFlameTimer = 0
        flightFlameIndex = 0
        flipRemaining = 0
        lastDoubleJumpCounter = 0
        lastDashCounter = 0
        lastFlightCounter = 0
        wasOnFloor = true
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

        sprite.xScale = 1.0
        sprite.yScale = 1.0
        sprite.zRotation = 0
        sprite.alpha = 1.0
        sprite.color = .white
        sprite.colorBlendFactor = 0
        sprite.position = Self.standingSpriteOffset
        waterMask.size = CGSize(width: 120, height: 240)
        waterMask.position = .zero
        applyFrame(index: 0, force: true)
    }

    /// Hides whatever part of the runner has gone under the canal.
    private func updateWaterClip(_ controller: PlayerController) {
        guard controller.deathReason == .water, let surface = controller.waterSurfaceY else {
            waterMask.size = CGSize(width: 120, height: 240)
            waterMask.position = .zero
            return
        }
        let line = surface - controller.position.y
        let height: CGFloat = 240
        waterMask.size = CGSize(width: 120, height: height)
        waterMask.position = CGPoint(x: 0, y: line + height / 2)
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

        // Detect double-jump trigger for tuck flip + ring + puff.
        if controller.doubleJumpCounter != lastDoubleJumpCounter {
            lastDoubleJumpCounter = controller.doubleJumpCounter
            flipRemaining = Self.flipDuration
            if let parent {
                let feetPoint = CGPoint(x: position.x, y: position.y - controller.size.height * 0.5)
                spawnJumpRing(at: feetPoint, in: parent, color: theme.accent)
                spawnDustPuff(at: feetPoint, count: 6, in: parent, color: theme.accent.withAlphaComponent(0.9))
            }
        }

        // Detect dash start burst VFX.
        if controller.dashCounter != lastDashCounter {
            lastDashCounter = controller.dashCounter
            afterimageTimer = Self.afterimageInterval
            if let parent {
                spawnJumpRing(at: position, in: parent, color: theme.secondaryAccent)
                spawnDustPuff(at: position, count: 8, in: parent, color: theme.accent)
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
            flipRemaining = 0
        }

        // Subtle landing dust when touching down.
        if controller.isOnFloor && !wasOnFloor {
            if let parent {
                let feetPoint = CGPoint(x: position.x, y: position.y - controller.size.height * 0.5)
                spawnDustPuff(
                    at: feetPoint,
                    count: controller.isStumbling ? 8 : 4,
                    in: parent,
                    color: UIColor(white: 0.92, alpha: 0.85)
                )
            }
        }
        wasOnFloor = controller.isOnFloor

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
            updateFlightVisuals(controller: controller, dt: safeDt, theme: theme, parent: parent)
        } else {
            flightOverlay.isHidden = true
            flightFlame.isHidden = true
            flightTrailTimer = 0
            if controller.isDashing {
                sprite.position = Self.standingSpriteOffset
                sprite.xScale = 1.18
                sprite.yScale = 0.92
                sprite.zRotation = -0.08
                sprite.color = theme.accent
                sprite.colorBlendFactor = 0.72
                sprite.alpha = 1.0
            } else if controller.isSliding {
                sprite.position = Self.slidingSpriteOffset
                sprite.xScale = Self.slideScaleX
                sprite.yScale = Self.slideScaleY
                sprite.zRotation = Self.slideRotation
                sprite.color = theme.accent
                sprite.colorBlendFactor = 0.14
                sprite.alpha = invulnFlicker
            } else {
                sprite.position = Self.standingSpriteOffset
                sprite.xScale = 1.0
                sprite.yScale = 1.0
                sprite.color = .white
                sprite.colorBlendFactor = 0
                sprite.alpha = controller.isDead ? 0.85 : invulnFlicker

                if flipRemaining > 0 {
                    flipRemaining = max(0, flipRemaining - safeDt)
                    if MotionEffectsPolicy.allowsFullBodySpin {
                        let progress = CGFloat(1.0 - (flipRemaining / Self.flipDuration))
                        sprite.zRotation = -progress * .pi * 2.0
                    } else {
                        // Keep a short tuck so the double-jump still reads without a 360 spin.
                        sprite.zRotation = 0
                        sprite.xScale = 0.92
                        sprite.yScale = 1.08
                    }
                } else if controller.isFastFalling {
                    sprite.zRotation = -0.22
                    sprite.xScale = 0.90
                    sprite.yScale = 1.12
                } else if controller.isDead, controller.deathReason == .water {
                    // Soaked and tipping into the canal, not spinning away like a fall off the roof.
                    sprite.zRotation = -0.85
                    sprite.color = UIColor(red: 0.35, green: 0.62, blue: 0.78, alpha: 1)
                    sprite.colorBlendFactor = 0.42
                    sprite.alpha = 1
                } else if controller.isDead {
                    sprite.zRotation += CGFloat(safeDt) * -6.5
                } else {
                    sprite.zRotation = 0
                }
            }
        }

        // Spawn Surge Dash afterimages in parent space.
        if controller.isDashing, let parent {
            afterimageTimer += safeDt
            let afterimageInterval = MotionEffectsPolicy.spawnInterval(Self.afterimageInterval)
            if afterimageTimer >= afterimageInterval {
                afterimageTimer = 0
                afterimageToggle.toggle()
                spawnTrailEffect(in: parent, theme: theme)
                afterimageStep += 1
            }
        } else {
            afterimageTimer = 0
        }

        // Spawn slide ground sparks in parent space.
        if controller.isSliding && controller.isOnFloor && !controller.isDead, let parent {
            slideSparkTimer += safeDt
            let sparkInterval = MotionEffectsPolicy.spawnInterval(Self.slideSparkInterval)
            if slideSparkTimer >= sparkInterval {
                slideSparkTimer = 0
                let sparkOrigin = CGPoint(
                    x: position.x - 6,
                    y: position.y - controller.size.height * 0.5 + 1
                )
                spawnSlideSpark(at: sparkOrigin, in: parent, color: theme.accent)
            }
        } else {
            slideSparkTimer = 0
        }

        // Subtle pulsing cyan shield aura while a one-time shield charge is active.
        if controller.shieldCharges > 0 && !controller.isDead {
            shieldRingNode.isHidden = false
            if MotionEffectsPolicy.prefersReducedMotion {
                shieldRingNode.setScale(1.0)
                shieldRingNode.alpha = 0.78
            } else {
                shieldPulseTime += safeDt
                let pulse = 0.5 + 0.5 * CGFloat(sin(shieldPulseTime * 4.2))
                shieldRingNode.setScale(0.95 + pulse * 0.10)
                shieldRingNode.alpha = 0.62 + pulse * 0.30
            }
        } else {
            shieldRingNode.isHidden = true
            shieldPulseTime = 0
        }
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
    public func spawnJumpRing(at position: CGPoint, in parent: SKNode, color: UIColor) {
        let ring = SKShapeNode(circleOfRadius: 8)
        ring.position = position
        ring.strokeColor = color
        ring.fillColor = .clear
        ring.lineWidth = 2.0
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

    @discardableResult
    private func addTransient(_ node: SKNode, to parent: SKNode) -> Bool {
        MotionEffectsPolicy.attachTransient(node, to: parent)
    }

    // MARK: - Private Animation Helpers

    private func resolvedState(for controller: PlayerController) -> AnimState {
        if controller.isFlying {
            return .fly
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

        case .ember:
            let warmGhost = UIColor(red: 1.0, green: 0.54, blue: 0.14, alpha: 1.0)
            spawnAfterimage(in: parent, color: warmGhost, alpha: 0.36, driftX: -8, duration: 0.18)
            spawnEmberSparks(at: origin, in: parent)

        case .arc:
            let arcColor = UIColor(red: 0.56, green: 0.92, blue: 1.0, alpha: 1.0)
            spawnAfterimage(in: parent, color: arcColor, alpha: 0.50, driftX: -10, duration: 0.18)
            spawnLightningArc(at: origin, in: parent)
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
}
