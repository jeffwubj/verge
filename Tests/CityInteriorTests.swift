import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CityInteriorTests: XCTestCase {
    func testFirst400MetersAndLegacyIsolation() throws {
        var openings = [CityInterior: Int]()
        for city in GameCity.allCases {
            let spaces = CityDistrictCatalog.districts(for: city).map { CityInterior.space(city: city, district: $0) }
            XCTAssertEqual(Set(spaces), Set(CityInterior.allCases))
            for theme in [GameTheme.day, .night] {
                let world = SKNode(), front = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: theme.palette)
                let mods = RunModifiers.combine(city: city, theme: theme)
                for seed in UInt64(1)...6 {
                    builder.reset(theme: theme.palette, seed: seed, modifiers: mods, mode: .endless)
                    let route = try XCTUnwrap(builder.chunks[1].splitRoute)
                    XCTAssertLessThan(route.deck.maxX, 4000)
                    let room = try XCTUnwrap(route.platform.childNode(withName: "interior.\(spaces[0].rawValue)"))
                    XCTAssertLessThan(room.calculateAccumulatedFrame().maxX, route.deck.maxX)
                    openings[spaces[0], default: 0] += 1
                }
                builder.reset(theme: theme.palette, seed: 1, modifiers: mods, mode: .legacy)
                XCTAssertTrue(builder.chunks.allSatisfy { $0.splitRoute == nil })
                withExtendedLifetime((world, front)) {}
            }
        }
        print("First 400m interiors", openings)
        XCTAssertEqual(Set(openings.keys), Set(CityInterior.allCases))
    }

    func testBothCeilingHeightsKeepCuesClearAndStatic() throws {
        for kind in SplitRoute.Kind.allCases {
            let root = SKNode()
            let route = SplitRoute(kind: kind, roof: CGRect(x: 100, y: -100, width: 864, height: 180), id: 1, root: root)
            let count = route.platform.children.count
            for district in CityDistrictCatalog.districts(for: .bangkok) {
                CityInterior.install(on: route, city: .bangkok, district: district, theme: GameTheme.night.palette)
                if kind == .stamp {
                    XCTAssertEqual(route.platform.children.count, count)
                    continue
                }
                let room = try XCTUnwrap(route.platform.children.last as? SKSpriteNode)
                let furniture = try XCTUnwrap(room.children.first as? SKSpriteNode)
                XCTAssertEqual(room.children.count, 1)
                XCTAssertEqual(furniture.texture?.filteringMode, .nearest)
                for sprite in [room, furniture] {
                    XCTAssertNil(sprite.physicsBody)
                    XCTAssertFalse(sprite.hasActions())
                }
                let frame = room.calculateAccumulatedFrame()
                XCTAssertGreaterThan(frame.minX, route.deck.minX + 24)
                XCTAssertLessThan(frame.maxX, route.deck.maxX)
                XCTAssertGreaterThan(frame.minY, route.roof.maxY)
                XCTAssertLessThan(frame.maxY, route.deck.minY - 6)
                room.removeFromParent()
            }
        }
    }

    // Opt in with TEST_RUNNER_VERGE_INTERIOR_SHOTS=1 and export the xcresult attachments.
    func testRenderPassages() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["VERGE_INTERIOR_SHOTS"] == "1", "Opt-in SpriteKit capture")
        let size = CGSize(width: GameConfig.baseWorldWidth, height: GameConfig.worldHeight)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        let scene = SKScene(size: size)
        view.presentScene(scene)
        let original = AssetManifest.shared.activeCity
        defer { AssetManifest.shared.setActiveCity(original) }
        for city in [GameCity.newYork, .tokyo, .bangkok] {
            AssetManifest.shared.setActiveCity(city)
            for theme in [GameTheme.day, .night] {
                let world = SKNode(), front = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: theme.palette)
                builder.reset(theme: theme.palette, seed: 1, modifiers: .combine(city: city, theme: theme), mode: .endless)
                _ = builder.update(dt: 1 / 60, playerPosition: .zero, playerVelocityX: 400,
                                   isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 12000)
                let routes = builder.chunks.compactMap(\.splitRoute)
                let gallery = try XCTUnwrap(routes.first { $0.kind == .gallery })
                let high = try XCTUnwrap(routes.first { $0.kind == .vent || $0.kind == .canopy })
                scene.addChild(world)
                for route in [gallery, high] {
                    let player = PlayerNode()
                    let runner = PlayerController(startPosition: CGPoint(x: route.deck.midX, y: (route.kind == .gallery ? route.roof.maxY : route.deck.maxY) + 9))
                    player.sync(with: runner, theme: theme.palette, dt: 0)
                    player.zPosition = GameConfig.playerZ
                    world.addChild(player)
                    let crop = CGRect(x: route.deck.midX - 240, y: route.roof.maxY - 88, width: 480, height: 200)
                    let texture = try XCTUnwrap(view.texture(from: world, crop: crop))
                    let attachment = XCTAttachment(image: UIImage(cgImage: texture.cgImage()))
                    attachment.name = "\(city.rawValue)-\(theme.rawValue)-\(route.kind)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    player.removeFromParent()
                }
                world.removeFromParent()
                withExtendedLifetime(front) {}
            }
        }
    }
}
