import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class EndlessPacingTests: XCTestCase {
    private let dt = 1.0 / 60
    private let floor = [CGRect(x: -100, y: 0, width: 70_000, height: 100)]

    private func runner(endless: Bool = true) -> PlayerController {
        let player = PlayerController(startPosition: CGPoint(x: 0, y: 100 + GameConfig.playerHeight / 2))
        player.endlessPacingEnabled = endless
        player.advance(dt: dt, input: PlayerInput(), solidRects: floor, isNearTakeoffEdge: false)
        return player
    }

    func testLongRunCruiseAndRepeatedPerfectJumps() {
        for perfect in [false, true] {
            for endless in [false, true] {
                let player = runner(endless: endless)
                var nextEdge = 60
                var speeds = [CGFloat]()
                let checkpoints = [200, 1200, 5000]
                for _ in 0..<15_000 {
                    let jump = perfect && player.distanceMeters >= nextEdge && player.isOnFloor
                    if jump { nextEdge += 60 }
                    player.advance(dt: dt, input: PlayerInput(jumpJustPressed: jump), solidRects: floor, isNearTakeoffEdge: jump)
                    if player.distanceMeters >= checkpoints[speeds.count] {
                        speeds.append(player.velocity.x)
                        if speeds.count == checkpoints.count { break }
                    }
                }
                guard speeds.count == checkpoints.count else { return XCTFail("Runner failed to reach 5 km") }
                print("PACE endless=\(endless) perfect=\(perfect) 200/1200/5000m pt/s \(speeds.map { Int($0.rounded()) })")
                XCTAssertTrue((250...360).contains(speeds[0]))
                if endless {
                    XCTAssertTrue((370...500).contains(speeds[1]))
                    XCTAssertTrue((perfect ? 435...500 : 405...411).contains(speeds[2]))
                } else {
                    XCTAssertGreaterThan(speeds[2], perfect ? 990 : 550)
                }
            }
        }
    }

    func testActiveBoostsStayFastWithoutStackingExitSpeed() {
        let player = runner()
        for _ in 0..<25 {
            let base = player.velocity.x
            player.addEnergy(1)
            player.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: floor, isNearTakeoffEdge: false)
            XCTAssertEqual(player.velocity.x, base + GameConfig.dashSpeedBoost, accuracy: 1)
            for _ in 0..<30 where player.isDashing {
                player.advance(dt: dt, input: PlayerInput(), solidRects: floor, isNearTakeoffEdge: false)
            }
            XCTAssertFalse(player.isDashing)
            XCTAssertLessThanOrEqual(player.velocity.x, 560)
        }
        XCTAssertGreaterThan(player.velocity.x, 540)
        let before = player.velocity.x
        XCTAssertTrue(player.applyObstacleClip(kind: .low).contains(.stumbled))
        XCTAssertLessThan(player.velocity.x, before * 0.85)
        XCTAssertFalse(player.isDead)
    }

    func testEarnedDashesCanCarrySprintSpeedBetweenBoosts() {
        // A fast city/night pairing with a perfect edge every 60 m. Use only earned energy.
        let player = runner()
        player.modifiers = RunModifiers.combine(city: .losAngeles, theme: .night)
        player.reset(at: player.position)
        var nextEdge = 60
        var fastestRun: CGFloat = 0
        for _ in 0..<12_000 {
            let ready = player.isOnFloor && !player.isDashing
            let jump = ready && player.distanceMeters >= nextEdge
            if jump { nextEdge += 60 }
            let input = PlayerInput(jumpJustPressed: jump, dashJustPressed: ready && !jump && player.isDashReady)
            player.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: jump)
            if player.isOnFloor && !player.isDashing { fastestRun = max(fastestRun, player.velocity.x) }
            if player.distanceMeters >= 5000 { break }
        }
        print("SPRINT LA night grounded peak \(fastestRun) pt/s, \(player.dashCounter) earned dashes")
        XCTAssertGreaterThanOrEqual(player.distanceMeters, 5000)
        XCTAssertGreaterThan(fastestRun, 540)
        XCTAssertLessThan(fastestRun, 560 * CGFloat(player.modifiers.speedScale))
    }

    func testFlightFloorIsTemporaryOnDiveAndTimeout() {
        for dive in [true, false] {
            let player = runner()
            let base = player.velocity.x
            player.addEnergy(1)
            player.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: floor, isNearTakeoffEdge: false)
            XCTAssertGreaterThanOrEqual(player.velocity.x, 520)
            for _ in 0..<180 where player.isFlying {
                player.advance(dt: dt, input: PlayerInput(slideJustPressed: dive), solidRects: floor, isNearTakeoffEdge: false)
            }
            XCTAssertFalse(player.isFlying)
            XCTAssertEqual(player.velocity.x, base + (dive ? 40 : 0), accuracy: 1)
        }
    }
}
