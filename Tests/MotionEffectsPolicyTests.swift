import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class MotionEffectsPolicyTests: XCTestCase {
    override func tearDown() {
        MotionEffectsPolicy.resetForTesting()
        super.tearDown()
    }

    func testDefaultPolicyKeepsAuthoredParticleCountsAndIntervals() {
        MotionEffectsPolicy.reduceMotionOverride = false

        XCTAssertFalse(MotionEffectsPolicy.prefersReducedMotion)
        XCTAssertEqual(MotionEffectsPolicy.scaledParticleCount(14), 14)
        XCTAssertEqual(MotionEffectsPolicy.scaledParticleCount(0), 0)
        XCTAssertEqual(MotionEffectsPolicy.spawnInterval(0.024), 0.024, accuracy: 0.0001)
        XCTAssertEqual(MotionEffectsPolicy.maxLiveTransientNodes, 80)
        XCTAssertTrue(MotionEffectsPolicy.allowsSpeedLines)
        XCTAssertTrue(MotionEffectsPolicy.allowsExpandingRings)
        XCTAssertTrue(MotionEffectsPolicy.allowsFullBodySpin)
        XCTAssertEqual(
            MotionEffectsPolicy.blinkAlpha(timer: 0.01, frequency: 44, dimmed: 0.55),
            0.55,
            accuracy: 0.001
        )
    }

    func testReduceMotionThinsBurstsSlowsIntervalsAndHoldsBlinkAlpha() {
        MotionEffectsPolicy.reduceMotionOverride = true

        XCTAssertTrue(MotionEffectsPolicy.prefersReducedMotion)
        XCTAssertEqual(MotionEffectsPolicy.scaledParticleCount(14), 6)
        XCTAssertEqual(MotionEffectsPolicy.scaledParticleCount(8), 4)
        XCTAssertEqual(MotionEffectsPolicy.scaledParticleCount(1), 1)
        XCTAssertEqual(MotionEffectsPolicy.spawnInterval(0.024), 0.060, accuracy: 0.0001)
        XCTAssertEqual(MotionEffectsPolicy.maxLiveTransientNodes, 32)
        XCTAssertFalse(MotionEffectsPolicy.allowsSpeedLines)
        XCTAssertFalse(MotionEffectsPolicy.allowsExpandingRings)
        XCTAssertFalse(MotionEffectsPolicy.allowsFullBodySpin)
        XCTAssertFalse(MotionEffectsPolicy.allowsDecorativeTrails)
        XCTAssertEqual(
            MotionEffectsPolicy.blinkAlpha(timer: 0.01, frequency: 44, dimmed: 0.55),
            0.775,
            accuracy: 0.001
        )
    }

    func testDustPuffHonorsReduceMotionAndLiveBudget() {
        MotionEffectsPolicy.reduceMotionOverride = false
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        player.spawnDustPuff(at: .zero, count: 10, in: parent, color: .white)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 10)

        parent.removeAllChildren()
        parent.addChild(player)
        MotionEffectsPolicy.reduceMotionOverride = true
        player.spawnDustPuff(at: .zero, count: 10, in: parent, color: .white)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 4)

        parent.removeAllChildren()
        parent.addChild(player)
        MotionEffectsPolicy.reduceMotionOverride = false
        for _ in 0..<MotionEffectsPolicy.defaultLiveTransientCap {
            let filler = SKNode()
            MotionEffectsPolicy.markTransient(filler)
            parent.addChild(filler)
        }
        player.spawnDustPuff(at: .zero, count: 8, in: parent, color: .white)
        XCTAssertEqual(
            MotionEffectsPolicy.liveTransientCount(in: parent),
            MotionEffectsPolicy.defaultLiveTransientCap
        )
    }

    func testJumpRingStillSpawnsUnderReduceMotionWithoutRelyingOnExpansion() {
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        MotionEffectsPolicy.reduceMotionOverride = false
        player.spawnJumpRing(at: .zero, in: parent, color: .cyan)
        let expanding = parent.children.first { $0.name == MotionEffectsPolicy.transientNodeName }
        XCTAssertNotNil(expanding)
        XCTAssertEqual(expanding?.xScale ?? 0, 0.6, accuracy: 0.001)

        parent.removeAllChildren()
        parent.addChild(player)
        MotionEffectsPolicy.reduceMotionOverride = true
        player.spawnJumpRing(at: .zero, in: parent, color: .cyan)
        let held = parent.children.first { $0.name == MotionEffectsPolicy.transientNodeName }
        XCTAssertNotNil(held)
        XCTAssertEqual(held?.xScale ?? 0, 1.0, accuracy: 0.001)
    }

    func testShardSparksAndGibsRespectReduceMotionCounts() {
        let parent = SKNode()
        MotionEffectsPolicy.reduceMotionOverride = false
        ShardBurstEmitter.emitSparks(at: .zero, color: .orange, playerVelocityX: 200, into: parent, count: 10)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 10)

        parent.removeAllChildren()
        MotionEffectsPolicy.reduceMotionOverride = true
        ShardBurstEmitter.emitSparks(at: .zero, color: .orange, playerVelocityX: 200, into: parent, count: 10)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 4)

        parent.removeAllChildren()
        MotionEffectsPolicy.reduceMotionOverride = false
        ShardBurstEmitter.emitGibs(in: CGRect(x: 0, y: 0, width: 40, height: 20), into: parent, count: 12)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 12)

        parent.removeAllChildren()
        MotionEffectsPolicy.reduceMotionOverride = true
        ShardBurstEmitter.emitGibs(in: CGRect(x: 0, y: 0, width: 40, height: 20), into: parent, count: 12)
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: parent), 5)
    }

    func testDashSyncSpawnsFewerTransientsWhenReduceMotionIsOn() {
        let defaultCount = dashTransientCount(reduceMotion: false)
        let reducedCount = dashTransientCount(reduceMotion: true)

        XCTAssertGreaterThan(defaultCount, 0)
        XCTAssertGreaterThan(reducedCount, 0, "Dash start ring and dust should still telegraph the move")
        XCTAssertLessThan(reducedCount, defaultCount)
    }

    func testFlightTrailSpawnsFewerTransientsWhenReduceMotionIsOn() {
        let defaultCount = flightTransientCount(reduceMotion: false)
        let reducedCount = flightTransientCount(reduceMotion: true)

        XCTAssertGreaterThan(defaultCount, 0)
        XCTAssertGreaterThan(reducedCount, 0, "Flight should keep a readable trail cue")
        XCTAssertLessThan(reducedCount, defaultCount)
    }

    private func dashTransientCount(reduceMotion: Bool) -> Int {
        MotionEffectsPolicy.reduceMotionOverride = reduceMotion
        let dt: TimeInterval = 1.0 / 60.0
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(
            startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        )
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)

        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)

        controller.advance(
            dt: dt,
            input: PlayerInput(dashJustPressed: true),
            solidRects: [floor],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isDashing)

        for _ in 0..<12 {
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        return MotionEffectsPolicy.liveTransientCount(in: parent)
    }

    private func flightTransientCount(reduceMotion: Bool) -> Int {
        MotionEffectsPolicy.reduceMotionOverride = reduceMotion
        let dt: TimeInterval = 1.0 / 60.0
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(
            startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5)
        )
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)

        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)

        controller.advance(
            dt: dt,
            input: PlayerInput(flightJustPressed: true),
            solidRects: [floor],
            isNearTakeoffEdge: false
        )
        XCTAssertTrue(controller.isFlying)

        for _ in 0..<18 {
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        return MotionEffectsPolicy.liveTransientCount(in: parent)
    }
}
