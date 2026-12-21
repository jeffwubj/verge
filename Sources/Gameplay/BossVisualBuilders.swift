import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Boss Visual Metrics

/// Shared footprint of the computer-throwing boss so the core set-piece and the
/// city visuals agree on sizes and anchor offsets. Pure values, no SpriteKit state.
public enum BossVisualMetrics {
    /// Boss silhouette size in world points (Y-up scene, sprite anchor at centre).
    public static let silhouetteSize = CGSize(width: 70, height: 110)
    /// Projectile sprite size in world points.
    public static let projectileSize = CGSize(width: 24, height: 20)
    /// Boss centre height above the roof surface (`frame.maxY`).
    public static let bossCenterAboveRoof: CGFloat = 70
    /// Release point of the projectile relative to the boss centre (throwing hand).
    public static let handOffset = CGPoint(x: 25, y: 41)
    /// Suggested hit rect size for the projectile; the core owns the actual collision rules.
    public static let projectileHitSize = CGSize(width: 20, height: 16)

    /// How far ahead of the runner the play roof stays visible. The right side of the
    /// screen is skyline, so a figure past this distance is off the roof the player sees.
    public static let visibleAhead: CGFloat = 260

    public static func bossPosition(in frame: CGRect, scale: CGFloat = 1) -> CGPoint {
        // Stand just inside the near lip. The play roof only stays on screen for about
        // 280pt ahead of the runner, so a figure set back on the roof throws from off camera.
        let inset = min(frame.width * 0.5, (silhouetteSize.width * 0.5 + 16) * scale)
        return CGPoint(x: frame.minX + inset, y: frame.maxY + bossCenterAboveRoof * scale)
    }

    public static func handPosition(bossPosition: CGPoint, scale: CGFloat = 1) -> CGPoint {
        CGPoint(x: bossPosition.x + handOffset.x * scale, y: bossPosition.y + handOffset.y * scale)
    }
}

// MARK: - Boss Visual Builders

/// City-adapted SpriteKit visuals for the computer-throwing boss.
///
/// Everything here is presentation only: nodes, textures, and actions. Placement is a pure
/// function of the style's `styleSeed` and the caller's `seed`, so daily runs stay identical.
/// The core boss owns phases, timing, and collision; it calls these builders to obtain nodes
/// and can forward its phase changes to the `show*` / `play*` hooks.
@MainActor
public enum BossVisualBuilders {
    /// Named children the core (or tests) can look up on a boss node.
    public enum NodeName {
        public static let silhouette = "boss.silhouette"
        public static let angryGlow = "boss.angryGlow"
        public static let target = "boss.target"
        public static let telegraphRing = "boss.telegraphRing"
        public static let ambient = "boss.ambient"
        public static let projectileSprite = "boss.projectile.sprite"
        public static let projectileTrail = "boss.projectile.trail"
        public static let dressing = "boss.dressing"
        public static let landmark = "boss.landmark"
        public static let skyline = "boss.skyline"
        public static let roofProp = "boss.roofProp"
    }

    /// Nodes for one boss encounter. The caller adds them to the chunk and positions the boss.
    public struct BossEncounterVisuals {
        public let style: BossCityStyle
        /// Container holding silhouette, glow, telegraph ring, and ambient particles.
        public let bossNode: SKNode
        /// Projectile container (hidden until launch). Children: sprite, trail emitter.
        public let projectileNode: SKNode
        /// Background dressing: skyline strip, landmark, roof prop, ambient haze.
        public let dressingNode: SKNode
        /// Sprites whose tint follows `ThemePalette.buildingTint` on theme changes.
        public let tintableSprites: [SKSpriteNode]
    }

    // MARK: Encounter

    /// Builds the full city-adapted boss encounter for a chunk `frame` (Y-up, `maxY` = roof).
    public static func buildBossEncounter(
        city: GameCity,
        theme: ThemePalette,
        frame: CGRect,
        seed: Int
    ) -> BossEncounterVisuals {
        let style = city.bossStyle
        let scale = CGFloat(style.dressing.bossScale)
        var tintable: [SKSpriteNode] = []

        let boss = makeBossNode(style: style, theme: theme, scale: scale)
        boss.position = BossVisualMetrics.bossPosition(in: frame, scale: scale)
        boss.zPosition = 8

        let projectile = makeProjectileNode(style: style, theme: theme)
        projectile.position = BossVisualMetrics.handPosition(bossPosition: boss.position, scale: scale)
        projectile.zPosition = 9
        projectile.isHidden = true

        let dressing = CitySceneBuilders.buildBossDressing(frame: frame, city: city, theme: theme, seed: seed, tintable: &tintable)
        dressing.zPosition = -1

        for case let sprite as SKSpriteNode in boss.children {
            tintable.append(sprite)
        }

        return BossEncounterVisuals(
            style: style,
            bossNode: boss,
            projectileNode: projectile,
            dressingNode: dressing,
            tintableSprites: tintable
        )
    }

    // MARK: Boss Node

    /// Boss container: silhouette sprite, angry rim glow, telegraph ring (hidden), ambient emitter.
    public static func makeBossNode(style: BossCityStyle, theme: ThemePalette, scale: CGFloat = 1) -> SKNode {
        let container = SKNode()
        container.name = "boss"

        let glow = SKShapeNode(ellipseOf: CGSize(width: 96, height: 132))
        glow.name = NodeName.angryGlow
        glow.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: theme.tintStrength > 0.28 ? 0.26 : 0.16)
        glow.strokeColor = .clear
        glow.zPosition = -0.2
        glow.blendMode = .add
        container.addChild(glow)
        glow.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.55, duration: 0.9),
            SKAction.fadeAlpha(to: 1.0, duration: 0.9)
        ])))

        let texture = AssetManifest.shared.bossSilhouetteTexture(for: style.city)
        let silhouette = SKSpriteNode(texture: texture, size: BossVisualMetrics.silhouetteSize)
        silhouette.name = NodeName.silhouette
        silhouette.zPosition = 0
        // City colours have to survive the theme wash, or every boss reads as the same figure.
        applyTint(to: silhouette, theme: theme, strengthScale: 0.08)
        container.addChild(silhouette)

        // Idle menace: slow breathing bob, phase fixed by the style seed (deterministic).
        let bobPhase = TimeInterval(style.styleSeed % 7) * 0.1
        silhouette.run(SKAction.sequence([
            SKAction.wait(forDuration: bobPhase),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.moveBy(x: 0, y: 2, duration: 0.7),
                SKAction.moveBy(x: 0, y: -2, duration: 0.7)
            ]))
        ]))

        let ring = SKShapeNode(circleOfRadius: 14)
        ring.name = NodeName.telegraphRing
        ring.position = BossVisualMetrics.handOffset
        ring.strokeColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.95)
        ring.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.18)
        ring.lineWidth = 2
        ring.glowWidth = 3
        ring.zPosition = 0.5
        ring.isHidden = true
        container.addChild(ring)

        let ambient = makeAmbientEmitter(style: style, theme: theme)
        ambient.name = NodeName.ambient
        ambient.position = CGPoint(x: 0, y: -20)
        ambient.zPosition = 0.3
        container.addChild(ambient)

        container.setScale(scale)
        return container
    }

    // MARK: Projectile Node

    /// Projectile container with the city device sprite and a palette-aware trail.
    /// Works for both `SKNode` and `SKShapeNode` containers via `dressProjectile`.
    public static func makeProjectileNode(style: BossCityStyle, theme: ThemePalette) -> SKNode {
        let container = SKNode()
        container.name = "boss.projectile"
        dressProjectile(container, style: style, theme: theme)
        return container
    }

    /// `SKShapeNode` variant for cores whose `BossState` stores the projectile as a shape node.
    /// The shape carries the hit footprint (clear fill) and the city sprite rides on top.
    public static func makeProjectileShapeNode(style: BossCityStyle, theme: ThemePalette) -> SKShapeNode {
        let hit = BossVisualMetrics.projectileHitSize
        let shape = SKShapeNode(rectOf: hit, cornerRadius: 3)
        shape.name = "boss.projectile"
        shape.fillColor = .clear
        shape.strokeColor = .clear
        shape.lineWidth = 0
        dressProjectile(shape, style: style, theme: theme)
        return shape
    }

    /// Adds (or refreshes) the city sprite and trail on an existing projectile node.
    public static func dressProjectile(_ node: SKNode, style: BossCityStyle, theme: ThemePalette) {
        node.childNode(withName: NodeName.projectileSprite)?.removeFromParent()
        node.childNode(withName: NodeName.projectileTrail)?.removeFromParent()

        let texture = AssetManifest.shared.bossProjectileTexture(for: style.city)
        let sprite = SKSpriteNode(texture: texture, size: BossVisualMetrics.projectileSize)
        sprite.name = NodeName.projectileSprite
        sprite.zPosition = 0.1
        applyTint(to: sprite, theme: theme, strengthScale: 0.5)
        node.addChild(sprite)

        let trail = SKEmitterNode()
        trail.name = NodeName.projectileTrail
        trail.particleTexture = AssetManifest.shared.bossPixelTexture()
        trail.particleBirthRate = 36
        trail.particleLifetime = 0.28
        trail.particleLifetimeRange = 0.1
        trail.particleSize = CGSize(width: 3, height: 3)
        trail.particleScaleSpeed = -2
        trail.particleAlpha = 0.85
        trail.particleAlphaSpeed = -2.6
        trail.particleColor = effectColor(style.effects.trail, theme: theme, alpha: 1)
        trail.particleColorBlendFactor = 1
        trail.particleBlendMode = .add
        trail.particleSpeed = 12
        trail.particleSpeedRange = 8
        trail.emissionAngle = .pi
        trail.emissionAngleRange = 0.6
        trail.targetNode = nil
        trail.zPosition = -0.1
        node.addChild(trail)
    }

    // MARK: Effects

    /// Fixed roof brackets show where the throw ends, even after the runner passes it.
    static func markTarget(_ target: CGPoint, on boss: SKNode) {
        let path = CGMutablePath()
        for side: CGFloat in [-1, 1] {
            path.move(to: CGPoint(x: side * 8, y: -9))
            path.addLine(to: CGPoint(x: side * 15, y: -9))
            path.addLine(to: CGPoint(x: side * 15, y: 9))
            path.addLine(to: CGPoint(x: side * 8, y: 9))
        }
        let marker = SKShapeNode(path: path)
        marker.name = NodeName.target
        marker.position = CGPoint(x: (target.x - boss.position.x) / boss.xScale,
                                  y: (target.y - boss.position.y) / boss.yScale)
        marker.strokeColor = .orange
        marker.lineWidth = 3
        marker.zPosition = 2
        boss.addChild(marker)
    }

    /// Telegraph: pulsing ring around the throwing hand plus a quick wind-up lean.
    public static func showTelegraph(on bossNode: SKNode, style: BossCityStyle, theme: ThemePalette) {
        if let ring = bossNode.childNode(withName: NodeName.telegraphRing) as? SKShapeNode {
            ring.isHidden = false
            ring.strokeColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.95)
            ring.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.18)
            ring.removeAllActions()
            ring.setScale(0.6)
            ring.alpha = 1
            ring.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.group([SKAction.scale(to: 1.25, duration: 0.16), SKAction.fadeAlpha(to: 0.55, duration: 0.16)]),
                SKAction.group([SKAction.scale(to: 0.85, duration: 0.16), SKAction.fadeAlpha(to: 1.0, duration: 0.16)])
            ])))
        }
        if let silhouette = bossNode.childNode(withName: NodeName.silhouette) {
            silhouette.run(SKAction.sequence([
                SKAction.rotate(toAngle: -0.08, duration: 0.18),
                SKAction.rotate(toAngle: 0.05, duration: 0.12)
            ]), withKey: "boss.windup")
        }
        if let glow = bossNode.childNode(withName: NodeName.angryGlow) as? SKShapeNode {
            glow.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.30)
        }
    }

    /// Launch: hide the telegraph, snap the arm forward, and show the projectile with its trail.
    public static func playThrow(bossNode: SKNode, projectileNode: SKNode, style: BossCityStyle, theme: ThemePalette) {
        if let ring = bossNode.childNode(withName: NodeName.telegraphRing) {
            ring.removeAllActions()
            ring.isHidden = true
        }
        if let silhouette = bossNode.childNode(withName: NodeName.silhouette) {
            silhouette.run(SKAction.sequence([
                SKAction.rotate(toAngle: 0.10, duration: 0.06),
                SKAction.rotate(toAngle: 0, duration: 0.22)
            ]), withKey: "boss.windup")
        }
        if let glow = bossNode.childNode(withName: NodeName.angryGlow) as? SKShapeNode {
            glow.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: theme.tintStrength > 0.28 ? 0.26 : 0.16)
        }
        projectileNode.isHidden = false
        projectileNode.removeAction(forKey: "boss.spin")
        projectileNode.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2, duration: 0.42)), withKey: "boss.spin")
        if let trail = projectileNode.childNode(withName: NodeName.projectileTrail) as? SKEmitterNode {
            trail.particleBirthRate = 36
            trail.resetSimulation()
        }
    }

    /// Impact burst at `point` (world coordinates) added to `parent`. Removes itself when done.
    @discardableResult
    public static func playImpact(at point: CGPoint, in parent: SKNode, style: BossCityStyle, theme: ThemePalette, hit: Bool) -> SKNode {
        let burst = SKNode()
        burst.name = "boss.impact"
        burst.position = point
        burst.zPosition = 14
        parent.addChild(burst)

        let flash = SKShapeNode(circleOfRadius: hit ? 16 : 10)
        flash.fillColor = effectColor(style.effects.impact, theme: theme, alpha: 0.85)
        flash.strokeColor = .clear
        flash.blendMode = .add
        burst.addChild(flash)
        flash.run(SKAction.group([
            SKAction.scale(to: hit ? 2.4 : 1.6, duration: 0.22),
            SKAction.fadeOut(withDuration: 0.22)
        ]))

        let shards = SKEmitterNode()
        shards.particleTexture = AssetManifest.shared.bossPixelTexture()
        shards.numParticlesToEmit = hit ? 16 : 10
        shards.particleBirthRate = 800
        shards.particleLifetime = 0.5
        shards.particleLifetimeRange = 0.2
        shards.particleSize = CGSize(width: 3, height: 3)
        shards.particleScaleSpeed = -1.5
        shards.particleAlphaSpeed = -1.8
        shards.particleColor = effectColor(style.effects.impact, theme: theme, alpha: 1)
        shards.particleColorBlendFactor = 1
        shards.particleBlendMode = .add
        shards.particleSpeed = hit ? 150 : 90
        shards.particleSpeedRange = 60
        shards.emissionAngleRange = .pi * 2
        shards.yAcceleration = -420
        burst.addChild(shards)

        // A couple of tumbling device fragments in the shell colour.
        var rng = BossVisualRNG(seed: style.styleSeed ^ (hit ? 0x4849_5421 : 0x4D49_5353))
        let fragmentCount = hit ? 4 : 2
        for _ in 0..<fragmentCount {
            let side = rng.cgFloat(in: 3...6)
            let fragment = SKSpriteNode(color: BossArtGenerator.uiColor(style.projectile.shell), size: CGSize(width: side, height: side))
            burst.addChild(fragment)
            let dx = rng.cgFloat(in: -40...40)
            let dy = rng.cgFloat(in: 18...46)
            fragment.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: dx, y: dy, duration: 0.28),
                    SKAction.rotate(byAngle: rng.cgFloat(in: -3...3), duration: 0.28)
                ]),
                SKAction.group([
                    SKAction.moveBy(x: dx * 0.6, y: -dy - 30, duration: 0.32),
                    SKAction.fadeOut(withDuration: 0.32)
                ])
            ]))
        }

        burst.run(SKAction.sequence([SKAction.wait(forDuration: 1.0), SKAction.removeFromParent()]))
        return burst
    }

    /// Stops the projectile spin and trail once the encounter resolves.
    public static func settleProjectile(_ projectileNode: SKNode) {
        projectileNode.removeAction(forKey: "boss.spin")
        projectileNode.zRotation = 0
        if let trail = projectileNode.childNode(withName: NodeName.projectileTrail) as? SKEmitterNode {
            trail.particleBirthRate = 0
        }
        projectileNode.isHidden = true
    }

    /// Re-tints boss sprites and effect colours after a theme change.
    public static func applyTheme(_ theme: ThemePalette, style: BossCityStyle, bossNode: SKNode, projectileNode: SKNode, tintable: [SKSpriteNode]) {
        for sprite in tintable {
            applyTint(to: sprite, theme: theme, strengthScale: sprite.name == NodeName.silhouette ? 0.08 : 0.6)
        }
        if let ring = bossNode.childNode(withName: NodeName.telegraphRing) as? SKShapeNode {
            ring.strokeColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.95)
            ring.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: 0.18)
        }
        if let glow = bossNode.childNode(withName: NodeName.angryGlow) as? SKShapeNode {
            glow.fillColor = effectColor(style.effects.telegraph, theme: theme, alpha: theme.tintStrength > 0.28 ? 0.26 : 0.16)
        }
        if let trail = projectileNode.childNode(withName: NodeName.projectileTrail) as? SKEmitterNode {
            trail.particleColor = effectColor(style.effects.trail, theme: theme, alpha: 1)
        }
        if let ambient = bossNode.childNode(withName: NodeName.ambient) as? SKEmitterNode {
            ambient.particleColor = effectColor(style.effects.ambientParticle, theme: theme, alpha: 1)
        }
    }

    // MARK: Ambient Particles

    static func makeAmbientEmitter(style: BossCityStyle, theme: ThemePalette) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        emitter.particleTexture = AssetManifest.shared.bossPixelTexture()
        emitter.particleColor = effectColor(style.effects.ambientParticle, theme: theme, alpha: 1)
        emitter.particleColorBlendFactor = 1
        emitter.particlePositionRange = CGVector(dx: 90, dy: 40)
        emitter.particleBlendMode = .alpha

        switch style.effects.ambient {
        case .steam:
            emitter.particleBirthRate = 6
            emitter.particleLifetime = 2.2
            emitter.particleSize = CGSize(width: 6, height: 6)
            emitter.particleScaleSpeed = 2.2
            emitter.particleAlpha = 0.35
            emitter.particleAlphaSpeed = -0.16
            emitter.particleSpeed = 14
            emitter.emissionAngle = .pi / 2
            emitter.emissionAngleRange = 0.4
        case .dustMotes:
            emitter.particleBirthRate = 8
            emitter.particleLifetime = 3.0
            emitter.particleSize = CGSize(width: 2, height: 2)
            emitter.particleAlpha = 0.55
            emitter.particleAlphaSpeed = -0.18
            emitter.particleSpeed = 6
            emitter.emissionAngleRange = .pi * 2
            emitter.particleBlendMode = .add
        case .fogWisps:
            emitter.particleBirthRate = 4
            emitter.particleLifetime = 4.0
            emitter.particleSize = CGSize(width: 14, height: 5)
            emitter.particleScaleSpeed = 1.4
            emitter.particleAlpha = 0.28
            emitter.particleAlphaSpeed = -0.07
            emitter.particleSpeed = 18
            emitter.emissionAngle = 0
            emitter.emissionAngleRange = 0.2
        case .neonSparks:
            emitter.particleBirthRate = 6
            emitter.particleLifetime = 0.6
            emitter.particleSize = CGSize(width: 2, height: 2)
            emitter.particleAlphaSpeed = -1.6
            emitter.particleSpeed = 40
            emitter.emissionAngleRange = .pi * 2
            emitter.particleBlendMode = .add
        case .drizzle:
            emitter.particleBirthRate = 12
            emitter.particleLifetime = 0.9
            emitter.particleSize = CGSize(width: 1, height: 5)
            emitter.particleAlpha = 0.5
            emitter.particleSpeed = 160
            emitter.emissionAngle = -.pi / 2
            emitter.emissionAngleRange = 0.15
            emitter.particlePositionRange = CGVector(dx: 140, dy: 4)
            emitter.position = .zero
        case .mosaicGlints:
            emitter.particleBirthRate = 7
            emitter.particleLifetime = 0.9
            emitter.particleSize = CGSize(width: 3, height: 3)
            emitter.particleAlphaSpeed = -1.1
            emitter.particleSpeed = 10
            emitter.emissionAngleRange = .pi * 2
            emitter.particleBlendMode = .add
        case .smogHaze:
            emitter.particleBirthRate = 5
            emitter.particleLifetime = 3.6
            emitter.particleSize = CGSize(width: 10, height: 8)
            emitter.particleScaleSpeed = 1.6
            emitter.particleAlpha = 0.22
            emitter.particleAlphaSpeed = -0.06
            emitter.particleSpeed = 8
            emitter.emissionAngle = .pi / 2
            emitter.emissionAngleRange = 0.8
        case .lanternEmbers:
            emitter.particleBirthRate = 9
            emitter.particleLifetime = 1.8
            emitter.particleSize = CGSize(width: 2, height: 2)
            emitter.particleAlphaSpeed = -0.5
            emitter.particleSpeed = 22
            emitter.emissionAngle = .pi / 2
            emitter.emissionAngleRange = 0.6
            emitter.particleBlendMode = .add
        case .fireflies:
            emitter.particleBirthRate = 6
            emitter.particleLifetime = 2.6
            emitter.particleSize = CGSize(width: 2, height: 2)
            emitter.particleAlpha = 0.9
            emitter.particleAlphaSpeed = -0.3
            emitter.particleSpeed = 9
            emitter.emissionAngleRange = .pi * 2
            emitter.particleBlendMode = .add
        }
        return emitter
    }

    // MARK: Colour Helpers

    /// City effect colour nudged toward the theme accent so the boss reads under every palette.
    static func effectColor(_ color: BossColor, theme: ThemePalette, alpha: CGFloat) -> UIColor {
        let base = BossArtGenerator.uiColor(color)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        base.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        theme.accent.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        // Night and rain palettes lean harder on the theme accent for legibility.
        let f: CGFloat = theme.tintStrength > 0.4 ? 0.35 : 0.15
        return UIColor(red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f, alpha: alpha)
    }

    static func applyTint(to sprite: SKSpriteNode, theme: ThemePalette, strengthScale: CGFloat = 1) {
        sprite.color = theme.buildingTint
        sprite.colorBlendFactor = min(0.7, theme.tintStrength * strengthScale)
    }
}

// MARK: - Deterministic RNG

/// SplitMix64 stream used only for visual placement; never touches the level RNG.
struct BossVisualRNG {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func cgFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return range.lowerBound + CGFloat(unit) * (range.upperBound - range.lowerBound)
    }

    mutating func int(in range: Range<Int>) -> Int {
        guard !range.isEmpty else { return range.lowerBound }
        return range.lowerBound + Int(next() % UInt64(range.upperBound - range.lowerBound))
    }

    mutating func bool(chance: Double) -> Bool {
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return unit < chance
    }
}
