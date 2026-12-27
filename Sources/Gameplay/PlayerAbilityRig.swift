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
    private let growPlow = SKShapeNode()

    private let shrinkRoot = SKNode()

    private let slowRoot = SKNode()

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
    private let magnetArcs: [SKShapeNode]

    private let rushRoot = SKNode()

    // MARK: - Init

    public override init() {
        self.magnetArcs = (0..<2).map { _ in
            let arc = SKShapeNode()
            arc.strokeColor = Self.magnetCyan.withAlphaComponent(0.75)
            arc.fillColor = .clear
            arc.lineWidth = 1.0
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

    // 1. GROW (New York): Clean giant scale + stomp shockwaves + slide plow (no crown or ribbons).
    private func buildGrowRig() {
        growRoot.name = NodeName.grow
        growRoot.zPosition = 0.7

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

    // 2. SHRINK (Tokyo): Clean compact scale + subtle crisp horizontal micro-speed ticks (no fairy stars/ribbons/bubbles).
    private func buildShrinkRig() {
        shrinkRoot.name = NodeName.shrink
        shrinkRoot.zPosition = 0.75
        addChild(shrinkRoot)
    }

    // 3. SLOW MOTION (Los Angeles): Pure cinematic cool-blue motion afterimages (no floating clip-art pocket watch).
    private func buildSlowMotionRig() {
        slowRoot.name = NodeName.slowMotion
        slowRoot.zPosition = -0.35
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

    // 6. TRIPLE JUMP (Barcelona): Pair of crisp white feathered wings — one wing per extra air jump.
    private func buildTripleJumpRig() {
        wingRoot.name = NodeName.tripleJump
        wingRoot.zPosition = -0.32

        // Back (second air jump) wing — fans higher and slightly further back so both silhouettes read cleanly.
        wingUnderSprite.texture = AbilitySpriteArt.wing(pose: .neutral)
        wingUnderSprite.size = CGSize(width: 24, height: 16)
        wingUnderSprite.anchorPoint = CGPoint(x: 0.88, y: 0.25)
        wingUnderSprite.position = CGPoint(x: -5.0, y: 13.5)
        wingUnderSprite.zPosition = -0.1
        wingRoot.addChild(wingUnderSprite)

        // Front (first air jump) wing — attached right behind the runner's shoulder.
        wingSprite.texture = AbilitySpriteArt.wing(pose: .neutral)
        wingSprite.size = CGSize(width: 26, height: 17)
        wingSprite.anchorPoint = CGPoint(x: 0.88, y: 0.25)
        wingSprite.position = CGPoint(x: -1.5, y: 10.0)
        wingRoot.addChild(wingSprite)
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
        briefcaseBuckler.lineWidth = 2.4
        briefcaseBuckler.lineCap = .round
        briefcaseBuckler.glowWidth = 1.0
        briefcaseBuckler.isHidden = true
        briefcasePivot.addChild(briefcaseBuckler)

        briefcaseBucklerInner.path = bucklerPath
        briefcaseBucklerInner.strokeColor = .white
        briefcaseBucklerInner.fillColor = .clear
        briefcaseBucklerInner.lineWidth = 1.0
        briefcaseBucklerInner.lineCap = .round
        briefcaseBucklerInner.zPosition = 0.1
        briefcaseBucklerInner.isHidden = true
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

        for (i, arc) in magnetArcs.enumerated() {
            let r = CGFloat(9 + i * 5)
            let p = CGMutablePath()
            p.addArc(center: CGPoint(x: 11, y: 0), radius: r, startAngle: -0.62, endAngle: 0.62, clockwise: false)
            arc.path = p
            magnetPivot.addChild(arc)
        }

        magnetRoot.addChild(magnetPivot)
        addChild(magnetRoot)
    }

    // 9. RUSH (Bangkok): Crisp horizontal slipstream speed lines + grounded shoe sparks (no nose cone/ribbons/heel zigzag).
    private func buildRushRig() {
        rushRoot.name = NodeName.rush
        rushRoot.zPosition = 0.9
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
        growPlow.isHidden = !controller.isSliding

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
        // Subtle crisp violet speed wisps behind the compact runner (no fairy stars, ribbon, or bubbles).
        if !reduced, let parent {
            particleTimer += dt
            if particleTimer >= 0.14 {
                particleTimer = 0
                let len = CGFloat.random(in: 7...13)
                let tick = SKShapeNode(rect: CGRect(x: -len, y: -0.7, width: len, height: 1.4), cornerRadius: 0.7)
                tick.fillColor = Self.violet.withAlphaComponent(0.62)
                tick.strokeColor = .clear
                tick.position = CGPoint(x: worldPos.x - 5, y: worldPos.y + CGFloat.random(in: -3...6))
                tick.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(tick, to: parent) {
                    tick.run(.sequence([
                        .group([.moveBy(x: -18, y: 0, duration: 0.20), .fadeOut(withDuration: 0.20)]),
                        .removeFromParent()
                    ]))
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
        let charges = controller.isOnFloor
            ? RunAbility.tripleJump.airJumps
            : max(0, min(RunAbility.tripleJump.airJumps, controller.airJumpsRemaining))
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
        wingSprite.size = CGSize(width: wTex.size().width * 1.15, height: wTex.size().height * 1.15)
        wingUnderSprite.texture = wTex
        wingUnderSprite.size = CGSize(width: wTex.size().width * 1.02, height: wTex.size().height * 1.02)

        let targetRot: CGFloat = (controller.isOnFloor ? -0.06 : 0.18) - (reduced ? 0 : sin(flapT * .pi) * 0.52)
        let lerp = reduced ? CGFloat(1.0) : min(1.0, CGFloat(dt * 16.0))
        smoothWingRot += (targetRot - smoothWingRot) * lerp
        let flutter = reduced ? 0 : CGFloat(sin(rigTime * (controller.isOnFloor ? 10.0 : 8.5))) * 0.055

        // Each wing literally represents one extra mid-air jump:
        // 2 left = both wings bright & open; 1 left = back wing folded/dim; 0 left = both folded/dim.
        let frontActive = charges >= 1
        let backActive = charges >= 2

        wingSprite.setScale((frontActive ? 1.0 : 0.62) + flapT * 0.16)
        wingSprite.zRotation = (frontActive ? smoothWingRot + flutter : -0.68)
        wingSprite.alpha = frontActive ? 1.0 : 0.28

        wingUnderSprite.setScale((backActive ? 0.96 : 0.58) + flapT * 0.12)
        wingUnderSprite.zRotation = (backActive ? smoothWingRot + 0.22 - flutter : -0.78)
        wingUnderSprite.alpha = backActive ? 0.92 : 0.18

        // Crisp under-foot air-jump ring + clean white/gold feather puff on every mid-air flap.
        if pendingFeatherBurst {
            pendingFeatherBurst = false
            if !reduced, let parent {
                // Under-foot jump ring: unmistakable "air jump!" cue right where the runner kicks off.
                let ring = SKShapeNode(ellipseOf: CGSize(width: 14, height: 4.5))
                ring.strokeColor = .white
                ring.fillColor = Self.teal.withAlphaComponent(0.28)
                ring.lineWidth = 1.4
                ring.position = CGPoint(x: worldPos.x, y: worldPos.y - GameConfig.playerHeight * 0.44)
                if MotionEffectsPolicy.attachTransient(ring, to: parent) {
                    let expand = SKAction.scaleX(to: 2.2, y: 1.5, duration: 0.24)
                    expand.timingMode = .easeOut
                    ring.run(.sequence([
                        .group([expand, .moveBy(x: -6, y: -5, duration: 0.24), .fadeOut(withDuration: 0.24)]),
                        .removeFromParent()
                    ]))
                }

                // 3 crisp drifting wing feathers behind the shoulders.
                for i in 0..<3 {
                    let f = SKShapeNode(ellipseOf: CGSize(width: 6.0, height: 2.2))
                    f.fillColor = i == 1 ? Self.goldBright : .white
                    f.strokeColor = Self.ink
                    f.lineWidth = 0.6
                    f.position = CGPoint(x: worldPos.x - 8, y: worldPos.y + CGFloat(6 + i * 4))
                    if MotionEffectsPolicy.attachTransient(f, to: parent) {
                        let move = SKAction.moveBy(x: -CGFloat.random(in: 14...26), y: -CGFloat.random(in: 6...16), duration: 0.34)
                        move.timingMode = .easeOut
                        f.run(.sequence([
                            .group([move, .rotate(byAngle: CGFloat.random(in: -2.2...2.2), duration: 0.34), .fadeOut(withDuration: 0.34)]),
                            .removeFromParent()
                        ]))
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

        let showBuckler = strikeT > 0.04
        briefcaseBuckler.isHidden = !showBuckler
        briefcaseBucklerInner.isHidden = !showBuckler
        if showBuckler {
            briefcaseBuckler.strokeColor = strikeT > 0.25 ? .white : Self.brass
            briefcaseBuckler.alpha = min(1.0, strikeT * 1.35)
            briefcaseBuckler.setScale(1.0 + thrust * 0.42)
            briefcaseBucklerInner.alpha = min(1.0, strikeT * 1.1)
            briefcaseBucklerInner.setScale(1.0 + thrust * 0.42)
        }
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

        for (i, arc) in magnetArcs.enumerated() {
            if reduced {
                arc.setScale(1.0)
                arc.alpha = 0.45 - CGFloat(i) * 0.12
            } else {
                let phase = (rigTime * 2.0 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                let inward = CGFloat(1.0 - phase)
                arc.setScale(0.70 + inward * 0.55)
                arc.alpha = sin(CGFloat(phase) * .pi) * 0.65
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
        if !reduced, let parent {
            rushFlameTimer += dt
            if rushFlameTimer >= 0.055 {
                rushFlameTimer = 0
                let isWhite = Int(rigTime * 18).isMultiple(of: 2)
                let len = CGFloat.random(in: 14...28)
                let streak = SKShapeNode(rect: CGRect(x: -len, y: -0.75, width: len, height: 1.5), cornerRadius: 0.75)
                streak.fillColor = (isWhite ? UIColor.white : Self.rushOrange).withAlphaComponent(isWhite ? 0.78 : 0.82)
                streak.strokeColor = .clear
                streak.position = CGPoint(x: worldPos.x - 6, y: worldPos.y + CGFloat.random(in: -5...15))
                streak.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(streak, to: parent) {
                    streak.run(.sequence([
                        .group([.moveBy(x: -46, y: 0, duration: 0.16), .fadeOut(withDuration: 0.16)]),
                        .removeFromParent()
                    ]))
                }

                // Subtle ground spark behind the shoes while sprinting on rooftops.
                if controller.isOnFloor {
                    let spark = SKSpriteNode(color: Self.goldBright, size: CGSize(width: 4, height: 1.5))
                    spark.position = CGPoint(x: worldPos.x - 4, y: worldPos.y - controller.size.height * 0.5 + 1.5)
                    spark.zPosition = -0.4
                    if MotionEffectsPolicy.attachTransient(spark, to: parent) {
                        spark.run(.sequence([
                            .group([.moveBy(x: -22, y: CGFloat.random(in: 3...8), duration: 0.16), .fadeOut(withDuration: 0.16)]),
                            .removeFromParent()
                        ]))
                    }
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
