import CoreGraphics
import SpriteKit
import UIKit

/// Draws one crane charge rail and its feedback using only generated shapes, no new art.
///
/// Readability does not depend on color or text: an armed rail sits in an industrial steel
/// trough with a segmented conductive copper/amber rail, dark insulator brackets, a crisp
/// downward slide chevron at its start, and a bolted arch gate with indicator lamps at its
/// end; a completed rail illuminates solid and raises a check mark; a missed or broken rail
/// dims with a small cross. Reduce Motion keeps every state change but drops the travelling
/// pulse and the burst.
@MainActor
public enum CraneChargeRailVisuals {
    /// Scene-graph name prefix so tests and cleanup can find rail nodes.
    public static let nodeName = "crane.chargeRail"

    private static let bandHeight: CGFloat = 4
    private static let chevronSize: CGFloat = 12
    private static let steelDark = UIColor(red: 0.10, green: 0.14, blue: 0.20, alpha: 1)
    private static let steelMid = UIColor(red: 0.27, green: 0.34, blue: 0.43, alpha: 1)
    private static let steelLight = UIColor(red: 0.62, green: 0.70, blue: 0.79, alpha: 1)
    private static let copperIdle = UIColor(red: 0.98, green: 0.66, blue: 0.22, alpha: 0.96)
    private static let copperHot = UIColor(red: 1.0, green: 0.92, blue: 0.56, alpha: 1.0)
    private static let chargedGlow = UIColor(red: 0.64, green: 0.98, blue: 1.0, alpha: 1.0)
    private static let outline = UIColor(white: 0.05, alpha: 0.95)

    public static func makeRail(deckID: Int, span: CraneRailSpan, reducedMotion: Bool) -> SKNode {
        let root = SKNode()
        root.name = "\(nodeName).\(deckID)"
        root.zPosition = GameConfig.overheadObstacleZ - 1

        // Industrial dark steel trough base anchored along the crane deck top.
        let trough = SKShapeNode(rect: CGRect(
            x: span.startX - 4,
            y: span.deckTopY - 1,
            width: span.length + 8,
            height: bandHeight + 3
        ), cornerRadius: 1.5)
        trough.name = "rail.trough"
        trough.fillColor = steelDark
        trough.strokeColor = outline
        trough.lineWidth = 1
        trough.zPosition = 0
        root.addChild(trough)

        // Bolted end-flange brackets anchoring the trough to the crane beam.
        for bx in [span.startX - 4, span.endX - 1] {
            let bracket = SKSpriteNode(color: steelMid, size: CGSize(width: 5, height: 6))
            bracket.anchorPoint = .zero
            bracket.position = CGPoint(x: bx, y: span.deckTopY - 1)
            bracket.zPosition = 0.05
            trough.addChild(bracket)
        }

        // Conductive copper/amber charge rail seated inside the steel trough.
        let band = SKShapeNode(rect: CGRect(
            x: span.startX,
            y: span.deckTopY + 1.5,
            width: span.length,
            height: bandHeight
        ), cornerRadius: 1)
        band.name = "rail.band"
        band.fillColor = copperIdle
        band.strokeColor = outline
        band.lineWidth = 1
        band.zPosition = 0.2
        root.addChild(band)

        // Specular core highlight + dark ceramic insulator brackets segmenting the rail.
        let core = SKSpriteNode(color: UIColor.white.withAlphaComponent(0.55),
                                size: CGSize(width: max(0, span.length - 2), height: 1.2))
        core.anchorPoint = .zero
        core.position = CGPoint(x: span.startX + 1, y: span.deckTopY + 3.8)
        core.zPosition = 0.05
        band.addChild(core)

        let strideStep: CGFloat = 26
        var ix = span.startX + strideStep
        while ix < span.endX - 10 {
            let insulator = SKSpriteNode(color: steelDark, size: CGSize(width: 4, height: bandHeight + 2.5))
            insulator.position = CGPoint(x: ix, y: span.deckTopY + 3.2)
            insulator.zPosition = 0.1
            band.addChild(insulator)
            let clamp = SKSpriteNode(color: steelLight, size: CGSize(width: 2, height: 1.5))
            clamp.position = CGPoint(x: ix, y: span.deckTopY + 1.0)
            clamp.zPosition = 0.12
            band.addChild(clamp)
            ix += strideStep
        }

        // Start marker: crisp outlined downward slide chevron above the rail entry.
        let chevron = SKShapeNode(path: chevronPath())
        chevron.name = "rail.start"
        chevron.position = CGPoint(x: span.startX, y: span.deckTopY + 26)
        chevron.fillColor = UIColor(white: 1.0, alpha: 0.96)
        chevron.strokeColor = outline
        chevron.lineWidth = 1.4
        chevron.zPosition = 0.35
        let upperTick = SKShapeNode(path: smallChevronPath())
        upperTick.position = CGPoint(x: 0, y: 7)
        upperTick.fillColor = copperIdle
        upperTick.strokeColor = outline
        upperTick.lineWidth = 1.0
        chevron.addChild(upperTick)
        root.addChild(chevron)

        // End gate: bolted industrial stanchion arch with crossbeam and glowing indicator nodes.
        let gate = SKShapeNode(path: gatePath(height: 16))
        gate.name = "rail.end"
        gate.position = CGPoint(x: span.endX, y: span.deckTopY)
        gate.strokeColor = steelLight
        gate.lineWidth = 2.4
        gate.lineCap = .square
        gate.zPosition = 0.3
        let gateOutline = SKShapeNode(path: gatePath(height: 16))
        gateOutline.strokeColor = outline
        gateOutline.lineWidth = 4.4
        gateOutline.lineCap = .square
        gateOutline.zPosition = -0.05
        gate.addChild(gateOutline)
        // Bolted base footing plates.
        for sx: CGFloat in [-6, 6] {
            let plate = SKSpriteNode(color: steelDark, size: CGSize(width: 5, height: 3))
            plate.position = CGPoint(x: sx, y: 1.5)
            plate.zPosition = 0.05
            gate.addChild(plate)
            // Glowing corner indicator lamp on top of each stanchion.
            let lamp = SKShapeNode(circleOfRadius: 2.3)
            lamp.fillColor = copperHot
            lamp.strokeColor = outline
            lamp.lineWidth = 0.9
            lamp.position = CGPoint(x: sx, y: 16.5)
            lamp.zPosition = 0.1
            gate.addChild(lamp)
        }
        root.addChild(gate)

        if !reducedMotion {
            let pulse = SKShapeNode(circleOfRadius: 3.2)
            pulse.name = "rail.pulse"
            pulse.fillColor = copperHot
            pulse.strokeColor = UIColor.white
            pulse.lineWidth = 1.0
            pulse.position = CGPoint(x: span.startX, y: span.deckTopY + bandHeight + 1.5)
            pulse.zPosition = 0.4
            let halo = SKShapeNode(circleOfRadius: 6)
            halo.fillColor = copperIdle.withAlphaComponent(0.32)
            halo.strokeColor = .clear
            halo.zPosition = -0.1
            pulse.addChild(halo)
            root.addChild(pulse)
            pulse.run(.repeatForever(.sequence([
                .moveTo(x: span.endX, duration: 0.85),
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
        case .armed:
            band?.fillColor = copperIdle
            band?.alpha = 1.0
        case .charging:
            band?.fillColor = copperHot
            band?.strokeColor = UIColor.white
            band?.alpha = 1.0
        case .charged:
            band?.fillColor = chargedGlow
            band?.strokeColor = UIColor.white
            band?.lineWidth = 2
            band?.alpha = 1.0
            start?.isHidden = true
            end?.isHidden = true
            root.addChild(resultMark(success: true, at: root))
        case .capped, .missed, .broken, .withdrawn:
            band?.fillColor = steelMid.withAlphaComponent(0.55)
            band?.strokeColor = steelLight.withAlphaComponent(0.5)
            band?.alpha = 0.55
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
            let spark = SKShapeNode(circleOfRadius: 2.2)
            spark.fillColor = i.isMultiple(of: 2) ? copperHot : chargedGlow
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
        path.move(to: CGPoint(x: -s * 0.52, y: s * 0.42))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.52))
        path.addLine(to: CGPoint(x: s * 0.52, y: s * 0.42))
        path.addLine(to: CGPoint(x: s * 0.52 - 3.0, y: s * 0.42))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.52 + 3.4))
        path.addLine(to: CGPoint(x: -s * 0.52 + 3.0, y: s * 0.42))
        path.closeSubpath()
        return path
    }

    private static func smallChevronPath() -> CGPath {
        let path = CGMutablePath()
        let s = chevronSize * 0.62
        path.move(to: CGPoint(x: -s * 0.5, y: s * 0.4))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.45))
        path.addLine(to: CGPoint(x: s * 0.5, y: s * 0.4))
        path.addLine(to: CGPoint(x: s * 0.5 - 2.0, y: s * 0.4))
        path.addLine(to: CGPoint(x: 0, y: -s * 0.45 + 2.4))
        path.addLine(to: CGPoint(x: -s * 0.5 + 2.0, y: s * 0.4))
        path.closeSubpath()
        return path
    }

    private static func gatePath(height: CGFloat) -> CGPath {
        let path = CGMutablePath()
        // Dual stanchions joined by a slightly arched top crossbeam.
        path.move(to: CGPoint(x: -6, y: 0))
        path.addLine(to: CGPoint(x: -6, y: height))
        path.addQuadCurve(to: CGPoint(x: 6, y: height), control: CGPoint(x: 0, y: height + 3))
        path.addLine(to: CGPoint(x: 6, y: 0))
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
        mark.strokeColor = success ? chargedGlow : UIColor(white: 1.0, alpha: 0.72)
        mark.lineWidth = 2.6
        mark.lineCap = .round
        let backing = SKShapeNode(path: path)
        backing.strokeColor = outline
        backing.lineWidth = 4.6
        backing.lineCap = .round
        backing.zPosition = -0.1
        mark.addChild(backing)
        if let end = root.childNode(withName: "rail.end") {
            mark.position = CGPoint(x: end.position.x, y: end.position.y + 26)
        }
        return mark
    }
}
