import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Roof pickups come in exactly two kinds: dollars, and the city's single ability item.
public enum RoofCollectibleKind: String, Equatable, CaseIterable {
    case money, ability
}

public struct RoofCollectible {
    public let id: UUID
    public let kind: RoofCollectibleKind
    public let itemIdentifier: String
    public let value: Int
    public var worldRect: CGRect
    public let node: SKNode
    public var collected: Bool

    public init(id: UUID = UUID(), kind: RoofCollectibleKind, itemIdentifier: String, value: Int, worldRect: CGRect, node: SKNode, collected: Bool = false) {
        self.id = id; self.kind = kind; self.itemIdentifier = itemIdentifier; self.value = value
        self.worldRect = worldRect; self.node = node; self.collected = collected
    }
}

public struct RoofCollectiblePlacement: Equatable {
    public let kind: RoofCollectibleKind
    public let itemIdentifier: String
    public let value: Int
    public let rect: CGRect
}

/// Pure deterministic planner used by the level builder and tests.
public enum RoofCollectiblePlanner {
    /// Pickup hitbox. The 16px art is drawn at 24pt inside a larger halo, so the box is generous.
    public static let itemSize: CGFloat = 22
    private static let edgeMargin: CGFloat = 72
    private static let obstacleClearance: CGFloat = 56
    private static let minimumClearRun: CGFloat = 140

    public static func itemIdentifier(city: GameCity, kind: RoofCollectibleKind) -> String {
        let cityName = city.rawValue.lowercased()
        return "\(cityName)-\(kind.rawValue)"
    }

    /// Every ordinary roof pickup is dollars. `city` only names the item for telemetry.
    public static func plan(seed: UInt64, chunkRect: CGRect, roofY: CGFloat, obstacles: [CGRect], city: GameCity, featured: Bool = false) -> RoofCollectiblePlacement? {
        // A reward is a breather, so leave obstacle combinations entirely clear.
        guard chunkRect.width >= edgeMargin * 2 + minimumClearRun,
              obstacles.count <= 1,
              abs(chunkRect.maxY - roofY) < 1 else { return nil }
        var state = seed == 0 ? 1 : seed
        func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
        let kind = RoofCollectibleKind.money
        var clearRuns: [ClosedRange<CGFloat>] = [
            (chunkRect.minX + edgeMargin)...(chunkRect.maxX - edgeMargin)
        ]
        for obstacle in obstacles {
            let blocked = (obstacle.minX - obstacleClearance)...(obstacle.maxX + obstacleClearance)
            clearRuns = clearRuns.flatMap { run -> [ClosedRange<CGFloat>] in
                if blocked.upperBound <= run.lowerBound || blocked.lowerBound >= run.upperBound { return [run] }
                var pieces: [ClosedRange<CGFloat>] = []
                if blocked.lowerBound > run.lowerBound { pieces.append(run.lowerBound...blocked.lowerBound) }
                if blocked.upperBound < run.upperBound { pieces.append(blocked.upperBound...run.upperBound) }
                return pieces
            }
        }
        guard let safest = clearRuns
            .filter({ $0.upperBound - $0.lowerBound >= minimumClearRun })
            .max(by: { ($0.upperBound - $0.lowerBound) < ($1.upperBound - $1.lowerBound) }) else { return nil }
        let jitter = (CGFloat(next() % 10_001) / 10_000 - 0.5) * min(32, safest.upperBound - safest.lowerBound - minimumClearRun)
        let x = (safest.lowerBound + safest.upperBound) * 0.5 + jitter
        // Bottom sits two points above the walkable surface: visible as a reward and
        // collected by a runner who stays on the ground.
        let rect = CGRect(x: x - itemSize * 0.5, y: roofY + 2, width: itemSize, height: itemSize)
        return RoofCollectiblePlacement(kind: kind, itemIdentifier: itemIdentifier(city: city, kind: kind), value: featured ? 4 : 1, rect: rect)
    }

    /// Moves a dollar toward the runner while the magnet ability is active. Returns true while pulling.
    @discardableResult
    public static func pull(_ collectible: inout RoofCollectible, toward target: CGPoint, dt: TimeInterval) -> Bool {
        guard !collectible.collected, collectible.kind == .money else { return false }
        let center = CGPoint(x: collectible.worldRect.midX, y: collectible.worldRect.midY)
        let dx = target.x - center.x
        let dy = target.y - center.y
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance > 1, distance <= RunAbility.magnetRadius else { return false }
        let step = min(distance, RunAbility.magnetPullSpeed * CGFloat(dt))
        let offset = CGPoint(x: dx / distance * step, y: dy / distance * step)
        collectible.worldRect = collectible.worldRect.offsetBy(dx: offset.x, dy: offset.y)
        collectible.node.position = CGPoint(x: collectible.worldRect.midX, y: collectible.worldRect.midY)
        return true
    }

    public static func collect(_ collectible: inout RoofCollectible, playerRect: CGRect, previous: CGRect? = nil) -> Int? {
        guard !collectible.collected, PickupContact.intersects(collectible.worldRect, from: previous ?? playerRect, to: playerRect) else { return nil }
        collectible.collected = true
        collectible.node.isHidden = true
        return collectible.value
    }
}

/// Which ring a pickup wears. Gold means dollars; purple always means a city ability.
public enum PickupStyle {
    case dollars, ability

    var ring: UIColor {
        switch self {
        case .dollars: return UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1)
        case .ability: return UIColor(red: 0.80, green: 0.45, blue: 1, alpha: 1)
        }
    }

    var plate: UIColor {
        switch self {
        case .dollars: return UIColor(red: 0.10, green: 0.22, blue: 0.12, alpha: 0.82)
        case .ability: return UIColor(red: 0.20, green: 0.08, blue: 0.30, alpha: 0.85)
        }
    }
}

/// On-screen size of the 16px ability art. Dollars use their native 16px so the stack stays small.
public let pickupIconSize = CGSize(width: 24, height: 24)
public let dollarIconSize = CGSize(width: 16, height: 16)

/// A shared, high-contrast reward treatment across every city and weather theme:
/// a dark plate behind the icon so it separates from pale skies, and a thick bright ring.
@MainActor
public enum RoofCollectibleVisualBuilder {
    private static var haloCache: [String: SKTexture] = [:]

    static func haloTexture(_ style: PickupStyle) -> SKTexture {
        let key = style == .dollars ? "dollars" : "ability"
        if let cached = haloCache[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let side: CGFloat = 48
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { renderer in
            let context = renderer.cgContext
            let ring = style.ring
            // Soft outer glow.
            for (radius, alpha) in [(23.0, 0.10), (20.5, 0.16), (18.0, 0.24)] {
                context.setFillColor(ring.withAlphaComponent(alpha).cgColor)
                context.fillEllipse(in: CGRect(x: 24 - radius, y: 24 - radius, width: radius * 2, height: radius * 2))
            }
            // Dark plate: contrast on light backgrounds where a pale ring disappears.
            context.setFillColor(style.plate.cgColor)
            context.fillEllipse(in: CGRect(x: 7, y: 7, width: 34, height: 34))
            // Thick ring with a dark outer edge.
            context.setStrokeColor(UIColor(white: 0.05, alpha: 0.7).cgColor)
            context.setLineWidth(5)
            context.strokeEllipse(in: CGRect(x: 7.5, y: 7.5, width: 33, height: 33))
            context.setStrokeColor(ring.cgColor)
            context.setLineWidth(3)
            context.strokeEllipse(in: CGRect(x: 7.5, y: 7.5, width: 33, height: 33))
            if style == .ability {
                // Four sparkle ticks mark ability items even for colour-blind players.
                context.setFillColor(UIColor.white.cgColor)
                context.fill(CGRect(x: 22, y: 0, width: 4, height: 5))
                context.fill(CGRect(x: 22, y: 43, width: 4, height: 5))
                context.fill(CGRect(x: 0, y: 22, width: 5, height: 4))
                context.fill(CGRect(x: 43, y: 22, width: 5, height: 4))
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        haloCache[key] = texture
        return texture
    }

    public static func make(texture: SKTexture?, at center: CGPoint, style: PickupStyle = .dollars) -> SKNode {
        let root = SKNode()
        root.name = style == .ability ? "reward.ability" : "reward.pickup"
        root.position = center
        root.zPosition = GameConfig.playerZ - 0.5

        // Dollars are the stack itself. A plate and gold ring made them look oversized.
        if style == .ability {
            decorate(root, groundGlow: true, style: style)
        }

        texture?.filteringMode = .nearest
        let iconSize = style == .ability ? pickupIconSize : dollarIconSize
        let icon = SKSpriteNode(texture: texture, color: .white, size: iconSize)
        icon.name = "reward.icon"
        icon.zPosition = 1
        root.addChild(icon)
        if style == .ability {
            if texture == nil {
                icon.isHidden = true
                let glyph = SKLabelNode(text: "✦")
                glyph.fontSize = 21
                glyph.verticalAlignmentMode = .center
                glyph.zPosition = 1
                root.addChild(glyph)
            }
            addAbilityBeacon(to: root)
        } else {
            addDollarGlint(to: root, icon: icon)
            if !MotionEffectsPolicy.prefersReducedMotion {
                icon.run(.repeatForever(.sequence([
                    .moveBy(x: 0, y: 1.5, duration: 0.5),
                    .moveBy(x: 0, y: -1.5, duration: 0.5)
                ])))
            }
        }
        return root
    }

    private static func addDollarGlint(to root: SKNode, icon: SKSpriteNode) {
        let reduced = MotionEffectsPolicy.prefersReducedMotion

        // Crisp 4-point specular glint near the top-right corner of the compact bill stack.
        let glint = SKShapeNode(path: sparkPath(radius: 3.4))
        glint.name = "reward.dollarGlint"
        glint.fillColor = .white
        glint.strokeColor = PickupStyle.dollars.ring
        glint.lineWidth = 0.6
        glint.position = CGPoint(x: 5.5, y: 5.0)
        glint.zPosition = 1.5
        glint.alpha = reduced ? 0.72 : 0.0
        icon.addChild(glint)

        guard !reduced else { return }

        // Crisp thin diagonal gleam sweep clipped visually within the compact 16x16 footprint.
        let gleamPath = CGMutablePath()
        gleamPath.move(to: CGPoint(x: -2.2, y: -4.2))
        gleamPath.addLine(to: CGPoint(x: 2.2, y: 4.2))
        let gleam = SKShapeNode(path: gleamPath)
        gleam.name = "reward.dollarGleam"
        gleam.strokeColor = UIColor(red: 1.0, green: 0.99, blue: 0.86, alpha: 0.92)
        gleam.lineWidth = 1.6
        gleam.lineCap = .round
        gleam.position = CGPoint(x: -5.5, y: 0)
        gleam.zPosition = 1.4
        gleam.alpha = 0
        icon.addChild(gleam)

        let sweep = SKAction.sequence([
            .wait(forDuration: 1.05),
            .moveTo(x: -5.5, duration: 0),
            .fadeAlpha(to: 0.88, duration: 0.06),
            .group([
                .moveTo(x: 5.5, duration: 0.24),
                .sequence([.wait(forDuration: 0.14), .fadeOut(withDuration: 0.10)])
            ]),
            .wait(forDuration: 0.85)
        ])
        gleam.run(.repeatForever(sweep))

        let twinkle = SKAction.sequence([
            .wait(forDuration: 1.22),
            .group([.scale(to: 1.18, duration: 0.14), .fadeAlpha(to: 0.98, duration: 0.14)]),
            .group([.scale(to: 0.45, duration: 0.22), .fadeOut(withDuration: 0.22)]),
            .wait(forDuration: 0.62)
        ])
        glint.setScale(0.5)
        glint.run(.repeatForever(twinkle))
    }

    private static func addAbilityBeacon(to root: SKNode) {
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let ringColor = PickupStyle.ability.ring

        let beacon = SKShapeNode(circleOfRadius: 24)
        beacon.name = "reward.abilityBeacon"
        beacon.strokeColor = ringColor
        beacon.fillColor = .clear
        beacon.lineWidth = 2.0
        beacon.alpha = 0.70
        beacon.zPosition = -0.6
        root.addChild(beacon)

        // Crisp rotating geometric diamond beacon around the icon plate.
        let diamond = SKShapeNode(path: diamondPath(radius: 21.5))
        diamond.name = "reward.abilityDiamond"
        diamond.strokeColor = UIColor(red: 0.94, green: 0.80, blue: 1.0, alpha: 0.88)
        diamond.fillColor = .clear
        diamond.lineWidth = 1.5
        diamond.zPosition = -0.3
        root.addChild(diamond)

        let glint = SKShapeNode(path: sparkPath(radius: 7.5))
        glint.name = "reward.abilityGlint"
        glint.fillColor = .white
        glint.strokeColor = ringColor
        glint.lineWidth = 1.0
        glint.position = CGPoint(x: 15, y: 15)
        glint.zPosition = 2
        root.addChild(glint)

        guard !reduced else { return }

        // Subtle floating energy motes gently orbiting / rising around the ability pickup.
        let moteSpecs: [(CGFloat, CGFloat, TimeInterval, CGFloat)] = [
            (-16, -6, 1.15, 2.6),
            (17, -9, 1.38, 2.2),
            (-12, 14, 1.02, 2.0)
        ]
        for (idx, spec) in moteSpecs.enumerated() {
            let mote = SKShapeNode(path: diamondPath(radius: spec.3))
            mote.name = "reward.abilityMote"
            mote.fillColor = idx == 0 ? .white : ringColor
            mote.strokeColor = UIColor(white: 0.08, alpha: 0.55)
            mote.lineWidth = 0.6
            mote.position = CGPoint(x: spec.0, y: spec.1)
            mote.zPosition = 1.8
            mote.alpha = 0.85
            root.addChild(mote)

            let rise = SKAction.moveBy(x: idx == 1 ? -3 : 3, y: 9, duration: spec.2 * 0.5)
            rise.timingMode = .easeInEaseOut
            let fall = SKAction.moveBy(x: idx == 1 ? 3 : -3, y: -9, duration: spec.2 * 0.5)
            fall.timingMode = .easeInEaseOut
            let pulse = SKAction.sequence([
                .fadeAlpha(to: 0.35, duration: spec.2 * 0.5),
                .fadeAlpha(to: 0.95, duration: spec.2 * 0.5)
            ])
            mote.run(.repeatForever(.group([.sequence([rise, fall]), pulse])))
        }

        beacon.run(.repeatForever(.sequence([
            .group([.scale(to: 1.52, duration: 0.86), .fadeOut(withDuration: 0.86)]),
            .scale(to: 0.94, duration: 0), .fadeAlpha(to: 0.72, duration: 0.16)
        ])))
        diamond.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 3.4)))
        glint.run(.repeatForever(.sequence([
            .group([.scale(to: 0.55, duration: 0.48), .rotate(byAngle: .pi / 4, duration: 0.48)]),
            .group([.scale(to: 1.20, duration: 0.50), .rotate(byAngle: .pi / 4, duration: 0.50)])
        ])))
    }

    private static func diamondPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addLine(to: CGPoint(x: radius, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -radius))
        path.addLine(to: CGPoint(x: -radius, y: 0))
        path.closeSubpath()
        return path
    }

    private static func sparkPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4
            let distance = index.isMultiple(of: 2) ? radius : radius * 0.30
            let point = CGPoint(x: cos(angle) * distance, y: sin(angle) * distance)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// A single local burst on contact, visible in both the run and its recording.
    static func playAbilityBurst(at point: CGPoint, in layer: SKNode) {
        let effect = SKNode()
        effect.name = "reward.abilityBurst"
        effect.position = point
        layer.addChild(effect)
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let tint = PickupStyle.ability.ring

        // Crisp white flash core star.
        let core = SKShapeNode(path: sparkPath(radius: 22))
        core.name = "reward.burstCore"
        core.fillColor = .white
        core.strokeColor = tint
        core.lineWidth = 2.4
        core.zPosition = 2
        effect.addChild(core)

        // Luminous shockwave ring.
        let shockRing = SKShapeNode(circleOfRadius: reduced ? 24 : 12)
        shockRing.name = "reward.burstRing"
        shockRing.strokeColor = tint
        shockRing.fillColor = .clear
        shockRing.lineWidth = 3.0
        shockRing.glowWidth = 1.5
        shockRing.zPosition = 1
        effect.addChild(shockRing)

        if reduced {
            core.run(.sequence([.wait(forDuration: 0.10), .fadeOut(withDuration: 0.22)]))
            shockRing.run(.fadeOut(withDuration: 0.28))
            effect.run(.sequence([.wait(forDuration: 0.34), .removeFromParent()]))
            return
        }

        // Crisp inner white ring echoing the outer violet shockwave.
        let innerRing = SKShapeNode(circleOfRadius: 9)
        innerRing.strokeColor = .white
        innerRing.fillColor = .clear
        innerRing.lineWidth = 1.8
        innerRing.zPosition = 1.5
        effect.addChild(innerRing)

        core.setScale(0.65)
        let corePop = SKAction.scale(to: 1.25, duration: 0.10)
        corePop.timingMode = .easeOut
        core.run(.sequence([corePop, .group([.scale(to: 0.35, duration: 0.24), .fadeOut(withDuration: 0.24)])]))

        let ringExpand = SKAction.scale(to: 3.4, duration: 0.34)
        ringExpand.timingMode = .easeOut
        shockRing.run(.group([ringExpand, .fadeOut(withDuration: 0.34)]))

        let innerExpand = SKAction.scale(to: 2.9, duration: 0.24)
        innerExpand.timingMode = .easeOut
        innerRing.run(.group([innerExpand, .fadeOut(withDuration: 0.24)]))

        // Sharp directional star streaks + alternating sparks shooting outward.
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4
            let isMajor = index.isMultiple(of: 2)

            let rayPath = CGMutablePath()
            let rayLength: CGFloat = isMajor ? 16 : 11
            rayPath.move(to: CGPoint(x: -rayLength * 0.4, y: 0))
            rayPath.addLine(to: CGPoint(x: rayLength * 0.6, y: 0))
            let streak = SKShapeNode(path: rayPath)
            streak.strokeColor = isMajor ? .white : tint
            streak.lineWidth = isMajor ? 2.4 : 1.6
            streak.lineCap = .round
            streak.zRotation = angle
            streak.position = CGPoint(x: cos(angle) * 10, y: sin(angle) * 10)
            streak.zPosition = 1.2
            effect.addChild(streak)

            let rayMove = SKAction.moveBy(x: cos(angle) * (isMajor ? 46 : 36), y: sin(angle) * (isMajor ? 40 : 32), duration: 0.32)
            rayMove.timingMode = .easeOut
            streak.run(.group([rayMove, .scaleX(to: 0.3, duration: 0.32), .fadeOut(withDuration: 0.32)]))

            let spark = SKShapeNode(path: sparkPath(radius: isMajor ? 5.2 : 3.4))
            spark.fillColor = isMajor ? .white : tint
            spark.strokeColor = .clear
            spark.position = CGPoint(x: cos(angle) * 14, y: sin(angle) * 14)
            spark.zPosition = 1.4
            effect.addChild(spark)

            let move = SKAction.moveBy(x: cos(angle) * 48, y: sin(angle) * 40, duration: 0.40)
            move.timingMode = .easeOut
            spark.run(.group([move, .scale(to: 0.35, duration: 0.40), .fadeOut(withDuration: 0.40)]))
        }
        effect.run(.sequence([.wait(forDuration: 0.48), .removeFromParent()]))
    }

    /// Short marks at the feet read as a push off, not an aura around the runner.
    static func playAbilityTakeoff(at point: CGPoint, spring: Bool, in layer: SKNode) {
        let tint = spring ? UIColor(red: 1, green: 0.78, blue: 0.32, alpha: 1) : PickupStyle.ability.ring
        let reduced = MotionEffectsPolicy.prefersReducedMotion

        let effect = SKNode()
        effect.name = "reward.abilityTakeoff"
        effect.position = point
        layer.addChild(effect)

        let path = CGMutablePath()
        let accentPath = CGMutablePath()
        if spring {
            // Crisp coiled spring zig-zag shock lines + horizontal launch pop bar.
            for direction: CGFloat in [-1, 1] {
                path.move(to: CGPoint(x: 4 * direction, y: 0))
                path.addLine(to: CGPoint(x: 11 * direction, y: 7))
                path.addLine(to: CGPoint(x: 15 * direction, y: 4))
                path.addLine(to: CGPoint(x: 22 * direction, y: 12))
            }
            accentPath.move(to: CGPoint(x: -10, y: 2))
            accentPath.addLine(to: CGPoint(x: 0, y: 9))
            accentPath.addLine(to: CGPoint(x: 10, y: 2))
        } else {
            // Snappy stacked upward air chevrons + twin wind-flick accents.
            for y: CGFloat in [3, -4] {
                path.move(to: CGPoint(x: -8, y: y))
                path.addLine(to: CGPoint(x: 0, y: y + 6))
                path.addLine(to: CGPoint(x: 8, y: y))
            }
            accentPath.move(to: CGPoint(x: -13, y: -1))
            accentPath.addLine(to: CGPoint(x: -10, y: 4))
            accentPath.move(to: CGPoint(x: 13, y: -1))
            accentPath.addLine(to: CGPoint(x: 10, y: 4))
        }

        let streak = SKShapeNode(path: path)
        streak.strokeColor = tint
        streak.lineWidth = 2.6
        streak.lineCap = .round
        streak.lineJoin = .round
        effect.addChild(streak)

        let accent = SKShapeNode(path: accentPath)
        accent.strokeColor = .white
        accent.lineWidth = 1.6
        accent.lineCap = .round
        accent.lineJoin = .round
        accent.zPosition = 0.5
        effect.addChild(accent)

        if reduced {
            effect.run(.sequence([.fadeOut(withDuration: 0.24), .removeFromParent()]))
            return
        }

        effect.setScale(0.72)
        let pop = SKAction.scale(to: 1.18, duration: 0.09)
        pop.timingMode = .easeOut
        let drift: SKAction = spring
            ? .moveBy(x: 0, y: 6, duration: 0.20)
            : .moveBy(x: -10, y: -8, duration: 0.20)
        let fade = SKAction.fadeOut(withDuration: 0.20)
        effect.run(.sequence([pop, .group([drift, fade]), .removeFromParent()]))
    }

    /// The trail belongs to the moving dollar, not to the runner.
    static func showMagnetTrail(on node: SKNode, dx: CGFloat, dy: CGFloat) {
        guard !MotionEffectsPolicy.prefersReducedMotion else { return }
        let name = "reward.magnetTrail"
        let trail: SKNode
        if let existing = node.childNode(withName: name) {
            trail = existing
        } else {
            let container = SKNode()
            container.name = name
            container.zPosition = -0.7

            // Sleek tapered golden energy wedge trailing behind the pulled dollar.
            let wedgePath = CGMutablePath()
            wedgePath.move(to: CGPoint(x: -8, y: 4.5))
            wedgePath.addLine(to: CGPoint(x: -44, y: 0))
            wedgePath.addLine(to: CGPoint(x: -8, y: -4.5))
            wedgePath.closeSubpath()
            let wedge = SKShapeNode(path: wedgePath)
            wedge.fillColor = PickupStyle.dollars.ring.withAlphaComponent(0.42)
            wedge.strokeColor = .clear
            container.addChild(wedge)

            // Crisp bright white-gold inner core streak + fine flanking speed wisps.
            let corePath = CGMutablePath()
            corePath.move(to: CGPoint(x: -9, y: 0))
            corePath.addLine(to: CGPoint(x: -38, y: 0))
            let core = SKShapeNode(path: corePath)
            core.strokeColor = UIColor(red: 1.0, green: 0.97, blue: 0.76, alpha: 0.96)
            core.lineWidth = 2.0
            core.lineCap = .round
            container.addChild(core)

            let wispsPath = CGMutablePath()
            wispsPath.move(to: CGPoint(x: -14, y: 4.5))
            wispsPath.addLine(to: CGPoint(x: -32, y: 2.2))
            wispsPath.move(to: CGPoint(x: -13, y: -4.5))
            wispsPath.addLine(to: CGPoint(x: -28, y: -2.2))
            let wisps = SKShapeNode(path: wispsPath)
            wisps.strokeColor = PickupStyle.dollars.ring
            wisps.lineWidth = 1.4
            wisps.lineCap = .round
            container.addChild(wisps)

            node.addChild(container)
            trail = container
        }
        trail.zRotation = atan2(dy, dx)
        trail.alpha = 0.92
        trail.run(.sequence([.fadeOut(withDuration: 0.18), .removeFromParent()]), withKey: name)
    }

    /// Ability items keep the purple marker. Dollars are drawn as the stack alone.
    public static func decorate(_ root: SKNode, groundGlow: Bool = false, style: PickupStyle = .dollars) {
        guard style == .ability else { return }
        guard root.childNode(withName: "reward.halo") == nil else { return }

        if groundGlow {
            let ground = SKShapeNode(ellipseOf: CGSize(width: 26, height: 6))
            ground.name = "reward.groundGlow"
            ground.fillColor = UIColor(white: 0, alpha: 0.35)
            ground.strokeColor = .clear
            ground.position.y = -13
            ground.zPosition = -1
            root.addChild(ground)
        }

        let side: CGFloat = style == .ability ? 52 : 44
        let halo = SKSpriteNode(texture: haloTexture(style), size: CGSize(width: side, height: side))
        halo.name = "reward.halo"
        halo.zPosition = -0.5
        root.addChild(halo)
        guard style == .dollars || !MotionEffectsPolicy.prefersReducedMotion else { return }
        halo.run(.repeatForever(.sequence([
            .group([.scale(to: 1.12, duration: 0.42), .fadeAlpha(to: 0.7, duration: 0.42)]),
            .group([.scale(to: 0.96, duration: 0.42), .fadeAlpha(to: 1, duration: 0.42)])
        ])))
    }
}

/// Clip the frame to the times when both axes overlap. A union of the two
/// hitboxes would also collect items in the empty corners of a diagonal move.
enum PickupContact {
    static func intersects(_ target: CGRect, from start: CGRect, to end: CGRect) -> Bool {
        if end.intersects(target) || start.intersects(target) { return true }
        var enter: CGFloat = 0
        var exit: CGFloat = 1
        func clip(_ a: CGFloat, _ b: CGFloat) -> Bool {
            if a < 0 && b < 0 { return false }
            if a < 0 { enter = max(enter, a / (a - b)) }
            if b < 0 { exit = min(exit, a / (a - b)) }
            return enter <= exit
        }
        return clip(start.maxX - target.minX, end.maxX - target.minX)
            && clip(target.maxX - start.minX, target.maxX - end.minX)
            && clip(start.maxY - target.minY, end.maxY - target.minY)
            && clip(target.maxY - start.minY, target.maxY - end.minY)
    }
}

/// Keeps optional flight rewards out of building faces and obstacle hitboxes.
public enum FlightRewardPlacement {
    static let minimumSpacing: CGFloat = 56
    static let edgeClearance: CGFloat = 36 // pulsing halo plus camera shake

    static func next(player: CGPoint, velocity: CGPoint, remaining: TimeInterval,
                     rightEdge: CGFloat, previous: CGPoint?, solids: [CGRect], blockers: [CGRect]) -> CGPoint? {
        let speed = velocity.x
        let x = rightEdge + edgeClearance
        guard speed > 0, x > player.x, x - player.x <= speed * CGFloat(remaining - 0.1),
              previous.map({ x - $0.x >= minimumSpacing }) ?? true else { return nil }

        // Propagate the reachable band through roofs and hallway ceilings, including
        // the intervening columns. Allow time to reverse the current vertical speed.
        let response = 1 / GameConfig.flightSteerResponse
        let rise = max(0, CGFloat(GameConfig.flightRiseDuration - (GameConfig.flightDuration - remaining)))
        var low = player.y
        var high = player.y
        var at = player.x
        while at < x {
            let next = min(at + GameConfig.playerWidth / 2, x)
            let t = (next - player.x) / speed
            let dt = (next - at) / speed
            if t > response || velocity.y > 0 { high += dt * GameConfig.flightClimbSpeed }
            if t > max(rise, velocity.y > 0 ? response : 0) { low -= dt * GameConfig.flightDescendSpeed }
            high = min(high, GameConfig.flightMaxY)
            low = max(low, min(player.y, GameConfig.flightMinY))
            for rect in solids where rect.minX < next + GameConfig.playerWidth / 2 && rect.maxX > next - GameConfig.playerWidth / 2 {
                let bottom = rect.minY - GameConfig.playerHeight / 2
                let top = rect.maxY + GameConfig.playerHeight / 2
                // Prefer the upper route over a thin crane deck when both are open.
                if low > bottom || high >= top {
                    low = max(low, top)
                } else {
                    high = min(high, bottom)
                }
            }
            // Keep the route through the last reward on the same side of a wall.
            if let previous, at < previous.x, previous.x <= next {
                low = max(low, previous.y - 12)
                high = min(high, previous.y + 12)
            }
            guard low <= high else { return nil }
            at = next
        }
        // A shallow wave leaves steering room even at the highest flight speed.
        if let previous {
            let travel = (x - previous.x) / speed
            low = max(low, previous.y - travel * GameConfig.flightDescendSpeed * 0.6)
            high = min(high, previous.y + travel * GameConfig.flightClimbSpeed * 0.6)
        }
        let travel = (x - player.x) / speed
        let wave = 219 + sin(x * 0.006) * 24
        let preferred = travel < rise + 0.15 ? max(player.y, GameConfig.flightCruiseY) : wave
        guard let y = safeY(atX: x, preferredY: preferred,
                            minY: max(low, GameConfig.flightMinY), maxY: min(high, GameConfig.flightMaxY - 4),
                            solids: solids, obstacles: blockers) else { return nil }
        return CGPoint(x: x, y: y)
    }

    public static func safeY(
        atX x: CGFloat,
        preferredY: CGFloat,
        minY: CGFloat,
        maxY: CGFloat,
        solids: [CGRect],
        obstacles: [CGRect]
    ) -> CGFloat? {
        guard maxY >= minY else { return nil }
        let preferred = min(max(preferredY, minY), maxY)
        let blockers = solids + obstacles
        for step in 0...28 {
            let offset = CGFloat(step) * 8
            let candidates = step == 0 ? [preferred] : [preferred + offset, preferred - offset]
            for y in candidates where y >= minY && y <= maxY {
                let itemRect = CGRect(x: x - 10, y: y - 10, width: 20, height: 23)
                if blockers.allSatisfy({ !$0.intersects(itemRect) }) { return y }
            }
        }
        return nil
    }
}
