import CoreGraphics
import XCTest
@testable import Verge

final class SlopePhysicsTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    // MARK: - TerrainPrimitives Tests

    func testSlopeSurfaceExactEndpointsAndDerivatives() {
        let downhill = SlopeSurface(
            minX: 100,
            maxX: 700,
            startY: 200,
            endY: 80,
            profile: .grandDownhill(kickerAngleRadians: 0.24)
        )
        XCTAssertEqual(downhill.surfaceY(atX: 100), 200, accuracy: 0.001)
        XCTAssertEqual(downhill.surfaceY(atX: 700), 80, accuracy: 0.001)
        XCTAssertEqual(downhill.derivative(atX: 100), 0, accuracy: 0.001)
        XCTAssertLessThan(downhill.derivative(atX: 350), -0.1)
        XCTAssertGreaterThan(downhill.derivative(atX: 700), 0.1)
        XCTAssertEqual(downhill.kickerMinX, 616)
        XCTAssertNil(downhill.apexMinX)

        let uphill = SlopeSurface(
            minX: 100,
            maxX: 500,
            startY: 60,
            endY: 180,
            profile: .grandUphill
        )
        XCTAssertEqual(uphill.surfaceY(atX: 100), 60, accuracy: 0.001)
        XCTAssertEqual(uphill.surfaceY(atX: 500), 180, accuracy: 0.001)
        XCTAssertEqual(uphill.derivative(atX: 100), 0, accuracy: 0.001)
        XCTAssertGreaterThan(uphill.derivative(atX: 500), uphill.derivative(atX: 300))
        XCTAssertEqual(uphill.apexMinX, 428)
        XCTAssertNil(uphill.kickerMinX)

        let ramp = SlopeSurface(minX: 0, maxX: 200, startY: 40, endY: 100, profile: .ramp)
        XCTAssertEqual(ramp.surfaceY(atX: 0), 40, accuracy: 0.001)
        XCTAssertEqual(ramp.surfaceY(atX: 100), 70, accuracy: 0.001)
        XCTAssertEqual(ramp.surfaceY(atX: 200), 100, accuracy: 0.001)
        XCTAssertEqual(ramp.derivative(atX: 100), 0.3, accuracy: 0.001)
    }

    func testGrandDownhillMonotonicBeforeKickerAndNoKickerVariant() {
        let withKicker = SlopeSurface(
            minX: 0,
            maxX: 600,
            startY: 220,
            endY: 60,
            profile: .grandDownhill(kickerAngleRadians: 0.25)
        )
        let kickerStart = withKicker.kickerMinX!
        var prevY = withKicker.surfaceY(atX: 0)
        var x: CGFloat = 10
        while x <= kickerStart {
            let y = withKicker.surfaceY(atX: x)
            XCTAssertLessThanOrEqual(y, prevY + 0.001)
            prevY = y
            x += 10
        }

        let noKicker = SlopeSurface(
            minX: 0,
            maxX: 600,
            startY: 220,
            endY: 60,
            profile: .grandDownhill(kickerAngleRadians: 0)
        )
        XCTAssertNil(noKicker.kickerMinX)
        prevY = noKicker.surfaceY(atX: 0)
        x = 10
        while x <= 600 {
            let y = noKicker.surfaceY(atX: x)
            XCTAssertLessThanOrEqual(y, prevY + 0.001)
            prevY = y
            x += 10
        }
    }

    // MARK: - PlayerController Slope Physics Tests

    func testDownhillSlopeAcceleratesAndGrantsSlideEnergy() {
        let slope = SlopeSurface(
            minX: 0,
            maxX: 900,
            startY: 220,
            endY: 40,
            profile: .grandDownhill(kickerAngleRadians: 0.22)
        )
        let startY = slope.surfaceY(atX: 10) + GameConfig.playerHeight * 0.5
        let player = PlayerController(startPosition: CGPoint(x: 10, y: startY))
        player.setSlopeSurfaces([slope])

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        let initialSpeed = player.velocity.x
        let initialEnergy = player.energy

        for _ in 0..<90 {
            player.advance(dt: dt, input: PlayerInput(slideHeld: true), solidRects: [], isNearTakeoffEdge: false)
        }

        XCTAssertFalse(player.isDead)
        XCTAssertTrue(events.contains(.enteredSlope(uphill: false)))
        XCTAssertGreaterThan(player.velocity.x, initialSpeed + 120)
        XCTAssertGreaterThan(player.energy, initialEnergy + 0.08)
    }

    func testUphillSlopeNeverStallsAndTriggersApexLaunch() {
        let slope = SlopeSurface(
            minX: 0,
            maxX: 400,
            startY: 60,
            endY: 200,
            profile: .grandUphill
        )
        let startY = slope.surfaceY(atX: 10) + GameConfig.playerHeight * 0.5
        let player = PlayerController(startPosition: CGPoint(x: 10, y: startY))
        player.setSlopeSurfaces([slope])

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        var jumpedAtApex = false
        for _ in 0..<180 {
            let nearApex = player.position.x >= (slope.apexMinX ?? 999) + 10 && !jumpedAtApex && player.isOnSlope
            if nearApex { jumpedAtApex = true }
            player.advance(
                dt: dt,
                input: PlayerInput(jumpHeld: nearApex, jumpJustPressed: nearApex),
                solidRects: [],
                isNearTakeoffEdge: false
            )
            XCTAssertGreaterThanOrEqual(player.velocity.x, 150)
            if jumpedAtApex { break }
        }

        XCTAssertFalse(player.isDead)
        XCTAssertTrue(events.contains(.enteredSlope(uphill: true)))
        XCTAssertTrue(events.contains(.apexLaunch))
        XCTAssertGreaterThanOrEqual(player.velocity.y, GameConfig.maxJumpSpeed * 1.05)
        XCTAssertGreaterThan(player.flightGlideTimer, 0)
    }

    func testDownhillKickerJumpFiresBoost() {
        let slope = SlopeSurface(
            minX: 0,
            maxX: 600,
            startY: 200,
            endY: 60,
            profile: .grandDownhill(kickerAngleRadians: 0.28)
        )
        let startX = slope.kickerMinX! + 8
        let startY = slope.surfaceY(atX: startX) + GameConfig.playerHeight * 0.5
        let player = PlayerController(startPosition: CGPoint(x: startX, y: startY))
        player.setSlopeSurfaces([slope])

        var events: [TerrainEvent] = []
        player.onTerrainEvent = { events.append($0) }

        // Land onto slope first
        player.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(player.isOnSlope)

        // Jump inside kicker zone
        player.advance(
            dt: dt,
            input: PlayerInput(jumpHeld: true, jumpJustPressed: true),
            solidRects: [],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(events.contains(.kickerBoost))
        XCTAssertGreaterThan(player.velocity.y, GameConfig.maxJumpSpeed * 0.65)
    }

    func testSlopeSuppressesFalseLeftWallDeath() {
        let slope = SlopeSurface(minX: 100, maxX: 500, startY: 160, endY: 80, profile: .ramp)
        let wallUnderSlope = CGRect(x: 240, y: 0, width: 120, height: slope.surfaceY(atX: 240))
        let startY = slope.surfaceY(atX: 120) + GameConfig.playerHeight * 0.5
        let player = PlayerController(startPosition: CGPoint(x: 120, y: startY))
        player.setSlopeSurfaces([slope])

        for _ in 0..<80 {
            player.advance(dt: dt, input: PlayerInput(), solidRects: [wallUnderSlope], isNearTakeoffEdge: false)
        }
        XCTAssertFalse(player.isDead)
        XCTAssertGreaterThan(player.position.x, 300)
    }

    // MARK: - ViewportCamera Terrain Hint Tests

    func testViewportCameraTerrainHintsAndTilt() {
        let downhillY = ViewportCamera.targetCameraY(
            playerY: 40,
            isOnFloor: true,
            velocityX: 400,
            terrainHint: .downhill(minY: -20, maxY: 200)
        )
        XCTAssertLessThan(downhillY, 56)

        let uphillY = ViewportCamera.targetCameraY(
            playerY: 260,
            isOnFloor: true,
            velocityX: 400,
            terrainHint: .uphill(minY: 60, maxY: 280)
        )
        XCTAssertGreaterThan(uphillY, 262)

        let swimY = ViewportCamera.targetCameraY(
            playerY: 20,
            isOnFloor: false,
            velocityX: 220,
            terrainHint: .swim(surfaceY: 40, bedY: -24)
        )
        XCTAssertEqual(swimY, 58, accuracy: 0.001)

        let subwayY = ViewportCamera.targetCameraY(
            playerY: 100,
            isOnFloor: true,
            velocityX: 300,
            terrainHint: .subway(baseY: 80)
        )
        XCTAssertEqual(subwayY, 122, accuracy: 0.001)

        XCTAssertEqual(
            ViewportCamera.targetZoom(velocityX: 160, isFlying: false, dashZoomPunch: 0, terrainHint: .downhill(minY: 0, maxY: 200)),
            1.10,
            accuracy: 0.001
        )
        XCTAssertEqual(
            ViewportCamera.targetZoom(velocityX: 160, isFlying: false, dashZoomPunch: 0, terrainHint: .subway(baseY: 0)),
            1.08,
            accuracy: 0.001
        )

        XCTAssertEqual(
            ViewportCamera.targetTiltRadians(slopeAngle: -0.5, terrainHint: .downhill(minY: 0, maxY: 200), reduceMotion: true),
            0,
            accuracy: 0.0001
        )
        let clampedNeg = ViewportCamera.targetTiltRadians(slopeAngle: -1.0, terrainHint: .downhill(minY: 0, maxY: 200), reduceMotion: false)
        XCTAssertGreaterThanOrEqual(clampedNeg, -0.035)
        let clampedPos = ViewportCamera.targetTiltRadians(slopeAngle: 1.0, terrainHint: .uphill(minY: 0, maxY: 200), reduceMotion: false)
        XCTAssertLessThanOrEqual(clampedPos, 0.031)
    }
}
