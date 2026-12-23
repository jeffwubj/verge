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
