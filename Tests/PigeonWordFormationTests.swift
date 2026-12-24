import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

// MARK: - Catalog, Glyph Font & Planner Tests

@MainActor
final class PigeonWordFormationTests: XCTestCase {
    private func roof(
        index: Int = 5,
        type: SequenceType = .roof,
        minX: CGFloat = 2_000,
        width: CGFloat = 460,
        roofY: CGFloat = 140,
        plain: Bool = true,
        obstacles: [CGRect] = [],
        setPiece: Bool = false
    ) -> PigeonChunkSnapshot {
        PigeonChunkSnapshot(
            index: index,
            type: type,
            roofY: roofY,
            minX: minX,
            maxX: minX + width,
            isPlainSlab: plain,
            obstacleRects: obstacles,
            hasSetPiece: setPiece
        )
    }

    // MARK: Catalog & Glyphs

    func testEveryCityHasCuratedNonEmptyWordsAndEveryCharacterHasGlyph() {
        for city in GameCity.allCases {
            let words = PigeonWordCatalog.words(for: city)
            XCTAssertFalse(words.isEmpty, "city \(city) should have words")
            for word in words {
                XCTAssertFalse(word.isEmpty, "city \(city) has empty word")
                XCTAssertEqual(word, word.uppercased(), "word \(word) should be uppercase")
                for ch in word {
                    let glyph = PigeonGlyphFont.glyph(for: ch)
                    XCTAssertNotNil(glyph, "missing glyph for '\(ch)' in \(city):\(word)")
                    XCTAssertFalse(glyph?.points.isEmpty ?? true, "empty glyph for '\(ch)'")
                }
                let (points, size) = PigeonGlyphFont.layoutPoints(for: word)
                XCTAssertFalse(points.isEmpty, "word \(word) laid out zero points")
                XCTAssertLessThanOrEqual(points.count, PigeonWordTuning.maxBirdsPerFormation, "word \(word) exceeds bird cap")
                XCTAssertGreaterThan(size.width, 0)
                XCTAssertGreaterThan(size.height, 0)
            }
        }
    }

    func testAllUppercaseAlphanumericCharactersHaveNonEmptyGlyphs() {
        for ch in PigeonGlyphFont.supportedCharacters {
            let glyph = try? XCTUnwrap(PigeonGlyphFont.glyph(for: ch))
            XCTAssertNotNil(glyph, "missing glyph for \(ch)")
            XCTAssertFalse(glyph?.points.isEmpty ?? true, "empty glyph for \(ch)")
            XCTAssertEqual(glyph?.height, PigeonGlyphFont.glyphHeight)
        }
        XCTAssertEqual(PigeonGlyphFont.supportedCharacters.count, 36)
    }

    func testGlyphOrientationIsSpriteKitYUp() {
        let tGlyph = PigeonGlyphFont.glyph(for: "T")!
        let tTopCount = tGlyph.points.filter { $0.row == PigeonGlyphFont.glyphHeight - 1 }.count
        let tBottomCount = tGlyph.points.filter { $0.row == 0 }.count
        XCTAssertGreaterThan(tTopCount, tBottomCount, "T crossbar should be at the top (highest Y)")

        let lGlyph = PigeonGlyphFont.glyph(for: "L")!
        let lTopCount = lGlyph.points.filter { $0.row == PigeonGlyphFont.glyphHeight - 1 }.count
        let lBottomCount = lGlyph.points.filter { $0.row == 0 }.count
        XCTAssertGreaterThan(lBottomCount, lTopCount, "L base should be at the bottom (row 0)")
    }

    func testLongWordSubsamplesGracefullyToBirdCap() {
        let (points, _) = PigeonGlyphFont.layoutPoints(for: "WORKOFFICEHUSTLE", maxBirds: 40)
        XCTAssertEqual(points.count, 40)
        for i in 1..<points.count {
            XCTAssertLessThanOrEqual(points[i - 1].x, points[i].x + 0.001)
        }
    }

    func testCitiesProduceDistinctCitySpecificWordSets() {
        XCTAssertTrue(PigeonWordCatalog.words(for: .newYork).contains("HUSTLE"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .newYork).contains("9TO5"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .losAngeles).contains("OFFICE"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .losAngeles).contains("WRAP"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .sanFrancisco).contains("SHIP"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .tokyo).contains("ZANGYO"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .tokyo).contains("EKI"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .london).contains("MIND"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .london).contains("TEA"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .barcelona).contains("SIESTA"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .beijing).contains("XIABAN"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .beijing).contains("996"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .shanghai).contains("KPI"))
        XCTAssertTrue(PigeonWordCatalog.words(for: .bangkok).contains("CHILL"))

        let uniqueSets = Set(GameCity.allCases.map { Set(PigeonWordCatalog.words(for: $0)) })
        XCTAssertEqual(uniqueSets.count, GameCity.allCases.count, "every city should have a distinct word set")
    }

    // MARK: Determinism & Layout

    func testPlannerIsDeterministicAndOrderIndependent() {
        let r = roof(index: 7, minX: 3_000, width: 520, roofY: 150)

        let forwardRolls = (0..<40).map { PigeonWordPlanner.offerRoll(seed: 12345, chunkIndex: $0) }
        let backwardRolls = (0..<40).reversed().map { PigeonWordPlanner.offerRoll(seed: 12345, chunkIndex: $0) }.reversed()
        XCTAssertEqual(forwardRolls, Array(backwardRolls))
        XCTAssertNotEqual(forwardRolls, (0..<40).map { PigeonWordPlanner.offerRoll(seed: 12346, chunkIndex: $0) })

        for city in GameCity.allCases {
            let first = PigeonWordPlanner.plan(seed: 777, city: city, roof: r, neighbours: [r])
            let second = PigeonWordPlanner.plan(seed: 777, city: city, roof: r, neighbours: [r])
            XCTAssertNotNil(first, "city \(city) should plan on wide plain roof")
            XCTAssertEqual(first, second, "same seed+city+chunk must produce identical word and positions")
        }
    }

    func testLayoutElevatesFormationClearlyAboveRoofAndCentersHorizontally() throws {
        let r = roof(index: 6, minX: 2_400, width: 500, roofY: 160)
        let layout = try XCTUnwrap(PigeonWordPlanner.layout(word: "OFFICE", on: r))

        XCTAssertEqual(layout.word, "OFFICE")
        XCTAssertFalse(layout.birdPositions.isEmpty)
        XCTAssertEqual(layout.center.x, (r.minX + r.maxX) * 0.5, accuracy: 1.0)
        XCTAssertGreaterThanOrEqual(layout.bounds.minX, r.minX + PigeonWordTuning.horizontalMargin - PigeonWordTuning.birdSize)
        XCTAssertLessThanOrEqual(layout.bounds.maxX, r.maxX - PigeonWordTuning.horizontalMargin + PigeonWordTuning.birdSize)

        for pos in layout.birdPositions {
            XCTAssertGreaterThanOrEqual(pos.y, r.roofY + 24, "birds should sit clearly above roofY + 24")
            XCTAssertLessThan(pos.y, GameConfig.worldHeight, "birds should fit inside worldHeight = 320")
        }

        // Bird positions must be sorted left-to-right for the scatter wave.
        for i in 1..<layout.birdPositions.count {
            XCTAssertLessThanOrEqual(layout.birdPositions[i - 1].x, layout.birdPositions[i].x + 0.001)
        }
    }

    // MARK: Exclusion Safety

    func testExclusionSafetyRejectsUnsafeRoofs() {
        let word = "OFFICE"
        let minW = PigeonWordPlanner.minWidth(for: word)
        let cases: [(String, PigeonChunkSnapshot)] = [
            ("non-plain slab (peaked/crane/billboard)", roof(plain: false)),
            ("hallway", roof(type: .hallway)),
            ("crane", roof(type: .crane)),
            ("billboard", roof(type: .billboard)),
            ("set piece", roof(setPiece: true)),
            ("boss chunk", roof(type: .boss, width: 920)),
            ("early chunk < 3", roof(index: 2)),
            ("narrower than word", roof(width: minW - 4)),
            ("tall obstacle intruding into word band", roof(obstacles: [CGRect(x: 2_100, y: 155, width: 46, height: 40)]))
        ]
        for (label, candidate) in cases {
            XCTAssertFalse(
                PigeonWordPlanner.isEligibleRoof(candidate, word: word, neighbours: [candidate]),
                "should reject \(label)"
            )
        }

        // Standard low obstacles and slide beams sit below the elevated word band and are allowed.
        let lowCrate = CGRect(x: 2_150, y: 140, width: 14, height: 9)
        let standardOverhead = CGRect(x: 2_240, y: 153, width: 46, height: 22)
        let roofWithStandardObstacles = roof(width: minW + 20, obstacles: [lowCrate, standardOverhead])
        XCTAssertTrue(PigeonWordPlanner.isEligibleRoof(roofWithStandardObstacles, word: word, neighbours: [roofWithStandardObstacles]))
    }

    func testTeachingLastTrainAndNearbyBossAreExcluded() {
        XCTAssertTrue(PigeonWordPlanner.isExcludedStretch(roof(minX: 400)))
        XCTAssertTrue(PigeonWordPlanner.isExcludedStretch(roof(minX: CGFloat(LastTrainEvent.lowerBound) * 10 - 200)))
        XCTAssertTrue(PigeonWordPlanner.isExcludedStretch(roof(minX: CGFloat(LastTrainEvent.upperBound) * 10)))
        XCTAssertFalse(PigeonWordPlanner.isExcludedStretch(roof(minX: 2_000)))
        XCTAssertFalse(PigeonWordPlanner.isExcludedStretch(roof(minX: 18_000)))

        let plain = roof(index: 8, minX: 3_000, width: 500)
        let nearbyBoss = PigeonChunkSnapshot(
            index: 9,
            type: .boss,
            roofY: 140,
            minX: plain.maxX + 200,
            maxX: plain.maxX + 1_150,
            isPlainSlab: true,
            obstacleRects: [],
            hasSetPiece: true
        )
        XCTAssertFalse(PigeonWordPlanner.isEligibleRoof(plain, word: "WORK", neighbours: [plain, nearbyBoss]))
    }
    // MARK: - Runtime System & Wave Scatter Tests

    private let dt: TimeInterval = 1.0 / 60.0

    private func roofChunk(
        index: Int,
        minX: CGFloat,
        width: CGFloat = 520,
        roofY: CGFloat = 140,
        plain: Bool = true
    ) -> PigeonChunkSnapshot {
        PigeonChunkSnapshot(
            index: index,
            type: .roof,
            roofY: roofY,
            minX: minX,
            maxX: minX + width,
            isPlainSlab: plain,
            obstacleRects: [],
            hasSetPiece: false
        )
    }

    private func roofStrip(count: Int = 25, startX: CGFloat = 1_500) -> [PigeonChunkSnapshot] {
        var chunks: [PigeonChunkSnapshot] = []
        var x = startX
        for i in 4..<(4 + count) {
            chunks.append(roofChunk(index: i, minX: x))
            x += 620
        }
        return chunks
    }

    private func makeFrame(
        chunks: [PigeonChunkSnapshot],
        playerX: CGFloat,
        speed: CGFloat = 240,
        busy: Bool = false,
        nextBossWorldX: CGFloat = .infinity,
        cameraLeftX: CGFloat? = nil
    ) -> RooftopPigeonFrame {
        RooftopPigeonFrame(
            dt: dt,
            playerRect: CGRect(x: playerX - 8, y: 140, width: 16, height: 18),
            playerX: playerX,
            playerSpeed: speed,
            isPlayerOnFloor: true,
            distanceMeters: max(0, Int(playerX / 10)),
            chunks: chunks,
            nextBossWorldX: nextBossWorldX,
            attentionBusy: busy,
            cameraLeftX: cameraLeftX ?? (playerX - 240)
        )
    }

    private func spawnFirstFormation(
        city: GameCity = .tokyo,
        chunks: [PigeonChunkSnapshot],
        world: SKNode,
        reservedRoofs: Set<Int> = []
    ) -> (system: PigeonWordFormationSystem, seed: UInt64, appearEvent: PigeonWordEvent)? {
        let system = PigeonWordFormationSystem()
        for seed in UInt64(1)...40 {
            system.reset(seed: seed, city: city, endless: true, worldLayer: world)
            let events = system.update(makeFrame(chunks: chunks, playerX: 1_100), reservedRoofs: reservedRoofs)
            if let appeared = events.first(where: {
                if case .formationAppeared = $0 { return true }
                return false
            }) {
                return (system, seed, appeared)
            }
        }
        return nil
    }

    func testDailyModeStaysStrictlyDisabledAndSpawnsZeroNodes() {
        let world = SKNode()
        let system = PigeonWordFormationSystem()
        let chunks = roofStrip()
        system.reset(seed: 7, city: .newYork, endless: false, worldLayer: world)

        XCTAssertFalse(system.isEnabled)
        var x: CGFloat = 1_100
        for _ in 0..<2_000 {
            let events = system.update(makeFrame(chunks: chunks, playerX: x))
            XCTAssertTrue(events.isEmpty)
            x += 8
        }
        XCTAssertFalse(system.hasActiveFormation)
        XCTAssertEqual(system.totalFormationsShown, 0)
        XCTAssertEqual(system.totalFormationsScattered, 0)
        XCTAssertEqual(world.children.count, 0)
    }

    func testScatterWaveProgressesLeftToRightFiresStartOnceAndCleansUp() throws {
        let world = SKNode()
        let chunks = roofStrip(count: 1, startX: 1_800)
        let spawned = try XCTUnwrap(spawnFirstFormation(city: .tokyo, chunks: chunks, world: world))
        let system = spawned.system
        let layout = try XCTUnwrap(system.activeLayout)
        let word = try XCTUnwrap(system.activeWord)

        XCTAssertTrue(PigeonWordCatalog.words(for: .tokyo).contains(word))
        XCTAssertEqual(system.totalFormationsShown, 1)
        XCTAssertEqual(system.totalFormationsScattered, 0)
        XCTAssertEqual(system.scatterProgress, 0)
        XCTAssertNotNil(world.childNode(withName: PigeonWordFormationSystem.rootNodeName))

        let root = try XCTUnwrap(system.formationRootNode)
        let birds = root.children.filter { $0.name == PigeonWordFormationSystem.birdNodeName }
        XCTAssertEqual(birds.count, layout.birdPositions.count)
        XCTAssertNotNil(root.childNode(withName: PigeonWordFormationSystem.backdropNodeName))

        // Sweep playerX gradually left-to-right across the formation.
        let minBirdX = try XCTUnwrap(system.activeBirdInitialXs.first)
        let maxBirdX = try XCTUnwrap(system.activeBirdInitialXs.last)
        let startSweepX = minBirdX - PigeonWordTuning.scatterLead - 24
        let endSweepX = maxBirdX - PigeonWordTuning.scatterLead + 24

        var scatterStartedEvents: [PigeonWordEvent] = []
        var clearedEvents: [PigeonWordEvent] = []
        var sawPartial = false
        var sawComplete = false
        var previousProgress: Double = 0

        var x = startSweepX
        while x <= endSweepX {
            let events = system.update(makeFrame(chunks: chunks, playerX: x, speed: 220))
            for event in events {
                if case .formationScatterStarted = event { scatterStartedEvents.append(event) }
                if case .formationCleared = event { clearedEvents.append(event) }
            }

            let progress = system.scatterProgress
            XCTAssertGreaterThanOrEqual(progress, previousProgress, "scatterProgress must increase monotonically")
            previousProgress = progress

            // Verify left-to-right ordering: every scattered bird must have initialX <= any unscattered bird.
            let xs = system.activeBirdInitialXs
            let flags = system.activeScatteredFlags
            if let lastScattered = zip(xs, flags).filter({ $0.1 }).map(\.0).max(),
               let firstUnscattered = zip(xs, flags).filter({ !$0.1 }).map(\.0).min() {
                XCTAssertLessThanOrEqual(lastScattered, firstUnscattered + 0.001, "birds must scatter left-to-right")
            }

            if progress > 0 && progress < 1 { sawPartial = true }
            if progress >= 1 { sawComplete = true }
            x += 8
        }

        XCTAssertTrue(sawPartial, "expected partial scatter progress while crossing the word")
        XCTAssertTrue(sawComplete, "expected scatterProgress to reach 1.0 after crossing the word")
        XCTAssertEqual(scatterStartedEvents.count, 1, "formationScatterStarted must fire exactly once")
        XCTAssertEqual(system.totalFormationsScattered, 1)

        // Advance time until all scattered birds finish fading out and the formation cleans up.
        for _ in 0..<180 {
            let events = system.update(makeFrame(chunks: chunks, playerX: endSweepX + 100, speed: 220))
            for event in events {
                if case .formationScatterStarted = event { scatterStartedEvents.append(event) }
                if case .formationCleared = event { clearedEvents.append(event) }
            }
            if !system.hasActiveFormation { break }
        }

        XCTAssertEqual(scatterStartedEvents.count, 1)
        XCTAssertEqual(clearedEvents, [.formationCleared(word: word)])
        XCTAssertFalse(system.hasActiveFormation)
        XCTAssertNil(system.activeWord)
        XCTAssertNil(system.activeChunkIndex)
        XCTAssertEqual(system.scatterProgress, 0)
        XCTAssertNil(world.childNode(withName: PigeonWordFormationSystem.rootNodeName))
    }

    func testReservedRoofsAndCooldownAreRespected() throws {
        let world = SKNode()
        let chunks = roofStrip(count: 20, startX: 1_800)

        let baseline = try XCTUnwrap(spawnFirstFormation(city: .london, chunks: chunks, world: world))
        let firstChunk = try XCTUnwrap(baseline.system.activeChunkIndex)

        // Reserving that roof forces the planner onto another roof (or none if all reserved).
        let system = PigeonWordFormationSystem()
        system.reset(seed: baseline.seed, city: .london, endless: true, worldLayer: world)
        system.update(makeFrame(chunks: chunks, playerX: 1_100), reservedRoofs: [firstChunk])
        XCTAssertNotEqual(system.activeChunkIndex, firstChunk)

        system.reset(seed: baseline.seed, city: .london, endless: true, worldLayer: world)
        system.update(makeFrame(chunks: chunks, playerX: 1_100), reservedRoofs: Set(chunks.map(\.index)))
        XCTAssertFalse(system.hasActiveFormation)

        // Cooldown separates consecutive formations by at least PigeonWordTuning.cooldownDistance.
        system.reset(seed: baseline.seed, city: .london, endless: true, worldLayer: world)
        var offerRoofs: [PigeonChunkSnapshot] = []
        var x: CGFloat = 1_100
        while x < chunks.last!.maxX {
            let events = system.update(makeFrame(chunks: chunks, playerX: x, speed: 280))
            for event in events {
                if case .formationAppeared(_, let idx) = event,
                   let r = chunks.first(where: { $0.index == idx }) {
                    offerRoofs.append(r)
                }
            }
            x += 12
        }
        XCTAssertGreaterThanOrEqual(offerRoofs.count, 2)
        for i in 1..<offerRoofs.count {
            let gap = offerRoofs[i].minX - offerRoofs[i - 1].maxX
            XCTAssertGreaterThanOrEqual(gap, PigeonWordTuning.cooldownDistance)
        }
    }

    func testDismissClearAndChunkRecycleCleanUpNodes() throws {
        let world = SKNode()
        let chunks = roofStrip(count: 1, startX: 1_800)
        let spawned = try XCTUnwrap(spawnFirstFormation(city: .beijing, chunks: chunks, world: world))
        let system = spawned.system

        // dismiss() removes live nodes but preserves totalFormationsShown.
        system.dismiss()
        XCTAssertFalse(system.hasActiveFormation)
        XCTAssertNil(system.activeWord)
        XCTAssertNil(system.activeChunkIndex)
        XCTAssertEqual(system.totalFormationsShown, 1)
        XCTAssertNil(world.childNode(withName: PigeonWordFormationSystem.rootNodeName))

        // clear() removes live nodes and resets counters and enabled state.
        let spawned2 = try XCTUnwrap(spawnFirstFormation(city: .beijing, chunks: chunks, world: world))
        spawned2.system.clear()
        XCTAssertFalse(spawned2.system.isEnabled)
        XCTAssertFalse(spawned2.system.hasActiveFormation)
        XCTAssertEqual(spawned2.system.totalFormationsShown, 0)
        XCTAssertEqual(spawned2.system.totalFormationsScattered, 0)
        XCTAssertNil(world.childNode(withName: PigeonWordFormationSystem.rootNodeName))

        // Recycling the roof while perched clears the formation and emits formationCleared.
        let spawned3 = try XCTUnwrap(spawnFirstFormation(city: .shanghai, chunks: chunks, world: world))
        let recycledWord = try XCTUnwrap(spawned3.system.activeWord)
        let events = spawned3.system.update(makeFrame(chunks: [], playerX: 1_200))
        XCTAssertEqual(events, [.formationCleared(word: recycledWord)])
        XCTAssertFalse(spawned3.system.hasActiveFormation)
        XCTAssertNil(world.childNode(withName: PigeonWordFormationSystem.rootNodeName))
    }

    func testReduceMotionDisablesIdleBobWingbeatAndFeathers() throws {
        MotionEffectsPolicy.reduceMotionOverride = true
        defer { MotionEffectsPolicy.resetForTesting() }

        let world = SKNode()
        let chunks = roofStrip(count: 1, startX: 1_800)
        let spawned = try XCTUnwrap(spawnFirstFormation(city: .barcelona, chunks: chunks, world: world))
        let system = spawned.system
        let root = try XCTUnwrap(system.formationRootNode)

        let birds = root.children.compactMap { $0 as? SKSpriteNode }.filter { $0.name == PigeonWordFormationSystem.birdNodeName }
        XCTAssertFalse(birds.isEmpty)
        for bird in birds {
            XCTAssertFalse(bird.hasActions(), "perched birds should not animate under Reduce Motion")
        }

        let maxX = try XCTUnwrap(system.activeBirdInitialXs.last)
        system.update(makeFrame(chunks: chunks, playerX: maxX + 100))
        XCTAssertEqual(system.scatterProgress, 1.0)
        for bird in birds {
            XCTAssertNil(bird.action(forKey: "pigeonWord.fly"), "scattered birds should hold single flight pose under Reduce Motion")
        }
        XCTAssertEqual(MotionEffectsPolicy.liveTransientCount(in: world), 0, "no feathers under Reduce Motion")
    }

    func testLevelBuilderIntegrationIsSideEffectFreeAndSpawnsAcrossCities() {
        let world = SKNode()
        let foreground = SKNode()

        // Verify level generation is byte-for-byte identical with and without PigeonWordFormationSystem.
        let baselineBuilder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        baselineBuilder.reset(
            theme: GameTheme.day.palette,
            seed: 42,
            modifiers: RunModifiers.combine(city: .tokyo, theme: .day),
            mode: .endless
        )
        var x: CGFloat = 40
        var speed: CGFloat = 210
        for _ in 0..<2_500 {
            _ = baselineBuilder.update(
                dt: dt,
                playerPosition: CGPoint(x: x, y: 120),
                playerVelocityX: speed,
                isPlayerDashing: false,
                cameraLeftX: x - 240,
                cameraRightX: x + 320
            )
            x += speed * CGFloat(dt)
            speed = min(speed + 0.02, 400)
        }
        let baselineChunks = baselineBuilder.chunks.map { "\($0.index):\($0.type):\($0.frame):\($0.obstacles.count):\($0.doves.count)" }

        let pairedWorld = SKNode()
        let pairedForeground = SKNode()
        let pairedBuilder = LevelBuilder(worldLayer: pairedWorld, foregroundLayer: pairedForeground, theme: GameTheme.day.palette)
        pairedBuilder.reset(
            theme: GameTheme.day.palette,
            seed: 42,
            modifiers: RunModifiers.combine(city: .tokyo, theme: .day),
            mode: .endless
        )
        let wordSystem = PigeonWordFormationSystem()
        wordSystem.reset(seed: 42, city: .tokyo, endless: true, worldLayer: pairedWorld)

        x = 40
        speed = 210
        var appearedWords: [String] = []
        for _ in 0..<2_500 {
            _ = pairedBuilder.update(
                dt: dt,
                playerPosition: CGPoint(x: x, y: 120),
                playerVelocityX: speed,
                isPlayerDashing: false,
                cameraLeftX: x - 240,
                cameraRightX: x + 320
            )
            let snapshots = pairedBuilder.chunks.map { PigeonChunkSnapshot(chunk: $0) }
            var frame = RooftopPigeonFrame(
                dt: dt,
                playerRect: CGRect(x: x - 8, y: 120, width: 16, height: 18),
                playerX: x,
                playerSpeed: speed,
                isPlayerOnFloor: true,
                distanceMeters: Int(x / 10),
                chunks: snapshots,
                nextBossWorldX: pairedBuilder.nextBossWorldX,
                attentionBusy: false,
                cameraLeftX: x - 240
            )
            frame.cameraRightX = x + 320
            for event in wordSystem.update(frame) {
                if case .formationAppeared(let word, _) = event {
                    appearedWords.append(word)
                }
            }
            x += speed * CGFloat(dt)
            speed = min(speed + 0.02, 400)
        }
        let pairedChunks = pairedBuilder.chunks.map { "\($0.index):\($0.type):\($0.frame):\($0.obstacles.count):\($0.doves.count)" }
        XCTAssertEqual(baselineChunks, pairedChunks, "PigeonWordFormationSystem must never alter level generation")
        XCTAssertFalse(appearedWords.isEmpty, "expected at least one word formation during a real Tokyo run")
        XCTAssertTrue(appearedWords.allSatisfy { PigeonWordCatalog.words(for: .tokyo).contains($0) })
    }
}
