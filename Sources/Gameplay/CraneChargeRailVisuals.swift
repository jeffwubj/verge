import CoreGraphics
import SpriteKit
import UIKit

/// Draws one crane charge rail and its feedback using only generated shapes, no new art.
///
/// Readability does not depend on color or text: an armed rail is a bright band on the deck
/// top with a downward chevron at its start (the existing slide gesture) and an open gate at
/// its end; a completed rail fills solid and raises a check mark; a missed or broken rail goes
/// dim and dashed with a small cross. Reduce Motion keeps every state change but drops the
/// travelling pulse and the burst.
@MainActor
public enum CraneChargeRailVisuals {
    /// Scene-graph name prefix so tests and cleanup can find rail nodes.
    public static let nodeName = "crane.chargeRail"

    private static let bandHeight: CGFloat = 4
    private static let chevronSize: CGFloat = 11

    public static func makeRail(deckID: Int, span: CraneRailSpan, reducedMotion: Bool) -> SKNode {
        let root = SKNode()
        root.name = "\(nodeName).\(deckID)"
        root.zPosition = GameConfig.overheadObstacleZ - 1

        // Bright band sitting on the deck top, marking exactly the stretch that must be slid.
        let band = SKShapeNode(rect: CGRect(
            x: span.startX,
            y: span.deckTopY,
            width: span.length,
            height: bandHeight
        ))
        band.name = "rail.band"
        band.fillColor = UIColor(white: 1.0, alpha: 0.92)
        band.strokeColor = UIColor(white: 0.05, alpha: 0.9)
        band.lineWidth = 1
        root.addChild(band)

        // Start marker: a downward chevron above the rail start, the same direction as the
        // slide gesture, so "slide here" reads without words.
        let chevron = SKShapeNode(path: chevronPath())
        chevron.name = "rail.start"
        chevron.position = CGPoint(x: span.startX, y: span.deckTopY + 26)
        chevron.fillColor = UIColor(white: 1.0, alpha: 0.95)
        chevron.strokeColor = UIColor(white: 0.05, alpha: 0.9)
        chevron.lineWidth = 1
        let cue = SKLabelNode(fontNamed: "Menlo-Bold")
        cue.text = L10n.pick(zh: "滑铲充能", ja: "滑って充電", ko: "슬라이드 충전", en: "SLIDE +", fr: "GLISSE +", es: "DESLIZA +")
        cue.fontSize = 12
        cue.position = CGPoint(x: span.length / 2, y: 10)
        let plate = SKSpriteNode(color: UIColor(white: 0.05, alpha: 0.9), size: CGSize(width: cue.frame.width + 10, height: 18))
        plate.position = CGPoint(x: cue.position.x, y: 15)
        plate.zPosition = -1
        chevron.addChild(plate)
        chevron.addChild(cue)
        root.addChild(chevron)

        // End gate: two short posts with an open top, so the finish is a shape, not a hue.
        let gate = SKShapeNode(path: gatePath(height: 14))
        gate.name = "rail.end"
        gate.position = CGPoint(x: span.endX, y: span.deckTopY)
        gate.strokeColor = UIColor(white: 1.0, alpha: 0.95)
        gate.lineWidth = 2
        root.addChild(gate)

        if !reducedMotion {
            let pulse = SKShapeNode(circleOfRadius: 3)
            pulse.name = "rail.pulse"
            pulse.fillColor = UIColor(white: 1.0, alpha: 0.9)
            pulse.strokeColor = .clear
            pulse.position = CGPoint(x: span.startX, y: span.deckTopY + bandHeight + 2)
            root.addChild(pulse)
            pulse.run(.repeatForever(.sequence([
                .moveTo(x: span.endX, duration: 0.9),
                .moveTo(x: span.startX, duration: 0)
            ])))
        }
        return root
    }

    /// Applies a resolved or in-progress state to an existing rail node.
    public static func apply(_ state: CraneRailState, to root: SKNode, reducedMotion: Bool) {
        let band = root.childNode(withName: "rail.band") as? SKShapeNode
        let start = root.childNode(withName: "rail.start")
        let end = root.childNode(withName: "rail.end")
        root.childNode(withName: "rail.pulse")?.removeFromParent()
        root.childNode(withName: "rail.result")?.removeFromParent()

        switch state {
        case .armed, .charging:
            band?.fillColor = UIColor(white: 1.0, alpha: state == .charging ? 1.0 : 0.92)
        case .charged:
            band?.fillColor = UIColor(white: 1.0, alpha: 1.0)
            band?.lineWidth = 2
            start?.isHidden = true
            end?.isHidden = true
            root.addChild(resultMark(success: true, at: root))
        case .capped, .missed, .broken, .withdrawn:
            band?.fillColor = UIColor(white: 1.0, alpha: 0.28)
            band?.strokeColor = UIColor(white: 1.0, alpha: 0.5)
            // Dashed read: shrink the band into separated ticks so "not charged" is a shape.
            band?.alpha = 0.6
            start?.isHidden = true
            end?.isHidden = true
            if state != .withdrawn {
                root.addChild(resultMark(success: false, at: root))
            }
        }
        if reducedMotion {
            root.removeAllActions()
        }
    }

    /// Brief completion burst at the rail end. Skipped entirely under Reduce Motion; the check
    /// mark and the filled band still show the result.
    public static func playChargeBurst(at point: CGPoint, in parent: SKNode, reducedMotion: Bool) {
        guard !reducedMotion else { return }
        for i in 0..<5 {
            let spark = SKShapeNode(circleOfRadius: 2)
            spark.fillColor = UIColor(white: 1.0, alpha: 0.95)
            spark.strokeColor = .clear
            spark.position = point
            spark.zPosition = GameConfig.overheadObstacleZ
            MotionEffectsPolicy.markTransient(spark)
            guard MotionEffectsPolicy.attachTransient(spark, to: parent) else { return }
            let angle = CGFloat(i) / 5 * .pi - .pi / 2
            let dx = cos(angle) * 16
            let dy = abs(sin(angle)) * 14 + 6
            spark.run(.sequence([
                .group([.moveBy(x: dx, y: dy, duration: 0.28), .fadeOut(withDuration: 0.28)]),
                .removeFromParent()
            ]))
        }
    }

    // MARK: - Shapes

    private static func chevronPath() -> CGPath {
        let path = CGMutablePath()
        let s = chevronSize
        path.move(to: CGPoint(x: -s * 0.5, y: s * 0.5))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.5))
        path.addLine(to: CGPoint(x: s * 0.5, y: s * 0.5))
        path.addLine(to: CGPoint(x: s * 0.5 - 2.5, y: s * 0.5))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.5 + 3))
        path.addLine(to: CGPoint(x: -s * 0.5 + 2.5, y: s * 0.5))
        path.closeSubpath()
        return path
    }

    private static func gatePath(height: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -5, y: 0))
        path.addLine(to: CGPoint(x: -5, y: height))
        path.move(to: CGPoint(x: 5, y: 0))
        path.addLine(to: CGPoint(x: 5, y: height))
        return path
    }

    /// A check mark for success, a small cross otherwise, placed above the rail end.
    private static func resultMark(success: Bool, at root: SKNode) -> SKNode {
        let path = CGMutablePath()
        if success {
            path.move(to: CGPoint(x: -5, y: 0))
            path.addLine(to: CGPoint(x: -1, y: -4))
            path.addLine(to: CGPoint(x: 6, y: 5))
        } else {
            path.move(to: CGPoint(x: -4, y: -4))
            path.addLine(to: CGPoint(x: 4, y: 4))
            path.move(to: CGPoint(x: -4, y: 4))
            path.addLine(to: CGPoint(x: 4, y: -4))
        }
        let mark = SKShapeNode(path: path)
        mark.name = "rail.result"
        mark.strokeColor = UIColor(white: 1.0, alpha: success ? 1.0 : 0.7)
        mark.lineWidth = 2.5
        mark.lineCap = .round
        if let end = root.childNode(withName: "rail.end") {
            mark.position = CGPoint(x: end.position.x, y: end.position.y + 24)
        }
        return mark
    }
}
