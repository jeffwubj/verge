import CoreGraphics
import XCTest
@testable import Verge

final class PlayerControllerFlightTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0
    private let maxReadableStep: CGFloat = 10

    private func startFlight(
        at start: CGPoint,
        solids: [CGRect],
        grounded: Bool = false
    ) -> PlayerController {
        let controller = PlayerController(startPosition: start)
        if grounded {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: solids, isNearTakeoffEdge: false)
        }
        controller.addEnergy(1.0)
        let events = controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: solids,
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(events.contains(.flightStarted))
        XCTAssertTrue(controller.isFlying)
        return controller
    }

    func testTakeoffFromLowRoofRisesSmoothlyWithoutSnappingToFlightMinY() {
        let roof = CGRect(x: -100, y: -280, width: 4_000, height: 318) // topY = 38
        let start = CGPoint(x: 0, y: roof.maxY + GameConfig.playerHeight * 0.5)
        XCTAssertLessThan(start.y, GameConfig.flightMinY)

        let controller = PlayerController(startPosition: start)
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)

        var previousY = controller.position.y
        controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: [roof],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isFlying)
        XCTAssertLessThan(controller.position.y - previousY, maxReadableStep)
        XCTAssertLessThan(controller.position.y, GameConfig.flightMinY)

        var peakStep: CGFloat = 0
        for _ in 0..<40 where controller.isFlying {
            previousY = controller.position.y
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
            let step = abs(controller.position.y - previousY)
            peakStep = max(peakStep, step)
            XCTAssertLessThan(step, maxReadableStep)
        }
        XCTAssertGreaterThan(controller.position.y, start.y + 40)
        XCTAssertLessThan(peakStep, maxReadableStep)
    }

    func testTakeoffUnderHallwayCeilingStopsAtTheUnderside() {
        let building = CGRect(x: -80, y: -280, width: 900, height: 460) // roof at 180
        let ceiling = CGRect(x: -80, y: 244, width: 900, height: 280) // underside 244, top 524
        let start = CGPoint(x: 0, y: building.maxY + GameConfig.playerHeight * 0.5)
        let controller = startFlight(at: start, solids: [building, ceiling], grounded: true)

        var previousY = controller.position.y
        var hitCeiling = false
        for _ in 0..<50 where controller.isFlying {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [building, ceiling],
                isNearTakeoffEdge: false
            )
            let step = abs(controller.position.y - previousY)
            XCTAssertLessThan(step, maxReadableStep, "ceiling contact must not snap the runner onto the facade")
            XCTAssertLessThanOrEqual(controller.hitbox.maxY, ceiling.minY + 0.6)
            XCTAssertFalse(controller.hitbox.intersects(ceiling))
            if controller.hitbox.maxY >= ceiling.minY - 0.6 {
                hitCeiling = true
            }
            previousY = controller.position.y
        }

        XCTAssertTrue(hitCeiling)
        XCTAssertLessThan(controller.position.y, 260)
    }

    func testTallWallKeepsFlyerOnTheNearFaceUntilTheFeetClear() {
        let wall = CGRect(x: 70, y: -280, width: 220, height: 560) // top 280, above flightMaxY
        let controller = startFlight(at: CGPoint(x: 0, y: 189), solids: [])

        var sawBump = false
        var previousY = controller.position.y
        for _ in 0..<90 where controller.isFlying {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(controller.isDead)
            XCTAssertFalse(controller.hitbox.intersects(wall), "flight must not enter the wall volume")
            XCTAssertLessThan(abs(controller.position.y - previousY), maxReadableStep + 2)
            if events.contains(.flightWallBump) {
                sawBump = true
            }
            if sawBump {
                XCTAssertLessThanOrEqual(controller.hitbox.maxX, wall.minX + 0.6)
                XCTAssertLessThan(controller.hitbox.minY, wall.maxY)
            }
            previousY = controller.position.y
        }

        XCTAssertTrue(sawBump)
        XCTAssertLessThanOrEqual(controller.hitbox.maxX, wall.minX + 0.6)
    }

    func testSlightlyTallerRoofDoesNotPopTheFlyerOntoTheTop() {
        let lowRoof = CGRect(x: -200, y: -280, width: 220, height: 460) // top 180
        let tall = CGRect(x: 40, y: -280, width: 240, height: 500) // top 220
        let start = CGPoint(x: 0, y: lowRoof.maxY + GameConfig.playerHeight * 0.5)
        let controller = startFlight(at: start, solids: [lowRoof], grounded: true)

        var previousY = controller.position.y
        var sawBump = false
        for _ in 0..<40 where controller.isFlying {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(),
                solidRects: [lowRoof, tall],
                isNearTakeoffEdge: false
            )
            let stepUp = controller.position.y - previousY
            XCTAssertLessThan(stepUp, maxReadableStep, "a taller roof must be climbed, not snapped onto")
            if events.contains(.flightWallBump) {
                sawBump = true
                XCTAssertLessThanOrEqual(controller.hitbox.maxX, tall.minX + 0.6)
                XCTAssertLessThan(controller.hitbox.minY, tall.maxY)
            }
            XCTAssertFalse(controller.hitbox.intersects(tall))
            previousY = controller.position.y
        }
        XCTAssertTrue(sawBump)
    }

    func testThinVerticalWallBlocksWithoutTeleportingToTheTop() {
        let thin = CGRect(x: 80, y: 120, width: 4, height: 140) // top 260
        let controller = startFlight(at: CGPoint(x: 0, y: 200), solids: [])

        var previous = controller.position
        var sawBump = false
        var cleared = false
        for _ in 0..<80 where controller.isFlying {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [thin],
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(controller.hitbox.intersects(thin))
            XCTAssertLessThan(abs(controller.position.y - previous.y), maxReadableStep + 2)
            if events.contains(.flightWallBump) {
                sawBump = true
                XCTAssertLessThanOrEqual(controller.hitbox.maxX, thin.minX + 0.6)
                XCTAssertLessThan(controller.hitbox.minY, thin.maxY)
            }
            if sawBump && controller.hitbox.minY >= thin.maxY - 0.1 {
                cleared = true
                break
            }
            previous = controller.position
        }

        XCTAssertTrue(sawBump)
        XCTAssertTrue(cleared, "holding climb should carry the runner over a thin wall")
    }

    func testThinSlabStopsAnUpwardFlightAtTheUnderside() {
        let slab = CGRect(x: 40, y: 210, width: 220, height: 32) // crane-like 32pt slab
        let controller = startFlight(at: CGPoint(x: 0, y: 150), solids: [])

        var previousY = controller.position.y
        var blockedBelow = false
        for _ in 0..<50 where controller.isFlying {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [slab],
                isNearTakeoffEdge: false
            )
            XCTAssertLessThan(abs(controller.position.y - previousY), maxReadableStep + 2)
            if controller.hitbox.maxX > slab.minX + 1 && controller.hitbox.minX < slab.maxX - 1 {
                XCTAssertFalse(controller.hitbox.intersects(slab))
                XCTAssertLessThanOrEqual(
                    controller.hitbox.maxY,
                    slab.minY + 0.6,
                    "rising into a thin slab must stop underneath instead of emerging on top"
                )
                blockedBelow = true
            }
            previousY = controller.position.y
        }
        XCTAssertTrue(blockedBelow)
    }

    func testDescendingOntoThinSlabLandsOnTheTopWithoutFallingThrough() {
        let controller = startFlight(at: CGPoint(x: 0, y: 250), solids: [])
        for _ in 0..<6 {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [], isNearTakeoffEdge: false)
        }

        let slab = CGRect(x: controller.position.x + 8, y: 168, width: 420, height: 32)
        var landed = false
        var previousY = controller.position.y
        for _ in 0..<70 where controller.isFlying {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: false),
                solidRects: [slab],
                isNearTakeoffEdge: false
            )
            XCTAssertLessThan(abs(controller.position.y - previousY), maxReadableStep + 2)
            XCTAssertFalse(controller.hitbox.intersects(slab))
            if controller.hitbox.minX > slab.minX + 8,
               controller.hitbox.maxX < slab.maxX - 8,
               abs(controller.hitbox.minY - slab.maxY) <= 0.6 {
                landed = true
                break
            }
            previousY = controller.position.y
        }
        XCTAssertTrue(landed, "a descending flyer should settle on the thin slab")
    }

    func testHoldClimbAndReleaseDescendRemainReadable() {
        let controller = startFlight(at: CGPoint(x: 0, y: 180), solids: [])

        var previousY = controller.position.y
        for _ in 0..<45 {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [], isNearTakeoffEdge: false)
            XCTAssertLessThan(abs(controller.position.y - previousY), maxReadableStep)
            previousY = controller.position.y
        }
        let peakY = controller.position.y
        XCTAssertGreaterThan(peakY, 240)
        XCTAssertLessThanOrEqual(peakY, GameConfig.flightMaxY + 0.01)

        for _ in 0..<24 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: false), solidRects: [], isNearTakeoffEdge: false)
            XCTAssertLessThan(abs(controller.position.y - previousY), maxReadableStep)
            previousY = controller.position.y
        }
        XCTAssertLessThan(controller.position.y, peakY - 15)
        XCTAssertGreaterThanOrEqual(controller.position.y, GameConfig.flightMinY - 0.01)
    }

    func testSwipeDownExitsFlightAndTimeoutGlidesOutClearOfSolids() {
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let diver = startFlight(at: start, solids: [floor], grounded: true)
        for _ in 0..<12 where diver.isFlying {
            diver.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            if diver.hitbox.minY > floor.maxY + 16 {
                break
            }
        }
        let dive = diver.advance(
            dt: dt,
            input: PlayerInput(slideJustPressed: true),
            solidRects: [floor],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(dive.contains(.flightEnded))
        XCTAssertFalse(diver.isFlying)
        XCTAssertTrue(diver.isFastFalling)

        let wall = CGRect(x: 50, y: -40, width: 90, height: 250)
        let cruiser = startFlight(at: CGPoint(x: 0, y: 140), solids: [])
        var endEvents: [PlayerEvent] = []
        for _ in 0..<220 {
            let events = cruiser.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(cruiser.hitbox.intersects(wall))
            if events.contains(.flightEnded) {
                endEvents = events
                break
            }
        }
        XCTAssertTrue(endEvents.contains(.flightEnded))
        XCTAssertFalse(cruiser.isFlying)
        XCTAssertGreaterThan(cruiser.flightGlideTimer, 0)
        XCTAssertFalse(cruiser.hitbox.intersects(wall))
    }
}
