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

    func testJumpDuringAHeldSlideJumpsWhenThereIsRoomToStand() {
        let (controller, floors) = makeGroundedController()
        controller.advance(
            dt: dt,
            input: PlayerInput(slideHeld: true, slideJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isSliding)

        // The swipe is still held. A tap must jump anyway once the runner can stand.
        let jump = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: true, jumpJustPressed: true, slideHeld: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(jump.contains(where: { if case .jumped(let isDouble, _) = $0 { return !isDouble }; return false }), "got \(jump)")
        XCTAssertFalse(controller.isSliding)
        XCTAssertFalse(controller.isOnFloor)
        XCTAssertEqual(controller.hitbox.height, GameConfig.playerHeight, accuracy: 0.001)

        // The held swipe must not dive the jump. A full jump rises well clear of the roof.
        var peak = controller.position.y
        var landed = false
        for _ in 0..<90 {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true, slideHeld: true),
                solidRects: floors,
                isNearTakeoffEdge: false
            )
            peak = max(peak, controller.position.y)
            if !controller.isOnFloor {
                XCTAssertFalse(controller.isFastFalling, "the interrupted swipe must not dive the jump")
            }
            if controller.isOnFloor {
                landed = true
                break
            }
        }
        XCTAssertTrue(landed)
        XCTAssertGreaterThan(peak, floors[0].maxY + GameConfig.playerHeight + 24, "the jump must keep its height")

        // Lifting the finger ends the interruption, and the next swipe slides normally.
        controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        if controller.isSliding {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        for _ in 0..<50 where controller.isSliding {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        XCTAssertFalse(controller.isSliding)
        for _ in 0..<10 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        controller.advance(
            dt: dt,
            input: PlayerInput(slideHeld: true, slideJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isSliding)
    }

    func testJumpDuringASlideWaitsUntilTheRunnerCanStand() {
        let (controller, floors) = makeGroundedController()
        // Underside 4 pt above the slide box, too low for the standing runner.
        let ceiling = CGRect(x: -100, y: floors[0].maxY + GameConfig.slideHeight + 4, width: 10_000, height: 40)
        let solids = floors + [ceiling]
        controller.advance(
            dt: dt,
            input: PlayerInput(slideHeld: true, slideJustPressed: true),
            solidRects: solids,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isSliding)

        let blocked = controller.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: true, jumpJustPressed: true, slideHeld: true),
            solidRects: solids,
            isNearTakeoffEdge: false
        )
        XCTAssertFalse(blocked.contains(where: { if case .jumped = $0 { return true }; return false }))
        XCTAssertTrue(controller.isSliding)
        XCTAssertFalse(controller.hitbox.intersects(ceiling))
    }

    func testDashEndsFasterThanTheSpeedBeforeTheSwipe() {
        let (controller, floors) = makeGroundedController(floorWidth: 20_000)
        controller.endlessPacingEnabled = true
        // Settle near the slow pace that summons the chasing boss.
        for _ in 0..<240 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        let before = controller.velocity.x
        controller.addEnergy(1)
        controller.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: floors, isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isDashing)
        for _ in 0..<30 where controller.isDashing {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
        }
        XCTAssertFalse(controller.isDashing)
        // The burst itself is not kept, but a slow swipe leaves a lasting gain.
        if before < 360 {
            XCTAssertGreaterThan(controller.velocity.x, before + 120)
            XCTAssertLessThan(controller.velocity.x, before + 180)
        } else {
            XCTAssertGreaterThan(controller.velocity.x, before + 20)
        }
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
        let clipEvents = controller.applyObstacleClip(kind: .low)
        XCTAssertTrue(clipEvents.contains(.stumbled))
        XCTAssertEqual(controller.outfitStage, 1)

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
        // Should accelerate noticeably from the opening speed without skyrocketing in just 5 seconds.
        XCTAssertGreaterThan(controller.velocity.x, GameConfig.initialVelocityX + 40)
        XCTAssertLessThan(controller.velocity.x, 260)
    }

    // MARK: - Outfit Shedding

    func testHitDrivenSheddingAdvancesAndCapsAtStageFour() {
        let (controller, floors) = makeGroundedController()
        XCTAssertEqual(controller.outfitStage, 0)

        for expected in 1...4 {
            let events = controller.applyObstacleClip(kind: .low)
            XCTAssertTrue(events.contains(.stumbled))
            XCTAssertTrue(events.contains(.outfitShed(stage: expected)))
            XCTAssertEqual(controller.outfitStage, expected)
            // Wait out the shed invulnerability window before the next hit.
            for _ in 0..<30 {
                controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
            }
        }

        let extra = controller.applyObstacleClip(kind: .overhead)
        XCTAssertTrue(extra.contains(.stumbled))
        XCTAssertFalse(extra.contains(where: { if case .outfitShed = $0 { return true }; return false }))
        XCTAssertEqual(controller.outfitStage, 4)
    }

    func testShedInvulnerabilityPreventsDoubleShedInsideWindow() {
        let (controller, _) = makeGroundedController()
        let first = controller.applyObstacleClip(kind: .low)
        XCTAssertTrue(first.contains(.outfitShed(stage: 1)))
        XCTAssertEqual(controller.outfitStage, 1)
        XCTAssertGreaterThan(controller.shedInvulnTimer, 0)

        let second = controller.applyObstacleClip(kind: .overhead)
        XCTAssertTrue(second.contains(.stumbled))
        XCTAssertFalse(second.contains(.outfitShed(stage: 2)))
        XCTAssertEqual(controller.outfitStage, 1)
    }

    func testHardLandingTriggersOutfitShedding() {
        let floor = CGRect(x: -100, y: 0, width: 5_000, height: 100)
        let start = CGPoint(x: 0, y: 520)
        let controller = PlayerController(startPosition: start)

        var shed = false
        var hardLanded = false
        for _ in 0..<240 {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            if events.contains(where: { if case .landed(let hard, _) = $0 { return hard }; return false }) {
                hardLanded = true
            }
            if events.contains(.outfitShed(stage: 1)) {
                shed = true
            }
            if hardLanded && controller.isOnFloor {
                break
            }
        }

        XCTAssertTrue(hardLanded)
        XCTAssertTrue(shed)
        XCTAssertEqual(controller.outfitStage, 1)
    }

    func testDashAndFlightNeverShedAndSmashObstacles() {
        let (dashController, dashFloors) = makeGroundedController()
        dashController.addEnergy(1.0)
        dashController.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: dashFloors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(dashController.isDashing)
        XCTAssertEqual(dashController.applyObstacleClip(kind: .low), [.smashedObstacle])
        XCTAssertEqual(dashController.applyObstacleClip(kind: .overhead), [.smashedObstacle])
        XCTAssertEqual(dashController.outfitStage, 0)

        let (flightController, flightFloors) = makeGroundedController()
        flightController.addEnergy(1.0)
        let startEvents = flightController.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: flightFloors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(startEvents.contains(.flightStarted))
        XCTAssertTrue(flightController.isFlying)
        XCTAssertEqual(flightController.applyObstacleClip(kind: .low), [.smashedObstacle])
        XCTAssertEqual(flightController.applyObstacleClip(kind: .overhead), [.smashedObstacle])
        XCTAssertEqual(flightController.outfitStage, 0)
    }

    func testSmashBombIfInvulnerableWhileDashingOrFlying() {
        let (controller, floors) = makeGroundedController()
        XCTAssertFalse(controller.smashBombIfInvulnerable())

        controller.addEnergy(1.0)
        controller.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isDashing)
        XCTAssertTrue(controller.smashBombIfInvulnerable())

        let (flyer, flyFloors) = makeGroundedController()
        flyer.addEnergy(1.0)
        flyer.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: flyFloors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(flyer.isFlying)
        XCTAssertTrue(flyer.smashBombIfInvulnerable())
    }

    // MARK: - Flight

    func testFlightRequiresFullEnergyConsumesItAndCruises() {
        let (controller, floors) = makeGroundedController()
        controller.addEnergy(1.0)
        controller.addEnergy(-0.01)
        XCTAssertEqual(controller.energy, 0.99, accuracy: 0.0001)
        XCTAssertLessThan(controller.energy, GameConfig.flightMinEnergy)
        let blocked = controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertFalse(blocked.contains(.flightStarted))
        XCTAssertFalse(controller.isFlying)

        controller.addEnergy(1.0)
        XCTAssertTrue(controller.isFlightReady)
        let started = controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(started.contains(.flightStarted))
        XCTAssertTrue(controller.isFlying)
        XCTAssertEqual(controller.energy, 0, accuracy: 0.001)
        XCTAssertEqual(controller.flightCounter, 1)

        var reachedCruise = false
        for _ in 0..<90 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
            if abs(controller.position.y - GameConfig.flightCruiseY) <= 8 {
                reachedCruise = true
            }
        }
        XCTAssertTrue(reachedCruise)
    }

    func testFlightIgnoresGapsWallsAndAbyssThenGlidesOut() {
        let start = CGPoint(x: 0, y: 120)
        let controller = PlayerController(startPosition: start)
        controller.addEnergy(1.0)

        let wall = CGRect(x: 40, y: 0, width: 80, height: 280)
        let started = controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: [wall],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(started.contains(.flightStarted))

        var ended = false
        var endEvents: [PlayerEvent] = []
        for _ in 0..<200 {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(controller.isDead)
            if events.contains(.flightEnded) {
                ended = true
                endEvents = events
                break
            }
        }

        XCTAssertTrue(ended)
        XCTAssertTrue(endEvents.contains(.flightEnded))
        XCTAssertFalse(controller.isFlying)
        XCTAssertGreaterThan(controller.flightGlideTimer, 0)
        XCTAssertGreaterThanOrEqual(controller.airJumpsRemaining, 1)
        XCTAssertGreaterThan(controller.position.y, GameConfig.abyssY)
    }

    func testEarlySwipeDownCancelsFlightIntoFastFall() {
        let (controller, floors) = makeGroundedController()
        controller.addEnergy(1.0)
        controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isFlying)

        // Let the takeoff lift the runner clear of the roof before diving.
        for _ in 0..<12 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: floors, isNearTakeoffEdge: false)
            if controller.hitbox.minY > floors[0].maxY + 16 {
                break
            }
        }
        XCTAssertGreaterThan(controller.hitbox.minY, floors[0].maxY + 8)

        let dive = controller.advance(
            dt: dt,
            input: PlayerInput(slideJustPressed: true),
            solidRects: floors,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(dive.contains(.flightEnded))
        XCTAssertFalse(controller.isFlying)
        XCTAssertTrue(controller.isFastFalling)
        XCTAssertEqual(controller.velocity.y, GameConfig.fastFallVelocity, accuracy: 0.01)
    }

    func testFlightVerticalSteeringClimbsOnHoldAndDescendsOnRelease() {
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 180))
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [], isNearTakeoffEdge: false)

        // Hold climbs cleanly up toward flightMaxY.
        for _ in 0..<45 {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [], isNearTakeoffEdge: false)
        }
        let peakY = controller.position.y
        XCTAssertGreaterThan(peakY, 240)
        XCTAssertLessThanOrEqual(peakY, GameConfig.flightMaxY + 0.01)

        // Release glides smoothly downward without dropping below flightMinY.
        for _ in 0..<30 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: false), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertLessThan(controller.position.y, peakY - 15)
        XCTAssertGreaterThanOrEqual(controller.position.y, GameConfig.flightMinY - 0.01)
    }

    func testFlightWallBumpClearsWallWithoutDyingOrLosingFlightTime() {
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 140))
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [], isNearTakeoffEdge: false)
        let wall = CGRect(x: 60, y: 0, width: 60, height: 220)
        let timerBeforeBump = controller.flightTimer

        var sawBump = false
        var cleared = false
        for _ in 0..<90 {
            let events = controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [wall], isNearTakeoffEdge: false)
            XCTAssertFalse(controller.isDead)
            XCTAssertLessThanOrEqual(controller.hitbox.maxX, wall.maxX + 1)
            if events.contains(.flightWallBump) {
                sawBump = true
                // The bump stops the runner on the near face. It does not teleport them onto the roof.
                XCTAssertLessThanOrEqual(controller.hitbox.maxX, wall.minX + 0.6)
                XCTAssertLessThan(controller.hitbox.minY, wall.maxY)
                XCTAssertGreaterThan(controller.velocity.y, 0)
                // A bump no longer cuts flight time: the wall already holds the runner until the feet clear.
                XCTAssertGreaterThan(controller.flightTimer, timerBeforeBump - 0.1)
            }
            if sawBump && controller.hitbox.minY >= wall.maxY - 0.1 {
                cleared = true
                break
            }
            if !controller.isFlying { break }
        }
        XCTAssertTrue(sawBump)
        XCTAssertTrue(cleared, "climbing the face should carry the runner over the wall")
        XCTAssertGreaterThan(controller.flightWallBumpTimer, 0)
    }

    // MARK: - Run Modifiers & One-Time Shield

    func testWindSpeedBiasIsClampedAndSpeedScaleAffectsVelocity() {
        let floor = CGRect(x: -100, y: 0, width: 50_000, height: 100)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)

        let baseline = PlayerController(startPosition: start)
        baseline.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)

        let fast = PlayerController(startPosition: start)
        fast.modifiers = RunModifiers(city: .losAngeles, theme: .night, speedScale: 1.18)
        fast.reset(at: start)
        fast.windSpeedBias = 0.99
        XCTAssertEqual(fast.windSpeedBias, 0.18, accuracy: 0.0001)
        fast.windSpeedBias = -0.99
        XCTAssertEqual(fast.windSpeedBias, -0.18, accuracy: 0.0001)
        fast.windSpeedBias = 0.10

        for _ in 0..<120 {
            baseline.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            fast.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        XCTAssertGreaterThan(fast.velocity.x, baseline.velocity.x)
    }

    func testFallSpeedScaleSlowsNormalFallButNotFastFall() {
        let start = CGPoint(x: 0, y: 200)

        let normal = PlayerController(startPosition: start)
        let london = PlayerController(startPosition: start)
        london.modifiers = RunModifiers(city: .london, theme: .day, fallSpeedScale: 0.88)
        london.reset(at: start)

        for _ in 0..<60 {
            normal.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            london.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }

        // Falling in London must be gentler (less negative velocity.y and higher position.y).
        XCTAssertGreaterThan(london.velocity.y, normal.velocity.y)
        XCTAssertGreaterThan(london.position.y, normal.position.y)
        XCTAssertEqual(london.velocity.y, -GameConfig.maxJumpSpeed * 0.88, accuracy: 0.5)

        // Fast fall overrides umbrella float speed immediately.
        london.advance(dt: dt, input: PlayerInput(slideHeld: true, slideJustPressed: true), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(london.isFastFalling)
        XCTAssertEqual(london.velocity.y, GameConfig.fastFallVelocity, accuracy: 0.5)
    }

    func testGravityScaleAndPerfectEdgeWindowScale() {
        let start = CGPoint(x: 0, y: 200)
        let normal = PlayerController(startPosition: start)
        let floaty = PlayerController(startPosition: start)
        floaty.modifiers = RunModifiers(city: .newYork, theme: .rain, gravityScale: 0.90, perfectEdgeWindowScale: 1.15)
        floaty.reset(at: start)

        XCTAssertEqual(floaty.effectivePerfectEdgeWindow, GameConfig.perfectEdgeWindow * 1.15, accuracy: 0.001)

        for _ in 0..<10 {
            normal.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            floaty.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertGreaterThan(floaty.velocity.y, normal.velocity.y)
    }

    func testEnergyGainScaleAndSmashEnergyRefund() {
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)

        let normal = PlayerController(startPosition: start)
        let boosted = PlayerController(startPosition: start)
        boosted.modifiers = RunModifiers(city: .bangkok, theme: .night, energyGainScale: 1.40, smashEnergyRefund: 0.20)
        boosted.reset(at: start)

        normal.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        boosted.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertGreaterThan(boosted.energy, normal.energy)

        // Perfect jump energy gain scales by energyGainScale.
        let beforeNormalJump = normal.energy
        let beforeBoostedJump = boosted.energy
        normal.advance(dt: dt, input: PlayerInput(jumpHeld: true, jumpJustPressed: true), solidRects: [floor], isNearTakeoffEdge: true)
        boosted.advance(dt: dt, input: PlayerInput(jumpHeld: true, jumpJustPressed: true), solidRects: [floor], isNearTakeoffEdge: true)
        let normalGain = normal.energy - beforeNormalJump
        let boostedGain = boosted.energy - beforeBoostedJump
        XCTAssertGreaterThan(boostedGain, normalGain)

        // Dash smash refunds smashEnergyRefund clamped to 0...1.
        boosted.addEnergy(1.0)
        boosted.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        let energyAfterDashStart = boosted.energy
        let smashEvents = boosted.applyObstacleClip(kind: .low)
        XCTAssertEqual(smashEvents, [.smashedObstacle])
        XCTAssertEqual(boosted.energy, min(1.0, energyAfterDashStart + 0.20), accuracy: 0.001)
    }

    func testOneTimeShieldSavesFromAbyssFallThenExpires() {
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 0))
        controller.modifiers = RunModifiers(city: .beijing, theme: .snow, hasOneTimeShield: true)
        controller.reset(at: CGPoint(x: 0, y: 0))
        XCTAssertEqual(controller.shieldCharges, 1)

        var saved = false
        for _ in 0..<240 {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            if events.contains(.shieldSaved) {
                saved = true
                XCTAssertFalse(controller.isDead)
                XCTAssertEqual(controller.shieldCharges, 0)
                XCTAssertGreaterThanOrEqual(controller.position.y, 120)
                // Because advance() sub-steps high-speed motion, one sub-step may tick after shield save.
                XCTAssertGreaterThan(controller.velocity.y, GameConfig.maxJumpSpeed * 1.25)
                XCTAssertLessThanOrEqual(controller.velocity.y, GameConfig.maxJumpSpeed * 1.35 + 0.01)
                XCTAssertGreaterThan(controller.shieldInvulnTimer, 0.80)
                XCTAssertLessThanOrEqual(controller.shieldInvulnTimer, 0.85)
                XCTAssertEqual(controller.airJumpsRemaining, 1)
                break
            }
        }
        XCTAssertTrue(saved)

        // Confirm timer ticks down and a second fall kills normally.
        let initialInvuln = controller.shieldInvulnTimer
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertLessThan(controller.shieldInvulnTimer, initialInvuln)

        var died = false
        for _ in 0..<300 {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            if events.contains(.died(reason: .fall)) {
                died = true
                break
            }
        }
        XCTAssertTrue(died)
        XCTAssertTrue(controller.isDead)
    }

    func testOneTimeShieldSavesFromFatalWallCollision() {
        let floor = CGRect(x: -100, y: 0, width: 120, height: 100)
        let wall = CGRect(x: 20, y: 0, width: 80, height: 220)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        controller.modifiers = RunModifiers(city: .beijing, theme: .snow, hasOneTimeShield: true)
        controller.reset(at: start)
        XCTAssertEqual(controller.shieldCharges, 1)

        var saved = false
        for _ in 0..<40 {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor, wall], isNearTakeoffEdge: false)
            if events.contains(.shieldSaved) {
                saved = true
                XCTAssertFalse(controller.isDead)
                XCTAssertEqual(controller.shieldCharges, 0)
                XCTAssertGreaterThanOrEqual(controller.velocity.y, GameConfig.maxJumpSpeed * 0.95 - 0.5)
                XCTAssertGreaterThanOrEqual(controller.hitbox.minY, wall.maxY - 0.5)
                XCTAssertEqual(controller.shieldInvulnTimer, 0.85, accuracy: 0.001)
                break
            }
        }
        XCTAssertTrue(saved)

        // Player stays alive running forward after the shield vault.
        for _ in 0..<10 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor, wall], isNearTakeoffEdge: false)
            XCTAssertFalse(controller.isDead)
        }
    }
}
