import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// What `GameScene` tells the chase about the current frame, before terrain is attached.
struct ChaseBossSceneState {
    var dt: TimeInterval
    var isEndless: Bool
    var distanceMeters: Int
    var runnerX: CGFloat
    var runnerSpeed: CGFloat
    var runnerFeetY: CGFloat
    var runnerHeight: CGFloat = GameConfig.playerHeight
    var runnerAlive: Bool
    var exclusion: ChaseBossExclusion?
    var briefcaseActive: Bool = false
}

/// Owns the chase for one `GameScene`: reads the live level geometry, steps the simulation,
/// and drives the visuals and sounds. Keeps the scene's own code to a few calls.
@MainActor
final class ChaseBossSystem {
    let chase = ChaseBoss()
    private var visuals: ChaseBossVisuals?

    var isVisible: Bool { chase.isVisible }

    /// Why the chase must hold off this frame, or nil when the roofs are clear.
    static func exclusion(
        isDaily: Bool,
        runner: PlayerController,
        chunks: [SequenceChunk],
        activeBoss: Bool,
        onSplit: Bool
    ) -> ChaseBossExclusion? {
        if isDaily { return .daily }
        let x = runner.position.x
        // The boss projectile encounter: from the approach to the roof until it resolves.
        if activeBoss { return .bossEncounter }
        if runner.isSwimming || runner.isOnSlope { return .setPiece }
        for chunk in chunks {
            if chunk.type == .boss, x >= chunk.frame.minX - 700, x <= chunk.frame.maxX + 200 { return .bossEncounter }
            if let cast = chunk.cityCast, cast.phase != .resolved,
               x >= chunk.frame.minX - 300, x <= chunk.frame.maxX + 100 { return .cityCast }
            if chunk.citySetPiece != nil || chunk.forcesDownhillSlide || !chunk.waterRects.isEmpty,
               x >= chunk.frame.minX - 160, x <= chunk.frame.maxX + 160 { return .setPiece }
            if let slope = chunk.slopeSurface, x >= slope.minX - 160, x <= slope.maxX + 160 { return .setPiece }
            if let swim = chunk.swimWater, x >= swim.minX - 160, x <= swim.maxX + 160 { return .setPiece }
            if let subway = chunk.subwaySection, x >= subway.minX - 160, x <= subway.maxX + 160 { return .setPiece }
            if chunk.splitRoute != nil, x >= chunk.frame.minX - 100, x <= chunk.frame.maxX + 100 { return .split }
        }
        if onSplit { return .split }
        if runner.isFlying { return .flying }
        return nil
    }

    func reset() {
        chase.reset()
        visuals?.hide()
    }

    func noteRevive() {
        chase.noteRevive()
        visuals?.hide()
    }

    /// Steps the chase and returns what happened this frame.
    func update(_ state: ChaseBossSceneState, levelBuilder: LevelBuilder, worldLayer: SKNode,
                cameraLeft: CGFloat, cameraY: CGFloat, viewHeight: CGFloat) -> [ChaseBossEvent] {
        let frame = ChaseBossFrame(
            dt: state.dt, isEndless: state.isEndless, distanceMeters: state.distanceMeters,
            runnerX: state.runnerX, runnerSpeed: state.runnerSpeed, runnerFeetY: state.runnerFeetY,
            runnerHeight: state.runnerHeight, runnerAlive: state.runnerAlive, exclusion: state.exclusion,
            terrain: ChaseBossTerrain.from(chunks: levelBuilder.chunks),
            briefcaseActive: state.briefcaseActive
        )
        let events = chase.update(frame)
        if visuals == nil, chase.isActive { visuals = ChaseBossVisuals() }
        visuals?.sync(chase: chase, runnerX: state.runnerX, cameraLeft: cameraLeft, cameraY: cameraY,
                      viewHeight: viewHeight, worldLayer: worldLayer, dt: state.dt)
        for event in events {
            switch event {
            case .warned: ChaseBossSynth.shared.play(.warning)
            case .appeared: ChaseBossSynth.shared.play(.appear)
            case .closing: ChaseBossSynth.shared.play(.closing, volume: 0.7)
            case .gaveUp, .repelled: ChaseBossSynth.shared.play(.gaveUp)
            case .caught: ChaseBossSynth.shared.play(.caught)
            case .warningCancelled, .calledOff: break
            }
        }
        return events
    }
}

/// Draws the boss on the roofs and the warning markers: a pulsing edge arrow at the left of
/// the screen while the boss is off screen or the warning runs, and a short banner.
@MainActor
final class ChaseBossVisuals {
    private let sprite = SKSpriteNode(color: .clear, size: ChaseBossArt.spriteSize)
    private let marker = SKNode()
    private let arrow = SKShapeNode()
    private let label = SKLabelNode(fontNamed: "Menlo-Bold")
    private var textures: [ChaseBossPose: SKTexture] = [:]
    private var bannerTimer: TimeInterval = 0
    private var caughtElapsed: TimeInterval = 0
    private var laughPopupTimer: TimeInterval = 0
    private var laughPopupIndex: Int = 0
    private var wasCaught: Bool = false
    private weak var worldLayer: SKNode?
    private weak var markerParent: SKNode?

    init() {
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.zPosition = GameConfig.playerZ - 1
        sprite.texture?.filteringMode = .nearest
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 14))
        path.addLine(to: CGPoint(x: 0, y: -14))
        path.addLine(to: CGPoint(x: 22, y: 0))
        path.closeSubpath()
        arrow.path = path
        arrow.fillColor = UIColor(red: 0.95, green: 0.2, blue: 0.25, alpha: 0.95)
        arrow.strokeColor = UIColor(white: 0.05, alpha: 0.9)
        arrow.lineWidth = 2
        label.fontSize = 13
        label.fontColor = UIColor(red: 1, green: 0.35, blue: 0.35, alpha: 1)
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 28, y: 0)
        marker.addChild(arrow)
        marker.addChild(label)
        marker.zPosition = 150
        marker.isHidden = true
        sprite.isHidden = true
    }

    func hide() {
        sprite.isHidden = true
        sprite.xScale = 1.0
        sprite.yScale = 1.0
        marker.isHidden = true
        caughtElapsed = 0
        laughPopupTimer = 0
        laughPopupIndex = 0
        wasCaught = false
        sprite.removeFromParent()
        marker.removeFromParent()
    }

    private func texture(_ pose: ChaseBossPose) -> SKTexture {
        if let cached = textures[pose] { return cached }
        let texture = SKTexture(image: ChaseBossArt.image(pose: pose))
        texture.filteringMode = .nearest
        textures[pose] = texture
        return texture
    }

    func sync(chase: ChaseBoss, runnerX: CGFloat, cameraLeft: CGFloat, cameraY: CGFloat,
              viewHeight: CGFloat, worldLayer: SKNode, dt: TimeInterval) {
        // The marker lives in camera space so it stays pinned to the screen edge.
        if marker.parent == nil, let scene = worldLayer.scene, let camera = scene.camera {
            camera.addChild(marker)
            markerParent = camera
        }
        if sprite.parent == nil { worldLayer.addChild(sprite) }
        self.worldLayer = worldLayer

        let warned = chase.phase == .warning
        bannerTimer = max(0, bannerTimer - dt)
        if chase.lastEvent == .warned || chase.lastEvent == .appeared { bannerTimer = 1.6 }

        guard chase.isVisible || warned else {
            sprite.isHidden = true
            marker.isHidden = true
            return
        }

        if chase.isVisible {
            let body = chase.boss
            let isCaught = chase.phase == .caught
            if isCaught {
                if !wasCaught {
                    caughtElapsed = 0
                    laughPopupTimer = 0.08
                    laughPopupIndex = 0
                } else {
                    caughtElapsed += max(0, dt)
                }
            } else {
                caughtElapsed = 0
                laughPopupTimer = 0
            }
            wasCaught = isCaught

            let pose: ChaseBossPose
            switch chase.phase {
            case .caught: pose = caughtElapsed < 0.22 ? .grab : .laugh
            case .givingUp: pose = body.grounded ? .giveUp : .jump
            case .paused: pose = .idle
            default: pose = body.grounded ? .run(Int(body.stride / 22)) : .jump
            }
            sprite.texture = texture(pose)
            sprite.size = ChaseBossArt.spriteSize
            sprite.position = CGPoint(x: body.x, y: body.y)

            if isCaught && caughtElapsed >= 0.22 {
                let reduced = MotionEffectsPolicy.prefersReducedMotion
                let bounce = reduced ? 0 : CGFloat(abs(sin((caughtElapsed - 0.22) * 14.0)))
                sprite.xScale = 1.0 - bounce * 0.045
                sprite.yScale = 1.0 + bounce * 0.065

                laughPopupTimer -= max(0, dt)
                if laughPopupTimer <= 0 {
                    laughPopupTimer = 0.24
                    spawnLaughPopup(at: CGPoint(x: body.x, y: body.y + ChaseBossArt.spriteSize.height - 20), in: worldLayer, reduced: reduced)
                }
            } else {
                sprite.xScale = 1.0
                sprite.yScale = 1.0
            }
            sprite.isHidden = false
        } else {
            wasCaught = false
            sprite.xScale = 1.0
            sprite.yScale = 1.0
            sprite.isHidden = true
        }

        // Off-screen indicator: shown during the warning and whenever the boss is left of the edge.
        let bossOffscreen = chase.isVisible && chase.boss.x < cameraLeft + 30
        marker.isHidden = !(warned || bossOffscreen)
        guard !marker.isHidden else { return }
        let viewWidth = (worldLayer.scene?.size.width ?? 874)
        let pulse = 0.6 + 0.4 * sin(CACurrentMediaTime() * 12)
        marker.alpha = CGFloat(pulse)
        let gap = runnerX - chase.boss.x
        // Height follows the boss so the arrow points at where he is.
        let y = chase.isVisible ? max(-viewHeight * 0.4, min(viewHeight * 0.4, chase.boss.y + 60 - cameraY)) : 40
        marker.position = CGPoint(x: -viewWidth * 0.5 + 10, y: y)
        if warned {
            label.text = L10n.chaseBossWarning
        } else {
            label.text = bannerTimer > 0 ? L10n.chaseBossAppeared : "\(max(0, Int(gap / 10)))m"
        }
    }

    private func spawnLaughPopup(at headPos: CGPoint, in worldLayer: SKNode, reduced: Bool) {
        let side: CGFloat = laughPopupIndex.isMultiple(of: 2) ? 1 : -1
        let text = laughPopupIndex.isMultiple(of: 3) ? "HAHA!" : "HA!"
        laughPopupIndex += 1

        let node = SKNode()
        node.position = CGPoint(x: headPos.x + side * 34, y: headPos.y + CGFloat.random(in: -8...8))
        node.zPosition = GameConfig.playerZ + 4

        let shadow = SKLabelNode(fontNamed: "Menlo-Bold")
        shadow.text = text
        shadow.fontSize = laughPopupIndex.isMultiple(of: 3) ? 15 : 13
        shadow.fontColor = UIColor(white: 0.05, alpha: 0.92)
        shadow.position = CGPoint(x: 1.5, y: -1.5)
        node.addChild(shadow)

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = shadow.fontSize
        label.fontColor = UIColor(red: 1.0, green: 0.88, blue: 0.24, alpha: 1.0)
        node.addChild(label)

        node.zRotation = side * 0.16
        guard MotionEffectsPolicy.attachTransient(node, to: worldLayer) else { return }
        if reduced {
            node.run(.sequence([.fadeOut(withDuration: 0.45), .removeFromParent()]))
        } else {
            let pop = SKAction.sequence([.scale(to: 1.25, duration: 0.08), .scale(to: 1.0, duration: 0.10)])
            let drift = SKAction.moveBy(x: side * 24, y: 26, duration: 0.56)
            drift.timingMode = .easeOut
            node.run(.sequence([.group([pop, drift, .sequence([.wait(forDuration: 0.22), .fadeOut(withDuration: 0.34)])]), .removeFromParent()]))
        }
    }
}
