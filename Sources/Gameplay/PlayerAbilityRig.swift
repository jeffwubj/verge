import CoreGraphics
import SpriteKit
import UIKit

/// World-class body-anchored gear & animation rig for every `RunAbility`.
///
/// Uses crisp `.nearest` pixel-art sprites from `AbilitySpriteArt` (sharing the
/// salaryman's `#16121E` 1px dark outline and shading ramp), 2-bone IK outlined
/// arms adapted to `outfitStage`, damped secondary motion physics, multi-frame
/// prop state swaps, and action-synced kinetic VFX.
@MainActor
public final class PlayerAbilityRig: SKNode {
    // MARK: - Public Node Names

    public enum NodeName {
        public static let root = "player.abilityRig"
        public static let grow = "player.abilityRig.grow"
        public static let shrink = "player.abilityRig.shrink"
        public static let slowMotion = "player.abilityRig.slowMotion"
        public static let springShoes = "player.abilityRig.springShoes"
        public static let umbrellaGlide = "player.abilityRig.umbrellaGlide"
        public static let tripleJump = "player.abilityRig.tripleJump"
        public static let briefcaseGuard = "player.abilityRig.briefcaseGuard"
        public static let magnet = "player.abilityRig.magnet"
        public static let rush = "player.abilityRig.rush"
    }

    // MARK: - Palette

    private static let ink = UIColor(red: 0.086, green: 0.071, blue: 0.118, alpha: 0.96)
    private static let coatSleeve = UIColor(red: 196.0 / 255.0, green: 174.0 / 255.0, blue: 138.0 / 255.0, alpha: 1)
    private static let coatHighlight = UIColor(red: 224.0 / 255.0, green: 206.0 / 255.0, blue: 174.0 / 255.0, alpha: 1)
    private static let shirtSleeve = UIColor(red: 234.0 / 255.0, green: 238.0 / 255.0, blue: 244.0 / 255.0, alpha: 1)
    private static let skinTone = UIColor(red: 232.0 / 255.0, green: 198.0 / 255.0, blue: 174.0 / 255.0, alpha: 1)
    private static let brass = UIColor(red: 1.00, green: 0.84, blue: 0.28, alpha: 1)
    private static let goldBright = UIColor(red: 1.00, green: 0.95, blue: 0.62, alpha: 1)
    private static let teal = UIColor(red: 0.20, green: 0.84, blue: 0.88, alpha: 1)
    private static let magnetCyan = UIColor(red: 0.36, green: 0.95, blue: 1.00, alpha: 1)
    private static let rushOrange = UIColor(red: 1.00, green: 0.50, blue: 0.12, alpha: 1)
    private static let rushRed = UIColor(red: 0.96, green: 0.28, blue: 0.14, alpha: 1)
    private static let violet = UIColor(red: 0.82, green: 0.42, blue: 1.00, alpha: 1)
    private static let slowBlue = UIColor(red: 0.54, green: 0.88, blue: 1.00, alpha: 1)

    // MARK: - Animation & Secondary Motion State

    public private(set) var activeAbility: RunAbility?
    private var rigTime: TimeInterval = 0
    private var springBounceTimer: TimeInterval = 0
    private var flapTimer: TimeInterval = 0
    private var blockTimer: TimeInterval = 0
    private var blockIsBig: Bool = false
    private var briefcaseThrowTimer: TimeInterval = 0
    private var slowEchoTimer: TimeInterval = 0
    private var particleTimer: TimeInterval = 0
    private var windTimer: TimeInterval = 0
    private var rushFlameTimer: TimeInterval = 0
    private var pendingFeatherBurst = false

    // Damped spring state for organic tilt inertia
    private var smoothUmbrellaRot: CGFloat = -0.10
    private var smoothUmbrellaHand: CGPoint = CGPoint(x: 6.0, y: 5.5)
    private var smoothBriefcaseRot: CGFloat = -0.05
    private var smoothWingRot: CGFloat = -0.18

    // Reusable 2-bone IK arm helper containers
    @MainActor
    private final class ArmRig {
        let root = SKNode()
        let outline = SKShapeNode()
        let sleeve = SKShapeNode()
        let highlight = SKShapeNode()
        let hand = SKShapeNode(circleOfRadius: 1.45)

        init() {
            outline.strokeColor = PlayerAbilityRig.ink
            outline.lineWidth = 4.4
            outline.lineCap = .round
            outline.lineJoin = .round
            outline.fillColor = .clear
            root.addChild(outline)

            sleeve.lineWidth = 2.6
            sleeve.lineCap = .round
            sleeve.lineJoin = .round
            sleeve.fillColor = .clear
            sleeve.zPosition = 0.05
            root.addChild(sleeve)

            highlight.lineWidth = 0.9
            highlight.lineCap = .round
            highlight.lineJoin = .round
            highlight.fillColor = .clear
            highlight.zPosition = 0.1
            root.addChild(highlight)

            hand.fillColor = PlayerAbilityRig.skinTone
            hand.strokeColor = PlayerAbilityRig.ink
            hand.lineWidth = 0.75
            hand.zPosition = 0.18
            root.addChild(hand)
        }

        func pose(shoulder: CGPoint, handTarget: CGPoint, bendDown: Bool, sleeveColor: UIColor, hiColor: UIColor) {
            let elbow = PlayerAbilityRig.solveElbow(from: shoulder, to: handTarget, bendDown: bendDown)
            let path = CGMutablePath()
            path.move(to: shoulder)
            path.addLine(to: elbow)
            path.addLine(to: handTarget)

            outline.path = path
            sleeve.path = path
            sleeve.strokeColor = sleeveColor

            let hiPath = CGMutablePath()
            hiPath.move(to: CGPoint(x: shoulder.x, y: shoulder.y + 0.6))
            hiPath.addLine(to: CGPoint(x: elbow.x, y: elbow.y + 0.6))
            hiPath.addLine(to: CGPoint(x: handTarget.x, y: handTarget.y + 0.6))
            highlight.path = hiPath
            highlight.strokeColor = hiColor.withAlphaComponent(0.75)

            hand.position = handTarget
        }
    }

    // Sub-rigs
    private let growRoot = SKNode()
    private let growCrestSprite = SKSpriteNode()
    private let growRibbonTop = SKShapeNode()
    private let growRibbonBottom = SKShapeNode()
    private let growPlow = SKShapeNode()

    private let shrinkRoot = SKNode()
    private let shrinkStars: [SKShapeNode]
    private let shrinkRibbon = SKShapeNode()

    private let slowRoot = SKNode()
    private let slowWatchSprite = SKSpriteNode()
    private let slowHand = SKShapeNode()
    private let slowGlowRing = SKShapeNode(circleOfRadius: 8.5)

    private let springRoot = SKNode()
    private let frontSpringSprite = SKSpriteNode()
    private let backSpringSprite = SKSpriteNode()

    private let umbrellaRoot = SKNode()
    private let umbrellaArm = ArmRig()
    private let umbrellaPivot = SKNode()
    private let umbrellaSprite = SKSpriteNode()

    private let wingRoot = SKNode()
    private let wingSprite = SKSpriteNode()
    private let wingUnderSprite = SKSpriteNode()
    private let wingGems: [SKShapeNode]

    private let briefcaseRoot = SKNode()
    private let briefcaseArm = ArmRig()
    private let briefcasePivot = SKNode()
    private let briefcaseSprite = SKSpriteNode()
    private let briefcaseBuckler = SKShapeNode()
    private let briefcaseBucklerInner = SKShapeNode()

    private let magnetRoot = SKNode()
    private let magnetArm = ArmRig()
    private let magnetPivot = SKNode()
    private let magnetSprite = SKSpriteNode()
    private let magnetSparks = SKShapeNode()
    private let magnetArcs: [SKShapeNode]

    private let rushRoot = SKNode()
    private let rushConeOuter = SKShapeNode()
    private let rushConeCore = SKShapeNode()
    private let rushRibbonTop = SKShapeNode()
    private let rushRibbonMid = SKShapeNode()
    private let rushRibbonBot = SKShapeNode()
    private let rushHeelFlare = SKShapeNode()

    // MARK: - Init

    public override init() {
        self.shrinkStars = (0..<3).map { i in
            let star = SKShapeNode(path: Self.starPath(outer: i == 0 ? 3.2 : 2.3, inner: 1.0))
            star.fillColor = i == 0 ? Self.goldBright : Self.violet
            star.strokeColor = .white
            star.lineWidth = 0.55
            return star
        }
        self.wingGems = (0..<2).map { _ in
            let gem = SKShapeNode(path: Self.diamondPath(radius: 2.3))
            gem.fillColor = Self.goldBright
            gem.strokeColor = Self.ink
            gem.lineWidth = 0.85
            return gem
        }
        self.magnetArcs = (0..<3).map { _ in
            let arc = SKShapeNode()
            arc.strokeColor = Self.magnetCyan
            arc.fillColor = .clear
            arc.lineWidth = 1.5
            arc.lineCap = .round
            return arc
        }
        super.init()
        name = NodeName.root
        buildAllRigs()
        hideAll()
    }

    @available(*, unavailable)
    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public Triggers & Reset

    public func reset() {
        activeAbility = nil
        rigTime = 0
        springBounceTimer = 0
        flapTimer = 0
        blockTimer = 0
        blockIsBig = false
        briefcaseThrowTimer = 0
        slowEchoTimer = 0
        particleTimer = 0
        windTimer = 0
        rushFlameTimer = 0
        pendingFeatherBurst = false
        smoothUmbrellaRot = -0.10
        smoothUmbrellaHand = CGPoint(x: 6.0, y: 5.5)
        smoothBriefcaseRot = -0.05
        smoothWingRot = -0.18
        hideAll()
    }

    public func triggerSpringBounce() {
        springBounceTimer = 0.36
    }

    public func triggerTripleJumpFlap() {
        flapTimer = 0.30
        pendingFeatherBurst = true
    }

    public func triggerBriefcaseBlock(big: Bool = false) {
        blockTimer = big ? 0.34 : 0.25
        blockIsBig = big
    }

    /// Visually throws the held pixel-art briefcase backward straight at the chasing boss,
    /// hits with a crisp golden shock burst, and boomerangs back into the runner's grip.
    public func throwBriefcaseAtBoss(bossWorldPos: CGPoint, into parent: SKNode, from playerNode: SKNode) {
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let duration: TimeInterval = reduced ? 0.22 : 0.36
        briefcaseThrowTimer = duration
        briefcasePivot.isHidden = true

        let start = parent.convert(briefcasePivot.position, from: self)
        let target = CGPoint(x: bossWorldPos.x + 6, y: bossWorldPos.y + 12)
        let gold = UIColor(red: 1.0, green: 0.84, blue: 0.30, alpha: 1.0)

        let proj = SKNode()
        proj.position = start
        proj.zPosition = playerNode.zPosition + 2.0

        let caseSprite = SKSpriteNode(texture: AbilitySpriteArt.briefcase(), size: CGSize(width: 24, height: 19))
        caseSprite.texture?.filteringMode = .nearest
        caseSprite.name = "ability.briefcaseThrown"
        proj.addChild(caseSprite)

        // Warm golden impact halo behind the flying briefcase for crisp silhouette read.
        let glow = SKShapeNode(circleOfRadius: 11)
        glow.fillColor = gold.withAlphaComponent(0.32)
        glow.strokeColor = .white.withAlphaComponent(0.85)
        glow.lineWidth = 1.4
        glow.zPosition = -0.2
        proj.addChild(glow)

        MotionEffectsPolicy.markTransient(proj)
        parent.addChild(proj)

        if reduced {
            let impactRing = SKShapeNode(circleOfRadius: 14)
            impactRing.strokeColor = gold
            impactRing.fillColor = .clear
            impactRing.lineWidth = 2.4
            impactRing.position = target
            impactRing.zPosition = playerNode.zPosition + 2.1
            if MotionEffectsPolicy.attachTransient(impactRing, to: parent) {
                impactRing.run(.sequence([.fadeOut(withDuration: 0.22), .removeFromParent()]))
            }
            proj.position = target
            proj.run(.sequence([.fadeOut(withDuration: 0.22), .removeFromParent()]))
            return
        }

        // Phase 1: explosive throw backward into the chasing boss.
        let goOut = SKAction.move(to: target, duration: 0.11)
        goOut.timingMode = .easeOut
        let spinOut = SKAction.rotate(byAngle: -.pi * 2.2, duration: 0.11)
        let popScale = SKAction.scale(to: 1.32, duration: 0.11)

        // Impact burst directly on the boss.
        let impact = SKAction.run { [weak parent] in
            guard let parent else { return }
            let ring = SKShapeNode(circleOfRadius: 10)
            ring.strokeColor = .white
            ring.fillColor = gold.withAlphaComponent(0.35)
            ring.lineWidth = 2.6
            ring.position = target
            ring.zPosition = playerNode.zPosition + 2.2
            if MotionEffectsPolicy.attachTransient(ring, to: parent) {
                let expand = SKAction.scale(to: 3.1, duration: 0.24)
                expand.timingMode = .easeOut
                ring.run(.sequence([.group([expand, .fadeOut(withDuration: 0.24)]), .removeFromParent()]))
            }
            for i in 0..<6 {
                let angle = CGFloat(i) * (.pi / 3.0)
                let spark = SKSpriteNode(color: i.isMultiple(of: 2) ? .white : gold, size: CGSize(width: 7, height: 2.2))
                spark.position = target
                spark.zRotation = angle
                spark.zPosition = playerNode.zPosition + 2.3
                if MotionEffectsPolicy.attachTransient(spark, to: parent) {
                    let move = SKAction.moveBy(x: cos(angle) * 28, y: sin(angle) * 28, duration: 0.20)
                    move.timingMode = .easeOut
                    spark.run(.sequence([.group([move, .fadeOut(withDuration: 0.20)]), .removeFromParent()]))
                }
            }
        }

        // Phase 2: boomerang back into the runner's current hand position.
        let boomerangBack = SKAction.customAction(withDuration: 0.25) { [weak playerNode] node, elapsed in
            guard let playerNode else { return }
            let t = CGFloat(elapsed / 0.25)
            let eased = t * t
            let dest = CGPoint(x: playerNode.position.x + 10, y: playerNode.position.y + 4)
            let arcY = sin(t * .pi) * 22.0
            node.position = CGPoint(
                x: target.x + (dest.x - target.x) * eased,
                y: target.y + (dest.y - target.y) * eased + arcY
            )
            node.zRotation += 0.42
            node.setScale(1.32 - 0.32 * eased)
        }

        proj.run(.sequence([
            .group([goOut, spinOut, popScale]),
            impact,
            boomerangBack,
            .removeFromParent()
        ]))
    }

    public func ejectBriefcase(into parent: SKNode, from playerNode: SKNode) {
        let detached = SKNode()
        detached.position = parent.convert(briefcasePivot.position, from: self)
        detached.zPosition = playerNode.zPosition + 1.5

        let copy = SKSpriteNode(texture: AbilitySpriteArt.briefcase(), size: CGSize(width: 21, height: 17))
        copy.texture?.filteringMode = .nearest
        copy.name = "ability.briefcaseEjected"
        detached.addChild(copy)
        MotionEffectsPolicy.markTransient(detached)
        parent.addChild(detached)

        let fade = SKAction.fadeOut(withDuration: 0.34)
        let exit: SKAction = MotionEffectsPolicy.prefersReducedMotion
            ? fade
            : .group([
                fade,
                .moveBy(x: -38, y: 30, duration: 0.34),
                .rotate(byAngle: 2.6, duration: 0.34)
            ])
        detached.run(.sequence([exit, .removeFromParent()]))
    }

    // MARK: - Per-Frame Update

    public func sync(
        with controller: PlayerController,
        outfitStage: Int,
        sprite: SKSpriteNode,
        dt: TimeInterval,
        parentForParticles: SKNode?,
        playerWorldPos: CGPoint
    ) {
        let ability = controller.isDead ? nil : controller.activeAbility
        if ability != activeAbility {
            activeAbility = ability
            hideAll()
            rigTime = 0
            smoothUmbrellaRot = -0.10
            smoothBriefcaseRot = -0.05
            smoothWingRot = -0.18
        }
        guard let ability else { return }

        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let safeDt = max(0, dt)
        rigTime += safeDt
        springBounceTimer = max(0, springBounceTimer - safeDt)
        flapTimer = max(0, flapTimer - safeDt)
        blockTimer = max(0, blockTimer - safeDt)
        briefcaseThrowTimer = max(0, briefcaseThrowTimer - safeDt)
        briefcasePivot.isHidden = briefcaseThrowTimer > 0

        let (sleeve, sleeveHi) = Self.sleevePalette(for: outfitStage)
        // Measured from player.png with standingSpriteOffset (1, 6):
        // standing head top y≈17.2 (jump 19, fall 18.3), shoulder y≈9.5, waist y≈3, feet y≈-7.
        let shoulder = controller.isSliding
            ? CGPoint(x: 0.0, y: 3.0)
            : CGPoint(x: 2.5, y: 9.5)

        switch ability {
        case .grow:
            growRoot.isHidden = false
            updateGrow(controller: controller, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .shrink:
            shrinkRoot.isHidden = false
            updateShrink(controller: controller, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .slowMotion:
            slowRoot.isHidden = false
            updateSlowMotion(sprite: sprite, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .springShoes:
            springRoot.isHidden = false
            updateSpringShoes(controller: controller, reduced: reduced, parent: parentForParticles, worldPos: playerWorldPos)
        case .umbrellaGlide:
            umbrellaRoot.isHidden = false
            updateUmbrella(controller: controller, shoulder: shoulder, sleeve: sleeve, sleeveHi: sleeveHi, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .tripleJump:
            wingRoot.isHidden = false
            updateTripleJumpWings(controller: controller, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .briefcaseGuard:
            briefcaseRoot.isHidden = false
            updateBriefcase(controller: controller, shoulder: shoulder, sleeve: sleeve, sleeveHi: sleeveHi, reduced: reduced, dt: safeDt)
        case .magnet:
            magnetRoot.isHidden = false
            updateMagnet(controller: controller, shoulder: shoulder, sleeve: sleeve, sleeveHi: sleeveHi, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        case .rush:
            rushRoot.isHidden = false
            updateRush(controller: controller, reduced: reduced, dt: safeDt, parent: parentForParticles, worldPos: playerWorldPos)
        }
    }

    // MARK: - Rig Construction

    private func buildAllRigs() {
        buildGrowRig()
        buildShrinkRig()
        buildSlowMotionRig()
        buildSpringShoesRig()
        buildUmbrellaRig()
        buildTripleJumpRig()
        buildBriefcaseRig()
        buildMagnetRig()
        buildRushRig()
    }

    private func hideAll() {
        growRoot.isHidden = true
        shrinkRoot.isHidden = true
        slowRoot.isHidden = true
        springRoot.isHidden = true
        umbrellaRoot.isHidden = true
        wingRoot.isHidden = true
        briefcaseRoot.isHidden = true
        magnetRoot.isHidden = true
        rushRoot.isHidden = true
    }

    // 1. GROW (New York): Pixel-art golden crown crest + flowing cloth headband ribbons + stomp shockwaves.
    private func buildGrowRig() {
        growRoot.name = NodeName.grow
        growRoot.zPosition = 0.7

        growCrestSprite.texture = AbilitySpriteArt.growCrest()
        growCrestSprite.size = CGSize(width: 15, height: 7)
        // Anchor near the crown's lower band so it seats snugly on the runner's head top.
        growCrestSprite.anchorPoint = CGPoint(x: 0.5, y: 0.14)
        growCrestSprite.position = CGPoint(x: 3.5, y: 16.5)
        growRoot.addChild(growCrestSprite)

        growRibbonTop.strokeColor = Self.brass
        growRibbonTop.lineWidth = 2.0
        growRibbonTop.lineCap = .round
        growRibbonTop.fillColor = .clear
        growRibbonTop.zPosition = -0.35
        growRoot.addChild(growRibbonTop)

        growRibbonBottom.strokeColor = Self.goldBright
        growRibbonBottom.lineWidth = 1.4
        growRibbonBottom.lineCap = .round
        growRibbonBottom.fillColor = .clear
        growRibbonBottom.zPosition = -0.35
        growRoot.addChild(growRibbonBottom)

        let plowPath = CGMutablePath()
        plowPath.move(to: CGPoint(x: 6, y: 6))
        plowPath.addQuadCurve(to: CGPoint(x: 15.5, y: -1), control: CGPoint(x: 14.5, y: 4.5))
        plowPath.addQuadCurve(to: CGPoint(x: 7, y: -8), control: CGPoint(x: 14.5, y: -6))
        growPlow.path = plowPath
        growPlow.strokeColor = Self.goldBright
        growPlow.fillColor = UIColor(red: 1.0, green: 0.78, blue: 0.28, alpha: 0.38)
        growPlow.lineWidth = 1.7
        growPlow.lineCap = .round
        growPlow.isHidden = true
        growRoot.addChild(growPlow)

        addChild(growRoot)
    }

    // 2. SHRINK (Tokyo): Crisp orbiting alchemy stars + sleek trailing violet silk ribbon.
    private func buildShrinkRig() {
        shrinkRoot.name = NodeName.shrink
        shrinkRoot.zPosition = 0.75

        shrinkRibbon.strokeColor = Self.violet.withAlphaComponent(0.75)
        shrinkRibbon.lineWidth = 1.8
        shrinkRibbon.lineCap = .round
        shrinkRibbon.fillColor = .clear
        shrinkRibbon.zPosition = -0.2
        shrinkRoot.addChild(shrinkRibbon)

        for star in shrinkStars {
            shrinkRoot.addChild(star)
        }
        addChild(shrinkRoot)
    }

    // 3. SLOW MOTION (Los Angeles): Crisp pixel-art pocket watch floating at rear shoulder + animated hand.
    private func buildSlowMotionRig() {
        slowRoot.name = NodeName.slowMotion
        slowRoot.zPosition = -0.35

        slowGlowRing.strokeColor = Self.slowBlue.withAlphaComponent(0.45)
        slowGlowRing.fillColor = Self.slowBlue.withAlphaComponent(0.08)
        slowGlowRing.lineWidth = 1.2
        slowGlowRing.position = CGPoint(x: -9.5, y: 14.5)
        slowRoot.addChild(slowGlowRing)

        slowWatchSprite.texture = AbilitySpriteArt.pocketWatch()
        slowWatchSprite.size = CGSize(width: 14, height: 13)
        slowWatchSprite.position = CGPoint(x: -9.5, y: 14.5)
        slowRoot.addChild(slowWatchSprite)

        let handPath = CGMutablePath()
        handPath.move(to: .zero)
        handPath.addLine(to: CGPoint(x: 0, y: 4.0))
        slowHand.path = handPath
        slowHand.strokeColor = Self.ink
        slowHand.lineWidth = 1.2
        slowHand.lineCap = .round
        slowHand.position = CGPoint(x: -9.5, y: 14.2)
        slowHand.zPosition = 0.2
        slowRoot.addChild(slowHand)

        addChild(slowRoot)
    }

    // 4. SPRING SHOES (San Francisco): Crisp pixel-art sneakers perched on coiled metallic springs.
    private func buildSpringShoesRig() {
        springRoot.name = NodeName.springShoes
        springRoot.zPosition = 0.85

        backSpringSprite.texture = AbilitySpriteArt.springShoe(pose: .normal)
        backSpringSprite.size = CGSize(width: 14, height: 14)
        backSpringSprite.anchorPoint = CGPoint(x: 0.45, y: 0.86)
        backSpringSprite.alpha = 0.88
        backSpringSprite.zPosition = -0.2
        springRoot.addChild(backSpringSprite)

        frontSpringSprite.texture = AbilitySpriteArt.springShoe(pose: .normal)
        frontSpringSprite.size = CGSize(width: 14, height: 14)
        frontSpringSprite.anchorPoint = CGPoint(x: 0.45, y: 0.86)
        frontSpringSprite.zPosition = 0.2
        springRoot.addChild(frontSpringSprite)

        addChild(springRoot)
    }

    // 5. UMBRELLA GLIDE (London): Crisp pixel-art domed navy/crimson brolly + 2-bone IK arm!
    private func buildUmbrellaRig() {
        umbrellaRoot.name = NodeName.umbrellaGlide
        umbrellaRoot.zPosition = 1.15

        umbrellaRoot.addChild(umbrellaArm.root)

        umbrellaSprite.texture = AbilitySpriteArt.umbrella(pose: .open)
        umbrellaSprite.size = CGSize(width: 34, height: 26)
        // Anchor directly at the brass J-hook handle so the runner's hand locks seamlessly onto the grip.
        umbrellaSprite.anchorPoint = CGPoint(x: 0.48, y: 0.12)
        umbrellaPivot.addChild(umbrellaSprite)

        umbrellaRoot.addChild(umbrellaPivot)
        addChild(umbrellaRoot)
    }

    // 6. TRIPLE JUMP (Barcelona): Layered Gaudí mosaic teal/gold pixel wings + embedded charge gems.
    private func buildTripleJumpRig() {
        wingRoot.name = NodeName.tripleJump
        wingRoot.zPosition = -0.32

        wingUnderSprite.texture = AbilitySpriteArt.wing(pose: .neutral)
        wingUnderSprite.size = CGSize(width: 20, height: 15)
        wingUnderSprite.anchorPoint = CGPoint(x: 0.92, y: 0.35)
        wingUnderSprite.alpha = 0.65
        wingUnderSprite.position = CGPoint(x: -1.8, y: 6.5)
        wingUnderSprite.zPosition = -0.1
        wingRoot.addChild(wingUnderSprite)

        wingSprite.texture = AbilitySpriteArt.wing(pose: .neutral)
        wingSprite.size = CGSize(width: 24, height: 18)
        wingSprite.anchorPoint = CGPoint(x: 0.92, y: 0.35)
        wingSprite.position = CGPoint(x: -1.0, y: 9.0)
        wingRoot.addChild(wingSprite)

        for (i, gem) in wingGems.enumerated() {
            gem.position = CGPoint(x: i == 0 ? -4.5 : -0.5, y: -1.2)
            wingRoot.addChild(gem)
        }
        addChild(wingRoot)
    }

    // 7. BRIEFCASE GUARD (Beijing): Crisp pixel-art armored briefcase + 2-bone IK arm + energy buckler!
    private func buildBriefcaseRig() {
        briefcaseRoot.name = NodeName.briefcaseGuard
        briefcaseRoot.zPosition = 1.1

        briefcaseRoot.addChild(briefcaseArm.root)

        briefcaseSprite.texture = AbilitySpriteArt.briefcase()
        briefcaseSprite.size = CGSize(width: 21, height: 17)
        // Anchor directly at the top leather handle inside the runner's grip!
        briefcaseSprite.anchorPoint = CGPoint(x: 0.5, y: 0.88)
        briefcasePivot.addChild(briefcaseSprite)

        let bucklerPath = CGMutablePath()
        bucklerPath.move(to: CGPoint(x: 8.5, y: 4.5))
        bucklerPath.addQuadCurve(to: CGPoint(x: 8.5, y: -15.5), control: CGPoint(x: 17.5, y: -5.5))
        briefcaseBuckler.path = bucklerPath
        briefcaseBuckler.strokeColor = Self.brass
        briefcaseBuckler.fillColor = .clear
        briefcaseBuckler.lineWidth = 2.6
        briefcaseBuckler.lineCap = .round
        briefcaseBuckler.glowWidth = 1.4
        briefcasePivot.addChild(briefcaseBuckler)

        briefcaseBucklerInner.path = bucklerPath
        briefcaseBucklerInner.strokeColor = .white
        briefcaseBucklerInner.fillColor = .clear
        briefcaseBucklerInner.lineWidth = 1.0
        briefcaseBucklerInner.lineCap = .round
        briefcaseBucklerInner.zPosition = 0.1
        briefcasePivot.addChild(briefcaseBucklerInner)

        briefcaseRoot.addChild(briefcasePivot)
        addChild(briefcaseRoot)
    }

    // 8. MAGNET (Shanghai): Crisp pixel-art red/silver horseshoe magnet + 2-bone IK arm + inward arcs!
    private func buildMagnetRig() {
        magnetRoot.name = NodeName.magnet
        magnetRoot.zPosition = 1.05

        magnetRoot.addChild(magnetArm.root)

        magnetSprite.texture = AbilitySpriteArt.magnet()
        magnetSprite.size = CGSize(width: 17, height: 15)
        magnetSprite.anchorPoint = CGPoint(x: 0.25, y: 0.5)
        magnetPivot.addChild(magnetSprite)

        let sparkPath = CGMutablePath()
        sparkPath.move(to: CGPoint(x: 12.2, y: 3.4))
        sparkPath.addLine(to: CGPoint(x: 14.0, y: 1.0))
        sparkPath.addLine(to: CGPoint(x: 11.8, y: -0.8))
        sparkPath.addLine(to: CGPoint(x: 13.6, y: -3.2))
        magnetSparks.path = sparkPath
        magnetSparks.strokeColor = Self.goldBright
        magnetSparks.lineWidth = 1.3
        magnetSparks.lineCap = .round
        magnetPivot.addChild(magnetSparks)

        for (i, arc) in magnetArcs.enumerated() {
            let r = CGFloat(10 + i * 5)
            let p = CGMutablePath()
            p.addArc(center: CGPoint(x: 11, y: 0), radius: r, startAngle: -0.82, endAngle: 0.82, clockwise: false)
            arc.path = p
            magnetPivot.addChild(arc)
        }

        magnetRoot.addChild(magnetPivot)
        addChild(magnetRoot)
    }

    // 9. RUSH (Bangkok): Crisp sculpted Mach-cone slipstream + layered trailing flame plumes + heel ignition!
    private func buildRushRig() {
        rushRoot.name = NodeName.rush
        rushRoot.zPosition = 0.9

        let conePath = CGMutablePath()
        conePath.move(to: CGPoint(x: -4, y: 19.5))
        conePath.addQuadCurve(to: CGPoint(x: 18.0, y: 5.5), control: CGPoint(x: 13.5, y: 15.5))
        conePath.addQuadCurve(to: CGPoint(x: -3, y: -7.5), control: CGPoint(x: 14.5, y: -4.5))
        rushConeOuter.path = conePath
        rushConeOuter.strokeColor = Self.rushOrange.withAlphaComponent(0.85)
        rushConeOuter.fillColor = .clear
        rushConeOuter.lineWidth = 3.0
        rushConeOuter.lineCap = .round
        rushConeOuter.glowWidth = 1.4
        rushRoot.addChild(rushConeOuter)

        rushConeCore.path = conePath
        rushConeCore.strokeColor = .white.withAlphaComponent(0.92)
        rushConeCore.fillColor = .clear
        rushConeCore.lineWidth = 1.2
        rushConeCore.lineCap = .round
        rushConeCore.zPosition = 0.1
        rushRoot.addChild(rushConeCore)

        rushRibbonTop.strokeColor = Self.rushRed
        rushRibbonTop.lineWidth = 2.8
        rushRibbonTop.lineCap = .round
        rushRibbonTop.fillColor = .clear
        rushRibbonTop.zPosition = -0.35
        rushRoot.addChild(rushRibbonTop)

        rushRibbonMid.strokeColor = Self.rushOrange
        rushRibbonMid.lineWidth = 2.2
        rushRibbonMid.lineCap = .round
        rushRibbonMid.fillColor = .clear
        rushRibbonMid.zPosition = -0.32
        rushRoot.addChild(rushRibbonMid)

        rushRibbonBot.strokeColor = Self.goldBright
        rushRibbonBot.lineWidth = 1.6
        rushRibbonBot.lineCap = .round
        rushRibbonBot.fillColor = .clear
        rushRibbonBot.zPosition = -0.30
        rushRoot.addChild(rushRibbonBot)

        let flarePath = CGMutablePath()
        flarePath.move(to: CGPoint(x: -3, y: -7.5))
        flarePath.addLine(to: CGPoint(x: -14, y: -5.2))
        flarePath.addLine(to: CGPoint(x: -9.5, y: -8.2))
        flarePath.addLine(to: CGPoint(x: -18, y: -9.2))
        rushHeelFlare.path = flarePath
        rushHeelFlare.strokeColor = Self.goldBright
        rushHeelFlare.lineWidth = 2.1
        rushHeelFlare.lineCap = .round
        rushHeelFlare.zPosition = -0.2
        rushRoot.addChild(rushHeelFlare)

        addChild(rushRoot)
    }

    // MARK: - Per-Ability Updates

    private func updateGrow(
        controller: PlayerController,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let wave = reduced ? 0 : CGFloat(sin(rigTime * 16.0))
        let crestPos: CGPoint
        if controller.isSliding {
            crestPos = CGPoint(x: -7.0, y: 2.2 + wave * 0.30)
        } else if !controller.isOnFloor {
            if controller.velocity.y > 0 {
                crestPos = CGPoint(x: 3.8, y: 18.0 + wave * 0.35)
            } else {
                crestPos = CGPoint(x: 1.8, y: 17.3 + wave * 0.35)
            }
        } else {
            crestPos = CGPoint(x: 3.5, y: 16.5 + wave * 0.45)
        }
        growCrestSprite.position = crestPos
        growCrestSprite.size = AbilitySpriteArt.growCrest().size()
        growCrestSprite.setScale(1.0 + wave * 0.04)
        growPlow.isHidden = !controller.isSliding

        // Flowing heroic golden cloth ribbon tails whipping behind the giant runner's crown band.
        let rTop = CGMutablePath()
        rTop.move(to: CGPoint(x: crestPos.x - 4, y: crestPos.y + 1.4))
        rTop.addQuadCurve(
            to: CGPoint(x: crestPos.x - 21 - abs(wave) * 3, y: crestPos.y + 4.0 + wave * 3.0),
            control: CGPoint(x: crestPos.x - 12, y: crestPos.y + 0.8 - wave * 1.5)
        )
        growRibbonTop.path = rTop

        let rBot = CGMutablePath()
        rBot.move(to: CGPoint(x: crestPos.x - 4, y: crestPos.y + 0.2))
        rBot.addQuadCurve(
            to: CGPoint(x: crestPos.x - 17 - abs(wave) * 2, y: crestPos.y - 1.2 - wave * 2.5),
            control: CGPoint(x: crestPos.x - 10, y: crestPos.y + 1.6 + wave * 1.8)
        )
        growRibbonBottom.path = rBot

        // Heavy footstep stomp shockwave ring + billowing dust clouds directly at the giant's feet.
        if controller.isOnFloor && !reduced, let parent {
            particleTimer += dt
            if particleTimer >= 0.16 {
                particleTimer = 0
                // Use controller.position (true physics center) so giant stomp rings stay planted on the roof.
                let feetY = controller.position.y - controller.size.height * 0.5
                let origin = CGPoint(x: controller.position.x - 1, y: feetY + 1)

                let ring = SKShapeNode(ellipseOf: CGSize(width: 24, height: 7))
                ring.strokeColor = Self.goldBright
                ring.fillColor = UIColor(red: 1.0, green: 0.84, blue: 0.42, alpha: 0.36)
                ring.lineWidth = 2.0
                ring.position = origin
                ring.zPosition = 2.5
                if MotionEffectsPolicy.attachTransient(ring, to: parent) {
                    let expand = SKAction.scaleX(to: 2.35, y: 1.35, duration: 0.28)
                    expand.timingMode = .easeOut
                    ring.run(.sequence([.group([expand, .fadeOut(withDuration: 0.28)]), .removeFromParent()]))
                }

                for side: CGFloat in [-1, 1] {
                    let puff = SKShapeNode(circleOfRadius: 5.0)
                    puff.fillColor = UIColor(white: 0.96, alpha: 0.88)
                    puff.strokeColor = Self.ink.withAlphaComponent(0.35)
                    puff.lineWidth = 0.8
                    puff.position = CGPoint(x: origin.x + side * 6, y: origin.y + 2)
                    puff.zPosition = 2.6
                    if MotionEffectsPolicy.attachTransient(puff, to: parent) {
                        let move = SKAction.moveBy(x: side * 22 - 8, y: 10, duration: 0.32)
                        move.timingMode = .easeOut
                        puff.run(.sequence([
                            .group([move, .scale(to: 1.75, duration: 0.32), .fadeOut(withDuration: 0.32)]),
                            .removeFromParent()
                        ]))
                    }

                    // Crisp dark-outlined stone rubble pebble arcing out from the giant stomp.
                    let pebble = SKSpriteNode(color: side > 0 ? UIColor(white: 0.30, alpha: 0.95) : UIColor(red: 0.58, green: 0.50, blue: 0.38, alpha: 0.95), size: CGSize(width: 3, height: 3))
                    pebble.position = CGPoint(x: origin.x + side * 8, y: origin.y + 3)
                    pebble.zPosition = 2.7
                    if MotionEffectsPolicy.attachTransient(pebble, to: parent) {
                        let out = SKAction.moveBy(x: side * 20 - 6, y: 14, duration: 0.16)
                        out.timingMode = .easeOut
                        let drop = SKAction.moveBy(x: side * 10 - 6, y: -16, duration: 0.18)
                        drop.timingMode = .easeIn
                        pebble.run(.sequence([.group([.sequence([out, drop]), .rotate(byAngle: side * 3.0, duration: 0.34)]), .fadeOut(withDuration: 0.08), .removeFromParent()]))
                    }
                }
            }
        }
    }

    private func updateShrink(
        controller: PlayerController,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let wave = reduced ? 0 : CGFloat(sin(rigTime * 18.0))
        let centerY: CGFloat = controller.isSliding ? -1.5 : 6.0
        let ribbon = CGMutablePath()
        ribbon.move(to: CGPoint(x: -4, y: centerY))
        ribbon.addQuadCurve(
            to: CGPoint(x: -24, y: centerY + 0.5 + wave * 4.5),
            control: CGPoint(x: -14, y: centerY - 1.0 - wave * 3.0)
        )
        shrinkRibbon.path = ribbon

        for (i, star) in shrinkStars.enumerated() {
            let angle = (reduced ? 0 : CGFloat(rigTime * 4.8)) + CGFloat(i) * (2.0 * .pi / 3.0)
            let radius: CGFloat = controller.isSliding ? 12.0 : 14.5
            star.position = CGPoint(x: cos(angle) * radius, y: centerY + sin(angle) * (radius * 0.68))
            star.zRotation = reduced ? 0 : CGFloat(rigTime * 3.0)
            star.alpha = reduced ? 0.85 : (0.65 + 0.35 * sin(angle))
        }

        if !reduced, let parent {
            particleTimer += dt
            if particleTimer >= 0.10 {
                particleTimer = 0
                let star = SKShapeNode(path: Self.starPath(outer: 2.8, inner: 1.0))
                star.fillColor = Bool.random() ? Self.goldBright : Self.violet
                star.strokeColor = Self.ink.withAlphaComponent(0.55)
                star.lineWidth = 0.6
                star.position = CGPoint(x: worldPos.x - 4, y: worldPos.y + CGFloat.random(in: -3...6))
                if MotionEffectsPolicy.attachTransient(star, to: parent) {
                    star.run(.sequence([
                        .group([.moveBy(x: -18, y: CGFloat.random(in: -2...9), duration: 0.28), .scale(to: 0.3, duration: 0.28), .fadeOut(withDuration: 0.28)]),
                        .removeFromParent()
                    ]))
                }
                if Int(rigTime * 10).isMultiple(of: 2) {
                    let bubble = SKShapeNode(circleOfRadius: 2.1)
                    bubble.fillColor = Self.violet.withAlphaComponent(0.28)
                    bubble.strokeColor = .white.withAlphaComponent(0.82)
                    bubble.lineWidth = 0.7
                    bubble.position = CGPoint(x: worldPos.x + CGFloat.random(in: -5...5), y: worldPos.y + 4)
                    if MotionEffectsPolicy.attachTransient(bubble, to: parent) {
                        bubble.run(.sequence([
                            .group([.moveBy(x: -10, y: 16, duration: 0.36), .scale(to: 1.35, duration: 0.36), .fadeOut(withDuration: 0.36)]),
                            .removeFromParent()
                        ]))
                    }
                }
            }
        }
    }

    private func updateSlowMotion(
        sprite: SKSpriteNode,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let bob = reduced ? 0 : CGFloat(sin(rigTime * 3.2)) * 1.4
        let watchPos = CGPoint(x: -9.5, y: 14.5 + bob)
        slowWatchSprite.position = watchPos
        slowGlowRing.position = watchPos
        slowHand.position = CGPoint(x: watchPos.x, y: watchPos.y - 0.5)
        slowHand.zRotation = reduced ? -.pi * 0.25 : -CGFloat(rigTime * 2.0)

        if !reduced, let parent, let tex = sprite.texture {
            slowEchoTimer += dt
            if slowEchoTimer >= 0.11 {
                slowEchoTimer = 0
                let ghost = SKSpriteNode(texture: tex, color: Self.slowBlue, size: sprite.size)
                ghost.position = CGPoint(x: worldPos.x - 1, y: worldPos.y + sprite.position.y)
                ghost.xScale = sprite.xScale
                ghost.yScale = sprite.yScale
                ghost.zRotation = sprite.zRotation
                ghost.colorBlendFactor = 0.80
                ghost.alpha = 0.36
                ghost.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(ghost, to: parent) {
                    ghost.run(.sequence([
                        .group([.moveBy(x: -14, y: 0, duration: 0.34), .fadeOut(withDuration: 0.34)]),
                        .removeFromParent()
                    ]))
                }
            }
        }
    }

    private func updateSpringShoes(
        controller: PlayerController,
        reduced: Bool,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let bounceT = springBounceTimer > 0 ? CGFloat(springBounceTimer / 0.36) : 0
        let justBounced = springBounceTimer > 0.20

        if controller.isSliding {
            let compTex = AbilitySpriteArt.springShoe(pose: .compressed)
            frontSpringSprite.texture = compTex
            frontSpringSprite.size = compTex.size()
            backSpringSprite.texture = compTex
            backSpringSprite.size = compTex.size()
            frontSpringSprite.position = CGPoint(x: 9.0, y: -5.8)
            frontSpringSprite.zRotation = 1.25
            backSpringSprite.position = CGPoint(x: -2.0, y: -5.8)
            backSpringSprite.zRotation = 1.25
            return
        }

        if controller.isOnFloor {
            let phase = reduced ? 0.2 : CGFloat(rigTime * 16.0)
            let swing = sin(phase) * 4.4
            let fDown = cos(phase) > 0.25
            let bDown = cos(phase) < -0.25
            let fTex = AbilitySpriteArt.springShoe(pose: fDown ? .compressed : .normal)
            let bTex = AbilitySpriteArt.springShoe(pose: bDown ? .compressed : .normal)
            frontSpringSprite.texture = fTex
            frontSpringSprite.size = fTex.size()
            backSpringSprite.texture = bTex
            backSpringSprite.size = bTex.size()

            frontSpringSprite.position = CGPoint(x: 1.5 + swing, y: fDown ? -6.2 : -5.8)
            frontSpringSprite.zRotation = -swing * 0.045
            backSpringSprite.position = CGPoint(x: 1.5 - swing, y: bDown ? -6.2 : -5.8)
            backSpringSprite.zRotation = swing * 0.045
        } else {
            let pose: AbilitySpriteArt.SpringPose = justBounced ? .extended : (bounceT > 0 ? .normal : .extended)
            let fTex = AbilitySpriteArt.springShoe(pose: pose)
            let bTex = AbilitySpriteArt.springShoe(pose: .normal)
            frontSpringSprite.texture = fTex
            frontSpringSprite.size = fTex.size()
            backSpringSprite.texture = bTex
            backSpringSprite.size = bTex.size()
            let tilt = max(-0.22, min(0.28, -controller.velocity.y / 1100.0))
            frontSpringSprite.position = CGPoint(x: 3.8, y: -6.0)
            frontSpringSprite.zRotation = tilt + 0.14
            backSpringSprite.position = CGPoint(x: -3.2, y: -6.4)
            backSpringSprite.zRotation = tilt - 0.16
        }

        if justBounced && !reduced, let parent, Int(springBounceTimer * 60).isMultiple(of: 4) {
            let spark = SKShapeNode(ellipseOf: CGSize(width: 20, height: 5.5))
            spark.strokeColor = Self.goldBright
            spark.fillColor = .clear
            spark.lineWidth = 1.8
            spark.position = CGPoint(x: worldPos.x, y: worldPos.y - controller.size.height * 0.5)
            if MotionEffectsPolicy.attachTransient(spark, to: parent) {
                spark.run(.sequence([.group([.scaleX(to: 2.0, y: 1.25, duration: 0.22), .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
            }
            for side: CGFloat in [-1, 1] {
                let tick = SKSpriteNode(color: .white, size: CGSize(width: 4, height: 1.5))
                tick.position = CGPoint(x: worldPos.x + side * 6, y: worldPos.y - controller.size.height * 0.5 + 2)
                tick.zRotation = side * 0.45
                if MotionEffectsPolicy.attachTransient(tick, to: parent) {
                    tick.run(.sequence([.group([.moveBy(x: side * 18, y: 6, duration: 0.18), .fadeOut(withDuration: 0.18)]), .removeFromParent()]))
                }
            }
        }
    }

    private func updateUmbrella(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        sleeveHi: UIColor,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 14.0)) * 1.1
        let isGliding = !controller.isOnFloor && controller.velocity.y < 0 && !controller.isFastFalling
        let isRising = !controller.isOnFloor && controller.velocity.y > 40

        let targetHand: CGPoint
        let targetRot: CGFloat
        let pose: AbilitySpriteArt.UmbrellaPose

        if controller.isSliding {
            targetHand = CGPoint(x: -5.5, y: 3.5)
            targetRot = 0.94
            pose = .rising
        } else if isGliding {
            let sway = reduced ? 0 : CGFloat(sin(rigTime * 5.2)) * 0.08
            targetHand = CGPoint(x: 5.8, y: 14.2)
            targetRot = 0.05 + sway
            pose = .glide
        } else if isRising {
            targetHand = CGPoint(x: 6.5, y: 12.5)
            targetRot = -0.10
            pose = .rising
        } else {
            targetHand = CGPoint(x: 7.0, y: 11.0 + bob)
            targetRot = -0.14 + (reduced ? 0 : CGFloat(sin(rigTime * 7.0)) * 0.04)
            pose = .open
        }

        // Smooth damped interpolation for fluid organic umbrella inertia.
        let lerp = reduced ? CGFloat(1.0) : min(1.0, CGFloat(dt * 18.0))
        smoothUmbrellaHand.x += (targetHand.x - smoothUmbrellaHand.x) * lerp
        smoothUmbrellaHand.y += (targetHand.y - smoothUmbrellaHand.y) * lerp
        smoothUmbrellaRot += (targetRot - smoothUmbrellaRot) * lerp

        let umbTex = AbilitySpriteArt.umbrella(pose: pose)
        umbrellaArm.pose(shoulder: shoulder, handTarget: smoothUmbrellaHand, bendDown: true, sleeveColor: sleeve, hiColor: sleeveHi)
        umbrellaSprite.texture = umbTex
        umbrellaSprite.size = umbTex.size()
        umbrellaPivot.position = smoothUmbrellaHand
        umbrellaPivot.zRotation = smoothUmbrellaRot

        // Shed crisp upward air-curl wisps & deflecting mist drops off the canopy rim while gliding.
        if isGliding && !reduced, let parent {
            windTimer += dt
            if windTimer >= 0.085 {
                windTimer = 0
                let side: CGFloat = Bool.random() ? -1 : 1
                let wisp = SKShapeNode(rect: CGRect(x: -1, y: -5, width: 2, height: 10), cornerRadius: 1)
                wisp.fillColor = .white.withAlphaComponent(0.75)
                wisp.strokeColor = .clear
                wisp.position = CGPoint(x: worldPos.x + side * 16, y: worldPos.y + 28)
                if MotionEffectsPolicy.attachTransient(wisp, to: parent) {
                    wisp.run(.sequence([.group([.moveBy(x: -6, y: 18, duration: 0.24), .fadeOut(withDuration: 0.24)]), .removeFromParent()]))
                }
                let drop = SKSpriteNode(color: UIColor(red: 0.78, green: 0.92, blue: 1.0, alpha: 0.85), size: CGSize(width: 2, height: 3))
                drop.position = CGPoint(x: worldPos.x + side * CGFloat.random(in: 8...18), y: worldPos.y + 38)
                if MotionEffectsPolicy.attachTransient(drop, to: parent) {
                    drop.run(.sequence([.group([.moveBy(x: side * 10 - 6, y: 6, duration: 0.16), .fadeOut(withDuration: 0.16)]), .removeFromParent()]))
                }
            }
        }
    }

    private func updateTripleJumpWings(
        controller: PlayerController,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let charges = max(0, min(2, controller.airJumpsRemaining))
        let flapT = flapTimer > 0 ? CGFloat(flapTimer / 0.30) : 0
        let pose: AbilitySpriteArt.WingPose
        if flapT > 0.55 {
            pose = .down
        } else if flapT > 0.12 {
            pose = .up
        } else {
            pose = controller.isOnFloor ? .neutral : (controller.velocity.y > 0 ? .up : .down)
        }
        let wTex = AbilitySpriteArt.wing(pose: pose)
        wingSprite.texture = wTex
        wingSprite.size = CGSize(width: wTex.size().width * 1.2, height: wTex.size().height * 1.2)
        wingUnderSprite.texture = wTex
        wingUnderSprite.size = wTex.size()

        let baseScale: CGFloat = charges == 2 ? 1.08 : (charges == 1 ? 0.88 : 0.62)
        let targetRot: CGFloat = (controller.isOnFloor ? -0.18 : 0.12) - (reduced ? 0 : sin(flapT * .pi) * 0.45)
        let lerp = reduced ? CGFloat(1.0) : min(1.0, CGFloat(dt * 16.0))
        smoothWingRot += (targetRot - smoothWingRot) * lerp
        let flutter = reduced ? 0 : CGFloat(sin(rigTime * (controller.isOnFloor ? 12.0 : 9.0))) * 0.06

        wingSprite.setScale(baseScale + flapT * 0.18)
        wingSprite.zRotation = smoothWingRot + flutter
        wingSprite.alpha = charges == 0 ? 0.48 : (charges == 1 ? 0.84 : 1.0)

        wingUnderSprite.setScale(baseScale * 0.88 + flapT * 0.12)
        wingUnderSprite.zRotation = smoothWingRot - 0.18 - flutter
        wingUnderSprite.alpha = charges >= 2 ? 0.72 : (charges == 1 ? 0.42 : 0.16)

        for (i, gem) in wingGems.enumerated() {
            let lit = i < charges
            gem.fillColor = lit ? Self.goldBright : UIColor(white: 0.32, alpha: 0.55)
            gem.alpha = lit ? 1.0 : 0.45
        }

        // Crisp teal/gold mosaic feather burst on every mid-air flap!
        if pendingFeatherBurst {
            pendingFeatherBurst = false
            if !reduced, let parent {
                for i in 0..<5 {
                    let f = SKShapeNode(ellipseOf: CGSize(width: 5.5, height: 2.2))
                    f.fillColor = i.isMultiple(of: 2) ? Self.teal : Self.goldBright
                    f.strokeColor = Self.ink
                    f.lineWidth = 0.6
                    f.position = CGPoint(x: worldPos.x - 6, y: worldPos.y + CGFloat.random(in: 3...13))
                    if MotionEffectsPolicy.attachTransient(f, to: parent) {
                        let move = SKAction.moveBy(x: -CGFloat.random(in: 16...32), y: -CGFloat.random(in: 8...22), duration: 0.36)
                        move.timingMode = .easeOut
                        f.run(.sequence([.group([move, .rotate(byAngle: CGFloat.random(in: -3...3), duration: 0.36), .fadeOut(withDuration: 0.36)]), .removeFromParent()]))
                    }
                }
            }
        }
    }

    private func updateBriefcase(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        sleeveHi: UIColor,
        reduced: Bool,
        dt: TimeInterval
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 15.0)) * 0.9
        let strikeT: CGFloat = blockTimer > 0 ? CGFloat(blockTimer / (blockIsBig ? 0.34 : 0.25)) : 0
        let thrust = reduced ? 0 : sin(strikeT * .pi)

        let baseHand: CGPoint
        let targetRot: CGFloat
        if controller.isSliding {
            baseHand = CGPoint(x: 8.5, y: 1.0)
            targetRot = 0.26
        } else if !controller.isOnFloor {
            baseHand = CGPoint(x: 10.2, y: 7.8)
            targetRot = -0.10
        } else {
            baseHand = CGPoint(x: 9.5, y: 5.8 + bob)
            targetRot = -0.05
        }

        let lerp = reduced ? CGFloat(1.0) : min(1.0, CGFloat(dt * 18.0))
        smoothBriefcaseRot += ((targetRot + thrust * (blockIsBig ? 0.38 : 0.24)) - smoothBriefcaseRot) * lerp

        let hand = CGPoint(x: baseHand.x + thrust * (blockIsBig ? 8.0 : 5.0), y: baseHand.y + thrust * 1.6)
        briefcaseArm.pose(shoulder: shoulder, handTarget: hand, bendDown: true, sleeveColor: sleeve, hiColor: sleeveHi)

        briefcasePivot.position = hand
        briefcasePivot.zRotation = smoothBriefcaseRot
        briefcaseSprite.setScale(1.0 + thrust * (blockIsBig ? 0.32 : 0.16))

        let pulse = reduced ? 0 : CGFloat(sin(rigTime * 8.0)) * 0.15
        briefcaseBuckler.strokeColor = strikeT > 0.2 ? .white : Self.brass
        briefcaseBuckler.alpha = strikeT > 0.2 ? 1.0 : (0.74 + pulse)
        briefcaseBuckler.setScale(1.0 + thrust * 0.42)
        briefcaseBucklerInner.alpha = strikeT > 0.2 ? 1.0 : (0.55 + pulse)
        briefcaseBucklerInner.setScale(1.0 + thrust * 0.42)
    }

    private func updateMagnet(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        sleeveHi: UIColor,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 14.0)) * 0.8
        let hand = controller.isSliding
            ? CGPoint(x: 7.2, y: 1.8)
            : CGPoint(x: 8.8, y: 7.8 + bob)

        magnetArm.pose(shoulder: shoulder, handTarget: hand, bendDown: true, sleeveColor: sleeve, hiColor: sleeveHi)
        magnetPivot.position = hand
        magnetPivot.zRotation = controller.isSliding ? 0.22 : -0.04

        magnetSparks.isHidden = !reduced && sin(rigTime * 30.0) < -0.15
        for (i, arc) in magnetArcs.enumerated() {
            if reduced {
                arc.setScale(1.0)
                arc.alpha = 0.58 - CGFloat(i) * 0.12
            } else {
                let phase = (rigTime * 2.2 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let inward = CGFloat(1.0 - phase)
                arc.setScale(0.68 + inward * 0.65)
                arc.alpha = sin(CGFloat(phase) * .pi) * 0.88
            }
        }

        // Ambient inward-pulled gold glint motes so the magnet unmistakably reads as pulling wealth in.
        if !reduced, let parent {
            particleTimer += dt
            if particleTimer >= 0.16 {
                particleTimer = 0
                let offsetY = CGFloat.random(in: -14...14)
                let mote = SKShapeNode(path: Self.diamondPath(radius: 2.0))
                mote.fillColor = Self.goldBright
                mote.strokeColor = Self.magnetCyan
                mote.lineWidth = 0.7
                mote.position = CGPoint(x: worldPos.x + 36, y: worldPos.y + offsetY)
                if MotionEffectsPolicy.attachTransient(mote, to: parent) {
                    let pull = SKAction.move(to: CGPoint(x: worldPos.x + 16, y: worldPos.y + (controller.isSliding ? 2 : 8)), duration: 0.22)
                    pull.timingMode = .easeIn
                    mote.run(.sequence([.group([pull, .scale(to: 0.35, duration: 0.22), .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
                }
            }
        }
    }

    private func updateRush(
        controller: PlayerController,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let flutter = reduced ? 0 : CGFloat(sin(rigTime * 36.0))
        rushConeOuter.alpha = reduced ? 0.78 : (0.72 + flutter * 0.22)
        rushConeOuter.position = CGPoint(x: flutter * 0.9, y: controller.isSliding ? -3.5 : 0)
        rushConeCore.position = rushConeOuter.position

        let baseTopY: CGFloat = controller.isSliding ? 4.5 : 13.5
        let topWave = CGMutablePath()
        topWave.move(to: CGPoint(x: -1, y: baseTopY))
        topWave.addQuadCurve(
            to: CGPoint(x: -28 - abs(flutter) * 5, y: baseTopY + 1.5 + flutter * 2.8),
            control: CGPoint(x: -14, y: baseTopY + 3.0 - flutter * 1.8)
        )
        rushRibbonTop.path = topWave

        let midY: CGFloat = controller.isSliding ? 1.5 : 8.0
        let midWave = CGMutablePath()
        midWave.move(to: CGPoint(x: -2, y: midY))
        midWave.addQuadCurve(
            to: CGPoint(x: -24 - abs(flutter) * 4, y: midY - flutter * 2.4),
            control: CGPoint(x: -12, y: midY + 1.5 + flutter * 1.4)
        )
        rushRibbonMid.path = midWave

        let botY: CGFloat = controller.isSliding ? -1.5 : 2.5
        let botWave = CGMutablePath()
        botWave.move(to: CGPoint(x: -2, y: botY))
        botWave.addQuadCurve(
            to: CGPoint(x: -20 - abs(flutter) * 3, y: botY - 1.2 - flutter * 2.0),
            control: CGPoint(x: -10, y: botY - 2.0 + flutter * 1.2)
        )
        rushRibbonBot.path = botWave

        rushHeelFlare.isHidden = !controller.isOnFloor
        rushHeelFlare.alpha = reduced ? 0.78 : (0.68 + flutter * 0.28)

        if !reduced, let parent {
            rushFlameTimer += dt
            if rushFlameTimer >= 0.048 {
                rushFlameTimer = 0
                let len = CGFloat.random(in: 16...30)
                let streak = SKShapeNode(rect: CGRect(x: -len, y: -1.1, width: len, height: 2.2), cornerRadius: 1.1)
                streak.fillColor = (Bool.random() ? Self.rushOrange : Self.goldBright).withAlphaComponent(0.90)
                streak.strokeColor = .clear
                streak.position = CGPoint(x: worldPos.x - 8, y: worldPos.y + CGFloat.random(in: -5...16))
                streak.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(streak, to: parent) {
                    streak.run(.sequence([
                        .group([.moveBy(x: -42, y: 0, duration: 0.19), .fadeOut(withDuration: 0.19)]),
                        .removeFromParent()
                    ]))
                }
            }
        }
    }

    // MARK: - Helpers

    private static func sleevePalette(for outfitStage: Int) -> (UIColor, UIColor) {
        switch outfitStage {
        case 0...2: return (coatSleeve, coatHighlight)
        case 3:     return (shirtSleeve, .white)
        default:    return (skinTone, UIColor(red: 1.0, green: 0.90, blue: 0.80, alpha: 1))
        }
    }

    private static func solveElbow(from a: CGPoint, to b: CGPoint, bendDown: Bool) -> CGPoint {
        let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
        let dx = b.x - a.x
        let dy = b.y - a.y
        let dist = max(0.01, (dx * dx + dy * dy).squareRoot())
        let nx = -dy / dist
        let ny = dx / dist
        let bend: CGFloat = min(2.4, dist * 0.28) * (bendDown ? -1.0 : 1.0)
        return CGPoint(x: mid.x + nx * bend, y: mid.y + ny * bend)
    }

    private static func starPath(outer: CGFloat, inner: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<8 {
            let a = CGFloat(i) * (.pi / 4.0)
            let r = i.isMultiple(of: 2) ? outer : inner
            let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private static func diamondPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addLine(to: CGPoint(x: radius * 0.78, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -radius))
        path.addLine(to: CGPoint(x: -radius * 0.78, y: 0))
        path.closeSubpath()
        return path
    }
}
