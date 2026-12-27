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

    /// Steps a fresh flight at `fps` and returns the controller.
    private func flying(at fps: Double, start: CGPoint, solids: [CGRect]) -> PlayerController {
        let controller = PlayerController(startPosition: start)
        controller.addEnergy(1.0)
        controller.advance(dt: 1.0 / fps, input: PlayerInput(flightJustPressed: true), solidRects: solids, isNearTakeoffEdge: false)
        return controller
    }

    func testUnheldFlightHoldsCruiseHeightInsteadOfDroppingBackToTheRoof() {
        for fps in [60.0, 120.0] {
            let roof = CGRect(x: -200, y: -280, width: 20_000, height: 460) // top 180
            let controller = PlayerController(startPosition: CGPoint(x: 0, y: 189))
            for _ in 0..<3 {
                controller.advance(dt: 1.0 / fps, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
            }
            controller.addEnergy(1.0)
            controller.advance(dt: 1.0 / fps, input: PlayerInput(flightJustPressed: true), solidRects: [roof], isNearTakeoffEdge: false)
            var cruiseAt: TimeInterval = -1
            var frames = 0
            while controller.isFlying && controller.flightElapsed < 1.4 {
                controller.advance(dt: 1.0 / fps, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
                frames += 1
                if cruiseAt < 0 && controller.position.y >= GameConfig.flightCruiseY - 2 {
                    cruiseAt = Double(frames) / fps
                }
            }
            XCTAssertGreaterThan(cruiseAt, 0.3, "takeoff should ease up, not snap (\(fps) fps)")
            XCTAssertLessThan(cruiseAt, 0.7, "takeoff should reach cruise within the rise window (\(fps) fps)")
            XCTAssertEqual(controller.position.y, GameConfig.flightCruiseY, accuracy: 3,
                           "with no finger down the runner holds cruise instead of sinking back to the roof (\(fps) fps)")
        }
    }

    func testPressAndLiftChangeVerticalSpeedGraduallyAndReleaseGlidesLevelFirst() {
        for fps in [60.0, 120.0] {
            let dt = 1.0 / fps
            // Start low so the climb has room below the ceiling.
            let controller = flying(at: fps, start: CGPoint(x: 0, y: 120), solids: [])
            while controller.flightElapsed < 0.9 {
                controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            }
            // A frame may be split into sub-steps; each may change speed by accel * substep.
            let maxFrameStep = GameConfig.flightSteerAccel * CGFloat(dt) + 0.01
            var previousVy = controller.velocity.y
            // 0.1 s of climb stays below the ceiling, so only steering shapes the speed.
            for _ in 0..<Int(fps * 0.1) {
                controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [], isNearTakeoffEdge: false)
                XCTAssertLessThan(controller.position.y, GameConfig.flightMaxY - 1)
                XCTAssertLessThanOrEqual(abs(controller.velocity.y - previousVy), maxFrameStep, "press must not jerk (\(fps) fps)")
                previousVy = controller.velocity.y
            }
            XCTAssertGreaterThan(controller.velocity.y, GameConfig.flightClimbSpeed * 0.6, "hold builds up to climb speed (\(fps) fps)")

            let releaseY = controller.position.y
            var levelFrames = 0
            for _ in 0..<Int(fps * 0.1) {
                controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
                XCTAssertLessThanOrEqual(abs(controller.velocity.y - previousVy), maxFrameStep, "lift must not jerk (\(fps) fps)")
                previousVy = controller.velocity.y
                if controller.velocity.y >= -1 { levelFrames += 1 }
            }
            XCTAssertGreaterThan(levelFrames, Int(fps * 0.05), "release glides level before descending (\(fps) fps)")
            XCTAssertGreaterThan(controller.position.y, releaseY - 4, "no immediate drop on lift (\(fps) fps)")

            for _ in 0..<Int(fps * 0.35) where controller.isFlying {
                controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            }
            XCTAssertLessThan(controller.position.y, releaseY - 30, "after the level glide the runner descends (\(fps) fps)")
        }
    }

    func testQuickTapClimbsBrieflyEvenWhenItEndsBeforeTheNextFrame() {
        let dt = 1.0 / 60.0
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 200), solids: [])
        while controller.flightElapsed < 0.9 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        let before = controller.position.y
        // Press and release both land before this frame: only jumpJustPressed survives.
        controller.advance(dt: dt, input: PlayerInput(jumpJustPressed: true), solidRects: [], isNearTakeoffEdge: false)
        for _ in 0..<8 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertGreaterThan(controller.position.y, before + 3, "a tap should read as a small climb")
    }

    func testWallBumpCostsNoFlightTimeAndClearsWithOneBump() {
        let dt = 1.0 / 60.0
        let roof = CGRect(x: -200, y: -280, width: 20_000, height: 460)
        let wall = CGRect(x: 300, y: -280, width: 120, height: 542) // top 262, just above cruise feet
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 200), solids: [roof, wall])
        var bumps = 0
        var timerAtBump: TimeInterval = 0
        var elapsedAtBump: TimeInterval = 0
        var cleared = false
        for _ in 0..<150 where controller.isFlying {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [roof, wall], isNearTakeoffEdge: false)
            if events.contains(.flightWallBump) {
                bumps += 1
                timerAtBump = controller.flightTimer
                elapsedAtBump = controller.flightElapsed
            }
            XCTAssertFalse(controller.hitbox.intersects(wall))
            if controller.hitbox.minX > wall.maxX { cleared = true; break }
        }
        XCTAssertEqual(bumps, 1, "one contact, one bump")
        XCTAssertEqual(timerAtBump, GameConfig.flightDuration - elapsedAtBump, accuracy: 0.001,
                       "the wall already stops progress; it must not also cut flight time")
        XCTAssertTrue(cleared, "sliding up the face carries the runner over a wall below the ceiling")
        for _ in 0..<20 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [roof, wall], isNearTakeoffEdge: false)
        }
        XCTAssertLessThan(controller.position.y, GameConfig.flightMaxY - 1, "after clearing, the assisted climb stops short of the ceiling")
    }

    func testDescendingOntoARoofEdgeLandsOnItWithoutABump() {
        let dt = 1.0 / 60.0
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 200), solids: [])
        while controller.flightElapsed < 0.8 {
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: true), solidRects: [], isNearTakeoffEdge: false)
        }
        // Roof top 12 pt below the feet, starting just ahead.
        let roof = CGRect(x: controller.hitbox.maxX + 6, y: -280, width: 400, height: controller.hitbox.minY - 12 + 280)
        var bumped = false
        var landed = false
        for _ in 0..<60 where controller.isFlying {
            let events = controller.advance(dt: dt, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
            if events.contains(.flightWallBump) { bumped = true }
            XCTAssertFalse(controller.hitbox.intersects(roof))
            if controller.hitbox.minX > roof.minX + 8 && abs(controller.hitbox.minY - roof.maxY) < 0.6 { landed = true; break }
        }
        XCTAssertFalse(bumped, "a roof edge within reach of the descent is a landing, not a wall")
        XCTAssertTrue(landed)
    }

    func testFlightEndingOverAGapGlidesOntoTheNextRoofInReach() {
        for fps in [60.0, 120.0] {
            let dt = 1.0 / fps
            // Find where an unheld flight ends, then put a gap right there.
            let runway = CGRect(x: -200, y: -280, width: 20_000, height: 460)
            let probe = PlayerController(startPosition: CGPoint(x: 0, y: 189))
            probe.addEnergy(1.0)
            probe.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [runway], isNearTakeoffEdge: false)
            while probe.isFlying {
                probe.advance(dt: dt, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
            }
            let gapStart = probe.position.x - 60
            let gap: CGFloat = 140
            let a = CGRect(x: -200, y: -280, width: gapStart + 200, height: 460)
            let b = CGRect(x: gapStart + gap, y: -280, width: 800, height: 460)

            let controller = PlayerController(startPosition: CGPoint(x: 0, y: 189))
            controller.addEnergy(1.0)
            controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [a, b], isNearTakeoffEdge: false)
            var landedOnB = false
            var wasFlying = true
            for _ in 0..<Int(fps * 5) {
                controller.advance(dt: dt, input: PlayerInput(), solidRects: [a, b], isNearTakeoffEdge: false)
                XCTAssertFalse(controller.isDead, "a roof \(gap) pt past the gap must be caught (\(fps) fps)")
                if wasFlying && !controller.isFlying {
                    wasFlying = false
                    XCTAssertLessThan(controller.position.x, b.minX, "the flight itself must end over the gap (\(fps) fps)")
                }
                // Landing ends the glide, and the first walking step may already be on the roof.
                if !controller.isFlying && controller.velocity.y == 0 && controller.position.x > b.minX {
                    landedOnB = true
                    break
                }
                // Landed back on roof A means the gap was not crossed.
                if !controller.isFlying && controller.velocity.y == 0 && controller.position.x < a.maxX - 1 { break }
            }
            XCTAssertTrue(landedOnB, "flight ending over the gap lands on the next roof (\(fps) fps); probe end \(probe.position.x), A ends \(a.maxX), B starts \(b.minX), runner \(controller.position) dead=\(controller.isDead)")
        }
    }

    func testFlightEndingOverAWideGapStillReachesARoofInsideTheLookahead() {
        for fps in [60.0, 120.0] {
            let dt = 1.0 / fps
            let runway = CGRect(x: -200, y: -280, width: 20_000, height: 460)
            let probe = PlayerController(startPosition: CGPoint(x: 0, y: 189))
            probe.addEnergy(1.0)
            probe.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [runway], isNearTakeoffEdge: false)
            while probe.isFlying {
                probe.advance(dt: dt, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
            }
            // Inside the 0.6 s flight-speed look-ahead, but farther than one second at the
            // slowed pace the runner drops to when flight ends.
            let gapStart = probe.position.x - 40
            let gap: CGFloat = 300
            let a = CGRect(x: -200, y: -280, width: gapStart + 200, height: 460)
            let b = CGRect(x: gapStart + gap, y: -280, width: 1_200, height: 460)

            let controller = PlayerController(startPosition: CGPoint(x: 0, y: 189))
            controller.addEnergy(1.0)
            controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [a, b], isNearTakeoffEdge: false)
            var landedOnB = false
            var endedOverGap = false
            for _ in 0..<Int(fps * 6) {
                let wasFlying = controller.isFlying
                controller.advance(dt: dt, input: PlayerInput(), solidRects: [a, b], isNearTakeoffEdge: false)
                XCTAssertFalse(controller.isDead, "a roof inside the look-ahead must be caught (\(fps) fps)")
                if wasFlying && !controller.isFlying {
                    endedOverGap = controller.position.x < b.minX && controller.hitbox.maxX < b.minX
                }
                if !controller.isFlying && controller.velocity.y == 0 && controller.position.x > b.minX {
                    landedOnB = true
                    break
                }
            }
            XCTAssertTrue(endedOverGap, "flight must end before the far roof (\(fps) fps)")
            XCTAssertTrue(landedOnB, "the slowed glide still reaches the roof (\(fps) fps); runner \(controller.position) dead=\(controller.isDead)")
        }
    }

    func testFlightEndingFarFromAnyRoofStillFalls() {
        let dt = 1.0 / 60.0
        let a = CGRect(x: -200, y: -280, width: 1_000, height: 460)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: 189))
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [a], isNearTakeoffEdge: false)
        while controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [a], isNearTakeoffEdge: false)
        }
        XCTAssertLessThanOrEqual(controller.flightGlideTimer, GameConfig.flightGlideDuration + 0.001,
                                 "no roof in reach: the glide does not stretch")
        for _ in 0..<240 where !controller.isDead {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [a], isNearTakeoffEdge: false)
        }
        XCTAssertTrue(controller.isDead, "with nothing to land on the runner still falls")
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

    func testReleasingAgainstAWallLetsTheFlyerDescendInsteadOfSticking() {
        let dt = 1.0 / 60.0
        // Taller than the flight ceiling, with open air underneath so a descent has somewhere to go.
        let wall = CGRect(x: 80, y: 40, width: 80, height: 280) // top 320, above flightMaxY
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 180), solids: [wall])

        var bumped = false
        for _ in 0..<40 where controller.isFlying && !bumped {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            if events.contains(.flightWallBump) { bumped = true }
            XCTAssertFalse(controller.hitbox.intersects(wall))
        }
        XCTAssertTrue(bumped, "the climb should reach the wall")
        let stuckY = controller.position.y
        XCTAssertEqual(controller.velocity.x, 0, accuracy: 0.1, "the wall holds the forward push while the face blocks")

        // Finger released. The runner is still against the face and must be able to drop.
        for _ in 0..<24 where controller.isFlying {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [wall], isNearTakeoffEdge: false)
            XCTAssertFalse(controller.hitbox.intersects(wall))
            XCTAssertLessThanOrEqual(controller.hitbox.maxX, wall.minX + 0.6)
        }
        XCTAssertLessThan(controller.position.y, stuckY - 20, "a released finger must descend along the wall, not stay pinned")
        XCTAssertLessThan(controller.velocity.y, 0)

        // Climbing again still slides up the face, and leaving the wall gives the speed back.
        var leftWall = false
        for _ in 0..<50 where controller.isFlying {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(controller.hitbox.intersects(wall))
            if controller.hitbox.minX > wall.maxX {
                leftWall = true
                break
            }
        }
        // The wall is taller than the ceiling, so the runner cannot fly over it. Speed stays held
        // while the face blocks, and the descent above is the way out.
        XCTAssertFalse(leftWall)
        XCTAssertEqual(controller.velocity.x, 0, accuracy: 0.1)
    }

    func testClearingAWallRestoresTheSpeedTheWallHeld() {
        let dt = 1.0 / 60.0
        let wall = CGRect(x: 70, y: 150, width: 36, height: 70) // top 220, below the ceiling
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 160), solids: [wall])
        var speedBeforeBump: CGFloat = 0
        var restored = false
        for _ in 0..<90 where controller.isFlying {
            let before = controller.velocity.x
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true),
                solidRects: [wall],
                isNearTakeoffEdge: false
            )
            if events.contains(.flightWallBump) {
                speedBeforeBump = before
                XCTAssertEqual(controller.velocity.x, 0, accuracy: 0.1, "the wall holds the forward push")
            }
            XCTAssertFalse(controller.hitbox.intersects(wall))
            if speedBeforeBump > 0 && controller.hitbox.minX > wall.maxX {
                XCTAssertGreaterThan(controller.velocity.x, speedBeforeBump * 0.8, "clearing the wall gives the flight speed back")
                restored = true
                break
            }
        }
        XCTAssertGreaterThan(speedBeforeBump, 200)
        XCTAssertTrue(restored)
    }

    func testHallwayUpperFacadeGuidesFlyerDownUnderOverhangInsteadOfSticking() {
        let dt = 1.0 / 60.0
        let floor = CGRect(x: 80, y: 0, width: 280, height: 100)       // top 100
        let ceiling = CGRect(x: 80, y: 165, width: 280, height: 320)   // overhang 165...485 (above flightMaxY)
        let solids = [floor, ceiling]
        let controller = flying(at: 60, start: CGPoint(x: 0, y: 230), solids: solids)

        var enteredCorridor = false
        var speedRestored = false
        for _ in 0..<180 where controller.isFlying {
            controller.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: true), // holding UP into the hallway facade!
                solidRects: solids,
                isNearTakeoffEdge: false
            )
            XCTAssertFalse(controller.isDead)
            XCTAssertFalse(controller.hitbox.intersects(ceiling))
            if controller.hitbox.minX > ceiling.minX && controller.hitbox.maxY <= ceiling.minY + 1 {
                enteredCorridor = true
                if controller.velocity.x > 200 {
                    speedRestored = true
                    break
                }
            }
        }
        XCTAssertTrue(enteredCorridor, "Flyer pressing UP against a hallway upper facade must guide under into the corridor instead of sticking")
        XCTAssertTrue(speedRestored, "Forward flight speed must restore once clear beneath the hallway overhang")
    }
}
