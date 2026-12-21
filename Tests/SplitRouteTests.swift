import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class SplitRouteTests: XCTestCase {
    func testFirstRoofAndRecurringChoices() throws {
        var counts = [SplitRoute.Kind: Int]()
        var totals = [Int]()
        for city in GameCity.allCases {
            for seed in UInt64(1)...6 {
                let world = SKNode(), front = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
                let mods = RunModifiers.combine(city: city, theme: .day)
                builder.stampInkEnabled = true
                builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .endless)
                XCTAssertEqual(builder.chunks[1].splitRoute?.kind, .gallery)
                _ = builder.update(dt: 1/60, playerPosition: .zero, playerVelocityX: 400,
                                   isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 12_000)
                let routes = builder.chunks.compactMap(\.splitRoute).filter { $0.deck.minX < 12_000 }
                totals.append(routes.count)
                for route in routes {
                    counts[route.kind, default: 0] += 1
                    XCTAssertGreaterThanOrEqual(route.roof.maxX - route.deck.maxX, 190)
                }
                builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .legacy)
                XCTAssertTrue(builder.chunks.allSatisfy { $0.splitRoute == nil })
                withExtendedLifetime((world, front)) {}
            }
        }
        print("SPLITS 1200m, min/median/max", totals.min()!, totals.sorted()[totals.count / 2], totals.max()!, counts)
        XCTAssertGreaterThanOrEqual(totals.min()!, 2)
        for kind in SplitRoute.Kind.allCases { XCTAssertGreaterThan(counts[kind, default: 0], 0) }
    }

    func testChooseUpperRouteAndRejoin() {
        for fps in [30, 60, 120] {
            for kind in SplitRoute.Kind.allCases where kind != .stamp {
                traverse(kind, fps: fps, upper: true)
                traverse(kind, fps: fps, upper: false)
                traverse(kind, fps: fps, upper: true, cruise: true)
            }
        }
    }

    private func traverse(_ kind: SplitRoute.Kind, fps: Int, upper: Bool, cruise: Bool = false) {
        let root = SKNode()
        let floor = CGRect(x: 0, y: 0, width: 864, height: 120)
        let route = SplitRoute(kind: kind, roof: floor, id: 3, root: root)
        let runner = PlayerController(startPosition: CGPoint(x: cruise ? -16000 : 14, y: floor.maxY + 9))
        runner.endlessPacingEnabled = true
        if cruise {
            let runway = [CGRect(x: -16200, y: 0, width: 16500, height: floor.height)]
            for _ in 0..<2000 where runner.position.x < 0 {
                runner.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
            }
            XCTAssertGreaterThan(runner.velocity.x, 380)
        }
        runner.splitRoute = route
        runner.addEnergy(1)
        var onDeck = false, jumped = false, dashed = false, dropped = false
        var held = 0, payouts = 0
        let dt = 1.0 / Double(fps)
        let label = "\(kind) \(fps) upper=\(upper) cruise=\(cruise)"
        for _ in 0..<(fps * 7) {
            let x = runner.position.x
            var input = PlayerInput()
            let takeoff = kind == .vent ? route.entry.midX : kind == .canopy ? route.entry.minX - (cruise ? 80 : 36) : route.deck.minX - (cruise ? 96 : 38)
            if upper && !jumped && x >= takeoff {
                input.jumpJustPressed = true
                jumped = true
                held = fps / 8
            }
            if held > 0 { input.jumpHeld = true; held -= 1 }
            if upper && !dropped && ((kind == .skylight && x >= route.panel.minX + 5) || (kind == .canopy && x >= route.entry.minX)) {
                input.slideJustPressed = true
                dropped = true
            }
            if upper && kind == .wall && !dashed && x > route.panel.minX - 40 {
                input.dashJustPressed = true
                dashed = true
            }
            let previous = runner.hitbox
            runner.advance(dt: dt, input: input, solidRects: [floor], isNearTakeoffEdge: false)
            let feet = runner.isOnFloor ? runner.hitbox.minY : nil
            if feet == route.deck.maxY { onDeck = true }
            let events = route.update(rect: runner.hitbox, previous: previous, feet: feet, dashing: runner.isDashing)
            for event in events { if case .collectibleCollected = event { payouts += 1 } }
            XCTAssertFalse(events.contains(.routeWallHit), label)
            if runner.position.x > floor.maxX - 50 { break }
        }
        XCTAssertGreaterThan(runner.position.x, floor.maxX - 50, label)
        XCTAssertEqual(onDeck, upper, label)
        XCTAssertEqual(payouts, upper ? 1 : 0, label)
        XCTAssertEqual(runner.hitbox.minY, floor.maxY, accuracy: 0.1, label)
        XCTAssertFalse(runner.isDead, label)
    }
}
