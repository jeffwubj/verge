import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class BossEncounterTests: XCTestCase {
    func testBossAppearsAfterSixteenHundredMetersAndThrowsOnlyOnce() throws {
        let world = SKNode()
        let foreground = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        builder.reset(theme: GameTheme.day.palette, seed: 42, modifiers: RunModifiers.combine(city: .tokyo, theme: .day))

        _ = builder.update(
            dt: 0, playerPosition: builder.startingPlayerPosition,
            playerVelocityX: 0, isPlayerDashing: false,
            cameraLeftX: 0, cameraRightX: 17_000
        )
        let bossChunk = try XCTUnwrap(builder.chunks.first { $0.type == .boss })
        XCTAssertGreaterThanOrEqual(bossChunk.frame.minX, 16_000)
        let bossNode = try XCTUnwrap(bossChunk.bossState?.bossNode)
        XCTAssertNotNil(bossNode.childNode(withName: BossVisualBuilders.NodeName.silhouette))

        let standY = bossChunk.frame.maxY + GameConfig.playerHeight * 0.5

        // Telegraph waits until the boss is on the visible roof. The old 490pt
        // approach starts the throw while the figure is still off camera.
        let farTarget = CGPoint(x: bossChunk.frame.minX - 490, y: standY)
        var events = builder.update(
            dt: 1.0 / 60.0, playerPosition: farTarget,
            playerVelocityX: 300, isPlayerDashing: false,
            cameraLeftX: farTarget.x - 300, cameraRightX: 17_000
        )
        XCTAssertFalse(events.contains(.bossTelegraph))
        XCTAssertEqual(bossChunk.bossState?.phase, .waiting)

        let target = CGPoint(
            x: bossNode.position.x - 12,
            y: standY
        )
        events = builder.update(
            dt: 1.0 / 60.0, playerPosition: target,
            playerVelocityX: 0, isPlayerDashing: false,
            cameraLeftX: target.x - 300, cameraRightX: 17_000
        )
        XCTAssertTrue(events.contains(.bossTelegraph))

        var launchCount = 0
        var hitCount = 0
        for _ in 0..<180 {
            events = builder.update(
                dt: 1.0 / 60.0, playerPosition: target,
                playerVelocityX: 0, isPlayerDashing: false,
                cameraLeftX: target.x - 300, cameraRightX: 17_000
            )
            if events.contains(.bossProjectileLaunched) { launchCount += 1 }
            if events.contains(.bossProjectileHit) {
                hitCount += 1
                // The level holds contact until the scene decides; a standing runner is struck.
                XCTAssertEqual(bossChunk.bossState?.phase, .contact)
                XCTAssertTrue(builder.resolveBossProjectileContact(.struck))
                XCTAssertFalse(builder.resolveBossProjectileContact(.struck))
            }
        }
        XCTAssertEqual(launchCount, 1)
        XCTAssertEqual(hitCount, 1)
        XCTAssertEqual(bossChunk.bossState?.phase, .resolved)
    }

    private func runThrow(speed: CGFloat, fps: Int = 60, slideDelay: Double? = nil, dashDelay: Double? = nil) throws -> Bool {
        let world = SKNode(), foreground = SKNode()
        defer { withExtendedLifetime((world, foreground)) {} }
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        builder.reset(theme: GameTheme.day.palette, seed: 42, modifiers: .combine(city: .tokyo, theme: .day), mode: .endless)
        _ = builder.update(dt: 0, playerPosition: builder.startingPlayerPosition, playerVelocityX: speed,
                           isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 17_000)
        let chunk = try XCTUnwrap(builder.chunks.first { $0.type == .boss })
        let node = try XCTUnwrap(chunk.bossState?.bossNode)
        // Warm up on a flat runway, then translate into the boss roof's world coordinates.
        let floor = CGRect(x: -100, y: -100, width: 1_000_000, height: 100)
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: GameConfig.playerHeight / 2))
        while runner.velocity.x < speed && runner.position.x < floor.maxX {
            runner.advance(dt: 0.05, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        XCTAssertEqual(runner.velocity.x, speed, accuracy: 1)
        runner.addEnergy(dashDelay == nil ? -1 : 1)
        let offset = node.position.x - BossVisualMetrics.visibleAhead - runner.position.x
        let dt = 1.0 / Double(fps)
        let slideFrame = slideDelay.map { Int(($0 / dt).rounded()) }
        let dashFrame = dashDelay.map { Int(($0 / dt).rounded()) }
        var warning: Int?, launch: Int?, target: CGPoint?
        for frame in 0..<(fps * 3) {
            let delay = launch.map { frame - $0 - 1 }
            let slide = delay != nil && delay == slideFrame
            let dash = delay != nil && delay == dashFrame
            if slide { XCTAssertFalse(runner.isDashReady) }
            runner.advance(dt: dt, input: PlayerInput(slideJustPressed: slide, dashJustPressed: dash),
                           solidRects: [floor], isNearTakeoffEdge: false)
            let point = CGPoint(x: runner.position.x + offset, y: runner.position.y + chunk.frame.maxY)
            let events = builder.update(dt: dt, playerPosition: point, playerVelocityX: runner.velocity.x,
                                        isPlayerDashing: runner.isDashing, isPlayerSliding: runner.isSliding,
                                        cameraLeftX: point.x - 300, cameraRightX: point.x + 300)
            if events.contains(.bossTelegraph) {
                warning = frame
                target = chunk.bossState?.target
                XCTAssertNotNil(node.childNode(withName: BossVisualBuilders.NodeName.target))
            }
            if events.contains(.bossProjectileLaunched) {
                launch = frame
                XCTAssertEqual(Double(frame - (try XCTUnwrap(warning))) * dt, 0.8, accuracy: 0.001)
            }
            if let target { XCTAssertEqual(chunk.bossState?.target, target) }
            let hit = events.contains(.bossProjectileHit)
            if hit || chunk.bossState?.phase == .resolved {
                let elapsed = Double(frame - (try XCTUnwrap(launch))) * dt
                let flight = try XCTUnwrap(chunk.bossState?.flight)
                XCTAssertEqual(elapsed, flight, accuracy: 0.04)
                XCTAssertLessThan(flight, 0.52)
                XCTAssertNil(node.childNode(withName: BossVisualBuilders.NodeName.target))
                if dashDelay != nil {
                    XCTAssertEqual(BossParryRules.contact(parryEnabled: true, isDashing: runner.isDashing,
                                                          isFlying: runner.isFlying, dashRemaining: runner.dashTimer), .parried)
                }
                if !hit {
                    let aim = try XCTUnwrap(target)
                    XCTAssertEqual(chunk.bossState?.projectilePosition.x ?? 0, aim.x, accuracy: 0.01)
                    XCTAssertEqual(chunk.bossState?.projectilePosition.y ?? 0, aim.y, accuracy: 0.01)
                    XCTAssertTrue(events.contains { if case .bossProjectileMissed = $0 { return true }; return false })
                    if slideDelay != nil { XCTAssertTrue(runner.isSliding) }
                    else { XCTAssertGreaterThan(point.x, aim.x + 18) }
                }
                return hit
            }
        }
        XCTFail("Throw never resolved at speed \(speed)")
        return false
    }

    func testMovingRunnerCanSlideAfterLaunchWithoutEnergy() throws {
        for speed: CGFloat in [150, 300, 360, 420, 480] {
            XCTAssertTrue(try runThrow(speed: speed), "standing at \(speed)")
            for delay in [0.0, 0.2, 0.45] {
                XCTAssertFalse(try runThrow(speed: speed, slideDelay: delay), "slide at \(speed) after \(delay)s")
            }
        }
    }

    func testSlideWindowAtSixtyFramesPerSecond() throws {
        for frame in 0...30 {
            let hit = try runThrow(speed: 360, slideDelay: Double(frame) / 60)
            XCTAssertEqual(hit, frame == 30, "slide delayed by \(frame) frames")
        }
    }

    func testLaterBossRoofsThrowFasterThanTheFirst() {
        XCTAssertEqual(BossState.flightDuration(distanceMeters: 1_600), 0.50, accuracy: 0.001)
        XCTAssertEqual(BossState.flightDuration(distanceMeters: 1_800), 0.50, accuracy: 0.001)
        let mid = BossState.flightDuration(distanceMeters: 3_000)
        let late = BossState.flightDuration(distanceMeters: 4_200)
        XCTAssertLessThan(mid, 0.50)
        XCTAssertLessThan(late, mid)
        XCTAssertEqual(late, 0.38, accuracy: 0.001)
        XCTAssertEqual(BossState.flightDuration(distanceMeters: 8_000), late, accuracy: 0.001)
    }

    func testFastRunnerOutrunsLockedThrowAndLateDashStillParries() throws {
        for fps in [30, 60, 120] {
            XCTAssertTrue(try runThrow(speed: 420, fps: fps))
            XCTAssertFalse(try runThrow(speed: 540, fps: fps))
            XCTAssertFalse(try runThrow(speed: 720, fps: fps))
            XCTAssertTrue(try runThrow(speed: 300, fps: fps, dashDelay: 0.47))
        }
    }
}
