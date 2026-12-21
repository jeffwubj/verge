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
            playerVelocityX: 300, isPlayerDashing: false,
            cameraLeftX: 0, cameraRightX: 17_000
        )
        let bossChunk = try XCTUnwrap(builder.chunks.first { $0.type == .boss })
        XCTAssertGreaterThanOrEqual(bossChunk.frame.minX, 16_000)
        XCTAssertNotNil(bossChunk.bossState?.bossNode.childNode(withName: BossVisualBuilders.NodeName.silhouette))

        let target = CGPoint(x: bossChunk.frame.minX - 490, y: bossChunk.frame.maxY + GameConfig.playerHeight * 0.5)
        var events = builder.update(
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
                playerVelocityX: 300, isPlayerDashing: false,
                cameraLeftX: target.x - 300, cameraRightX: 17_000
            )
            if events.contains(.bossProjectileLaunched) { launchCount += 1 }
            if events.contains(.bossProjectileHit) { hitCount += 1 }
        }
        XCTAssertEqual(launchCount, 1)
        XCTAssertEqual(hitCount, 1)
        XCTAssertEqual(bossChunk.bossState?.phase, .resolved)
    }
}
