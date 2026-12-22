import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// What the endless director planned and what the builder actually produced for one chunk.
public struct EndlessPlanRecord: Equatable, Sendable {
    public let chunkIndex: Int
    public let distanceMeters: Int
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
    /// Minimum spacing for hutong hops before scaling for running speed.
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
                nextWidth = max(width, 26 * tile, requiredWidth(for: plan.pattern, vx: vx))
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
                nextWidth = max(width, 36 * tile)
                if nextTop < 38 { reason = .stairUnavailable }
            case .shortRoofHop, .shortRoofBeam, .shortRoofClean:
                nextWidth = CGFloat(rng.int(in: 13...17)) * tile
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -2...2)) * tile, hallway: false, hallHeight: 0)
                if plan.pattern != .shortRoofClean {
                    nextWidth = max(nextWidth, requiredWidth(for: plan.pattern, vx: vx))
                    if vx > 720 { reason = .tooFast }
                }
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
                let widthCap = plan.pattern.actions.count >= 3 ? 68 * tile : 52 * tile
                nextWidth = min(nextWidth, widthCap)
                nextTop = clampEndlessTop(prev.frame.maxY + CGFloat(rng.int(in: -2...2)) * tile, hallway: false, hallHeight: 0)
                if nextWidth < requiredWidth(for: plan.pattern, vx: vx) { reason = .tooNarrow }
            }

            // Rebuild elevation between downhill runs. Otherwise San Francisco's
            // stair and downhill plans spend much of the run hugging the minimum roof height.
            if modifiers.city == .sanFrancisco, prev.frame.maxY < 190,
               nextType == .roof, plan.pattern != .stairDrop, plan.pattern != .stepDownLanding {
                nextTop = clampEndlessTop(prev.frame.maxY + max(tile, abs(nextTop - prev.frame.maxY)), hallway: false, hallHeight: 0)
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

    // A released tap takes about 0.39s on level ground, longer in snow. Leave
    // room to land and take off again before a second prop or the next gap.
    private func margins(for pattern: EndlessPattern, vx: CGFloat) -> (entry: CGFloat, exit: CGFloat) {
        let entry = max(pattern.isShortRoof ? 60 : Self.endlessEntryMargin, vx * 0.30 - 18)
        let minimumExit = pattern.isShortRoof ? 68 : Self.endlessExitMargin
        let exit = pattern.actions.last == .jump ? max(minimumExit, vx * 0.30 + 6) : minimumExit
        return (entry, exit)
    }

    func requiredWidth(for pattern: EndlessPattern, vx: CGFloat) -> CGFloat {
        let actions = pattern.actions.count
        if pattern == .stepUpReward {
            return max(22 * GameConfig.tileSize, Self.endlessStepWidth + 2 * (vx * 0.26 + 32))
        }
        // Give optional arcs a landing on the same roof, even after normal acceleration.
        if pattern == .openRun || pattern == .longRecovery { return 36 * GameConfig.tileSize }
        guard actions > 0 else { return 22 * GameConfig.tileSize }
        let (entry, exit) = margins(for: pattern, vx: vx)
        let spacing: CGFloat
        switch pattern {
        case .hutongHops: spacing = max(Self.endlessTightSpacing, vx * 0.46)
        case .doubleBeam: spacing = max(Self.endlessActionSpacing, vx * 0.26)
        case .longRunWeave, .rainFront, .snowDrift, .neonRelay, .rareRelay, .rareHopRelay, .emberChain,
             .rainBack, .snowTail, .neonMirror, .emberBack:
            spacing = max(180, vx * 0.50)
        default: spacing = max(Self.endlessActionSpacing, vx * 0.50)
        }
        return entry + exit + CGFloat(actions - 1) * spacing + 48
    }

    // MARK: - Obstacles

    // Special hallways have no ordinary plan. Apply the same landing and exit
    // margins instead of rolling independent props next to the doorway or edge.
    func specialHallwayPattern(width: CGFloat, vx: CGFloat) -> EndlessPattern {
        if width >= requiredWidth(for: .lowHallway, vx: vx) { return .lowHallway }
        if width >= requiredWidth(for: .singleBeam, vx: vx) { return .singleBeam }
        return .openRun
    }

    /// Places the plan's actions left to right with readable spacing. Returns an empty list
    /// for clean patterns. Short roofs use tighter margins because they carry one action.
    func placeEndlessObstacles(
        pattern: EndlessPattern,
        originX: CGFloat,
        width: CGFloat,
        topY: CGFloat,
        vx: CGFloat,
        ceilingY: CGFloat? = nil,
        into root: SKNode
    ) -> [ObstacleInstance] {
        let actions = pattern.actions
        guard !actions.isEmpty, pattern != .trafficJam else { return [] }
        let (entry, exit) = margins(for: pattern, vx: vx)
        let usable = width - entry - exit
        guard usable > 24 else { return [] }

        var placed: [ObstacleInstance] = []
        let count = actions.count
        for (i, action) in actions.enumerated() {
            let t: CGFloat = count == 1 ? 0.5 : CGFloat(i) / CGFloat(count - 1)
            let jitter = count == 1 ? rng.cgFloat(in: -10...10) : 0
            let obstacleWidth: CGFloat = action == .slide ? 46 : 16
            let x = originX + entry + t * max(0, usable - obstacleWidth) + jitter
            let clampedX = min(max(x, originX + entry - 12), originX + width - exit - obstacleWidth)
            let obstacle: ObstacleInstance
            switch action {
            case .jump:
                obstacle = ObstacleNodeBuilder.makeLowObstacle(originX: clampedX, roofY: topY, useAltSheet: pattern == .hutongHops)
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

    /// The runner can climb the reward platform without jumping. Each riser stays
    /// within the controller's 6pt auto-step, with a full tile between faces.
    static func rewardSteps(on roof: CGRect) -> [CGRect] {
        let tile = GameConfig.tileSize
        let x = roof.midX - endlessStepWidth * 0.5
        return (1...4).map { i in
            CGRect(x: x - CGFloat(4 - i) * tile, y: roof.maxY,
                   width: i == 4 ? endlessStepWidth : tile,
                   height: floor(CGFloat(i) * endlessStepHeight / 4))
        }
    }

    // MARK: - Records

    /// Token describing the route actually built, used for cooldown and tests.
    static func endlessBuiltToken(chunk: SequenceChunk, previous: SequenceChunk?) -> String {
        if chunk.isTrafficOverpass { return "jam:J" }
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

    func recordEndlessChunk(_ chunk: SequenceChunk, previous: SequenceChunk?) {
        let isTraffic = chunk.isTrafficOverpass
        if isTraffic {
            endlessDirector?.recordTraffic(at: Int((chunk.frame.minX / 10).rounded()))
        }
        let token: String
        if chunk.type == .roof || chunk.type == .hallway {
            token = Self.endlessBuiltToken(chunk: chunk, previous: previous)
        } else {
            token = "special:\(chunk.type.rawValue)"
        }
        let fellBack = endlessFallbackReason != nil
        // Count only actual low boxes on ordinary roofs. Traffic, beams and special
        // encounters cannot substitute for a voluntary slowdown.
        let lastBox = chunk.obstacles.filter { $0.kind == .low }.max { $0.rect.midX < $1.rect.midX }
        let boxMeters = chunk.type == .roof && !isTraffic && (!endlessChunkIsSpecial || longSplitRemaining > 0 || chunk.citySetPiece != nil)
            ? lastBox.map { Int($0.rect.midX / 10) } : nil
        if chunk.citySetPiece != nil {
            if let boxMeters {
                endlessDirector?.recordSetPieceBox(at: boxMeters)
            }
        } else {
            endlessDirector?.recordBuilt(token: token, fellBack: fellBack, lastBoxMeters: boxMeters)
        }
        endlessPlanRecords[chunk.index] = EndlessPlanRecord(
            chunkIndex: chunk.index,
            distanceMeters: Int((chunk.frame.minX / 10).rounded()),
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
