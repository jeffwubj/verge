import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Tuning

/// Constants for the optional rooftop canopy bounce.
///
/// The canopy is a visual-only pad: it never joins `solidRects`, so ordinary running,
/// jumping and sliding over it behave exactly as on a bare roof. Only a deliberate
/// airborne fast-fall that lands on the pad launches the runner.
enum CanopyTuning {
    /// Conservative full held-jump body-top rise at gravity 1200 (measured ~99pt), scaled by gravity.
    static let referenceJumpBodyTop: CGFloat = 102
    /// Gap between the highest normal jump and the reward bottom.
    static let rewardJumpGap: CGFloat = 8
    /// How far the bounce apex lifts the body into the reward.
    static let bounceRewardOverlap: CGFloat = 8

    /// Highest body-top a normal held jump reaches above the roof under this gravity.
    static func jumpBodyTop(gravity: CGFloat) -> CGFloat {
        referenceJumpBodyTop * GameConfig.gravity / max(gravity, 1)
    }

    /// Reward bottom above the roof: always beyond a normal jump for this run's gravity.
    static func rewardBottomOffset(gravity: CGFloat) -> CGFloat {
        jumpBodyTop(gravity: gravity) + rewardJumpGap
    }

    /// Upward launch speed sized so the apex carries the body `bounceRewardOverlap` into the reward.
    /// Lower gravity lifts a normal jump higher, so the bounce scales with it too.
    static func bounceVelocity(gravity: CGFloat) -> CGFloat {
        let rise = rewardBottomOffset(gravity: gravity) + bounceRewardOverlap - GameConfig.playerHeight
        return (2 * max(gravity, 1) * max(rise, 1)).squareRoot()
    }
    /// Visible pad span along the roof. The launch zone is this span plus a little slack.
    static let padWidth: CGFloat = 44
    static let launchSlack: CGFloat = 10
    /// Fastest run that may host a canopy. Past this the bounce arc outgrows ordinary roofs.
    static let maxPlanSpeed: CGFloat = 560
    /// Runway kept past the bounce touchdown before the roof edge.
    static let landingMargin: CGFloat = 40
    /// Clear roof needed before the pad so the runner can land, jump and swipe down.
    static let approachRunway: CGFloat = 110
    /// Vertical gap kept between the bounce apex and anything overhead.
    static let apexClearance: CGFloat = 12
    /// Solid geometry this close to either roof edge counts as adjacent and disqualifies the roof.
    static let adjacentMargin: CGFloat = 48
    static let rewardSize: CGFloat = 16
    /// Dollars paid for the high reward before the theme salary multiplier.
    static let rewardValue = 12
    /// First roof eligible, in meters. Keeps the opening stretch and early lessons clear.
    static let teachingEndMeters = 400
    /// Roofs between canopies, so they stay occasional.
    static let cooldownChunks = 4

    static func planChance(for city: GameCity) -> Double {
        switch city {
        // Bangkok awnings and Barcelona courtyard canvases are the signature roofs for this move.
        case .bangkok, .barcelona: return 0.85
        default: return 0.45
        }
    }
}

// MARK: - Planner input

/// Plain snapshot of one generated chunk, so planning is testable without SpriteKit.
struct CanopyChunkSnapshot: Equatable {
    var index: Int
    var type: SequenceType
    var frame: CGRect
    var solidRects: [CGRect]
    var obstacleRects: [CGRect]
    var collectibleRects: [CGRect]
    var hasCeiling: Bool
    var hasSetPiece: Bool

    init(
        index: Int,
        type: SequenceType,
        frame: CGRect,
        solidRects: [CGRect],
        obstacleRects: [CGRect] = [],
        collectibleRects: [CGRect] = [],
        hasCeiling: Bool = false,
        hasSetPiece: Bool = false
    ) {
        self.index = index
        self.type = type
        self.frame = frame
        self.solidRects = solidRects
        self.obstacleRects = obstacleRects
        self.collectibleRects = collectibleRects
        self.hasCeiling = hasCeiling
        self.hasSetPiece = hasSetPiece
    }

    @MainActor
    init(chunk: SequenceChunk) {
        self.init(
            index: chunk.index,
            type: chunk.type,
            frame: chunk.frame,
            solidRects: chunk.solidRects,
            obstacleRects: chunk.obstacles.map(\.rect),
            collectibleRects: chunk.collectibles.filter { !$0.collected }.map(\.worldRect),
            hasCeiling: chunk.hallwayCeilingY != nil,
            hasSetPiece: chunk.collapseState != nil || chunk.bombState != nil
            || chunk.citySetPiece != nil || chunk.cityCast != nil
                || chunk.legState != nil || chunk.bossState != nil || chunk.splitRoute != nil
        )
    }
}

/// Why a roof was refused. Reported by tests; the game only needs the placement.
enum CanopyRefusal: String, Equatable, Error {
    case daily
    case teaching
    case lastTrain
    case notNormalRoof
    case obstacles
    case notFlat
    case unsafeSpeed
    case tooNarrow
    case lowClearance
    case adjacentSolid
    case cooldown
    case chance
}

/// One planned canopy and its high reward, in world coordinates.
struct CanopyPlacement: Equatable {
    let chunkIndex: Int
    let roofY: CGFloat
    let roofMaxX: CGFloat
    /// Launch zone: a fast-fall landing with the body center inside this span bounces.
    let padRect: CGRect
    /// Fastest run for which the bounce still lands on this roof.
    let maxSafeSpeed: CGFloat
    let rewardRect: CGRect
}

// MARK: - Planner

/// Seeded, side-effect-free canopy planner. Uses its own hash stream and never touches
/// the level builder's RNG, so existing layouts stay identical.
enum CanopyBouncePlanner {
    /// Salt for the canopy stream, distinct from other seeded systems.
    static let seedSalt: UInt64 = 0x4361_6E6F_7079_0001

    /// Deterministic per-chunk roll in `0..<1`.
    static func roll(seed: UInt64, chunkIndex: Int) -> Double {
        var rng = SeededRNG(seed: seed ^ seedSalt &+ UInt64(max(0, chunkIndex)) &* 0x9E37_79B9_7F4A_7C15)
        _ = rng.next()
        return Double(rng.next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    static func apexRise(gravity: CGFloat) -> CGFloat {
        let v = CanopyTuning.bounceVelocity(gravity: gravity)
        return v * v / (2 * max(gravity, 1))
    }

    /// Horizontal distance covered from launch to touchdown at constant run speed.
    static func bounceTravel(speed: CGFloat, gravity: CGFloat) -> CGFloat {
        speed * 2 * CanopyTuning.bounceVelocity(gravity: gravity) / max(gravity, 1)
    }

    /// True when a bounce from `launchX` touches down with runway left before the roof edge.
    static func landingFits(launchX: CGFloat, speed: CGFloat, gravity: CGFloat, roofMaxX: CGFloat) -> Bool {
        launchX + bounceTravel(speed: speed, gravity: gravity) + GameConfig.playerWidth * 0.5 + CanopyTuning.landingMargin <= roofMaxX
    }

    /// Distance in meters from the run start, matching `PlayerController.distanceMeters`.
    static func meters(atX x: CGFloat, startX: CGFloat) -> Int {
        max(0, Int((x - startX) / 10))
    }

    /// Plans a canopy for `chunk`, or explains the refusal.
    ///
    /// `solids` are every solid rect near the roof (this chunk and its neighbours).
    /// `lastPlacedIndex` enforces the cooldown between canopies.
    static func plan(
        seed: UInt64,
        isDaily: Bool,
        city: GameCity,
        chunk: CanopyChunkSnapshot,
        solids: [CGRect],
        startX: CGFloat,
        speed: CGFloat,
        gravity: CGFloat,
        lastTrainPending: Bool,
        lastPlacedIndex: Int?
    ) -> Result<CanopyPlacement, CanopyRefusal> {
        if isDaily { return .failure(.daily) }

        let roofY = chunk.frame.maxY
        let entryMeters = meters(atX: chunk.frame.minX, startX: startX)
        let exitMeters = meters(atX: chunk.frame.maxX, startX: startX)
        if chunk.index <= 1 || entryMeters < CanopyTuning.teachingEndMeters { return .failure(.teaching) }
        // The last-train ticket run owns 900-1100 m; keep its approach and window free.
        if lastTrainPending && exitMeters >= LastTrainEvent.lowerBound - 60 && entryMeters <= LastTrainEvent.upperBound + 60 {
            return .failure(.lastTrain)
        }
        guard chunk.type == .roof, !chunk.hasCeiling, !chunk.hasSetPiece else { return .failure(.notNormalRoof) }
        guard chunk.obstacleRects.isEmpty else { return .failure(.obstacles) }

        // Flat: exactly one solid whose top is the roof, spanning the whole chunk.
        guard chunk.solidRects.count == 1, let floor = chunk.solidRects.first,
              abs(floor.maxY - roofY) < 0.5,
              floor.minX <= chunk.frame.minX + 0.5, floor.maxX >= chunk.frame.maxX - 0.5 else {
            return .failure(.notFlat)
        }
        guard speed <= CanopyTuning.maxPlanSpeed, speed > 0 else { return .failure(.unsafeSpeed) }

        if let lastPlacedIndex, chunk.index - lastPlacedIndex < CanopyTuning.cooldownChunks {
            return .failure(.cooldown)
        }

        let roofMinX = chunk.frame.minX
        let roofMaxX = chunk.frame.maxX
        let padMinX = roofMinX + CanopyTuning.approachRunway
        let padMaxX = padMinX + CanopyTuning.padWidth
        // The runner may launch from anywhere across the pad, so size the runway for its far edge.
        let latestLaunchX = padMaxX + CanopyTuning.launchSlack
        guard landingFits(launchX: latestLaunchX, speed: speed, gravity: gravity, roofMaxX: roofMaxX) else {
            return .failure(.tooNarrow)
        }

        let apexTop = roofY + apexRise(gravity: gravity) + GameConfig.playerHeight + CanopyTuning.apexClearance
        let arcEndX = roofMaxX
        for solid in solids {
            let isOwnFloor = abs(solid.maxY - roofY) < 0.5 && solid.minX <= roofMinX + 0.5 && solid.maxX >= roofMaxX - 0.5
            if isOwnFloor { continue }
            // A neighbouring mass that rises above the roof within reach of either edge is an adjacent solid.
            let nearRoof = solid.maxX > roofMinX - CanopyTuning.adjacentMargin && solid.minX < roofMaxX + CanopyTuning.adjacentMargin
            if nearRoof && solid.maxY > roofY + 0.5 && solid.minY < roofY - 0.5 {
                return .failure(.adjacentSolid)
            }
            // Overhead geometry (ceilings, decks) anywhere above the bounce arc.
            if solid.minY >= roofY + 0.5, solid.minY < apexTop, solid.maxX > padMinX, solid.minX < arcEndX {
                return .failure(.lowClearance)
            }
        }

        let rewardRect = CGRect(
            x: padMaxX + bounceTravel(speed: speed, gravity: gravity) * 0.5 - CanopyTuning.rewardSize * 0.5,
            y: roofY + CanopyTuning.rewardBottomOffset(gravity: gravity),
            width: CanopyTuning.rewardSize,
            height: CanopyTuning.rewardSize
        )
        // The roof reward and any prop must not sit where the canopy goes.
        for rect in chunk.collectibleRects where rect.maxX > padMinX - 24 && rect.minX < padMaxX + 24 {
            return .failure(.obstacles)
        }
        for solid in solids where solid.intersects(rewardRect.insetBy(dx: -6, dy: -6)) && solid.maxY > roofY + 0.5 {
            return .failure(.lowClearance)
        }

        guard roll(seed: seed, chunkIndex: chunk.index) < planChance(city) else { return .failure(.chance) }

        // Largest speed whose bounce from the pad's far edge still lands on the roof.
        let runway = roofMaxX - latestLaunchX - GameConfig.playerWidth * 0.5 - CanopyTuning.landingMargin
        let maxSafeSpeed = runway * max(gravity, 1) / (2 * CanopyTuning.bounceVelocity(gravity: gravity))
        return .success(CanopyPlacement(
            chunkIndex: chunk.index,
            roofY: roofY,
            roofMaxX: roofMaxX,
            padRect: CGRect(x: padMinX, y: roofY, width: CanopyTuning.padWidth, height: 1),
            maxSafeSpeed: maxSafeSpeed,
            rewardRect: rewardRect
        ))
    }

    private static func planChance(_ city: GameCity) -> Double {
        CanopyTuning.planChance(for: city)
    }
}

// MARK: - Run session

/// Tracks canopies for one run: plans new roofs, arms pads on the runner, pays the high
/// reward once, and removes everything on recycle or restart.
@MainActor
final class CanopyBounceSystem {
    struct ActiveCanopy {
        let placement: CanopyPlacement
        let padNode: SKNode
        let rewardNode: SKNode
        var launched = false
        var collected = false
    }

    private(set) var active: [Int: ActiveCanopy] = [:]
    private(set) var decidedChunks: Set<Int> = []
    private(set) var lastRefusal: CanopyRefusal?
    private var seed: UInt64 = 0
    private var isDaily = true
    private var city: GameCity = .beijing
    private var gravity: CGFloat = GameConfig.gravity
    private var startX: CGFloat = 0
    private var lastPlacedIndex: Int?
    /// A competing event owns the runner's attention. Pads stay drawn but disarmed.
    private(set) var isSuspended = false

    var isEnabled: Bool { !isDaily }
    var activeCount: Int { active.count }

    func reset(seed: UInt64, isDaily: Bool, city: GameCity, gravityScale: Double, startX: CGFloat) {
        removeAll()
        self.seed = seed
        self.isDaily = isDaily
        self.city = city
        self.gravity = GameConfig.gravity * CGFloat(gravityScale)
        self.startX = startX
        lastPlacedIndex = nil
        lastRefusal = nil
    }

    /// Plans canopies for newly generated roofs and drops canopies whose chunk was recycled.
    /// A roof waits until the chunk after it exists so neighbouring geometry is known.
    func sync(chunks: [SequenceChunk], solids: [CGRect], speed: CGFloat, lastTrainPending: Bool, cameraRightX: CGFloat = -.infinity,
              reservedRoofs: Set<Int> = []) {
        let liveIndices = Set(chunks.map(\.index))
        for (index, canopy) in active where !liveIndices.contains(index) {
            canopy.padNode.removeFromParent()
            canopy.rewardNode.removeFromParent()
            active[index] = nil
        }
        decidedChunks = decidedChunks.intersection(liveIndices)
        guard isEnabled else { return }

        for (offset, chunk) in chunks.enumerated() where !decidedChunks.contains(chunk.index) {
            guard chunk.index > 1 else { decidedChunks.insert(chunk.index); continue }
            guard offset + 1 < chunks.count else { break }
            decidedChunks.insert(chunk.index)

            guard !reservedRoofs.contains(chunk.index) else { continue }
            let snapshot = CanopyChunkSnapshot(chunk: chunk)
            let nearby = solids.filter {
                $0.maxX > chunk.frame.minX - CanopyTuning.adjacentMargin * 2 && $0.minX < chunk.frame.maxX + CanopyTuning.adjacentMargin * 2
            }
            let result = CanopyBouncePlanner.plan(
                seed: seed,
                isDaily: isDaily,
                city: city,
                chunk: snapshot,
                solids: nearby,
                startX: startX,
                // Plan with the current speed; `armedPads` re-checks the runway every frame,
                // so a roof planned while slower disarms itself if the run speeds up.
                speed: max(GameConfig.initialVelocityX, speed),
                gravity: gravity,
                lastTrainPending: lastTrainPending,
                lastPlacedIndex: lastPlacedIndex
            )
            switch result {
            case .success(let placement):
                guard placement.rewardRect.minX >= cameraRightX + 24 else { continue }
                lastPlacedIndex = chunk.index
                active[chunk.index] = CanopyVisualBuilder.attach(placement, to: chunk.rootNode, city: city)
            case .failure(let refusal):
                lastRefusal = refusal
            }
        }
    }

    /// Tickets can outlast the generation exclusion zone on a late or fast approach.
    /// Suspension disarms every canopy without hiding it: the pad and reward stay drawn
    /// until the roof scrolls off and the chunk is recycled.
    func setSuspended(_ suspended: Bool, cameraRightX: CGFloat = -.infinity) {
        isSuspended = suspended
    }

    /// Pads the runner may bounce from. A canopy arms only once and only while the run
    /// speed keeps the bounce on the roof.
    func armedPads(speed: CGFloat) -> [CanopyBouncePad] {
        guard !isSuspended else { return [] }
        return active.values.compactMap { canopy in
            guard !canopy.rewardNode.isHidden, !canopy.launched else { return nil }
            let placement = canopy.placement
            // Keep the high pickup available to a double jump, but don't offer
            // a launch when the runner has accelerated beyond its safe runway.
            let canLaunch = speed <= placement.maxSafeSpeed
            guard canLaunch else { return nil }
            return CanopyBouncePad(
                id: placement.chunkIndex,
                minX: placement.padRect.minX - CanopyTuning.launchSlack,
                maxX: placement.padRect.maxX + CanopyTuning.launchSlack,
                roofY: placement.roofY
            )
        }
    }

    /// Marks the canopy spent after a bounce and squashes the pad for feedback.
    func noteLaunch(padID: Int, reduceMotion: Bool) {
        guard var canopy = active[padID], !canopy.launched else { return }
        canopy.launched = true
        active[padID] = canopy
        canopy.padNode.removeAllActions()
        if reduceMotion {
            canopy.padNode.alpha = 0.55
        } else {
            canopy.padNode.run(.sequence([
                .scaleY(to: 0.55, duration: 0.06),
                .scaleY(to: 1.0, duration: 0.14)
            ]))
        }
    }

    /// Pays the high reward once when the runner touches it. Returns the base value and position.
    func collectReward(playerRect: CGRect, previous: CGRect? = nil) -> (value: Int, at: CGPoint)? {
        guard !isSuspended else { return nil }
        for (index, var canopy) in active where !canopy.rewardNode.isHidden && !canopy.collected {
            guard PickupContact.intersects(canopy.placement.rewardRect.insetBy(dx: -4, dy: -4), from: previous ?? playerRect, to: playerRect) else { continue }
            canopy.collected = true
            active[index] = canopy
            canopy.rewardNode.removeAllActions()
            canopy.rewardNode.run(.sequence([
                .group([.scale(to: 1.6, duration: 0.12), .fadeOut(withDuration: 0.12)]),
                .removeFromParent()
            ]))
            return (CanopyTuning.rewardValue, CGPoint(x: canopy.placement.rewardRect.midX, y: canopy.placement.rewardRect.midY))
        }
        return nil
    }

    func removeAll() {
        for canopy in active.values {
            canopy.padNode.removeFromParent()
            canopy.rewardNode.removeFromParent()
        }
        active.removeAll()
        decidedChunks.removeAll()
        isSuspended = false
    }
}

// MARK: - Original rooftop spring awning visuals

/// Draws the arched spring awning canopy and its high reward token from crisp vector/pixel shapes.
@MainActor
enum CanopyVisualBuilder {
    private static func colors(for city: GameCity) -> (main: UIColor, trim: UIColor, shade: UIColor) {
        switch city {
        case .bangkok:
            return (
                UIColor(red: 0.94, green: 0.34, blue: 0.27, alpha: 1),
                UIColor(red: 1.0, green: 0.87, blue: 0.44, alpha: 1),
                UIColor(red: 0.58, green: 0.14, blue: 0.12, alpha: 1)
            )
        case .barcelona:
            return (
                UIColor(red: 0.18, green: 0.68, blue: 0.63, alpha: 1),
                UIColor(red: 0.98, green: 0.93, blue: 0.81, alpha: 1),
                UIColor(red: 0.09, green: 0.39, blue: 0.38, alpha: 1)
            )
        default:
            return (
                UIColor(red: 0.91, green: 0.50, blue: 0.20, alpha: 1),
                UIColor(red: 1.0, green: 0.94, blue: 0.80, alpha: 1),
                UIColor(red: 0.56, green: 0.25, blue: 0.09, alpha: 1)
            )
        }
    }

    private static func block(_ rect: CGRect, _ color: UIColor, z: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(color: color, size: rect.size)
        node.anchorPoint = .zero
        node.position = rect.origin
        node.zPosition = z
        return node
    }

    static func attach(_ placement: CanopyPlacement, to parent: SKNode, city: GameCity) -> CanopyBounceSystem.ActiveCanopy {
        let palette = colors(for: city)
        let dark = UIColor(red: 0.08, green: 0.11, blue: 0.16, alpha: 1)
        let steel = UIColor(red: 0.30, green: 0.37, blue: 0.45, alpha: 1)
        let steelLight = UIColor(red: 0.64, green: 0.72, blue: 0.80, alpha: 1)

        let pad = SKNode()
        pad.name = "canopy.pad"
        pad.position = CGPoint(x: placement.padRect.minX, y: placement.roofY)
        pad.zPosition = GameConfig.playerZ - 1

        let width = placement.padRect.width
        let midX = width * 0.5

        // Soft contact shadow anchored on the rooftop.
        pad.addChild(block(CGRect(x: -1, y: 0, width: width + 2, height: 2.5),
                           UIColor.black.withAlphaComponent(0.32), z: -0.25))

        // Bolted steel base plates + curved tubular support legs + tension spring bar.
        for bx in [CGFloat(0), width - 8] {
            pad.addChild(block(CGRect(x: bx, y: 0, width: 8, height: 3), dark, z: -0.15))
            pad.addChild(block(CGRect(x: bx + 1, y: 1, width: 6, height: 1.5), steelLight, z: -0.12))
        }
        let framePath = CGMutablePath()
        // Left curved leg.
        framePath.move(to: CGPoint(x: 4, y: 2.5))
        framePath.addQuadCurve(to: CGPoint(x: 2, y: 12), control: CGPoint(x: 7, y: 7))
        // Right curved leg.
        framePath.move(to: CGPoint(x: width - 4, y: 2.5))
        framePath.addQuadCurve(to: CGPoint(x: width - 2, y: 12), control: CGPoint(x: width - 7, y: 7))
        // Tensioned spring cross-arch underneath the canopy.
        framePath.move(to: CGPoint(x: 5, y: 7))
        framePath.addQuadCurve(to: CGPoint(x: width - 5, y: 7), control: CGPoint(x: midX, y: 13.5))
        let frameOutline = SKShapeNode(path: framePath)
        frameOutline.strokeColor = dark
        frameOutline.lineWidth = 4.2
        frameOutline.lineCap = .round
        frameOutline.zPosition = -0.1
        pad.addChild(frameOutline)
        let frameSteel = SKShapeNode(path: framePath)
        frameSteel.strokeColor = steel
        frameSteel.lineWidth = 2.0
        frameSteel.lineCap = .round
        frameSteel.zPosition = -0.08
        pad.addChild(frameSteel)

        // Dark underside shadow tucked under the arched canopy lip.
        let undersidePath = CGMutablePath()
        undersidePath.move(to: CGPoint(x: -1, y: 10.5))
        undersidePath.addQuadCurve(to: CGPoint(x: width + 1, y: 10.5), control: CGPoint(x: midX, y: 15.5))
        undersidePath.addLine(to: CGPoint(x: width - 2, y: 8))
        undersidePath.addQuadCurve(to: CGPoint(x: 2, y: 8), control: CGPoint(x: midX, y: 12))
        undersidePath.closeSubpath()
        let underside = SKShapeNode(path: undersidePath)
        underside.fillColor = palette.shade
        underside.strokeColor = dark
        underside.lineWidth = 1.0
        underside.zPosition = -0.02
        pad.addChild(underside)

        // Taut arched fabric canopy body.
        let archPath = CGMutablePath()
        archPath.move(to: CGPoint(x: -2, y: 10.5))
        archPath.addQuadCurve(to: CGPoint(x: width + 2, y: 10.5), control: CGPoint(x: midX, y: 21.5))
        archPath.addLine(to: CGPoint(x: width + 1, y: 9.5))
        archPath.addQuadCurve(to: CGPoint(x: -1, y: 9.5), control: CGPoint(x: midX, y: 14.5))
        archPath.closeSubpath()
        let canopyBody = SKShapeNode(path: archPath)
        canopyBody.fillColor = palette.main
        canopyBody.strokeColor = dark
        canopyBody.lineWidth = 1.6
        canopyBody.zPosition = 0.05
        pad.addChild(canopyBody)

        // Crisp curved fabric stripes following the arch contour.
        let stripeCount = 3
        let stripeW: CGFloat = 5.5
        for i in 0..<stripeCount {
            let t0 = (CGFloat(i) * 2 + 1) / CGFloat(stripeCount * 2 + 1)
            let sx = width * t0
            func archTopY(_ x: CGFloat) -> CGFloat {
                let u = max(0, min(1, (x + 2) / (width + 4)))
                // Quadratic Bezier y(u) with y0=10.5, y1=21.5, y2=10.5.
                return 10.5 + 2 * u * (1 - u) * 11.0
            }
            func archBotY(_ x: CGFloat) -> CGFloat {
                let u = max(0, min(1, (x + 1) / (width + 2)))
                return 9.5 + 2 * u * (1 - u) * 5.0
            }
            let xL = sx - stripeW * 0.5
            let xR = sx + stripeW * 0.5
            let sPath = CGMutablePath()
            sPath.move(to: CGPoint(x: xL, y: archBotY(xL)))
            sPath.addLine(to: CGPoint(x: xL, y: archTopY(xL) - 0.6))
            sPath.addLine(to: CGPoint(x: xR, y: archTopY(xR) - 0.6))
            sPath.addLine(to: CGPoint(x: xR, y: archBotY(xR)))
            sPath.closeSubpath()
            let stripe = SKShapeNode(path: sPath)
            stripe.fillColor = palette.trim
            stripe.strokeColor = .clear
            stripe.zPosition = 0.1
            pad.addChild(stripe)
        }

        // Upward-springing specular sheen across the canopy crest.
        let sheenPath = CGMutablePath()
        sheenPath.move(to: CGPoint(x: width * 0.22, y: 14.3))
        sheenPath.addQuadCurve(to: CGPoint(x: width * 0.78, y: 14.3), control: CGPoint(x: midX, y: 18.2))
        let sheen = SKShapeNode(path: sheenPath)
        sheen.strokeColor = UIColor.white.withAlphaComponent(0.78)
        sheen.lineWidth = 1.6
        sheen.lineCap = .round
        sheen.zPosition = 0.15
        pad.addChild(sheen)

        // Crisp stitched valance trim along the front arch lip.
        let stitchPath = CGMutablePath()
        stitchPath.move(to: CGPoint(x: 1, y: 10.2))
        stitchPath.addQuadCurve(to: CGPoint(x: width - 1, y: 10.2), control: CGPoint(x: midX, y: 14.6))
        let stitch = SKShapeNode(path: stitchPath)
        stitch.strokeColor = palette.trim.withAlphaComponent(0.85)
        stitch.lineWidth = 1.0
        stitch.zPosition = 0.14
        pad.addChild(stitch)

        // Crisp outlined downward chevron above the canopy ("fast-fall here").
        let chevPath = CGMutablePath()
        chevPath.move(to: CGPoint(x: midX - 6, y: 26.5))
        chevPath.addLine(to: CGPoint(x: midX, y: 21.5))
        chevPath.addLine(to: CGPoint(x: midX + 6, y: 26.5))
        let chevOutline = SKShapeNode(path: chevPath)
        chevOutline.strokeColor = dark
        chevOutline.lineWidth = 4.2
        chevOutline.lineCap = .round
        chevOutline.lineJoin = .round
        chevOutline.zPosition = 0.18
        pad.addChild(chevOutline)
        let chevFill = SKShapeNode(path: chevPath)
        chevFill.strokeColor = UIColor(white: 1.0, alpha: 0.95)
        chevFill.lineWidth = 2.0
        chevFill.lineCap = .round
        chevFill.lineJoin = .round
        chevFill.zPosition = 0.20
        pad.addChild(chevFill)
        parent.addChild(pad)

        // Refined glowing gold reward medallion.
        let reward = SKNode()
        reward.name = "canopy.reward"
        reward.position = CGPoint(x: placement.rewardRect.midX, y: placement.rewardRect.midY)
        reward.zPosition = GameConfig.playerZ - 0.5
        let gold = UIColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1)
        let goldDeep = UIColor(red: 0.82, green: 0.54, blue: 0.10, alpha: 1)
        let halo = SKShapeNode(circleOfRadius: 13.5)
        halo.fillColor = gold.withAlphaComponent(0.22)
        halo.strokeColor = .clear
        halo.zPosition = -0.1
        reward.addChild(halo)
        let coin = SKShapeNode(circleOfRadius: 8.5)
        coin.fillColor = gold
        coin.strokeColor = dark
        coin.lineWidth = 1.8
        coin.zPosition = 0.1
        reward.addChild(coin)
        let innerRing = SKShapeNode(circleOfRadius: 5.8)
        innerRing.fillColor = .clear
        innerRing.strokeColor = goldDeep
        innerRing.lineWidth = 1.2
        innerRing.zPosition = 0.15
        reward.addChild(innerRing)
        // Center diamond emblem + crisp specular glint.
        let gemPath = CGMutablePath()
        gemPath.move(to: CGPoint(x: 0, y: 3.4))
        gemPath.addLine(to: CGPoint(x: 2.8, y: 0))
        gemPath.addLine(to: CGPoint(x: 0, y: -3.4))
        gemPath.addLine(to: CGPoint(x: -2.8, y: 0))
        gemPath.closeSubpath()
        let gem = SKShapeNode(path: gemPath)
        gem.fillColor = UIColor(red: 1.0, green: 0.96, blue: 0.78, alpha: 1)
        gem.strokeColor = goldDeep
        gem.lineWidth = 0.8
        gem.zPosition = 0.2
        reward.addChild(gem)
        let glint = SKShapeNode(circleOfRadius: 1.5)
        glint.fillColor = .white
        glint.strokeColor = .clear
        glint.position = CGPoint(x: -3.2, y: 3.2)
        glint.zPosition = 0.25
        reward.addChild(glint)

        // Subtle dashed parabolic arc from canopy to reward, parented to pad so it cleans up together.
        let reach = placement.rewardRect.midX - placement.padRect.midX
        let rise = placement.rewardRect.midY - placement.roofY - 22
        let count = 7
        for i in 1...count {
            let t = CGFloat(i) / CGFloat(count + 1)
            let x = midX + reach * t
            let y = 22 + rise * t * (2 - t)
            let dx = reach
            let dy = rise * 2 * (1 - t)
            let dash = SKShapeNode(rectOf: CGSize(width: 5.5, height: 1.8), cornerRadius: 0.9)
            dash.fillColor = gold.withAlphaComponent(0.72)
            dash.strokeColor = dark.withAlphaComponent(0.45)
            dash.lineWidth = 0.6
            dash.position = CGPoint(x: x.rounded(), y: y.rounded())
            dash.zRotation = atan2(dy, dx)
            dash.zPosition = 0.3
            dash.name = "canopy.guide"
            pad.addChild(dash)
        }
        if !MotionEffectsPolicy.prefersReducedMotion {
            reward.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 3, duration: 0.45),
                .moveBy(x: 0, y: -3, duration: 0.45)
            ])))
        }
        parent.addChild(reward)

        return CanopyBounceSystem.ActiveCanopy(placement: placement, padNode: pad, rewardNode: reward)
    }
}
