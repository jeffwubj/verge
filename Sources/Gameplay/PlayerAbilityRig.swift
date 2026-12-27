import CoreGraphics
import SpriteKit
import UIKit

/// Integrated, body-anchored visual gear and animations for every `RunAbility`.
///
/// Instead of floating detached icons next to the runner in world space, each rig
/// mounts directly inside `PlayerNode`'s local coordinate space (feet at `y = -9`,
/// shoulder around `(3, 3.5)`), adapts its sleeve color to the runner's current
/// `outfitStage`, and animates with running stride, jumping, gliding, sliding,
/// spring bounces, triple-jump flaps, and briefcase guard blocks.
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

    private static let ink = UIColor(red: 0.08, green: 0.07, blue: 0.11, alpha: 0.94)
    private static let coatSleeve = UIColor(red: 196.0 / 255.0, green: 174.0 / 255.0, blue: 138.0 / 255.0, alpha: 1)
    private static let coatHighlight = UIColor(red: 222.0 / 255.0, green: 204.0 / 255.0, blue: 172.0 / 255.0, alpha: 1)
    private static let shirtSleeve = UIColor(red: 234.0 / 255.0, green: 238.0 / 255.0, blue: 244.0 / 255.0, alpha: 1)
    private static let skinTone = UIColor(red: 232.0 / 255.0, green: 198.0 / 255.0, blue: 174.0 / 255.0, alpha: 1)
    private static let brass = UIColor(red: 1.00, green: 0.82, blue: 0.34, alpha: 1)
    private static let goldBright = UIColor(red: 1.00, green: 0.92, blue: 0.54, alpha: 1)
    private static let steel = UIColor(red: 0.82, green: 0.86, blue: 0.92, alpha: 1)
    private static let leather = UIColor(red: 0.44, green: 0.27, blue: 0.16, alpha: 1)
    private static let leatherLight = UIColor(red: 0.62, green: 0.40, blue: 0.24, alpha: 1)
    private static let leatherDark = UIColor(red: 0.25, green: 0.15, blue: 0.09, alpha: 1)
    private static let umbrellaNavy = UIColor(red: 0.18, green: 0.26, blue: 0.46, alpha: 1)
    private static let umbrellaNavyLight = UIColor(red: 0.34, green: 0.46, blue: 0.72, alpha: 1)
    private static let umbrellaCrimson = UIColor(red: 0.86, green: 0.22, blue: 0.26, alpha: 1)
    private static let springRed = UIColor(red: 0.93, green: 0.26, blue: 0.28, alpha: 1)
    private static let teal = UIColor(red: 0.20, green: 0.85, blue: 0.90, alpha: 1)
    private static let magnetCyan = UIColor(red: 0.34, green: 0.95, blue: 1.00, alpha: 1)
    private static let rushOrange = UIColor(red: 1.00, green: 0.52, blue: 0.14, alpha: 1)
    private static let violet = UIColor(red: 0.82, green: 0.44, blue: 1.00, alpha: 1)
    private static let slowBlue = UIColor(red: 0.56, green: 0.88, blue: 1.00, alpha: 1)

    // MARK: - State

    public private(set) var activeAbility: RunAbility?
    private var rigTime: TimeInterval = 0
    private var springBounceTimer: TimeInterval = 0
    private var flapTimer: TimeInterval = 0
    private var blockTimer: TimeInterval = 0
    private var blockIsBig: Bool = false
    private var slowEchoTimer: TimeInterval = 0
    private var sparkleTimer: TimeInterval = 0
    private var rushFlameTimer: TimeInterval = 0

    // Sub-rigs
    private let growRoot = SKNode()
    private let growCrown = SKShapeNode()
    private let growPlow = SKShapeNode()

    private let shrinkRoot = SKNode()
    private let shrinkMotes: [SKShapeNode]

    private let slowRoot = SKNode()
    private let slowDial = SKShapeNode()
    private let slowHand = SKShapeNode()

    private let springRoot = SKNode()
    private let frontSpring = SKNode()
    private let backSpring = SKNode()
    private let frontCoil = SKShapeNode()
    private let backCoil = SKShapeNode()

    private let umbrellaRoot = SKNode()
    private let umbrellaArm = SKShapeNode()
    private let umbrellaHand = SKShapeNode(circleOfRadius: 1.35)
    private let umbrellaPivot = SKNode()
    private let umbrellaCanopy = SKNode()
    private let umbrellaWind = SKShapeNode()

    private let wingRoot = SKNode()
    private let upperWing = SKShapeNode()
    private let lowerWing = SKShapeNode()
    private let wingAnklePips: [SKShapeNode]

    private let briefcaseRoot = SKNode()
    private let briefcaseArm = SKShapeNode()
    private let briefcaseHand = SKShapeNode(circleOfRadius: 1.35)
    private let briefcasePivot = SKNode()
    private let briefcaseBody = SKNode()
    private let briefcaseBuckler = SKShapeNode()

    private let magnetRoot = SKNode()
    private let magnetArm = SKShapeNode()
    private let magnetHand = SKShapeNode(circleOfRadius: 1.25)
    private let magnetPivot = SKNode()
    private let magnetArcs: [SKShapeNode]
    private let magnetSparks = SKShapeNode()

    private let rushRoot = SKNode()
    private let rushCone = SKShapeNode()
    private let rushRibbonTop = SKShapeNode()
    private let rushRibbonBottom = SKShapeNode()
    private let rushHeelFlare = SKShapeNode()

    // MARK: - Init

    public override init() {
        self.shrinkMotes = (0..<3).map { i in
            let mote = SKShapeNode(circleOfRadius: i == 0 ? 1.8 : 1.25)
            mote.fillColor = i == 0 ? Self.goldBright : Self.violet
            mote.strokeColor = .white
            mote.lineWidth = 0.6
            return mote
        }
        self.wingAnklePips = (0..<2).map { _ in
            let pip = SKShapeNode(circleOfRadius: 1.6)
            pip.fillColor = Self.goldBright
            pip.strokeColor = Self.ink
            pip.lineWidth = 0.8
            return pip
        }
        self.magnetArcs = (0..<3).map { _ in
            let arc = SKShapeNode()
            arc.strokeColor = Self.magnetCyan
            arc.fillColor = .clear
            arc.lineWidth = 1.35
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
        slowEchoTimer = 0
        sparkleTimer = 0
        rushFlameTimer = 0
        hideAll()
    }

    /// Plays the coil compression & overshoot snap when the runner bounces on spring shoes.
    public func triggerSpringBounce() {
        springBounceTimer = 0.34
    }

    /// Plays the wing flap burst on double/triple jump.
    public func triggerTripleJumpFlap() {
        flapTimer = 0.28
    }

    /// Plays the forward shield-bash punch when the briefcase blocks a hit or repels the boss.
    public func triggerBriefcaseBlock(big: Bool = false) {
        blockTimer = big ? 0.32 : 0.24
        blockIsBig = big
    }

    /// Clones and ejects the held briefcase when the guard ends so it visually tumbles away.
    public func ejectBriefcase(into parent: SKNode, from playerNode: SKNode) {
        let detached = SKNode()
        detached.name = "ability.briefcaseEjected"
        detached.position = parent.convert(briefcasePivot.position, from: self)
        detached.zPosition = playerNode.zPosition + 1.5
        let copy = buildBriefcaseGraphic()
        copy.name = "ability.briefcaseEjected"
        detached.addChild(copy)
        MotionEffectsPolicy.markTransient(detached)
        parent.addChild(detached)

        let fade = SKAction.fadeOut(withDuration: 0.32)
        let exit: SKAction = MotionEffectsPolicy.prefersReducedMotion
            ? fade
            : .group([
                fade,
                .moveBy(x: -34, y: 26, duration: 0.32),
                .rotate(byAngle: 2.2, duration: 0.32)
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
        }
        guard let ability else { return }

        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let safeDt = max(0, dt)
        rigTime += safeDt
        springBounceTimer = max(0, springBounceTimer - safeDt)
        flapTimer = max(0, flapTimer - safeDt)
        blockTimer = max(0, blockTimer - safeDt)

        let sleeve = Self.sleeveColor(for: outfitStage)
        let shoulder = controller.isSliding
            ? CGPoint(x: 1.5, y: 0.5)
            : CGPoint(x: 3.0, y: 3.6)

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
            updateSpringShoes(controller: controller, reduced: reduced)
        case .umbrellaGlide:
            umbrellaRoot.isHidden = false
            updateUmbrella(controller: controller, shoulder: shoulder, sleeve: sleeve, reduced: reduced)
        case .tripleJump:
            wingRoot.isHidden = false
            updateTripleJumpWings(controller: controller, reduced: reduced)
        case .briefcaseGuard:
            briefcaseRoot.isHidden = false
            updateBriefcase(controller: controller, shoulder: shoulder, sleeve: sleeve, reduced: reduced)
        case .magnet:
            magnetRoot.isHidden = false
            updateMagnet(controller: controller, shoulder: shoulder, sleeve: sleeve, reduced: reduced)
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

    // 1. GROW (New York): Crisp power headband/crown + slide plow + heavy stomp shockwave dust.
    private func buildGrowRig() {
        growRoot.name = NodeName.grow
        growRoot.zPosition = 0.6

        let crownPath = CGMutablePath()
        crownPath.move(to: CGPoint(x: -5.5, y: 0))
        crownPath.addLine(to: CGPoint(x: -3.2, y: 3.6))
        crownPath.addLine(to: CGPoint(x: 0, y: 1.8))
        crownPath.addLine(to: CGPoint(x: 3.2, y: 4.0))
        crownPath.addLine(to: CGPoint(x: 5.5, y: 0.4))
        growCrown.path = crownPath
        growCrown.strokeColor = Self.goldBright
        growCrown.fillColor = UIColor(red: 1.0, green: 0.72, blue: 0.24, alpha: 0.42)
        growCrown.lineWidth = 1.5
        growCrown.lineJoin = .round
        growCrown.position = CGPoint(x: 2.0, y: 11.2)
        growRoot.addChild(growCrown)

        let plowPath = CGMutablePath()
        plowPath.move(to: CGPoint(x: 6, y: 6))
        plowPath.addQuadCurve(to: CGPoint(x: 14.5, y: -1), control: CGPoint(x: 13.5, y: 4.5))
        plowPath.addQuadCurve(to: CGPoint(x: 7, y: -8), control: CGPoint(x: 13.5, y: -6))
        growPlow.path = plowPath
        growPlow.strokeColor = Self.goldBright
        growPlow.fillColor = UIColor(red: 1.0, green: 0.76, blue: 0.28, alpha: 0.36)
        growPlow.lineWidth = 1.6
        growPlow.lineCap = .round
        growPlow.isHidden = true
        growRoot.addChild(growPlow)

        addChild(growRoot)
    }

    // 2. SHRINK (Tokyo): Crisp violet potion sparkles & orbiting alchemy motes.
    private func buildShrinkRig() {
        shrinkRoot.name = NodeName.shrink
        shrinkRoot.zPosition = 0.7
        for mote in shrinkMotes {
            shrinkRoot.addChild(mote)
        }
        addChild(shrinkRoot)
    }

    // 3. SLOW MOTION (Los Angeles): Cinematic rotating film-clock halo & hand.
    private func buildSlowMotionRig() {
        slowRoot.name = NodeName.slowMotion
        slowRoot.zPosition = -0.45

        let dialPath = CGMutablePath()
        for i in 0..<12 {
            let angle = CGFloat(i) * (.pi / 6.0)
            let r0: CGFloat = i.isMultiple(of: 3) ? 14.2 : 15.6
            let r1: CGFloat = 17.6
            dialPath.move(to: CGPoint(x: cos(angle) * r0, y: sin(angle) * r0))
            dialPath.addLine(to: CGPoint(x: cos(angle) * r1, y: sin(angle) * r1))
        }
        slowDial.path = dialPath
        slowDial.strokeColor = Self.slowBlue.withAlphaComponent(0.78)
        slowDial.lineWidth = 1.4
        slowDial.lineCap = .round
        slowDial.position = CGPoint(x: 1.0, y: 1.5)
        slowRoot.addChild(slowDial)

        let handPath = CGMutablePath()
        handPath.move(to: .zero)
        handPath.addLine(to: CGPoint(x: 0, y: 13.5))
        slowHand.path = handPath
        slowHand.strokeColor = .white
        slowHand.lineWidth = 1.5
        slowHand.lineCap = .round
        slowHand.position = CGPoint(x: 1.0, y: 1.5)
        slowRoot.addChild(slowHand)

        addChild(slowRoot)
    }

    // 4. SPRING SHOES (San Francisco): Articulated coiled steel springs + red sneaker sole pads.
    private func buildSpringShoesRig() {
        springRoot.name = NodeName.springShoes
        springRoot.zPosition = 0.8

        func makeSpringLeg(coil: SKShapeNode, isFront: Bool) -> SKNode {
            let leg = SKNode()
            let pad = SKShapeNode(rect: CGRect(x: -4.2, y: -1.4, width: 8.8, height: 2.8), cornerRadius: 1.2)
            pad.fillColor = isFront ? Self.springRed : Self.springRed.withAlphaComponent(0.84)
            pad.strokeColor = Self.ink
            pad.lineWidth = 1.0
            leg.addChild(pad)

            let stripe = SKShapeNode(rect: CGRect(x: -3.2, y: -0.9, width: 6.4, height: 1.0))
            stripe.fillColor = .white
            stripe.strokeColor = .clear
            pad.addChild(stripe)

            coil.path = Self.springCoilPath(height: 6.2, width: 3.4)
            coil.strokeColor = isFront ? Self.steel : Self.steel.withAlphaComponent(0.82)
            coil.lineWidth = 1.45
            coil.lineCap = .round
            coil.lineJoin = .round
            coil.position = CGPoint(x: 0, y: -1.2)
            leg.addChild(coil)

            let footPlate = SKShapeNode(rect: CGRect(x: -3.8, y: -8.6, width: 7.6, height: 2.0), cornerRadius: 0.9)
            footPlate.name = "spring.footPlate"
            footPlate.fillColor = Self.brass
            footPlate.strokeColor = Self.ink
            footPlate.lineWidth = 0.9
            leg.addChild(footPlate)
            return leg
        }

        let front = makeSpringLeg(coil: frontCoil, isFront: true)
        let back = makeSpringLeg(coil: backCoil, isFront: false)
        back.zPosition = -0.2
        frontSpring.addChild(front)
        backSpring.addChild(back)
        springRoot.addChild(backSpring)
        springRoot.addChild(frontSpring)
        addChild(springRoot)
    }

    // 5. UMBRELLA GLIDE (London): Jointed arm + brass J-hook handle + steel shaft + navy scalloped canopy.
    private func buildUmbrellaRig() {
        umbrellaRoot.name = NodeName.umbrellaGlide
        umbrellaRoot.zPosition = 1.1

        umbrellaArm.lineWidth = 2.6
        umbrellaArm.lineCap = .round
        umbrellaArm.lineJoin = .round
        umbrellaRoot.addChild(umbrellaArm)

        umbrellaHand.fillColor = Self.skinTone
        umbrellaHand.strokeColor = Self.ink
        umbrellaHand.lineWidth = 0.7
        umbrellaHand.zPosition = 0.2
        umbrellaRoot.addChild(umbrellaHand)

        // Brass J-hook handle attached right at the pivot (inside the runner's hand).
        let hookPath = CGMutablePath()
        hookPath.move(to: CGPoint(x: 0, y: 1.8))
        hookPath.addLine(to: CGPoint(x: 0, y: -1.6))
        hookPath.addArc(center: CGPoint(x: -1.9, y: -1.6), radius: 1.9, startAngle: 0, endAngle: .pi, clockwise: true)
        let hook = SKShapeNode(path: hookPath)
        hook.strokeColor = Self.brass
        hook.fillColor = .clear
        hook.lineWidth = 1.6
        hook.lineCap = .round
        umbrellaPivot.addChild(hook)

        // Steel shaft going cleanly from hand up into the domed canopy.
        let shaft = SKShapeNode(rect: CGRect(x: -0.75, y: 1.4, width: 1.5, height: 18.5))
        shaft.fillColor = Self.steel
        shaft.strokeColor = Self.ink
        shaft.lineWidth = 0.55
        umbrellaPivot.addChild(shaft)

        // Canopy centered at top of shaft.
        umbrellaCanopy.position = CGPoint(x: 0, y: 19.6)
        let canopyPath = CGMutablePath()
        canopyPath.move(to: CGPoint(x: -17.5, y: 0))
        canopyPath.addQuadCurve(to: CGPoint(x: 17.5, y: 0), control: CGPoint(x: 0, y: 21.0))
        canopyPath.addQuadCurve(to: CGPoint(x: 8.8, y: 0), control: CGPoint(x: 13.0, y: 3.6))
        canopyPath.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: 4.4, y: 3.6))
        canopyPath.addQuadCurve(to: CGPoint(x: -8.8, y: 0), control: CGPoint(x: -4.4, y: 3.6))
        canopyPath.addQuadCurve(to: CGPoint(x: -17.5, y: 0), control: CGPoint(x: -13.0, y: 3.6))
        canopyPath.closeSubpath()

        let dome = SKShapeNode(path: canopyPath)
        dome.fillColor = Self.umbrellaNavy
        dome.strokeColor = Self.ink
        dome.lineWidth = 1.3
        umbrellaCanopy.addChild(dome)

        // Highlighted center gore panel for classic London brolly read.
        let gorePath = CGMutablePath()
        gorePath.move(to: CGPoint(x: -7.8, y: 1.2))
        gorePath.addQuadCurve(to: CGPoint(x: 0, y: 10.6), control: CGPoint(x: -5.4, y: 8.8))
        gorePath.addQuadCurve(to: CGPoint(x: 7.8, y: 1.2), control: CGPoint(x: 5.4, y: 8.8))
        gorePath.addQuadCurve(to: CGPoint(x: 0, y: 1.4), control: CGPoint(x: 3.5, y: 3.2))
        gorePath.addQuadCurve(to: CGPoint(x: -7.8, y: 1.2), control: CGPoint(x: -3.5, y: 3.2))
        gorePath.closeSubpath()
        let gore = SKShapeNode(path: gorePath)
        gore.fillColor = Self.umbrellaNavyLight
        gore.strokeColor = .clear
        umbrellaCanopy.addChild(gore)

        // Crisp crimson-gold trim arcs along canopy scalloped rim.
        let trimPath = CGMutablePath()
        trimPath.move(to: CGPoint(x: -16.8, y: 0.6))
        trimPath.addQuadCurve(to: CGPoint(x: -8.8, y: 0.6), control: CGPoint(x: -12.8, y: 3.8))
        trimPath.addQuadCurve(to: CGPoint(x: 0, y: 0.6), control: CGPoint(x: -4.4, y: 3.8))
        trimPath.addQuadCurve(to: CGPoint(x: 8.8, y: 0.6), control: CGPoint(x: 4.4, y: 3.8))
        trimPath.addQuadCurve(to: CGPoint(x: 16.8, y: 0.6), control: CGPoint(x: 12.8, y: 3.8))
        let trim = SKShapeNode(path: trimPath)
        trim.strokeColor = Self.umbrellaCrimson
        trim.fillColor = .clear
        trim.lineWidth = 1.4
        umbrellaCanopy.addChild(trim)

        // Top brass ferrule tip.
        let tip = SKShapeNode(rect: CGRect(x: -0.9, y: 10.2, width: 1.8, height: 3.2), cornerRadius: 0.6)
        tip.fillColor = Self.brass
        tip.strokeColor = Self.ink
        tip.lineWidth = 0.7
        umbrellaCanopy.addChild(tip)

        // Subtle upward wind slipstream ticks shown while actively gliding.
        let windPath = CGMutablePath()
        windPath.move(to: CGPoint(x: -19, y: -3))
        windPath.addLine(to: CGPoint(x: -22, y: -9))
        windPath.move(to: CGPoint(x: 19, y: -3))
        windPath.addLine(to: CGPoint(x: 22, y: -9))
        umbrellaWind.path = windPath
        umbrellaWind.strokeColor = .white.withAlphaComponent(0.75)
        umbrellaWind.lineWidth = 1.2
        umbrellaWind.lineCap = .round
        umbrellaWind.isHidden = true
        umbrellaCanopy.addChild(umbrellaWind)

        umbrellaPivot.addChild(umbrellaCanopy)
        umbrellaRoot.addChild(umbrellaPivot)
        addChild(umbrellaRoot)
    }

    // 6. TRIPLE JUMP (Barcelona): Layered teal-gold mosaic wings + live charge pips at ankles.
    private func buildTripleJumpRig() {
        wingRoot.name = NodeName.tripleJump
        wingRoot.zPosition = -0.35

        let upperPath = CGMutablePath()
        upperPath.move(to: CGPoint(x: 0, y: 0))
        upperPath.addQuadCurve(to: CGPoint(x: -22, y: 14), control: CGPoint(x: -12, y: 15))
        upperPath.addQuadCurve(to: CGPoint(x: -14, y: 5), control: CGPoint(x: -20, y: 8))
        upperPath.addQuadCurve(to: CGPoint(x: -18, y: 2), control: CGPoint(x: -17, y: 2.5))
        upperPath.addQuadCurve(to: CGPoint(x: 0, y: -3.5), control: CGPoint(x: -9, y: -2))
        upperPath.closeSubpath()
        upperWing.path = upperPath
        upperWing.fillColor = Self.teal.withAlphaComponent(0.90)
        upperWing.strokeColor = Self.ink
        upperWing.lineWidth = 1.15
        upperWing.position = CGPoint(x: -1.5, y: 4.5)
        wingRoot.addChild(upperWing)

        let lowerPath = CGMutablePath()
        lowerPath.move(to: CGPoint(x: -1, y: -1.0))
        lowerPath.addQuadCurve(to: CGPoint(x: -16, y: 7), control: CGPoint(x: -10, y: 9))
        lowerPath.addQuadCurve(to: CGPoint(x: -11, y: -2), control: CGPoint(x: -14, y: 1))
        lowerPath.closeSubpath()
        lowerWing.path = lowerPath
        lowerWing.fillColor = Self.goldBright.withAlphaComponent(0.92)
        lowerWing.strokeColor = Self.ink
        lowerWing.lineWidth = 0.9
        lowerWing.position = CGPoint(x: -1.2, y: 2.8)
        wingRoot.addChild(lowerWing)

        for (idx, pip) in wingAnklePips.enumerated() {
            pip.position = CGPoint(x: idx == 0 ? -4.5 : 1.5, y: -6.5)
            wingRoot.addChild(pip)
        }
        addChild(wingRoot)
    }

    // 7. BRIEFCASE GUARD (Beijing): Jointed shield-arm + armored executive briefcase + energy buckler.
    private func buildBriefcaseRig() {
        briefcaseRoot.name = NodeName.briefcaseGuard
        briefcaseRoot.zPosition = 1.05

        briefcaseArm.lineWidth = 2.6
        briefcaseArm.lineCap = .round
        briefcaseArm.lineJoin = .round
        briefcaseRoot.addChild(briefcaseArm)

        briefcaseHand.fillColor = Self.skinTone
        briefcaseHand.strokeColor = Self.ink
        briefcaseHand.lineWidth = 0.7
        briefcaseHand.zPosition = 0.25
        briefcaseRoot.addChild(briefcaseHand)

        briefcaseBody.addChild(buildBriefcaseGraphic())
        briefcasePivot.addChild(briefcaseBody)

        // Forward curved energy buckler arc hugging the front edge of the briefcase.
        let bucklerPath = CGMutablePath()
        bucklerPath.move(to: CGPoint(x: 4.5, y: 10.5))
        bucklerPath.addQuadCurve(to: CGPoint(x: 4.5, y: -11.5), control: CGPoint(x: 13.8, y: -0.5))
        briefcaseBuckler.path = bucklerPath
        briefcaseBuckler.strokeColor = Self.goldBright
        briefcaseBuckler.fillColor = .clear
        briefcaseBuckler.lineWidth = 2.4
        briefcaseBuckler.lineCap = .round
        briefcaseBuckler.glowWidth = 1.2
        briefcasePivot.addChild(briefcaseBuckler)

        briefcaseRoot.addChild(briefcasePivot)
        addChild(briefcaseRoot)
    }

    private func buildBriefcaseGraphic() -> SKNode {
        let node = SKNode()

        // Leather handle arched right into the runner's grip at (0, 0).
        let handlePath = CGMutablePath()
        handlePath.move(to: CGPoint(x: -2.4, y: 0))
        handlePath.addLine(to: CGPoint(x: -2.4, y: 2.2))
        handlePath.addLine(to: CGPoint(x: 2.4, y: 2.2))
        handlePath.addLine(to: CGPoint(x: 2.4, y: 0))
        let handle = SKShapeNode(path: handlePath)
        handle.strokeColor = Self.leatherDark
        handle.fillColor = .clear
        handle.lineWidth = 1.6
        handle.lineJoin = .round
        handle.position = CGPoint(x: 0.5, y: -2.2)
        node.addChild(handle)

        // Main armored chestnut leather case body.
        let body = SKShapeNode(rect: CGRect(x: -6.5, y: -10.5, width: 14.5, height: 11.2), cornerRadius: 1.6)
        body.fillColor = Self.leather
        body.strokeColor = Self.ink
        body.lineWidth = 1.25
        node.addChild(body)

        // Upper lid bevel highlight.
        let lid = SKShapeNode(rect: CGRect(x: -5.4, y: -4.2, width: 12.3, height: 3.9), cornerRadius: 0.8)
        lid.fillColor = Self.leatherLight
        lid.strokeColor = Self.leatherDark
        lid.lineWidth = 0.7
        node.addChild(lid)

        // Brass corner bumper plates on the forward (right) face.
        let topCorner = SKShapeNode(rect: CGRect(x: 5.5, y: -1.4, width: 2.5, height: 2.2), cornerRadius: 0.4)
        topCorner.fillColor = Self.brass
        topCorner.strokeColor = .clear
        node.addChild(topCorner)

        let botCorner = SKShapeNode(rect: CGRect(x: 5.5, y: -10.5, width: 2.5, height: 2.2), cornerRadius: 0.4)
        botCorner.fillColor = Self.brass
        botCorner.strokeColor = .clear
        node.addChild(botCorner)

        // Twin gold clasps.
        for x: CGFloat in [-3.4, 2.8] {
            let clasp = SKShapeNode(rect: CGRect(x: x, y: -5.4, width: 1.9, height: 2.2), cornerRadius: 0.3)
            clasp.fillColor = Self.goldBright
            clasp.strokeColor = Self.ink
            clasp.lineWidth = 0.5
            node.addChild(clasp)
        }
        return node
    }

    // 8. MAGNET (Shanghai): Arm-held crimson/silver horseshoe magnet + pulsing pull arcs.
    private func buildMagnetRig() {
        magnetRoot.name = NodeName.magnet
        magnetRoot.zPosition = 1.0

        magnetArm.lineWidth = 2.5
        magnetArm.lineCap = .round
        magnetRoot.addChild(magnetArm)

        magnetHand.fillColor = Self.skinTone
        magnetHand.strokeColor = Self.ink
        magnetHand.lineWidth = 0.65
        magnetHand.zPosition = 0.2
        magnetRoot.addChild(magnetHand)

        // Classic horseshoe magnet pointing forward toward incoming dollars.
        let uPath = CGMutablePath()
        uPath.move(to: CGPoint(x: 6.2, y: 4.5))
        uPath.addLine(to: CGPoint(x: 1.0, y: 4.5))
        uPath.addArc(center: CGPoint(x: 1.0, y: 0), radius: 4.5, startAngle: .pi * 0.5, endAngle: .pi * 1.5, clockwise: false)
        uPath.addLine(to: CGPoint(x: 6.2, y: -4.5))
        let magnetBody = SKShapeNode(path: uPath)
        magnetBody.strokeColor = Self.springRed
        magnetBody.fillColor = .clear
        magnetBody.lineWidth = 3.2
        magnetBody.lineCap = .butt
        magnetPivot.addChild(magnetBody)

        let outline = SKShapeNode(path: uPath)
        outline.strokeColor = Self.ink
        outline.fillColor = .clear
        outline.lineWidth = 4.6
        outline.zPosition = -0.1
        magnetPivot.addChild(outline)

        // Silver pole tips.
        for y: CGFloat in [4.5, -4.5] {
            let tip = SKShapeNode(rect: CGRect(x: 4.6, y: y - 1.7, width: 3.1, height: 3.4), cornerRadius: 0.4)
            tip.fillColor = Self.steel
            tip.strokeColor = Self.ink
            tip.lineWidth = 0.7
            magnetPivot.addChild(tip)
        }

        // Electric arc sparks between the poles.
        let sparkPath = CGMutablePath()
        sparkPath.move(to: CGPoint(x: 7.4, y: 3.2))
        sparkPath.addLine(to: CGPoint(x: 9.0, y: 1.0))
        sparkPath.addLine(to: CGPoint(x: 7.2, y: -0.6))
        sparkPath.addLine(to: CGPoint(x: 8.6, y: -3.0))
        magnetSparks.path = sparkPath
        magnetSparks.strokeColor = Self.goldBright
        magnetSparks.lineWidth = 1.2
        magnetSparks.lineCap = .round
        magnetPivot.addChild(magnetSparks)

        // Three curved magnetic attraction waves pulling inward from ahead.
        for (i, arc) in magnetArcs.enumerated() {
            let r = CGFloat(10 + i * 5)
            let p = CGMutablePath()
            p.addArc(center: CGPoint(x: 6, y: 0), radius: r, startAngle: -0.78, endAngle: 0.78, clockwise: false)
            arc.path = p
            magnetPivot.addChild(arc)
        }

        magnetRoot.addChild(magnetPivot)
        addChild(magnetRoot)
    }

    // 9. RUSH (Bangkok): Sleek aerodynamic fiery nose-cone + twin swept-back flame ribbons + heel flare.
    private func buildRushRig() {
        rushRoot.name = NodeName.rush
        rushRoot.zPosition = 0.9

        let conePath = CGMutablePath()
        conePath.move(to: CGPoint(x: -4, y: 11.5))
        conePath.addQuadCurve(to: CGPoint(x: 16.5, y: 1.5), control: CGPoint(x: 12.5, y: 9.5))
        conePath.addQuadCurve(to: CGPoint(x: -3, y: -8.5), control: CGPoint(x: 13.5, y: -6.5))
        rushCone.path = conePath
        rushCone.strokeColor = Self.goldBright.withAlphaComponent(0.88)
        rushCone.fillColor = .clear
        rushCone.lineWidth = 1.9
        rushCone.lineCap = .round
        rushCone.glowWidth = 1.2
        rushRoot.addChild(rushCone)

        rushRibbonTop.strokeColor = Self.rushOrange
        rushRibbonTop.fillColor = .clear
        rushRibbonTop.lineWidth = 2.4
        rushRibbonTop.lineCap = .round
        rushRibbonTop.zPosition = -0.3
        rushRoot.addChild(rushRibbonTop)

        rushRibbonBottom.strokeColor = Self.goldBright
        rushRibbonBottom.fillColor = .clear
        rushRibbonBottom.lineWidth = 1.8
        rushRibbonBottom.lineCap = .round
        rushRibbonBottom.zPosition = -0.3
        rushRoot.addChild(rushRibbonBottom)

        let flarePath = CGMutablePath()
        flarePath.move(to: CGPoint(x: -3, y: -7.5))
        flarePath.addLine(to: CGPoint(x: -13, y: -5.5))
        flarePath.addLine(to: CGPoint(x: -8.5, y: -8.5))
        flarePath.addLine(to: CGPoint(x: -16, y: -9.5))
        rushHeelFlare.path = flarePath
        rushHeelFlare.strokeColor = Self.rushOrange
        rushHeelFlare.fillColor = .clear
        rushHeelFlare.lineWidth = 2.0
        rushHeelFlare.lineCap = .round
        rushHeelFlare.zPosition = -0.2
        rushRoot.addChild(rushHeelFlare)

        addChild(rushRoot)
    }

    // MARK: - Per-Ability Animation Updates

    private func updateGrow(
        controller: PlayerController,
        reduced: Bool,
        dt: TimeInterval,
        parent: SKNode?,
        worldPos: CGPoint
    ) {
        let pulse = reduced ? 0 : CGFloat(sin(rigTime * 10.0))
        growCrown.position = CGPoint(
            x: controller.isSliding ? 0.5 : 2.0,
            y: (controller.isSliding ? 5.2 : 11.2) + pulse * 0.6
        )
        growCrown.setScale(1.0 + pulse * 0.05)
        growPlow.isHidden = !controller.isSliding

        // Heavy footstep stomp shockwave ring + billowing dust clouds directly at the giant's feet.
        if controller.isOnFloor && !reduced, let parent {
            sparkleTimer += dt
            if sparkleTimer >= 0.16 {
                sparkleTimer = 0
                let feetY = worldPos.y - controller.size.height * 0.5
                let origin = CGPoint(x: worldPos.x - 1, y: feetY + 1)

                // Expanding flat shockwave ring on the roof surface.
                let ring = SKShapeNode(ellipseOf: CGSize(width: 24, height: 7))
                ring.strokeColor = Self.goldBright
                ring.fillColor = UIColor(red: 1.0, green: 0.84, blue: 0.42, alpha: 0.35)
                ring.lineWidth = 2.0
                ring.position = origin
                ring.zPosition = 2.5
                if MotionEffectsPolicy.attachTransient(ring, to: parent) {
                    let expand = SKAction.scaleX(to: 2.35, y: 1.35, duration: 0.28)
                    expand.timingMode = .easeOut
                    ring.run(.sequence([.group([expand, .fadeOut(withDuration: 0.28)]), .removeFromParent()]))
                }

                // Billowing dust puffs kicking out left and right from each stomp.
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
        for (i, mote) in shrinkMotes.enumerated() {
            let angle = (reduced ? 0 : CGFloat(rigTime * 4.5)) + CGFloat(i) * (2.0 * .pi / 3.0)
            let radius: CGFloat = controller.isSliding ? 11.5 : 13.5
            mote.position = CGPoint(
                x: cos(angle) * radius,
                y: 2.0 + sin(angle) * (radius * 0.72)
            )
            mote.alpha = reduced ? 0.85 : (0.65 + 0.35 * sin(angle))
        }
        if !reduced, let parent {
            sparkleTimer += dt
            if sparkleTimer >= 0.11 {
                sparkleTimer = 0
                let dot = SKShapeNode(circleOfRadius: 1.6)
                dot.fillColor = Self.violet.withAlphaComponent(0.8)
                dot.strokeColor = .clear
                dot.position = CGPoint(x: worldPos.x - 4, y: worldPos.y + CGFloat.random(in: -3...5))
                if MotionEffectsPolicy.attachTransient(dot, to: parent) {
                    dot.run(.sequence([
                        .group([.moveBy(x: -16, y: CGFloat.random(in: -2...8), duration: 0.28), .fadeOut(withDuration: 0.28)]),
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
        if reduced {
            slowDial.zRotation = 0
            slowHand.zRotation = -.pi * 0.25
        } else {
            slowDial.zRotation = CGFloat(rigTime * 0.55)
            slowHand.zRotation = -CGFloat(rigTime * 2.2)
            slowEchoTimer += dt
            if slowEchoTimer >= 0.12, let parent, let tex = sprite.texture {
                slowEchoTimer = 0
                let ghost = SKSpriteNode(texture: tex, color: Self.slowBlue, size: sprite.size)
                ghost.position = CGPoint(x: worldPos.x - 1, y: worldPos.y + sprite.position.y)
                ghost.xScale = sprite.xScale
                ghost.yScale = sprite.yScale
                ghost.zRotation = sprite.zRotation
                ghost.colorBlendFactor = 0.78
                ghost.alpha = 0.38
                ghost.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(ghost, to: parent) {
                    ghost.run(.sequence([
                        .group([.moveBy(x: -12, y: 0, duration: 0.32), .fadeOut(withDuration: 0.32)]),
                        .removeFromParent()
                    ]))
                }
            }
        }
    }

    private func updateSpringShoes(controller: PlayerController, reduced: Bool) {
        let bounceT: CGFloat = springBounceTimer > 0 ? CGFloat(springBounceTimer / 0.34) : 0
        let bounceStretch: CGFloat = reduced ? 0 : sin(bounceT * .pi) * 0.55

        if controller.isSliding {
            frontSpring.position = CGPoint(x: 8.5, y: -6.2)
            frontSpring.zRotation = 1.25
            backSpring.position = CGPoint(x: -2.0, y: -6.2)
            backSpring.zRotation = 1.25
            frontCoil.yScale = 0.72
            backCoil.yScale = 0.72
            return
        }

        if controller.isOnFloor {
            let phase = reduced ? 0.2 : CGFloat(rigTime * 16.0)
            let swing = sin(phase) * 4.2
            let frontCompress = 0.78 + max(0, cos(phase)) * 0.22
            let backCompress = 0.78 + max(0, -cos(phase)) * 0.22

            frontSpring.position = CGPoint(x: 1.5 + swing, y: -8.2 + (1.0 - frontCompress) * 3.0)
            frontSpring.zRotation = -swing * 0.05
            frontCoil.yScale = frontCompress

            backSpring.position = CGPoint(x: 1.5 - swing, y: -8.2 + (1.0 - backCompress) * 3.0)
            backSpring.zRotation = swing * 0.05
            backCoil.yScale = backCompress
        } else {
            let tilt = max(-0.22, min(0.28, -controller.velocity.y / 1100.0))
            let ext = 1.0 + bounceStretch
            frontSpring.position = CGPoint(x: 4.0, y: -7.5)
            frontSpring.zRotation = tilt + 0.14
            frontCoil.yScale = ext

            backSpring.position = CGPoint(x: -3.5, y: -7.8)
            backSpring.zRotation = tilt - 0.18
            backCoil.yScale = ext * 0.94
        }
    }

    private func updateUmbrella(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        reduced: Bool
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 14.0)) * 1.1
        let isGliding = !controller.isOnFloor && controller.velocity.y < 0 && !controller.isFastFalling
        let isRising = !controller.isOnFloor && controller.velocity.y > 40

        let hand: CGPoint
        let pivotRot: CGFloat
        let canopyScaleX: CGFloat
        let canopyScaleY: CGFloat

        if controller.isSliding {
            hand = CGPoint(x: -6.0, y: 2.0)
            pivotRot = 0.92
            canopyScaleX = 0.88
            canopyScaleY = 0.92
        } else if isGliding {
            let sway = reduced ? 0 : CGFloat(sin(rigTime * 5.2)) * 0.08
            hand = CGPoint(x: 4.5, y: 9.2)
            pivotRot = 0.06 + sway
            canopyScaleX = 1.16
            canopyScaleY = 0.96
        } else if isRising {
            hand = CGPoint(x: 5.5, y: 7.4)
            pivotRot = -0.10
            canopyScaleX = 0.80
            canopyScaleY = 1.08
        } else {
            hand = CGPoint(x: 6.2, y: 5.4 + bob)
            pivotRot = -0.14 + (reduced ? 0 : CGFloat(sin(rigTime * 7.0)) * 0.04)
            canopyScaleX = 0.96
            canopyScaleY = 1.0
        }

        umbrellaArm.path = Self.armPath(from: shoulder, to: hand)
        umbrellaArm.strokeColor = sleeve
        umbrellaHand.position = hand
        umbrellaPivot.position = hand
        umbrellaPivot.zRotation = pivotRot
        umbrellaCanopy.xScale = canopyScaleX
        umbrellaCanopy.yScale = canopyScaleY
        umbrellaWind.isHidden = !isGliding || reduced
    }

    private func updateTripleJumpWings(controller: PlayerController, reduced: Bool) {
        let charges = max(0, min(2, controller.airJumpsRemaining))
        let flapT = flapTimer > 0 ? CGFloat(flapTimer / 0.28) : 0
        let flapAngle = reduced ? 0 : sin(flapT * .pi) * 0.65
        let idleFlutter = reduced ? 0 : CGFloat(sin(rigTime * (controller.isOnFloor ? 12.0 : 9.0))) * 0.08

        let baseScale: CGFloat = charges == 2 ? 1.05 : (charges == 1 ? 0.82 : 0.56)
        let alpha: CGFloat = charges == 0 ? 0.42 : (charges == 1 ? 0.78 : 1.0)

        upperWing.xScale = baseScale + flapT * 0.22
        upperWing.yScale = baseScale + flapT * 0.16
        upperWing.zRotation = (controller.isOnFloor ? -0.22 : 0.16) - flapAngle + idleFlutter
        upperWing.alpha = alpha

        lowerWing.xScale = baseScale * 0.96 + flapT * 0.16
        lowerWing.yScale = baseScale * 0.96 + flapT * 0.12
        lowerWing.zRotation = (controller.isOnFloor ? -0.32 : 0.02) - flapAngle * 0.7 - idleFlutter
        lowerWing.alpha = charges >= 2 ? 0.95 : (charges == 1 ? 0.55 : 0.20)

        for (i, pip) in wingAnklePips.enumerated() {
            let lit = i < charges
            pip.fillColor = lit ? Self.goldBright : UIColor(white: 0.35, alpha: 0.5)
            pip.alpha = lit ? 1.0 : 0.4
        }
    }

    private func updateBriefcase(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        reduced: Bool
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 15.0)) * 0.9
        let strikeT: CGFloat = blockTimer > 0 ? CGFloat(blockTimer / (blockIsBig ? 0.32 : 0.24)) : 0
        let thrust = reduced ? 0 : sin(strikeT * .pi)

        let baseHand: CGPoint
        let baseRot: CGFloat
        if controller.isSliding {
            baseHand = CGPoint(x: 9.5, y: -1.8)
            baseRot = 0.28
        } else if !controller.isOnFloor {
            baseHand = CGPoint(x: 10.6, y: 4.8)
            baseRot = -0.10
        } else {
            baseHand = CGPoint(x: 10.2, y: 3.4 + bob)
            baseRot = -0.06
        }

        let hand = CGPoint(x: baseHand.x + thrust * (blockIsBig ? 7.5 : 4.8), y: baseHand.y + thrust * 1.4)
        briefcaseArm.path = Self.armPath(from: shoulder, to: hand)
        briefcaseArm.strokeColor = sleeve
        briefcaseHand.position = hand

        briefcasePivot.position = hand
        briefcasePivot.zRotation = baseRot + thrust * (blockIsBig ? 0.42 : 0.26)
        let s: CGFloat = 1.0 + thrust * (blockIsBig ? 0.34 : 0.18)
        briefcaseBody.setScale(s)

        let pulse = reduced ? 0 : CGFloat(sin(rigTime * 8.0)) * 0.14
        briefcaseBuckler.strokeColor = strikeT > 0.2 ? .white : Self.goldBright
        briefcaseBuckler.alpha = strikeT > 0.2 ? 1.0 : (0.72 + pulse)
        briefcaseBuckler.setScale(1.0 + thrust * 0.45)
    }

    private func updateMagnet(
        controller: PlayerController,
        shoulder: CGPoint,
        sleeve: UIColor,
        reduced: Bool
    ) {
        let bob = (reduced || !controller.isOnFloor) ? 0 : CGFloat(sin(rigTime * 14.0)) * 0.8
        let hand = controller.isSliding
            ? CGPoint(x: 7.5, y: -0.5)
            : CGPoint(x: 8.6, y: 3.2 + bob)

        magnetArm.path = Self.armPath(from: shoulder, to: hand)
        magnetArm.strokeColor = sleeve
        magnetHand.position = hand
        magnetPivot.position = hand
        magnetPivot.zRotation = controller.isSliding ? 0.22 : -0.04

        magnetSparks.isHidden = !reduced && sin(rigTime * 28.0) < -0.2
        for (i, arc) in magnetArcs.enumerated() {
            if reduced {
                arc.setScale(1.0)
                arc.alpha = 0.58 - CGFloat(i) * 0.12
            } else {
                // Reverse wave phase so rings visibly sweep INWARD toward the magnet!
                let phase = (rigTime * 2.2 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let inward = CGFloat(1.0 - phase)
                arc.setScale(0.70 + inward * 0.62)
                arc.alpha = sin(CGFloat(phase) * .pi) * 0.85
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
        let flutter = reduced ? 0 : CGFloat(sin(rigTime * 34.0))
        rushCone.alpha = reduced ? 0.72 : (0.72 + flutter * 0.20)
        rushCone.position = CGPoint(x: flutter * 0.8, y: controller.isSliding ? -3.5 : 0)

        let topWave = CGMutablePath()
        topWave.move(to: CGPoint(x: -1, y: controller.isSliding ? 2 : 7))
        topWave.addQuadCurve(
            to: CGPoint(x: -24 - abs(flutter) * 4, y: (controller.isSliding ? 3 : 8.5) + flutter * 2.2),
            control: CGPoint(x: -12, y: (controller.isSliding ? 4 : 10) - flutter * 1.4)
        )
        rushRibbonTop.path = topWave

        let botWave = CGMutablePath()
        botWave.move(to: CGPoint(x: -2, y: controller.isSliding ? -3 : 0.5))
        botWave.addQuadCurve(
            to: CGPoint(x: -20 - abs(flutter) * 3, y: (controller.isSliding ? -4 : -1.0) - flutter * 2.0),
            control: CGPoint(x: -10, y: (controller.isSliding ? -2 : 1.5) + flutter * 1.2)
        )
        rushRibbonBottom.path = botWave

        rushHeelFlare.isHidden = !controller.isOnFloor
        rushHeelFlare.alpha = reduced ? 0.75 : (0.65 + flutter * 0.30)

        if !reduced, let parent {
            rushFlameTimer += dt
            if rushFlameTimer >= 0.055 {
                rushFlameTimer = 0
                let len = CGFloat.random(in: 14...26)
                let streak = SKShapeNode(rect: CGRect(x: -len, y: -1, width: len, height: 2), cornerRadius: 1)
                streak.fillColor = Bool.random() ? Self.rushOrange.withAlphaComponent(0.85) : Self.goldBright.withAlphaComponent(0.85)
                streak.strokeColor = .clear
                streak.position = CGPoint(x: worldPos.x - 8, y: worldPos.y + CGFloat.random(in: -7...9))
                streak.zPosition = -0.5
                if MotionEffectsPolicy.attachTransient(streak, to: parent) {
                    streak.run(.sequence([
                        .group([.moveBy(x: -36, y: 0, duration: 0.20), .fadeOut(withDuration: 0.20)]),
                        .removeFromParent()
                    ]))
                }
            }
        }
    }

    // MARK: - Helpers

    private static func sleeveColor(for outfitStage: Int) -> UIColor {
        switch outfitStage {
        case 0...2: return coatSleeve
        case 3: return shirtSleeve
        default: return skinTone
        }
    }

    private static func armPath(from shoulder: CGPoint, to hand: CGPoint) -> CGPath {
        let mid = CGPoint(
            x: (shoulder.x + hand.x) * 0.5 - 0.8,
            y: (shoulder.y + hand.y) * 0.5 - 1.6
        )
        let path = CGMutablePath()
        path.move(to: shoulder)
        path.addQuadCurve(to: hand, control: mid)
        return path
    }

    private static func springCoilPath(height: CGFloat, width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        let zigs = 4
        for i in 1...zigs {
            let y = -height * (CGFloat(i) / CGFloat(zigs))
            let x: CGFloat = (i == zigs) ? 0 : (i.isMultiple(of: 2) ? -width : width)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        return path
    }
}
