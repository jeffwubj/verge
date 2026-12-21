import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class TrafficGenerationTests: XCTestCase {
    func testBuiltTrafficAcrossCities() {
        let seeds: [UInt64] = [1, 2, 3, 4, 6, 9, 17, 83]
        for city in GameCity.allCases {
            var covered = 0, early = 0, jams = 0, total = 0, cars = 0, elsewhere = 0
            for seed in seeds {
                autoreleasepool {
                    let world = SKNode(), foreground = SKNode()
                    defer { withExtendedLifetime((world, foreground)) {} }
                    let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
                    builder.stampInkEnabled = true
                    builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: .combine(city: city, theme: .day), mode: .endless)
                    _ = builder.update(dt: 1.0 / 60, playerPosition: .zero, playerVelocityX: 300, isPlayerDashing: false,
                                       cameraLeftX: 0, cameraRightX: 16_000)
                    XCTAssertNotNil(builder.chunks[1].splitRoute)
                    var first: Int?
                    for chunk in builder.chunks where chunk.index >= 2 {
                        let meters = Int((chunk.frame.minX / 10).rounded())
                        guard meters < 1600 else { break }
                        let heavy = CityDistrictCatalog.district(for: city, distanceMeters: meters).primaryStyle == .trafficOverpass
                        if heavy { total += 1 }
                        let nodes = chunk.rootNode.children.flatMap(\.children).filter { $0.name == "trafficVehicle" }
                        XCTAssertEqual(chunk.isTrafficOverpass, !nodes.isEmpty)
                        guard !nodes.isEmpty else { continue }
                        if heavy {
                            jams += 1
                            cars += nodes.count
                            if first == nil { first = meters % CityDistrictCatalog.metersPerDistrict }
                        } else { elsewhere += 1 }
                        XCTAssertEqual(chunk.type, .roof)
                        XCTAssertNil(chunk.splitRoute)
                        XCTAssertTrue(chunk.obstacles.isEmpty)
                        XCTAssertGreaterThanOrEqual(nodes.count, 4)
                        let roofs = chunk.solidRects.dropFirst()
                        XCTAssertEqual(nodes.count, roofs.count)
                        XCTAssertEqual(roofs.last?.maxX, chunk.frame.maxX - 4)
                        for (left, right) in zip(roofs, roofs.dropFirst()) {
                            XCTAssertLessThan(right.minX - left.maxX, GameConfig.playerWidth)
                            XCTAssertLessThanOrEqual(abs(left.maxY - right.maxY), 4)
                        }
                        for (node, roof) in zip(nodes, roofs) {
                            XCTAssertFalse(node.isHidden)
                            XCTAssertGreaterThan(node.alpha, 0)
                            XCTAssertGreaterThan(node.children.count, 2)
                            XCTAssertTrue(node.calculateAccumulatedFrame().intersects(roof))
                            XCTAssertEqual(roof.maxY, chunk.frame.maxY, accuracy: 2)
                        }
                    }
                    if let first {
                        covered += 1
                        if first < 200 { early += 1 }
                    }
                }
            }
            XCTAssertEqual(early, seeds.count, "\(city) should have playable traffic within the first 200m of its traffic district")
            XCTAssertLessThan(jams, total)
            print("TRAFFIC \(city) covered=\(covered) early=\(early) jams=\(jams)/\(total) cars=\(cars) elsewhere=\(elsewhere)")
        }
    }
}
