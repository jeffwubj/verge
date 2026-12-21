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
        let tokyo = RoofCollectiblePlanner.itemIdentifier(city: .tokyo, kind: .food)
        let london = RoofCollectiblePlanner.itemIdentifier(city: .london, kind: .food)
        XCTAssertNotEqual(tokyo, london)
        let placement = RoofCollectiblePlanner.plan(seed: 7, chunkRect: CGRect(x: 0, y: -300, width: 400, height: 500), roofY: 180, obstacles: [], city: .tokyo, featured: true)
        XCTAssertEqual(placement?.itemIdentifier.hasPrefix("tokyo-"), true)
        XCTAssertEqual(placement?.value, 4)
    }

    func testPlacementAvoidsInflatedObstacleRects() {
        let obstacle = CGRect(x: 230, y: 190, width: 48, height: 28)
        let chunk = CGRect(x: 0, y: -300, width: 600, height: 500)
        var placed = 0
        for seed in 1...20 {
            guard let placement = RoofCollectiblePlanner.plan(seed: UInt64(seed), chunkRect: chunk, roofY: 180, obstacles: [obstacle], city: .beijing) else {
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

    @MainActor
    func testCollectionIsIdempotent() {
        let node = SKNode()
        var collectible = RoofCollectible(kind: .ticket, itemIdentifier: "tokyo-ticket", value: 1, worldRect: CGRect(x: 20, y: 20, width: 14, height: 14), node: node)
        let player = CGRect(x: 18, y: 18, width: 20, height: 20)
        XCTAssertEqual(RoofCollectiblePlanner.collect(&collectible, playerRect: player), 1)
        XCTAssertNil(RoofCollectiblePlanner.collect(&collectible, playerRect: player))
        XCTAssertTrue(collectible.collected)
        XCTAssertTrue(node.isHidden)
    }
}
