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
                XCTAssertTrue([SplitRoute.Kind.gallery, .canopy, .vent].contains(try XCTUnwrap(builder.chunks[1].splitRoute?.kind)))
                _ = builder.update(dt: 1/60, playerPosition: .zero, playerVelocityX: 400,
                                   isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 12_000)
                let routes = builder.chunks.compactMap(\.splitRoute).filter { $0.deck.minX < 12_000 }
                totals.append(routes.count)
                for chunk in builder.chunks {
                    guard let route = chunk.splitRoute, route.perks != nil else { continue }
                    let offer = try XCTUnwrap(route.sign.childNode(withName: "leave"))
                    XCTAssertFalse(chunk.obstacles.contains { $0.rect.intersects(offer.frame.insetBy(dx: -5, dy: -4)) })
                }
                for route in routes {
                    counts[route.kind, default: 0] += 1
                    if route.deck.width <= 1_000 {
                        XCTAssertGreaterThanOrEqual(route.roof.maxX - route.deck.maxX, 190)
                    } else {
                        XCTAssertGreaterThanOrEqual(route.deck.width, 1_000)
                    }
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

    func testOpeningVariesAcrossCitiesAndSeeds() throws {
        var routes = Set<String>()
        var layouts = Set<String>()
        for city in GameCity.allCases {
            for seed in UInt64(1)...6 {
                let world = SKNode(), foreground = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
                builder.reset(theme: GameTheme.day.palette, seed: seed,
                              modifiers: RunModifiers.combine(city: city, theme: .day), mode: .endless)
                routes.insert(String(describing: try XCTUnwrap(builder.chunks[1].splitRoute?.kind)))
                layouts.insert(builder.chunks[0].obstacles.map { String(Int($0.rect.minX)) }.joined(separator: ","))
                withExtendedLifetime((world, foreground)) {}
            }
        }
        XCTAssertEqual(routes.count, 3)
        XCTAssertGreaterThanOrEqual(layouts.count, 3)
    }

    func testPerkPreviewAndExclusiveSettlement() throws {
        let world = SKNode(), front = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
        let mods = RunModifiers(city: .beijing, theme: .day, energyGainScale: 1.30, salaryMultiplier: 1.20)
        for upper in [true, false] {
            builder.reset(theme: GameTheme.day.palette, seed: 1, modifiers: mods, mode: .endless)
            let route = try XCTUnwrap(builder.chunks[1].splitRoute)
            XCTAssertEqual(route.perks?.coffeePercent, 13)
            XCTAssertEqual(route.perks?.leavePay, 5)
            XCTAssertNotNil(route.sign.childNode(withName: "coffee"))
            XCTAssertNotNil(route.sign.childNode(withName: "leave"))
            XCTAssertFalse(route.sign.children.contains { $0 is SKLabelNode })
            XCTAssertFalse(route.sign.isHidden)
            func step(_ high: Bool, slide: Bool = false, flying: Bool = false) -> [LevelBuilder.LevelEvent] {
                let feet = high ? route.deck.maxY : route.roof.maxY
                return builder.update(dt: 1/60, playerPosition: CGPoint(x: route.deck.midX, y: feet + 9),
                                      playerVelocityX: 300, isPlayerDashing: false, isPlayerSliding: slide,
                                      cameraLeftX: 0, cameraRightX: route.deck.maxX,
                                      groundedFeetY: feet, isPlayerFlying: flying).filter {
                    switch $0 {
                    case .icedCoffeeCollected, .paidLeaveCollected, .collectibleCollected: return true
                    default: return false
                    }
                }
            }
            XCTAssertTrue(step(true, flying: true).isEmpty)
            XCTAssertTrue(step(false).isEmpty)
            if upper {
                XCTAssertEqual(step(true), [.collectibleCollected(value: route.kind == .gallery ? 10 : 14, at: CGPoint(x: route.deck.midX, y: route.deck.maxY + 9)),
                                            .icedCoffeeCollected(percent: 13)])
            } else {
                XCTAssertEqual(step(false, slide: true), [.paidLeaveCollected(pay: 5)])
            }
            XCTAssertTrue(route.sign.isHidden)
            XCTAssertTrue(step(false, slide: true).isEmpty)
            XCTAssertTrue(step(true).isEmpty)
        }
        XCTAssertNil(RoutePerks(kind: .stamp, modifiers: mods))
        withExtendedLifetime((world, front)) {}
    }

    func testChooseUpperRouteAndRejoin() {
        for fps in [30, 60, 120] {
            for kind in SplitRoute.Kind.allCases where kind != .stamp {
                traverse(kind, fps: fps, upper: true)
                traverse(kind, fps: fps, upper: false)
                traverse(kind, fps: fps, upper: true, cruise: true)
                if [.gallery, .vent, .canopy].contains(kind) {
                    traverse(kind, fps: fps, upper: false, cruise: true, slide: true)
                }
            }
        }
    }

    func testOpeningRouteTraversal() {
        for kind in [SplitRoute.Kind.gallery, .canopy, .vent] {
            for fps in [30, 60, 120] {
                traverse(kind, fps: fps, upper: true, opening: true)
                traverse(kind, fps: fps, upper: false, opening: true)
            }
        }
    }

    private func traverse(_ kind: SplitRoute.Kind, fps: Int, upper: Bool, cruise: Bool = false, slide: Bool = false, opening: Bool = false) {
        let root = SKNode()
        let floor = CGRect(x: 0, y: 0, width: opening ? 768 : 864, height: 120)
        let route = SplitRoute(kind: kind, roof: floor, id: opening ? 1 : 3, root: root,
                               modifiers: RunModifiers(city: .beijing, theme: .day))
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
        var perks: [LevelBuilder.LevelEvent] = []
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
            if slide && x >= route.deck.midX - 40 { input.slideHeld = true }
            let previous = runner.hitbox
            runner.advance(dt: dt, input: input, solidRects: [floor], isNearTakeoffEdge: false)
            let feet = runner.isOnFloor ? runner.hitbox.minY : nil
            if feet == route.deck.maxY { onDeck = true }
            let events = route.update(rect: runner.hitbox, previous: previous, feet: feet, dashing: runner.isDashing, sliding: runner.isSliding)
            for event in events {
                switch event {
                case .collectibleCollected: payouts += 1
                case .icedCoffeeCollected, .paidLeaveCollected: perks.append(event)
                default: break
                }
            }
            XCTAssertFalse(events.contains(.routeWallHit), label)
            if runner.position.x > floor.maxX - 50 { break }
        }
        XCTAssertGreaterThan(runner.position.x, floor.maxX - 50, label)
        XCTAssertEqual(onDeck, upper, label)
        XCTAssertEqual(payouts, upper ? 1 : 0, label)
        if upper && [.gallery, .vent, .canopy].contains(kind) {
            XCTAssertEqual(perks, [.icedCoffeeCollected(percent: 10)], label)
        } else {
            XCTAssertEqual(perks, slide ? [.paidLeaveCollected(pay: 4)] : [], label)
        }
        XCTAssertEqual(runner.hitbox.minY, floor.maxY, accuracy: 0.1, label)
        XCTAssertFalse(runner.isDead, label)
    }
}
