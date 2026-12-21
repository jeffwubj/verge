import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Pure geometry and timing for the optional wet-ink reward left after a REJECT stamp.
///
/// Endless split routes raise the press over the catwalk. A low imprint appears on the safe
/// roof past the stamp. Sliding or dashing through that imprint recovers a little energy.
/// Standing, jumping, or missing it does nothing. Daily runs never arm this.
enum StampInkBonus {
    /// Keep the full face below the HUD and above a runner on the upper deck.
    static let pressTravel: CGFloat = 80
    static let plateWidth: CGFloat = 108
    /// Matches `LevelBuilder.stampCrushHalfWidth`: the lethal face is 112pt wide.
    static let crushHalfWidth: CGFloat = 56
    /// Crush stays live for this long after the face lands, so the stomp itself still kills.
    static let settleDuration: TimeInterval = 0.10
    /// Longest frame the level simulation integrates. The crush lifts on the level step after
    /// the imprint opens, and physics may move the runner by this much in between.
    static let maxSimulationStep: TimeInterval = 0.05
    /// Time the runner needs, at their current speed, between the imprint opening and reaching it.
    static let reactionTime: TimeInterval = 0.12
    static let imprintWidth: CGFloat = 52
    /// Gap between the stamp face and the start of the imprint, so the two never overlap.
    static let gapAfterCrush: CGFloat = 12
    /// Keep the imprint clear of the takeoff lip the runner needs for the next gap.
    static let lipClearance: CGFloat = 28
    /// A runner already this close to the imprint when it opens cannot react, so skip it.
    static let minimumReactionDistance: CGFloat = 36
    /// Energy returned once. Smaller than a clean overhead slide (`slideEnergyGain` 0.18).
    static let energyGain: Double = 0.12

    struct Plan: Equatable {
        /// World-space imprint. Bottom sits on the roof; height covers a slide and a dash.
        var rect: CGRect
    }

    /// Places the imprint on the safe right-hand span of the stamp roof.
    /// Returns nil when that span is too short, which leaves the stamp unchanged.
    static func plan(roof: CGRect, anchorX: CGFloat) -> Plan? {
        let minX = anchorX + crushHalfWidth + gapAfterCrush
        let maxX = minX + imprintWidth
        guard maxX <= roof.maxX - lipClearance, minX >= roof.minX else { return nil }
        // Tall enough that a dash (full height) and a slide (10pt) both overlap it,
        // but low enough that the mark reads as ink on the roof rather than a wall.
        let rect = CGRect(x: minX, y: roof.maxY, width: imprintWidth, height: 22)
        return Plan(rect: rect)
    }

    /// True when the runner can still reach `plan` after the hazard has cleared.
    ///
    /// Uses the runner's live speed rather than a fixed pace: the same 0.10 s settle carries a
    /// late-run or freshly dashed runner several times farther than one leaving the office,
    /// and a fixed distance that is generous at 220pt/s is a single frame at top speed.
    static func isReachable(plan: Plan, playerX: CGFloat, playerSpeedX: CGFloat) -> Bool {
        let lead = plan.rect.minX - playerX
        return lead >= max(minimumReactionDistance, playerSpeedX * CGFloat(reactionTime))
    }

    /// The landed face stays lethal past the normal settle when the runner is already under
    /// it or would reach it before the crush lifts. Speed only counts toward the face: a
    /// runner who has cleared it cannot come back.
    static func runnerThreatened(
        playerX: CGFloat,
        playerHalfWidth: CGFloat,
        playerSpeedX: CGFloat,
        anchorX: CGFloat
    ) -> Bool {
        let margin: CGFloat = 4
        if abs(playerX - anchorX) <= crushHalfWidth + playerHalfWidth + margin { return true }
        guard playerX < anchorX else { return false }
        let reach = max(0, playerSpeedX) * CGFloat(maxSimulationStep)
        return playerX + playerHalfWidth + reach >= anchorX - crushHalfWidth - margin
    }

    static func collects(plan: Plan, playerRect: CGRect, sliding: Bool, dashing: Bool) -> Bool {
        guard sliding || dashing else { return false }
        return playerRect.intersects(plan.rect)
    }
}

/// Runtime state stored on the stamp's `LegState` while the wet-ink reward is armed.
struct StampInkState {
    enum Phase: Equatable {
        /// Stamp has not landed yet. Nothing is drawn.
        case waiting
        /// Face has landed; crush is still lethal and the imprint is only a faint preview.
        case settling
        /// Crush has lifted. Sliding or dashing through the imprint pays once.
        case open
        case claimed
        /// Missed, skipped, or the runner left the roof. No penalty.
        case expired
    }

    var route: SplitRoute?
    var phase: Phase
    var plan: StampInkBonus.Plan?
    var settleTimer: TimeInterval
    /// Legacy stamps without a split lift their crush only for an open imprint.
    var crushLifted = false
    var previewNode: SKNode?
    var imprintNode: SKNode?

    init() {
        phase = .waiting
        plan = nil
        settleTimer = 0
        previewNode = nil
        imprintNode = nil
    }
}

/// Draws the wet-ink imprint from shape nodes so no new art is required.
/// The mark is a dark puddle with a bright rim and a chevron, so it stays readable
/// without relying on color alone. Reduce Motion holds the mark steady.
@MainActor
enum StampInkVisualBuilder {
    // Shared 5×7 pixel lettering for the moving face and its permanent roof print.
    private static let plateTexture: SKTexture = {
        let canvas = PixelCanvas(width: 43, height: 13)
        let paper = RGBA.rgb(255, 248, 208)
        canvas.fillRect(0, 0, 43, 13, .rgb(74, 9, 24))
        canvas.fillRect(1, 1, 41, 11, .rgb(203, 26, 42))
        canvas.strokeRect(1, 1, 41, 11, paper)
        let e = [31, 16, 16, 30, 16, 16, 31]
        let letters = [[30, 17, 17, 30, 20, 18, 17], e, [7, 2, 2, 2, 2, 18, 12],
                       e, [15, 16, 16, 16, 16, 16, 15], [31, 4, 4, 4, 4, 4, 4]]
        for (i, rows) in letters.enumerated() {
            for (y, bits) in rows.enumerated() {
                for x in 0..<5 where bits & (16 >> x) != 0 {
                    canvas.set(4 + i * 6 + x, y + 3, paper)
                }
            }
        }
        let texture = SKTexture(image: canvas.image() ?? UIImage())
        texture.filteringMode = .nearest
        return texture
    }()

    static func rejectPlate(at point: CGPoint) -> SKSpriteNode {
        let plate = SKSpriteNode(texture: plateTexture, size: CGSize(width: StampInkBonus.plateWidth, height: 32))
        plate.name = "stamp.reject"
        plate.position = point
        plate.zPosition = 1
        return plate
    }

    static func makePreview(plan: StampInkBonus.Plan, theme: ThemePalette) -> SKNode {
        let node = makeMark(plan: plan, theme: theme, bright: false)
        node.alpha = 0.45
        return node
    }

    static func makeImprint(plan: StampInkBonus.Plan, theme: ThemePalette) -> SKNode {
        makeMark(plan: plan, theme: theme, bright: true)
    }

    static func playClaim(_ node: SKNode) {
        node.removeAllActions()
        if MotionEffectsPolicy.prefersReducedMotion {
            node.alpha = 0.2
            return
        }
        node.run(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.15, duration: 0.18),
            SKAction.removeFromParent()
        ]))
    }

    static func playExpire(_ node: SKNode) {
        node.removeAllActions()
        if MotionEffectsPolicy.prefersReducedMotion {
            node.removeFromParent()
            return
        }
        node.run(SKAction.sequence([
            SKAction.fadeOut(withDuration: 0.16),
            SKAction.removeFromParent()
        ]))
    }

    private static func makeMark(plan: StampInkBonus.Plan, theme: ThemePalette, bright: Bool) -> SKNode {
        let root = SKNode()
        root.zPosition = 8
        let rect = plan.rect

        let puddle = SKShapeNode(rect: CGRect(x: rect.minX, y: rect.minY + 1, width: rect.width, height: 7), cornerRadius: 1)
        puddle.fillColor = UIColor(red: 0.45, green: 0.08, blue: 0.10, alpha: bright ? 0.92 : 0.55)
        puddle.strokeColor = theme.accent.withAlphaComponent(bright ? 0.95 : 0.4)
        puddle.lineWidth = 1.5
        puddle.zPosition = 0
        root.addChild(puddle)

        // Chevron points along the run, the same language as the slide cue, so the
        // optional action is readable without color or sound.
        let chevron = SKShapeNode()
        let path = CGMutablePath()
        let cx = rect.midX
        let cy = rect.minY + 16
        path.move(to: CGPoint(x: cx - 7, y: cy + 5))
        path.addLine(to: CGPoint(x: cx, y: cy))
        path.addLine(to: CGPoint(x: cx - 7, y: cy - 5))
        path.move(to: CGPoint(x: cx + 1, y: cy + 5))
        path.addLine(to: CGPoint(x: cx + 8, y: cy))
        path.addLine(to: CGPoint(x: cx + 1, y: cy - 5))
        chevron.path = path
        chevron.strokeColor = bright ? theme.accent : theme.accent.withAlphaComponent(0.5)
        chevron.lineWidth = 2
        chevron.lineCap = .square
        chevron.zPosition = 1
        root.addChild(chevron)

        if bright && !MotionEffectsPolicy.prefersReducedMotion {
            let pulse = SKAction.sequence([
                SKAction.fadeAlpha(to: 0.72, duration: 0.28),
                SKAction.fadeAlpha(to: 1.0, duration: 0.28)
            ])
            root.run(SKAction.repeatForever(pulse), withKey: "ink.pulse")
        }
        return root
    }
}
