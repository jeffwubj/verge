import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

final class RunAbilityTests: XCTestCase {
    func testEveryCityHasItsOwnAbility() {
        let abilities = GameCity.allCases.map { RunAbility.ability(for: $0) }
        XCTAssertEqual(Set(abilities).count, GameCity.allCases.count)
        XCTAssertEqual(RunAbility.ability(for: .newYork), .grow)
        XCTAssertEqual(RunAbility.ability(for: .tokyo), .shrink)
    }

    func testAbilityItemWaitsForTheFirstDistrictAndSpacing() {
        let roof = CGRect(x: 0, y: -300, width: 320, height: 500)
        XCTAssertNil(AbilityItemPlanner.plan(seed: 3, chunkRect: roof, roofY: 200, obstacles: [], meters: 399, lastPlacedMeters: nil))
        let placed = AbilityItemPlanner.plan(seed: 3, chunkRect: roof, roofY: 200, obstacles: [], meters: 400, lastPlacedMeters: nil)
        XCTAssertNotNil(placed)
        XCTAssertEqual(placed?.minY, 204)
        XCTAssertEqual(AbilityItemPlanner.spacingMeters, CityDistrictCatalog.metersPerDistrict)
        XCTAssertNil(AbilityItemPlanner.plan(seed: 3, chunkRect: roof, roofY: 200, obstacles: [], meters: 799, lastPlacedMeters: 400))
        XCTAssertNotNil(AbilityItemPlanner.plan(seed: 3, chunkRect: roof, roofY: 200, obstacles: [], meters: 800, lastPlacedMeters: 400))
        // Only clean, wide roofs host the item.
        XCTAssertNil(AbilityItemPlanner.plan(seed: 3, chunkRect: roof, roofY: 200, obstacles: [CGRect(x: 100, y: 200, width: 20, height: 20)], meters: 500, lastPlacedMeters: nil))
        XCTAssertNil(AbilityItemPlanner.plan(seed: 3, chunkRect: CGRect(x: 0, y: -300, width: 240, height: 500), roofY: 200, obstacles: [], meters: 500, lastPlacedMeters: nil))
    }

    func testMagnetPullsOnlyNearbyDollars() {
        let node = SKNode()
        node.position = CGPoint(x: 100, y: 10)
        var dollar = RoofCollectible(kind: .money, itemIdentifier: "m", value: 1, worldRect: CGRect(x: 89, y: -1, width: 22, height: 22), node: node)
        XCTAssertTrue(RoofCollectiblePlanner.pull(&dollar, toward: CGPoint(x: 0, y: 10), dt: 1.0 / 60))
        XCTAssertLessThan(dollar.worldRect.midX, 100)
        XCTAssertEqual(node.position.x, dollar.worldRect.midX, accuracy: 0.001)

        var far = RoofCollectible(kind: .money, itemIdentifier: "m", value: 1, worldRect: CGRect(x: 400, y: 0, width: 22, height: 22), node: SKNode())
        XCTAssertFalse(RoofCollectiblePlanner.pull(&far, toward: .zero, dt: 1.0 / 60))
        var ability = RoofCollectible(kind: .ability, itemIdentifier: "a", value: 0, worldRect: CGRect(x: 40, y: 0, width: 22, height: 22), node: SKNode())
        XCTAssertFalse(RoofCollectiblePlanner.pull(&ability, toward: .zero, dt: 1.0 / 60))
    }

    func testShrinkLowersTheHitboxAndGrowKeepsIt() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        let floor = CGRect(x: -100, y: -300, width: 3000, height: 400)
        for _ in 0..<10 { _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false) }
        let feet = runner.hitbox.minY
        let normalHeight = runner.hitbox.height

        runner.setAbility(.shrink)
        XCTAssertLessThan(runner.hitbox.height, normalHeight)
        XCTAssertEqual(runner.hitbox.minY, feet, accuracy: 0.01)
        XCTAssertTrue(runner.isShrunk)

        runner.setAbility(.grow)
        XCTAssertEqual(runner.hitbox.height, normalHeight)
        XCTAssertEqual(runner.abilityVisualScale, 1.4)

        runner.setAbility(nil)
        XCTAssertEqual(runner.hitbox.height, normalHeight)
        XCTAssertEqual(runner.abilityVisualScale, 1)
    }

    func testBriefcaseBlocksContinuouslyUntilCleared() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        runner.setAbility(.briefcaseGuard)
        XCTAssertEqual(runner.abilityGuardCharges, 1)
        let first = runner.applyObstacleClip(kind: .low)
        XCTAssertTrue(first.contains(.shieldSaved))
        XCTAssertTrue(runner.lastGuardWasAbility)
        XCTAssertFalse(runner.isStumbling)
        XCTAssertEqual(runner.abilityGuardCharges, 1)

        // Still active: consecutive obstacles are blocked without losing pace.
        let second = runner.applyObstacleClip(kind: .low)
        XCTAssertTrue(second.contains(.shieldSaved))
        XCTAssertFalse(runner.isStumbling)
        XCTAssertEqual(runner.abilityGuardCharges, 1)

        // Once the ability ends, hits stumble normally again.
        runner.setAbility(nil)
        XCTAssertEqual(runner.abilityGuardCharges, 0)
        let third = runner.applyObstacleClip(kind: .low)
        XCTAssertTrue(third.contains(.stumbled))
        XCTAssertTrue(runner.isStumbling)
    }

    func testBriefcaseRepelsClosingChaseBoss() {
        let chase = ChaseBoss()
        let terrain = ChaseBossTerrain(surfaces: [ChaseBossSurface(minX: -500, maxX: 20_000, top: 100)])
        var runnerX: CGFloat = 10_000
        let slowSpeed: CGFloat = 200
        var appeared = false
        for _ in 0..<400 {
            runnerX += slowSpeed * (1.0 / 60.0)
            let events = chase.update(ChaseBossFrame(
                dt: 1.0 / 60.0, isEndless: true, distanceMeters: ChaseBossTuning.startDistanceMeters + 100,
                runnerX: runnerX, runnerSpeed: slowSpeed, runnerFeetY: 100,
                runnerAlive: true, exclusion: nil, terrain: terrain, briefcaseActive: false
            ))
            if events.contains(.appeared) { appeared = true; break }
        }
        XCTAssertTrue(appeared)
        XCTAssertEqual(chase.phase, .chasing)

        var repelled = false
        for _ in 0..<240 {
            runnerX += slowSpeed * (1.0 / 60.0)
            let events = chase.update(ChaseBossFrame(
                dt: 1.0 / 60.0, isEndless: true, distanceMeters: ChaseBossTuning.startDistanceMeters + 100,
                runnerX: runnerX, runnerSpeed: slowSpeed, runnerFeetY: 100,
                runnerAlive: true, exclusion: nil, terrain: terrain, briefcaseActive: true
            ))
            if events.contains(.repelled) { repelled = true; break }
        }
        XCTAssertTrue(repelled)
        XCTAssertEqual(chase.phase, .givingUp)
        XCTAssertLessThan(chase.boss.vx, 0)
        XCTAssertGreaterThan(chase.boss.vy, 0)
    }

    func testGrowSmashesLowObstaclesAndTripleJumpAddsAnAirJump() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        runner.setAbility(.grow)
        let smashed = runner.applyObstacleClip(kind: .low)
        XCTAssertFalse(runner.isDead)
        XCTAssertFalse(smashed.isEmpty)

        let jumper = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        let floor = CGRect(x: -100, y: -300, width: 3000, height: 400)
        for _ in 0..<10 { _ = jumper.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false) }
        jumper.setAbility(.tripleJump)
        var jumps = 0
        for frame in 0..<60 {
            let press = frame == 0 || frame == 12 || frame == 24
            let events = jumper.advance(dt: 1.0 / 60, input: PlayerInput(jumpHeld: press, jumpJustPressed: press), solidRects: [floor], isNearTakeoffEdge: false)
            jumps += events.filter { if case .jumped = $0 { return true } else { return false } }.count
        }
        XCTAssertGreaterThanOrEqual(jumps, 3)
    }

    func testSpringBounceLaunchesHigherAndLeavesTwoAirTaps() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 200))
        let floor = CGRect(x: -100, y: -300, width: 3000, height: 400)
        runner.setAbility(.springShoes)
        var bounced = false
        for _ in 0..<60 {
            let events = runner.advance(dt: 1.0 / 120, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            if events.contains(.springBounced) { bounced = true; break }
        }
        XCTAssertTrue(bounced)
        XCTAssertGreaterThan(runner.velocity.y, GameConfig.maxJumpSpeed * 0.72)
        XCTAssertEqual(runner.airJumpsRemaining, 2)
        for remaining in [1, 0] {
            let events = runner.advance(dt: 1.0 / 120, input: PlayerInput(jumpJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
            XCTAssertTrue(events.contains(.jumped(isDouble: true, isPerfect: false)))
            XCTAssertEqual(runner.airJumpsRemaining, remaining)
        }
    }

    func testTripleJumpExpirationRemovesUnusedExtraJumpWhileAirborne() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 200))
        _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertFalse(runner.isOnFloor)
        runner.setAbility(.tripleJump)
        XCTAssertEqual(runner.airJumpsRemaining, 2)
        runner.setAbility(nil)
        XCTAssertEqual(runner.airJumpsRemaining, 1)
    }

    #if DEBUG
    @MainActor
    func testAbilityPickupUpdatesAndResetsHUD() {
        let hud = HUDState(selectedTheme: .day, selectedCity: .barcelona)
        let scene = GameScene(hud: hud)
        let (runner, _) = scene.startRoofSample(seed: 1)
        _ = scene.settleRoofSample([.abilityCollected(at: runner.position)])
        XCTAssertEqual(hud.activeAbility, .tripleJump)
        XCTAssertEqual(hud.abilitySecondsLeft, 10)
        XCTAssertEqual(hud.abilityAirJumpsLeft, 2)
        XCTAssertTrue(hud.abilityJustAcquired)

        scene.endRoofSample()
        XCTAssertNil(hud.activeAbility)
        XCTAssertEqual(hud.abilityAirJumpsLeft, 0)
        XCTAssertFalse(hud.abilityJustAcquired)
    }
    #endif

    func testRushScalesSpeedImmediatelyAndRestoresOnEnd() {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        runner.reset(at: CGPoint(x: 0, y: 109))
        let floor = CGRect(x: -100, y: -300, width: 30000, height: 400)
        for _ in 0..<180 {
            _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        let baseSpeed = runner.velocity.x
        XCTAssertGreaterThan(baseSpeed, 0)

        runner.setAbility(.rush)
        XCTAssertEqual(runner.velocity.x, baseSpeed * RunAbility.rush.rushScale, accuracy: 0.01)

        // Re-applying rush while active must not stack the speed multiplier.
        runner.setAbility(.rush)
        XCTAssertEqual(runner.velocity.x, baseSpeed * RunAbility.rush.rushScale, accuracy: 0.01)

        runner.setAbility(nil)
        XCTAssertEqual(runner.velocity.x, baseSpeed, accuracy: 0.01)
    }

    func testRushSpeedsUpAndSlowMotionOnlyScalesTime() {
        let plain = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        let fast = PlayerController(startPosition: CGPoint(x: 0, y: 109))
        plain.reset(at: CGPoint(x: 0, y: 109))
        fast.reset(at: CGPoint(x: 0, y: 109))
        let floor = CGRect(x: -100, y: -300, width: 30000, height: 400)
        fast.setAbility(.rush)
        // Speed ramps up slowly from 150, so give the rush runner time to pull ahead.
        for _ in 0..<600 {
            _ = plain.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            _ = fast.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        // Rush scales speed up front; compare cruise velocity rather than distance from a standing start.
        XCTAssertGreaterThan(fast.velocity.x, plain.velocity.x * 1.1)
        XCTAssertEqual(RunAbility.slowMotion.timeScale, 0.6)
        XCTAssertEqual(RunAbility.rush.timeScale, 1)
    }

    func testAbilityStringsExistInEveryLanguage() {
        for ability in RunAbility.allCases {
            XCTAssertFalse(L10n.abilityName(ability).isEmpty)
            XCTAssertFalse(L10n.abilityHint(ability).isEmpty)
        }
        XCTAssertFalse(L10n.abilityAcquired.isEmpty)
        XCTAssertFalse(L10n.abilityGuardSaved.isEmpty)
    }
}
