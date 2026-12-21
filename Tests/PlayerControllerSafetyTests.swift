import CoreGraphics
import XCTest
@testable import Verge

final class PlayerControllerSafetyTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private func groundedController() -> (PlayerController, CGRect) {
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(
            startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        )
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        return (controller, floor)
    }

    func testFirstObstacleClipKeepsAReachableRecoverySpeed() {
        let (controller, _) = groundedController()
        let speedBefore = controller.velocity.x

        let events = controller.applyObstacleClip(kind: .low)

        XCTAssertTrue(events.contains(.stumbled))
        XCTAssertGreaterThan(controller.velocity.x, speedBefore * 0.75)
        XCTAssertTrue(controller.isStumbling)
    }

    func testHardLandingUsesShortEarlyRecoveryWindow() {
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 520))
        var landedHard = false

        for _ in 0..<240 {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(),
                solidRects: [floor],
                isNearTakeoffEdge: false
            )
            if events.contains(where: { event in
                if case .landed(let hard, _) = event { return hard }
                return false
            }) {
                landedHard = true
                break
            }
        }

        XCTAssertTrue(landedHard)
        XCTAssertTrue(controller.isStumbling)
        XCTAssertLessThan(controller.stumbleTimer, 11.0 / 14.0)
    }

    func testWallFallAndBombDeathsRemainUnchanged() {
        for reason in [DeathReason.wall, .fall, .bomb] {
            let controller = PlayerController(startPosition: .zero)
            let events = controller.kill(reason: reason)

            XCTAssertEqual(events, [.died(reason: reason)])
            XCTAssertTrue(controller.isDead)
            XCTAssertEqual(controller.deathReason, reason)
            XCTAssertEqual(controller.epitaphKey, reason.rawValue)
        }
    }
}
