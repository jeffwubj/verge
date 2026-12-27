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
        case stampRaised
        case giantLegCrushedPlayer
        case routeWallHit
        case icedCoffeeCollected(percent: Int)
        case paidLeaveCollected(pay: Int)
        case bossTelegraph
        case bossProjectileLaunched
        case bossProjectileMissed(at: CGPoint)
        case bossProjectileHit
        case dovesFlushed
        case enteredCrane(Bool)
        case edgePassed
        case collectibleCollected(value: Int, at: CGPoint)
        /// Endless-only: the runner picked up the city's ability item.
        case abilityCollected(at: CGPoint)
        /// Endless-only: the runner slid or dashed through a cleared stamp's wet ink.
        case stampInkCollected(at: CGPoint)
        case citySetPieceEntered(CitySetPieceKind)
        case cityCastTelegraph
        case cityCastAttack
        case cityCastDodged
        case cityCastHit
    }

    // MARK: - Public State

    public private(set) var chunks: [SequenceChunk] = []
    public private(set) var theme: ThemePalette
    public private(set) var currentSeed: UInt64
    public private(set) var modifiers: RunModifiers = RunModifiers(city: .beijing, theme: .day)
    /// When false, stamps keep the original lethal-after-landing crush and never show wet ink.
    /// GameScene sets this from the run mode before each reset. Defaults off so daily timing
    /// and existing stamp tests stay unchanged unless a run explicitly opts in.
    public var stampInkEnabled = false
    /// Meters of the most recent ability item, so items stay at least one spacing apart.
    private var lastAbilityMeters: Int?

    /// Magnet ability: pull every uncollected dollar near the runner toward them.
    public func pullDollars(toward target: CGPoint, dt: TimeInterval) {
        for c in chunks.indices {
            for i in chunks[c].collectibles.indices where !chunks[c].collectibles[i].collected {
                if RoofCollectiblePlanner.pull(&chunks[c].collectibles[i], toward: target, dt: dt) {
                    let node = chunks[c].collectibles[i].node
                    RoofCollectibleVisualBuilder.showMagnetTrail(on: node, dx: target.x - node.position.x, dy: target.y - node.position.y)
                }
            }
        }
    }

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

    /// Collision rects the runner can touch this frame. Far roofs never affect the step,
    /// and scanning them was showing up as physics hitches once several chunks were alive.
    /// Roof or deck the grounded runner is standing on, captured before that support moves.
    private var riddenSupport: (minX: CGFloat, maxX: CGFloat, top: CGFloat)?
    /// How far that support moved this frame. Nil when nothing under the feet moved.
    public private(set) var supportShiftY: CGFloat?

    /// Records a support move when the runner was standing on that roof or deck.
    private func noteSupportShift(chunk: SequenceChunk, previousTop: CGFloat) {
        guard let ridden = riddenSupport else { return }
        guard abs(ridden.top - previousTop) <= 0.5 else { return }
        guard ridden.minX >= chunk.frame.minX - 1, ridden.maxX <= chunk.frame.maxX + 1 else { return }
        supportShiftY = chunk.frame.maxY - previousTop
    }

    /// How far the endless tower under or beside the runner has sunk, for a camera that holds part of its height.
    /// Nil when no tower near the runner is giving way.
    public func collapseSinkNear(playerX: CGFloat) -> CGFloat? {
        var deepest: CGFloat?
        for chunk in chunks {
            guard let collapse = chunk.collapseState, collapse.proximityTriggered, collapse.triggered else { continue }
            guard playerX >= chunk.baseFrame.minX - 40, playerX <= chunk.baseFrame.maxX + 40 else { continue }
            deepest = max(deepest ?? 0, collapse.sunkDepth)
        }
        return deepest
    }

    /// Vertical shift the grounded runner should follow so their feet stay on a moving support.
    public func supportShift(playerX: CGFloat, feetY: CGFloat) -> CGFloat? {
        guard let ridden = riddenSupport, let shift = supportShiftY, shift != 0 else { return nil }
        guard playerX >= ridden.minX - 2, playerX <= ridden.maxX + 2 else { return nil }
        guard abs(feetY - ridden.top) <= 3 else { return nil }
        return shift
    }

    public func solidRects(nearX x: CGFloat, margin: CGFloat = 280) -> [CGRect] {
        let minX = x - margin
        let maxX = x + margin
        solidRectsCache.removeAll(keepingCapacity: true)
        for chunk in chunks where chunk.frame.maxX >= minX && chunk.frame.minX <= maxX {
            for rect in chunk.solidRects where rect.maxX >= minX && rect.minX <= maxX {
                solidRectsCache.append(rect)
            }
        }
        return solidRectsCache
    }

    /// Stamp roofs whose current contact was blocked by a dash or flight. The event is
    /// reported once, but the stamp stays armed while the face is still down.
    private var blockedStampContacts: Set<Int> = []
    private var lastSplitIndex = -1
    private var upcomingSplits: [SplitRoute.Kind] = []
    private var splitRNG = SeededRNG(seed: 1)
    private var previousSplit: SplitRoute.Kind?
    var longSplitRoute: SplitRoute?
    var longSplitRemaining = 0
    var longSplitEntryTop: CGFloat = 0
    /// Stretch currently being spawned. Nil between set pieces.
    var citySetPiecePlan: CitySetPiecePlan?
    var citySetPieceStepIndex = 0
    /// Ordinary roofs still required before another set piece may start.
    var citySetPieceCooldown = 0
    var citySetPieceRNG = SeededRNG(seed: 1)
    /// Catalog pieces already built this run, so 400 to 1600 m introduces each once.
    var citySetPiecesIntroduced: [CitySetPieceKind] = []
    var lastCitySetPiece: CitySetPieceKind?
    /// Shuffle bag & short recent history so long runs cycle cleanly without ping-ponging.
    var citySetPieceBag: [CitySetPieceKind] = []
    var recentCitySetPieces: [CitySetPieceKind] = []
    /// Step chosen for the chunk under construction.
    var pendingSetPieceStep: CitySetPieceStep?
    /// World X of the last iconic character. Nil until the lead appears.
    var lastCityCastX: CGFloat?
    var lastCityCast: CityCastCharacter?
    /// Pieces already announced, so the enter cue plays once per stretch.
    var announcedSetPieceIndex: Int?
    /// Endless collapse spacing. Distance of the last tower that gives way, London escapes included.
    var lastCollapseMeters: Int?
    /// Style and sink of the previous tower, so the next one does not repeat it.
    var lastCollapseState: CollapseState?
    /// Chunk index of the last tower, to keep an ordinary roof between two towers.
    var lastCollapseChunkIndex = -10
    /// Chunk index of the last endless peaked roof, to prevent back-to-back peaks.
    var lastPeakedRoofIndex = -10
    /// Distance by which the next tower is planned. Redrawn after every tower.
    var nextCollapseDueMeters = TowerCollapseRules.firstDueMeters
    /// Stream for collapse spacing and draws. Separate from the layout generator.
    var collapseRNG = SeededRNG(seed: 1)

    func splitRoute(nearX x: CGFloat) -> SplitRoute? {
        for chunk in chunks {
            if let route = chunk.splitRoute, route.deck.width > 1_000,
               LongSplitRoute.reservedRange(route: route).contains(x) { return route }
        }
        for chunk in chunks where chunk.frame.minX <= x && x <= chunk.frame.maxX {
            if let route = chunk.splitRoute, route.isOpen { return route }
        }
        return nil
    }

    /// Only nearby geometry matters when choosing a flight reward's vertical slot.
    public func rewardBlockers(atX x: CGFloat) -> [CGRect] {
        let minX = x - 10
        let maxX = x + 10
        var blockers: [CGRect] = []
        for chunk in chunks where chunk.frame.maxX >= minX && chunk.frame.minX <= maxX {
            for rect in chunk.solidRects where rect.maxX > minX && rect.minX < maxX {
                blockers.append(rect)
            }
            if let route = chunk.splitRoute, x > route.entry.minX - 16, x < route.deck.maxX + 16 {
                blockers.append(CGRect(x: route.entry.minX - 16, y: route.roof.maxY,
                                       width: route.deck.maxX - route.entry.minX + 32, height: route.deck.maxY - route.roof.maxY + 48))
            }
            for obstacle in chunk.obstacles where obstacle.rect.maxX > minX && obstacle.rect.minX < maxX {
                blockers.append(obstacle.rect)
            }
        }
        return blockers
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

    var rng: SeededRNG
    var curIndex: Int = 0
    private var nextIndex: Int = 0
    private var nextTypeIndex: Int = 0
    private var lastPassedType: SequenceType = .hallway
    private var currentType: SequenceType = .hallway
    private var playerWasOnCrane: Bool = false
    var nextBossWorldX: CGFloat = 16_000
    private var patternDirector = PatternDirector()

    /// Legacy (daily) or endless generation. Defaults to legacy so existing callers and tests
    /// keep the Build 16 layout; `GameScene` sets endless explicitly for endless runs.
    public private(set) var generationMode: LevelGenerationMode = .legacy
    var endlessDirector: EndlessPatternDirector?
    /// The plan being realized for the chunk under construction, plus its fallback state.
    var activeEndlessPlan: EndlessRoutePlan?
    var endlessFallbackReason: RouteFallbackReason?
    var endlessChunkIsSpecial = false
    /// Chunk index → plan record, for tests and telemetry. Endless mode only.
    var endlessPlanRecords: [Int: EndlessPlanRecord] = [:]
    /// Ordinary roofs in a row whose built load reached the high-pressure line. See `EndlessRoofLoad`.
    var endlessHighPressureRun = 0
    /// Set by `applyEndlessPacing` when it chose a second-lap phrase.
    var endlessLongRunPhrase = false
    /// Why the director's pick was replaced, recorded on the chunk for tests and telemetry.
    var endlessPacingReason: EndlessPacingReason?

    private let setPiecePool: [SequenceType] = [.hallway, .collapse, .bomb, .crane, .billboard, .leg, .boss]
    private var gibFramesCache: [SKTexture]?

    // Minimum Y coordinate buildings extend downward to so tall displays never see cutoffs.
    private static let buildingFloorBottomY: CGFloat = -280
    private static let recycleBehindMargin: CGFloat = 480
    private static let spawnAheadMargin: CGFloat = 460
    /// Half-width of the REJECT stamp face that crushes anyone beneath it (sprite is 128 wide).
    private static let stampCrushHalfWidth: CGFloat = 56
    private static let stampCrushMinHeight: CGFloat = 30
    private static let initialFillRightX: CGFloat = 1560

    // MARK: - Init

    public init(worldLayer: SKNode, foregroundLayer: SKNode, theme: ThemePalette) {
        self.worldLayer = worldLayer
        self.foregroundLayer = foregroundLayer
        self.theme = theme
        let initialSeed = RunMode.endless.makeSeed()
        self.currentSeed = initialSeed
        self.rng = SeededRNG(seed: initialSeed)
        self.patternDirector = PatternDirector(seed: initialSeed)
    }

    // MARK: - Lifecycle

    /// Clears existing chunks and builds a fresh launch hallway, drop building, and lookahead buffer.
    public func reset(theme: ThemePalette) {
        reset(theme: theme, seed: RunMode.endless.makeSeed())
    }

    /// Clears existing chunks and deterministically rebuilds the level from `seed` with `modifiers`.
    public func reset(theme: ThemePalette, seed: UInt64, modifiers: RunModifiers) {
        reset(theme: theme, seed: seed, modifiers: modifiers, mode: generationMode)
    }

    /// Clears existing chunks and deterministically rebuilds the level from `seed` with `modifiers`.
    /// The generation `mode` is stored so later resets without a mode keep it; pass it explicitly
    /// whenever the run mode can change.
    public func reset(theme: ThemePalette, seed: UInt64, modifiers: RunModifiers, mode: LevelGenerationMode) {
        self.modifiers = modifiers
        self.generationMode = mode
        reset(theme: theme, seed: seed)
    }

    /// Clears existing chunks and deterministically rebuilds the level from `seed`.
    public func reset(theme: ThemePalette, seed: UInt64) {
        self.theme = theme
        self.currentSeed = seed
        self.rng = SeededRNG(seed: seed)
        self.patternDirector = PatternDirector(seed: seed)
        self.endlessDirector = generationMode == .endless ? EndlessPatternDirector(seed: seed, city: modifiers.city) : nil
        self.endlessPlanRecords.removeAll()
        self.activeEndlessPlan = nil
        self.endlessFallbackReason = nil
        self.endlessChunkIsSpecial = false
        self.endlessHighPressureRun = 0
        self.endlessLongRunPhrase = false
        self.endlessPacingReason = nil
        self.lastAbilityMeters = nil
        blockedStampContacts.removeAll()
        for chunk in chunks {
            removeChunkNodes(chunk)
        }
        chunks.removeAll()

        lastSplitIndex = -1
        upcomingSplits.removeAll()
        splitRNG = SeededRNG(seed: seed ^ 0x57A4_5EED)
        previousSplit = nil
        longSplitRoute = nil
        longSplitRemaining = 0
        citySetPiecePlan = nil
        citySetPieceStepIndex = 0
        citySetPieceCooldown = 0
        citySetPieceRNG = SeededRNG(seed: seed ^ 0x51E7_CE11)
        citySetPiecesIntroduced = []
        lastCitySetPiece = nil
        citySetPieceBag = []
        recentCitySetPieces = []
        pendingSetPieceStep = nil
        lastCityCastX = nil
        lastCityCast = nil
        announcedSetPieceIndex = nil
        lastCollapseMeters = nil
        lastCollapseState = nil
        lastCollapseChunkIndex = -10
        lastPeakedRoofIndex = -10
        nextCollapseDueMeters = TowerCollapseRules.firstDueMeters
        collapseRNG = SeededRNG(seed: seed ^ 0x7A11_C0DE)
        curIndex = 0
        nextIndex = rng.int(in: 2...4)
        nextTypeIndex = pickWeightedSetPieceIndex()
        lastPassedType = .hallway
        currentType = .hallway
        playerWasOnCrane = false
        nextBossWorldX = 16_000

        // Launch hallway (curIndex == 0)
        spawnNextChunk(referenceVelocityX: GameConfig.initialVelocityX)
        // Iconic drop building (curIndex == 1)
        spawnNextChunk(referenceVelocityX: max(GameConfig.initialVelocityX, 240))

        // Fill well past wide modern landscape viewport right edge.
        while (chunks.last?.frame.maxX ?? 0) < Self.initialFillRightX {
            spawnNextChunk(referenceVelocityX: 280)
        }
    }

    /// Clears internal sprite/gib texture caches so city art packs reload cleanly on switch.
    public func reloadCityTextures() {
        gibFramesCache = nil
    }

    /// Cools future special-piece selection after the player stumbles.
    ///
    /// Only chunks that have not been generated yet are affected; visible terrain never moves.
    /// Daily (legacy) runs ignore stumbles so every player gets the same layout.
    public func signalPlayerStumble() {
        guard generationMode == .endless else { return }
        endlessDirector?.signalStumble()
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
            chunk.edgeGlowNode?.fillColor = theme.accent.withAlphaComponent(0.46)
            for obstacle in chunk.obstacles {
                ObstacleNodeBuilder.applyTheme(to: obstacle, theme: theme)
            }
            if let boss = chunk.bossState {
                BossVisualBuilders.applyTheme(
                    theme,
                    style: modifiers.city.bossStyle,
                    bossNode: boss.bossNode,
                    projectileNode: boss.projectileNode,
                    tintable: chunk.tintableSprites
                )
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
        isPlayerSliding: Bool = false,
        cameraLeftX: CGFloat,
        cameraRightX: CGFloat,
        previousPickupRect: CGRect? = nil,
        groundedFeetY: CGFloat? = nil,
        isPlayerFlying: Bool = false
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
        riddenSupport = nil
        supportShiftY = nil
        if let feet = groundedFeetY {
            for chunk in chunks where playerPosition.x >= chunk.frame.minX - 2 && playerPosition.x <= chunk.frame.maxX + 2 {
                if abs(feet - chunk.frame.maxY) <= 3 {
                    riddenSupport = (chunk.frame.minX, chunk.frame.maxX, chunk.frame.maxY)
                    break
                }
            }
        }

        for chunk in chunks {
            // Chunks far behind or far ahead have nothing to simulate. Set pieces stay live
            // until they finish, and a boss stays live once its roof is on the approach.
            let setPieceLive = chunk.collapseState != nil || chunk.bombState != nil
                || chunk.legState != nil || chunk.bossState != nil
                || chunk.deckMotion != nil
                || (chunk.cityCast != nil && chunk.cityCast?.phase != .resolved)
            if !setPieceLive && (chunk.frame.maxX < playerPosition.x - 160 || chunk.frame.minX > playerPosition.x + 1200) {
                continue
            }
            if let route = chunk.splitRoute, route.kind != .stamp, !isPlayerFlying {
                events += route.update(rect: playerRect, previous: previousPickupRect, feet: groundedFeetY,
                                       dashing: isPlayerDashing, sliding: isPlayerSliding)
            }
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

            // Automatic roof collectible pickup; missed items are harmless.
            for i in chunk.collectibles.indices where !chunk.collectibles[i].collected {
                if chunk.collectibles[i].kind == .ability {
                    let item = chunk.collectibles[i]
                    if RoofCollectiblePlanner.collect(&chunk.collectibles[i], playerRect: playerRect, previous: previousPickupRect) != nil {
                        events.append(.abilityCollected(at: CGPoint(x: item.worldRect.midX, y: item.worldRect.midY)))
                    }
                } else if let value = RoofCollectiblePlanner.collect(&chunk.collectibles[i], playerRect: playerRect, previous: previousPickupRect) {
                    events.append(.collectibleCollected(value: value, at: CGPoint(x: chunk.collectibles[i].worldRect.midX, y: chunk.collectibles[i].worldRect.midY)))
                }
            }

            // Doves flutter when player approaches roof.
            for dove in chunk.doves {
                if dove.update(dt: clampedDT, playerX: playerPosition.x, playerVelocityX: playerVelocityX) {
                    anyDoveFlushed = true
                }
            }

            // Boat decks ride the canal. The hull and the collision move together; the water does not.
            if var motion = chunk.deckMotion, motion.amplitude > 0 {
                motion.time += CGFloat(clampedDT)
                let next = motion.sample()
                let previousTop = chunk.frame.maxY
                chunk.applyDeckOffset(next)
                motion.offsetY = next
                chunk.deckMotion = motion
                noteSupportShift(chunk: chunk, previousTop: previousTop)
            }

            // Endless towers react to the approach: standing on the roof, flying over it, or brushing
            // past either edge. Cracks open and debris falls before the big sink.
            if var collapse = chunk.collapseState, collapse.proximityTriggered, !collapse.finished {
                let feetOnRoof = groundedFeetY.map { abs($0 - chunk.frame.maxY) <= 3 } ?? false
                let overRoof = playerPosition.x >= chunk.frame.minX - 2 && playerPosition.x <= chunk.frame.maxX + 2
                let roofRect = CGRect(x: chunk.baseFrame.minX, y: chunk.baseFrame.minY,
                                      width: chunk.baseFrame.width, height: chunk.baseFrame.height)
                if !collapse.triggered,
                   TowerCollapseRules.runnerIsNear(collapse, roof: roofRect, runner: playerPosition) {
                    collapse.triggered = true
                    collapse.elapsed = 0
                    events.append(.buildingCollapsed(at: CGPoint(x: chunk.frame.midX, y: chunk.frame.maxY)))
                    ShardBurstEmitter.emitGibs(
                        in: CGRect(x: chunk.frame.minX, y: chunk.frame.maxY - 20, width: chunk.frame.width, height: 24),
                        into: foregroundLayer,
                        count: 14,
                        speedXRange: -110...110,
                        speedYRange: 20...110,
                        gravity: -460
                    )
                }
                if collapse.triggered {
                    let reduced = MotionEffectsPolicy.prefersReducedMotion
                    let onRoof = feetOnRoof && overRoof
                    let previousDepth = collapse.sunkDepth
                    TowerCollapseRules.advance(
                        &collapse,
                        dt: clampedDT,
                        runnerOnRoof: onRoof,
                        runnerPast: playerPosition.x > chunk.baseFrame.maxX + 6
                    )
                    CitySceneBuilders.openCollapseDamage(on: chunk.rootNode, opening: TowerCollapseRules.crackOpening(collapse))
                    // A roof that drops faster than the runner falls leaves them behind; they fall normally.
                    if collapse.sunkDepth != previousDepth {
                        let previousTop = chunk.frame.maxY
                        chunk.applyCollapseOffset(collapse.offsetY)
                        noteSupportShift(chunk: chunk, previousTop: previousTop)
                    }
                    // Cracks shedding grit while the roof holds, heavier once it drops.
                    collapse.debrisTimer += clampedDT
                    let shedding = collapse.sunkDepth > 0.5
                    let interval = MotionEffectsPolicy.spawnInterval(shedding ? 0.16 : 0.3)
                    if collapse.debrisTimer >= interval, collapse.sunkDepth < collapse.finalDepth - 0.5 {
                        collapse.debrisTimer = 0
                        ShardBurstEmitter.emitGibs(
                            in: CGRect(x: chunk.frame.minX, y: chunk.frame.maxY - 12, width: chunk.frame.width, height: 16),
                            into: foregroundLayer,
                            count: reduced ? 1 : (shedding ? 4 : 2),
                            speedXRange: -90...90,
                            speedYRange: shedding ? 10...80 : -20...30,
                            gravity: -420
                        )
                    }
                    if TowerCollapseRules.isSpent(collapse) || chunk.frame.maxY < GameConfig.abyssY - 220 {
                        collapse.finished = true
                    }
                }
                chunk.collapseState = collapse
            }

            // Daily collapsing building. The roof stays put until the runner's feet are on it.
            if var collapse = chunk.collapseState, !collapse.proximityTriggered, !collapse.finished {
                let feetOnRoof = groundedFeetY.map { abs($0 - chunk.frame.maxY) <= 3 } ?? false
                let overRoof = playerPosition.x >= chunk.frame.minX - 2 && playerPosition.x <= chunk.frame.maxX + 2
                if !collapse.triggered && feetOnRoof && overRoof {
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
                    collapse.contactTimer += clampedDT
                }
                if collapse.triggered && collapse.contactTimer >= collapse.contactDelay {
                    let fdt = CGFloat(clampedDT)
                    let previousTop = chunk.frame.maxY
                    collapse.fallVelocityY = max(collapse.maxFallSpeed, collapse.fallVelocityY + collapse.accelerationY * fdt)
                    collapse.offsetY += collapse.fallVelocityY * fdt
                    chunk.applyCollapseOffset(collapse.offsetY)
                    noteSupportShift(chunk: chunk, previousTop: previousTop)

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

            // The endless press always retracts before the split. Daily presses still crush.
            if var leg = chunk.legState {
                let route = leg.ink?.route
                // GameScene supplies the previous rendered viewport. Wait for the
                // lettering to clear its right edge, even on a narrow screen.
                let visible = cameraRightX >= leg.anchorX + StampInkBonus.plateWidth / 2 && cameraLeftX <= leg.anchorX
                if let route, leg.phase == .waiting {
                    let cameraY = worldLayer.scene?.camera?.position.y ?? playerPosition.y
                    route.previewStamp(playerX: playerPosition.x, speed: playerVelocityX, right: cameraRightX,
                                       cameraY: cameraY, chunks: chunks, flying: isPlayerFlying)
                }
                var descent: CGFloat = 0
                if let route, route.stampCycleStarted {
                    // After the first lift the endless stamp keeps opening and closing.
                    // Later lifts are routine, so only the first one reports a release.
                    route.advanceStampCycle(dt: clampedDT)
                    let lift = route.lift
                    leg.legBottomNode.position.y = leg.targetBottomY + StampInkBonus.pressTravel * lift * lift * (3 - 2 * lift)
                } else if let route, visible, leg.phase != .waiting, !route.isOpen {
                    descent = route.advancePress(dt: clampedDT, lead: leg.anchorX - playerPosition.x,
                                                 speed: playerVelocityX)
                }
                switch leg.phase {
                case .waiting:
                    if route != nil ? visible : playerPosition.x > leg.anchorX - 480 {
                        leg.phase = .falling
                        leg.legBottomNode.isHidden = false
                        leg.legTopNode.isHidden = false
                    }
                case .falling:
                    if route == nil {
                        leg.legBottomNode.position.y += leg.velocityY * CGFloat(clampedDT)
                    } else if visible {
                        leg.legBottomNode.position.y = leg.targetBottomY + StampInkBonus.pressTravel * (1 - descent)
                    }
                    // SpriteKit stores positions with less precision than CGFloat.
                    let landed = route == nil ? leg.legBottomNode.position.y <= leg.targetBottomY : descent >= 1
                    if landed {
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
                // Anyone caught under the stamp face is crushed; the roof edges beside it stay safe.
                // A cycling stamp crushes again whenever its face comes back down.
                // A dash or flight only blocks the contact in front of it. The scene treats that
                // event as a smash and the runner lives, so the stamp must stay armed: once the
                // dash ends, a runner still under the face is crushed, and the next close can
                // catch them again.
                if route?.stampCycleStarted == true, route?.isOpen == true {
                    leg.crushedPlayer = false
                    blockedStampContacts.remove(chunk.index)
                }
                let cyclingFaceDown = route?.stampCycleStarted == true && route?.isOpen == false
                let crushLifted = stampInkEnabled && leg.ink?.crushLifted == true && !cyclingFaceDown
                if leg.ink?.route == nil || cyclingFaceDown, !crushLifted, leg.phase != .waiting {
                    let faceBottomY = leg.legBottomNode.position.y
                    let crushZone = CGRect(
                        x: leg.anchorX - Self.stampCrushHalfWidth,
                        y: faceBottomY,
                        width: Self.stampCrushHalfWidth * 2,
                        height: max(Self.stampCrushMinHeight, chunk.baseFrame.maxY + Self.stampCrushMinHeight - faceBottomY)
                    )
                    if playerRect.intersects(crushZone) {
                        let blocked = isPlayerDashing || isPlayerFlying
                        if blocked {
                            if blockedStampContacts.insert(chunk.index).inserted {
                                events.append(.giantLegCrushedPlayer)
                            }
                        } else {
                            blockedStampContacts.remove(chunk.index)
                            if !leg.crushedPlayer {
                                leg.crushedPlayer = true
                                events.append(.giantLegCrushedPlayer)
                            }
                        }
                    } else {
                        blockedStampContacts.remove(chunk.index)
                    }
                }
                if stampInkEnabled {
                    advanceStampInk(
                        leg: &leg,
                        chunk: chunk,
                        dt: clampedDT,
                        playerRect: playerRect,
                        playerX: playerPosition.x,
                        playerVelocityX: playerVelocityX,
                        sliding: isPlayerSliding,
                        dashing: isPlayerDashing,
                        groundedFeetY: groundedFeetY,
                        events: &events
                    )
                }
                if let route, route.stampCycleStarted,
                   let warning = chunk.rootNode.childNode(withName: StampWarningVisuals.nodeName) {
                    StampWarningVisuals.update(warning, cycle: route.stampCycle)
                }
                // Match original Leg.m parallax drift on upper leg section.
                let dxFromPlayer = leg.anchorX - playerPosition.x
                leg.legTopNode.position = CGPoint(
                    x: leg.anchorX - dxFromPlayer / 16.0,
                    y: leg.legBottomNode.position.y + 420 + (480 - dxFromPlayer) / 10.0
                )
                chunk.legState = leg
            }

            if var boss = chunk.bossState {
                switch boss.phase {
                case .waiting:
                    // Wait until the figure is on the visible roof. Starting 500pt before
                    // the chunk let the throw land while the boss was still off camera.
                    // Lock once, allowing slower runners to reach the roof before impact.
                    let lead = min(max(playerVelocityX, 0), BossState.leadSpeedLimit)
                    let aimX = playerPosition.x + lead * CGFloat(BossState.windup + boss.flight)
                    if playerPosition.x > boss.bossNode.position.x - BossVisualMetrics.visibleAhead,
                       aimX >= chunk.frame.minX + 24 {
                        boss.phase = .telegraphing
                        // The bottom of the device clears a slide but clips a standing runner.
                        boss.target = CGPoint(x: aimX, y: chunk.frame.maxY + GameConfig.slideHeight + 3 + boss.hitRect.height / 2)
                        BossVisualBuilders.markTarget(boss.target, on: boss.bossNode)
                        boss.telegraphTimer = 0
                        BossVisualBuilders.showTelegraph(on: boss.bossNode, style: modifiers.city.bossStyle, theme: theme)
                        events.append(.bossTelegraph)
                    }
                case .telegraphing:
                    boss.telegraphTimer += clampedDT
                    if boss.telegraphTimer + 1e-9 >= BossState.windup {
                        boss.launch(runner: playerPosition)
                        BossVisualBuilders.playThrow(
                            bossNode: boss.bossNode,
                            projectileNode: boss.projectileNode,
                            style: modifiers.city.bossStyle,
                            theme: theme
                        )
                        boss.phase = .launched
                        events.append(.bossProjectileLaunched)
                    }
                case .launched:
                    boss.advanceProjectile(dt: clampedDT)
                    let arrived = boss.flightTimer + 1e-9 >= boss.flight
                    let hit = boss.intersectsRunner(at: playerPosition, sliding: isPlayerSliding)
                    boss.previousRunner = playerPosition
                    if hit || arrived {
                        boss.bossNode.childNode(withName: BossVisualBuilders.NodeName.target)?.removeFromParent()
                    }
                    if hit {
                        // Hold the device at the contact point. The scene decides hit, smash, or
                        // parry in `resolveBossProjectileContact`, so the outcome is applied once
                        // and a returned device is never hidden before the parry starts.
                        boss.phase = .contact
                        events.append(.bossProjectileHit)
                    } else if arrived {
                        boss.phase = .resolved
                        BossVisualBuilders.playImpact(at: boss.projectilePosition, in: foregroundLayer, style: modifiers.city.bossStyle, theme: theme, hit: false)
                        BossVisualBuilders.settleProjectile(boss.projectileNode)
                        events.append(.bossProjectileMissed(at: boss.projectilePosition))
                    }
                case .contact:
                    // Waiting for the scene to resolve this frame's contact.
                    break
                case .returned:
                    // Parried: the scene flies the device back to the boss.
                    break
                case .resolved: break
                }
                chunk.bossState = boss
            }

            if var cast = chunk.cityCast {
                advanceCityCast(
                    &cast,
                    playerRect: playerRect,
                    playerX: playerPosition.x,
                    sliding: isPlayerSliding,
                    grounded: groundedFeetY != nil,
                    dt: clampedDT,
                    events: &events
                )
                chunk.cityCast = cast
            }
        }

        if generationMode == .endless {
            for chunk in chunks where chunk.citySetPiece != nil {
                guard playerPosition.x >= chunk.frame.minX, playerPosition.x <= chunk.frame.maxX else { continue }
                if announcedSetPieceIndex != chunk.index, let kind = chunk.citySetPiece {
                    // Announce once, on the first chunk of the stretch.
                    let previous = chunks.first { $0.index == chunk.index - 1 }
                    if previous?.citySetPiece != kind {
                        announcedSetPieceIndex = chunk.index
                        events.append(.citySetPieceEntered(kind))
                    }
                }
                break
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
            // The long gallery visuals belong to their entry chunk. Retain it
            // until both routes have passed the common landing roof.
            if let route = first.splitRoute, route.deck.width > 1_000,
               first.frame.minX <= route.entry.minX, route.deck.maxX >= cullX { break }
            // The canal is drawn on the boat. Keep that chunk until the water's far
            // edge has left the camera, or the exit gap goes empty while it is still on screen.
            if first.isSetPieceBoat, let water = first.waterRects.first, water.maxX >= cullX { break }
            // Keep terrain theatre chunks alive until their full continuous span exits the camera.
            if let slope = first.slopeSurface, slope.maxX >= cullX { break }
            if let swim = first.swimWater, swim.maxX >= cullX { break }
            if let subway = first.subwaySection, subway.maxX >= cullX { break }
            removeChunkNodes(first)
            endlessPlanRecords.removeValue(forKey: first.index)
            chunks.removeFirst()
        }
        if let route = longSplitRoute, route.deck.maxX < cullX { longSplitRoute = nil }

        // Spawn ahead so wide landscape phones never see pop-in.
        let targetRightX = cameraRightX + Self.spawnAheadMargin
        while (chunks.last?.frame.maxX ?? 0) < targetRightX {
            spawnNextChunk(referenceVelocityX: max(GameConfig.initialVelocityX, playerVelocityX))
        }
        // Both rooftop rewards need the next building for landing checks. On a wide
        // roof the usual lookahead can leave the takeoff marker on screen by then.
        if generationMode == .endless, let roof = chunks.last, roof.type == .roof,
           roof.obstacles.isEmpty, roof.solidRects.count == 1,
           roof.frame.minX <= cameraRightX + 96 {
            spawnNextChunk(referenceVelocityX: max(GameConfig.initialVelocityX, playerVelocityX))
        }

        return events
    }

    // MARK: - Queries & Obstacle Feedback

    /// Boss whose thrown device is waiting on, or has just made, contact with the runner.
    public var activeBossState: BossState? {
        for chunk in chunks {
            if let boss = chunk.bossState, boss.phase != .resolved { return boss }
        }
        return nil
    }

    /// Applies the scene's decision for a boss device contact exactly once.
    ///
    /// - `.struck` / `.smashed`: legacy burst and settle, then the encounter resolves.
    /// - `.parried`: no burst here; the device stays visible and the scene flies it back.
    ///   Call `finishBossReturn()` when it reaches the boss.
    /// - Returns: `false` when no contact is pending, so a repeated call changes nothing.
    @discardableResult
    public func resolveBossProjectileContact(_ outcome: BossContactOutcome) -> Bool {
        guard let index = chunks.firstIndex(where: { $0.bossState?.phase == .contact }),
              var boss = chunks[index].bossState else { return false }
        switch outcome {
        case .struck, .smashed:
            BossVisualBuilders.playImpact(at: boss.projectilePosition, in: foregroundLayer, style: modifiers.city.bossStyle, theme: theme, hit: true)
            BossVisualBuilders.settleProjectile(boss.projectileNode)
            boss.phase = .resolved
        case .parried:
            boss.phase = .returned
        }
        chunks[index].bossState = boss
        return true
    }

    /// Ends a parried encounter once the returned device reaches the boss.
    public func finishBossReturn() {
        guard let index = chunks.firstIndex(where: { $0.bossState?.phase == .returned }),
              var boss = chunks[index].bossState else { return }
        boss.phase = .resolved
        chunks[index].bossState = boss
    }

    /// Returns `true` if the runner's feet are within the glowing takeoff lip at the right edge of any roof.
    public func isPlayerNearTakeoffEdge(playerX: CGFloat, playerBottomY: CGFloat) -> Bool {
        let baseWindow = GameConfig.perfectEdgeWindow * CGFloat(modifiers.perfectEdgeWindowScale)
        for chunk in chunks {
            if chunk.slopeSurface != nil || chunk.swimWater != nil || chunk.subwaySection != nil {
                continue
            }
            let edgeX = chunk.takeoffEdge.x
            let edgeY = chunk.takeoffEdge.y
            let edgeWindow = chunk.forcesDownhillSlide ? max(baseWindow, CitySetPiecePlanner.markedTakeoffWidth) : baseWindow
            let withinX = playerX >= edgeX - edgeWindow && playerX <= edgeX + 6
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

                let vx = max(140, playerVelocityX) + rng.cgFloat(in: smashed ? 20...140 : -50...90)
                let vy: CGFloat = smashed ? 280 : 140
                let spin = rng.cgFloat(in: smashed ? -18...18 : -12...12)
                let duration: TimeInterval = smashed ? 0.95 : 0.85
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
                if smashed {
                    spawnOfficeDebrisBurst(at: startWorldPos, playerVelocityX: playerVelocityX, into: chunk)
                }
            } else {
                // Overhead beam struck or smashed through while dashing / flying.
                if smashed {
                    spawnTubeShatterBurst(at: worldPos, playerVelocityX: playerVelocityX, into: chunk)
                    obs.node.removeFromParent()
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

    /// Returns a localized office-escape epitaph using `reasonKey`
    /// (`"wall"`, `"fall"`, `"bomb"`, `"subwayExpress"`, `"thirdRail"`, `"stamp"`, etc.).
    public func epitaph(
        for reasonKey: String,
        distanceMeters: Int,
        nearX: CGFloat
    ) -> (title: String, subtitle: String) {
        let nearest = closestChunk(to: nearX)
        let seqType = nearest?.type ?? currentType
        let key = reasonKey.lowercased()

        let title: String
        let flavor: String

        if key == "bomb" {
            title = L10n.epitaphBombTitle
            flavor = L10n.epitaphBombFlavor
        } else if key == "bossprojectile" {
            title = L10n.epitaphBossTitle
            flavor = L10n.epitaphBossFlavor
        } else if key == "citycast" {
            let copy = cityCastEpitaph(nearX: nearX, nearest: nearest)
            title = copy.title
            flavor = copy.flavor
        } else if key == "bosscatch" {
            title = L10n.epitaphBossCatchTitle
            flavor = L10n.epitaphBossCatchFlavor
        } else if key == "water" {
            title = L10n.epitaphWaterTitle
            flavor = L10n.epitaphWaterFlavor
        } else if key == "subwayexpress" {
            let theme = nearest?.subwaySection?.theme
                ?? chunks.compactMap { $0.subwaySection?.theme }.first
            let copy = L10n.subwayExpressEpitaph(theme: theme)
            title = copy.title
            flavor = copy.flavor
        } else if key == "thirdrail" {
            title = L10n.epitaphThirdRailTitle
            flavor = L10n.epitaphThirdRailFlavor
        } else if key == "stamp" {
            title = L10n.epitaphStampTitle
            flavor = L10n.epitaphStampFlavor
        } else if key == "wall" {
            if nearest?.subwaySection != nil {
                title = L10n.epitaphSubwayWallTitle
                flavor = L10n.epitaphSubwayWallFlavor
            } else if nearest?.swimWater != nil {
                title = L10n.epitaphSwimWallTitle
                flavor = L10n.epitaphSwimWallFlavor
            } else if nearest?.slopeSurface != nil {
                title = L10n.epitaphSlopeWallTitle
                flavor = L10n.epitaphSlopeWallFlavor
            } else if nearest?.citySetPiece == .carRoofs {
                title = L10n.epitaphCarRoofsWallTitle
                flavor = L10n.epitaphCarRoofsWallFlavor
            } else if nearest?.citySetPiece == .waterCrossing {
                title = L10n.epitaphBoatWallTitle
                flavor = L10n.epitaphBoatWallFlavor
            } else {
                switch seqType {
                case .hallway:
                    title = L10n.epitaphHallwayTitle
                    flavor = L10n.epitaphHallwayFlavor
                case .collapse:
                    title = L10n.epitaphCollapseTitle
                    flavor = L10n.epitaphCollapseFlavor
                case .bomb:
                    title = L10n.epitaphBombWallTitle
                    flavor = L10n.epitaphBombWallFlavor
                case .crane:
                    title = L10n.epitaphCraneTitle
                    flavor = L10n.epitaphCraneFlavor
                case .billboard:
                    title = L10n.epitaphBillboardTitle
                    flavor = L10n.epitaphBillboardFlavor
                case .leg:
                    title = L10n.epitaphStampTitle
                    flavor = L10n.epitaphStampFlavor
                case .boss:
                    title = L10n.epitaphBossTitle
                    flavor = L10n.epitaphBossFlavor
                case .roof:
                    title = L10n.epitaphWallTitle
                    flavor = L10n.epitaphWallFlavor
                }
            }
        } else if hitsWater(CGRect(x: nearX - 10, y: -10_000, width: 20, height: 20_000)) {
            // "fall" into the water of a set piece crossing, not a plain gap.
            title = L10n.epitaphWaterTitle
            flavor = L10n.epitaphWaterFlavor
        } else if nearest?.subwaySection != nil {
            title = L10n.epitaphSubwayFallTitle
            flavor = L10n.epitaphSubwayFallFlavor
        } else if nearest?.swimWater != nil {
            title = L10n.epitaphSwimFallTitle
            flavor = L10n.epitaphSwimFallFlavor
        } else if nearest?.slopeSurface != nil {
            title = L10n.epitaphSlopeFallTitle
            flavor = L10n.epitaphSlopeFallFlavor
        } else if nearest?.citySetPiece == .carRoofs {
            title = L10n.epitaphCarRoofsFallTitle
            flavor = L10n.epitaphCarRoofsFallFlavor
        } else if nearest?.citySetPiece == .brokenBridge {
            title = L10n.epitaphBrokenBridgeFallTitle
            flavor = L10n.epitaphBrokenBridgeFallFlavor
        } else {
            // "fall" or default
            switch lastPassedType {
            case .crane:
                title = L10n.epitaphRigFallTitle
                flavor = L10n.epitaphRigFallFlavor
            case .billboard:
                title = L10n.epitaphBillboardFallTitle
                flavor = L10n.epitaphBillboardFallFlavor
            case .collapse:
                title = L10n.epitaphGapTitle
                flavor = L10n.epitaphCollapseFallFlavor
            case .hallway:
                title = L10n.epitaphHallwayFallTitle
                flavor = L10n.epitaphHallwayFallFlavor
            case .leg:
                title = L10n.epitaphStampFallTitle
                flavor = L10n.epitaphStampFallFlavor
            default:
                title = L10n.epitaphGapTitle
                flavor = L10n.epitaphGapFlavor
            }
        }

        return (title, "\(flavor) · \(distanceMeters)m")
    }

    /// Picks the chunk containing `nearX`, or the chunk whose horizontal edge is closest.
    /// Avoids `midX` bias when wide terrain theatres (subway, swim, slopes) sit next to short roofs.
    private func closestChunk(to nearX: CGFloat) -> SequenceChunk? {
        chunks.min { lhs, rhs in
            let ld = horizontalEdgeDistance(from: nearX, to: chunkSpan(lhs))
            let rd = horizontalEdgeDistance(from: nearX, to: chunkSpan(rhs))
            if ld != rd { return ld < rd }
            return abs(lhs.frame.midX - nearX) < abs(rhs.frame.midX - nearX)
        }
    }

    private func chunkSpan(_ chunk: SequenceChunk) -> ClosedRange<CGFloat> {
        var lo = chunk.frame.minX
        var hi = chunk.frame.maxX
        if let sub = chunk.subwaySection {
            lo = min(lo, sub.minX)
            hi = max(hi, sub.maxX)
        }
        if let swim = chunk.swimWater {
            lo = min(lo, swim.minX)
            hi = max(hi, swim.maxX)
        }
        if let slope = chunk.slopeSurface {
            lo = min(lo, slope.minX)
            hi = max(hi, slope.maxX)
        }
        return lo...max(lo, hi)
    }

    private func horizontalEdgeDistance(from x: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        if x < range.lowerBound { return range.lowerBound - x }
        if x > range.upperBound { return x - range.upperBound }
        return 0
    }

    /// Localized city cast death line. The nearest roof may be a neighbour of the one that
    /// carried the character, so the character closest to the runner is preferred.
    private func cityCastEpitaph(nearX: CGFloat, nearest: SequenceChunk?) -> (title: String, flavor: String) {
        let cast = nearest?.cityCast ?? chunks.compactMap(\.cityCast).min {
            abs($0.figure.position.x - nearX) < abs($1.figure.position.x - nearX)
        }
        guard let character = cast?.character else {
            return L10n.genericCityCastEpitaph(dodge: .slide)
        }
        return L10n.cityCastEpitaph(for: character)
    }

    // MARK: - Chunk Generation

    private func spawnNextChunk(referenceVelocityX: CGFloat) {
        let tile = GameConfig.tileSize
        let cityIndex = UInt64(GameCity.allCases.firstIndex(of: modifiers.city) ?? 0)
        var openingRNG = SeededRNG(seed: currentSeed ^ 0x72A1_9EED ^ (cityIndex &* 0x9E37_79B9) ^ UInt64(curIndex))
        let wallType = rng.int(in: 0..<4)
        let windowType = rng.int(in: 0..<4)
        let prev = chunks.last

        var seqType: SequenceType = .roof
        activeEndlessPlan = nil
        endlessFallbackReason = nil
        endlessChunkIsSpecial = false
        endlessPacingReason = nil
        endlessLongRunPhrase = false
        let vx = max(GameConfig.initialVelocityX, min(referenceVelocityX, GameConfig.maxVelocityX))
        pendingSetPieceStep = nil
        // A stretch already underway keeps its planned chunks and does not spend an ordinary plan.
        if generationMode == .endless, curIndex >= 2, citySetPiecePlan != nil, let prev {
            pendingSetPieceStep = takeCitySetPieceStep(previous: prev, speed: vx)
        }
        if generationMode == .endless {
            if let step = pendingSetPieceStep {
                seqType = step.type
                endlessChunkIsSpecial = true
            } else if longSplitRemaining > 0 {
                seqType = .roof
                endlessChunkIsSpecial = true
            } else if curIndex >= 2, var director = endlessDirector {
                let meters = max(0, Int(((prev?.frame.maxX ?? 0) / 10.0).rounded()))
                // While a city is still introducing its catalog, a due set piece outranks the
                // special cadence. Otherwise stairs and specials can use up the whole stretch
                // before the boss and a city shows only its first piece.
                if !director.needsTraffic(at: meters), !director.hasPendingSequence, let prev,
                   citySetPieceIntroductionOwes(previous: prev),
                   let step = takeCitySetPieceStep(previous: prev, speed: vx) {
                    pendingSetPieceStep = step
                    seqType = step.type
                    endlessChunkIsSpecial = true
                } else if !director.needsTraffic(at: meters), let special = director.nextSpecial(weights: modifiers.weights) {
                    seqType = special
                    endlessChunkIsSpecial = true
                } else if !director.needsTraffic(at: meters), !director.hasPendingSequence, let prev,
                          let step = takeCitySetPieceStep(previous: prev, speed: vx) {
                    // Check before planNext so starting a set piece never wastes director state
                    // (two-beat follow-ups, stumble relief, stairs, or recovery spacing).
                    pendingSetPieceStep = step
                    seqType = step.type
                    endlessChunkIsSpecial = true
                } else {
                    let plan = director.planNext(distanceMeters: meters)
                    // Pacing runs last so a breather never spends a two-beat follow-up, a staircase,
                    // stumble relief or the district's traffic landing.
                    activeEndlessPlan = applyEndlessPacing(to: plan, director: &director, meters: meters, speed: vx)
                }
                endlessDirector = director
            }
        } else if curIndex == nextIndex {
            seqType = setPiecePool[nextTypeIndex]
            nextIndex += rng.int(in: 3...6)
            nextTypeIndex = pickWeightedSetPieceIndex()
        }

        var originX: CGFloat = -4 * tile
        var topY: CGFloat = 240
        var width: CGFloat = 60 * tile
        var hallHeight: CGFloat = 0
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

            let rawDeltaTiles = CGFloat(rng.int(in: -8...Int(maxSafeRiseTiles)))
            let biasedDeltaTiles = (rawDeltaTiles * CGFloat(modifiers.weights.gapHeightBias)).rounded()
            let clampedDeltaTiles = min(max(biasedDeltaTiles, -8), CGFloat(Int(maxSafeRiseTiles)))
            var desiredTopY = prev.frame.maxY + clampedDeltaTiles * tile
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
            let shortRoofBias = CGFloat(modifiers.weights.shortRoofBias)
            if shortRoofBias > 1.0 {
                let unit = pow(rng.cgFloat(in: 0...1), shortRoofBias)
                width = floor(minWidthTiles + unit * (maxWidthTiles - minWidthTiles)) * tile
            } else {
                width = floor(rng.cgFloat(in: minWidthTiles...maxWidthTiles)) * tile
            }

            // Safety constraints mirroring original Sequence.m. Endless towers give way on a timer
            // rather than the classic width rule, and the spacing guarantee needs them to stay.
            let approxHeight = max(80, topY - Self.buildingFloorBottomY)
            let collapseTooWide = generationMode == .legacy && seqType == .collapse && width / approxHeight > vx * 0.015
            if collapseTooWide ||
                (seqType == .bomb && width < max(360, vx * 1.4)) ||
                (seqType == .crane && (topY < 48 || (generationMode == .legacy && width < tile * 24))) ||
                (seqType == .leg && !(generationMode == .endless && stampInkEnabled) && width > tile * 28) {
                seqType = .roof
                // The opportunity is consumed; leave one complete safe chunk before retrying.
                nextIndex = curIndex + 2
                if generationMode == .endless {
                    endlessDirector?.deferSpecial()
                    endlessChunkIsSpecial = false
                    let meters = max(0, Int((prev.frame.maxX / 10.0).rounded()))
                    if var director = endlessDirector {
                        activeEndlessPlan = director.planNext(distanceMeters: meters)
                        if let plan = activeEndlessPlan {
                            activeEndlessPlan = applyEndlessPacing(to: plan, director: &director, meters: meters, speed: vx)
                        }
                        endlessDirector = director
                    }
                }
            }

            if generationMode == .endless, let plan = activeEndlessPlan {
                applyEndlessGeometry(plan: plan, prev: prev, vx: vx, seqType: &seqType, topY: &topY, width: &width, hallHeight: &hallHeight)
                let rise = topY - prev.frame.maxY
                let gap = computeSafeGap(velocityX: vx, rise: rise, isHallway: seqType == .hallway)
                originX = prev.frame.maxX + gap
            }

            if generationMode == .endless, prev.type == .collapse {
                // The runner leaves from the sunk lip, not the height the roof had before contact.
                let sink = prev.collapseState?.plannedSink ?? 0
                let lip = prev.frame.maxY - sink
                topY = min(topY, lip + tile)
                let rise = topY - lip
                let gap = computeSafeGap(velocityX: vx, rise: rise, isHallway: seqType == .hallway)
                originX = prev.frame.maxX + gap
            }
            if generationMode == .endless, seqType == .hallway {
                // The facade is solid up to the skyline. Size its opening from the
                // takeoff roof too, including hallways drawn from the special pool.
                topY = min(prev.frame.maxY + tile, max(prev.frame.maxY - tile, topY))
                let entryClearance = (vx > 480 ? 9 : 7) * tile
                hallHeight = max(hallHeight, prev.frame.maxY + entryClearance - topY)
                // A deep drop may have produced a gap too wide for the new floor.
                originX = min(originX, prev.frame.maxX + max(4 * tile, vx * 0.30))
            }
            if longSplitRemaining > 0 {
                let step = LongSplitRoute.followingRoofs - longSplitRemaining + 1
                seqType = .roof
                topY = LongSplitRoute.topY(entryTop: longSplitEntryTop, step: step)
                originX = prev.frame.maxX + LongSplitRoute.gap
                width = LongSplitRoute.roofWidth
                activeEndlessPlan = nil
            }
            if let step = pendingSetPieceStep {
                seqType = step.type
                originX = step.originX
                topY = step.topY
                width = step.width
                hallHeight = step.hallHeight
                activeEndlessPlan = nil
                endlessChunkIsSpecial = true
            }
        }

        if seqType == .leg, generationMode == .endless, stampInkEnabled {
            // Leave a run-up for the high line and room to drop back before the exit jump.
            width = max(width, 672, ceil(vx * 1.16 / tile) * tile)
        }

        if originX >= nextBossWorldX && longSplitRemaining == 0 && pendingSetPieceStep == nil {
            seqType = .boss
            width = max(width, 900)
            nextBossWorldX = originX + 14_000
            // A boss roof replaces whatever was planned here; it is not a fallback.
            activeEndlessPlan = nil
            endlessChunkIsSpecial = true
        }

        if generationMode == .endless, curIndex >= 2, let prev {
            applyCollapseSpacing(seqType: &seqType, prev: prev, originX: &originX, topY: &topY, width: width, vx: vx)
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

        var splitKind: SplitRoute.Kind?
        var startsLongSplit = false
        var longSplitEntryHasBox = false
        if generationMode == .endless, pendingSetPieceStep == nil {
            if seqType == .crane { width = max(width, 448) }
            if seqType == .roof, curIndex == 1 {
                splitKind = .gallery
            } else if seqType == .roof, curIndex - lastSplitIndex >= 3,
                      let plan = activeEndlessPlan,
                      plan.pattern.actions == [.slide]
                        || [.shortRoofClean, .stepDownLanding].contains(plan.pattern)
                        || (plan.pattern == .longRecovery && lastSplitIndex == 1 && curIndex >= 6),
                      plan.pattern != .trafficJam, !plan.isTwoBeatFollowUp,
                      !plan.pattern.isShortRoof || curIndex - lastSplitIndex >= 5 {
                // Draw without replacement so new routes surface before the last type repeats.
                if upcomingSplits.isEmpty {
                    upcomingSplits = [.gallery, .canopy, .vent, .skylight, .wall]
                }
                var candidates = upcomingSplits.indices.filter { upcomingSplits[$0] != previousSplit }
                if candidates.isEmpty {
                    upcomingSplits += [SplitRoute.Kind.gallery, .canopy, .vent, .skylight, .wall]
                        .filter { $0 != previousSplit && !upcomingSplits.contains($0) }
                    candidates = upcomingSplits.indices.filter { upcomingSplits[$0] != previousSplit }
                }
                let index = candidates[splitRNG.int(in: 0...(candidates.count - 1))]
                splitKind = upcomingSplits.remove(at: index)
                width = max(width, 768, ceil((vx * 0.76 + 504) / tile) * tile)
                if curIndex >= 6, splitRNG.bool(chance: 0.30) {
                    let entryRoof = CGRect(x: originX, y: topY, width: width, height: 1)
                    let endMeters = Int((LongSplitRoute.followingRoofsEndX(after: entryRoof) / 10).rounded())
                    let firstBoundary = (CityDistrictCatalog.districtIndex(for: Int((originX / 10).rounded())) + 1)
                        * CityDistrictCatalog.metersPerDistrict
                    var boundary = firstBoundary
                    let entryMeters = Int((originX / 10).rounded())
                    var wouldDelayTraffic = endlessDirector?.needsTraffic(at: entryMeters) == true
                    while boundary <= endMeters {
                        let district = CityDistrictCatalog.district(for: modifiers.city, distanceMeters: boundary)
                        if district.primaryStyle == .trafficOverpass, endMeters - boundary > 200,
                           endlessDirector?.needsTraffic(at: boundary) == true {
                            wouldDelayTraffic = true
                            break
                        }
                        boundary += CityDistrictCatalog.metersPerDistrict
                    }
                    // A long gallery occupies every roof until it ends. If a tower is already due
                    // before that, the gallery would push the tower past the spacing limit.
                    let towerDueBy = lastCollapseMeters.map { $0 + TowerCollapseRules.spacingMaxMeters }
                        ?? TowerCollapseRules.firstByMeters
                    let wouldDelayTower = endMeters > towerDueBy - 170
                    if !wouldDelayTraffic && !wouldDelayTower && LongSplitRoute.followingRoofsEndX(after: entryRoof) < nextBossWorldX {
                        splitKind = .gallery
                        startsLongSplit = true
                        longSplitEntryHasBox = true
                        activeEndlessPlan = nil
                        endlessChunkIsSpecial = true
                    }
                }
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
        var collectibles: [RoofCollectible] = []
        var doves: [DoveActor] = []
        var collapseState: CollapseState?
        var bombState: BombState?
        var legState: LegState?
        var bossState: BossState?
        var hallwayCeilingY: CGFloat?
        var crushableNodes: [SKNode] = []
        var isTrafficChunk = false
        let estimatedMeters = max(0, Int((originX / 10.0).rounded()))
        let currentDistrict = CityDistrictCatalog.district(for: modifiers.city, distanceMeters: estimatedMeters)

        // Solid collision rects matching Sequence.m. The REJECT-stamp (leg) roof is a full
        // building like any other roof: the drawn rooftop must hold the runner. The stamp
        // itself is the hazard (see the crush zone in `update`).
        switch seqType {
        case .crane, .billboard:
            solidRects.append(CGRect(x: originX, y: topY - tile * 2, width: width + 10, height: tile * 2))
        default:
            if pendingSetPieceStep?.role == .slopeSurface || pendingSetPieceStep?.role == .swimWater {
                // Continuous slope and swimmable water chunks are driven by SlopeSurface / SwimWaterVolume
                // physics rather than axis-aligned building rects, so nothing blocks the entrance lip.
                break
            } else if pendingSetPieceStep?.role == .subway {
                // Solid L0 track/platform floor across the subway theatre.
                solidRects.append(CGRect(x: originX, y: bottomY, width: width + 10, height: fullHeight))
            } else if pendingSetPieceStep?.role == .deck {
                // Thin deck: a miss drops past the hull or car roof instead of striking a wall.
                solidRects.append(CGRect(x: originX, y: topY - tile * 2, width: width + 10, height: tile * 2))
            } else {
                solidRects.append(CGRect(x: originX, y: bottomY, width: width + 10, height: fullHeight))
            }
        }

        // Visual facade generation.
        let facadeSeed = Int(truncatingIfNeeded: currentSeed &+ UInt64(curIndex) &* 7919)
        switch seqType {
        case .crane:
            let res = CraneVisualBuilder.buildCrane(frame: chunkFrame, theme: theme, city: modifiers.city)
            rootNode.addChild(res.node)
            tintableSprites.append(contentsOf: res.tintableSprites)

        case .billboard:
            let res = BillboardVisualBuilder.buildBillboard(frame: chunkFrame, panelHeight: billboardPanelHeight, theme: theme, city: modifiers.city)
            rootNode.addChild(res.node)
            tintableSprites.append(contentsOf: res.tintableSprites)

        case .hallway:
            let facade = CitySceneBuilders.buildCityFacade(
                frame: chunkFrame, city: modifiers.city, theme: theme, seed: facadeSeed
            )
            // The opaque hallway backing at -6 hides rooftop props inside the corridor.
            facade.rootNode.zPosition = -12
            rootNode.addChild(facade.rootNode)
            tintableSprites.append(contentsOf: facade.tintableSprites)

            let hallRes = HallVisualBuilder.buildHallway(
                floorFrame: chunkFrame,
                hallHeight: hallHeight,
                wallType: wallType,
                windowType: windowType,
                theme: theme,
                isLaunchOffice: curIndex == 0,
                city: modifiers.city
            )
            rootNode.addChild(hallRes.node)
            tintableSprites.append(contentsOf: hallRes.tintableSprites)
            windows.append(contentsOf: hallRes.windows)
            solidRects.append(hallRes.ceilingRect)
            hallwayCeilingY = hallRes.ceilingRect.minY

        case .roof, .collapse, .bomb, .leg, .boss:
            if let role = pendingSetPieceStep?.role,
               role == .deck || role == .slopeSurface || role == .swimWater || role == .subway {
                break
            }
            let style: ChunkVisualStyle = (longSplitRemaining > 0 || startsLongSplit) ? .cityAccent : chosenVisualStyle(
                for: seqType,
                district: currentDistrict,
                chunkIndex: curIndex
            )
            let built = CitySceneBuilders.buildRoof(
                frame: chunkFrame,
                city: modifiers.city,
                style: style,
                theme: theme,
                seed: facadeSeed,
                fillTrafficExit: generationMode == .endless
            )
            rootNode.addChild(built.rootNode)
            tintableSprites.append(contentsOf: built.tintableSprites)
            crushableNodes.append(contentsOf: built.decorNodes)
            if style == .trafficOverpass && !built.solidRects.isEmpty {
                // The first contact is the road slab. Each remaining contact owns a vehicle.
                isTrafficChunk = built.solidRects.count > 1
                solidRects = built.solidRects
            }
        }

        if seqType == .crane || seqType == .billboard {
            CitySceneBuilders.addCityTrim(frame: chunkFrame, city: modifiers.city, to: rootNode)
        } else if seqType == .collapse {
            if generationMode == .endless {
                CitySceneBuilders.addTowerDamage(frame: chunkFrame, seed: facadeSeed, to: rootNode)
            } else {
                CitySceneBuilders.addCollapseCracks(frame: chunkFrame, to: rootNode)
            }
        }

        // Set-piece interactive actors.
        if seqType == .collapse {
            if generationMode == .endless {
                // Each tower draws its own style, hold, sink and final depth inside the band for this
                // distance. A separate stream keeps the rest of the layout on the run seed.
                let meters = max(0, Int((originX / 10).rounded()))
                var sinkRNG = TowerCollapseRules.stream(seed: currentSeed, chunkIndex: curIndex)
                var state = TowerCollapseRules.makeState(
                    meters: meters, width: width, topY: topY, referenceSpeed: vx,
                    previous: lastCollapseState, rng: &sinkRNG
                )
                // A roof laid out from a sunk lip must still be reachable from where this tower will be.
                // A low roof cannot take the whole band. Cap the motion and the planned lip together
                // so the next roof is laid out from the sink this tower actually reaches.
                let room = max(4, topY - 38 - GameConfig.tileSize)
                if state.crossingSink > room {
                    state.crossingSink = room
                    state.plannedSink = min(state.plannedSink, room)
                    state.finalDepth = max(state.finalDepth, state.crossingSink + 8)
                }
                state.plannedSink = min(state.plannedSink, room)
                collapseState = state
            } else {
                // Daily runs keep the classic fall, but it still waits for contact.
                collapseState = CollapseState(contactDelay: 0.08)
            }
        } else if seqType == .bomb {
            bombState = makeBombState(for: chunkFrame, into: rootNode)
        } else if seqType == .leg {
            legState = makeLegState(for: chunkFrame, into: rootNode, crushableNodes: crushableNodes)
        } else if seqType == .boss {
            let encounter = BossVisualBuilders.buildBossEncounter(
                city: modifiers.city,
                theme: theme,
                frame: chunkFrame,
                seed: Int(truncatingIfNeeded: currentSeed &+ UInt64(curIndex) &* 7919)
            )
            rootNode.addChild(encounter.dressingNode)
            rootNode.addChild(encounter.bossNode)
            rootNode.addChild(encounter.projectileNode)
            tintableSprites.append(contentsOf: encounter.tintableSprites)
            bossState = BossState(
                bossNode: encounter.bossNode,
                projectileNode: encounter.projectileNode,
                target: .zero,
                hitRect: CGRect(
                    x: -BossVisualMetrics.projectileHitSize.width * 0.5,
                    y: -BossVisualMetrics.projectileHitSize.height * 0.5,
                    width: BossVisualMetrics.projectileHitSize.width,
                    height: BossVisualMetrics.projectileHitSize.height
                ),
                distanceMeters: max(0, Int((chunkFrame.minX / 10).rounded()))
            )
        }

        // Obstacles: classic low obstacles + modded overhead slide bars!
        if let step = pendingSetPieceStep {
            // One obvious action. Slope roofs, boats, car decks and collapse roofs stay clear;
            // the corridor gets one overhead beam. Ordinary landing and exit roofs carry an
            // optional slowdown box when braking has been overdue so long stretches never starve it.
            let entryClear = max(96, vx * 0.30 - 18)
            let exitClear = max(128, vx * 0.30 + 16)
            if (step.role == .landing || step.role == .exit), width >= entryClear + exitClear + 16 {
                let meters = max(0, Int((originX / 10).rounded()))
                let overdue = (endlessDirector?.boxGap(at: meters) ?? 0) >= 70
                if overdue {
                    let boxX = originX + entryClear
                    let low = ObstacleNodeBuilder.makeLowObstacle(originX: boxX, roofY: topY, useAltSheet: true)
                    rootNode.addChild(low.node)
                    obstacles.append(low)
                }
            }
            if step.role == .corridor, let beamX = step.beamX {
                let overhead = ObstacleNodeBuilder.makeOverheadObstacle(
                    originX: beamX,
                    roofY: topY,
                    width: 52,
                    ceilingY: hallwayCeilingY,
                    theme: theme
                )
                rootNode.addChild(overhead.node)
                obstacles.append(overhead)
                CitySetPieceVisuals.addCorridorBeamCue(to: rootNode, beamX: beamX, roofY: topY, theme: theme)
            }
        } else if curIndex == 0 {
            // Launch office corridor: flat runway with 3 well-spaced office items to hop over.
            let layouts: [[(CGFloat, Bool)]] = [
                [(16, false), (29, true), (42, false)],
                [(14, true), (27, false), (41, true)],
                [(18, false), (34, true)],
                [(13, true), (25, false), (39, true)]
            ]
            let layout = generationMode == .endless ? openingRNG.int(in: 0...(layouts.count - 1)) : 0
            let spots = layouts[layout].map { ($0.0 * tile, $0.1) }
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
        } else if isTrafficChunk {
            // Traffic-jam overpass vehicles ARE the jumpable streetscape — keep roofs uncluttered!
            if generationMode == .legacy && rng.bool(chance: min(0.45, 0.25 * currentDistrict.overheadBonusScale)) {
                let bx = originX + width * 0.55
                let overhead = ObstacleNodeBuilder.makeOverheadObstacle(
                    originX: bx,
                    roofY: topY,
                    width: 44,
                    ceilingY: nil,
                    theme: theme
                )
                rootNode.addChild(overhead.node)
                obstacles.append(overhead)
            }
        } else if seqType == .hallway, generationMode == .endless {
            obstacles.append(contentsOf: placeEndlessObstacles(
                pattern: activeEndlessPlan?.pattern ?? specialHallwayPattern(width: width, vx: vx),
                originX: originX,
                width: width,
                topY: topY,
                vx: vx,
                ceilingY: hallwayCeilingY,
                into: rootNode
            ))
        } else if seqType == .hallway {
            var usedXs: [CGFloat] = []
            // Guarantee an exciting hallway rhythm with occasional overhead slide beams.
            let slotStart = originX + max(72, width * 0.16)
            let slotEnd = originX + width - 96
            if slotEnd > slotStart {
                let hallwayOverheadChance = min(0.85, max(0.0, 0.72 * modifiers.overheadRateScale * currentDistrict.overheadBonusScale))
                if hallHeight >= 48 && rng.bool(chance: hallwayOverheadChance) {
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
        } else if seqType == .roof, longSplitRemaining > 0 || startsLongSplit {
            // Optional slowdowns on the first two continuation roofs leave clear
            // landings and takeoffs, while the elevated route stays unobstructed.
            if longSplitEntryHasBox || longSplitRemaining == 3 || longSplitRemaining == 2 {
                let low = ObstacleNodeBuilder.makeLowObstacle(originX: originX + width * 0.5, roofY: topY, useAltSheet: true)
                rootNode.addChild(low.node)
                obstacles.append(low)
            }
        } else if (seqType == .roof || seqType == .collapse), generationMode == .endless, let plan = activeEndlessPlan {
            // A tower keeps the roof's actions, but its jitter must not move the layout stream.
            // Later chunks, including the stamp leg, stay on the draws the route already used.
            let layoutRNG = rng
            obstacles.append(contentsOf: placeEndlessObstacles(
                pattern: plan.pattern,
                originX: originX,
                width: width,
                topY: topY,
                vx: vx,
                into: rootNode
            ))
            if seqType == .collapse { rng = layoutRNG }
            if plan.pattern == .stepUpReward {
                for step in Self.rewardSteps(on: chunkFrame) {
                    solidRects.append(step)
                    rootNode.addChild(EndlessStepVisualBuilder.build(rect: step, theme: theme))
                }
            }
        } else if seqType == .roof {
            var usedXs: [CGFloat] = []
            let slotStart = originX + 90
            let slotEnd = originX + width - 110
            if slotEnd > slotStart {
                // Modded overhead slide beam on wide rooftops!
                let roofOverheadChance = min(0.85, max(0.0, 0.55 * modifiers.overheadRateScale))
                if width >= 260 && rng.bool(chance: roofOverheadChance) {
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

        let peakedRoof = tryAttachPeakedRoof(
            seqType: seqType,
            chunkFrame: chunkFrame,
            isTrafficChunk: isTrafficChunk,
            hasSplitRoute: splitKind != nil || longSplitRemaining > 0 || startsLongSplit,
            obstacles: obstacles,
            referenceSpeed: vx,
            solidRects: &solidRects,
            into: rootNode
        )

        // First-pass collectibles only appear on ordinary roofs and hallways.
        if (seqType == .roof || seqType == .hallway) && !isTrafficChunk && splitKind == nil && longSplitRemaining == 0 && pendingSetPieceStep == nil {
            let seed = currentSeed &+ UInt64(curIndex &* 7919)
            let obstacleRects = obstacles.map(\.rect) + (peakedRoof.map { [$0.footprintRect] } ?? [])
            let rewardY = activeEndlessPlan?.pattern == .stepUpReward ? topY + Self.endlessStepHeight : topY
            let rewardRoof = chunkFrame.offsetBy(dx: 0, dy: rewardY - topY)
            // Endless runs put the city's ability item on some clean roofs; it replaces the dollars there.
            let abilityRect: CGRect? = generationMode == .endless
                ? AbilityItemPlanner.plan(seed: seed, chunkRect: rewardRoof, roofY: rewardY, obstacles: obstacleRects,
                                          meters: estimatedMeters, lastPlacedMeters: lastAbilityMeters)
                : nil
            if let abilityRect {
                lastAbilityMeters = estimatedMeters
                let texture = AssetManifest.shared.hasImage(named: "ability-pickup") ? AssetManifest.shared.texture(named: "ability-pickup") : nil
                let node = RoofCollectibleVisualBuilder.make(texture: texture, at: CGPoint(x: abilityRect.midX, y: abilityRect.midY), style: .ability)
                rootNode.addChild(node)
                collectibles.append(RoofCollectible(kind: .ability, itemIdentifier: "\(modifiers.city.rawValue.lowercased())-ability", value: 0, worldRect: abilityRect, node: node))
            } else if let placement = RoofCollectiblePlanner.plan(seed: seed, chunkRect: rewardRoof, roofY: rewardY, obstacles: obstacleRects, city: modifiers.city, featured: curIndex % 5 == 0) {
                let frames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
                let texture = frames.isEmpty ? nil : frames[placement.value > 1 && frames.count > 1 ? 1 : 0]
                let node = RoofCollectibleVisualBuilder.make(
                    texture: texture,
                    at: CGPoint(x: placement.rect.midX, y: placement.rect.midY)
                )
                rootNode.addChild(node)
                collectibles.append(RoofCollectible(kind: placement.kind, itemIdentifier: placement.itemIdentifier, value: placement.value, worldRect: placement.rect, node: node))
            }
        }

        // Flocks of pixel doves perched along rooftops & billboard tops.
        if seqType != .hallway && pendingSetPieceStep == nil && activeEndlessPlan?.pattern != .stepUpReward && rng.bool(chance: 0.42) && legState?.ink?.route == nil {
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
        let edgeX: CGFloat = chunkFrame.maxX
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
            isTrafficOverpass: isTrafficChunk,
            obstacles: obstacles,
            collectibles: collectibles,
            windows: windows,
            takeoffEdge: takeoff,
            doves: doves,
            collapseState: collapseState,
            bombState: bombState,
            legState: legState,
            bossState: bossState,
            passed: false,
            craneTriggered: false,
            hallwayCeilingY: hallwayCeilingY,
            tintableSprites: tintableSprites,
            edgeMarkerNodes: edgeMarker.markers,
            edgeGlowNode: edgeMarker.glow
        )
        if let step = pendingSetPieceStep, let plan = citySetPiecePlan {
            chunk.citySetPiece = plan.kind
            chunk.forcesDownhillSlide = step.role == .slope && plan.kind.forcesSlide
            chunk.isSetPieceBoat = step.role == .deck && plan.kind == .waterCrossing
            chunk.isSetPieceExit = step.role == .exit
            if chunk.isSetPieceBoat {
                let meters = max(0, Int((step.originX / 10).rounded()))
                // Reduce Motion keeps the deck still. The exit gap was planned for the bob, so a still deck stays reachable.
                let amplitude = MotionEffectsPolicy.prefersReducedMotion ? 0 : CitySetPiecePlanner.boatBobAmplitude(meters: meters)
                if amplitude > 0 {
                    // Start at the rest height so the deck does not jump on the first frame.
                    chunk.deckMotion = DeckMotion(
                        amplitude: amplitude,
                        period: CitySetPiecePlanner.boatBobPeriod(meters: meters),
                        phase: 0
                    )
                }
            }
            if let water = step.water {
                chunk.waterRects = [water]
            }
            if let slope = step.slope {
                chunk.slopeSurface = slope
                chunk.terrainCameraHint = step.cameraHint
                var pts: [CGPoint] = []
                let sampleStep: CGFloat = 24
                var sx = slope.minX
                while sx < slope.maxX {
                    pts.append(CGPoint(x: sx, y: slope.surfaceY(atX: sx)))
                    sx += sampleStep
                }
                pts.append(CGPoint(x: slope.maxX, y: slope.endY))
                let isUphill = slope.deltaY >= 0
                let hasKicker = slope.kickerMinX != nil
                let slopeNode = TerrainArtGenerator.makeSlopeNode(
                    points: pts,
                    depth: 320,
                    city: modifiers.city,
                    isUphill: isUphill,
                    hasKicker: hasKicker
                )
                slopeNode.zPosition = 2
                rootNode.addChild(slopeNode)
                if slope.profile == .ramp {
                    let apronColor = UIColor(red: 0.24, green: 0.26, blue: 0.30, alpha: 1)
                    let trimColor = UIColor(red: 0.92, green: 0.74, blue: 0.18, alpha: 0.95)
                    for seam in [(slope.minX, slope.startY), (slope.maxX, slope.endY)] {
                        let plate = SKSpriteNode(color: apronColor, size: CGSize(width: 24, height: 8))
                        plate.anchorPoint = CGPoint(x: 0.5, y: 1)
                        plate.position = CGPoint(x: seam.0, y: seam.1 + 1)
                        plate.zPosition = 3.5
                        rootNode.addChild(plate)

                        let lip = SKSpriteNode(color: trimColor, size: CGSize(width: 24, height: 2))
                        lip.anchorPoint = CGPoint(x: 0.5, y: 1)
                        lip.position = CGPoint(x: seam.0, y: seam.1 + 1)
                        lip.zPosition = 3.6
                        rootNode.addChild(lip)
                    }
                }
            }
            if let swim = step.swimWater {
                chunk.swimWater = swim
                chunk.terrainCameraHint = step.cameraHint
                let swimRect = CGRect(
                    x: swim.minX,
                    y: swim.bedY,
                    width: max(1, swim.maxX - swim.minX),
                    height: max(1, swim.surfaceY - swim.bedY)
                )
                let swimNode = TerrainArtGenerator.makeSwimWaterNode(
                    rect: swimRect,
                    exitRampSpan: swim.exitRampSpan,
                    exitTopY: swim.exitTopY,
                    city: modifiers.city
                )
                swimNode.zPosition = GameConfig.playerZ + 0.5
                rootNode.addChild(swimNode)

                // Place a waterline trail and deeper dive bonus trail inside swim volumes.
                let dollarFrames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
                let itemSize = RoofCollectiblePlanner.itemSize
                let startX = swim.minX + 120
                let endX = swim.maxX - swim.exitRampSpan - 70
                if endX > startX {
                    var idx = 0
                    var cx = startX
                    while cx <= endX {
                        let isDiveBonus = idx % 3 == 1
                        let cy = isDiveBonus ? (swim.bedY + 24) : (swim.surfaceY + 12)
                        let rect = CGRect(x: cx - itemSize * 0.5, y: cy - itemSize * 0.5, width: itemSize, height: itemSize)
                        let tex = dollarFrames.isEmpty ? nil : dollarFrames[(isDiveBonus && dollarFrames.count > 1) ? 1 : 0]
                        let node = RoofCollectibleVisualBuilder.make(texture: tex, at: CGPoint(x: rect.midX, y: rect.midY))
                        node.zPosition = GameConfig.playerZ + 1
                        chunk.rootNode.addChild(node)
                        chunk.collectibles.append(RoofCollectible(
                            kind: .money,
                            itemIdentifier: "swim.\(swim.id).\(idx)",
                            value: isDiveBonus ? 2 : 1,
                            worldRect: rect,
                            node: node
                        ))
                        cx += 96
                        idx += 1
                    }
                }
            }
            if step.role == .subway, let subTheme = step.subwayTheme {
                let section = SubwaySection.build(
                    theme: subTheme,
                    startX: step.originX,
                    length: step.width,
                    baseY: step.topY,
                    referenceSpeed: vx,
                    seed: currentSeed &+ UInt64(curIndex) &* 7919
                )
                chunk.subwaySection = section
                chunk.terrainCameraHint = .subway(baseY: section.baseY)
                attachSubwayVisuals(section: section, to: chunk, rootNode: rootNode, seed: currentSeed &+ UInt64(curIndex))

                // L0 track barriers give real tension on the floor while L1 car roofs & L2 catwalks offer high lines.
                // NY elevated feels extra chaotic & dangerous; past 3400m barriers tighten further.
                let subwayMeters = max(0, Int((section.minX / 10).rounded()))
                let baseStride: CGFloat = section.theme == .newYorkElevated ? 340 : 420
                let barrierStride: CGFloat = CitySetPiecePlanner.intensityTier(forMeters: subwayMeters) >= 1 ? min(320, baseStride - 40) : baseStride
                var barrierX = section.minX + 260
                while barrierX < section.maxX - 240 {
                    let clearOfGrates = section.steamGrates.allSatisfy { barrierX > $0.maxX + 68 || barrierX + 28 < $0.minX - 68 }
                    if clearOfGrates {
                        let barrier = ObstacleNodeBuilder.makeLowObstacle(originX: barrierX, roofY: section.baseY, useAltSheet: true)
                        rootNode.addChild(barrier.node)
                        chunk.obstacles.append(barrier)
                        barrierX += barrierStride
                    } else {
                        barrierX += 110
                    }
                }
                // Overhead slide beams inside long subways for jump-vs-slide tension.
                if section.maxX - section.minX >= 1_900 {
                    let span = section.maxX - section.minX
                    let fractions: [CGFloat] = section.theme == .newYorkElevated ? [0.36, 0.68] : [0.52]
                    for frac in fractions {
                        let beamX = section.minX + span * frac
                        let beam = ObstacleNodeBuilder.makeOverheadObstacle(
                            originX: beamX,
                            roofY: section.baseY,
                            width: 56,
                            ceilingY: section.baseY + 120,
                            theme: theme
                        )
                        rootNode.addChild(beam.node)
                        chunk.obstacles.append(beam)
                    }
                }
                // High-reward dollar lines along upper L2 steel catwalks.
                let subwayDollarFrames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
                let itemSize = RoofCollectiblePlanner.itemSize
                var coinIdx = 0
                for catwalk in section.catwalkRects {
                    var cx = catwalk.minX + 28
                    while cx <= catwalk.maxX - 24 {
                        let cy = catwalk.maxY + 16
                        let rect = CGRect(x: cx - itemSize * 0.5, y: cy - itemSize * 0.5, width: itemSize, height: itemSize)
                        let tex = subwayDollarFrames.isEmpty ? nil : subwayDollarFrames[subwayDollarFrames.count > 1 ? 1 : 0]
                        let node = RoofCollectibleVisualBuilder.make(texture: tex, at: CGPoint(x: rect.midX, y: rect.midY))
                        node.zPosition = GameConfig.playerZ + 1
                        rootNode.addChild(node)
                        chunk.collectibles.append(RoofCollectible(
                            kind: .money,
                            itemIdentifier: "subway.\(curIndex).\(coinIdx)",
                            value: 2,
                            worldRect: rect,
                            node: node
                        ))
                        cx += 64
                        coinIdx += 1
                    }
                }
            }
            if chunk.forcesDownhillSlide {
                CitySetPieceVisuals.addDownhillMarks(to: rootNode, roof: chunkFrame, theme: theme)
            }
            let deckRect = CGRect(x: step.originX, y: step.topY - GameConfig.tileSize * 2,
                                  width: step.width, height: GameConfig.tileSize * 2)
            if step.role == .deck, plan.kind == .carRoofs {
                CitySetPieceVisuals.addCar(to: rootNode, deck: deckRect, theme: theme)
            } else if step.role == .deck, let water = step.water {
                // Draw the canal once, on the boat. The exit roof keeps the same fail rect.
                CitySetPieceVisuals.addWater(to: rootNode, water: water, boat: deckRect, city: modifiers.city, theme: theme)
            }
            if plan.kind == .brokenBridge, step.role == .landing {
                let landings = plan.steps.filter { $0.role == .landing }
                if step.originX == landings.first?.originX {
                    CitySetPieceVisuals.addBrokenLip(to: rootNode, x: chunkFrame.maxX, roofY: topY, facingRight: true, theme: theme)
                } else {
                    CitySetPieceVisuals.addBrokenLip(to: rootNode, x: chunkFrame.minX, roofY: topY, facingRight: false, theme: theme)
                }
            }
            if step.role == .exit {
                citySetPiecePlan = nil
                citySetPieceStepIndex = 0
                let meters = max(0, Int((chunkFrame.maxX / 10).rounded()))
                let hasPendingTerrain = CitySetPiecePlanner.catalog(for: modifiers.city).contains {
                    $0.isTerrainTheatre && meters >= CitySetPiecePlanner.unlockMeters(for: $0) && !citySetPiecesIntroduced.contains($0)
                }
                citySetPieceCooldown = hasPendingTerrain
                    ? CitySetPiecePlanner.ordinaryRoofsBetweenIntro
                    : CitySetPiecePlanner.roofsBetween(meters: meters, rng: &citySetPieceRNG)
            }
            if !plan.kind.isTerrainTheatre {
                CitySetPieceVisuals.addArt(
                    to: rootNode, kind: plan.kind, city: modifiers.city, roof: chunkFrame,
                    seed: currentSeed &+ UInt64(curIndex)
                )
            }
        } else if generationMode == .endless, citySetPieceCooldown > 0 {
            citySetPieceCooldown -= 1
            let meters = max(0, Int((chunkFrame.maxX / 10).rounded()))
            let hasPendingTerrain = CitySetPiecePlanner.catalog(for: modifiers.city).contains {
                $0.isTerrainTheatre && meters >= CitySetPiecePlanner.unlockMeters(for: $0) && !citySetPiecesIntroduced.contains($0)
            }
            if hasPendingTerrain && citySetPieceCooldown > CitySetPiecePlanner.ordinaryRoofsBetweenIntro {
                citySetPieceCooldown = CitySetPiecePlanner.ordinaryRoofsBetweenIntro
            }
        }

        if let kind = splitKind, !isTrafficChunk {
            let route = SplitRoute(kind: kind, roof: chunkFrame, id: curIndex, root: rootNode,
                                   modifiers: modifiers, obstacles: obstacles.map(\.rect),
                                   extendedEndX: startsLongSplit ? LongSplitRoute.endX(after: chunkFrame) : nil)
            chunk.splitRoute = route
            CityInterior.install(on: route, city: modifiers.city, district: currentDistrict, theme: theme)
            lastSplitIndex = curIndex
            previousSplit = kind
            if startsLongSplit {
                longSplitRoute = route
                longSplitRemaining = LongSplitRoute.followingRoofs
                longSplitEntryTop = topY
            }
        } else if let route = legState?.ink?.route {
            chunk.splitRoute = route
            lastSplitIndex = curIndex
        }
        if longSplitRemaining > 0, splitKind == nil, let route = longSplitRoute {
            chunk.splitRoute = route
            if longSplitRemaining == 1 {
                LongSplitRoute.addMergePaint(to: rootNode, roofY: topY,
                                             x: route.deck.maxX - 55, city: modifiers.city)
            }
            longSplitRemaining -= 1
        }
        if generationMode == .endless, endlessPacingReason == .breather {
            // Ease before the cast is placed so the figure keeps its clearance from what remains.
            var eased = chunk.obstacles
            easeEndlessRoofIfBreather(
                seqType: seqType,
                isPlainRoof: !isTrafficChunk && splitKind == nil && longSplitRemaining == 0
                    && pendingSetPieceStep == nil && chunk.collapseState == nil,
                originX: originX,
                topY: topY,
                obstacles: &eased
            )
            // Record what the roof now asks for, so cooldowns and readers of the plan see the breather.
            if eased.count < chunk.obstacles.count, let plan = activeEndlessPlan {
                activeEndlessPlan = EndlessRoutePlan(
                    pattern: eased.isEmpty ? .openRun : .singleHop, phase: plan.phase,
                    districtIndex: plan.districtIndex, isOpening: plan.isOpening,
                    isTwoBeatFollowUp: false, stepsRemaining: 0
                )
            }
            chunk.obstacles = eased
        }
        if generationMode == .endless {
            placeCityCastIfNeeded(on: chunk, width: width, topY: topY, originX: originX)
        }
        chunks.append(chunk)
        if generationMode == .endless, chunk.collapseState != nil {
            lastCollapseMeters = max(0, Int((chunk.baseFrame.minX / 10).rounded()))
            lastCollapseState = chunk.collapseState
            lastCollapseChunkIndex = chunk.index
            // The next tower is due 440 to 500 m on, which leaves room to find an eligible roof
            // before the hard spacing runs out.
            nextCollapseDueMeters = lastCollapseMeters! + TowerCollapseRules.spacingDueMeters - collapseRNG.int(in: 0...60)
        }
        if generationMode == .endless, curIndex >= 2 {
            recordEndlessChunk(chunk, previous: prev)
        }
        curIndex += 1
    }

    /// Endless collapse spacing and exclusions. Daily runs never call this.
    ///
    /// A tower only gives way on a plain roof: never on a hallway, a boss, a crossing bank, a boat,
    /// a car deck, a traffic road, or straight after a gallery. The first tower lands between 700
    /// and 1100 m, and after that one is planned every 500 m and forced before 760 m have passed.
    private func applyCollapseSpacing(
        seqType: inout SequenceType,
        prev: SequenceChunk,
        originX: inout CGFloat,
        topY: inout CGFloat,
        width: CGFloat,
        vx: CGFloat
    ) {
        let meters = max(0, Int((originX / 10).rounded()))
        // London's escape roof is part of a planned stretch. It keeps its place and counts for spacing.
        if pendingSetPieceStep?.type == .collapse { return }
        let sinceLast = lastCollapseMeters.map { meters - $0 } ?? Int.max
        let first = lastCollapseMeters == nil
        let due = meters >= nextCollapseDueMeters
        // Past the due point, a tower may follow a special roof. Waiting for a plain pair
        // lets a gallery, a road and a boss use up the whole spacing window.
        let overdue = due || (first
            ? meters >= TowerCollapseRules.firstByMeters - 120
            : sinceLast >= TowerCollapseRules.spacingMaxMeters - 60)
        let eligible = collapseRoofIsEligible(seqType: seqType, prev: prev, originX: originX,
                                              meters: meters, width: width, overdue: overdue)

        if seqType == .collapse {
            // The director's own pick still has to obey the spacing and the exclusions.
            let tooEarly = meters < TowerCollapseRules.earliestMeters
            let minGap = meters < TowerCollapseRules.middleMeters ? TowerCollapseRules.spacingDueMeters : 280
            let tooClose = sinceLast < minGap
            if !eligible || tooEarly || tooClose {
                seqType = .roof
                endlessChunkIsSpecial = false
                // The slot was not used. Let the director offer another special soon,
                // or a rejected tower eats the leg, bomb and crane cadence.
                endlessDirector?.deferSpecial()
            } else {
                raiseRoofForCollapse(prev: prev, originX: &originX, topY: &topY, meters: meters, vx: vx)
            }
            return
        }
        guard seqType == .roof, eligible else { return }

        if first, meters < TowerCollapseRules.earliestMeters { return }
        // Before the middle band, keep a full gap even when a roof is forced.
        if !first, meters < TowerCollapseRules.middleMeters, sinceLast < TowerCollapseRules.spacingDueMeters {
            return
        }
        // Take the roof once the tower is due. Past the hard spacing, take the first roof that can hold one.
        guard overdue else { return }
        seqType = .collapse
        endlessChunkIsSpecial = true
        // Keep the roof's plan so the tower still carries the boxes and beams that roof was built with.
        raiseRoofForCollapse(prev: prev, originX: &originX, topY: &topY, meters: meters, vx: vx)
    }

    /// A due tower on a low roof is raised just enough for the band's sink, but never higher than
    /// a jump from the previous roof. The gap is pulled in if the rise would otherwise be out of reach.
    private func raiseRoofForCollapse(
        prev: SequenceChunk,
        originX: inout CGFloat,
        topY: inout CGFloat,
        meters: Int,
        vx: CGFloat
    ) {
        let tile = GameConfig.tileSize
        let floorLip = 38 + tile
        let need = floorLip + TowerCollapseRules.crossingSinkRange(meters: meters).upperBound
        let reachTop = prev.baseFrame.maxY + 4 * tile
        let ceiling: CGFloat = 228
        let target = min(ceiling, reachTop, max(topY, need))
        guard target > topY + 0.5 else { return }
        topY = target
        let rise = topY - prev.baseFrame.maxY
        let g = GameConfig.gravity
        let vEff = GameConfig.maxJumpSpeed * 1.12
        let discriminant = max(0, vEff * vEff - 2 * g * rise)
        let airTime = (vEff + sqrt(discriminant)) / g
        let maxSafe = max(68, vx * airTime * 0.66)
        let gap = originX - prev.baseFrame.maxX
        if gap > maxSafe {
            originX = prev.baseFrame.maxX + floor(maxSafe / tile) * tile
        }
    }

    private func collapseRoofIsEligible(
        seqType: SequenceType,
        prev: SequenceChunk,
        originX: CGFloat,
        meters: Int,
        width: CGFloat,
        overdue: Bool
    ) -> Bool {
        guard seqType == .roof || seqType == .collapse else { return false }
        // Set pieces, galleries and the long split keep their own geometry.
        guard pendingSetPieceStep == nil, longSplitRemaining == 0 else { return false }
        // One ordinary roof between two towers. Past the spacing limit the tower may follow a
        // hallway or a special, but never another tower and never a gallery.
        guard curIndex - lastCollapseChunkIndex >= 2 else { return false }
        // A gallery roof never carries a tower. The plain roof after the gallery may, once the tower is due.
        guard prev.splitRoute == nil || overdue || meters >= nextCollapseDueMeters else { return false }
        if !overdue {
            guard prev.type == .roof else { return false }
        } else {
            guard prev.type != .collapse else { return false }
        }
        // Crossing banks, boats and the roof right after a crossing stay ordinary.
        guard prev.waterRects.isEmpty, !prev.isSetPieceBoat else { return false }
        if !overdue {
            guard prev.citySetPiece == nil else { return false }
        } else if prev.citySetPiece == .waterCrossing {
            return false
        }
        // Never on a road deck or in a district that still owes its traffic stretch. A traffic district
        // is 400 m long, so its plain roofs can still carry a tower once the road stretch is built.
        // The road itself and the roof leaving it stay ordinary. A plain roof elsewhere in the
        // district can still carry a tower; the road is built as its own chunks.
        // The road deck never gives way. The roof that leaves the road may, once a tower is due,
        // so a traffic district does not swallow the spacing window.
        guard activeEndlessPlan?.pattern != .trafficJam else { return false }
        if prev.isTrafficOverpass, !overdue { return false }
        // The boss is built on the first chunk that starts at the reserved X. A roof that starts
        // before that X is not the boss, even when the roof itself runs past the reservation.
        // Requiring the whole roof to end before the reservation threw that last roof away and
        // pushed the next tower past the boss, which opened gaps over 800 m.
        guard originX < nextBossWorldX else { return false }
        if prev.bossState != nil, !overdue { return false }
        // Wide enough to read. Height is handled by raising the roof when the tower is committed.
        guard width >= 160 else { return false }
        return true
    }

    // MARK: - Reachability-Safe Gap Math

    // Keep the original draw order, including detail rolls, for daily map compatibility.
    private func chosenVisualStyle(
        for seqType: SequenceType,
        district: CityDistrict,
        chunkIndex: Int
    ) -> ChunkVisualStyle {
        if pendingSetPieceStep != nil {
            // Set-piece collision is planned up front. Traffic art swaps in car tops, so a
            // stretch roof keeps its city's plain style instead.
            let primary = district.primaryStyle == .trafficOverpass ? district.secondaryStyle : district.primaryStyle
            return primary == .trafficOverpass ? .cityAccent : primary
        }
        if chunkIndex <= 0 {
            return .cityAccent
        }
        if chunkIndex == 1 {
            return generationMode == .endless && district.primaryStyle == .trafficOverpass ? .cityAccent : district.primaryStyle
        }
        if seqType == .roof {
            if generationMode == .endless, let plan = activeEndlessPlan {
                // The pattern decides traffic, not an independent art roll, so the route stays readable.
                if plan.pattern == .trafficJam {
                    return .trafficOverpass
                }
                // Traffic art changes collision (vehicles), so a clean planned roof must not pick it up.
                let primary = district.primaryStyle == .trafficOverpass ? district.secondaryStyle : district.primaryStyle
                let secondary = district.secondaryStyle == .trafficOverpass ? primary : district.secondaryStyle
                return rng.bool(chance: 0.70) ? primary : secondary
            }
            if rng.bool(chance: district.trafficChance) {
                return .trafficOverpass
            }
            return rng.bool(chance: 0.70) ? district.primaryStyle : district.secondaryStyle
        }
        if generationMode == .endless, district.primaryStyle == .trafficOverpass {
            return .cityAccent
        }
        if seqType == .collapse || seqType == .bomb || seqType == .leg || seqType == .boss {
            if district.primaryStyle == .trafficOverpass && seqType == .collapse {
                return district.secondaryStyle
            }
            return district.primaryStyle
        }
        return .cityAccent
    }

    private func setPieceWeight(for type: SequenceType) -> Double {
        switch type {
        case .hallway: return max(0, modifiers.weights.hallway)
        case .collapse: return max(0, modifiers.weights.collapse)
        case .bomb: return max(0, modifiers.weights.bomb)
        case .crane: return max(0, modifiers.weights.crane)
        case .billboard: return max(0, modifiers.weights.billboard)
        case .leg: return max(0, modifiers.weights.leg)
        case .boss: return 0
        case .roof: return 1.0
        }
    }

    private func pickWeightedSetPieceIndex() -> Int {
        let pattern = patternDirector.nextPattern()
        switch pattern.family {
        case .wideRoof, .slideOpen: return setPiecePool.firstIndex(of: .roof) ?? 0
        case .shortJump, .stepDown, .doubleCross: return setPiecePool.firstIndex(of: .collapse) ?? 0
        case .singleBeam, .doubleBeam: return setPiecePool.firstIndex(of: .hallway) ?? 0
        case .jumpSlide, .vehicleRhythm: return setPiecePool.firstIndex(of: .bomb) ?? 0
        case .billboard: return setPiecePool.firstIndex(of: .billboard) ?? 0
        case .crane: return setPiecePool.firstIndex(of: .crane) ?? 0
        case .leg: return setPiecePool.firstIndex(of: .leg) ?? 0
        }
        /*
        let weights = setPiecePool.map { setPieceWeight(for: $0) }
        let total = weights.reduce(0, +)
        guard total > 0 else {
            return rng.int(in: 0..<setPiecePool.count)
        }
        if weights.allSatisfy({ $0 == weights[0] }) {
            return rng.int(in: 0..<setPiecePool.count)
        }
        var roll = Double(rng.cgFloat(in: 0...1)) * total
        for (idx, w) in weights.enumerated() {
            if roll <= w {
                return idx
            }
            roll -= w
        }
        return setPiecePool.count - 1
        */
    }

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

        var leg = LegState(
            phase: .waiting,
            legBottomNode: legBottom,
            legTopNode: legTop,
            anchorX: anchorX,
            targetBottomY: frame.maxY - 2,
            velocityY: -1600,
            crushableNodes: crushableNodes
        )
        if stampInkEnabled {
            leg.ink = StampInkState()
            if generationMode == .endless {
                leg.ink?.route = SplitRoute(kind: .stamp, roof: frame, id: curIndex, root: root)
                legBottom.position.y = leg.targetBottomY + StampInkBonus.pressTravel
                legBottom.zPosition = 14
                legBottom.addChild(StampInkVisualBuilder.rejectPlate(at: CGPoint(x: 0, y: 17)))
            }
        }
        return leg
    }

    /// Arms, opens, and resolves the optional wet-ink imprint on a stamp roof.
    /// Split roofs raise the press on approach; legacy imprints must clear the crush zone first.
    private func advanceStampInk(
        leg: inout LegState,
        chunk: SequenceChunk,
        dt: TimeInterval,
        playerRect: CGRect,
        playerX: CGFloat,
        playerVelocityX: CGFloat,
        sliding: Bool,
        dashing: Bool,
        groundedFeetY: CGFloat?,
        events: inout [LevelEvent]
    ) {
        guard var ink = leg.ink else { return }
        defer { leg.ink = ink }

        switch ink.phase {
        case .waiting:
            guard leg.phase == .stomped else { return }
            guard let plan = StampInkBonus.plan(roof: chunk.baseFrame, anchorX: leg.anchorX) else {
                ink.phase = .expired
                return
            }
            ink.plan = plan
            ink.phase = .settling
            ink.settleTimer = 0
            if ink.route != nil {
                // Dry seal belongs to the roof, independent of either reward's lifetime.
                let seal = StampInkVisualBuilder.rejectPlate(at: CGPoint(x: leg.anchorX, y: chunk.baseFrame.maxY + 13))
                seal.setScale(0.75)
                seal.zPosition = 9
                chunk.rootNode.addChild(seal)
            }
            let preview = StampInkVisualBuilder.makePreview(plan: plan, theme: theme)
            chunk.rootNode.addChild(preview)
            ink.previewNode = preview

        case .settling:
            ink.settleTimer += dt
            guard let plan = ink.plan else { return }
            if let route = ink.route {
                let lift = route.lift
                leg.legBottomNode.position.y = leg.targetBottomY + StampInkBonus.pressTravel * lift * lift * (3 - 2 * lift)
                guard route.isOpen else { return }
                events.append(.stampRaised)
                route.beginStampCycle(seed: currentSeed, meters: max(0, Int((chunk.baseFrame.minX / 10).rounded())))
                let warning = StampWarningVisuals.make(anchorX: leg.anchorX, roofY: chunk.baseFrame.maxY)
                chunk.rootNode.addChild(warning)
            } else {
                guard ink.settleTimer >= StampInkBonus.settleDuration else { return }
            }
            // Legacy imprints may only open once the runner is outside the crush zone.
            guard ink.route != nil || !StampInkBonus.runnerThreatened(
                playerX: playerX,
                playerHalfWidth: playerRect.width * 0.5,
                playerSpeedX: playerVelocityX,
                anchorX: leg.anchorX
            ) else { return }
            ink.previewNode?.removeFromParent()
            ink.previewNode = nil
            // Open only if the runner, at their current speed, still has time to choose the slide or dash.
            guard StampInkBonus.isReachable(
                plan: plan,
                playerX: playerX,
                playerSpeedX: playerVelocityX
            ) else {
                ink.phase = .expired
                return
            }
            let imprint = StampInkVisualBuilder.makeImprint(plan: plan, theme: theme)
            chunk.rootNode.addChild(imprint)
            ink.imprintNode = imprint
            ink.phase = .open
            ink.crushLifted = true
            if ink.route == nil {
                leg.legBottomNode.isHidden = true
                leg.legTopNode.isHidden = true
            }

        case .open:
            guard let plan = ink.plan else {
                ink.phase = .expired
                return
            }
            if let route = ink.route, let feet = groundedFeetY,
               abs(feet - route.deck.maxY) < 0.5, playerRect.maxX > route.deck.minX,
               playerRect.minX < route.deck.maxX {
                ink.phase = .claimed
                route.closeReward()
                ink.imprintNode?.removeFromParent()
                ink.imprintNode = nil
                events.append(.collectibleCollected(value: 10, at: CGPoint(x: playerX, y: feet + 12)))
                return
            }
            if StampInkBonus.collects(plan: plan, playerRect: playerRect, sliding: sliding, dashing: dashing) {
                ink.phase = .claimed
                ink.route?.closeReward()
                if let node = ink.imprintNode {
                    StampInkVisualBuilder.playClaim(node)
                }
                ink.imprintNode = nil
                events.append(.stampInkCollected(at: CGPoint(x: plan.rect.midX, y: plan.rect.minY + 8)))
                return
            }
            // Passed it, or left the roof, without sliding or dashing. No penalty. The dry
            // imprint stays painted on the roof until the chunk scrolls off and is recycled.
            if playerRect.minX > plan.rect.maxX || playerX > chunk.baseFrame.maxX + 24 {
                ink.phase = .expired
            }

        case .claimed, .expired:
            break
        }
    }

    /// Spins six office-prop gibs outward from a smashed low obstacle.
    private func spawnOfficeDebrisBurst(
        at origin: CGPoint,
        playerVelocityX: CGFloat,
        into chunk: SequenceChunk
    ) {
        let frames: [SKTexture]
        if AssetManifest.shared.hasImage(named: "demo_gibs") {
            frames = AssetManifest.shared.sliceHorizontalSheet(
                named: "demo_gibs",
                frameWidth: 10,
                frameHeight: 10
            )
        } else {
            frames = []
        }
        let fallbackColors: [UIColor] = [
            UIColor(white: 0.82, alpha: 1),
            UIColor(red: 0.72, green: 0.55, blue: 0.32, alpha: 1),
            UIColor(red: 0.28, green: 0.32, blue: 0.38, alpha: 1),
            UIColor(red: 0.55, green: 0.22, blue: 0.18, alpha: 1)
        ]

        for i in 0..<6 {
            let sprite: SKSpriteNode
            if let tex = frames.isEmpty ? nil : frames[i % frames.count] {
                sprite = SKSpriteNode(texture: tex, size: CGSize(width: 10, height: 10))
            } else {
                sprite = SKSpriteNode(
                    color: fallbackColors[i % fallbackColors.count],
                    size: CGSize(width: 6, height: 5)
                )
            }
            sprite.position = origin
            sprite.zPosition = 21
            foregroundLayer.addChild(sprite)
            chunk.detachedNodes.append(sprite)

            let angle = CGFloat(i) / 6.0 * (.pi * 2) + rng.cgFloat(in: -0.25...0.25)
            let speed = rng.cgFloat(in: 90...210)
            let vx = cos(angle) * speed + max(40, playerVelocityX * 0.18)
            let vy = sin(angle) * speed + rng.cgFloat(in: 40...140)
            runSmashParticle(
                sprite,
                vx: vx,
                vy: vy,
                gravity: -620,
                angularVelocity: rng.cgFloat(in: -16...16),
                lifetime: Double(rng.cgFloat(in: 0.7...1.05))
            )
        }
    }

    /// Tube-shatter burst for a smashed overhead fluorescent housing.
    private func spawnTubeShatterBurst(
        at origin: CGPoint,
        playerVelocityX: CGFloat,
        into chunk: SequenceChunk
    ) {
        let flash = SKSpriteNode(color: .white, size: CGSize(width: 72, height: 22))
        flash.position = origin
        flash.zPosition = 24
        flash.blendMode = .add
        foregroundLayer.addChild(flash)
        chunk.detachedNodes.append(flash)
        flash.run(SKAction.sequence([
            SKAction.group([
                SKAction.fadeOut(withDuration: 0.12),
                SKAction.scale(to: 1.35, duration: 0.12)
            ]),
            SKAction.removeFromParent()
        ]))

        let shards = AssetManifest.shared.hasImage(named: "glass")
            ? AssetManifest.shared.glassShards
            : []
        for i in 0..<8 {
            let sprite: SKSpriteNode
            if !shards.isEmpty {
                sprite = SKSpriteNode(texture: shards[i % shards.count], size: CGSize(width: 8, height: 8))
            } else {
                let tint: UIColor = (i % 2 == 0)
                    ? UIColor(white: 0.96, alpha: 1)
                    : UIColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 1)
                sprite = SKSpriteNode(color: tint, size: CGSize(width: 5, height: 3))
            }
            sprite.position = CGPoint(
                x: origin.x + rng.cgFloat(in: -8...8),
                y: origin.y + rng.cgFloat(in: -4...6)
            )
            sprite.zPosition = 22
            foregroundLayer.addChild(sprite)
            chunk.detachedNodes.append(sprite)

            let vx = max(80, playerVelocityX) * rng.cgFloat(in: 0.35...1.05) + rng.cgFloat(in: 20...90)
            let vy = rng.cgFloat(in: -40...70)
            runSmashParticle(
                sprite,
                vx: vx,
                vy: vy,
                gravity: -540,
                angularVelocity: rng.cgFloat(in: -14...14),
                lifetime: Double(rng.cgFloat(in: 0.55...0.9))
            )
        }

        let sparkColors: [UIColor] = [
            UIColor(red: 1.0, green: 0.84, blue: 0.28, alpha: 1),
            UIColor(red: 0.45, green: 0.95, blue: 1.0, alpha: 1)
        ]
        for i in 0..<4 {
            let spark = SKSpriteNode(color: sparkColors[i % sparkColors.count], size: CGSize(width: 3, height: 3))
            spark.position = origin
            spark.zPosition = 23
            spark.blendMode = .add
            foregroundLayer.addChild(spark)
            chunk.detachedNodes.append(spark)
            runSmashParticle(
                spark,
                vx: rng.cgFloat(in: -40...160) + playerVelocityX * 0.12,
                vy: rng.cgFloat(in: 20...140),
                gravity: -380,
                angularVelocity: 0,
                lifetime: Double(rng.cgFloat(in: 0.22...0.4))
            )
        }
    }

    private func runSmashParticle(
        _ node: SKSpriteNode,
        vx: CGFloat,
        vy: CGFloat,
        gravity: CGFloat,
        angularVelocity: CGFloat,
        lifetime: TimeInterval
    ) {
        let t = CGFloat(lifetime)
        let dx = vx * t
        let totalDy = vy * t + 0.5 * gravity * t * t
        let rotate = SKAction.rotate(byAngle: angularVelocity * t, duration: lifetime)
        let fade = SKAction.sequence([
            SKAction.wait(forDuration: lifetime * 0.55),
            SKAction.fadeOut(withDuration: lifetime * 0.45)
        ])
        let move = SKAction.moveBy(x: dx, y: totalDy, duration: lifetime)
        move.timingMode = .easeIn
        node.run(SKAction.sequence([
            SKAction.group([move, rotate, fade]),
            SKAction.removeFromParent()
        ]))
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
        if let ink = chunk.legState?.ink {
            ink.previewNode?.removeAllActions()
            ink.previewNode?.removeFromParent()
            ink.imprintNode?.removeAllActions()
            ink.imprintNode?.removeFromParent()
        }
        chunk.rootNode.removeAllActions()
        chunk.rootNode.removeFromParent()
        for node in chunk.detachedNodes {
            node.removeAllActions()
            node.removeFromParent()
        }
        chunk.detachedNodes.removeAll()
    }
}
