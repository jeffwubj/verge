import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// What the endless director planned and what the builder actually produced for one chunk.
public struct EndlessPlanRecord: Equatable, Sendable {
    public let chunkIndex: Int
    public let planned: EndlessPattern?
    public let phase: RhythmPhase?
    public let districtIndex: Int
    /// The route actually built, derived from geometry and obstacles rather than the plan name.
    public let builtToken: String
    public let fallbackReason: RouteFallbackReason?
    public let isSpecial: Bool
    public let isTwoBeatFollowUp: Bool
}

/// Endless-mode geometry, obstacle placement and route bookkeeping.
///
/// Every layout here is built before the chunk exists on screen, and nothing in this file
/// moves a chunk that has already been spawned.
extension LevelBuilder {
    // Spacing rules shared by every endless layout (world points).
    /// Clear run after the landing edge before the first action.
    static let endlessEntryMargin: CGFloat = 84
    /// Clear run after the last action before the takeoff edge.
    static let endlessExitMargin: CGFloat = 96
    /// Minimum distance between consecutive actions so one lands before the next reads.
    static let endlessActionSpacing: CGFloat = 112
    /// Tight spacing for hutong hops, still above one full jump arc at low speed.
    static let endlessTightSpacing: CGFloat = 92
    static let endlessStepHeight: CGFloat = 22
    static let endlessStepWidth: CGFloat = 64

    // MARK: - Geometry

    /// Shapes the chunk under construction to the plan, falling back within a fixed budget.
    func applyEndlessGeometry(
        plan initialPlan: EndlessRoutePlan,
        prev: SequenceChunk,
        vx: CGFloat,
        seqType: inout SequenceType,
        topY: inout CGFloat,
        width: inout CGFloat,
        hallHeight: inout CGFloat
    ) {
        let tile = GameConfig.tileSize
        var plan = initialPlan
        var attempt = 0

        while true {
            var reason: RouteFallbackReason?
            var nextTop = topY
            var nextWidth = width
            var nextHall: CGFloat = 0
            var nextType: SequenceType = .roof

            switch plan.pattern {
            case .lowHallway:
                nextType = .hallway
                nextHall = vx > 640 ? 7 * tile : (vx > 480 ? 6 * tile : (vx > 320 ? 5 * tile : 4 * tile))
                nextWidth = max(width, 26 * tile)
                let ceiling = 228 - nextHall
                nextTop = min(max(prev.frame.maxY + tile, 38), max(38, ceiling))
                if nextHall < 4 * tile { reason = .hallwayTooLow }
                if nextWidth < requiredWidth(for: plan.pattern, vx: vx) { reason = .tooNarrow }
            case .stairDrop:
                // Readable staircase: each step drops 2-3 tiles onto a medium landing.
                // Stairs drop deeper than any ordinary roof step (at most 2 tiles), so the
                // staircase reads as its own route rather than ordinary height variation.
                let drop = CGFloat(rng.int(in: 3...4)) * tile
                nextTop = prev.frame.maxY - drop
                nextWidth = CGFloat(rng.int(in: 16...22)) * tile
                if nextTop < 38 + tile || prev.frame.maxY < 38 + 6 * tile { reason = .stairUnavailable }
            case .stepDownLanding:
                // A landing drop is deeper than a stair step so the two routes read differently.
                let drop = CGFloat(rng.int(in: 5...7)) * tile
                nextTop = prev.frame.maxY - drop
                nextWidth = max(width, 30 * tile)
                if nextTop < 38 { reason = .stairUnavailable }
            case .shortRoofHop, .shortRoofBeam, .shortRoofClean:
                nextWidth = CGFloat(rng.int(in: 13...17)) * tile
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -2...2)) * tile, hallway: false, hallHeight: 0)
                if plan.pattern != .shortRoofClean && vx > 720 { reason = .tooFast }
            case .longRecovery:
                nextWidth = CGFloat(rng.int(in: 36...48)) * tile
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -1...1)) * tile, hallway: false, hallHeight: 0)
            case .trafficJam:
                nextWidth = max(width, 24 * tile)
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -2...1)) * tile, hallway: false, hallHeight: 0)
                if nextWidth < 20 * tile { reason = .trafficUnavailable }
            default:
                // Wide combination roofs need room for entry, spacing and exit at this speed.
                nextWidth = max(width, requiredWidth(for: plan.pattern, vx: vx))
                nextWidth = min(nextWidth, 52 * tile)
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -3...2)) * tile, hallway: false, hallHeight: 0)
                if nextWidth < requiredWidth(for: plan.pattern, vx: vx) { reason = .tooNarrow }
            }

            // Never leave two exactly flat roofs in a row except on a deliberate recovery run.
            if plan.pattern != .longRecovery, plan.pattern != .stairDrop, plan.pattern != .stepDownLanding,
               abs(nextTop - prev.frame.maxY) < 4 {
                nextTop = clampEndlessTop(nextTop + tile, hallway: nextType == .hallway, hallHeight: nextHall)
            }

            if let reason {
                endlessFallbackReason = reason
                if var director = endlessDirector,
                   let next = director.fallbackPlan(after: plan, reason: reason, attempt: attempt) {
                    endlessDirector = director
                    plan = next
                    attempt += 1
                    continue
                }
                // Budget exhausted: the guaranteed wide clean roof.
                if let director = endlessDirector {
                    plan = director.safeRoofPlan(like: plan)
                }
                endlessFallbackReason = endlessFallbackReason ?? .candidatesExhausted
                seqType = .roof
                hallHeight = 0
                width = max(width, 30 * tile)
                topY = clampEndlessTop(prev.frame.maxY + tile, hallway: false, hallHeight: 0)
                activeEndlessPlan = plan
                return
            }

            seqType = nextType
            hallHeight = nextHall
            width = nextWidth
            topY = nextTop
            activeEndlessPlan = plan
            return
        }
    }

    private func clampEndlessTop(_ y: CGFloat, hallway: Bool, hallHeight: CGFloat) -> CGFloat {
        let ceiling: CGFloat = hallway ? 228 - hallHeight : 228
        return min(max(y, 38), max(38, ceiling))
    }

    /// Width a pattern needs so every action has a readable lead-in and exit at `vx`.
    func requiredWidth(for pattern: EndlessPattern, vx: CGFloat) -> CGFloat {
        let actions = pattern.actions.count
        guard actions > 0 else { return pattern == .longRecovery ? 36 * GameConfig.tileSize : 22 * GameConfig.tileSize }
        let spacing = pattern == .hutongHops ? Self.endlessTightSpacing : max(Self.endlessActionSpacing, vx * 0.26)
        let entry = pattern.isShortRoof ? 60 : Self.endlessEntryMargin
        let exit = pattern.isShortRoof ? 68 : Self.endlessExitMargin
        return entry + exit + CGFloat(actions - 1) * spacing + 48
    }

    // MARK: - Obstacles

    /// Places the plan's actions left to right with readable spacing. Returns an empty list
    /// for clean patterns. Short roofs use tighter margins because they carry one action.
    func placeEndlessObstacles(
        plan: EndlessRoutePlan,
        originX: CGFloat,
        width: CGFloat,
        topY: CGFloat,
        vx: CGFloat,
        ceilingY: CGFloat? = nil,
        into root: SKNode
    ) -> [ObstacleInstance] {
        let actions = plan.pattern.actions
        guard !actions.isEmpty, plan.pattern != .trafficJam else { return [] }
        let entry = plan.pattern.isShortRoof ? 60 : Self.endlessEntryMargin
        let exit = plan.pattern.isShortRoof ? 68 : Self.endlessExitMargin
        let usable = width - entry - exit
        guard usable > 24 else { return [] }

        var placed: [ObstacleInstance] = []
        let count = actions.count
        for (i, action) in actions.enumerated() {
            let t: CGFloat = count == 1 ? 0.5 : CGFloat(i) / CGFloat(count - 1)
            let jitter = count == 1 ? rng.cgFloat(in: -10...10) : 0
            let obstacleWidth: CGFloat = action == .slide ? 46 : 16
            let x = originX + entry + t * max(0, usable - obstacleWidth) + jitter
            let clampedX = min(max(x, originX + entry - 12), originX + width - exit - obstacleWidth + 12)
            let obstacle: ObstacleInstance
            switch action {
            case .jump:
                obstacle = ObstacleNodeBuilder.makeLowObstacle(originX: clampedX, roofY: topY, useAltSheet: plan.pattern == .hutongHops)
            case .slide:
                obstacle = ObstacleNodeBuilder.makeOverheadObstacle(originX: clampedX, roofY: topY, width: 46, ceilingY: ceilingY, theme: theme)
            }
            root.addChild(obstacle.node)
            placed.append(obstacle)
        }

        // Defensive spacing check; a layout that lost its spacing is stripped to a clean roof
        // rather than shipping an unreadable combination.
        let sorted = placed.sorted { $0.rect.minX < $1.rect.minX }
        for i in 1..<max(1, sorted.count) where sorted.count > 1 {
            if sorted[i].rect.minX - sorted[i - 1].rect.maxX < 56 {
                for obs in placed { obs.node.removeFromParent() }
                endlessFallbackReason = .tooNarrow
                return []
            }
        }
        return placed
    }

    /// Raised platform for `stepUpReward`, centered with clear run on both sides.
    func endlessStepRect(originX: CGFloat, width: CGFloat, topY: CGFloat) -> CGRect? {
        guard width >= Self.endlessStepWidth + 2 * Self.endlessEntryMargin else { return nil }
        let x = originX + (width - Self.endlessStepWidth) * 0.5
        return CGRect(x: x, y: topY, width: Self.endlessStepWidth, height: Self.endlessStepHeight)
    }

    // MARK: - Records

    /// Token describing the route actually built, used for cooldown and tests.
    static func endlessBuiltToken(chunk: SequenceChunk, previous: SequenceChunk?, isTraffic: Bool) -> String {
        if isTraffic { return "jam:J" }
        var parts: [String] = []
        let drop = previous.map { $0.frame.maxY - chunk.frame.maxY } ?? 0
        let shape: String
        if chunk.type == .hallway {
            shape = "hall"
        } else if drop >= 3 * GameConfig.tileSize - 1 || -drop >= 3 * GameConfig.tileSize - 1 {
            // Ordinary endless roofs step at most 2 tiles; 3-4 is a stair, 5+ a landing drop.
            shape = drop >= 5 * GameConfig.tileSize - 1 ? "drop" : "stair"
        } else if chunk.frame.width < 18 * GameConfig.tileSize {
            shape = "short"
        } else if chunk.type == .roof && chunk.solidRects.contains(where: { abs($0.maxY - chunk.frame.maxY - endlessStepHeight) < 0.5 && $0.height == endlessStepHeight }) {
            // Only the endless step platform counts; traffic vehicles also add solid rects.
            shape = "up"
        } else {
            shape = "roof"
        }
        for obs in chunk.obstacles.sorted(by: { $0.rect.minX < $1.rect.minX }) {
            parts.append(obs.kind == .low ? "J" : "S")
        }
        let acts = parts.joined()
        return "\(shape):\(acts.isEmpty ? "R" : acts)"
    }

    func recordEndlessChunk(_ chunk: SequenceChunk, previous: SequenceChunk?, isTraffic: Bool) {
        let token: String
        if chunk.type == .roof || chunk.type == .hallway {
            token = Self.endlessBuiltToken(chunk: chunk, previous: previous, isTraffic: isTraffic)
        } else {
            token = "special:\(chunk.type.rawValue)"
        }
        let fellBack = endlessFallbackReason != nil
        endlessDirector?.recordBuilt(token: token, fellBack: fellBack)
        endlessPlanRecords[chunk.index] = EndlessPlanRecord(
            chunkIndex: chunk.index,
            planned: activeEndlessPlan?.pattern,
            phase: activeEndlessPlan?.phase ?? endlessDirector?.phase,
            districtIndex: activeEndlessPlan?.districtIndex ?? endlessDirector?.districtIndex ?? 0,
            builtToken: token,
            fallbackReason: endlessFallbackReason,
            isSpecial: endlessChunkIsSpecial || !(chunk.type == .roof || chunk.type == .hallway),
            isTwoBeatFollowUp: activeEndlessPlan?.isTwoBeatFollowUp ?? false
        )
    }
}

/// Pixel platform for the endless step-up reward roof. Original shapes only, no new assets.
enum EndlessStepVisualBuilder {
    static func build(rect: CGRect, theme: ThemePalette) -> SKNode {
        let root = SKNode()
        let body = SKSpriteNode(color: theme.buildingTint.withAlphaComponent(1), size: rect.size)
        body.color = UIColor(white: 0.30, alpha: 1)
        body.colorBlendFactor = 0.6
        body.position = CGPoint(x: rect.midX, y: rect.midY)
        body.zPosition = 2
        root.addChild(body)
        let lip = SKSpriteNode(color: theme.accent.withAlphaComponent(0.85), size: CGSize(width: rect.width, height: 2))
        lip.position = CGPoint(x: rect.midX, y: rect.maxY - 1)
        lip.zPosition = 2.1
        root.addChild(lip)
        return root
    }
}
