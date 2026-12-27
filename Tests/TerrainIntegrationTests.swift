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
        let builder = build(city: .newYork, seed: 2, mode: .endless, untilX: 22_000)
        let kinds = Set(builder.chunks.compactMap(\.citySetPiece))
        XCTAssertTrue(kinds.contains(.nySubwayTheatre), "New York must build nySubwayTheatre in endless mode; got \(kinds)")
        XCTAssertTrue(kinds.contains(.grandDownhillToSwim), "New York must build grandDownhillToSwim in endless mode; got \(kinds)")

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
        let builder = build(city: .newYork, seed: 2, mode: .endless, untilX: 16_000)
        guard let slopeChunk = builder.chunks.first(where: { $0.citySetPiece == .grandDownhillToSwim && $0.slopeSurface != nil }),
              let slope = slopeChunk.slopeSurface,
              let swimChunk = builder.chunks.first(where: { $0.citySetPiece == .grandDownhillToSwim && $0.swimWater != nil }),
              let swim = swimChunk.swimWater else {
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
            let builder = build(city: city, seed: 2, mode: .endless, untilX: 28_000)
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
}
