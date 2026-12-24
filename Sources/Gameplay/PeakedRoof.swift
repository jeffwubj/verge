import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// City-matched architectural style for pitched/peaked endless rooftops.
public enum PeakedRoofStyle: String, Equatable, CaseIterable {
    /// Classic steep slate gable / mansard with dormer window, brick chimney, and iron finial.
    case gable
    /// Sweeping curved-eave East Asian pagoda / gable ridge with glazed tiles and ridge horns.
    case pagoda
    /// Sunlit Mediterranean terracotta clay tile peak with stucco pediment and oculus vent.
    case terracotta

    public static func style(for city: GameCity) -> PeakedRoofStyle {
        switch city {
        case .newYork, .london, .sanFrancisco:
            return .gable
        case .tokyo, .beijing, .shanghai, .bangkok:
            return .pagoda
        case .barcelona, .losAngeles:
            return .terracotta
        }
    }
}

/// Geometry and style of one stepped peaked roof mounted on an ordinary endless rooftop.
///
/// The collision surface is a symmetric staircase of nested AABB slabs whose risers are
/// `<= 5.0pt` (safely inside `PlayerController`'s `6.0pt` auto-step tolerance) and whose
/// treads are `>= 12.0pt` (safely wider than `maxSubstepDisplacement = 8.0pt`). A runner
/// can sprint straight up and over the peak at any run speed without tripping, or leap off
/// the elevated ridge for an extra-high arc.
public struct PeakedRoofPlacement: Equatable {
    public let chunkIndex: Int
    public let style: PeakedRoofStyle
    public let roofY: CGFloat
    public let peakMinX: CGFloat
    public let peakMaxX: CGFloat
    public let apexMinX: CGFloat
    public let apexMaxX: CGFloat
    public let peakHeight: CGFloat
    public let stepRects: [CGRect]

    public var peakWidth: CGFloat { peakMaxX - peakMinX }
    public var apexY: CGFloat { roofY + peakHeight }
    public var apexMidX: CGFloat { (apexMinX + apexMaxX) * 0.5 }
    public var footprintRect: CGRect {
        CGRect(x: peakMinX, y: roofY, width: peakWidth, height: peakHeight)
    }
}

/// Deterministic, side-effect-free planner for endless-mode peaked roofs.
///
/// Uses its own hash stream (`seedSalt`) so daily/legacy layouts and endless layout RNG
/// draws remain completely untouched.
public enum PeakedRoofPlanner {
    /// Distinct salt for the peaked-roof stream.
    public static let seedSalt: UInt64 = 0x5065_616B_526F_6F66
    /// Never place peaks on the launch office, opening roof, or early tutorial chunks.
    public static let minChunkIndex = 4
    /// Narrowest roof eligible to host a peaked structure with generous flat runways.
    public static let minRoofWidth: CGFloat = 260
    /// Flat entry runway kept before the peak starts.
    public static let minEntryRunway: CGFloat = 64
    /// Flat exit runway kept after the peak finishes before the takeoff edge.
    public static let minExitRunway: CGFloat = 64
    /// Minimum chunk index delta between two peaked roofs (at least 2 ordinary chunks between them).
    public static let minChunkCooldown = 3
    /// Upper world-Y cap so the peak silhouette and finial stay cleanly inside the 320pt viewport.
    public static let maxPeakTopY: CGFloat = 248

    /// Per-city probability on eligible roofs. Historic/gabled cities roll slightly higher.
    public static func chance(for city: GameCity) -> Double {
        switch city {
        case .london, .beijing, .tokyo, .barcelona:
            return 0.30
        case .shanghai, .bangkok:
            return 0.26
        case .newYork, .sanFrancisco, .losAngeles:
            return 0.22
        }
    }

    /// Deterministic per-chunk roll in `0..<1` that never touches `LevelBuilder.rng`.
    public static func roll(seed: UInt64, chunkIndex: Int) -> Double {
        var rng = SeededRNG(
            seed: seed ^ seedSalt ^ (UInt64(truncatingIfNeeded: max(0, chunkIndex)) &* 0x9E37_79B9_7F4A_7C15)
        )
        _ = rng.next()
        return Double(rng.next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// Builds symmetric stepped AABB slabs from bottom to apex.
    public static func buildStepRects(
        roofY: CGFloat,
        peakMinX: CGFloat,
        treadWidth: CGFloat,
        apexWidth: CGFloat,
        heights: [CGFloat]
    ) -> [CGRect] {
        guard !heights.isEmpty else { return [] }
        let totalWidth = CGFloat(heights.count - 1) * 2 * treadWidth + apexWidth
        return heights.enumerated().map { index, height in
            let inset = CGFloat(index) * treadWidth
            return CGRect(
                x: peakMinX + inset,
                y: roofY,
                width: totalWidth - 2 * inset,
                height: height
            )
        }
    }

    /// Plans a peaked roof on an eligible endless `.roof` chunk, or returns `nil`.
    public static func plan(
        seed: UInt64,
        isEndless: Bool,
        city: GameCity,
        chunkIndex: Int,
        chunkType: SequenceType,
        roofFrame: CGRect,
        isTrafficChunk: Bool,
        hasSplitRoute: Bool,
        hasSetPiece: Bool,
        isStepUpReward: Bool,
        isSteepDrop: Bool,
        obstacles: [CGRect],
        referenceSpeed: CGFloat,
        lastPlacedIndex: Int,
        forceRoll: Bool = false
    ) -> PeakedRoofPlacement? {
        guard isEndless, chunkIndex >= minChunkIndex, chunkType == .roof else { return nil }
        guard !isTrafficChunk, !hasSplitRoute, !hasSetPiece, !isStepUpReward, !isSteepDrop else { return nil }
        guard chunkIndex - lastPlacedIndex >= minChunkCooldown else { return nil }
        guard roofFrame.width >= minRoofWidth else { return nil }

        // Select stepped profile scaled to roof width. None uses height 22 (reserved for endlessStepHeight).
        let heights: [CGFloat]
        let treadWidth: CGFloat
        let apexWidth: CGFloat
        if roofFrame.width >= 512 {
            heights = [5.0, 10.0, 15.0, 20.0, 24.0]
            treadWidth = 16.0
            apexWidth = 28.0
        } else if roofFrame.width >= 352 {
            heights = [5.0, 10.0, 15.0, 20.0]
            treadWidth = 16.0
            apexWidth = 24.0
        } else {
            heights = [4.5, 9.0, 13.5, 18.0]
            treadWidth = 12.0
            apexWidth = 20.0
        }

        let peakHeight = heights.last ?? 20.0
        guard roofFrame.maxY + peakHeight <= maxPeakTopY else { return nil }

        let ascentWidth = CGFloat(heights.count - 1) * treadWidth
        let totalWidth = ascentWidth * 2 + apexWidth
        let minPeakX = roofFrame.minX + minEntryRunway

        // Ensure a runner coasting off the apex at `referenceSpeed` touches back down on flat roof
        // well before the takeoff edge.
        let fallTime = (2.0 * peakHeight / GameConfig.gravity).squareRoot()
        let descentRun = max(0, referenceSpeed) * fallTime
        let requiredApexToEdge = max(ascentWidth + minExitRunway, descentRun + 54.0)
        let maxPeakX = min(
            roofFrame.maxX - minExitRunway - totalWidth,
            roofFrame.maxX - requiredApexToEdge - ascentWidth - apexWidth
        )
        guard maxPeakX >= minPeakX else { return nil }

        // Center harmoniously on the roof, while keeping the seam probe window clear of ascending faces.
        var peakMinX = min(maxPeakX, max(minPeakX, roofFrame.midX - totalWidth * 0.5))
        let seamProbeX = roofFrame.maxX - 210.0
        if seamProbeX >= peakMinX - 10.0 && seamProbeX <= peakMinX + ascentWidth + 10.0 {
            let shiftedLeft = seamProbeX - 12.0 - ascentWidth
            let shiftedRight = seamProbeX + 12.0
            if shiftedLeft >= minPeakX && shiftedLeft <= maxPeakX {
                peakMinX = shiftedLeft
            } else if shiftedRight >= minPeakX && shiftedRight <= maxPeakX {
                peakMinX = shiftedRight
            } else {
                return nil
            }
        }
        peakMinX = peakMinX.rounded()

        let peakMaxX = peakMinX + totalWidth
        let apexMinX = peakMinX + ascentWidth
        let apexMaxX = apexMinX + apexWidth

        // Keep obstacles (both low boxes and overhead beams) clear of the peak and its landing run.
        let clearLeft = peakMinX - 72.0
        let clearRight = max(peakMaxX + 64.0, apexMaxX + descentRun + 84.0)
        for obstacle in obstacles {
            if obstacle.maxX > clearLeft && obstacle.minX < clearRight {
                return nil
            }
        }

        if !forceRoll {
            guard roll(seed: seed, chunkIndex: chunkIndex) < chance(for: city) else { return nil }
        }

        let rects = buildStepRects(
            roofY: roofFrame.maxY,
            peakMinX: peakMinX,
            treadWidth: treadWidth,
            apexWidth: apexWidth,
            heights: heights
        )
        return PeakedRoofPlacement(
            chunkIndex: chunkIndex,
            style: PeakedRoofStyle.style(for: city),
            roofY: roofFrame.maxY,
            peakMinX: peakMinX,
            peakMaxX: peakMaxX,
            apexMinX: apexMinX,
            apexMaxX: apexMaxX,
            peakHeight: peakHeight,
            stepRects: rects
        )
    }
}

// MARK: - Architectural visuals

/// Renders a crisp, city-matched pitched roof aligned tightly with the stepped collision profile.
@MainActor
enum PeakedRoofVisualBuilder {
    static let nodeName = "peakedRoof"

    static func build(
        placement: PeakedRoofPlacement,
        city: GameCity,
        theme: ThemePalette
    ) -> SKNode {
        let root = SKNode()
        root.name = nodeName
        root.zPosition = 2.0

        switch placement.style {
        case .gable:
            drawGable(placement: placement, theme: theme, into: root)
        case .pagoda:
            drawPagoda(placement: placement, city: city, theme: theme, into: root)
        case .terracotta:
            drawTerracotta(placement: placement, theme: theme, into: root)
        }

        return root
    }

    // MARK: - Style 1: Classic Steep Gable / Mansard (NY, London, SF)

    private static func drawGable(placement: PeakedRoofPlacement, theme: ThemePalette, into root: SKNode) {
        let baseY = placement.roofY
        let leftX = placement.peakMinX - 5
        let rightX = placement.peakMaxX + 5
        let midX = placement.apexMidX
        let peakY = placement.apexY + 5

        let outline = UIColor(red: 0.06, green: 0.08, blue: 0.13, alpha: 1)
        let slateBase = UIColor(red: 0.24, green: 0.29, blue: 0.37, alpha: 1)
            .peakedBlended(with: theme.buildingTint, fraction: 0.22)
        let slateLit = slateBase.peakedBlended(with: .white, fraction: 0.18)
        let slateShade = slateBase.peakedBlended(with: .black, fraction: 0.26)
        let zinc = UIColor(red: 0.62, green: 0.69, blue: 0.76, alpha: 1)
            .peakedBlended(with: theme.midTint, fraction: 0.18)
        let brick = UIColor(red: 0.56, green: 0.27, blue: 0.22, alpha: 1)
            .peakedBlended(with: theme.buildingTint, fraction: 0.18)

        // Warm eaves shadow cast onto the base rooftop.
        addBlock(into: root, x: leftX - 2, y: baseY - 2, w: (rightX - leftX) + 4, h: 3,
                 color: UIColor.black.withAlphaComponent(0.32), z: 0.0)

        // Brick chimney tucked onto the lower right slope (behind roof ridge).
        let chimX = midX + placement.peakWidth * 0.24
        let chimBaseY = baseY + placement.peakHeight * 0.34
        addBlock(into: root, x: chimX - 1, y: chimBaseY, w: 12, h: 17, color: outline, z: 0.05)
        addBlock(into: root, x: chimX, y: chimBaseY + 1, w: 10, h: 15, color: brick, z: 0.07)
        addBlock(into: root, x: chimX + 6, y: chimBaseY + 1, w: 4, h: 15,
                 color: brick.peakedBlended(with: .black, fraction: 0.25), z: 0.08)
        addBlock(into: root, x: chimX - 2, y: chimBaseY + 15, w: 14, h: 3, color: zinc, z: 0.09)

        // Left sunlit slope and right shaded slope forming a sharp pitched gable silhouette.
        let leftPath = CGMutablePath()
        leftPath.move(to: CGPoint(x: leftX, y: baseY))
        leftPath.addLine(to: CGPoint(x: midX, y: peakY))
        leftPath.addLine(to: CGPoint(x: midX, y: baseY))
        leftPath.closeSubpath()
        addShape(into: root, path: leftPath, fill: slateLit, stroke: .clear, lineWidth: 0, z: 0.12)

        let rightPath = CGMutablePath()
        rightPath.move(to: CGPoint(x: midX, y: baseY))
        rightPath.addLine(to: CGPoint(x: midX, y: peakY))
        rightPath.addLine(to: CGPoint(x: rightX, y: baseY))
        rightPath.closeSubpath()
        addShape(into: root, path: rightPath, fill: slateShade, stroke: .clear, lineWidth: 0, z: 0.12)

        // Crisp overlapping horizontal slate shingle courses inside the gable slopes.
        let courses = 4
        for c in 1...courses {
            let t = CGFloat(c) / CGFloat(courses + 1)
            let y = baseY + (peakY - baseY) * t
            let xl = leftX + (midX - leftX) * t
            let xr = rightX - (rightX - midX) * t
            addStroke(into: root, from: CGPoint(x: xl + 2, y: y), to: CGPoint(x: xr - 2, y: y),
                      color: outline.withAlphaComponent(0.55), width: 1.1, z: 0.16)
            // Staggered vertical shingle joints.
            let offset: CGFloat = c.isMultiple(of: 2) ? 6 : 0
            var sx = xl + 8 + offset
            while sx < xr - 6 {
                let rowH = (peakY - baseY) / CGFloat(courses + 1)
                addStroke(into: root, from: CGPoint(x: sx, y: y), to: CGPoint(x: sx, y: max(baseY + 2, y - rowH + 1)),
                          color: outline.withAlphaComponent(0.35), width: 0.9, z: 0.15)
                sx += 12
            }
        }

        // Gable outer silhouette outline + crisp zinc bargeboard trim along the pitched edges.
        let gablePath = CGMutablePath()
        gablePath.move(to: CGPoint(x: leftX, y: baseY))
        gablePath.addLine(to: CGPoint(x: midX, y: peakY))
        gablePath.addLine(to: CGPoint(x: rightX, y: baseY))
        gablePath.closeSubpath()
        addShape(into: root, path: gablePath, fill: .clear, stroke: outline, lineWidth: 2.0, z: 0.22)

        let trimPath = CGMutablePath()
        trimPath.move(to: CGPoint(x: leftX + 1, y: baseY + 1))
        trimPath.addLine(to: CGPoint(x: midX, y: peakY - 1))
        trimPath.addLine(to: CGPoint(x: rightX - 1, y: baseY + 1))
        addShape(into: root, path: trimPath, fill: .clear, stroke: zinc, lineWidth: 1.5, z: 0.24)

        // Grounded dark eaves cornice fascia.
        addBlock(into: root, x: leftX - 1, y: baseY, w: (rightX - leftX) + 2, h: 3, color: outline, z: 0.25)
        addBlock(into: root, x: leftX, y: baseY + 1, w: rightX - leftX, h: 1.5, color: zinc, z: 0.26)

        // Recessed attic dormer window near center of the roof face.
        let winW: CGFloat = 14
        let winH: CGFloat = 10
        let winX = midX - winW * 0.5
        let winY = baseY + 4.5
        let warmWindow = UIColor(red: 1.0, green: 0.89, blue: 0.56, alpha: 0.92)
            .peakedBlended(with: theme.accent, fraction: 0.22)
        addBlock(into: root, x: winX - 1.5, y: winY - 1, w: winW + 3, h: winH + 2, color: outline, z: 0.28)
        addBlock(into: root, x: winX, y: winY, w: winW, h: winH, color: warmWindow, z: 0.29)
        addBlock(into: root, x: midX - 0.75, y: winY, w: 1.5, h: winH, color: outline, z: 0.30)
        addBlock(into: root, x: winX, y: winY + winH * 0.5 - 0.6, w: winW, h: 1.2, color: outline, z: 0.30)
        // Mini gablet hood over the dormer.
        let hood = CGMutablePath()
        hood.move(to: CGPoint(x: winX - 3, y: winY + winH + 0.5))
        hood.addLine(to: CGPoint(x: midX, y: winY + winH + 5.5))
        hood.addLine(to: CGPoint(x: winX + winW + 3, y: winY + winH + 0.5))
        hood.closeSubpath()
        addShape(into: root, path: hood, fill: zinc, stroke: outline, lineWidth: 1.1, z: 0.31)

        // Delicate wrought-iron spire finial rising above the peak ridge.
        addStroke(into: root, from: CGPoint(x: midX, y: peakY - 1), to: CGPoint(x: midX, y: peakY + 9),
                  color: outline, width: 2.2, z: 0.32)
        addStroke(into: root, from: CGPoint(x: midX - 3.5, y: peakY + 5), to: CGPoint(x: midX + 3.5, y: peakY + 5),
                  color: outline, width: 1.6, z: 0.32)
        let tip = SKShapeNode(circleOfRadius: 1.8)
        tip.fillColor = zinc
        tip.strokeColor = outline
        tip.lineWidth = 0.8
        tip.position = CGPoint(x: midX, y: peakY + 9.5)
        tip.zPosition = 0.33
        root.addChild(tip)
    }

    // MARK: - Style 2: Curved-Eave Pagoda / Gable Ridge (Tokyo, Beijing, Shanghai, Bangkok)

    private static func drawPagoda(
        placement: PeakedRoofPlacement,
        city: GameCity,
        theme: ThemePalette,
        into root: SKNode
    ) {
        let baseY = placement.roofY
        let leftEaveX = placement.peakMinX - 8
        let rightEaveX = placement.peakMaxX + 8
        let ridgeLeftX = placement.apexMinX + 2
        let ridgeRightX = placement.apexMaxX - 2
        let midX = placement.apexMidX
        let ridgeY = placement.apexY + 3.5

        let outline = UIColor(red: 0.06, green: 0.07, blue: 0.11, alpha: 1)
        let tileBase: UIColor = (city == .beijing || city == .bangkok)
            ? UIColor(red: 0.25, green: 0.29, blue: 0.36, alpha: 1)
            : UIColor(red: 0.19, green: 0.27, blue: 0.36, alpha: 1)
        let tileColor = tileBase.peakedBlended(with: theme.buildingTint, fraction: 0.20)
        let tileHighlight = tileColor.peakedBlended(with: .white, fraction: 0.24)
        let tileShade = tileColor.peakedBlended(with: .black, fraction: 0.28)
        let lacquer = (city == .beijing || city == .bangkok)
            ? UIColor(red: 0.72, green: 0.20, blue: 0.16, alpha: 1)
            : UIColor(red: 0.44, green: 0.24, blue: 0.17, alpha: 1)
        let goldTrim = UIColor(red: 0.94, green: 0.76, blue: 0.30, alpha: 1)

        // Contact shadow + warm timber/lacquer eave fascia & exposed rafter tails.
        addBlock(into: root, x: placement.peakMinX - 4, y: baseY - 2, w: placement.peakWidth + 8, h: 3,
                 color: UIColor.black.withAlphaComponent(0.32), z: 0.0)
        addBlock(into: root, x: placement.peakMinX - 2, y: baseY, w: placement.peakWidth + 4, h: 4.5,
                 color: outline, z: 0.08)
        addBlock(into: root, x: placement.peakMinX - 1, y: baseY + 1, w: placement.peakWidth + 2, h: 3,
                 color: lacquer, z: 0.10)
        var rx = placement.peakMinX + 4
        while rx < placement.peakMaxX - 4 {
            addBlock(into: root, x: rx, y: baseY + 1, w: 2, h: 2.5, color: goldTrim.withAlphaComponent(0.75), z: 0.11)
            rx += 10
        }

        // Sweeping concave pagoda silhouette with gently upturned eave tips.
        let bodyPath = CGMutablePath()
        bodyPath.move(to: CGPoint(x: leftEaveX, y: baseY + 4.5))
        bodyPath.addQuadCurve(
            to: CGPoint(x: ridgeLeftX, y: ridgeY),
            control: CGPoint(x: placement.peakMinX + (ridgeLeftX - placement.peakMinX) * 0.52, y: baseY + placement.peakHeight * 0.26)
        )
        bodyPath.addLine(to: CGPoint(x: ridgeRightX, y: ridgeY))
        bodyPath.addQuadCurve(
            to: CGPoint(x: rightEaveX, y: baseY + 4.5),
            control: CGPoint(x: placement.peakMaxX - (placement.peakMaxX - ridgeRightX) * 0.52, y: baseY + placement.peakHeight * 0.26)
        )
        bodyPath.addLine(to: CGPoint(x: placement.peakMaxX + 2, y: baseY + 2))
        bodyPath.addLine(to: CGPoint(x: placement.peakMinX - 2, y: baseY + 2))
        bodyPath.closeSubpath()
        addShape(into: root, path: bodyPath, fill: tileColor, stroke: outline, lineWidth: 2.0, z: 0.15)

        // Subtle right-side slope shadow for dimensional volume.
        let shadePath = CGMutablePath()
        shadePath.move(to: CGPoint(x: midX, y: ridgeY - 1))
        shadePath.addLine(to: CGPoint(x: ridgeRightX, y: ridgeY - 1))
        shadePath.addQuadCurve(
            to: CGPoint(x: rightEaveX - 2, y: baseY + 4.5),
            control: CGPoint(x: placement.peakMaxX - (placement.peakMaxX - ridgeRightX) * 0.52, y: baseY + placement.peakHeight * 0.26)
        )
        shadePath.addLine(to: CGPoint(x: midX, y: baseY + 3))
        shadePath.closeSubpath()
        addShape(into: root, path: shadePath, fill: tileShade.withAlphaComponent(0.55), stroke: .clear, lineWidth: 0, z: 0.16)

        // Vertical glazed ceramic barrel-tile rib seams radiating from ridge to eaves.
        let ribCount = max(7, Int(placement.peakWidth / 14))
        for i in 1..<ribCount {
            let t = CGFloat(i) / CGFloat(ribCount)
            let topX = ridgeLeftX + (ridgeRightX - ridgeLeftX) * t
            let botX = (placement.peakMinX - 2) + (placement.peakWidth + 4) * t
            addStroke(into: root, from: CGPoint(x: topX, y: ridgeY - 1.5), to: CGPoint(x: botX, y: baseY + 3.5),
                      color: tileHighlight.withAlphaComponent(0.42), width: 1.0, z: 0.18)
            // Circular eave-end drip tile accent (wadang).
            let drip = SKShapeNode(circleOfRadius: 1.3)
            drip.fillColor = goldTrim.withAlphaComponent(0.85)
            drip.strokeColor = outline
            drip.lineWidth = 0.6
            drip.position = CGPoint(x: botX, y: baseY + 3.4)
            drip.zPosition = 0.20
            root.addChild(drip)
        }

        // Ornate raised ridge beam across the apex + upturned chiwen ridge-end horns.
        let ridgeW = max(12, ridgeRightX - ridgeLeftX)
        addBlock(into: root, x: ridgeLeftX - 2, y: ridgeY - 1, w: ridgeW + 4, h: 4.5, color: outline, z: 0.24)
        addBlock(into: root, x: ridgeLeftX - 1, y: ridgeY, w: ridgeW + 2, h: 2.5, color: tileHighlight, z: 0.25)
        addBlock(into: root, x: ridgeLeftX, y: ridgeY + 1.2, w: ridgeW, h: 1.2, color: goldTrim, z: 0.26)

        for (endX, dir) in [(ridgeLeftX - 1, CGFloat(-1)), (ridgeRightX + 1, CGFloat(1))] {
            let horn = CGMutablePath()
            horn.move(to: CGPoint(x: endX, y: ridgeY + 1))
            horn.addQuadCurve(to: CGPoint(x: endX + dir * 5.5, y: ridgeY + 7.5),
                              control: CGPoint(x: endX + dir * 4.5, y: ridgeY + 2))
            horn.addLine(to: CGPoint(x: endX + dir * 2.5, y: ridgeY + 7.5))
            horn.addLine(to: CGPoint(x: endX - dir * 1.0, y: ridgeY + 2.5))
            horn.closeSubpath()
            addShape(into: root, path: horn, fill: goldTrim, stroke: outline, lineWidth: 1.1, z: 0.28)
        }

        // Central decorative ridge jewel ornament.
        let jewel = SKShapeNode(circleOfRadius: 2.4)
        jewel.fillColor = goldTrim
        jewel.strokeColor = outline
        jewel.lineWidth = 1.0
        jewel.position = CGPoint(x: midX, y: ridgeY + 5.2)
        jewel.zPosition = 0.29
        root.addChild(jewel)
    }

    // MARK: - Style 3: Terracotta Hip/Gable Peak (Barcelona, LA)

    private static func drawTerracotta(placement: PeakedRoofPlacement, theme: ThemePalette, into root: SKNode) {
        let baseY = placement.roofY
        let leftX = placement.peakMinX - 5
        let rightX = placement.peakMaxX + 5
        let midX = placement.apexMidX
        let peakY = placement.apexY + 4.5

        let outline = UIColor(red: 0.08, green: 0.07, blue: 0.10, alpha: 1)
        let clayBase = UIColor(red: 0.78, green: 0.38, blue: 0.24, alpha: 1)
            .peakedBlended(with: theme.buildingTint, fraction: 0.16)
        let clayLit = clayBase.peakedBlended(with: UIColor(red: 1.0, green: 0.78, blue: 0.48, alpha: 1), fraction: 0.22)
        let clayShade = clayBase.peakedBlended(with: .black, fraction: 0.26)
        let stucco = UIColor(red: 0.94, green: 0.88, blue: 0.76, alpha: 1)
            .peakedBlended(with: theme.buildingTint, fraction: 0.14)
        let ridgeCap = UIColor(red: 0.88, green: 0.50, blue: 0.30, alpha: 1)

        // Warm eaves shadow on the roof surface.
        addBlock(into: root, x: leftX - 2, y: baseY - 2, w: (rightX - leftX) + 4, h: 3,
                 color: UIColor.black.withAlphaComponent(0.30), z: 0.0)

        // Left sunlit terracotta slope and right shaded slope.
        let leftPath = CGMutablePath()
        leftPath.move(to: CGPoint(x: leftX, y: baseY))
        leftPath.addLine(to: CGPoint(x: midX, y: peakY))
        leftPath.addLine(to: CGPoint(x: midX, y: baseY))
        leftPath.closeSubpath()
        addShape(into: root, path: leftPath, fill: clayLit, stroke: .clear, lineWidth: 0, z: 0.12)

        let rightPath = CGMutablePath()
        rightPath.move(to: CGPoint(x: midX, y: baseY))
        rightPath.addLine(to: CGPoint(x: midX, y: peakY))
        rightPath.addLine(to: CGPoint(x: rightX, y: baseY))
        rightPath.closeSubpath()
        addShape(into: root, path: rightPath, fill: clayShade, stroke: .clear, lineWidth: 0, z: 0.12)

        // Layered scalloped Spanish barrel-tile courses.
        let courses = 3
        for c in 1...courses {
            let t = CGFloat(c) / CGFloat(courses + 1)
            let y = baseY + (peakY - baseY) * t
            let xl = leftX + (midX - leftX) * t + 2
            let xr = rightX - (rightX - midX) * t - 2
            let wavePath = CGMutablePath()
            var wx = xl
            wavePath.move(to: CGPoint(x: wx, y: y))
            while wx + 8 <= xr {
                wavePath.addQuadCurve(to: CGPoint(x: wx + 8, y: y), control: CGPoint(x: wx + 4, y: y - 2.6))
                wx += 8
            }
            if wx < xr { wavePath.addLine(to: CGPoint(x: xr, y: y)) }
            addShape(into: root, path: wavePath, fill: .clear, stroke: outline.withAlphaComponent(0.48), lineWidth: 1.1, z: 0.16)
        }

        // Crisp gable outline & curved terracotta eave fascia.
        let gablePath = CGMutablePath()
        gablePath.move(to: CGPoint(x: leftX, y: baseY))
        gablePath.addLine(to: CGPoint(x: midX, y: peakY))
        gablePath.addLine(to: CGPoint(x: rightX, y: baseY))
        gablePath.closeSubpath()
        addShape(into: root, path: gablePath, fill: .clear, stroke: outline, lineWidth: 2.0, z: 0.22)

        // Cream stucco cornice band at the base + triangular stucco pediment inset with circular oculus.
        addBlock(into: root, x: leftX, y: baseY, w: rightX - leftX, h: 3.5, color: outline, z: 0.24)
        addBlock(into: root, x: leftX + 1, y: baseY + 1, w: rightX - leftX - 2, h: 2, color: stucco, z: 0.25)

        let pedHalfW = min(22, placement.peakWidth * 0.22)
        let pedH = min(14, placement.peakHeight * 0.65)
        let pedPath = CGMutablePath()
        pedPath.move(to: CGPoint(x: midX - pedHalfW, y: baseY + 2.5))
        pedPath.addLine(to: CGPoint(x: midX, y: baseY + 2.5 + pedH))
        pedPath.addLine(to: CGPoint(x: midX + pedHalfW, y: baseY + 2.5))
        pedPath.closeSubpath()
        addShape(into: root, path: pedPath, fill: stucco, stroke: outline, lineWidth: 1.4, z: 0.26)

        // Circular warm oculus vent window inside the stucco pediment.
        let oculus = SKShapeNode(circleOfRadius: 3.4)
        oculus.fillColor = UIColor(red: 1.0, green: 0.88, blue: 0.54, alpha: 0.90)
            .peakedBlended(with: theme.accent, fraction: 0.20)
        oculus.strokeColor = outline
        oculus.lineWidth = 1.2
        oculus.position = CGPoint(x: midX, y: baseY + 3.5 + pedH * 0.40)
        oculus.zPosition = 0.28
        root.addChild(oculus)

        // Terracotta ridge cap + delicate wrought-iron finial.
        let cap = SKShapeNode(circleOfRadius: 2.6)
        cap.fillColor = ridgeCap
        cap.strokeColor = outline
        cap.lineWidth = 1.1
        cap.position = CGPoint(x: midX, y: peakY)
        cap.zPosition = 0.30
        root.addChild(cap)
        addStroke(into: root, from: CGPoint(x: midX, y: peakY + 2), to: CGPoint(x: midX, y: peakY + 9),
                  color: outline, width: 1.8, z: 0.31)
        addStroke(into: root, from: CGPoint(x: midX - 3, y: peakY + 6), to: CGPoint(x: midX + 3, y: peakY + 6),
                  color: outline, width: 1.4, z: 0.31)
    }

    // MARK: - Helpers

    private static func addBlock(into parent: SKNode, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                                 color: UIColor, z: CGFloat) {
        guard w > 0, h > 0 else { return }
        let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
        node.anchorPoint = .zero
        node.position = CGPoint(x: x.rounded(), y: y.rounded())
        node.zPosition = z
        parent.addChild(node)
    }

    private static func addShape(into parent: SKNode, path: CGPath, fill: UIColor, stroke: UIColor,
                                 lineWidth: CGFloat, z: CGFloat) {
        let shape = SKShapeNode(path: path)
        shape.fillColor = fill
        shape.strokeColor = stroke
        shape.lineWidth = lineWidth
        shape.lineJoin = .round
        shape.zPosition = z
        parent.addChild(shape)
    }

    private static func addStroke(into parent: SKNode, from a: CGPoint, to b: CGPoint,
                                  color: UIColor, width: CGFloat, z: CGFloat) {
        let path = CGMutablePath()
        path.move(to: a)
        path.addLine(to: b)
        let shape = SKShapeNode(path: path)
        shape.strokeColor = color
        shape.lineWidth = width
        shape.lineCap = .round
        shape.zPosition = z
        parent.addChild(shape)
    }
}

private extension UIColor {
    func peakedBlended(with other: UIColor, fraction: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, fraction))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1)
    }
}
