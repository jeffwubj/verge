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

    // MARK: - Nodes & State

    public let sprite: SKSpriteNode
    private let frames: [SKTexture]

    private var currentState: AnimState = .run(tier: 1)
    private var animTime: TimeInterval = 0
    private var currentFrameIndex: Int = 0
    private var afterimageTimer: TimeInterval = 0
    private var afterimageToggle: Bool = false
    private var slideSparkTimer: TimeInterval = 0
    private var flipRemaining: TimeInterval = 0
    private var lastDoubleJumpCounter: Int = 0
    private var lastDashCounter: Int = 0
    private var wasOnFloor: Bool = true
    private var hasSynced: Bool = false

    // MARK: - Initialization

    public override init() {
        let loaded = AssetManifest.shared.playerFrames
        self.frames = loaded
        let initialTexture = loaded.first
        self.sprite = SKSpriteNode(
            texture: initialTexture,
            color: .white,
            size: CGSize(width: 30, height: 30)
        )
        super.init()

        sprite.texture?.filteringMode = .nearest
        sprite.position = Self.standingSpriteOffset
        sprite.zPosition = 0
        addChild(sprite)
    }

    @available(*, unavailable)
    public required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Reset

    /// Clears transient pose/VFX counters when starting a new run.
    public func resetVisuals() {
        currentState = .run(tier: 1)
        animTime = 0
        currentFrameIndex = 0
        afterimageTimer = 0
        afterimageToggle = false
        slideSparkTimer = 0
        flipRemaining = 0
        lastDoubleJumpCounter = 0
        lastDashCounter = 0
        wasOnFloor = true
        hasSynced = false

        sprite.xScale = 1.0
        sprite.yScale = 1.0
        sprite.zRotation = 0
        sprite.alpha = 1.0
        sprite.color = .white
        sprite.colorBlendFactor = 0
        sprite.position = Self.standingSpriteOffset
        applyFrame(index: 0)
    }

    // MARK: - Per-Frame Sync

    /// Synchronizes transform, sprite animation, tints, and movement particles with `controller`.
    public func sync(with controller: PlayerController, theme: ThemePalette, dt: TimeInterval) {
        let safeDt = max(0, dt)
        position = controller.position

        if !hasSynced {
            hasSynced = true
            lastDoubleJumpCounter = controller.doubleJumpCounter
            lastDashCounter = controller.dashCounter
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

        // Cancel flip when grounded or dashing.
        if controller.isOnFloor || controller.isDashing {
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

        // Apply pose, scale, rotation, and tint.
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
            sprite.alpha = 1.0
        } else {
            sprite.position = Self.standingSpriteOffset
            sprite.xScale = 1.0
            sprite.yScale = 1.0
            sprite.color = .white
            sprite.colorBlendFactor = 0
            sprite.alpha = controller.isDead ? 0.85 : 1.0

            if flipRemaining > 0 {
                flipRemaining = max(0, flipRemaining - safeDt)
                let progress = CGFloat(1.0 - (flipRemaining / Self.flipDuration))
                sprite.zRotation = -progress * .pi * 2.0
            } else if controller.isFastFalling {
                sprite.zRotation = -0.22
                sprite.xScale = 0.90
                sprite.yScale = 1.12
            } else if controller.isDead {
                sprite.zRotation += CGFloat(safeDt) * -6.5
            } else {
                sprite.zRotation = 0
            }
        }

        // Spawn Surge Dash afterimages in parent space.
        if controller.isDashing, let parent {
            afterimageTimer += safeDt
            if afterimageTimer >= Self.afterimageInterval {
                afterimageTimer = 0
                afterimageToggle.toggle()
                let ghostColor = afterimageToggle ? theme.accent : theme.secondaryAccent
                spawnAfterimage(in: parent, color: ghostColor)
            }
        } else {
            afterimageTimer = 0
        }

        // Spawn slide ground sparks in parent space.
        if controller.isSliding && controller.isOnFloor && !controller.isDead, let parent {
            slideSparkTimer += safeDt
            if slideSparkTimer >= Self.slideSparkInterval {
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
    }

    // MARK: - Public VFX Helpers

    /// Spawns a crisp pixel dust puff burst at `position` inside `parent`.
    public func spawnDustPuff(at position: CGPoint, count: Int, in parent: SKNode, color: UIColor) {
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
            parent.addChild(speck)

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
        ring.setScale(0.6)
        parent.addChild(ring)

        let duration: TimeInterval = 0.28
        let expand = SKAction.scale(to: 2.6, duration: duration)
        expand.timingMode = .easeOut
        let fade = SKAction.fadeOut(withDuration: duration)
        ring.run(.sequence([.group([expand, fade]), .removeFromParent()]))
    }

    // MARK: - Private Animation Helpers

    private func resolvedState(for controller: PlayerController) -> AnimState {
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
        }
    }

    private func applyFrame(index: Int) {
        guard !frames.isEmpty else { return }
        let safeIndex = min(max(index, 0), frames.count - 1)
        if safeIndex != currentFrameIndex || sprite.texture == nil {
            currentFrameIndex = safeIndex
            let texture = frames[safeIndex]
            texture.filteringMode = .nearest
            sprite.texture = texture
        }
    }

    // MARK: - Private VFX Spawners

    private func spawnAfterimage(in parent: SKNode, color: UIColor) {
        let ghost = SKSpriteNode(texture: sprite.texture, color: color, size: sprite.size)
        ghost.texture?.filteringMode = .nearest
        ghost.position = parent.convert(sprite.position, from: self)
        ghost.xScale = sprite.xScale
        ghost.yScale = sprite.yScale
        ghost.zRotation = sprite.zRotation
        ghost.color = color
        ghost.colorBlendFactor = 0.88
        ghost.alpha = 0.62
        ghost.zPosition = zPosition - 1
        parent.addChild(ghost)

        let duration: TimeInterval = 0.20
        let scale = SKAction.scaleX(to: sprite.xScale * 1.12, y: sprite.yScale * 1.06, duration: duration)
        let drift = SKAction.moveBy(x: -10, y: 0, duration: duration)
        let fade = SKAction.fadeOut(withDuration: duration)
        ghost.run(.sequence([.group([scale, drift, fade]), .removeFromParent()]))
    }

    private func spawnSlideSpark(at origin: CGPoint, in parent: SKNode, color: UIColor) {
        let spark = SKSpriteNode(color: color, size: CGSize(width: 3, height: 1.5))
        spark.position = origin
        spark.alpha = 0.95
        spark.zPosition = zPosition + 1
        parent.addChild(spark)

        let driftX = CGFloat.random(in: -28 ... -12)
        let driftY = CGFloat.random(in: 4...14)
        let duration: TimeInterval = 0.18
        let move = SKAction.moveBy(x: driftX, y: driftY, duration: duration)
        move.timingMode = .easeOut
        let fade = SKAction.fadeOut(withDuration: duration)
        spark.run(.sequence([.group([move, fade]), .removeFromParent()]))
    }
}
