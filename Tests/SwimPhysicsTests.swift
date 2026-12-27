import CoreGraphics
import XCTest
@testable import Verge

final class SwimPhysicsTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    func testEffectiveBedYFlatThenRampsCleanlyToExitTop() {
        let water = SwimWaterVolume(
            id: 1,
            minX: 100,
            maxX: 500,
            surfaceY: 60,
            bedY: -8,
            currentBoostX: 20,
            exitRampSpan: 80,
            exitTopY: 68
        )
        XCTAssertEqual(water.effectiveBedY(atX: 100), -8, accuracy: 0.001)
        XCTAssertEqual(water.effectiveBedY(atX: 420), -8, accuracy: 0.001)
        XCTAssertEqual(water.effectiveBedY(atX: 460), 30, accuracy: 0.001)
        XCTAssertEqual(water.effectiveBedY(atX: 500), 68, accuracy: 0.001)
    }

    func testZeroInputSwimExitsCleanlyOntoBank() {
        let water = SwimWaterVolume(
            id: 7,
            minX: 50,
            maxX: 450,
            surfaceY: 40,
            bedY: -30,
            currentBoostX: 15,
            exitRampSpan: 72,
            exitTopY: 44
        )
        let player = PlayerController(startPosition: CGPoint(x: 60, y: 42))
        player.setSwimWaters([water])

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        var sawSwimming = false
        for _ in 0..<240 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
            if player.isSwimming { sawSwimming = true }
            if events.contains(.exitedWater) { break }
        }

        XCTAssertFalse(player.isDead)
        XCTAssertTrue(sawSwimming)
        XCTAssertTrue(events.contains(where: { if case .enteredWater = $0 { return true }; return false }))
        XCTAssertTrue(events.contains(.exitedWater))
        XCTAssertFalse(player.isSwimming)
        XCTAssertTrue(player.isOnFloor)
        XCTAssertGreaterThanOrEqual(player.hitbox.minY, water.exitTopY - 0.5)
    }

    func testSwimDiveStaysAboveBedAndSurfacesOnRelease() {
        let water = SwimWaterVolume(
            id: 2,
            minX: 0,
            maxX: 1200,
            surfaceY: 40,
            bedY: -32,
            currentBoostX: 0,
            exitRampSpan: 72,
            exitTopY: 40
        )
        let player = PlayerController(startPosition: CGPoint(x: 100, y: 42))
        player.setSwimWaters([water])

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        for _ in 0..<40 {
            player.advance(dt: dt, input: PlayerInput(slideHeld: true), solidRects: [], isNearTakeoffEdge: false)
            XCTAssertGreaterThanOrEqual(player.hitbox.minY, water.bedY - 0.5)
        }
        XCTAssertTrue(player.isSwimming)
        XCTAssertTrue(player.isDiving)
        XCTAssertTrue(events.contains(.diveStarted))
        XCTAssertGreaterThan(player.swimSubmergeDepth, 15)
        let deepDepth = player.swimSubmergeDepth

        for _ in 0..<60 {
            player.advance(dt: dt, input: PlayerInput(slideHeld: false), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertTrue(events.contains(.diveEnded))
        XCTAssertFalse(player.isDiving)
        XCTAssertLessThan(player.swimSubmergeDepth, deepDepth)
    }

    func testDolphinLeapAndHydroDash() {
        let water = SwimWaterVolume(
            id: 3,
            minX: 0,
            maxX: 1200,
            surfaceY: 50,
            bedY: -20,
            currentBoostX: 0,
            exitRampSpan: 72,
            exitTopY: 50
        )
        let player = PlayerController(startPosition: CGPoint(x: 80, y: 52))
        player.setSwimWaters([water])
        player.addEnergy(1.0)

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        // Enter water
        player.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(player.isSwimming)

        // Hydro dash
        let beforeDashVx = player.velocity.x
        player.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(events.contains(.hydroDash))
        XCTAssertGreaterThan(player.velocity.x, beforeDashVx + 180)

        // Let buoy back to surface and leap
        for _ in 0..<25 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        player.advance(dt: dt, input: PlayerInput(jumpHeld: true, jumpJustPressed: true), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(events.contains(.dolphinLeaped))
        XCTAssertFalse(player.isSwimming)
        XCTAssertGreaterThanOrEqual(player.velocity.y, GameConfig.maxJumpSpeed * 0.8)
    }

    func testSwimVolumePreventsAbyssFallDeath() {
        let water = SwimWaterVolume(
            id: 4,
            minX: 0,
            maxX: 600,
            surfaceY: -120,
            bedY: -190,
            currentBoostX: 0,
            exitRampSpan: 60,
            exitTopY: -120
        )
        let player = PlayerController(startPosition: CGPoint(x: 100, y: -115))
        player.setSwimWaters([water])

        for _ in 0..<45 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertFalse(player.isDead)
        XCTAssertTrue(player.isSwimming)
    }

    func testSwimDragDiveSpeedEnergyAndExitMomentumRestore() {
        let water = SwimWaterVolume(
            id: 5,
            minX: 400,
            maxX: 1400,
            surfaceY: 40,
            bedY: -30,
            currentBoostX: 0,
            exitRampSpan: 80,
            exitTopY: 40
        )
        let runway = CGRect(x: -50, y: 0, width: 450, height: 40)
        let player = PlayerController(startPosition: CGPoint(x: 10, y: 50))
        player.setSwimWaters([water])

        // Sprint up to high speed on dry ground before plunging into the pool.
        for _ in 0..<90 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
            if player.position.x >= water.minX { break }
        }
        let preSwimVx = player.velocity.x
        let energyBefore = player.energy

        // Cruise settles noticeably below pre-swim sprint speed while recovering energy.
        for _ in 0..<70 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
        }
        let cruiseVx = player.velocity.x
        XCTAssertTrue(player.isSwimming)
        XCTAssertLessThan(cruiseVx, preSwimVx, "Water drag should slow sprint speed down to a readable swim pace")
        XCTAssertGreaterThan(player.energy, energyBefore, "Swimming should gently recover stroke energy")

        // Diving is slower and heavier than surface cruising.
        for _ in 0..<60 {
            player.advance(dt: dt, input: PlayerInput(slideHeld: true), solidRects: [runway], isNearTakeoffEdge: false)
        }
        let diveVx = player.velocity.x
        XCTAssertLessThan(diveVx, cruiseVx, "Diving underwater should feel heavier and slower than surface cruising")

        // Exiting onto the bank restores pre-swim momentum for the following uphill.
        for _ in 0..<600 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
            if !player.isSwimming { break }
        }
        XCTAssertFalse(player.isSwimming)
        XCTAssertGreaterThanOrEqual(player.velocity.x, preSwimVx * 0.88, "Exiting water should restore most pre-swim momentum")
    }
}
