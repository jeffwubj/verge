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

// MARK: - Original pixel visuals

/// Draws the canopy and its high reward from flat pixel blocks. No bundled art is used.
@MainActor
enum CanopyVisualBuilder {
    private static func colors(for city: GameCity) -> (main: UIColor, trim: UIColor) {
        switch city {
        case .bangkok:
            return (UIColor(red: 0.95, green: 0.36, blue: 0.30, alpha: 1), UIColor(red: 1.0, green: 0.86, blue: 0.40, alpha: 1))
        case .barcelona:
            return (UIColor(red: 0.20, green: 0.70, blue: 0.64, alpha: 1), UIColor(red: 0.98, green: 0.93, blue: 0.80, alpha: 1))
        default:
            return (UIColor(red: 0.93, green: 0.55, blue: 0.22, alpha: 1), UIColor(red: 1.0, green: 0.95, blue: 0.82, alpha: 1))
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
        let pad = SKNode()
        pad.name = "canopy.pad"
        pad.position = CGPoint(x: placement.padRect.minX, y: placement.roofY)
        pad.zPosition = GameConfig.playerZ - 1

        let width = placement.padRect.width
        // Striped awning with a scalloped hem, two posts and a taut spring line.
        pad.addChild(block(CGRect(x: 0, y: 10, width: width, height: 8), palette.main, z: 0))
        var stripeX: CGFloat = 4
        while stripeX < width - 4 {
            pad.addChild(block(CGRect(x: stripeX, y: 10, width: 4, height: 8), palette.trim, z: 0.1))
            stripeX += 10
        }
        var scallopX: CGFloat = 0
        while scallopX < width {
            pad.addChild(block(CGRect(x: scallopX + 1, y: 7, width: min(6, width - scallopX - 1), height: 3), palette.main, z: 0))
            scallopX += 8
        }
        pad.addChild(block(CGRect(x: 2, y: 0, width: 2, height: 10), UIColor(white: 0.25, alpha: 1), z: -0.1))
        pad.addChild(block(CGRect(x: width - 4, y: 0, width: 2, height: 10), UIColor(white: 0.25, alpha: 1), z: -0.1))
        // Down chevron above the pad reads as "swipe down here" without relying on color alone.
        let chevron = UIColor(white: 1.0, alpha: 0.9)
        pad.addChild(block(CGRect(x: width * 0.5 - 6, y: 24, width: 12, height: 2), chevron, z: 0))
        pad.addChild(block(CGRect(x: width * 0.5 - 4, y: 22, width: 8, height: 2), chevron, z: 0))
        pad.addChild(block(CGRect(x: width * 0.5 - 2, y: 20, width: 4, height: 2), chevron, z: 0))
        parent.addChild(pad)

        let reward = SKNode()
        reward.name = "canopy.reward"
        reward.position = CGPoint(x: placement.rewardRect.midX, y: placement.rewardRect.midY)
        reward.zPosition = GameConfig.playerZ - 0.5
        let gold = UIColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1)
        let outline = SKSpriteNode(color: UIColor(white: 0.12, alpha: 1), size: CGSize(width: 18, height: 18))
        reward.addChild(outline)
        let coin = SKSpriteNode(color: gold, size: CGSize(width: 14, height: 14))
        coin.zPosition = 0.1
        reward.addChild(coin)
        let shine = SKSpriteNode(color: .white, size: CGSize(width: 3, height: 8))
        shine.position = CGPoint(x: -3, y: 1)
        shine.zPosition = 0.2
        reward.addChild(shine)
        let halo = SKSpriteNode(color: gold.withAlphaComponent(0.22), size: CGSize(width: 28, height: 28))
        halo.zPosition = -0.1
        reward.addChild(halo)
        // A dotted guide from pad to reward shows the bounce line. Parented to the pad so it
        // is removed together with the canopy and stays still when the reward bobs.
        let reach = placement.rewardRect.midX - placement.padRect.midX
        let rise = placement.rewardRect.midY - placement.roofY - 18
        for i in 1...9 {
            let t = CGFloat(i) / 10
            let dot = SKSpriteNode(color: gold.withAlphaComponent(0.85), size: CGSize(width: 3, height: 3))
            dot.position = CGPoint(x: (width * 0.5 + reach * t).rounded(),
                                   y: (18 + rise * t * (2 - t)).rounded())
            dot.zPosition = 0.3
            dot.name = "canopy.guide"
            pad.addChild(dot)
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
