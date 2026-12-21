import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// The REJECT-stamp (`leg`) roof used to collide only on a narrow center column, so the
/// runner fell straight through the drawn rooftop on either side of the stamp.
@MainActor
final class RejectStampChunkTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private struct StampEncounter {
        // LevelBuilder holds the layers unowned, so the encounter must keep them alive.
        let world: SKNode
        let foreground: SKNode
        let builder: LevelBuilder
        let chunkIndex: Int
        let roofY: CGFloat
        let leftEdgeX: CGFloat
        let rightEdgeX: CGFloat
    }

    /// Builds seeded Beijing levels until one contains a stamp chunk, then spawns far enough
    /// ahead that the chunk's successor (and therefore the gap after it) exists.
    private func makeEncounter() -> StampEncounter? {
        let world = SKNode()
        let foreground = SKNode()
        let theme = GameTheme.day.palette
        let modifiers = RunModifiers.combine(city: .beijing, theme: .day)

        for seed in UInt64(1)...80 {
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
            builder.reset(theme: theme, seed: seed, modifiers: modifiers)
            var probeX: CGFloat = 0
            for _ in 0..<400 {
                _ = builder.update(
                    dt: dt,
                    playerPosition: CGPoint(x: probeX, y: -1_000),
                    playerVelocityX: 300,
                    isPlayerDashing: false,
                    cameraLeftX: probeX - 300,
                    cameraRightX: probeX + 300
                )
                if let idx = builder.chunks.firstIndex(where: { $0.type == .leg }),
                   idx + 1 < builder.chunks.count {
                    let frame = builder.chunks[idx].frame
                    return StampEncounter(
                        world: world,
                        foreground: foreground,
                        builder: builder,
                        chunkIndex: idx,
                        roofY: frame.maxY,
                        leftEdgeX: frame.minX,
                        rightEdgeX: frame.maxX
                    )
                }
                guard let last = builder.chunks.last else { break }
                probeX = last.frame.maxX - 200
            }
        }
        return nil
    }

    private func stand(on encounter: StampEncounter, x: CGFloat) -> PlayerController {
        let controller = PlayerController(
            startPosition: CGPoint(x: x, y: encounter.roofY + GameConfig.playerHeight * 0.5)
        )
        for _ in 0..<5 {
            controller.advance(
                dt: dt,
                input: PlayerInput(),
                solidRects: encounter.builder.allSolidRects,
                isNearTakeoffEdge: false
            )
        }
        return controller
    }

    func testStampRoofIsSolidAcrossItsWholeWidth() throws {
        let encounter = try XCTUnwrap(makeEncounter(), "no REJECT-stamp chunk spawned in 80 seeds")
        let chunk = encounter.builder.chunks[encounter.chunkIndex]
        XCTAssertEqual(chunk.takeoffEdge.x, encounter.rightEdgeX, accuracy: 0.01)

        // Well clear of the stamp footprint in the middle, close to both roof edges.
        for x in [encounter.leftEdgeX + 14, encounter.rightEdgeX - 14] {
            let controller = stand(on: encounter, x: x)
            XCTAssertTrue(controller.isOnFloor, "roof edge at x=\(x) should hold the runner")
            XCTAssertEqual(controller.hitbox.minY, encounter.roofY, accuracy: 0.5)
        }
    }

    func testStampCrushesRunnerStandingUnderIt() throws {
        let encounter = try XCTUnwrap(makeEncounter(), "no REJECT-stamp chunk spawned in 80 seeds")
        let builder = encounter.builder
        let anchorX = try XCTUnwrap(builder.chunks[encounter.chunkIndex].legState).anchorX
        let controller = stand(on: encounter, x: anchorX)
        XCTAssertTrue(controller.isOnFloor)

        var crushed = false
        for _ in 0..<120 where !crushed {
            let events = builder.update(
                dt: dt,
                playerPosition: controller.position,
                playerVelocityX: 0,
                isPlayerDashing: false,
                cameraLeftX: anchorX - 300,
                cameraRightX: anchorX + 300
            )
            crushed = events.contains(.giantLegCrushedPlayer)
        }
        XCTAssertTrue(crushed, "a runner standing under the stamp should be crushed when it lands")
    }

    func testStampMissesRunnerWaitingAtRoofEdge() throws {
        let encounter = try XCTUnwrap(makeEncounter(), "no REJECT-stamp chunk spawned in 80 seeds")
        let builder = encounter.builder
        let controller = stand(on: encounter, x: encounter.leftEdgeX + 14)
        XCTAssertTrue(controller.isOnFloor)

        for _ in 0..<120 {
            let events = builder.update(
                dt: dt,
                playerPosition: controller.position,
                playerVelocityX: 0,
                isPlayerDashing: false,
                cameraLeftX: encounter.leftEdgeX - 300,
                cameraRightX: encounter.leftEdgeX + 300
            )
            XCTAssertFalse(events.contains(.giantLegCrushedPlayer))
        }
        XCTAssertEqual(builder.chunks[encounter.chunkIndex].legState?.phase, .stomped)
    }
}
