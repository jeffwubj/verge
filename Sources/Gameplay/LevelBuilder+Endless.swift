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

/// Why the pacing budget replaced the director's pick for one roof.
enum EndlessPacingReason: String, Equatable, Sendable {
    /// A second-lap phrase that the roof before it could not support.
    case phraseHeld
    /// Two demanding roofs in a row, so this one asks for at most one move.
    case breather
}

/// The load one built roof puts on the runner, in the terms PACING_BUDGET.md section 3 uses.
///
/// `actions` counts the forced moves on the roof. `high` marks a roof that asks for two or more
/// moves in a row, which is the design's score of three or more once the gap jump is counted.
enum EndlessRoofLoad {
    /// Longest run of high-pressure roofs the budget allows.
    static let maxHighPressureRun = 2

    static func isHigh(actions: Int) -> Bool { actions >= 2 }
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

    // MARK: - Peaked roofs

    /// Optionally attaches a stepped pitched/peaked roof to an eligible endless `.roof` chunk.
    ///
    /// Uses `PeakedRoofPlanner`'s dedicated hash stream so daily/legacy layouts and the shared
    /// endless `rng` remain completely unchanged.
    @discardableResult
    func tryAttachPeakedRoof(
        seqType: SequenceType,
        chunkFrame: CGRect,
        isTrafficChunk: Bool,
        hasSplitRoute: Bool,
        obstacles: [ObstacleInstance],
        referenceSpeed: CGFloat,
        solidRects: inout [CGRect],
        into rootNode: SKNode
    ) -> PeakedRoofPlacement? {
        guard generationMode == .endless else { return nil }
        let prevTop = chunks.last?.frame.maxY ?? chunkFrame.maxY
        let isSteepDrop = (prevTop - chunkFrame.maxY) >= 3 * GameConfig.tileSize - 1
        guard let placement = PeakedRoofPlanner.plan(
            seed: currentSeed,
            isEndless: true,
            city: modifiers.city,
            chunkIndex: curIndex,
            chunkType: seqType,
            roofFrame: chunkFrame,
            isTrafficChunk: isTrafficChunk,
            hasSplitRoute: hasSplitRoute,
            hasSetPiece: pendingSetPieceStep != nil,
            isStepUpReward: activeEndlessPlan?.pattern == .stepUpReward,
            isSteepDrop: isSteepDrop,
            obstacles: obstacles.map(\.rect),
            referenceSpeed: referenceSpeed,
            lastPlacedIndex: lastPeakedRoofIndex
        ) else {
            return nil
        }
        solidRects.append(contentsOf: placement.stepRects)
        rootNode.addChild(PeakedRoofVisualBuilder.build(placement: placement, city: modifiers.city, theme: theme))
        lastPeakedRoofIndex = curIndex
        return placement
    }

    // MARK: - Pacing budget

    /// Applies the pacing budget to one ordinary roof the director just planned.
    ///
    /// Second-lap phrases still replace the director's pick the way they always have, so roof
    /// widths, the slowdown boxes, the towers and the cast keep the layout they were tuned on.
    /// The one change comes after a run of demanding roofs: the next phrase roof keeps its shape
    /// but drops its forced moves, which is what ends a high-pressure streak. See
    /// `easeEndlessRoofIfBreather`.
    func applyEndlessPacing(
        to plan: EndlessRoutePlan,
        director: inout EndlessPatternDirector,
        meters: Int,
        speed: CGFloat
    ) -> EndlessRoutePlan {
        _ = speed
        endlessLongRunPhrase = false
        let phrase = LongRunEvolution.plan(
            from: plan, meters: meters, city: modifiers.city,
            weather: theme.weatherKind, seed: currentSeed,
            recentTokens: director.recentTokens
        )
        guard phrase.pattern != plan.pattern else { return plan }
        endlessLongRunPhrase = true
        // After a run of demanding roofs, this phrase roof is marked and its moves are cleared
        // once it is built. The mark is only honoured on a plain roof, so a district's traffic
        // landing, a staircase step or a two-beat follow-up keeps its moves and the breather
        // waits for the next plain roof. Width, height and gap stay as planned either way.
        if endlessHighPressureRun >= EndlessRoofLoad.maxHighPressureRun {
            endlessPacingReason = .breather
        }
        return phrase
    }

    /// Clears the forced moves off a phrase roof that follows a high-pressure run.
    ///
    /// The roof keeps its width, height and gap, so every later roof lands where it would have.
    /// An optional slowdown box stays when braking is overdue, so the breather never starves the
    /// slowdown spacing. Split roofs, towers, traffic and set pieces are never eased.
    func easeEndlessRoofIfBreather(
        seqType: SequenceType,
        isPlainRoof: Bool,
        originX: CGFloat,
        topY: CGFloat,
        obstacles: inout [ObstacleInstance]
    ) {
        guard endlessPacingReason == .breather, seqType == .roof, isPlainRoof else { return }
        // A staircase step is read by its drop as much as by its obstacles. Leave it alone.
        if let previous = chunks.last, previous.frame.maxY - topY >= 3 * GameConfig.tileSize - 1 { return }
        let meters = max(0, Int((originX / 10).rounded()))
        let overdue = (endlessDirector?.boxGap(at: meters) ?? 0) >= 70
        let kept = overdue ? obstacles.first(where: { $0.kind == .low }) : nil
        for obstacle in obstacles where obstacle.id != kept?.id {
            obstacle.node.removeFromParent()
        }
        obstacles = kept.map { [$0] } ?? []
    }

    /// Records the built load of one roof so the next plan can see the run it extends.
    func noteEndlessRoofLoad(_ chunk: SequenceChunk) {
        let punctuation = chunk.citySetPiece != nil || chunk.cityCast != nil || chunk.collapseState != nil
            || !(chunk.type == .roof || chunk.type == .hallway)
            || (chunk.splitRoute.map { $0.deck.maxX > $0.roof.maxX + 1 } ?? false)
        let previous = chunks.last { $0.index < chunk.index }
        let drop = previous.map { $0.frame.maxY - chunk.frame.maxY } ?? 0
        // A big drop onto the roof is one more demand, the same way the pacing score counts it.
        let actions = chunk.obstacles.count + (chunk.forcesDownhillSlide ? 1 : 0)
            + (drop >= 3 * GameConfig.tileSize - 1 ? 1 : 0)
        let stretch = chunk.citySetPiece != nil
            || (chunk.splitRoute.map { $0.deck.maxX > $0.roof.maxX + 1 } ?? false)
        if stretch {
            // A set piece or long gallery keeps its own rhythm. Its exit starts the count again.
            endlessHighPressureRun = 0
            return
        }
        // A tower or special that still carries two moves is as demanding as an ordinary roof.
        let demands = punctuation ? max(actions, 1) : actions
        if EndlessRoofLoad.isHigh(actions: demands) {
            endlessHighPressureRun += 1
        } else {
            endlessHighPressureRun = 0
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
        // A tower is still a roof the runner crosses, so a box on it counts toward slowdown spacing.
        let boxMeters = (chunk.type == .roof || chunk.collapseState?.proximityTriggered == true)
            && !isTraffic && (!endlessChunkIsSpecial || longSplitRemaining > 0 || chunk.citySetPiece != nil)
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
        if chunk.index >= 2 { noteEndlessRoofLoad(chunk) }
    }
}

/// Pixel staircase for the endless step-up reward roof. Original shapes only, no new assets.
///
/// The four collision slabs overlap, so only the exposed part of each slab is drawn: a tread with a
/// lit nosing over a riser that carries the building tone, a shaded side face, and a dark outline.
/// Every edge lands on whole points so the steps sit on the same pixel grid as the facades.
enum EndlessStepVisualBuilder {
    static func build(rect: CGRect, theme: ThemePalette) -> SKNode {
        let root = SKNode()
        root.name = "rewardStep"
        let tile = GameConfig.tileSize
        let stepHeight = LevelBuilder.endlessStepHeight
        // The tallest slab is the full platform; the three before it are one tile wide each.
        let isPlatform = rect.width > tile + 0.5
        let index = max(1, min(4, Int((rect.height * 4 / stepHeight).rounded())))
        let previousHeight: CGFloat = index == 1 ? 0 : floor(CGFloat(index - 1) * stepHeight / 4)

        let tone = theme.buildingTint.blended(with: UIColor(white: 0.30, alpha: 1), fraction: 0.6)
        let riser = tone.blended(with: .black, fraction: 0.18)
        let riserShade = tone.blended(with: .black, fraction: 0.42)
        let tread = tone.blended(with: .white, fraction: 0.30)
        let nosing = tone.blended(with: .white, fraction: 0.62)
        let outline = UIColor(white: 0.07, alpha: 1)

        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor, z: CGFloat) {
            guard w > 0, h > 0 else { return }
            let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
            node.anchorPoint = .zero
            node.position = CGPoint(x: x.rounded(), y: y.rounded())
            node.zPosition = z
            root.addChild(node)
        }

        let x = rect.minX.rounded()
        let base = rect.minY.rounded()
        let top = rect.maxY.rounded()
        let exposedBottom = base + previousHeight
        let exposedHeight = top - exposedBottom

        // Riser face above the previous tread, with a shaded right cheek and a dark seam at its foot.
        block(x, exposedBottom, rect.width, exposedHeight, riser, z: 2)
        block(x + rect.width - 2, exposedBottom, 2, exposedHeight, riserShade, z: 2.05)
        block(x, exposedBottom, rect.width, 1, riserShade, z: 2.05)
        // Tread: dark lip on the collision line, lit nosing under it, tread surface below that.
        block(x, top - 1, rect.width, 1, outline, z: 2.2)
        block(x, top - 2, rect.width, 1, nosing, z: 2.1)
        block(x, top - 4, rect.width, 2, tread, z: 2.1)
        // Leading edge of the step catches the light; the outline closes the silhouette.
        block(x, exposedBottom, 1, max(0, exposedHeight - 1), nosing.withAlphaComponent(0.7), z: 2.1)
        block(x - 1, exposedBottom, 1, exposedHeight, outline, z: 2.15)

        if isPlatform {
            // Platform deck: plank seams every tile and a short skirt shadow onto the roof.
            var seam = x + tile
            while seam < rect.maxX - 2 {
                block(seam, exposedBottom + 1, 1, exposedHeight - 4, riserShade, z: 2.06)
                seam += tile
            }
            block(x, base - 2, rect.width, 2, UIColor(white: 0, alpha: 0.28), z: 1.9)
            // Right end of the platform is a clean drop back to the roof.
            block(rect.maxX.rounded(), base, 1, rect.height, outline, z: 2.15)
        }
        return root
    }
}

private extension UIColor {
    /// Linear blend toward `other`, keeping this colour's alpha.
    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, fraction))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1)
    }
}
