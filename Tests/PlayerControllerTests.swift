import CoreGraphics
import XCTest
@testable import Verge

final class PlayerControllerTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private func makeGroundedController(floorWidth: CGFloat = 10_000) -> (PlayerController, [CGRect]) {
        let floor = CGRect(x: -100, y: 0, width: floorWidth, height: 100)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        // Step once to establish grounded floor contact.
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        return (controller, [floor])
    }

    func testGroundedRunningAcceleratesUpToCap() {
        let (controller, floors) = makeGroundedController(floorWidth: 50_000)
        let initialSpeed = controller.velocity.x
        XCTAssertTrue(controller.isOnFloor)

        for _ in 0..<30 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        XCTAssertGreaterThan(controller.velocity.x, initialSpeed)

        // Advance long enough to confirm velocity never exceeds maxVelocityX.
        for _ in 0..<2_000 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
            XCTAssertLessThanOrEqual(controller.velocity.x, GameConfig.maxVelocityX)
        }
    }

    func testJumpLeavesFloor() {
        let (controller, floors) = makeGroundedController()
        let startY = controller.position.y

        let events = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: true, jumpJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )

        XCTAssertTrue(events.contains(.jumped(isDouble: false, isPerfect: false)))
        XCTAssertFalse(controller.isOnFloor)
        XCTAssertGreaterThan(controller.velocity.y, 0)
        XCTAssertGreaterThan(controller.position.y, startY)
    }

    func testCoyoteTimeAllowsJumpRightAfterWalkingOffLedge() {
        let shortFloor = CGRect(x: -100, y: 0, width: 120, height: 100)
        let start = CGPoint(x: shortFloor.maxX - 10, y: shortFloor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [shortFloor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isOnFloor)

        // Walk just past the right edge of the floor so isOnFloor becomes false while coyoteTimer > 0.
        var steppedOff = false
        for _ in 0..<20 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [shortFloor], isNearTakeoffEdge: false)
            if !controller.isOnFloor {
                steppedOff = true
                break
            }
        }

        XCTAssertTrue(steppedOff)
        XCTAssertGreaterThan(controller.coyoteTimer, 0)

        let events = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: true, jumpJustPressed: true),
            solidRects: [shortFloor],
            isNearTakeoffEdge: false
        )

        XCTAssertTrue(events.contains(.jumped(isDouble: false, isPerfect: false)))
        XCTAssertEqual(controller.airJumpsRemaining, 1)
    }

    func testJumpBufferFiresOnLanding() {
        let floor = CGRect(x: -100, y: 0, width: 5_000, height: 100)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)

        // Jump and consume double jump so buffering on descent tests the landing buffer directly.
        controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: false, jumpJustPressed: true),
            solidRects: [floor],
            isNearTakeoffEdge: false
        )
        controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: false, jumpJustPressed: true),
            solidRects: [floor],
            isNearTakeoffEdge: false
        )
        XCTAssertEqual(controller.airJumpsRemaining, 0)

        // Fall until just above the floor surface.
        var closeToFloor = false
        for _ in 0..<180 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            let gap = controller.hitbox.minY - floor.maxY
            if controller.velocity.y < 0 && gap > 0 && gap < 14 {
                closeToFloor = true
                break
            }
        }
        XCTAssertTrue(closeToFloor)

        // Press jump while still airborne with no air jumps left, then advance to landing.
        var seenLanded = false
        var seenBufferedJump = false
        for frame in 0..<10 {
            let input = PlayerInput(jumpHeld: true, jumpJustPressed: frame == 0)
            let events = controller.advance(dt: dt, input: input, solidRects: [floor], isNearTakeoffEdge: false)
            if events.contains(where: { if case .landed = $0 { return true }; return false }) {
                seenLanded = true
            }
            if events.contains(.jumped(isDouble: false, isPerfect: false)) {
                seenBufferedJump = true
            }
            if seenLanded && seenBufferedJump {
                break
            }
        }

        XCTAssertTrue(seenLanded)
        XCTAssertTrue(seenBufferedJump)
    }

    func testDoubleJumpTriggersOnceMidAir() {
        let (controller, floors) = makeGroundedController()

        let firstJump = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: false, jumpJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(firstJump.contains(.jumped(isDouble: false, isPerfect: false)))
        XCTAssertEqual(controller.airJumpsRemaining, 1)

        // Advance one frame in mid-air before pressing jump again.
        controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)

        let secondJump = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: false, jumpJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(secondJump.contains(.jumped(isDouble: true, isPerfect: false)))
        XCTAssertEqual(controller.airJumpsRemaining, 0)

        // Third press in mid-air must not trigger another jump.
        let thirdJump = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: false, jumpJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertFalse(thirdJump.contains(where: { if case .jumped = $0 { return true }; return false }))
    }

    func testSlideLowersHitboxHeight() {
        let (controller, floors) = makeGroundedController()
        let standingHeight = controller.hitbox.height
        let standingFeetY = controller.hitbox.minY
        XCTAssertEqual(standingHeight, GameConfig.playerHeight, accuracy: 0.001)

        let events = controller.advance(
            dt: dt,
            input: PlayerInput(slideHeld: true, slideJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )

        XCTAssertTrue(events.contains(.slideStarted))
        XCTAssertTrue(controller.isSliding)
        XCTAssertEqual(controller.hitbox.height, GameConfig.slideHeight, accuracy: 0.001)
        XCTAssertLessThan(controller.hitbox.height, standingHeight)
        XCTAssertEqual(controller.hitbox.minY, standingFeetY, accuracy: 0.5)
    }

    func testDashRequiresEnergyAndGrantsObstacleSmashing() {
        let (controller, floors) = makeGroundedController()

        // Without enough energy, dash does not start and obstacles cause a stumble.
        let blockedDash = controller.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertFalse(blockedDash.contains(.dashStarted))
        XCTAssertFalse(controller.isDashing)
        XCTAssertEqual(controller.applyObstacleClip(kind: .low), [.stumbled])

        // With sufficient energy, dash activates and smashes both low and overhead obstacles.
        controller.addEnergy(1.0)
        let energyBeforeDash = controller.energy
        let dashEvents = controller.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )

        XCTAssertTrue(dashEvents.contains(.dashStarted))
        XCTAssertTrue(controller.isDashing)
        XCTAssertLessThan(controller.energy, energyBeforeDash)
        XCTAssertEqual(controller.applyObstacleClip(kind: .low), [.smashedObstacle])
        XCTAssertEqual(controller.applyObstacleClip(kind: .overhead), [.smashedObstacle])
    }

    func testFallingBelowAbyssTriggersFallDeath() {
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 0))
        var fallDeathEmitted = false

        for _ in 0..<240 {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            if events.contains(.died(reason: .fall)) {
                fallDeathEmitted = true
                break
            }
        }

        XCTAssertTrue(fallDeathEmitted)
        XCTAssertTrue(controller.isDead)
        XCTAssertEqual(controller.deathReason, .fall)
        XCTAssertEqual(controller.epitaphKey, DeathReason.fall.rawValue)
        XCTAssertLessThan(controller.position.y, GameConfig.abyssY)
    }

    func testDashingAcrossGapNeverFallsAndPreservesMidairJump() {
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 120))
        controller.addEnergy(1.0)
        let startY = controller.position.y

        // Activate dash directly over empty air (no solid floors underneath).
        let startEvents = controller.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: [],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(startEvents.contains(.dashStarted))

        // Step across the entire dash duration: Y must never drop and player must stay alive.
        for _ in 0..<30 where controller.isDashing {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            XCTAssertEqual(controller.position.y, startY, accuracy: 0.01)
            XCTAssertFalse(controller.isDead)
        }

        // After ending dash in midair, player keeps a jump opportunity.
        XCTAssertFalse(controller.isDashing)
        XCTAssertGreaterThanOrEqual(controller.velocity.y, 0)
        XCTAssertGreaterThanOrEqual(controller.airJumpsRemaining, 1)
    }

    func testOpenRunAccelerationRemainsBalanced() {
        let (controller, floors) = makeGroundedController(floorWidth: 50_000)
        // Simulate 5 seconds of unobstructed running (300 frames at 60Hz).
        for _ in 0..<300 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        // Should accelerate noticeably from 125 without skyrocketing past ~230 in just 5 seconds.
        XCTAssertGreaterThan(controller.velocity.x, GameConfig.initialVelocityX + 50)
        XCTAssertLessThan(controller.velocity.x, 240)
    }
}
