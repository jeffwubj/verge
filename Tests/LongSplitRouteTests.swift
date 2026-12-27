import SpriteKit
import UIKit
import XCTest
@testable import Verge

@MainActor
final class LongSplitRouteTests: XCTestCase {
    private var retainedNodes: [SKNode] = []

    private func build(city: GameCity, seed: UInt64, mode: LevelGenerationMode = .endless) -> LevelBuilder {
        let world = SKNode(), front = SKNode()
        retainedNodes = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                      modifiers: RunModifiers.combine(city: city, theme: city.recommendedTheme), mode: mode)
        _ = builder.update(dt: 1/60, playerPosition: .zero, playerVelocityX: 450,
                           isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 24_000)
        return builder
    }

    private func longRoutes(_ builder: LevelBuilder) -> [SplitRoute] {
        var seen = Set<ObjectIdentifier>()
        return builder.chunks.compactMap(\.splitRoute).filter {
            $0.deck.width > 1_000 && seen.insert(ObjectIdentifier($0)).inserted
        }.filter { route in builder.chunks.filter { $0.splitRoute === route }.count == 4 }
    }

    private func firstLongBuild(city: GameCity) throws -> (LevelBuilder, UInt64) {
        for seed in UInt64(1)...12 {
            let builder = build(city: city, seed: seed)
            if !longRoutes(builder).isEmpty { return (builder, seed) }
        }
        throw XCTSkip("No long route in sampled seeds for \(city)")
    }

    func testNineCitiesManySeedsHaveReservedContinuousLongRoutes() throws {
        var count = 0
        for city in GameCity.allCases {
            for seed in UInt64(1)...12 {
                let builder = build(city: city, seed: seed)
                for route in longRoutes(builder) {
                    count += 1
                    let meters = route.deck.width / 10
                    XCTAssertGreaterThanOrEqual(meters, 100)
                    XCTAssertLessThanOrEqual(meters, 300)
                    let roofs = builder.chunks.filter { $0.splitRoute === route }
                    XCTAssertEqual(roofs.count, 4)
                    XCTAssertTrue(roofs.allSatisfy { $0.type == .roof && !$0.isTrafficOverpass })
                    XCTAssertTrue(roofs.dropFirst().allSatisfy { $0.collectibles.isEmpty })
                    XCTAssertEqual(roofs.dropFirst().flatMap(\.obstacles).filter { $0.kind == .low }.count, 2)
                    XCTAssertEqual(roofs[1].obstacles.count, 1)
                    XCTAssertTrue(roofs[3].obstacles.isEmpty)
                    XCTAssertGreaterThan(roofs.last!.frame.maxX - route.deck.maxX, 100)
                    XCTAssertTrue(roofs.last!.frame.contains(CGPoint(x: route.deck.maxX, y: roofs.last!.frame.maxY - 1)))
                    XCTAssertNotNil(builder.splitRoute(nearX: roofs[1].frame.minX - 20))
                }
            }
            XCTAssertTrue(build(city: city, seed: 1, mode: .legacy).chunks.allSatisfy { $0.splitRoute == nil })
        }
        XCTAssertGreaterThan(count, 20)
    }

    func testActualControllerCanTakeBothRoutesAndMerge() throws {
        let (builder, _) = try firstLongBuild(city: .tokyo)
        let route = try XCTUnwrap(longRoutes(builder).first)
        let roofs = builder.chunks.filter { $0.splitRoute === route }
        for upper in [false, true] {
            let runner = PlayerController(startPosition: CGPoint(x: route.entry.minX - 70,
                                                                 y: route.roof.maxY + GameConfig.playerHeight / 2))
            runner.endlessPacingEnabled = true
            var jumped = false
            var held = 0
            var upperTouched = false
            var lowerTouched = false
            var merged = false
            for _ in 0..<900 {
                let x = runner.position.x
                var input = PlayerInput()
                if upper {
                    if !jumped && x >= route.deck.minX - 38 {
                        input.jumpJustPressed = true
                        jumped = true
                        held = 8
                    }
                } else if let roof = roofs.first(where: { $0.frame.minX <= x && x <= $0.frame.maxX }), runner.isOnFloor {
                    let boxAhead = roof.obstacles.contains { obstacle in
                        obstacle.rect.minX - x <= max(42, runner.velocity.x * 0.14) && obstacle.rect.minX > x
                    }
                    let edgeAhead = x >= roof.frame.maxX - max(42, runner.velocity.x * 0.14) && x < roof.frame.maxX - 8
                    if boxAhead || edgeAhead {
                        input.jumpJustPressed = true
                        held = boxAhead ? 1 : 8
                    }
                }
                if held > 0 { input.jumpHeld = true; held -= 1 }
                runner.splitRoute = builder.splitRoute(nearX: x)
                runner.advance(dt: 1/60, input: input,
                               solidRects: builder.solidRects(nearX: x), isNearTakeoffEdge: false)
                XCTAssertFalse(roofs.flatMap(\.obstacles).contains { $0.rect.intersects(runner.hitbox) }, "upper=\(upper) x=\(x)")
                if x > roofs[1].frame.minX + 100 && x < roofs[2].frame.minX - 100 {
                    if abs(runner.hitbox.minY - route.deck.maxY) < 1 { upperTouched = true }
                    if abs(runner.hitbox.minY - roofs[1].frame.maxY) < 1 { lowerTouched = true }
                }
                if x > route.deck.maxX + 190 && runner.isOnFloor {
                    merged = abs(runner.hitbox.minY - roofs.last!.frame.maxY) < 1
                    break
                }
                if runner.isDead { break }
            }
            XCTAssertEqual(upperTouched, upper)
            XCTAssertEqual(lowerTouched, !upper)
            XCTAssertTrue(merged, "upper=\(upper) x=\(runner.position.x) y=\(runner.position.y)")
        }
    }

    func testLongRouteRewardsSettleOnceAcrossSharedChunks() throws {
        let (builder, _) = try firstLongBuild(city: .shanghai)
        let route = try XCTUnwrap(longRoutes(builder).first)
        let lowerTop = route.roof.maxY - GameConfig.tileSize
        let upperEvents = builder.update(dt: 1/60,
                                         playerPosition: CGPoint(x: route.deck.midX, y: route.deck.maxY + 9),
                                         playerVelocityX: 300, isPlayerDashing: false,
                                         cameraLeftX: 0, cameraRightX: 20_000,
                                         groundedFeetY: route.deck.maxY)
        XCTAssertEqual(upperEvents.filter { if case .collectibleCollected = $0 { return true }; return false }.count, 1)
        let lowerEvents = builder.update(dt: 1/60,
                                         playerPosition: CGPoint(x: route.deck.midX, y: lowerTop + 9),
                                         playerVelocityX: 300, isPlayerDashing: false,
                                         isPlayerSliding: true, cameraLeftX: 0, cameraRightX: 20_000,
                                         groundedFeetY: lowerTop)
        XCTAssertFalse(lowerEvents.contains { if case .paidLeaveCollected = $0 { return true }; return false })
    }

    func testRenderEntryMiddleAndMergeInTwoCities() throws {
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 480, height: 320))
        let scene = SKScene(size: view.bounds.size)
        view.presentScene(scene)
        for city in [GameCity.beijing, .london] {
            let world = SKNode(), front = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
            let (_, seed) = try firstLongBuild(city: city)
            builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                          modifiers: .combine(city: city, theme: city.recommendedTheme), mode: .endless)
            _ = builder.update(dt: 1/60, playerPosition: .zero, playerVelocityX: 450,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 20_000)
            let route = try XCTUnwrap(longRoutes(builder).first)
            scene.addChild(world)
            for (name, x) in [("entry", route.entry.midX), ("middle", route.deck.midX),
                              ("merge", route.deck.maxX - 35)] {
                let crop = CGRect(x: x - 240, y: route.roof.maxY - 90, width: 480, height: 260)
                let texture = try XCTUnwrap(view.texture(from: world, crop: crop))
                let image = UIImage(cgImage: texture.cgImage())
                let attachment = XCTAttachment(image: image)
                attachment.name = "long-\(city.rawValue)-\(name)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            world.removeFromParent()
            withExtendedLifetime(front) {}
        }
    }
}
