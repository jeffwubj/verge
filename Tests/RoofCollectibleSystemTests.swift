import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

final class RoofCollectibleSystemTests: XCTestCase {
    func testPlacementIsDeterministicForSeed() {
        let chunk = CGRect(x: 100, y: -300, width: 420, height: 500)
        let first = RoofCollectiblePlanner.plan(seed: 42, chunkRect: chunk, roofY: 200, obstacles: [], city: .tokyo)
        let second = RoofCollectiblePlanner.plan(seed: 42, chunkRect: chunk, roofY: 200, obstacles: [], city: .tokyo)
        XCTAssertEqual(first, second)
        XCTAssertNotNil(first)
    }

    func testCityItemSelectionUsesActiveCityAndFeaturedValue() {
        let tokyo = RoofCollectiblePlanner.itemIdentifier(city: .tokyo, kind: .money)
        let london = RoofCollectiblePlanner.itemIdentifier(city: .london, kind: .money)
        XCTAssertNotEqual(tokyo, london)
        let placement = RoofCollectiblePlanner.plan(seed: 7, chunkRect: CGRect(x: 0, y: -300, width: 400, height: 500), roofY: 200, obstacles: [], city: .tokyo, featured: true)
        XCTAssertEqual(placement?.itemIdentifier.hasPrefix("tokyo-"), true)
        XCTAssertEqual(placement?.value, 4)
    }

    func testPlacementAvoidsInflatedObstacleRects() {
        let obstacle = CGRect(x: 230, y: 190, width: 48, height: 28)
        let chunk = CGRect(x: 0, y: -300, width: 600, height: 500)
        var placed = 0
        for seed in 1...20 {
            guard let placement = RoofCollectiblePlanner.plan(seed: UInt64(seed), chunkRect: chunk, roofY: 200, obstacles: [obstacle], city: .beijing) else {
                XCTFail("seed \(seed) should still place a pickup beside the obstacle")
                continue
            }
            placed += 1
            XCTAssertFalse(obstacle.insetBy(dx: 12, dy: 8).intersects(placement.rect))
            let lane = chunk.insetBy(dx: 44, dy: 0)
            XCTAssertGreaterThanOrEqual(placement.rect.minX, lane.minX)
            XCTAssertLessThanOrEqual(placement.rect.maxX, lane.maxX)
        }
        XCTAssertEqual(placed, 20)
    }

    func testPlacementSitsOnRoofWithGroundRunnerOverlap() {
        let chunk = CGRect(x: 0, y: -300, width: 420, height: 500)
        let placement = RoofCollectiblePlanner.plan(seed: 41, chunkRect: chunk, roofY: 200, obstacles: [], city: .tokyo)
        XCTAssertEqual(placement?.rect.minY, 202)
        XCTAssertNotNil(placement)
        if let placement {
            let runner = CGRect(x: placement.rect.midX - 8, y: 200, width: 16, height: 18)
            XCTAssertTrue(runner.intersects(placement.rect))
        }
    }

    func testDenseOrUnsafeSurfaceHasNoPickup() {
        let chunk = CGRect(x: 0, y: -300, width: 600, height: 500)
        let series = [
            CGRect(x: 160, y: 200, width: 24, height: 24),
            CGRect(x: 280, y: 200, width: 24, height: 24)
        ]
        XCTAssertNil(RoofCollectiblePlanner.plan(seed: 8, chunkRect: chunk, roofY: 200, obstacles: series, city: .london))
        XCTAssertNil(RoofCollectiblePlanner.plan(seed: 8, chunkRect: chunk, roofY: 220, obstacles: [], city: .london))
        XCTAssertNil(RoofCollectiblePlanner.plan(seed: 8, chunkRect: CGRect(x: 0, y: -300, width: 270, height: 500), roofY: 200, obstacles: [], city: .london))
    }

    func testFlightRewardMovesOutOfFacadeOrSkipsBlockedColumn() {
        let wall = CGRect(x: 80, y: -280, width: 40, height: 500)
        let safe = FlightRewardPlacement.safeY(
            atX: 100, preferredY: 180, minY: 86, maxY: 258,
            solids: [wall], obstacles: []
        )
        XCTAssertNotNil(safe)
        XCTAssertGreaterThanOrEqual(safe ?? 0, 230)
        let blocked = FlightRewardPlacement.safeY(
            atX: 100, preferredY: 180, minY: 86, maxY: 258,
            solids: [CGRect(x: 80, y: 0, width: 40, height: 300)], obstacles: []
        )
        XCTAssertNil(blocked)
    }

    @MainActor
    func testDollarPickupHasNoRingAndStaysSmall() {
        let node = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 20, y: 209))
        XCTAssertNil(node.childNode(withName: "reward.halo"))
        XCTAssertNil(node.childNode(withName: "reward.groundGlow"))
        let icon = node.childNode(withName: "reward.icon") as? SKSpriteNode
        XCTAssertEqual(icon?.size, dollarIconSize)
        XCTAssertLessThanOrEqual(icon?.size.width ?? 99, 16)
    }

    @MainActor
    func testAbilityPickupKeepsItsMarker() {
        let node = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 20, y: 209), style: .ability)
        XCTAssertNotNil(node.childNode(withName: "reward.halo"))
        XCTAssertNotNil(node.childNode(withName: "reward.groundGlow"))
    }

    @MainActor
    func testCollectionIsIdempotent() {
        let node = SKNode()
        var collectible = RoofCollectible(kind: .money, itemIdentifier: "tokyo-money", value: 1, worldRect: CGRect(x: 20, y: 20, width: 14, height: 14), node: node)
        let player = CGRect(x: 18, y: 18, width: 20, height: 20)
        XCTAssertEqual(RoofCollectiblePlanner.collect(&collectible, playerRect: player), 1)
        XCTAssertNil(RoofCollectiblePlanner.collect(&collectible, playerRect: player))
        XCTAssertTrue(collectible.collected)
        XCTAssertTrue(node.isHidden)
    }

    func testFlightStreamEntersBeyondZoomedEdgeAndCanBeFlown() {
        for width: CGFloat in [480, 696, 800] {
            let runner = PlayerController(startPosition: CGPoint(x: 0, y: 109))
            runner.addEnergy(1)
            let floor = CGRect(x: -100, y: -300, width: 3000, height: 400)
            let dt = 1.0 / 30
            var targets: [CGPoint] = []
            var collected = 0
            for frame in 0..<90 {
                let before = runner.hitbox
                let goal = collected < targets.count ? targets[collected].y : GameConfig.flightCruiseY
                let held = runner.position.y + runner.velocity.y * 0.06 < goal
                _ = runner.advance(dt: dt, input: PlayerInput(jumpHeld: held, flightJustPressed: frame == 0),
                                   solidRects: [floor], isNearTakeoffEdge: false)
                if !runner.isFlying { break }
                if frame % 4 == 0 {
                    let camera = ViewportCamera.targetCameraX(playerX: runner.position.x, viewportWidth: width, safeLeftInset: 30)
                    let zoom = ViewportCamera.targetZoom(velocityX: runner.velocity.x, isFlying: true, dashZoomPunch: 0)
                    let edge = camera + width * zoom / 2
                    if let point = FlightRewardPlacement.next(player: runner.position, velocity: runner.velocity,
                        remaining: runner.flightTimer, rightEdge: edge, previous: targets.last, solids: [floor], blockers: []) {
                        XCTAssertGreaterThan(point.x - 24, edge)
                        if let last = targets.last { XCTAssertGreaterThanOrEqual(point.x - last.x, 56) }
                        targets.append(point)
                    }
                }
                if collected < targets.count {
                    let point = targets[collected]
                    let target = CGRect(x: point.x - 12, y: point.y - 14, width: 24, height: 28)
                    if PickupContact.intersects(target, from: before, to: runner.hitbox) { collected += 1 }
                }
            }
            XCTAssertGreaterThanOrEqual(targets.count, 5)
            XCTAssertEqual(collected, targets.count)
        }
    }

    func testFlightSkipsLateCrowdedAndInaccessibleColumns() {
        func plan(_ solids: [CGRect] = [], remaining: Double = 2, prior: CGPoint? = nil) -> CGPoint? {
            FlightRewardPlacement.next(player: CGPoint(x: 0, y: 140), velocity: CGPoint(x: 520, y: -200),
                remaining: remaining, rightEdge: 600, previous: prior, solids: solids, blockers: [])
        }
        XCTAssertNil(plan(remaining: 1.2))
        XCTAssertNil(plan(prior: CGPoint(x: 595, y: 220)))
        XCTAssertNil(plan([CGRect(x: 230, y: -300, width: 20, height: 600)]))
        let ceiling = CGRect(x: 40, y: 176, width: 700, height: 300)
        let floor = CGRect(x: 40, y: -100, width: 700, height: 220)
        let y = plan([floor, ceiling])?.y ?? 0
        XCTAssertGreaterThanOrEqual(y, 130)
        XCTAssertLessThanOrEqual(y, 163)
        XCTAssertNil(plan([ceiling, floor.offsetBy(dx: 0, dy: 42)]))
    }

    func testFlightFastTakeoffAndWallAfterPreviousReward() throws {
        let fast = try XCTUnwrap(FlightRewardPlacement.next(player: CGPoint(x: 0, y: 180),
            velocity: CGPoint(x: 1000, y: 0), remaining: GameConfig.flightDuration,
            rightEdge: 440, previous: nil, solids: [], blockers: []))
        XCTAssertEqual(fast.y, GameConfig.flightCruiseY, accuracy: 2)
        let wall = CGRect(x: 580, y: -200, width: 10, height: 445)
        XCTAssertNil(FlightRewardPlacement.next(player: CGPoint(x: 0, y: 140), velocity: CGPoint(x: 720, y: 0),
            remaining: 2, rightEdge: 610, previous: CGPoint(x: 560, y: 180), solids: [wall], blockers: []))
    }

    func testSweptPickupDoesNotPayForEmptyDiagonalCorners() {
        let start = CGRect(x: 0, y: 0, width: 16, height: 18)
        let end = start.offsetBy(dx: 60, dy: 60)
        let hit = CGRect(x: 32, y: 32, width: 14, height: 14)
        XCTAssertTrue(PickupContact.intersects(hit, from: start, to: end))
        XCTAssertFalse(PickupContact.intersects(hit.offsetBy(dx: 30, dy: -30), from: start, to: end))
    }
}

/// Roof dollars and the city ability item must stay where they are drawn, and a runner
/// whose body crosses the drawn item must collect it. Covers magnet, jump, slide, dash,
/// and split-route roofs.
@MainActor
final class RoofPickupPersistenceTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private enum Style: String, CaseIterable { case run, jump, slide, dash, split, magnet }

    func testPickupsStayDrawnAndCollectWhenTheBodyCrossesThem() throws {
        var checked = 0
        var collected = 0
        for city in [GameCity.beijing, .tokyo, .london] {
            for seed: UInt64 in [2, 5, 9] {
                for style in Style.allCases {
                    let result = try simulate(city: city, seed: seed, style: style)
                    checked += result.seen
                    collected += result.collected
                    XCTAssertEqual(result.hiddenEarly, 0, "\(city) \(seed) \(style): pickup hidden before collection")
                    XCTAssertEqual(result.drifted, 0, "\(city) \(seed) \(style): drawn position left the hitbox")
                    XCTAssertEqual(result.missedOverlap, 0, "\(city) \(seed) \(style): body crossed a drawn pickup without collecting")
                    XCTAssertEqual(result.vanishedAhead, 0, "\(city) \(seed) \(style): pickup left the scene before the runner passed")
                }
            }
        }
        XCTAssertGreaterThan(checked, 40, "simulation never saw enough pickups")
        XCTAssertGreaterThan(collected, 10, "simulation never collected enough pickups")
    }

    func testRoofPickupsStayOnStillRoofs() {
        // Magnet writes the dollar node in world space. That stays aligned only while the
        // chunk root stays at the origin, which is true for every roof that carries a pickup.
        let world = SKNode(), foreground = SKNode()
        let theme = GameTheme.day.palette
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
        builder.stampInkEnabled = true
        var stillWithPickup = 0
        for seed: UInt64 in 1...4 {
            builder.reset(theme: theme, seed: seed, modifiers: .combine(city: .beijing, theme: .day), mode: .endless)
            var probe: CGFloat = 40
            var seen = Set<Int>()
            for _ in 0..<2_000 {
                _ = builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: 200), playerVelocityX: 360,
                                   isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 460)
                for chunk in builder.chunks where seen.insert(chunk.index).inserted {
                    if chunk.collapseState != nil || chunk.deckMotion != nil {
                        XCTAssertTrue(chunk.collectibles.isEmpty, "moving roof \(chunk.index) carried a pickup")
                    } else if !chunk.collectibles.isEmpty {
                        stillWithPickup += 1
                        XCTAssertEqual(chunk.rootNode.position.x, 0, accuracy: 0.01)
                        XCTAssertEqual(chunk.rootNode.position.y, 0, accuracy: 0.01)
                    }
                }
                probe += 36
                if probe > 16_000 { break }
            }
        }
        XCTAssertGreaterThan(stillWithPickup, 8)
    }

    func testMagnetPullKeepsTheDrawnDollarOnItsHitboxAndCollectsIt() throws {
        let world = SKNode(), foreground = SKNode()
        let theme = GameTheme.day.palette
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
        builder.reset(theme: theme, seed: 2, modifiers: .combine(city: .beijing, theme: .day), mode: .endless)
        var probe: CGFloat = 40
        var target: (chunk: Int, id: UUID)?
        for _ in 0..<400 where target == nil {
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: 160), playerVelocityX: 280,
                               isPlayerDashing: false, cameraLeftX: probe - 200, cameraRightX: probe + 500)
            if let chunk = builder.chunks.first(where: { $0.collectibles.contains { $0.kind == .money && !$0.collected } }),
               let item = chunk.collectibles.first(where: { $0.kind == .money }) {
                target = (chunk.index, item.id)
            }
            probe += 180
        }
        let found = try XCTUnwrap(target)
        let chunk = try XCTUnwrap(builder.chunks.first { $0.index == found.chunk })
        let item = try XCTUnwrap(chunk.collectibles.first { $0.id == found.id })
        // Stand just inside magnet range, below the dollar, and pull without moving.
        let stand = CGPoint(x: item.worldRect.midX - 90, y: item.worldRect.midY - 20)
        var collected = false
        for _ in 0..<40 {
            builder.pullDollars(toward: stand, dt: dt)
            let live = builder.chunks.flatMap(\.collectibles).first { $0.id == found.id }
            let current = try XCTUnwrap(live)
            XCTAssertEqual(current.node.position.x, current.worldRect.midX, accuracy: 0.6)
            XCTAssertEqual(current.node.position.y, current.worldRect.midY, accuracy: 0.6)
            let events = builder.update(dt: dt, playerPosition: stand, playerVelocityX: 0, isPlayerDashing: false,
                                        cameraLeftX: stand.x - 200, cameraRightX: stand.x + 400,
                                        previousPickupRect: CGRect(x: stand.x - 8, y: stand.y - 9, width: 16, height: 18))
            if events.contains(where: { if case .collectibleCollected = $0 { return true }; return false }) {
                collected = true
                break
            }
        }
        XCTAssertTrue(collected, "a magnetized dollar that reaches the runner must pay")
        XCTAssertTrue(builder.chunks.flatMap(\.collectibles).first { $0.id == found.id }?.node.isHidden ?? true)
    }

    private struct Sweep {
        var seen = 0
        var collected = 0
        var hiddenEarly = 0
        var drifted = 0
        var missedOverlap = 0
        var vanishedAhead = 0
    }

    private func simulate(city: GameCity, seed: UInt64, style: Style) throws -> Sweep {
        let world = SKNode()
        let foreground = SKNode()
        let theme = GameTheme.day.palette
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
        builder.stampInkEnabled = true
        builder.reset(theme: theme, seed: seed, modifiers: .combine(city: city, theme: .day), mode: .endless)
        let runner = PlayerController(startPosition: builder.startingPlayerPosition)
        runner.endlessPacingEnabled = true
        runner.modifiers = builder.modifiers
        if style == .dash || style == .magnet { runner.addEnergy(1) }

        var sweep = Sweep()
        var known: [UUID: (rect: CGRect, node: SKNode)] = [:]
        var jumpHold = 0
        var frames = 0
        let limit = 60 * 18
        while frames < limit && !runner.isDead && runner.position.x < 14_000 {
            frames += 1
            if style == .magnet {
                builder.pullDollars(toward: runner.position, dt: dt)
            }
            let x = runner.position.x
            runner.splitRoute = builder.splitRoute(nearX: x)
            let nearEdge = builder.isPlayerNearTakeoffEdge(playerX: x, playerBottomY: runner.hitbox.minY)
            let roof = builder.chunks.first { x >= $0.frame.minX - 2 && x <= $0.frame.maxX + 2 }
            let obstacleAhead = builder.chunks.contains { chunk in
                chunk.obstacles.contains { !$0.triggered && $0.rect.minX > x && $0.rect.minX < x + 80 }
            }
            // Every style jumps the gaps. Jump and split styles also leave the roof early so
            // pickups are passed in the air, and split style takes an open upper deck.
            let route = runner.splitRoute
            let takeRoute = style == .split && route?.isOpen == true && x > (route?.deck.minX ?? .greatestFiniteMagnitude) - 64
            // Jump style also hops on clear roof so some pickups are passed in the air.
            let airJump = style == .jump && runner.isOnFloor && !nearEdge && frames % 41 == 0
            if runner.isOnFloor && (nearEdge || takeRoute || airJump) { jumpHold = 12 }
            let jump = jumpHold == 12
            jumpHold = max(0, jumpHold - 1)
            let slide = (style == .slide || style == .run) && obstacleAhead && !nearEdge
            let dash = style == .dash && runner.isDashReady && obstacleAhead
            if style == .dash || style == .magnet { runner.addEnergy(1) }
            let previous = runner.hitbox
            runner.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: jumpHold > 0, jumpJustPressed: jump,
                                   slideHeld: slide, slideJustPressed: slide && !runner.isSliding,
                                   dashJustPressed: dash),
                solidRects: builder.solidRects(nearX: runner.position.x),
                isNearTakeoffEdge: nearEdge
            )
            let events = builder.update(
                dt: dt,
                playerPosition: runner.position,
                playerVelocityX: runner.velocity.x,
                isPlayerDashing: runner.isDashing,
                isPlayerSliding: runner.isSliding,
                cameraLeftX: runner.position.x - 280,
                cameraRightX: runner.position.x + 460,
                previousPickupRect: previous,
                groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil
            )
            let paid = events.filter {
                if case .collectibleCollected = $0 { return true }
                if case .abilityCollected = $0 { return true }
                return false
            }.count
            sweep.collected += paid

            var live = Set<UUID>()
            for chunk in builder.chunks {
                for item in chunk.collectibles {
                    live.insert(item.id)
                    if known[item.id] == nil {
                        known[item.id] = (item.worldRect, item.node)
                        sweep.seen += 1
                    }
                    let drawn = sceneCenter(item.node)
                    if abs(drawn.x - item.worldRect.midX) > 1.5 || abs(drawn.y - item.worldRect.midY) > 1.5 {
                        sweep.drifted += 1
                    }
                    if item.collected {
                        if !item.node.isHidden { sweep.hiddenEarly += 1 }
                        continue
                    }
                    if item.node.isHidden || item.node.parent == nil {
                        sweep.hiddenEarly += 1
                    }
                    let drawnRect = CGRect(x: drawn.x - item.worldRect.width / 2, y: drawn.y - item.worldRect.height / 2,
                                           width: item.worldRect.width, height: item.worldRect.height)
                    if PickupContact.intersects(drawnRect, from: previous, to: runner.hitbox) {
                        sweep.missedOverlap += 1
                    }
                }
            }
            for (id, record) in known where !live.contains(id) {
                // A collected pickup stays in the chunk until the roof is recycled, well behind the runner.
                if record.rect.midX > runner.position.x - 40, record.node.parent != nil || record.rect.midX > runner.position.x {
                    sweep.vanishedAhead += 1
                }
                known[id] = nil
            }
        }
        return sweep
    }

    private func sceneCenter(_ node: SKNode) -> CGPoint {
        var point = node.position
        var parent = node.parent
        while let current = parent {
            point.x += current.position.x
            point.y += current.position.y
            parent = current.parent
        }
        return point
    }
}
