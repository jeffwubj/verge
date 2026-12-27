import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class TerrainIntegrationTests: XCTestCase {
    private var retained: [SKNode] = []

    private func build(
        city: GameCity,
        seed: UInt64,
        mode: LevelGenerationMode,
        untilX: CGFloat,
        speed: CGFloat = 360
    ) -> LevelBuilder {
        let world = SKNode()
        let front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(
            theme: city.recommendedTheme.palette,
            seed: seed,
            modifiers: .combine(city: city, theme: city.recommendedTheme),
            mode: mode
        )
        var probe: CGFloat = 0
        while probe < untilX {
            _ = builder.update(
                dt: 1 / 60,
                playerPosition: CGPoint(x: probe, y: 900),
                playerVelocityX: speed,
                isPlayerDashing: false,
                cameraLeftX: 0,
                cameraRightX: probe + 400
            )
            probe += 350
        }
        return builder
    }

    func testNewYorkBuildsSubwayAndDownhillToSwimInEndlessMode() {
        var foundSubway = false
        var foundSwim = false
        var builder: LevelBuilder!
        for seed in UInt64(1)...6 {
            let candidate = build(city: .newYork, seed: seed, mode: .endless, untilX: 64_000)
            let kinds = Set(candidate.chunks.compactMap(\.citySetPiece))
            if kinds.contains(.nySubwayTheatre) { foundSubway = true }
            if kinds.contains(.grandDownhillToSwim) { foundSwim = true }
            if kinds.contains(.nySubwayTheatre) && kinds.contains(.grandDownhillToSwim) {
                builder = candidate
                break
            }
            if builder == nil { builder = candidate }
        }
        XCTAssertTrue(foundSubway, "New York must build nySubwayTheatre in endless mode")
        XCTAssertTrue(foundSwim, "New York must build grandDownhillToSwim in endless mode")

        let subwayChunk = builder.chunks.first { $0.subwaySection != nil }
        XCTAssertNotNil(subwayChunk)
        if let section = subwayChunk?.subwaySection {
            XCTAssertFalse(builder.subwayDecks(nearX: section.minX + 200).isEmpty)
            XCTAssertEqual(builder.terrainCameraHint(playerX: section.minX + 120), .subway(baseY: section.baseY))
        }

        let slopeChunk = builder.chunks.first { $0.slopeSurface != nil }
        XCTAssertNotNil(slopeChunk)
        if let slope = slopeChunk?.slopeSurface {
            XCTAssertFalse(builder.slopeSurfaces(nearX: slope.minX + 100).isEmpty)
        }

        let swimChunk = builder.chunks.first { $0.swimWater != nil }
        XCTAssertNotNil(swimChunk)
        if let swim = swimChunk?.swimWater {
            XCTAssertFalse(builder.swimWaters(nearX: swim.minX + 100).isEmpty)
            XCTAssertEqual(builder.terrainCameraHint(playerX: swim.minX + 100), .swim(surfaceY: swim.surfaceY, bedY: swim.bedY))
            XCTAssertTrue(swimChunk?.waterRects.isEmpty ?? false, "Swim chunks must never carry lethal waterRects")
        }
    }

    func testDailyModeEmitsZeroSlopesSwimOrSubways() {
        let cities: [GameCity] = [
            .newYork, .losAngeles, .sanFrancisco, .tokyo, .london, .barcelona, .beijing, .shanghai, .bangkok
        ]
        for city in cities {
            let builder = build(city: city, seed: 7, mode: .legacy, untilX: 16_000)
            XCTAssertTrue(builder.chunks.allSatisfy { $0.slopeSurface == nil }, "\(city) daily emitted a slopeSurface")
            XCTAssertTrue(builder.chunks.allSatisfy { $0.swimWater == nil }, "\(city) daily emitted a swimWater")
            XCTAssertTrue(builder.chunks.allSatisfy { $0.subwaySection == nil }, "\(city) daily emitted a subwaySection")
        }
    }

    func testSubwayExpressBounceIsForgivingAndLiftsRunner() {
        let controller = PlayerController()
        controller.reset(at: CGPoint(x: 200, y: 110))
        let initialStage = controller.outfitStage
        let events = controller.applySubwayBounce(liftY: 160)
        XCTAssertFalse(controller.isDead, "Oncoming express bounce must never kill the runner")
        XCTAssertGreaterThanOrEqual(controller.position.y, 160)
        XCTAssertGreaterThan(controller.velocity.y, 0)
        XCTAssertTrue(events.contains(.stumbled))
        XCTAssertEqual(controller.outfitStage, initialStage + 1)
    }

    func testSubwayExpressBounceHonorsBriefcaseGuard() {
        let controller = PlayerController()
        controller.reset(at: CGPoint(x: 200, y: 110))
        controller.setAbility(.briefcaseGuard)
        let initialStage = controller.outfitStage
        let events = controller.applySubwayBounce(liftY: 160)
        XCTAssertTrue(events.contains(.shieldSaved))
        XCTAssertTrue(controller.lastGuardWasAbility)
        XCTAssertEqual(controller.outfitStage, initialStage, "Briefcase guard should block outfit shedding on express bounce")
        XCTAssertGreaterThanOrEqual(controller.position.y, 160)
    }

    func testSteamGrateBoostLaunchesRunnerUpward() {
        let controller = PlayerController()
        controller.reset(at: CGPoint(x: 200, y: 110))
        controller.applySteamBoost(velocityY: 520)
        XCTAssertFalse(controller.isOnFloor)
        XCTAssertGreaterThanOrEqual(controller.velocity.y, 520)
    }

    func testNewYorkGrandDownhillPlungesDirectlyIntoSwimWaterWithZeroInput() {
        var swimPair: (LevelBuilder, SlopeSurface, SwimWaterVolume)?
        for seed in UInt64(1)...6 {
            let candidate = build(city: .newYork, seed: seed, mode: .endless, untilX: 64_000)
            if let slopeChunk = candidate.chunks.first(where: { $0.citySetPiece == .grandDownhillToSwim && $0.slopeSurface != nil }),
               let slope = slopeChunk.slopeSurface,
               let swimChunk = candidate.chunks.first(where: { $0.citySetPiece == .grandDownhillToSwim && $0.swimWater != nil }),
               let swim = swimChunk.swimWater {
                swimPair = (candidate, slope, swim)
                break
            }
        }
        guard let (builder, slope, swim) = swimPair else {
            XCTFail("Expected New York grandDownhillToSwim with slope and swim water")
            return
        }
        let controller = PlayerController()
        controller.reset(at: CGPoint(x: slope.minX + 12, y: slope.surfaceY(atX: slope.minX + 12) + 12))
        var enteredWater = false
        controller.onTerrainEvent = { event in
            if case .enteredWater = event { enteredWater = true }
        }
        let noInput = PlayerInput()
        for _ in 0..<260 {
            controller.setSlopeSurfaces(builder.slopeSurfaces(nearX: controller.position.x))
            controller.setSwimWaters(builder.swimWaters(nearX: controller.position.x))
            _ = controller.advance(
                dt: 1.0 / 60.0,
                input: noInput,
                solidRects: builder.solidRects(nearX: controller.position.x),
                isNearTakeoffEdge: false
            )
            if controller.isSwimming { break }
            if controller.position.x > swim.maxX { break }
        }
        XCTAssertTrue(enteredWater, "Runner coasting down grandDownhillToSwim must plunge straight into swim water without selecting a route")
        XCTAssertTrue(controller.isSwimming)
    }

    func testAllSwimBasinsSitStrictlyBelowTheirBankRims() {
        for city in [GameCity.newYork, .bangkok, .losAngeles, .shanghai, .london, .barcelona] {
            let builder = build(city: city, seed: 2, mode: .endless, untilX: 64_000)
            let swims = builder.chunks.compactMap(\.swimWater)
            for swim in swims {
                XCTAssertLessThan(swim.surfaceY, swim.exitTopY,
                                  "\(city) swim basin surface (\(swim.surfaceY)) must sit strictly below its bank rim (\(swim.exitTopY))")
                XCTAssertGreaterThanOrEqual(swim.exitTopY - swim.surfaceY, 8,
                                            "\(city) swim basin should be recessed at least 8pt below the bank rim")
                XCTAssertGreaterThanOrEqual(swim.maxX - swim.minX, 540,
                                            "\(city) swim basin should be long enough to enjoy swimming")
            }
        }
    }

    func testProgressiveElementUnlockOrder() {
        XCTAssertLessThan(CityCastRules.leadIntroductionMeters, ChaseBossTuning.startDistanceMeters,
                          "Chase boss must debut after the city character")
        XCTAssertLessThan(ChaseBossTuning.startDistanceMeters, CitySetPiecePlanner.subwayAndSlopeUnlockMeters,
                          "Subway & grand slopes must unlock after the chase boss")
        XCTAssertLessThan(CitySetPiecePlanner.subwayAndSlopeUnlockMeters, CitySetPiecePlanner.swimUnlockMeters,
                          "Swimmable water theatres must unlock after subway & grand slopes")
        for city in [GameCity.newYork, .tokyo, .london, .bangkok, .sanFrancisco] {
            let builder = build(city: city, seed: 1, mode: .endless, untilX: 32_000)
            for chunk in builder.chunks {
                guard let kind = chunk.citySetPiece else { continue }
                let meters = Int((chunk.frame.minX / 10).rounded())
                if kind.isTerrainTheatre {
                    XCTAssertGreaterThanOrEqual(
                        meters,
                        CitySetPiecePlanner.subwayAndSlopeUnlockMeters - 10,
                        "\(city) unlocked \(kind) too early at \(meters)m"
                    )
                }
                if [.grandDownhillToSwim, .bangkokCanalSwim, .laInfinityPools].contains(kind) {
                    XCTAssertGreaterThanOrEqual(
                        meters,
                        CitySetPiecePlanner.swimUnlockMeters - 10,
                        "\(city) unlocked swim \(kind) too early at \(meters)m"
                    )
                }
            }
        }
    }

    func testNewYorkSpawnsSubwayAndSwimPromptlyAfterUnlock() {
        var subwaySeen = 0
        var swimSeen = 0
        for seed in UInt64(1)...4 {
            let builder = build(city: .newYork, seed: seed, mode: .endless, untilX: 38_000)
            let kinds = Set(builder.chunks.compactMap(\.citySetPiece))
            if kinds.contains(.nySubwayTheatre) { subwaySeen += 1 }
            if kinds.contains(.grandDownhillToSwim) { swimSeen += 1 }
        }
        XCTAssertGreaterThanOrEqual(subwaySeen, 3, "New York should reliably spawn subway shortly after unlock by 3800m")
        XCTAssertGreaterThanOrEqual(swimSeen, 3, "New York should reliably spawn swim shortly after unlock by 3800m")
    }

    func testSubwayExpressHitAndThirdRailShockAreLethalOrGuarded() {
        // Unshielded oncoming express hit is lethal.
        let unshieldedExpress = PlayerController()
        unshieldedExpress.reset(at: CGPoint(x: 200, y: 110))
        let expressDeathEvents = unshieldedExpress.applySubwayExpressHit(liftY: 160)
        XCTAssertTrue(unshieldedExpress.isDead)
        XCTAssertEqual(unshieldedExpress.deathReason, .wall)
        XCTAssertFalse(expressDeathEvents.isEmpty)

        // Shielded express hit absorbs, lifts safely, and respects invuln window on consecutive frame.
        let guardedExpress = PlayerController()
        guardedExpress.reset(at: CGPoint(x: 200, y: 110))
        guardedExpress.setAbility(.briefcaseGuard)
        let firstSave = guardedExpress.applySubwayExpressHit(liftY: 160)
        let secondFrame = guardedExpress.applySubwayExpressHit(liftY: 160)
        XCTAssertFalse(guardedExpress.isDead)
        XCTAssertTrue(firstSave.contains(.shieldSaved))
        XCTAssertTrue(secondFrame.isEmpty)
        XCTAssertGreaterThanOrEqual(guardedExpress.position.y, 160)

        // Unshielded live third-rail shock is lethal.
        let unshieldedRail = PlayerController()
        unshieldedRail.reset(at: CGPoint(x: 200, y: 110))
        let shockEvents = unshieldedRail.applySubwayShock()
        XCTAssertTrue(unshieldedRail.isDead)
        XCTAssertEqual(unshieldedRail.deathReason, .wall)
        XCTAssertFalse(shockEvents.isEmpty)

        // Shielded third-rail shock pops upward and ignores immediate follow-up overlap frame.
        let guardedRail = PlayerController()
        guardedRail.reset(at: CGPoint(x: 200, y: 110))
        guardedRail.setAbility(.briefcaseGuard)
        let railSave = guardedRail.applySubwayShock()
        let railFollowUp = guardedRail.applySubwayShock()
        XCTAssertFalse(guardedRail.isDead)
        XCTAssertTrue(railSave.contains(.shieldSaved))
        XCTAssertTrue(railFollowUp.isEmpty)
        XCTAssertGreaterThan(guardedRail.velocity.y, 0)
    }

    func testSubwayEntryRampMatchesPrecedingRoofExactly() {
        var checked = 0
        for city in [GameCity.newYork, .bangkok] {
            for seed in UInt64(1)...4 {
                let builder = build(city: city, seed: seed, mode: .endless, untilX: 64_000)
                let chunks = builder.chunks
                for idx in 1..<chunks.count {
                    let chunk = chunks[idx]
                    guard let slope = chunk.slopeSurface,
                          slope.profile == .ramp,
                          idx + 1 < chunks.count,
                          chunks[idx + 1].subwaySection != nil else { continue }
                    let prev = chunks[idx - 1]
                    XCTAssertEqual(
                        slope.minX,
                        prev.frame.maxX,
                        accuracy: 0.5,
                        "\(city) subway entry ramp must touch preceding roof X"
                    )
                    XCTAssertEqual(
                        slope.startY,
                        prev.frame.maxY,
                        accuracy: 0.5,
                        "\(city) subway entry ramp startY must match preceding roof maxY exactly"
                    )
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0, "Expected to verify at least one subway entry ramp seam")
    }

    func testDistinctDeathPhysicsAcrossAllScenarios() {
        let dt = 1.0 / 60.0

        // 1. Subway express punt: brief hang, then strong backward-upward launch.
        let express = PlayerController()
        express.reset(at: CGPoint(x: 200, y: 110))
        _ = express.applySubwayExpressHit(liftY: 160)
        XCTAssertEqual(express.deathVisualCause, .subwayExpress)
        XCTAssertLessThan(express.velocity.x, -200)
        XCTAssertGreaterThan(express.velocity.y, 250)
        let startExpressX = express.position.x
        for _ in 0..<2 { _ = express.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertEqual(express.position.x, startExpressX, accuracy: 0.01, "Express impact should hold briefly")
        for _ in 0..<10 { _ = express.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertLessThan(express.position.x, startExpressX - 10)

        // 2. Third-rail electrocution: 0.34s freeze-jolt in place, then hop & collapse.
        let rail = PlayerController()
        rail.reset(at: CGPoint(x: 200, y: 110))
        _ = rail.applySubwayShock()
        XCTAssertEqual(rail.deathVisualCause, .thirdRail)
        let railStart = rail.position
        for _ in 0..<15 { _ = rail.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertEqual(rail.position.x, railStart.x, accuracy: 0.01)
        XCTAssertEqual(rail.position.y, railStart.y, accuracy: 0.01)
        for _ in 0..<15 { _ = rail.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertNotEqual(rail.position.y, railStart.y, "Runner should collapse after the jolt window")

        // 3. Boss catch: stays in place with zero launch.
        let caught = PlayerController()
        caught.reset(at: CGPoint(x: 200, y: 110))
        _ = caught.kill(reason: .bossCatch)
        let caughtStart = caught.position
        for _ in 0..<20 { _ = caught.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertEqual(caught.position, caughtStart)
        XCTAssertEqual(caught.velocity, .zero)

        // 3b. Boss catch with live anchor hoists runner cleanly overhead above boss's raised arms.
        let hoisted = PlayerController()
        hoisted.reset(at: CGPoint(x: 240, y: 120))
        let bossFeet = CGPoint(x: 200, y: 100)
        hoisted.setBossCatchAnchor(bossFeet)
        _ = hoisted.kill(reason: .bossCatch)
        for _ in 0..<45 { _ = hoisted.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
        XCTAssertEqual(hoisted.position.x, bossFeet.x, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(hoisted.position.y, bossFeet.y + ChaseBossArt.spriteSize.height, "Boss must hoist caught runner overhead")

        // 4. Projectile, bomb, cityCast all knock back ballistically instead of freezing.
        for reason in [DeathReason.bomb, .bossProjectile, .cityCast] {
            let runner = PlayerController()
            runner.reset(at: CGPoint(x: 200, y: 110))
            _ = runner.kill(reason: reason)
            let startX = runner.position.x
            for _ in 0..<12 { _ = runner.advance(dt: dt, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false) }
            XCTAssertLessThan(runner.position.x, startX - 10, "\(reason) should knock the runner backward")
        }
    }
}
