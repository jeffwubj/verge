import CoreGraphics
import XCTest
@testable import Verge

/// Endless-mode capped dash-smash energy refund.
final class DashSmashRefundTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0
    private let floor = CGRect(x: -100, y: 0, width: 100_000, height: 100)
    private let accuracy = 1e-9

    private func makeDashingController(
        refundEnabled: Bool = true,
        energy: Double = 1.0,
        modifiers: RunModifiers? = nil
    ) -> PlayerController {
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        if let modifiers {
            controller.modifiers = modifiers
            controller.reset(at: start)
        }
        controller.dashSmashRefundEnabled = refundEnabled
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(energy - controller.energy)
        controller.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isDashing)
        return controller
    }

    @discardableResult
    private func smash(_ controller: PlayerController, id: UUID = UUID(), kind: ObstacleKind = .low) -> [PlayerEvent] {
        controller.applyObstacleClip(kind: kind, obstacleID: id)
    }

    func testRefundConstantsStayStrictlyBelowDashCost() {
        XCTAssertGreaterThan(GameConfig.dashSmashRefundPerObstacle, 0)
        XCTAssertLessThan(GameConfig.dashSmashRefundPerObstacle, GameConfig.dashEnergyCost)
        XCTAssertLessThan(GameConfig.dashSmashRefundCapPerDash, GameConfig.dashEnergyCost)
        XCTAssertGreaterThanOrEqual(GameConfig.dashSmashRefundCapPerDash, GameConfig.dashSmashRefundPerObstacle)
    }

    func testDeliberateDashSmashRefundsModestFractionOnce() {
        let controller = makeDashingController()
        let before = controller.energy
        XCTAssertEqual(smash(controller), [.smashedObstacle])
        XCTAssertEqual(controller.energy - before, GameConfig.dashSmashRefundPerObstacle, accuracy: accuracy)
        XCTAssertEqual(controller.dashSmashRefundTotal, GameConfig.dashSmashRefundPerObstacle, accuracy: accuracy)

        // Overhead props are ordinary breakable obstacles too.
        let beforeBeam = controller.energy
        smash(controller, kind: .overhead)
        XCTAssertEqual(controller.energy - beforeBeam, GameConfig.dashSmashRefundPerObstacle, accuracy: accuracy)
    }

    func testRepeatedContactsWithSameObstacleRefundOnce() {
        let controller = makeDashingController()
        let id = UUID()
        let before = controller.energy
        for _ in 0..<5 {
            XCTAssertEqual(smash(controller, id: id), [.smashedObstacle])
        }
        XCTAssertEqual(controller.energy - before, GameConfig.dashSmashRefundPerObstacle, accuracy: accuracy)
    }

    func testMultipleObstaclesStopAtPerDashCap() {
        let controller = makeDashingController()
        let before = controller.energy
        for _ in 0..<12 {
            smash(controller)
        }
        let gained = controller.energy - before
        XCTAssertEqual(gained, GameConfig.dashSmashRefundCapPerDash, accuracy: accuracy)
        XCTAssertLessThan(gained, GameConfig.dashEnergyCost)
        XCTAssertEqual(controller.dashSmashRefundTotal, GameConfig.dashSmashRefundCapPerDash, accuracy: accuracy)
    }

    func testRefundNeverMakesDashFreeOrEnablesImmediateRedash() {
        // Start with exactly the dash minimum: after the dash the meter is empty.
        let controller = makeDashingController(energy: GameConfig.dashMinEnergy)
        XCTAssertLessThan(controller.energy, 0.01)
        for _ in 0..<12 {
            smash(controller)
        }
        XCTAssertLessThan(controller.energy, GameConfig.dashMinEnergy)
        XCTAssertFalse(controller.isDashReady)

        // Even a full meter cannot be refilled to flight by smashing.
        let full = makeDashingController(energy: 1.0)
        for _ in 0..<12 {
            smash(full)
        }
        XCTAssertLessThanOrEqual(full.energy, 1.0 - GameConfig.dashEnergyCost + GameConfig.dashSmashRefundCapPerDash + accuracy)
        XCTAssertFalse(full.isFlightReady)
    }

    func testRefundRespectsEnergyCeiling() {
        let controller = makeDashingController()
        controller.addEnergy(1.0)
        smash(controller)
        XCTAssertEqual(controller.energy, 1.0, accuracy: accuracy)
    }

    func testNextDashGetsFreshBudget() {
        let controller = makeDashingController()
        let id = UUID()
        for _ in 0..<12 {
            smash(controller)
        }
        XCTAssertEqual(controller.dashSmashRefundTotal, GameConfig.dashSmashRefundCapPerDash, accuracy: accuracy)

        // Let the dash finish, recharge and dash again.
        for _ in 0..<30 where controller.isDashing {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        XCTAssertFalse(controller.isDashing)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isDashing)

        // The same obstacle identity can pay again in a new dash; the scene never re-clips a
        // triggered obstacle, so this only proves the ledger resets with the dash.
        let before = controller.energy
        smash(controller, id: id)
        XCTAssertEqual(controller.energy - before, GameConfig.dashSmashRefundPerObstacle, accuracy: accuracy)
    }

    func testDashEndingClearsLedger() {
        let controller = makeDashingController()
        smash(controller)
        XCTAssertGreaterThan(controller.dashSmashRefundTotal, 0)
        for _ in 0..<30 where controller.isDashing {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        XCTAssertFalse(controller.isDashing)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)

        // After the dash ends an ordinary clip stumbles and refunds nothing.
        let before = controller.energy
        XCTAssertTrue(smash(controller).contains(.stumbled))
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }

    func testWallHitEndingDashClearsLedger() {
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let wall = CGRect(x: 60, y: 0, width: 80, height: 400)
        let controller = PlayerController(startPosition: start)
        controller.dashSmashRefundEnabled = true
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [floor, wall], isNearTakeoffEdge: false)
        smash(controller)
        XCTAssertGreaterThan(controller.dashSmashRefundTotal, 0)
        for _ in 0..<20 where controller.isDashing {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor, wall], isNearTakeoffEdge: false)
        }
        XCTAssertFalse(controller.isDashing)
        XCTAssertFalse(controller.isDead)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)
    }

    func testResetClearsLedgerAndRefundsNothingWithoutDash() {
        let controller = makeDashingController()
        smash(controller)
        controller.reset(at: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)
        XCTAssertFalse(controller.isDashing)
    }

    func testDeathClearsLedger() {
        let controller = makeDashingController()
        smash(controller)
        controller.kill(reason: .fall)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)
        let before = controller.energy
        XCTAssertEqual(smash(controller), [])
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }

    func testDashIntoFlightStopsRefunds() {
        let controller = makeDashingController(energy: 1.0)
        smash(controller)
        // Top the meter back up and convert the dash into flight.
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isFlying)
        XCTAssertFalse(controller.isDashing)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)

        let before = controller.energy
        for _ in 0..<4 {
            XCTAssertEqual(smash(controller), [.smashedObstacle])
        }
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }

    func testFlightOnlySmashNeverRefunds() {
        let start = CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        let controller = PlayerController(startPosition: start)
        controller.dashSmashRefundEnabled = true
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)
        controller.advance(dt: dt, input: PlayerInput(flightJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isFlying)
        let before = controller.energy
        smash(controller)
        smash(controller, kind: .overhead)
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }

    func testDailyLegacyBehaviorIsUnchangedWhenRefundDisabled() {
        // Mirrors the scene's daily gate: dashSmashRefundEnabled stays false.
        let controller = makeDashingController(refundEnabled: false)
        let before = controller.energy
        for _ in 0..<4 {
            XCTAssertEqual(smash(controller), [.smashedObstacle])
        }
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
        XCTAssertEqual(controller.dashSmashRefundTotal, 0, accuracy: accuracy)

        // Callers that pass no identity keep the Build 16 result.
        let legacy = makeDashingController(refundEnabled: true)
        let legacyBefore = legacy.energy
        XCTAssertEqual(legacy.applyObstacleClip(kind: .low), [.smashedObstacle])
        XCTAssertEqual(legacy.energy, legacyBefore, accuracy: accuracy)
    }

    func testLegacyThemeRefundIsNotDoubledByEndlessRefund() {
        let mods = RunModifiers(city: .bangkok, theme: .night, smashEnergyRefund: 0.20)
        let controller = makeDashingController(refundEnabled: true, modifiers: mods)
        let before = controller.energy
        smash(controller)
        XCTAssertEqual(controller.energy - before, 0.20, accuracy: accuracy)

        smash(controller)
        XCTAssertEqual(controller.energy - before, GameConfig.dashSmashRefundCapPerDash, accuracy: accuracy)

        // With the endless refund disabled the legacy refund behaves exactly as before.
        let daily = makeDashingController(refundEnabled: false, modifiers: mods)
        let dailyBefore = daily.energy
        daily.applyObstacleClip(kind: .low)
        XCTAssertEqual(daily.energy - dailyBefore, 0.20, accuracy: accuracy)
    }

    func testNonBreakableObstacleDoesNotRefund() {
        let controller = makeDashingController()
        let before = controller.energy
        XCTAssertEqual(
            controller.applyObstacleClip(kind: .low, obstacleID: UUID(), isBreakable: false),
            [.smashedObstacle]
        )
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }

    func testGenericSmashedObstacleEventsDoNotRefund() {
        // Bombs, boss projectiles and giant legs report `.smashedObstacle` through the scene
        // without clipping an obstacle, so the controller meter must not move.
        let controller = makeDashingController()
        let before = controller.energy
        XCTAssertTrue(controller.smashBombIfInvulnerable())
        XCTAssertEqual(controller.energy, before, accuracy: accuracy)
    }
}
