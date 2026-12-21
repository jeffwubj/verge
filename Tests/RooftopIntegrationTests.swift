import SpriteKit
import XCTest
@testable import Verge

#if DEBUG
@MainActor
final class RooftopIntegrationTests: XCTestCase {
    // A flat runway stabilizes pace. The scene owns the real generator, event order,
    // camera edge, artwork, train clock and rail tracker throughout the sample.
    func testVisibleOffersAcrossCities() throws {
        let full = ProcessInfo.processInfo.environment["VERGE_SAMPLE_ALL"] == "1"
        let runs = full ? 4 : 1
        let history = UserDefaults.standard.string(forKey: CityEncounter.historyKey)
        defer { UserDefaults.standard.set(history, forKey: CityEncounter.historyKey) }
        var totals = [String: Int]()
        for city in GameCity.allCases {
            let scene = GameScene(hud: HUDState(selectedTheme: .day, selectedCity: city))
            scene.resize(to: CGSize(width: 874, height: 402), safeAreaInsets: .zero)
            var counts = [String: Int]()
            for seed in 1...runs {
                let (runner, builder) = scene.startRoofSample(seed: UInt64(seed))
                let runway = [CGRect(x: 0, y: 0, width: 50_000, height: runner.hitbox.minY)]
                var seen = Set<Int>()
                for _ in 0..<3600 {
                    let previous = runner.hitbox
                    runner.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
                    let x = runner.position.x, left = x - 170, right = scene.sampleRightEdge
                    _ = builder.update(dt: 0.05, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                                       isPlayerDashing: false, cameraLeftX: left, cameraRightX: right)
                    scene.slideAtSampleInvitation()
                    scene.stepRoofSample(previous: previous, left: left)
                    let owners = scene.sampleRoofOwners
                    let live = Set(builder.chunks.map(\.index))
                    XCTAssertEqual(Set(owners).count, owners.count, "\(city) \(seed) \(x) \(owners)")
                    XCTAssertTrue(Set(owners).isSubset(of: live))
                    for chunk in builder.chunks {
                        if chunk.type == .boss || chunk.splitRoute != nil { XCTAssertFalse(owners.contains(chunk.index)) }
                        guard chunk.frame.minX <= right, chunk.frame.maxX >= left, !seen.contains(chunk.index) else { continue }
                        var name: String?
                        if let route = chunk.splitRoute, route.perks != nil, route.deck.midX <= right {
                            XCTAssertTrue(route.platform.children.contains { $0.name?.hasPrefix("interior.") == true })
                            XCTAssertFalse(route.sign.isHidden)
                            name = "interior+perks"
                        } else if let node = chunk.rootNode.children.first(where: {
                            $0.name?.hasPrefix("officeMeeting.") == true || $0.name?.hasPrefix("cityEncounter.") == true
                        }), let marker = node.name, !node.isHidden, node.position.x <= right, node.position.x >= left {
                            XCTAssertFalse(node.children.contains { $0 is SKLabelNode })
                            name = marker.hasPrefix("cityEncounter.") ? "encounter" : marker
                        }
                        if let name {
                            seen.insert(chunk.index)
                            counts[name, default: 0] += 1
                            totals[name, default: 0] += 1
                        }
                    }
                    if runner.distanceMeters >= 4000 { break }
                }
                XCTAssertGreaterThanOrEqual(runner.distanceMeters, 4000)
            }
            print("ROOFTOPS \(city) \(runs)x4000m", counts)
            XCTAssertGreaterThanOrEqual(counts["interior+perks", default: 0], runs)
            if full {
                XCTAssertGreaterThanOrEqual(counts["encounter", default: 0], runs)
                XCTAssertGreaterThanOrEqual(counts["officeMeeting.invite", default: 0], runs / 2)
            }
        }
        XCTAssertGreaterThan(totals["officeMeeting.pay", default: 0], 0)
        XCTAssertGreaterThan(totals["encounter", default: 0], 0)
    }

    func testSingleSettlementDeathRestartAndDaily() throws {
        let scene = GameScene(hud: HUDState(selectedTheme: .day, selectedCity: .tokyo))
        let (runner, builder) = scene.startRoofSample(seed: 1)
        let route = try XCTUnwrap(builder.chunks[1].splitRoute)
        let perks = try XCTUnwrap(route.perks)
        for feet in [route.roof.maxY, route.roof.maxY, route.deck.maxY] {
            let events = builder.update(dt: 1/60, playerPosition: CGPoint(x: route.deck.midX, y: feet + 9),
                                        playerVelocityX: 300, isPlayerDashing: false, isPlayerSliding: true,
                                        cameraLeftX: 0, cameraRightX: route.deck.maxX, groundedFeetY: feet)
            XCTAssertEqual(scene.settleRoofSample(events), perks.leavePay)
        }
        let runway = [CGRect(x: 0, y: 0, width: 15_000, height: runner.hitbox.minY)]
        for _ in 0..<1000 {
            let previous = runner.hitbox
            runner.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
            let left = runner.position.x - 170
            _ = builder.update(dt: 0.05, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                               isPlayerDashing: false, cameraLeftX: left, cameraRightX: scene.sampleRightEdge)
            scene.stepRoofSample(previous: previous, left: left)
            if !scene.sampleRoofOwners.isEmpty { break }
        }
        XCTAssertFalse(scene.sampleRoofOwners.isEmpty)
        scene.endRoofSample()
        XCTAssertTrue(scene.sampleRoofOwners.isEmpty)
        XCTAssertEqual(scene.settleRoofSample([.paidLeaveCollected(pay: 10)]), perks.leavePay)
        scene.restartRun()
        XCTAssertTrue(scene.sampleRoofOwners.isEmpty)
        XCTAssertFalse(try XCTUnwrap(builder.chunks[1].splitRoute).paid)
        scene.hud.runMode = .daily(dateKey: "2026-12-22")
        scene.restartRun()
        scene.stepRoofSample(previous: runner.hitbox, left: 0)
        XCTAssertTrue(scene.sampleRoofOwners.isEmpty)
        XCTAssertTrue(builder.chunks.allSatisfy { $0.splitRoute == nil })
        XCTAssertEqual(scene.settleRoofSample([.paidLeaveCollected(pay: 10)]), 0)
        scene.returnToMenu()
        XCTAssertTrue(scene.sampleRoofOwners.isEmpty)
    }
}
#endif
