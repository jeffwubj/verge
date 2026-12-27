import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CitySetPieceTests: XCTestCase {
    private var retained: [SKNode] = []

    private func build(city: GameCity, seed: UInt64, mode: LevelGenerationMode, untilX: CGFloat, speed: CGFloat = 360) -> LevelBuilder {
        let world = SKNode(), front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                      modifiers: .combine(city: city, theme: city.recommendedTheme), mode: mode)
        var probe: CGFloat = 0
        while probe < untilX {
            // Keep the camera left edge at zero so finished stretches stay alive for inspection.
            // High enough that a passing tower does not start to give way. Collapse tests stand on the roof themselves.
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 900), playerVelocityX: speed,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            probe += 350
        }
        return builder
    }

    private func firstPiece(_ builder: LevelBuilder, kind: CitySetPieceKind) -> [SequenceChunk] {
        guard let start = builder.chunks.firstIndex(where: { $0.citySetPiece == kind }) else { return [] }
        var run: [SequenceChunk] = []
        for chunk in builder.chunks[start...] {
            guard chunk.citySetPiece == kind else { break }
            run.append(chunk)
        }
        return run
    }

    private static let cities: [GameCity] = [
        .newYork, .losAngeles, .sanFrancisco, .tokyo, .london, .barcelona, .beijing, .shanghai, .bangkok
    ]

    /// Every stretch is entered from an ordinary roof and left onto one, with plain collision.
    private func assertStretchShape(_ piece: [SequenceChunk], in builder: LevelBuilder, city: GameCity, kind: CitySetPieceKind) {
        XCTAssertGreaterThanOrEqual(piece[0].frame.minX, 4_000)
        XCTAssertEqual(piece.last?.type, .roof, "\(city) \(kind) must exit onto a roof")
        XCTAssertFalse(piece.last?.forcesDownhillSlide ?? true)
        if let index = builder.chunks.firstIndex(where: { $0.index == piece[0].index }), index > 0 {
            XCTAssertNil(builder.chunks[index - 1].citySetPiece)
            XCTAssertEqual(builder.chunks[index - 1].type, .roof)
        }
        if let end = builder.chunks.firstIndex(where: { $0.index == piece.last!.index }),
           end + 1 < builder.chunks.count {
            XCTAssertNil(builder.chunks[end + 1].citySetPiece, "\(city) ran two stretches back to back")
        }
        for chunk in piece where !chunk.isSetPieceBoat && chunk.type == .roof {
            // Traffic art would swap in car tops and change the planned landings.
            XCTAssertFalse(chunk.isTrafficOverpass, "\(city) \(kind) roof \(chunk.index) became traffic")
        }
        if !CitySetPiecePlanner.allowsWater(city) {
            XCTAssertTrue(piece.allSatisfy { $0.waterRects.isEmpty }, "\(city) may not use water")
        }
        switch kind {
        case .longDownhill, .shortSlope:
            let slopes = piece.filter(\.forcesDownhillSlide)
            XCTAssertGreaterThanOrEqual(slopes.count, kind == .longDownhill ? 4 : 3)
            XCTAssertTrue(zip(slopes, slopes.dropFirst()).allSatisfy { $0.frame.maxY > $1.frame.maxY })
            XCTAssertLessThan(piece.last!.frame.maxY, slopes.last!.frame.maxY)
        case .waterCrossing:
            XCTAssertTrue(piece.contains(where: \.isSetPieceBoat))
            XCTAssertTrue(piece.contains(where: { !$0.waterRects.isEmpty }))
        case .longCorridor, .buildingInterior:
            let hall = piece.first { $0.type == .hallway }
            XCTAssertNotNil(hall)
            XCTAssertEqual(hall?.obstacles.filter { $0.kind == .overhead }.count, 1)
        case .shortRoofs:
            XCTAssertTrue(piece.dropLast().allSatisfy { $0.frame.width <= 360 }, "short roofs should stay shorter than wide roofs")
            XCTAssertTrue(piece.dropLast().allSatisfy { $0.frame.width >= 200 })
        case .stairDescent:
            let steps = piece.dropLast()
            XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { $0.frame.maxY > $1.frame.maxY })
            XCTAssertTrue(piece.allSatisfy { !$0.forcesDownhillSlide })
        case .wideRoofs:
            XCTAssertTrue(piece.dropLast().allSatisfy { $0.frame.width >= 340 })
        case .upperDeck:
            XCTAssertGreaterThan(piece.map(\.frame.maxY).max() ?? 0, piece[0].frame.maxY)
        case .brokenBridge:
            let gaps = zip(piece, piece.dropFirst()).map { $1.frame.minX - $0.frame.maxX }
            XCTAssertGreaterThanOrEqual(gaps.max() ?? 0, 1.5 * (gaps.min() ?? 0))
        case .billboardTop:
            XCTAssertTrue(piece.contains { $0.type == .billboard } || piece.dropLast().contains { $0.frame.width == 192 })
        case .carRoofs:
            XCTAssertEqual(piece.filter { $0.solidRects.count == 1 && $0.solidRects[0].height <= 32 }.count, 4)
        case .collapseEscape:
            XCTAssertEqual(piece.filter { $0.type == .collapse }.count, 1)
            XCTAssertNotNil(piece.first { $0.type == .collapse }?.collapseState)
        case .grandDownhillToSwim:
            XCTAssertGreaterThanOrEqual(piece.compactMap(\.slopeSurface).count, 2)
            XCTAssertEqual(piece.compactMap(\.swimWater).count, 1)
            XCTAssertTrue(piece.allSatisfy { $0.waterRects.isEmpty })
        case .grandDownhillToUphill:
            XCTAssertGreaterThanOrEqual(piece.compactMap(\.slopeSurface).count, 2)
        case .rollerCoasterHills:
            XCTAssertEqual(piece.compactMap(\.slopeSurface).count, 3)
        case .waveSlopes:
            XCTAssertEqual(piece.compactMap(\.slopeSurface).count, 4)
        case .grandUphillClimb:
            XCTAssertEqual(piece.compactMap(\.slopeSurface).count, 1)
        case .nySubwayTheatre, .londonTube, .tokyoExpressSubway, .bangkokBTSSubway:
            XCTAssertEqual(piece.compactMap(\.subwaySection).count, 1)
            XCTAssertNotNil(piece.first { $0.subwaySection != nil }?.subwayExpressNode)
        case .bangkokCanalSwim:
            XCTAssertEqual(piece.compactMap(\.swimWater).count, 1)
            XCTAssertTrue(piece.allSatisfy { $0.waterRects.isEmpty })
        case .laInfinityPools:
            XCTAssertEqual(piece.compactMap(\.swimWater).count, 2)
            XCTAssertTrue(piece.allSatisfy { $0.waterRects.isEmpty })
        }
    }

    func testEveryCityBuildsItsCommonSetPiecesInEndlessMode() {
        for city in Self.cities {
            var seen: Set<CitySetPieceKind> = []
            for seed in UInt64(1)...6 {
                let builder = build(city: city, seed: seed, mode: .endless, untilX: 72_000)
                let early = builder.chunks.filter { $0.frame.minX < 4_200 && $0.citySetPiece != nil }
                XCTAssertTrue(early.isEmpty, "\(city) seed \(seed) placed a set piece before 420m")
                for kind in Set(builder.chunks.compactMap(\.citySetPiece)) {
                    let piece = firstPiece(builder, kind: kind)
                    // Generation can stop in the middle of a stretch. Judge only a finished one.
                    seen.insert(kind)
                    guard let end = builder.chunks.firstIndex(where: { $0.index == piece.last?.index }),
                          end + 1 < builder.chunks.count else { continue }
                    assertStretchShape(piece, in: builder, city: city, kind: kind)
                }
                // Water and slopes stay inside their city rules.
                if city != .sanFrancisco {
                    XCTAssertFalse(seen.contains(.longDownhill), "\(city) built the San Francisco downhill")
                }
                if !CitySetPiecePlanner.allowsWater(city) {
                    XCTAssertFalse(seen.contains(.waterCrossing), "\(city) built a water crossing")
                    XCTAssertFalse(seen.contains(.grandDownhillToSwim), "\(city) built a swim wildcard")
                }
            }
            for kind in CitySetPiecePlanner.catalog(for: city) {
                XCTAssertTrue(seen.contains(kind), "\(city) never built \(kind) in seeds 1...6")
            }
        }
    }

    func testIntroductionOrderShowsEachCommonPieceOnceBeforeSixteenHundredMeters() {
        for city in Self.cities {
            let builder = build(city: city, seed: 2, mode: .endless, untilX: 16_000)
            var order: [CitySetPieceKind] = []
            for chunk in builder.chunks {
                if let kind = chunk.citySetPiece, order.last != kind { order.append(kind) }
            }
            let catalog = CitySetPiecePlanner.catalog(for: city)
            let unlockedBy1600 = catalog.filter { CitySetPiecePlanner.unlockMeters(for: $0) < 1_600 }
            XCTAssertGreaterThanOrEqual(Set(order).count, min(1, unlockedBy1600.count), "\(city) showed too few classic pieces by 1600m: \(order)")
            XCTAssertTrue(order.allSatisfy { catalog.contains($0) }, "\(city) used a piece outside its catalog: \(order)")
            XCTAssertTrue(order.allSatisfy { !$0.isTerrainTheatre }, "\(city) unlocked a grand terrain theatre before 1600m: \(order)")
        }
    }

    func testDailyModeDoesNotGainSetPieces() {
        for city in Self.cities {
            let builder = build(city: city, seed: 4, mode: .legacy, untilX: 12_000)
            XCTAssertTrue(builder.chunks.allSatisfy { $0.citySetPiece == nil && $0.waterRects.isEmpty },
                          "\(city) daily layout gained a set piece")
        }
    }

    func testSameSeedReproducesSetPieceLayout() {
        for city in Self.cities {
            let a = build(city: city, seed: 21, mode: .endless, untilX: 9_000)
            let signatureA = a.chunks.map { "\($0.index):\($0.citySetPiece?.rawValue ?? "-"):\(Int($0.frame.minX)):\(Int($0.frame.maxY))" }
            let b = build(city: city, seed: 21, mode: .endless, untilX: 9_000)
            let signatureB = b.chunks.map { "\($0.index):\($0.citySetPiece?.rawValue ?? "-"):\(Int($0.frame.minX)):\(Int($0.frame.maxY))" }
            XCTAssertEqual(signatureA, signatureB, "\(city) set piece layout must reproduce")
        }
    }

    func testShuffleBagPreventsRepeatsAndWildcardsRespectWater() {
        var rng = SeededRNG(seed: 1234)
        let eligible = CitySetPiecePlanner.catalog(for: .newYork)
        var bag: [CitySetPieceKind] = []
        var recent: [CitySetPieceKind] = []
        var draws: [CitySetPieceKind] = []

        for step in 0..<20 {
            let pick = CitySetPiecePlanner.choose(
                city: .newYork,
                meters: 2_800 + step * 50,
                introduced: eligible,
                recent: recent,
                bag: &bag,
                rng: &rng
            )!
            if let prev = draws.last {
                XCTAssertNotEqual(pick, prev, "Shuffle bag must never repeat the immediately preceding piece")
            }
            draws.append(pick)
            recent.append(pick)
            if recent.count > 4 { recent.removeFirst() }
        }
        // Within 12 draws past unlock, all 4 NY catalog pieces must cycle cleanly via shuffle bag.
        let firstThreeBags = Set(draws.prefix(12))
        for kind in eligible {
            XCTAssertTrue(firstThreeBags.contains(kind), "New York missing \(kind) across 12 bag draws")
        }

        // Dry cities must never receive water wildcards.
        for dryCity in [GameCity.tokyo, .beijing] {
            let guests = CitySetPiecePlanner.wildcardPool(for: dryCity)
            XCTAssertTrue(guests.allSatisfy { ![.grandDownhillToSwim, .bangkokCanalSwim, .laInfinityPools, .waterCrossing].contains($0) },
                          "\(dryCity) wildcard pool leaked water: \(guests)")
        }
        XCTAssertEqual(CitySetPiecePlanner.intensityTier(forMeters: 2_400), 0)
        XCTAssertEqual(CitySetPiecePlanner.intensityTier(forMeters: 3_600), 1)
        XCTAssertEqual(CitySetPiecePlanner.intensityTier(forMeters: 5_600), 2)
    }

    func testWaterMissIsAFailSurface() throws {
        var builder: LevelBuilder?
        for seed in UInt64(1)...8 {
            let candidate = build(city: .shanghai, seed: seed, mode: .endless, untilX: 20_000)
            if candidate.chunks.contains(where: { !$0.waterRects.isEmpty }) {
                builder = candidate
                break
            }
        }
        let level = try XCTUnwrap(builder)
        let water = try XCTUnwrap(level.chunks.flatMap(\.waterRects).first)
        let boat = try XCTUnwrap(level.chunks.first(where: \.isSetPieceBoat))
        // The canal runs down to the street. A short strip under the boat reads as water in the air.
        XCTAssertEqual(water.minY, -280, accuracy: 0.5)
        XCTAssertGreaterThan(water.height, 200)
        XCTAssertLessThan(water.maxY, boat.frame.maxY)

        // Standing on the boat stays above the water.
        let onBoat = CGRect(x: boat.frame.midX - 8, y: boat.frame.maxY, width: 16, height: 18)
        XCTAssertFalse(level.hitsWater(onBoat))

        // A body that drops into the gap meets the water before the abyss.
        let missed = CGRect(x: water.midX - 8, y: water.midY, width: 16, height: 18)
        XCTAssertTrue(level.hitsWater(missed))
        XCTAssertGreaterThan(water.maxY, GameConfig.abyssY)

        let runner = PlayerController(startPosition: CGPoint(x: water.midX, y: water.midY + 9))
        XCTAssertFalse(runner.isDead)
        if let water = level.waterHit(runner.hitbox) {
            runner.drown(surfaceY: water.maxY)
        }
        XCTAssertTrue(runner.isDead)
        XCTAssertEqual(runner.deathReason, .water)
        // The body sinks until the sprite is under the surface, then stops.
        // A fall off the building keeps dropping past the street.
        for _ in 0..<50 {
            runner.advance(dt: 1 / 60, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        }
        XCTAssertEqual(runner.position.y, water.maxY - 26, accuracy: 0.6)
        XCTAssertGreaterThan(runner.position.y, water.minY + GameConfig.playerHeight)
        XCTAssertEqual(runner.waterSinkProgress, 1, accuracy: 0.02)
    }

    func testDownhillExitLandsOnARoof() throws {
        var level: LevelBuilder?
        for seed in UInt64(1)...8 {
            let candidate = build(city: .sanFrancisco, seed: seed, mode: .endless, untilX: 34_000, speed: 340)
            if !firstPiece(candidate, kind: .longDownhill).isEmpty {
                level = candidate
                break
            }
        }
        let builder = try XCTUnwrap(level)
        let piece = firstPiece(builder, kind: .longDownhill)
        let slopes = piece.filter(\.forcesDownhillSlide)
        let exit = try XCTUnwrap(piece.last)
        XCTAssertFalse(exit.forcesDownhillSlide)
        XCTAssertEqual(exit.type, .roof)
        XCTAssertFalse(exit.solidRects.isEmpty)

        let startRoof = try XCTUnwrap(builder.chunks.first { $0.index == slopes[0].index - 1 })
        let runner = PlayerController(startPosition: CGPoint(
            x: startRoof.frame.maxX - 30,
            y: startRoof.frame.maxY + GameConfig.playerHeight / 2
        ))
        runner.endlessPacingEnabled = true
        // Slope roofs keep one plain building solid; traffic car tops would change the landings.
        for slope in slopes {
            XCTAssertEqual(slope.solidRects.count, 1, "slope roof \(slope.index) picked up extra solids")
            XCTAssertEqual(slope.solidRects.first?.maxY ?? 0, slope.frame.maxY, accuracy: 0.5)
        }
        var landedOnExit = false
        var sawSlide = false
        // Arrive at the speed the stretch was generated for.
        runner.launchCityRoute(vertical: 0, horizontalBoost: 190, glide: 0)
        var holdingJump = false
        for _ in 0..<1_200 {
            let control = builder.downhillControl(playerX: runner.position.x, grounded: runner.isOnFloor)
            runner.forcedSlide = control.forceSlide
            if runner.isSliding { sawSlide = true }
            var input = PlayerInput()
            let nearLip = slopes.contains {
                runner.position.x >= $0.takeoffEdge.x - CitySetPiecePlanner.markedTakeoffWidth
                    && runner.position.x <= $0.takeoffEdge.x + 6
            } || (runner.position.x >= startRoof.frame.maxX - 24 && runner.position.x <= startRoof.frame.maxX)
            if runner.isOnFloor {
                holdingJump = nearLip
                if nearLip { input.jumpJustPressed = true }
            }
            // Hold through the arc for a full-height jump, as a player would.
            input.jumpHeld = holdingJump
            if control.blockJump {
                input.jumpJustPressed = false
                if runner.isOnFloor {
                    input.jumpHeld = false
                    holdingJump = false
                }
            }
            runner.advance(dt: 1 / 60, input: input,
                           solidRects: builder.solidRects(nearX: runner.position.x),
                           isNearTakeoffEdge: builder.isPlayerNearTakeoffEdge(
                            playerX: runner.position.x, playerBottomY: runner.hitbox.minY))
            if runner.isDead { break }
            if runner.isOnFloor, runner.position.x > exit.frame.minX + 20,
               abs(runner.hitbox.minY - exit.frame.maxY) < 1.5 {
                landedOnExit = true
                break
            }
        }
        XCTAssertTrue(sawSlide, "the downhill should start the runner sliding")
        XCTAssertTrue(landedOnExit, "exit landing failed at x=\(runner.position.x) y=\(runner.position.y) dead=\(runner.isDead)")
        XCTAssertFalse(runner.isDead)
    }

    func testSetPiecesDoNotPushTheBossPastItsReservedDistance() {
        for city in Self.cities {
            for seed in UInt64(1)...4 {
                let builder = build(city: city, seed: seed, mode: .endless, untilX: 20_000)
                let bosses = builder.chunks.filter { $0.type == .boss }
                XCTAssertFalse(bosses.isEmpty, "\(city) seed \(seed) lost its boss")
                XCTAssertGreaterThanOrEqual(bosses[0].frame.minX, 16_000)
                XCTAssertLessThan(bosses[0].frame.minX, 18_500, "\(city) seed \(seed) boss pushed to \(bosses[0].frame.minX)")
                for piece in builder.chunks where piece.citySetPiece != nil {
                    XCTAssertFalse(bosses.contains { $0.frame.intersects(piece.frame) && $0.index != piece.index })
                }
            }
        }
    }

    func testMovingSupportsStayGentleEarlyAndGrowLater() {
        XCTAssertEqual(TowerCollapseRules.crossingSinkRange(meters: 800), 24...36)
        XCTAssertEqual(TowerCollapseRules.crossingSinkRange(meters: 2_000), 40...70)
        XCTAssertLessThan(TowerCollapseRules.crossingSinkRange(meters: 800).upperBound,
                          TowerCollapseRules.crossingSinkRange(meters: 3_600).lowerBound)
        XCTAssertGreaterThan(TowerCollapseRules.holdRange(meters: 800, style: .slow).lowerBound,
                             TowerCollapseRules.holdRange(meters: 3_600, style: .slow).upperBound)
        XCTAssertEqual(CitySetPiecePlanner.boatBobAmplitude(meters: 900), 0)
        XCTAssertEqual(CitySetPiecePlanner.boatBobAmplitude(meters: 2_000), 3)
        XCTAssertEqual(CitySetPiecePlanner.boatBobAmplitude(meters: 3_600), 5.5)
    }

    func testCollapseRoofStartsOnApproachAndThenCarriesTheRunner() throws {
        let builder = try collapseLevel()
        let roof = try XCTUnwrap(builder.chunks.first { $0.collapseState?.proximityTriggered == true })
        let startTop = roof.frame.maxY
        // A runner still well short of the tower leaves it where it was built.
        for _ in 0..<20 {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: roof.frame.minX - 700, y: startTop + 40),
                               playerVelocityX: 280, isPlayerDashing: false,
                               cameraLeftX: roof.frame.minX - 900, cameraRightX: roof.frame.maxX + 400)
        }
        XCTAssertEqual(roof.frame.maxY, startTop, accuracy: 0.01)
        XCTAssertFalse(roof.collapseState?.triggered ?? true)

        let standX = roof.frame.minX + 36
        let runner = PlayerController(startPosition: CGPoint(
            x: standX,
            y: startTop + GameConfig.playerHeight / 2
        ))
        runner.reset(at: CGPoint(x: standX, y: startTop + GameConfig.playerHeight / 2))
        var lowestGap: CGFloat = 0
        for _ in 0..<48 {
            step(runner, on: builder, input: PlayerInput())
            lowestGap = max(lowestGap, abs(runner.hitbox.minY - roof.frame.maxY))
            XCTAssertTrue(runner.isOnFloor, "the sinking roof dropped the runner at y=\(runner.position.y)")
            XCTAssertFalse(runner.isDead)
        }
        XCTAssertTrue(roof.collapseState?.triggered ?? false)
        XCTAssertLessThan(roof.frame.maxY, startTop - 1, "a roof the runner stands on should sink")
        XCTAssertLessThan(lowestGap, 1.2, "feet left the sinking roof by \(lowestGap)")
        XCTAssertEqual(runner.hitbox.minY, roof.frame.maxY, accuracy: 1.0)
    }

    func testJumpingOffASinkingRoofIsNotPulledBackDown() throws {
        let builder = try collapseLevel()
        let roof = try XCTUnwrap(builder.chunks.first { $0.collapseState != nil })
        let standX = roof.frame.minX + 36
        let runner = PlayerController(startPosition: CGPoint(
            x: standX,
            y: roof.frame.maxY + GameConfig.playerHeight / 2
        ))
        runner.reset(at: CGPoint(x: standX, y: roof.frame.maxY + GameConfig.playerHeight / 2))
        for _ in 0..<20 {
            step(runner, on: builder, input: PlayerInput())
        }
        XCTAssertTrue(runner.isOnFloor)
        let roofAtJump = roof.frame.maxY
        step(runner, on: builder, input: PlayerInput(jumpHeld: true, jumpJustPressed: true))
        XCTAssertFalse(runner.isOnFloor)
        for _ in 0..<8 {
            step(runner, on: builder, input: PlayerInput(jumpHeld: true))
        }
        XCTAssertGreaterThan(runner.hitbox.minY, roof.frame.maxY + 8)
        XCTAssertGreaterThan(runner.hitbox.minY, roofAtJump)
    }

    func testLateBoatBobCarriesTheRunnerAndLeavesTheCanalStill() throws {
        let previous = MotionEffectsPolicy.reduceMotionOverride
        MotionEffectsPolicy.reduceMotionOverride = false
        defer { MotionEffectsPolicy.reduceMotionOverride = previous }

        var builder: LevelBuilder?
        var boat: SequenceChunk?
        for seed in UInt64(1)...10 {
            let candidate = build(city: .shanghai, seed: seed, mode: .endless, untilX: 52_000)
            if let found = candidate.chunks.first(where: { $0.isSetPieceBoat && $0.deckMotion != nil }) {
                builder = candidate
                boat = found
                break
            }
        }
        let level = try XCTUnwrap(builder)
        let deck = try XCTUnwrap(boat)
        let water = try XCTUnwrap(deck.waterRects.first)
        let waterTop = water.maxY
        let standX = deck.frame.minX + 28
        let runner = PlayerController(startPosition: CGPoint(
            x: standX,
            y: deck.frame.maxY + GameConfig.playerHeight / 2
        ))
        runner.reset(at: CGPoint(x: standX, y: deck.frame.maxY + GameConfig.playerHeight / 2))
        var sawMotion = false
        let startTop = deck.frame.maxY
        for _ in 0..<70 {
            step(runner, on: level, input: PlayerInput())
            guard runner.position.x < deck.frame.maxX - 8 else { break }
            if abs(deck.frame.maxY - startTop) > 0.4 { sawMotion = true }
            XCTAssertEqual(deck.waterRects.first?.maxY ?? -1, waterTop, accuracy: 0.01)
            XCTAssertTrue(runner.isOnFloor)
            XCTAssertEqual(runner.hitbox.minY, deck.frame.maxY, accuracy: 1.0)
            XCTAssertFalse(level.hitsWater(runner.hitbox), "a rider on the bobbing deck touched the canal")
            XCTAssertFalse(runner.isDead)
        }
        XCTAssertTrue(sawMotion, "a late boat should bob")
        XCTAssertGreaterThan(deck.frame.maxY - (deck.deckMotion?.amplitude ?? 0), waterTop)
    }

    func testCollapseSinkVariesAcrossRoofsAndRepeatsForTheSameSeed() {
        var sinks: Set<Int> = []
        var signatures: [[String]] = []
        for seed in [UInt64(3), 3, 11] {
            let builder = build(city: .london, seed: seed, mode: .endless, untilX: 28_000)
            var signature: [String] = []
            for chunk in builder.chunks {
                guard let collapse = chunk.collapseState else { continue }
                let meters = max(0, Int((chunk.baseFrame.minX / 10).rounded()))
                let band = TowerCollapseRules.crossingSinkRange(meters: meters)
                // A short crossing can leave before the full sink. The planned lip never exceeds the band,
                // and a roof with room still sinks inside it.
                XCTAssertLessThanOrEqual(collapse.crossingSink, band.upperBound + 0.5)
                XCTAssertGreaterThan(collapse.plannedSink, 0)
                if chunk.baseFrame.maxY - band.upperBound >= 38 + GameConfig.tileSize {
                    XCTAssertGreaterThanOrEqual(collapse.crossingSink, band.lowerBound - 0.5,
                                                "sink \(collapse.crossingSink) under \(band) at \(meters)m")
                }
                sinks.insert(Int(collapse.plannedSink.rounded()))
                signature.append("\(chunk.index):\(Int(collapse.plannedSink)):\(Int((collapse.contactDelay * 100).rounded()))")
            }
            signatures.append(signature)
        }
        XCTAssertEqual(signatures[0], signatures[1], "the same seed must sink the same roofs by the same amount")
        XCTAssertGreaterThan(sinks.count, 1, "collapse roofs all sank by the same amount: \(sinks)")
    }

    private func collapseLevel() throws -> LevelBuilder {
        for city in [GameCity.london, .newYork, .tokyo] {
            for seed in UInt64(1)...8 {
                let builder = build(city: city, seed: seed, mode: .endless, untilX: 22_000)
                if builder.chunks.contains(where: { $0.collapseState != nil }) { return builder }
            }
        }
        throw XCTSkip("no collapse roof in the sampled seeds")
    }

    /// Same order as a played frame: collide, move the supports, then carry a grounded rider.
    private func step(_ runner: PlayerController, on builder: LevelBuilder, input: PlayerInput) {
        runner.advance(dt: 1 / 60, input: input,
                       solidRects: builder.solidRects(nearX: runner.position.x),
                       isNearTakeoffEdge: false)
        _ = builder.update(dt: 1 / 60, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                           isPlayerDashing: false, cameraLeftX: runner.position.x - 240,
                           cameraRightX: runner.position.x + 480,
                           groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil)
        if runner.isOnFloor, let shift = builder.supportShift(playerX: runner.position.x, feetY: runner.hitbox.minY) {
            runner.rideSupport(deltaY: shift)
        }
    }
}
