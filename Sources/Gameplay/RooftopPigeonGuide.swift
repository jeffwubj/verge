import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Tuning

/// Constants for the optional rooftop pigeon reward arcs (endless mode only).
///
/// Reach numbers come from replaying `PlayerController`. Reward positions scale with the runner's
/// speed because jump distance does; heights sit where a held jump (single reward, first reward)
/// or a double jump (second reward) passes, above what a tapped jump or a running body can touch.
/// `RooftopPigeonGuideTests` re-checks every reward against the lowest and highest jump of every
/// city and theme, so these values cannot silently drift out of reach.
public enum RooftopPigeonTuning {
    /// Teaching covers the launch office, the first roof and the opening stretch of roof running.
    public static let teachingEndMeters = 150
    /// Chunk 0 is the office and chunk 1 the first roof; flocks start well after both.
    public static let firstEligibleChunkIndex = 4
    /// Travel required between one flock's roof and the next offer.
    public static let cooldownDistance: CGFloat = 1_400
    /// Share of otherwise eligible roofs that actually host a flock.
    public static let offerChance = 0.8

    /// Above this speed a held jump outruns even the widest generated roof.
    public static let maximumOfferSpeed: CGFloat = 430
    /// Below this speed the runner has not settled into the rooftop rhythm yet.
    public static let minimumOfferSpeed: CGFloat = 150

    public static let minimumRoofWidth: CGFloat = 300
    /// Clear roof kept before the takeoff lip and after the longest landing.
    public static let approachRunIn: CGFloat = 64
    public static let landingMargin: CGFloat = 36
    /// Slack for speed gained between fitting the arc and reaching the lip, plus a late jump.
    public static let speedSlack: CGFloat = 1.1
    public static let lateJumpSlack: CGFloat = 28

    /// Air-time factors (distance = factor × speed) covering the longest jump in the envelope,
    /// measured at 1.00 for a held jump and 1.55 for a double jump.
    public static let singleJumpReachFactor: CGFloat = 1.06
    public static let doubleJumpReachFactor: CGFloat = 1.66
    /// Above this speed a single held jump can already reach the double-jump reward, so only
    /// single-jump arcs are offered.
    public static let doubleJumpMaximumSpeed: CGFloat = 345
    /// Reward positions as a fraction of speed. The first sits on the climb of a held jump, before
    /// the apex where a floaty jump passes above it; the second sits where a double jump passes.
    public static let singleRewardFactor: CGFloat = 0.28
    public static let firstRewardFactor: CGFloat = 0.28
    public static let secondRewardFactor: CGFloat = 0.70
    /// Reward centre heights above the roof. A tapped jump tops out near 45 pt; a running head at 18.
    public static let singleRewardHeight: CGFloat = 72
    public static let firstRewardHeight: CGFloat = 72
    public static let secondRewardHeight: CGFloat = 140

    public static let pickupHitRadius: CGFloat = 14
    public static let singlePickupValue = 2
    public static let firstPickupValue = 2
    public static let secondPickupValue = 3
    /// Ceiling for one flock before the run's salary multiplier.
    public static let maximumFlockPayout = firstPickupValue + secondPickupValue
    /// Ceiling for a whole run, so pigeons stay a bonus rather than an income.
    public static let maximumRunPayout = 40

    /// The arc is fitted to the runner's speed once the roof is this close.
    public static let planLeadDistance: CGFloat = 260
    /// Birds lift off this far ahead of the runner so the climb reads before the jump.
    public static let flushDistance: CGFloat = 150
    /// Birds fly a little faster than the runner, leading rather than trailing.
    public static let flightLeadFactor: CGFloat = 1.06

    /// Last-train tickets own this stretch; pigeons stay out of it.
    public static let lastTrainExclusion = (LastTrainEvent.lowerBound - 80)...(LastTrainEvent.upperBound + 80)
    /// Boss roofs are at least this wide. Flocks keep clear of them.
    public static let bossRoofMinimumWidth: CGFloat = 880
    public static let bossClearance: CGFloat = 600

    /// Separates the pigeon stream from every level-builder stream.
    public static let seedSalt: UInt64 = 0x5049_4745_4F4E_5301
}

// MARK: - Plain inputs

/// SpriteKit-free snapshot of one level chunk.
public struct PigeonChunkSnapshot: Equatable, Sendable {
    public let index: Int
    public let type: SequenceType
    public let roofY: CGFloat
    public let minX: CGFloat
    public let maxX: CGFloat
    /// One plain building slab: no crane deck, hallway ceiling or overpass lanes.
    public let isPlainSlab: Bool
    public let obstacleRects: [CGRect]
    public let hasSetPiece: Bool

    public init(
        index: Int,
        type: SequenceType,
        roofY: CGFloat,
        minX: CGFloat,
        maxX: CGFloat,
        isPlainSlab: Bool,
        obstacleRects: [CGRect],
        hasSetPiece: Bool
    ) {
        self.index = index
        self.type = type
        self.roofY = roofY
        self.minX = minX
        self.maxX = maxX
        self.isPlainSlab = isPlainSlab
        self.obstacleRects = obstacleRects
        self.hasSetPiece = hasSetPiece
    }

    @MainActor
    public init(chunk: SequenceChunk) {
        let frame = chunk.frame
        let slab = chunk.solidRects.count == 1 ? chunk.solidRects[0] : nil
        let plain = slab.map {
            abs($0.maxY - frame.maxY) < 0.5 && $0.minX <= frame.minX + 0.5 && $0.maxX >= frame.maxX - 0.5
        } ?? false
        self.init(
            index: chunk.index,
            type: chunk.type,
            roofY: frame.maxY,
            minX: frame.minX,
            maxX: frame.maxX,
            isPlainSlab: plain,
            obstacleRects: chunk.obstacles.filter { !$0.triggered }.map(\.rect),
            hasSetPiece: chunk.collapseState != nil || chunk.bombState != nil
                || chunk.legState != nil || chunk.bossState != nil || chunk.splitRoute != nil
                || chunk.citySetPiece != nil || chunk.cityCast != nil
        )
    }

    public var width: CGFloat { maxX - minX }
    var isBossLike: Bool { type == .boss || width >= RooftopPigeonTuning.bossRoofMinimumWidth }
}

/// A reward on the arc. `dx` is measured from the takeoff lip, `height` from the roof top.
public struct PigeonArcPickup: Equatable, Sendable {
    public let dx: CGFloat
    public let height: CGFloat
    public let value: Int

    public init(dx: CGFloat, height: CGFloat, value: Int) {
        self.dx = dx
        self.height = height
        self.value = value
    }
}

/// A flock's roof and the arc fitted to the runner.
public struct PigeonArc: Equatable, Sendable {
    public let chunkIndex: Int
    public let roofY: CGFloat
    public let roofMinX: CGFloat
    public let roofMaxX: CGFloat
    public let lipX: CGFloat
    /// Horizontal span of the drawn flight, from lip to where the birds come back down.
    public let span: CGFloat
    public let apexHeight: CGFloat
    public let wantsDoubleJump: Bool
    public let pickups: [PigeonArcPickup]
    /// Farthest point the runner can land after chasing the arc, still on this roof.
    public let safeLandingEndX: CGFloat

    public init(
        chunkIndex: Int,
        roofY: CGFloat,
        roofMinX: CGFloat,
        roofMaxX: CGFloat,
        lipX: CGFloat,
        span: CGFloat,
        apexHeight: CGFloat,
        wantsDoubleJump: Bool,
        pickups: [PigeonArcPickup],
        safeLandingEndX: CGFloat
    ) {
        self.chunkIndex = chunkIndex
        self.roofY = roofY
        self.roofMinX = roofMinX
        self.roofMaxX = roofMaxX
        self.lipX = lipX
        self.span = span
        self.apexHeight = apexHeight
        self.wantsDoubleJump = wantsDoubleJump
        self.pickups = pickups
        self.safeLandingEndX = safeLandingEndX
    }

    public func pickupPoint(_ pickup: PigeonArcPickup) -> CGPoint {
        CGPoint(x: lipX + pickup.dx, y: roofY + pickup.height)
    }

    /// Parabola height above the roof at world `x`, zero outside the span.
    public func height(atX x: CGFloat) -> CGFloat {
        guard span > 0 else { return 0 }
        let t = (x - lipX) / span
        guard t > 0, t < 1 else { return 0 }
        return 4 * apexHeight * t * (1 - t)
    }

    public func samples(count: Int) -> [CGPoint] {
        guard count > 1 else { return [] }
        return (0..<count).map { i in
            let t = CGFloat(i) / CGFloat(count - 1)
            let x = lipX + span * t
            return CGPoint(x: x, y: roofY + height(atX: x))
        }
    }
}

// MARK: - Planner

/// Deterministic rules for choosing roofs and fitting arcs. No SpriteKit, no shared RNG.
public enum RooftopPigeonPlanner {
    /// Keyed only by seed and chunk index, so the result never depends on inspection order.
    public static func offerRoll(seed: UInt64, chunkIndex: Int) -> Double {
        var rng = SeededRNG(seed: mixedSeed(seed: seed, chunkIndex: chunkIndex))
        return rng.double(in: 0...1)
    }

    static func mixedSeed(seed: UInt64, chunkIndex: Int) -> UInt64 {
        var z = (seed ^ RooftopPigeonTuning.seedSalt) &+ UInt64(bitPattern: Int64(chunkIndex)) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Structural safety: a plain, empty, wide roof whose landing is not crowded by the next building.
    public static func isSafeOpenRoof(_ roof: PigeonChunkSnapshot, neighbours: [PigeonChunkSnapshot]) -> Bool {
        guard roof.type == .roof,
              roof.index >= RooftopPigeonTuning.firstEligibleChunkIndex,
              roof.isPlainSlab,
              !roof.hasSetPiece,
              roof.obstacleRects.isEmpty,
              roof.width >= RooftopPigeonTuning.minimumRoofWidth else { return false }
        for other in neighbours where other.index != roof.index {
            if other.isBossLike {
                let gap = max(other.minX - roof.maxX, roof.minX - other.maxX)
                if gap < RooftopPigeonTuning.bossClearance { return false }
            }
            // A taller neighbour right after the roof turns a long landing into a wall hit.
            if other.index == roof.index + 1 && other.roofY > roof.roofY + 4 { return false }
        }
        return true
    }

    /// Teaching, last-train and boss stretches never host a flock.
    public static func isExcludedStretch(_ roof: PigeonChunkSnapshot) -> Bool {
        let startMeters = Int(roof.minX / 10)
        let endMeters = Int(roof.maxX / 10)
        if startMeters < RooftopPigeonTuning.teachingEndMeters { return true }
        if roof.isBossLike { return true }
        let exclusion = RooftopPigeonTuning.lastTrainExclusion
        return startMeters <= exclusion.upperBound && endMeters >= exclusion.lowerBound
    }

    /// Double-jump arcs appear on every other offer once the runner is past the opening.
    public static func wantsDoubleJump(seed: UInt64, roof: PigeonChunkSnapshot) -> Bool {
        guard roof.minX / 10 >= 400 else { return false }
        var rng = SeededRNG(seed: mixedSeed(seed: seed, chunkIndex: roof.index) ^ 0xA5A5_A5A5_A5A5_A5A5)
        return rng.bool(chance: 0.5)
    }

    /// Fits an arc to `speed`. Returns nil when the roof cannot hold the longest landing.
    public static func fitArc(seed: UInt64, roof: PigeonChunkSnapshot, speed rawSpeed: CGFloat) -> PigeonArc? {
        // Rewards are placed for the runner's current speed; the landing reservation also covers
        // the speed gained on the way to the lip.
        let speed = rawSpeed
        let landingSpeed = rawSpeed * RooftopPigeonTuning.speedSlack
        guard rawSpeed >= RooftopPigeonTuning.minimumOfferSpeed,
              rawSpeed <= RooftopPigeonTuning.maximumOfferSpeed else { return nil }
        var wantsDouble = wantsDoubleJump(seed: seed, roof: roof) && rawSpeed <= RooftopPigeonTuning.doubleJumpMaximumSpeed
        var reach = (wantsDouble ? RooftopPigeonTuning.doubleJumpReachFactor : RooftopPigeonTuning.singleJumpReachFactor) * landingSpeed
        let lipCandidate = roof.minX + RooftopPigeonTuning.approachRunIn
        // A double-jump arc needs a longer landing; fall back to the single-jump arc when the roof
        // is too short for it.
        if wantsDouble, lipCandidate + reach + RooftopPigeonTuning.lateJumpSlack + RooftopPigeonTuning.landingMargin > roof.maxX {
            wantsDouble = false
            reach = RooftopPigeonTuning.singleJumpReachFactor * landingSpeed
        }
        let lip = lipCandidate
        let landingEnd = lip + reach + RooftopPigeonTuning.lateJumpSlack
        guard landingEnd + RooftopPigeonTuning.landingMargin <= roof.maxX else { return nil }

        let pickups: [PigeonArcPickup]
        let apex: CGFloat
        if wantsDouble {
            pickups = [
                PigeonArcPickup(dx: RooftopPigeonTuning.firstRewardFactor * speed, height: RooftopPigeonTuning.firstRewardHeight, value: RooftopPigeonTuning.firstPickupValue),
                PigeonArcPickup(dx: RooftopPigeonTuning.secondRewardFactor * speed, height: RooftopPigeonTuning.secondRewardHeight, value: RooftopPigeonTuning.secondPickupValue)
            ]
            // Birds climb past the second reward so the arc reads as "higher than one jump".
            apex = RooftopPigeonTuning.secondRewardHeight + 10
        } else {
            pickups = [
                PigeonArcPickup(dx: RooftopPigeonTuning.singleRewardFactor * speed, height: RooftopPigeonTuning.singleRewardHeight, value: RooftopPigeonTuning.singlePickupValue)
            ]
            apex = RooftopPigeonTuning.singleRewardHeight + 8
        }
        // Every reward must sit over the roof with room to spare.
        guard pickups.allSatisfy({ lip + $0.dx < roof.maxX - RooftopPigeonTuning.landingMargin }) else { return nil }

        return PigeonArc(
            chunkIndex: roof.index,
            roofY: roof.roofY,
            roofMinX: roof.minX,
            roofMaxX: roof.maxX,
            lipX: lip,
            span: reach,
            apexHeight: apex,
            wantsDoubleJump: wantsDouble,
            pickups: pickups,
            safeLandingEndX: landingEnd
        )
    }
}

// MARK: - Runtime

public enum RooftopPigeonEvent: Equatable, Sendable {
    case flockAppeared
    case flockFlushed
    case pickupCollected(value: Int, at: CGPoint)
}

/// Read-only view of the run for one frame.
public struct RooftopPigeonFrame {
    public var dt: TimeInterval
    public var playerRect: CGRect
    public var playerX: CGFloat
    public var playerSpeed: CGFloat
    public var isPlayerOnFloor: Bool
    public var distanceMeters: Int
    public var chunks: [PigeonChunkSnapshot]
    /// Earliest start of the next boss roof beyond the generated chunks.
    public var nextBossWorldX: CGFloat
    /// A teaching cue, banner or event currently owns the player's attention.
    public var attentionBusy: Bool
    public var cameraLeftX: CGFloat
    public var cameraRightX: CGFloat = -.infinity
    public var previousPlayerRect: CGRect?

    public init(
        dt: TimeInterval,
        playerRect: CGRect,
        playerX: CGFloat,
        playerSpeed: CGFloat,
        isPlayerOnFloor: Bool,
        distanceMeters: Int,
        chunks: [PigeonChunkSnapshot],
        nextBossWorldX: CGFloat = .infinity,
        attentionBusy: Bool,
        cameraLeftX: CGFloat
    ) {
        self.dt = dt
        self.playerRect = playerRect
        self.playerX = playerX
        self.playerSpeed = playerSpeed
        self.isPlayerOnFloor = isPlayerOnFloor
        self.distanceMeters = distanceMeters
        self.chunks = chunks
        self.nextBossWorldX = nextBossWorldX
        self.attentionBusy = attentionBusy
        self.cameraLeftX = cameraLeftX
    }
}

/// Optional rooftop pigeon reward arcs for endless runs.
///
/// Decorative rooftop doves are untouched. This adds an occasional marked flock on a safe roof
/// that lifts off as the runner arrives and traces a jump arc over that same roof. Following it is
/// always optional: nothing here harms, slows or redirects the runner, and a skipped flock just
/// flies away.
@MainActor
public final class RooftopPigeonGuide {
    private enum Phase { case perched, flying, leaving }

    private struct Flock {
        let roof: PigeonChunkSnapshot
        var arc: PigeonArc?
        var phase: Phase
        let root: SKNode
        var birds: [SKSpriteNode]
        var birdX: [CGFloat]
        var rewards: [SKNode]
        var collected: [Bool]
        var paidOut: Int
        var leaveTimer: TimeInterval
    }

    public static let rootNodeName = "pigeonGuide.flock"

    public private(set) var isEnabled = false
    public private(set) var offeredFlockCount = 0
    public private(set) var collectedPickupCount = 0
    /// Raw payout this run, before the salary multiplier.
    public private(set) var awardedTotal = 0
    public private(set) var activeChunkIndex: Int?

    private var seed: UInt64 = 0
    private var decidedChunks: Set<Int> = []
    private var lastOfferRoofMaxX: CGFloat = -.greatestFiniteMagnitude
    private var flock: Flock?
    private weak var worldLayer: SKNode?

    public init() {}

    // MARK: Lifecycle

    /// Begins a run. Daily challenges leave the guide disabled and inert.
    public func reset(seed: UInt64, endless: Bool, worldLayer: SKNode) {
        clear()
        self.seed = seed
        self.worldLayer = worldLayer
        isEnabled = endless
    }

    /// Removes every node and forgets the run. Safe to call at any time.
    public func clear() {
        removeFlockNodes()
        flock = nil
        activeChunkIndex = nil
        decidedChunks.removeAll()
        lastOfferRoofMaxX = -.greatestFiniteMagnitude
        offeredFlockCount = 0
        collectedPickupCount = 0
        awardedTotal = 0
        isEnabled = false
        seed = 0
    }

    /// Death or leaving play: the current flock vanishes, earned score is untouched.
    public func dismiss() {
        removeFlockNodes()
        flock = nil
        activeChunkIndex = nil
    }

    private func removeFlockNodes() {
        guard let flock else { return }
        flock.root.removeAllActions()
        for child in flock.root.children { child.removeAllActions() }
        flock.root.removeFromParent()
    }

    // MARK: Inspection

    public var activeArc: PigeonArc? { flock?.arc }
    public var isFlockFlying: Bool { flock?.phase == .flying }
    public var hasActiveFlock: Bool { flock != nil }
    public var flockRootNode: SKNode? { flock?.root }
    /// Rewards still waiting to be collected, in world space.
    public var activeRewardRects: [CGRect] {
        guard let flock, let arc = flock.arc, flock.phase != .leaving else { return [] }
        let r = RooftopPigeonTuning.pickupHitRadius
        return arc.pickups.indices.compactMap { i in
            guard !flock.collected[i] else { return nil }
            let p = arc.pickupPoint(arc.pickups[i])
            return CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        }
    }

    // MARK: Update

    @discardableResult
    public func update(_ frame: RooftopPigeonFrame, reservedRoofs: Set<Int> = []) -> [RooftopPigeonEvent] {
        guard isEnabled else { return [] }
        var events: [RooftopPigeonEvent] = []
        let dt = CGFloat(min(max(frame.dt, 0), 0.05))

        if let oldest = frame.chunks.first?.index, decidedChunks.count > frame.chunks.count {
            decidedChunks = decidedChunks.filter { $0 >= oldest }
        }
        // The level recycled the roof: its flock goes with it.
        if let current = flock, reservedRoofs.contains(current.roof.index) || !frame.chunks.contains(where: { $0.index == current.roof.index }) {
            // A recycled roof is already off screen; a roof another planner claimed keeps its birds until then.
            if current.roof.maxX < frame.cameraLeftX - 60 || !frame.chunks.contains(where: { $0.index == current.roof.index }) {
                dismiss()
            }
        }

        if flock == nil, offerIfDue(frame, reservedRoofs: reservedRoofs) {
            events.append(.flockAppeared)
        }
        guard var current = flock else { return events }

        // Fit the arc to the runner's speed while the roof is still ahead.
        if current.phase == .perched, current.arc == nil, current.roof.minX <= max(frame.playerX + RooftopPigeonTuning.planLeadDistance, frame.cameraRightX + 36) {
            guard let arc = RooftopPigeonPlanner.fitArc(seed: seed, roof: current.roof, speed: frame.playerSpeed) else {
                // Too fast for this roof now: the birds leave quietly, no arc, no penalty.
                current.phase = .leaving
                flock = current
                beginLeaving(&flock!)
                return events
            }
            current.arc = arc
            layOutArc(arc, flock: &current)
        }

        switch current.phase {
        case .perched:
            if let arc = current.arc {
                let gap = arc.lipX - frame.playerX
                if gap <= RooftopPigeonTuning.flushDistance && frame.playerX < arc.lipX + 4 {
                    current.phase = .flying
                    startFlight(&current)
                    events.append(.flockFlushed)
                } else if frame.playerX >= arc.lipX + 4 {
                    // The runner is past the lip without a readable lead-in; withdraw.
                    current.phase = .leaving
                    beginLeaving(&current)
                }
            } else if frame.playerX > current.roof.minX - 40 {
                current.phase = .leaving
                beginLeaving(&current)
            }

        case .flying:
            if let arc = current.arc {
                flyBirds(&current, arc: arc, dt: dt, runnerSpeed: frame.playerSpeed)
                collectRewards(&current, arc: arc, frame: frame, events: &events)
                let birdsDone = current.birdX.allSatisfy { $0 > arc.lipX + arc.span }
                if frame.playerX > arc.safeLandingEndX || (birdsDone && frame.playerX > arc.lipX + arc.span * 0.5) {
                    current.phase = .leaving
                    beginLeaving(&current)
                }
            }

        case .leaving:
            current.leaveTimer += TimeInterval(dt)
            let climb = 90 * dt
            for (i, bird) in current.birds.enumerated() {
                bird.position.x += (frame.playerSpeed * 0.4 + 40) * dt
                bird.position.y += climb + CGFloat(i % 2) * 10 * dt
            }
            current.root.alpha = max(0, 1 - CGFloat(current.leaveTimer / 0.7))
            if current.leaveTimer >= 0.7 {
                flock = current
                dismiss()
                return events
            }
        }

        if current.roof.maxX < frame.cameraLeftX - 60 {
            flock = current
            dismiss()
            return events
        }
        flock = current
        return events
    }

    // MARK: Offering

    private func offerIfDue(_ frame: RooftopPigeonFrame, reservedRoofs: Set<Int>) -> Bool {
        guard !frame.attentionBusy else { return false }
        guard frame.distanceMeters >= RooftopPigeonTuning.teachingEndMeters else { return false }
        guard frame.playerSpeed <= RooftopPigeonTuning.maximumOfferSpeed else { return false }
        guard awardedTotal < RooftopPigeonTuning.maximumRunPayout else { return false }

        for roof in frame.chunks where !decidedChunks.contains(roof.index) {
            // Roofs the runner already reached are never offered.
            guard roof.minX > frame.playerX + RooftopPigeonTuning.planLeadDistance * 0.5 else {
                decidedChunks.insert(roof.index)
                continue
            }
            // The next building must exist before the landing can be judged.
            guard frame.chunks.contains(where: { $0.index == roof.index + 1 }) else { continue }
            decidedChunks.insert(roof.index)

            let firstRewardX = roof.minX + RooftopPigeonTuning.approachRunIn
                + RooftopPigeonTuning.firstRewardFactor * frame.playerSpeed
            guard firstRewardX >= frame.cameraRightX + 36,
                  !reservedRoofs.contains(roof.index),
                  frame.nextBossWorldX - roof.maxX >= RooftopPigeonTuning.bossClearance,
                  RooftopPigeonPlanner.isSafeOpenRoof(roof, neighbours: frame.chunks),
                  !RooftopPigeonPlanner.isExcludedStretch(roof) else { continue }
            guard roof.minX - lastOfferRoofMaxX >= RooftopPigeonTuning.cooldownDistance else { continue }
            guard RooftopPigeonPlanner.offerRoll(seed: seed, chunkIndex: roof.index) < RooftopPigeonTuning.offerChance else { continue }

            spawn(roof)
            lastOfferRoofMaxX = roof.maxX
            return true
        }
        return false
    }

    // MARK: Collection

    private func collectRewards(_ flock: inout Flock, arc: PigeonArc, frame: RooftopPigeonFrame, events: inout [RooftopPigeonEvent]) {
        // Rewards hang well above a standing runner; requiring the runner to be airborne keeps a
        // tall jump bonus from ever turning them into a ground pickup.
        guard !frame.isPlayerOnFloor else { return }
        for i in arc.pickups.indices where !flock.collected[i] {
            let pickup = arc.pickups[i]
            let p = arc.pickupPoint(pickup)
            let r = RooftopPigeonTuning.pickupHitRadius
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            guard PickupContact.intersects(rect, from: frame.previousPlayerRect ?? frame.playerRect, to: frame.playerRect) else { continue }
            // Once per pickup, capped per flock and per run.
            flock.collected[i] = true
            let flockRoom = RooftopPigeonTuning.maximumFlockPayout - flock.paidOut
            let runRoom = RooftopPigeonTuning.maximumRunPayout - awardedTotal
            let value = max(0, min(pickup.value, flockRoom, runRoom))
            flock.paidOut += value
            let node = flock.rewards[i]
            node.removeAllActions()
            if MotionEffectsPolicy.prefersReducedMotion {
                node.isHidden = true
            } else {
                node.run(.sequence([.group([.scale(to: 1.6, duration: 0.12), .fadeOut(withDuration: 0.12)]), .hide()]))
            }
            guard value > 0 else { continue }
            collectedPickupCount += 1
            awardedTotal += value
            events.append(.pickupCollected(value: value, at: p))
        }
    }

    // MARK: Visuals — original dove art plus shape cues

    private func spawn(_ roof: PigeonChunkSnapshot) {
        guard let worldLayer else { return }
        let root = SKNode()
        root.name = Self.rootNodeName
        root.zPosition = GameConfig.playerZ - 1

        let frames = AssetManifest.shared.doveFrames
        let idle = frames.count >= 4 ? frames[3] : frames.first
        idle?.filteringMode = .nearest

        // Birds wait just before the takeoff lip, all facing the way the runner is heading.
        let perchX = roof.minX + RooftopPigeonTuning.approachRunIn - 26
        var birds: [SKSpriteNode] = []
        for i in 0..<5 {
            let bird = SKSpriteNode(texture: idle, size: CGSize(width: 13, height: 13))
            bird.name = "pigeonGuide.bird"
            bird.position = CGPoint(x: perchX + CGFloat(i - 2) * 9, y: roof.roofY + 6 + (i % 2 == 0 ? 0 : 2))
            root.addChild(bird)
            birds.append(bird)
        }

        // A chevron over the huddle marks this flock as different from the scattered doves.
        let marker = SKShapeNode(path: RooftopPigeonArt.chevronPath(pointingUp: true, size: 7))
        marker.name = "pigeonGuide.marker"
        marker.strokeColor = RooftopPigeonArt.cueInk
        marker.lineWidth = 2.5
        marker.lineCap = .round
        marker.glowWidth = 0
        marker.position = CGPoint(x: perchX, y: roof.roofY + 26)
        root.addChild(marker)
        let markerHalo = SKShapeNode(path: RooftopPigeonArt.chevronPath(pointingUp: true, size: 7))
        markerHalo.strokeColor = .white
        markerHalo.lineWidth = 1.2
        markerHalo.lineCap = .round
        marker.addChild(markerHalo)
        if !MotionEffectsPolicy.prefersReducedMotion {
            marker.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 3, duration: 0.5),
                .moveBy(x: 0, y: -3, duration: 0.5)
            ])))
        }

        worldLayer.addChild(root)
        flock = Flock(
            roof: roof, arc: nil, phase: .perched, root: root, birds: birds,
            birdX: birds.map(\.position.x), rewards: [],
            collected: [], paidOut: 0, leaveTimer: 0
        )
        activeChunkIndex = roof.index
        offeredFlockCount += 1
    }

    private func layOutArc(_ arc: PigeonArc, flock: inout Flock) {
        // Trail of chevrons: rising ones point up, falling ones point along the descent.
        let trail = SKNode()
        trail.name = "pigeonGuide.trail"
        let points = arc.samples(count: 13)
        for i in 1..<(points.count - 1) {
            let rising = points[min(i + 1, points.count - 1)].y >= points[i].y
            let chevron = SKShapeNode(path: RooftopPigeonArt.chevronPath(pointingUp: rising, size: 3.5))
            chevron.strokeColor = .white
            chevron.lineWidth = 1.4
            chevron.lineCap = .round
            chevron.alpha = 0.85
            chevron.position = CGPoint(x: points[i].x, y: points[i].y + 10)
            let shade = SKShapeNode(path: RooftopPigeonArt.chevronPath(pointingUp: rising, size: 3.5))
            shade.strokeColor = RooftopPigeonArt.cueInk
            shade.lineWidth = 3
            shade.lineCap = .round
            shade.zPosition = -0.1
            chevron.addChild(shade)
            trail.addChild(chevron)
        }
        flock.root.addChild(trail)

        // Takeoff lip: an upward arrow standing on the roof.
        let lip = SKNode()
        lip.name = "pigeonGuide.lip"
        lip.position = CGPoint(x: arc.lipX, y: arc.roofY + 1)
        let arrowShade = SKShapeNode(path: RooftopPigeonArt.lipArrowPath())
        arrowShade.strokeColor = RooftopPigeonArt.cueInk
        arrowShade.fillColor = RooftopPigeonArt.cueInk
        arrowShade.lineWidth = 3
        let arrow = SKShapeNode(path: RooftopPigeonArt.lipArrowPath())
        arrow.strokeColor = .white
        arrow.fillColor = .white
        arrow.lineWidth = 1
        lip.addChild(arrowShade)
        lip.addChild(arrow)
        flock.root.addChild(lip)

        if arc.wantsDoubleJump {
            // Doubled chevron above the first apex: tap again here.
            let hint = SKShapeNode(path: RooftopPigeonArt.doubleChevronPath())
            hint.name = "pigeonGuide.doubleHint"
            hint.strokeColor = .white
            hint.lineWidth = 1.6
            hint.lineCap = .round
            hint.position = CGPoint(x: arc.lipX + arc.pickups[0].dx + 18, y: arc.roofY + RooftopPigeonTuning.firstRewardHeight + 22)
            let hintShade = SKShapeNode(path: RooftopPigeonArt.doubleChevronPath())
            hintShade.strokeColor = RooftopPigeonArt.cueInk
            hintShade.lineWidth = 3.4
            hintShade.lineCap = .round
            hintShade.zPosition = -0.1
            hint.addChild(hintShade)
            flock.root.addChild(hint)
        }

        let frames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
        var rewards: [SKNode] = []
        for (i, pickup) in arc.pickups.enumerated() {
            let reward = SKNode()
            reward.name = "pigeonGuide.reward"
            reward.position = arc.pickupPoint(pickup)
            // Diamond ring reads by shape; the higher reward gets a second ring.
            let ringShade = SKShapeNode(path: RooftopPigeonArt.diamondPath(radius: 12))
            ringShade.strokeColor = RooftopPigeonArt.cueInk
            ringShade.lineWidth = 3.2
            let ring = SKShapeNode(path: RooftopPigeonArt.diamondPath(radius: 12))
            ring.strokeColor = .white
            ring.lineWidth = 1.4
            ring.fillColor = UIColor.white.withAlphaComponent(0.14)
            reward.addChild(ringShade)
            reward.addChild(ring)
            if pickup.value > RooftopPigeonTuning.firstPickupValue {
                let outer = SKShapeNode(path: RooftopPigeonArt.diamondPath(radius: 16))
                outer.strokeColor = .white
                outer.lineWidth = 1
                reward.addChild(outer)
            }
            if !frames.isEmpty {
                let icon = SKSpriteNode(texture: frames[pickup.value > RooftopPigeonTuning.firstPickupValue && frames.count > 1 ? 1 : 0], size: CGSize(width: 16, height: 16))
                icon.texture?.filteringMode = .nearest
                reward.addChild(icon)
            }
            flock.root.addChild(reward)
            rewards.append(reward)
        }
        flock.rewards = rewards
        flock.collected = Array(repeating: false, count: rewards.count)
    }

    private func startFlight(_ flock: inout Flock) {
        let frames = AssetManifest.shared.doveFrames
        for bird in flock.birds {
            bird.xScale = 1
            guard frames.count >= 3 else { continue }
            if MotionEffectsPolicy.prefersReducedMotion {
                // Hold one flight pose instead of a fast wingbeat.
                bird.texture = frames[1]
            } else {
                bird.run(.repeatForever(.animate(with: Array(frames[0..<3]), timePerFrame: 1.0 / 15.0)), withKey: "pigeonGuide.fly")
            }
        }
        flock.root.childNode(withName: "pigeonGuide.marker")?.removeFromParent()
        flock.birdX = flock.birds.map(\.position.x)
    }

    private func flyBirds(_ flock: inout Flock, arc: PigeonArc, dt: CGFloat, runnerSpeed: CGFloat) {
        let speed = max(runnerSpeed, RooftopPigeonTuning.minimumOfferSpeed) * RooftopPigeonTuning.flightLeadFactor
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        for i in flock.birds.indices {
            flock.birdX[i] += speed * dt
            let x = flock.birdX[i]
            let bird = flock.birds[i]
            if x <= arc.lipX {
                // Run-up from the perch to the lip, staying low.
                bird.position = CGPoint(x: x, y: arc.roofY + 8)
            } else if x < arc.lipX + arc.span {
                let stagger: CGFloat = reduced ? 0 : CGFloat(i - 2) * 2
                bird.position = CGPoint(x: x, y: arc.roofY + 8 + arc.height(atX: x) + stagger)
            } else {
                bird.position.x = x
                bird.position.y += 60 * dt
            }
        }
    }

    private func beginLeaving(_ flock: inout Flock) {
        flock.leaveTimer = 0
        for reward in flock.rewards where !reward.isHidden {
            reward.removeAllActions()
            reward.run(.sequence([.fadeOut(withDuration: 0.25), .hide()]))
        }
        for name in ["pigeonGuide.trail", "pigeonGuide.lip", "pigeonGuide.doubleHint", "pigeonGuide.marker"] {
            flock.root.childNode(withName: name)?.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
        }
        let frames = AssetManifest.shared.doveFrames
        for bird in flock.birds where frames.count >= 3 {
            if MotionEffectsPolicy.prefersReducedMotion {
                bird.texture = frames[1]
            } else if bird.action(forKey: "pigeonGuide.fly") == nil {
                bird.run(.repeatForever(.animate(with: Array(frames[0..<3]), timePerFrame: 1.0 / 15.0)), withKey: "pigeonGuide.fly")
            }
        }
    }
}

// MARK: - Cue shapes

/// Vector cue shapes. Each cue is carried by silhouette, with a dark edge so it reads on any sky.
enum RooftopPigeonArt {
    static let cueInk = UIColor(white: 0.05, alpha: 0.85)

    static func chevronPath(pointingUp: Bool, size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let s: CGFloat = pointingUp ? 1 : -1
        path.move(to: CGPoint(x: -size, y: -size * 0.6 * s))
        path.addLine(to: CGPoint(x: 0, y: size * 0.5 * s))
        path.addLine(to: CGPoint(x: size, y: -size * 0.6 * s))
        return path
    }

    static func doubleChevronPath() -> CGPath {
        let path = CGMutablePath()
        for dy in [CGFloat(0), 6] {
            path.addPath(chevronPath(pointingUp: true, size: 5), transform: CGAffineTransform(translationX: 0, y: dy))
        }
        return path
    }

    static func lipArrowPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 13))
        path.addLine(to: CGPoint(x: -6, y: 5))
        path.addLine(to: CGPoint(x: -2, y: 5))
        path.addLine(to: CGPoint(x: -2, y: 0))
        path.addLine(to: CGPoint(x: 2, y: 0))
        path.addLine(to: CGPoint(x: 2, y: 5))
        path.addLine(to: CGPoint(x: 6, y: 5))
        path.closeSubpath()
        return path
    }

    static func diamondPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addLine(to: CGPoint(x: radius, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -radius))
        path.addLine(to: CGPoint(x: -radius, y: 0))
        path.closeSubpath()
        return path
    }
}
