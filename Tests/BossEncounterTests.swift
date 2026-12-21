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
            x: bossNode.position.x - BossVisualMetrics.visibleAhead + 12,
            y: standY
        )
        events = builder.update(
            dt: 1.0 / 60.0, playerPosition: target,
            playerVelocityX: 300, isPlayerDashing: false,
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
}
