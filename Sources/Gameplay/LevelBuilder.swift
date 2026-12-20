import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Procedural Canabalt level generator with all 7 classic building types plus
/// modded overhead slide obstacles, glowing takeoff edge markers, and reachability-safe gaps.
///
/// All coordinates are in SpriteKit **Y-up** world space (logical height = `GameConfig.worldHeight`,
/// rooftop tops live around `y = 32...240`, buildings extend downward past `GameConfig.abyssY`).
@MainActor
public final class LevelBuilder {
    // MARK: - Events

    public enum LevelEvent: Equatable {
        case windowShattered(at: CGPoint)
        case buildingCollapsed(at: CGPoint)
        case bombLaunched
        case bombExploded(at: CGPoint)
        case bombKilledPlayer
        case giantLegStomp(at: CGPoint)
        case dovesFlushed
        case enteredCrane(Bool)
        case edgePassed
    }

    // MARK: - Public State

    public private(set) var chunks: [SequenceChunk] = []
    public private(set) var theme: ThemePalette
    public private(set) var currentSeed: UInt64

    private var solidRectsCache: [CGRect] = []

    /// Flat list of all solid collision rects (building roofs/floors + hallway ceilings).
    /// Reuses a single backing buffer to avoid per-frame array allocations.
    public var allSolidRects: [CGRect] {
        solidRectsCache.removeAll(keepingCapacity: true)
        for chunk in chunks {
            solidRectsCache.append(contentsOf: chunk.solidRects)
        }
        return solidRectsCache
    }

    /// Initial **body-center** position for the runner standing flush on the launch hallway floor.
    public var startingPlayerPosition: CGPoint {
        guard let first = chunks.first else {
            return CGPoint(x: 40, y: 240 + GameConfig.playerHeight / 2)
        }
        return CGPoint(x: 40, y: first.frame.maxY + GameConfig.playerHeight / 2)
    }

    // MARK: - Private State

    private unowned let worldLayer: SKNode
    private unowned let foregroundLayer: SKNode

    private var rng: SeededRNG
    private var curIndex: Int = 0
    private var nextIndex: Int = 0
    private var nextTypeIndex: Int = 0
    private var lastPassedType: SequenceType = .hallway
    private var currentType: SequenceType = .hallway
    private var playerWasOnCrane: Bool = false

    private let setPiecePool: [SequenceType] = [.hallway, .collapse, .bomb, .crane, .billboard, .leg]
    private var gibFramesCache: [SKTexture]?

    // Minimum Y coordinate buildings extend downward to so tall displays never see cutoffs.
    private static let buildingFloorBottomY: CGFloat = -280
    private static let recycleBehindMargin: CGFloat = 240
    private static let spawnAheadMargin: CGFloat = 460
    private static let initialFillRightX: CGFloat = 1560

    // MARK: - Init

    public init(worldLayer: SKNode, foregroundLayer: SKNode, theme: ThemePalette) {
        self.worldLayer = worldLayer
        self.foregroundLayer = foregroundLayer
        self.theme = theme
        let initialSeed = RunMode.endless.makeSeed()
        self.currentSeed = initialSeed
        self.rng = SeededRNG(seed: initialSeed)
    }

    // MARK: - Lifecycle

    /// Clears existing chunks and builds a fresh launch hallway, drop building, and lookahead buffer.
    public func reset(theme: ThemePalette) {
        reset(theme: theme, seed: RunMode.endless.makeSeed())
    }

    /// Clears existing chunks and deterministically rebuilds the level from `seed`.
    public func reset(theme: ThemePalette, seed: UInt64) {
        self.theme = theme
        self.currentSeed = seed
        self.rng = SeededRNG(seed: seed)
        for chunk in chunks {
            removeChunkNodes(chunk)
        }
        chunks.removeAll()

        curIndex = 0
        nextIndex = rng.int(in: 2...4)
        nextTypeIndex = rng.int(in: 0..<setPiecePool.count)
        lastPassedType = .hallway
        currentType = .hallway
        playerWasOnCrane = false

        // Launch hallway (curIndex == 0)
        spawnNextChunk(referenceVelocityX: GameConfig.initialVelocityX)
        // Iconic drop building (curIndex == 1)
        spawnNextChunk(referenceVelocityX: max(GameConfig.initialVelocityX, 240))

        // Fill well past wide modern landscape viewport right edge.
        while (chunks.last?.frame.maxX ?? 0) < Self.initialFillRightX {
            spawnNextChunk(referenceVelocityX: 280)
        }
    }

    /// Dynamically re-tints all active buildings, takeoff edge markers, and overhead hazard beams.
    public func applyTheme(_ theme: ThemePalette) {
        self.theme = theme
        for chunk in chunks {
            for sprite in chunk.tintableSprites {
                sprite.color = theme.buildingTint
                sprite.colorBlendFactor = theme.tintStrength
            }
            for marker in chunk.edgeMarkerNodes {
                if marker.lineWidth > 0 {
                    marker.strokeColor = theme.accent
                } else {
                    marker.fillColor = theme.accent
                }
            }
            chunk.edgeGlowNode?.fillColor = theme.accent.withAlphaComponent(0.34)
            for obstacle in chunk.obstacles {
                ObstacleNodeBuilder.applyTheme(to: obstacle, theme: theme)
            }
        }
    }

    // MARK: - Per-Frame Update

    /// Advances set-pieces, window shatters, doves, collapses, chunk recycling, and lookahead spawning.
    ///
    /// - Parameter playerPosition: Player **body center** in SpriteKit world coordinates.
    public func update(
        dt: TimeInterval,
        playerPosition: CGPoint,
        playerVelocityX: CGFloat,
        isPlayerDashing: Bool,
        cameraLeftX: CGFloat,
        cameraRightX: CGFloat
    ) -> [LevelEvent] {
        var events: [LevelEvent] = []
        let clampedDT = min(max(dt, 0), 0.05)

        let pw = GameConfig.playerWidth
        let ph = GameConfig.playerHeight
        let playerRect = CGRect(
            x: playerPosition.x - pw / 2,
            y: playerPosition.y - ph / 2,
            width: pw,
            height: ph
        )

        var anyDoveFlushed = false

        for chunk in chunks {
            // Track progression for contextual epitaphs.
            if !chunk.passed && playerPosition.x > chunk.frame.minX {
                chunk.passed = true
                lastPassedType = currentType
                currentType = chunk.type
            }

            // Takeoff edge cleared event + marker pulse.
            if !chunk.takeoffEdge.rewarded && playerPosition.x > chunk.takeoffEdge.x {
                chunk.takeoffEdge.rewarded = true
                events.append(.edgePassed)
                for marker in chunk.edgeMarkerNodes {
                    let flash = SKAction.sequence([
                        SKAction.scaleY(to: 2.0, duration: 0.08),
                        SKAction.fadeAlpha(to: 0.35, duration: 0.25)
                    ])
                    marker.run(flash)
                }
            }

            // Window shatters.
            for i in chunk.windows.indices where !chunk.windows[i].shattered {
                if playerRect.intersects(chunk.windows[i].rect) {
                    chunk.windows[i].shattered = true
                    let winNode = chunk.windows[i].node
                    let winPos = CGPoint(x: winNode.position.x, y: winNode.position.y)
                    let winHeight = chunk.windows[i].rect.height
                    winNode.isHidden = true
                    ShardBurstEmitter.emitGlassShards(
                        at: winPos,
                        height: winHeight,
                        playerVelocityX: max(playerVelocityX, isPlayerDashing ? 420 : 180),
                        into: foregroundLayer,
                        count: isPlayerDashing ? 28 : 20
                    )
                    events.append(.windowShattered(at: winPos))
                }
            }

            // Doves flutter when player approaches roof.
            for dove in chunk.doves {
                if dove.update(dt: clampedDT, playerX: playerPosition.x, playerVelocityX: playerVelocityX) {
                    anyDoveFlushed = true
                }
            }

            // Collapsing building state machine.
            if var collapse = chunk.collapseState, !collapse.finished {
                if !collapse.triggered && (playerPosition.x + pw * 0.5) >= chunk.frame.minX {
                    collapse.triggered = true
                    events.append(.buildingCollapsed(at: CGPoint(x: chunk.frame.midX, y: chunk.frame.maxY)))
                    ShardBurstEmitter.emitGibs(
                        in: CGRect(x: chunk.frame.minX, y: chunk.frame.maxY - 24, width: chunk.frame.width, height: 28),
                        into: foregroundLayer,
                        count: 22,
                        speedXRange: -140...140,
                        speedYRange: 20...140,
                        gravity: -460
                    )
                }
                if collapse.triggered {
                    let fdt = CGFloat(clampedDT)
                    collapse.fallVelocityY = max(collapse.maxFallSpeed, collapse.fallVelocityY + collapse.accelerationY * fdt)
                    collapse.offsetY += collapse.fallVelocityY * fdt
                    chunk.applyCollapseOffset(collapse.offsetY)

                    collapse.debrisTimer += clampedDT
                    if collapse.debrisTimer >= 0.22 {
                        collapse.debrisTimer = 0
                        ShardBurstEmitter.emitGibs(
                            in: CGRect(x: chunk.frame.minX, y: chunk.frame.maxY - 12, width: chunk.frame.width, height: 18),
                            into: foregroundLayer,
                            count: 4,
                            speedXRange: -90...90,
                            speedYRange: 10...80,
                            gravity: -420
                        )
                    }

                    if chunk.frame.maxY < GameConfig.abyssY - 220 {
                        collapse.finished = true
                    }
                }
                chunk.collapseState = collapse
            }

            // Orbital bomb set-piece.
            if var bomb = chunk.bombState {
                switch bomb.phase {
                case .waiting:
                    if playerPosition.x > bomb.centerX - 480 {
                        bomb.phase = .falling
                        bomb.bombNode.isHidden = false
                        events.append(.bombLaunched)
                    }
                case .falling:
                    let fdt = CGFloat(clampedDT)
                    bomb.bombNode.position.y += bomb.velocityY * fdt
                    if bomb.bombNode.position.y <= bomb.targetCenterY {
                        bomb.bombNode.position.y = bomb.targetCenterY
                        bomb.velocityY = 0
                        bomb.phase = .embedded
                        bomb.angularVelocity = rng.cgFloat(in: -1.1...1.1)
                        bomb.angularDrag = abs(bomb.angularVelocity)

                        let frames = AssetManifest.shared.bombFrames
                        if frames.count >= 2 {
                            bomb.bombNode.texture = frames[1]
                        }

                        // Reveal rubble chunks around crater base.
                        for (i, rubble) in bomb.rubbleNodes.enumerated() {
                            rubble.isHidden = false
                            rubble.position = CGPoint(
                                x: bomb.centerX - 24 + CGFloat(i) * 9,
                                y: chunk.frame.maxY + rng.cgFloat(in: 2...8)
                            )
                        }

                        let impactPt = CGPoint(x: bomb.centerX, y: chunk.frame.maxY)
                        ShardBurstEmitter.emitGibs(
                            in: CGRect(x: impactPt.x - 28, y: impactPt.y, width: 56, height: 12),
                            into: foregroundLayer,
                            count: 26,
                            speedXRange: -220...220,
                            speedYRange: 80...320,
                            gravity: -760
                        )
                        events.append(.bombExploded(at: impactPt))
                    }
                case .embedded:
                    let fdt = CGFloat(clampedDT)
                    if abs(bomb.angularVelocity) > 0.01 {
                        bomb.bombNode.zRotation += bomb.angularVelocity * fdt
                        let decel = bomb.angularDrag * fdt
                        if abs(bomb.angularVelocity) <= decel {
                            bomb.angularVelocity = 0
                        } else {
                            bomb.angularVelocity -= copysign(decel, bomb.angularVelocity)
                        }
                    }
                    if playerRect.intersects(bomb.hitRect) {
                        bomb.phase = .detonated
                        bomb.bombNode.isHidden = true
                        let blastPt = CGPoint(x: bomb.centerX, y: chunk.frame.maxY + 12)
                        ShardBurstEmitter.emitGibs(
                            in: CGRect(x: blastPt.x - 60, y: blastPt.y - 16, width: 120, height: 80),
                            into: foregroundLayer,
                            count: 34,
                            speedXRange: -260...260,
                            speedYRange: -40...360,
                            gravity: -520
                        )
                        events.append(.bombKilledPlayer)
                    }
                case .detonated:
                    break
                }
                chunk.bombState = bomb
            }

            // Giant mech leg stomp set-piece.
            if var leg = chunk.legState {
                switch leg.phase {
                case .waiting:
                    if playerPosition.x > leg.anchorX - 480 {
                        leg.phase = .falling
                        leg.legBottomNode.isHidden = false
                        leg.legTopNode.isHidden = false
                    }
                case .falling:
                    let fdt = CGFloat(clampedDT)
                    leg.legBottomNode.position.y += leg.velocityY * fdt
                    if leg.legBottomNode.position.y <= leg.targetBottomY {
                        leg.legBottomNode.position.y = leg.targetBottomY
                        leg.velocityY = 0
                        leg.phase = .stomped
                        for crushable in leg.crushableNodes {
                            crushable.isHidden = true
                        }
                        let stompPt = CGPoint(x: leg.anchorX, y: chunk.frame.maxY)
                        ShardBurstEmitter.emitGibs(
                            in: CGRect(x: chunk.frame.minX + 30, y: chunk.frame.maxY - 24, width: max(40, chunk.frame.width - 60), height: 48),
                            into: foregroundLayer,
                            count: 30,
                            speedXRange: -240...240,
                            speedYRange: 60...320,
                            gravity: -720
                        )
                        events.append(.giantLegStomp(at: stompPt))
                    }
                case .stomped:
                    break
                }
                // Match original Leg.m parallax drift on upper leg section.
                let dxFromPlayer = leg.anchorX - playerPosition.x
                leg.legTopNode.position = CGPoint(
                    x: leg.anchorX - dxFromPlayer / 16.0,
                    y: leg.legBottomNode.position.y + 420 + (480 - dxFromPlayer) / 10.0
                )
                chunk.legState = leg
            }
        }

        if anyDoveFlushed {
            events.append(.dovesFlushed)
        }

        // Crane enter/exit tracking.
        let onCrane = isPlayerOnCrane(playerRect: playerRect)
        if onCrane != playerWasOnCrane {
            playerWasOnCrane = onCrane
            events.append(.enteredCrane(onCrane))
            if onCrane {
                for chunk in chunks where chunk.isCrane && !chunk.craneTriggered {
                    let trigger = CGRect(x: chunk.frame.minX, y: chunk.frame.maxY - 4, width: chunk.frame.width, height: 34)
                    if playerRect.intersects(trigger) {
                        chunk.craneTriggered = true
                    }
                }
            }
        }

        // Recycle chunks strictly behind camera left edge.
        let cullX = cameraLeftX - Self.recycleBehindMargin
        while let first = chunks.first, first.frame.maxX < cullX {
            removeChunkNodes(first)
            chunks.removeFirst()
        }

        // Spawn ahead so wide landscape phones never see pop-in.
        let targetRightX = cameraRightX + Self.spawnAheadMargin
        while (chunks.last?.frame.maxX ?? 0) < targetRightX {
            spawnNextChunk(referenceVelocityX: max(GameConfig.initialVelocityX, playerVelocityX))
        }

        return events
    }

    // MARK: - Queries & Obstacle Feedback

    /// Returns `true` if the runner's feet are within the glowing takeoff lip at the right edge of any roof.
    public func isPlayerNearTakeoffEdge(playerX: CGFloat, playerBottomY: CGFloat) -> Bool {
        for chunk in chunks {
            let edgeX = chunk.takeoffEdge.x
            let edgeY = chunk.takeoffEdge.y
            let withinX = playerX >= edgeX - GameConfig.perfectEdgeWindow && playerX <= edgeX + 6
            let withinY = abs(playerBottomY - edgeY) <= 10
            if withinX && withinY {
                return true
            }
        }
        return false
    }

    /// Returns `true` if `playerRect` overlaps the walkable deck of any crane chunk.
    public func isPlayerOnCrane(playerRect: CGRect) -> Bool {
        for chunk in chunks where chunk.isCrane {
            let zone = CGRect(
                x: chunk.frame.minX,
                y: chunk.frame.maxY - 4,
                width: chunk.frame.width,
                height: 32
            )
            if playerRect.intersects(zone) {
                return true
            }
        }
        return false
    }

    /// Triggers the visual knock-away / smash animation for an obstacle when clipped or dashed through.
    public func triggerObstacle(id: UUID, playerVelocityX: CGFloat, smashed: Bool) {
        for chunk in chunks {
            guard let idx = chunk.obstacles.firstIndex(where: { $0.id == id }),
                  !chunk.obstacles[idx].triggered else { continue }
            chunk.obstacles[idx].triggered = true
            let obs = chunk.obstacles[idx]
            let worldPos = CGPoint(x: obs.rect.midX, y: obs.rect.midY)

            if obs.kind == .low {
                let node = obs.node
                let startWorldPos = node.parent?.convert(node.position, to: foregroundLayer) ?? node.position
                node.removeFromParent()
                node.position = startWorldPos
                node.zPosition = 20
                foregroundLayer.addChild(node)
                chunk.detachedNodes.append(node)

                let vx = max(140, playerVelocityX) + rng.cgFloat(in: -50...90)
                let vy: CGFloat = smashed ? 210 : 140
                let spin = rng.cgFloat(in: -12...12)
                let duration: TimeInterval = 0.85
                let motion = SKAction.customAction(withDuration: duration) { target, elapsed in
                    let t = CGFloat(elapsed)
                    target.position = CGPoint(
                        x: startWorldPos.x + vx * t,
                        y: startWorldPos.y + vy * t - 260 * t * t
                    )
                    target.zRotation = spin * t
                    if elapsed > 0.55 {
                        target.alpha = max(0, 1.0 - (elapsed - 0.55) / 0.30)
                    }
                }
                node.run(SKAction.sequence([motion, SKAction.removeFromParent()]))
            } else {
                // Overhead beam struck or smashed through while dashing.
                if smashed {
                    obs.node.run(SKAction.sequence([
                        SKAction.group([
                            SKAction.scale(to: 1.08, duration: 0.08),
                            SKAction.fadeAlpha(to: 0.28, duration: 0.14)
                        ]),
                        SKAction.removeFromParent()
                    ]))
                } else {
                    obs.node.run(SKAction.sequence([
                        SKAction.moveBy(x: 6, y: 2, duration: 0.05),
                        SKAction.moveBy(x: -6, y: -2, duration: 0.09)
                    ]))
                }
            }

            ShardBurstEmitter.emitSparks(
                at: worldPos,
                color: theme.accent,
                playerVelocityX: playerVelocityX,
                into: foregroundLayer,
                count: smashed ? 14 : 8
            )
            return
        }
    }

    /// Marks an obstacle as rewarded (e.g. clean slide under an overhead beam).
    public func markObstacleCleared(id: UUID) {
        for chunk in chunks {
            if let idx = chunk.obstacles.firstIndex(where: { $0.id == id }) {
                chunk.obstacles[idx].clearedRewarded = true
                return
            }
        }
    }

    /// Returns a crisp bilingual office-escape epitaph using `reasonKey`
    /// (`"wall"`, `"fall"`, or `"bomb"`).
    public func epitaph(
        for reasonKey: String,
        distanceMeters: Int,
        nearX: CGFloat
    ) -> (title: String, subtitle: String) {
        let nearest = chunks.min(by: { abs($0.frame.midX - nearX) < abs($1.frame.midX - nearX) })
        let seqType = nearest?.type ?? currentType
        let key = reasonKey.lowercased()

        let title: String
        let flavor: String

        if key == "bomb" {
            title = L10n.pick(zh: "老板笔记本命中", en: "Hit by the Boss's Laptop")
            flavor = L10n.pick(zh: "这台电脑算工伤吗？", en: "Does this count as workers' comp?")
        } else if key == "wall" {
            switch seqType {
            case .hallway:
                title = L10n.pick(zh: "一头撞回会议室", en: "Back into the Meeting Room")
                flavor = L10n.pick(zh: "差一点就冲出玻璃幕墙", en: "So close to breaking out of the glass wall")
            case .collapse:
                title = L10n.pick(zh: "撞上塌陷楼层", en: "Hit a Collapsing Floor")
                flavor = L10n.pick(zh: "公司还没倒，楼先塌了", en: "The building collapsed before the company did")
            case .bomb:
                title = L10n.pick(zh: "被笔记本震飞撞墙", en: "Blasted into the Wall")
                flavor = L10n.pick(zh: "DDL 冲击波太猛了", en: "The deadline shockwave hit hard")
            case .crane:
                title = L10n.pick(zh: "撞上高空维修架", en: "Hit the Maintenance Rig")
                flavor = L10n.pick(zh: "连外墙都在催你加班", en: "Even the facade wants overtime")
            case .billboard:
                title = L10n.pick(zh: "撞上 KPI 看板", en: "Slammed into the KPI Board")
                flavor = L10n.pick(zh: "季度指标拦住了去路", en: "Quarterly targets blocked your exit")
            case .leg:
                title = L10n.pick(zh: "被巨型驳回章拍扁", en: "Flattened by the REJECT Stamp")
                flavor = L10n.pick(zh: "审批未通过，回去重改", en: "Denied. Back to revisions.")
            case .roof:
                title = L10n.pick(zh: "狠狠撞上写字楼外墙", en: "Hit the Office Wall")
                flavor = L10n.pick(zh: "起跳时机慢了半拍", en: "Missed the jump by half a beat")
            }
        } else {
            // "fall" or default
            switch lastPassedType {
            case .crane:
                title = L10n.pick(zh: "擦窗架失足", en: "Slipped off the Window Rig")
                flavor = L10n.pick(zh: "安全带条款比绳索更长", en: "The harness disclaimer was longer than the rope")
            case .billboard:
                title = L10n.pick(zh: "KPI 看板坠落", en: "Fell off the KPI Board")
                flavor = L10n.pick(zh: "指标没完成，人先掉下去了", en: "Missed the target, then the ledge")
            case .collapse:
                title = L10n.pick(zh: "掉进楼间风口", en: "Dropped into the Gap")
                flavor = L10n.pick(zh: "楼板比绩效先崩了", en: "The floor failed before Q4 did")
            case .hallway:
                title = L10n.pick(zh: "破窗失足", en: "Missed the Landing")
                flavor = L10n.pick(zh: "玻璃碎了，落点还在开会", en: "The glass broke. The landing stayed in a meeting.")
            case .leg:
                title = L10n.pick(zh: "驳回章震落", en: "Knocked Down by the REJECT Stamp")
                flavor = L10n.pick(zh: "盖章力度超出岗位说明书", en: "Stamp force exceeded the job description")
            default:
                title = L10n.pick(zh: "掉进楼间风口", en: "Dropped into the Gap")
                flavor = L10n.pick(zh: "工位还在，人先下班了", en: "Your desk is still there. You already clocked out.")
            }
        }

        return (title, "\(flavor) · \(distanceMeters)m")
    }

    // MARK: - Chunk Generation

    private func spawnNextChunk(referenceVelocityX: CGFloat) {
        let tile = GameConfig.tileSize
        let wallType = rng.int(in: 0..<4)
        let windowType = rng.int(in: 0..<4)
        let prev = chunks.last

        var seqType: SequenceType = .roof
        if curIndex == nextIndex {
            seqType = setPiecePool[nextTypeIndex]
            nextIndex += rng.int(in: 3...6)
            nextTypeIndex = rng.int(in: 0..<setPiecePool.count)
        }

        var originX: CGFloat = -4 * tile
        var topY: CGFloat = 240
        var width: CGFloat = 60 * tile
        var hallHeight: CGFloat = 0

        let vx = max(GameConfig.initialVelocityX, min(referenceVelocityX, GameConfig.maxVelocityX))

        if curIndex == 0 {
            // Flat launch office corridor: push open the door, sprint level, jump over office clutter!
            seqType = .hallway
            originX = -4 * tile
            topY = 180
            width = 56 * tile
            hallHeight = 4 * tile
        } else if curIndex == 1, let prev {
            // Flat continuation rooftop right outside the office doorway (no sudden cliff drop).
            seqType = .roof
            originX = prev.frame.maxX + 5 * tile
            topY = 180
            width = 48 * tile
        } else if let prev {
            if seqType == .hallway {
                if vx > 640 {
                    hallHeight = 7 * tile
                } else if vx > 480 {
                    hallHeight = 6 * tile
                } else if vx > 320 {
                    hallHeight = 5 * tile
                } else {
                    hallHeight = 4 * tile
                }
            }

            // Pick a target vertical delta first so the horizontal gap is guaranteed reachable!
            let maxSafeRiseTiles: CGFloat = (seqType == .hallway) ? 2.5 : 4.0
            let maxCeilingTopY: CGFloat = 228 - hallHeight
            let minFloorTopY: CGFloat = 38

            var desiredTopY = prev.frame.maxY + CGFloat(rng.int(in: -8...Int(maxSafeRiseTiles))) * tile
            // Avoid completely flat monotonous roofs back-to-back.
            if abs(desiredTopY - prev.frame.maxY) < 4 {
                desiredTopY += tile
            }
            topY = min(max(desiredTopY, minFloorTopY), max(minFloorTopY, maxCeilingTopY))

            // Reachability-safe ballistic gap calculation (Y-up: rise = topY - prev.maxY).
            let rise = topY - prev.frame.maxY
            let gap = computeSafeGap(velocityX: vx, rise: rise, isHallway: seqType == .hallway)

            originX = prev.frame.maxX + gap

            // Size width generously for modern wide landscape screens.
            let minWidthTiles: CGFloat = vx < 760 ? 18 : 12
            let maxWidthTiles: CGFloat = max(minWidthTiles + 12, vx < 480 ? 38 : 48)
            width = floor(rng.cgFloat(in: minWidthTiles...maxWidthTiles)) * tile

            // Safety constraints mirroring original Sequence.m.
            let approxHeight = max(80, topY - Self.buildingFloorBottomY)
            if (seqType == .collapse && width / approxHeight > vx * 0.015) ||
                (seqType == .bomb && width < max(360, vx * 1.4)) ||
                (seqType == .crane && (topY < 48 || width < tile * 24)) ||
                (seqType == .leg && width > tile * 28) {
                seqType = .roof
                nextIndex = curIndex + 1
            }
        }

        // Snap crane & billboard widths to 32pt tile grid.
        var billboardPanelHeight: CGFloat = 0
        if seqType == .crane || seqType == .billboard {
            width = ceil(width / (tile * 2)) * tile * 2
            if seqType == .billboard {
                billboardPanelHeight = CGFloat(rng.int(in: 3...6)) * tile * 2
                if width > billboardPanelHeight * 2 {
                    let diff = width - billboardPanelHeight * 2
                    originX += min(diff, 4 * tile)
                    width = billboardPanelHeight * 2
                }
                width = max(tile * 10, width)
            }
        }

        let bottomY = min(Self.buildingFloorBottomY, topY - 360)
        let fullHeight = max(tile * 4, topY - bottomY)
        let chunkFrame = CGRect(x: originX, y: bottomY, width: width, height: fullHeight)

        let rootNode = SKNode()
        rootNode.position = .zero
        worldLayer.addChild(rootNode)

        var solidRects: [CGRect] = []
        var tintableSprites: [SKSpriteNode] = []
        var windows: [WindowPane] = []
        var obstacles: [ObstacleInstance] = []
        var doves: [DoveActor] = []
        var collapseState: CollapseState?
        var bombState: BombState?
        var legState: LegState?
        var hallwayCeilingY: CGFloat?
        var crushableNodes: [SKNode] = []

        // Solid collision rects matching Sequence.m.
        switch seqType {
        case .leg:
            let legWidth: CGFloat = 120
            let legX = originX + (width - legWidth) / 2
            solidRects.append(CGRect(x: legX, y: bottomY, width: legWidth + 20, height: fullHeight))
        case .crane, .billboard:
            solidRects.append(CGRect(x: originX, y: topY - tile * 2, width: width + 10, height: tile * 2))
        default:
            solidRects.append(CGRect(x: originX, y: bottomY, width: width + 10, height: fullHeight))
        }

        // Visual facade generation.
        switch seqType {
        case .crane:
            let res = CraneVisualBuilder.buildCrane(frame: chunkFrame, theme: theme)
            rootNode.addChild(res.node)
            tintableSprites.append(contentsOf: res.tintableSprites)

        case .billboard:
            let res = BillboardVisualBuilder.buildBillboard(frame: chunkFrame, panelHeight: billboardPanelHeight, theme: theme)
            rootNode.addChild(res.node)
            tintableSprites.append(contentsOf: res.tintableSprites)

        case .hallway:
            let facadeRes = BuildingVisualBuilder.buildFacade(
                frame: chunkFrame,
                buildingType: .hallway,
                wallType: wallType,
                windowType: windowType,
                theme: theme,
                includeDecorations: false
            )
            rootNode.addChild(facadeRes.node)
            tintableSprites.append(contentsOf: facadeRes.tintableSprites)

            let hallRes = HallVisualBuilder.buildHallway(
                floorFrame: chunkFrame,
                hallHeight: hallHeight,
                wallType: wallType,
                windowType: windowType,
                theme: theme,
                isLaunchOffice: curIndex == 0
            )
            rootNode.addChild(hallRes.node)
            tintableSprites.append(contentsOf: hallRes.tintableSprites)
            windows.append(contentsOf: hallRes.windows)
            solidRects.append(hallRes.ceilingRect)
            hallwayCeilingY = hallRes.ceilingRect.minY

        case .roof, .collapse, .bomb, .leg:
            let facadeRes = BuildingVisualBuilder.buildFacade(
                frame: chunkFrame,
                buildingType: seqType,
                wallType: wallType,
                windowType: windowType,
                theme: theme,
                includeDecorations: true
            )
            rootNode.addChild(facadeRes.node)
            tintableSprites.append(contentsOf: facadeRes.tintableSprites)
            crushableNodes.append(contentsOf: facadeRes.decorNodes)
        }

        // Set-piece interactive actors.
        if seqType == .collapse {
            collapseState = CollapseState()
        } else if seqType == .bomb {
            bombState = makeBombState(for: chunkFrame, into: rootNode)
        } else if seqType == .leg {
            legState = makeLegState(for: chunkFrame, into: rootNode, crushableNodes: crushableNodes)
        }

        // Obstacles: classic low obstacles + modded overhead slide bars!
        if curIndex == 0 {
            // Launch office corridor: flat runway with 3 well-spaced office items to hop over.
            let spots: [(CGFloat, Bool)] = [
                (16 * tile, false),
                (29 * tile, true),
                (42 * tile, false)
            ]
            for (sx, alt) in spots {
                let obs = ObstacleNodeBuilder.makeLowObstacle(originX: sx, roofY: topY, useAltSheet: alt)
                rootNode.addChild(obs.node)
                obstacles.append(obs)
            }
        } else if curIndex == 1 {
            // First flat rooftop: 1 low office prop followed by 1 forgiving fluorescent light slide bar.
            let low = ObstacleNodeBuilder.makeLowObstacle(originX: originX + 10 * tile, roofY: topY, useAltSheet: true)
            rootNode.addChild(low.node)
            obstacles.append(low)

            let barX = originX + 26 * tile
            let overhead = ObstacleNodeBuilder.makeOverheadObstacle(
                originX: barX,
                roofY: topY,
                width: 48,
                ceilingY: nil,
                theme: theme
            )
            rootNode.addChild(overhead.node)
            obstacles.append(overhead)
        } else if seqType == .hallway {
            var usedXs: [CGFloat] = []
            // Guarantee an exciting hallway rhythm with occasional overhead slide beams.
            let slotStart = originX + max(72, width * 0.16)
            let slotEnd = originX + width - 96
            if slotEnd > slotStart {
                if hallHeight >= 48 && rng.bool(chance: 0.72) {
                    let bx = rng.cgFloat(in: slotStart...slotEnd)
                    let overhead = ObstacleNodeBuilder.makeOverheadObstacle(
                        originX: bx,
                        roofY: topY,
                        width: 46,
                        ceilingY: hallwayCeilingY,
                        theme: theme
                    )
                    rootNode.addChild(overhead.node)
                    obstacles.append(overhead)
                    usedXs.append(bx)
                }
                for _ in 0..<2 where rng.bool(chance: 0.65) {
                    let ox = rng.cgFloat(in: slotStart...slotEnd)
                    if usedXs.allSatisfy({ abs($0 - ox) > 108 }) {
                        let low = ObstacleNodeBuilder.makeLowObstacle(originX: ox, roofY: topY, useAltSheet: false)
                        rootNode.addChild(low.node)
                        obstacles.append(low)
                        usedXs.append(ox)
                    }
                }
            }
        } else if seqType == .roof {
            var usedXs: [CGFloat] = []
            let slotStart = originX + 90
            let slotEnd = originX + width - 110
            if slotEnd > slotStart {
                // Modded overhead slide beam on wide rooftops!
                if width >= 260 && rng.bool(chance: 0.55) {
                    let bx = rng.cgFloat(in: slotStart...slotEnd)
                    let overhead = ObstacleNodeBuilder.makeOverheadObstacle(
                        originX: bx,
                        roofY: topY,
                        width: 48,
                        ceilingY: nil,
                        theme: theme
                    )
                    rootNode.addChild(overhead.node)
                    obstacles.append(overhead)
                    usedXs.append(bx)
                }
                for _ in 0..<3 where rng.bool(chance: 0.25) {
                    let ox = rng.cgFloat(in: slotStart...slotEnd)
                    if usedXs.allSatisfy({ abs($0 - ox) > 104 }) {
                        let low = ObstacleNodeBuilder.makeLowObstacle(originX: ox, roofY: topY, useAltSheet: true)
                        rootNode.addChild(low.node)
                        obstacles.append(low)
                        usedXs.append(ox)
                    }
                }
            }
        }

        // Flocks of pixel doves perched along rooftops & billboard tops.
        if seqType != .hallway && rng.bool(chance: 0.42) {
            let doveY = (seqType == .billboard) ? (topY + billboardPanelHeight) : topY
            let count = max(3, min(22, Int((width / 120.0) * rng.cgFloat(in: 2.0...4.5))))
            for _ in 0..<count {
                let dx = originX + rng.cgFloat(in: 12...max(14, width - 14))
                let dove = DoveActor(position: CGPoint(x: dx, y: doveY), roofStartX: originX)
                rootNode.addChild(dove.node)
                doves.append(dove)
            }
        }

        // Glowing takeoff edge marker flush with the actual runnable right edge.
        let edgeX: CGFloat = (seqType == .leg) ? (solidRects.first?.maxX ?? chunkFrame.maxX) : chunkFrame.maxX
        let edgeMarker = TakeoffEdgeMarkerBuilder.buildMarker(edgeX: edgeX, roofY: topY, theme: theme)
        rootNode.addChild(edgeMarker.container)

        let takeoff = TakeoffEdge(x: edgeX, y: topY, rewarded: false)

        let chunk = SequenceChunk(
            type: seqType,
            index: curIndex,
            frame: chunkFrame,
            rootNode: rootNode,
            solidRects: solidRects,
            isCrane: seqType == .crane,
            obstacles: obstacles,
            windows: windows,
            takeoffEdge: takeoff,
            doves: doves,
            collapseState: collapseState,
            bombState: bombState,
            legState: legState,
            passed: false,
            craneTriggered: false,
            hallwayCeilingY: hallwayCeilingY,
            tintableSprites: tintableSprites,
            edgeMarkerNodes: edgeMarker.markers,
            edgeGlowNode: edgeMarker.glow
        )

        chunks.append(chunk)
        curIndex += 1
    }

    // MARK: - Reachability-Safe Gap Math

    /// Computes a thrilling yet always single-jump-solvable horizontal gap in world points.
    ///
    /// Solves ballistic flight time `rise = vEff * t - 0.5 * g * t^2` using a conservative
    /// effective jump speed (below max hold + double jump) and applies a safety margin so
    /// stumbling players can still recover cleanly.
    private func computeSafeGap(velocityX: CGFloat, rise: CGFloat, isHallway: Bool) -> CGFloat {
        let g = GameConfig.gravity
        let vEff: CGFloat = GameConfig.maxJumpSpeed * 1.12 // modest hold bonus; double jump adds clutch safety
        let discriminant = max(0, vEff * vEff - 2 * g * rise)
        let airTime = (vEff + sqrt(discriminant)) / g

        // Keep horizontal gaps strictly below theoretical single-jump reach.
        let maxSafe = max(68, velocityX * airTime * (isHallway ? 0.58 : 0.66))
        let minGap = max(64, min(maxSafe * 0.45, maxSafe - 24))
        let rawGap = rng.cgFloat(in: minGap...max(minGap, maxSafe))

        // Snap cleanly to tile grid.
        return floor(rawGap / GameConfig.tileSize) * GameConfig.tileSize
    }

    // MARK: - Set-Piece Builders

    private func makeBombState(for frame: CGRect, into root: SKNode) -> BombState {
        let centerX = frame.midX
        let targetCenterY = frame.maxY + 12

        let frames = AssetManifest.shared.bombFrames
        let tex = frames.first ?? AssetManifest.shared.texture(named: "bomb")
        tex.filteringMode = .nearest

        let bombNode = SKSpriteNode(texture: tex, size: CGSize(width: 40, height: 40))
        bombNode.position = CGPoint(x: centerX, y: frame.maxY + 420)
        bombNode.zPosition = 11
        bombNode.isHidden = true
        root.addChild(bombNode)

        let gibs = cachedGibFrames()
        var rubbleNodes: [SKSpriteNode] = []
        for _ in 0..<6 {
            let rubble: SKSpriteNode
            if let rTex = rng.element(from: gibs) {
                rubble = SKSpriteNode(texture: rTex, size: CGSize(width: 14, height: 14))
            } else {
                rubble = SKSpriteNode(color: .darkGray, size: CGSize(width: 12, height: 10))
            }
            rubble.zPosition = 12
            rubble.isHidden = true
            root.addChild(rubble)
            rubbleNodes.append(rubble)
        }

        // Slightly forgiving hitbox centered on the embedded warhead.
        let hitRect = CGRect(x: centerX - 13, y: frame.maxY, width: 26, height: 34)

        return BombState(
            phase: .waiting,
            bombNode: bombNode,
            targetCenterY: targetCenterY,
            centerX: centerX,
            velocityY: -1200,
            angularVelocity: 0,
            angularDrag: 0,
            hitRect: hitRect,
            rubbleNodes: rubbleNodes
        )
    }

    private func makeLegState(
        for frame: CGRect,
        into root: SKNode,
        crushableNodes: [SKNode]
    ) -> LegState {
        let anchorX = frame.midX
        let bottomTex = AssetManifest.shared.texture(named: "giant_leg_bottom")
        let topTex = AssetManifest.shared.texture(named: "giant_leg_top")
        bottomTex.filteringMode = .nearest
        topTex.filteringMode = .nearest

        let legBottom = SKSpriteNode(texture: bottomTex, size: CGSize(width: 128, height: 512))
        legBottom.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        legBottom.position = CGPoint(x: anchorX, y: frame.maxY + 460)
        legBottom.zPosition = 5
        legBottom.isHidden = true
        root.addChild(legBottom)

        let legTop = SKSpriteNode(texture: topTex, size: CGSize(width: 128, height: 512))
        legTop.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        legTop.position = CGPoint(x: anchorX, y: legBottom.position.y + 420)
        legTop.zPosition = 4
        legTop.isHidden = true
        root.addChild(legTop)

        return LegState(
            phase: .waiting,
            legBottomNode: legBottom,
            legTopNode: legTop,
            anchorX: anchorX,
            targetBottomY: frame.maxY - 2,
            velocityY: -1600,
            crushableNodes: crushableNodes
        )
    }

    private func cachedGibFrames() -> [SKTexture] {
        if let gibFramesCache {
            return gibFramesCache
        }
        let frames = AssetManifest.shared.sliceHorizontalSheet(
            named: "demo_gibs",
            frameWidth: 20,
            frameHeight: 20
        )
        gibFramesCache = frames
        return frames
    }

    private func removeChunkNodes(_ chunk: SequenceChunk) {
        chunk.rootNode.removeAllActions()
        chunk.rootNode.removeFromParent()
        for node in chunk.detachedNodes {
            node.removeAllActions()
            node.removeFromParent()
        }
        chunk.detachedNodes.removeAll()
    }
}
