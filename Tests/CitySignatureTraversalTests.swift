import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CitySignatureTraversalTests: XCTestCase {
    private var heldNodes: [SKNode] = []
    private let floor = CGRect(x: -100, y: -100, width: 3_000, height: 100)

    private func course() -> [SequenceChunk] {
        let slab = CGRect(x: 500, y: -100, width: 550, height: 100)
        return [SequenceChunk(type: .roof, index: 2, frame: slab, rootNode: SKNode(),
                              solidRects: [slab], takeoffEdge: TakeoffEdge(x: slab.maxX, y: 0))]
    }

    func testAllNineGestureLaunchesAndMissedRoofPaths() throws {
        for city in GameCity.allCases {
            let chunks = course()
            let system = CitySignatureTraversal()
            let runner = PlayerController(startPosition: CGPoint(x: 400, y: GameConfig.playerHeight / 2))
            runner.addEnergy(1)
            system.reset(city: city, mode: .endless, startX: 0)
            system.sync(chunks: chunks, cameraRight: 400, runner: runner,
                        nextBossX: .infinity, reserved: { _ in false })
            let offer = try XCTUnwrap(system.offer, "No offer for \(city)")
            XCTAssertEqual(offer.chunk, 2)
            XCTAssertLessThanOrEqual((offer.triggerX / 10), 80)
            while runner.position.x < offer.triggerX - 18 {
                runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            }
            var input = PlayerInput()
            switch CitySignatureTraversal.design(city).gesture {
            case .jump: input.jumpJustPressed = true; input.jumpHeld = true
            case .slide: input.slideJustPressed = true; input.slideHeld = true
            case .dash: input.dashJustPressed = true
            }
            runner.advance(dt: 1.0 / 60, input: input, solidRects: [floor], isNearTakeoffEdge: false)
            XCTAssertTrue(system.update(runner: runner, input: input, cameraRight: offer.triggerX + 200), "No launch for \(city)")
            XCTAssertGreaterThan(runner.velocity.y, 200)
            XCTAssertEqual(system.launchCount, 1)
            XCTAssertFalse(system.platforms(nearX: offer.deck.midX).isEmpty)
            for _ in 0..<100 where runner.position.x < offer.deck.maxX + 25 {
                runner.setCityPlatforms(system.platforms(nearX: runner.position.x))
                runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            }
            XCTAssertFalse(runner.isDead, "Unsafe route for \(city)")
            XCTAssertGreaterThanOrEqual(runner.position.x, offer.deck.minX)

            let missed = CitySignatureTraversal()
            let missRunner = PlayerController(startPosition: CGPoint(x: 400, y: GameConfig.playerHeight / 2))
            missed.reset(city: city, mode: .endless, startX: 0)
            missed.sync(chunks: course(), cameraRight: 400, runner: missRunner,
                        nextBossX: .infinity, reserved: { _ in false })
            for _ in 0..<220 where missRunner.position.x < offer.triggerX + 65 {
                missRunner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
                _ = missed.update(runner: missRunner, input: PlayerInput(), cameraRight: offer.triggerX + 200)
            }
            XCTAssertEqual(missed.missCount, 1, "Miss path for \(city)")
            XCTAssertEqual(missed.platforms(nearX: offer.deck.midX).count, 1)
            XCTAssertFalse(missRunner.isDead)
            XCTAssertLessThan(missRunner.hitbox.minY, offer.deck.minY)
        }
    }

    func testActualGeneratedFirstOfferForEveryCity() throws {
        for city in GameCity.allCases {
            let world = SKNode()
            let foreground = SKNode()
            heldNodes += [world, foreground]
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
            builder.reset(theme: GameTheme.day.palette, seed: 0xC17A,
                          modifiers: RunModifiers.combine(city: city, theme: .day), mode: .endless)
            let runner = PlayerController(startPosition: builder.startingPlayerPosition)
            let system = CitySignatureTraversal()
            system.reset(city: city, mode: .endless, startX: runner.startX)
            for right in stride(from: CGFloat(400), through: CGFloat(3_400), by: 100) where system.offer == nil {
                _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: right - 320, y: runner.position.y),
                                   playerVelocityX: 220, isPlayerDashing: false,
                                   cameraLeftX: right - 650, cameraRightX: right)
                system.sync(chunks: builder.chunks, cameraRight: right, runner: runner,
                            nextBossX: builder.nextBossWorldX, reserved: { _ in false })
            }
            let offer = try XCTUnwrap(system.offer, "No generated route for \(city)")
            system.sync(chunks: builder.chunks, cameraRight: offer.triggerX, runner: runner,
                        nextBossX: builder.nextBossWorldX, reserved: { _ in false })
            let first = try XCTUnwrap(system.firstSeenMeters)
            print("CITY_ROUTE_FIRST \(city.rawValue) \(first)m chunk=\(offer.chunk)")
            XCTAssertLessThanOrEqual(first, 340, "Late first route for \(city)")
            XCTAssertEqual(offer.city, city)
        }
    }

    func testDailyIsolationAndResetCleanup() {
        let chunks = course()
        let runner = PlayerController(startPosition: CGPoint(x: 400, y: 9))
        let system = CitySignatureTraversal()
        system.reset(city: .tokyo, mode: .daily(dateKey: "2026-12-22"), startX: 0)
        system.sync(chunks: chunks, cameraRight: 400, runner: runner,
                    nextBossX: .infinity, reserved: { _ in false })
        XCTAssertNil(system.offer)
        system.reset(city: .tokyo, mode: .endless, startX: 0)
        system.sync(chunks: chunks, cameraRight: 400, runner: runner,
                    nextBossX: .infinity, reserved: { _ in false })
        XCTAssertNotNil(system.offer)
        system.clear()
        XCTAssertNil(system.offer)
        XCTAssertNil(chunks[0].rootNode.childNode(withName: "citySignature.tokyo"))
    }
}
