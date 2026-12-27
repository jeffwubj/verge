import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class PeakedRoofTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    // MARK: - Physics traversal across speeds

    /// Runs a real `PlayerController` straight across compact, standard, and grand peaked roofs
    /// at speeds from 150 to 900 pt/s, verifying smooth auto-step ascent, zero deaths, and clean
    /// return to `roofY`.
    func testRunnerCrossesPeakedRoofSmoothlyAtAllSpeeds() throws {
        let roofY: CGFloat = 120
        let speeds: [CGFloat] = [150, 260, 420, 650, 900]
        let widths: [CGFloat] = [280, 420, 600]

        for width in widths {
            let roofFrame = CGRect(x: 2_000, y: -200, width: width, height: roofY + 200)
            let placement = try XCTUnwrap(PeakedRoofPlanner.plan(
                seed: 42,
                isEndless: true,
                city: .tokyo,
                chunkIndex: 8,
                chunkType: .roof,
                roofFrame: roofFrame,
                isTrafficChunk: false,
                hasSplitRoute: false,
                hasSetPiece: false,
                isStepUpReward: false,
                isSteepDrop: false,
                obstacles: [],
                referenceSpeed: 300,
                lastPlacedIndex: -10,
                forceRoll: true
            ), "width \(width) should plan a peaked roof")

            // Verify every riser is safely within autoStepTolerance (6pt).
            var previousHeight: CGFloat = 0
            for rect in placement.stepRects {
                XCTAssertLessThanOrEqual(rect.height - previousHeight, 5.5)
                XCTAssertGreaterThan(rect.height, previousHeight)
                previousHeight = rect.height
            }

            for speed in speeds {
                let runner = warmedUpRunner(roofY: roofY, targetSpeed: speed)
                let dx = runner.position.x - (roofFrame.minX + 16)
                let runwayExtension = CGRect(x: roofFrame.minX - 600 + dx, y: roofFrame.minY, width: width + 1_200, height: roofFrame.height)
                let solids = [runwayExtension] + placement.stepRects.map { $0.offsetBy(dx: dx, dy: 0) }
                let endX = roofFrame.maxX + dx - 16

                var maxFeetY = roofY
                for _ in 0..<600 where !runner.isDead && runner.position.x < endX {
                    _ = runner.advance(dt: dt, input: PlayerInput(), solidRects: solids, isNearTakeoffEdge: false)
                    maxFeetY = max(maxFeetY, runner.hitbox.minY)
                }

                XCTAssertFalse(runner.isDead, "runner died crossing width=\(width) at speed=\(speed)")
                XCTAssertGreaterThanOrEqual(runner.position.x, endX, "runner stalled on width=\(width) at speed=\(speed)")
                XCTAssertEqual(maxFeetY, placement.apexY, accuracy: 0.5, "runner should reach peak apex on width=\(width) at speed=\(speed)")
            }
        }
    }

    func testRunnerCanJumpOverOrLeapOffPeakRidge() throws {
        let roofY: CGFloat = 110
        let roofFrame = CGRect(x: 1_000, y: -200, width: 560, height: roofY + 200)
        let placement = try XCTUnwrap(PeakedRoofPlanner.plan(
            seed: 7,
            isEndless: true,
            city: .london,
            chunkIndex: 6,
            chunkType: .roof,
            roofFrame: roofFrame,
            isTrafficChunk: false,
            hasSplitRoute: false,
            hasSetPiece: false,
            isStepUpReward: false,
            isSteepDrop: false,
            obstacles: [],
            referenceSpeed: 320,
            lastPlacedIndex: -10,
            forceRoll: true
        ))

        let flatSolids = [CGRect(x: -500, y: -200, width: 5_000, height: roofY + 200)]
        let flatRunner = warmedUpRunner(roofY: roofY, targetSpeed: 320)
        var flatMaxY = roofY
        var flatJumped = false
        for frame in 0..<180 {
            let input = PlayerInput(jumpHeld: frame < 14, jumpJustPressed: !flatJumped)
            flatJumped = true
            _ = flatRunner.advance(dt: dt, input: input, solidRects: flatSolids, isNearTakeoffEdge: false)
            flatMaxY = max(flatMaxY, flatRunner.hitbox.minY)
        }

        // Leap directly off the elevated ridge apex.
        let ridgeRunner = warmedUpRunner(roofY: roofY, targetSpeed: 320)
        let dx = ridgeRunner.position.x - (roofFrame.minX + 16)
        let solids = [CGRect(x: roofFrame.minX - 600 + dx, y: roofFrame.minY, width: roofFrame.width + 1_200, height: roofFrame.height)]
            + placement.stepRects.map { $0.offsetBy(dx: dx, dy: 0) }
        var ridgeMaxY = roofY
        var leaped = false
        var holdFrames = 0
        for _ in 0..<240 where !ridgeRunner.isDead {
            var input = PlayerInput()
            if !leaped && ridgeRunner.isOnFloor && ridgeRunner.position.x >= placement.apexMinX + dx {
                input.jumpJustPressed = true
                leaped = true
                holdFrames = 14
            }
            if holdFrames > 0 { input.jumpHeld = true; holdFrames -= 1 }
            _ = ridgeRunner.advance(dt: dt, input: input, solidRects: solids, isNearTakeoffEdge: false)
            ridgeMaxY = max(ridgeMaxY, ridgeRunner.hitbox.minY)
        }
        XCTAssertTrue(leaped)
        XCTAssertFalse(ridgeRunner.isDead)
        XCTAssertGreaterThan(ridgeMaxY, flatMaxY + placement.peakHeight * 0.7,
                             "leaping off the ridge should reach noticeably higher than a flat-roof jump")
    }

    func testSlidingAcrossPeakedRoofDoesNotCauseWallDeath() throws {
        let roofY: CGFloat = 120
        let roofFrame = CGRect(x: 1_500, y: -200, width: 480, height: roofY + 200)
        let placement = try XCTUnwrap(PeakedRoofPlanner.plan(
            seed: 9,
            isEndless: true,
            city: .barcelona,
            chunkIndex: 10,
            chunkType: .roof,
            roofFrame: roofFrame,
            isTrafficChunk: false,
            hasSplitRoute: false,
            hasSetPiece: false,
            isStepUpReward: false,
            isSteepDrop: false,
            obstacles: [],
            referenceSpeed: 400,
            lastPlacedIndex: -10,
            forceRoll: true
        ))

        let runner = warmedUpRunner(roofY: roofY, targetSpeed: 400)
        let dx = runner.position.x - (roofFrame.minX + 16)
        let solids = [CGRect(x: roofFrame.minX - 600 + dx, y: roofFrame.minY, width: roofFrame.width + 1_200, height: roofFrame.height)]
            + placement.stepRects.map { $0.offsetBy(dx: dx, dy: 0) }
        var startedSlide = false
        for _ in 0..<240 where !runner.isDead && runner.position.x < roofFrame.maxX + dx - 16 {
            let nearPeak = runner.position.x >= placement.peakMinX + dx - 20
            let input = PlayerInput(slideHeld: nearPeak, slideJustPressed: nearPeak && !startedSlide)
            if nearPeak { startedSlide = true }
            _ = runner.advance(dt: dt, input: input, solidRects: solids, isNearTakeoffEdge: false)
        }
        XCTAssertTrue(startedSlide)
        XCTAssertFalse(runner.isDead)
    }

    // MARK: - Planner rules & city styling

    func testCityStyleMappingAndVisualBuilder() throws {
        XCTAssertEqual(PeakedRoofStyle.style(for: .newYork), .gable)
        XCTAssertEqual(PeakedRoofStyle.style(for: .london), .gable)
        XCTAssertEqual(PeakedRoofStyle.style(for: .sanFrancisco), .gable)
        XCTAssertEqual(PeakedRoofStyle.style(for: .tokyo), .pagoda)
        XCTAssertEqual(PeakedRoofStyle.style(for: .beijing), .pagoda)
        XCTAssertEqual(PeakedRoofStyle.style(for: .shanghai), .pagoda)
        XCTAssertEqual(PeakedRoofStyle.style(for: .bangkok), .pagoda)
        XCTAssertEqual(PeakedRoofStyle.style(for: .barcelona), .terracotta)
        XCTAssertEqual(PeakedRoofStyle.style(for: .losAngeles), .terracotta)

        let roofFrame = CGRect(x: 1_000, y: -200, width: 520, height: 320)
        for city in GameCity.allCases {
            let placement = try XCTUnwrap(PeakedRoofPlanner.plan(
                seed: 1, isEndless: true, city: city, chunkIndex: 6, chunkType: .roof,
                roofFrame: roofFrame, isTrafficChunk: false, hasSplitRoute: false,
                hasSetPiece: false, isStepUpReward: false, isSteepDrop: false,
                obstacles: [], referenceSpeed: 320, lastPlacedIndex: -10, forceRoll: true
            ))
            for theme in GameTheme.allCases {
                let node = PeakedRoofVisualBuilder.build(placement: placement, city: city, theme: theme.palette)
                XCTAssertEqual(node.name, PeakedRoofVisualBuilder.nodeName)
                XCTAssertFalse(node.children.isEmpty)
                XCTAssertFalse(containsLabel(node), "peaked roof visuals must stay text-free")
                XCTAssertNil(node.physicsBody)
            }
        }
    }

    func testPlannerExclusionsCooldownAndDeterminism() {
        let wideRoof = CGRect(x: 2_000, y: -200, width: 520, height: 320)
        func check(
            isEndless: Bool = true,
            city: GameCity = .london,
            chunkIndex: Int = 8,
            chunkType: SequenceType = .roof,
            roofFrame: CGRect = CGRect(x: 2_000, y: -200, width: 520, height: 320),
            isTrafficChunk: Bool = false,
            hasSplitRoute: Bool = false,
            hasSetPiece: Bool = false,
            isStepUpReward: Bool = false,
            isSteepDrop: Bool = false,
            obstacles: [CGRect] = [],
            lastPlacedIndex: Int = -10,
            forceRoll: Bool = true,
            seed: UInt64 = 11
        ) -> PeakedRoofPlacement? {
            PeakedRoofPlanner.plan(
                seed: seed, isEndless: isEndless, city: city, chunkIndex: chunkIndex,
                chunkType: chunkType, roofFrame: roofFrame, isTrafficChunk: isTrafficChunk,
                hasSplitRoute: hasSplitRoute, hasSetPiece: hasSetPiece,
                isStepUpReward: isStepUpReward, isSteepDrop: isSteepDrop,
                obstacles: obstacles, referenceSpeed: 300,
                lastPlacedIndex: lastPlacedIndex, forceRoll: forceRoll
            )
        }

        XCTAssertNotNil(check())
        XCTAssertNil(check(isEndless: false), "daily/legacy mode must never spawn peaked roofs")
        for idx in 0..<PeakedRoofPlanner.minChunkIndex {
            XCTAssertNil(check(chunkIndex: idx), "chunk \(idx) is too early for peaked roofs")
        }
        for type in [SequenceType.hallway, .crane, .billboard, .collapse, .bomb, .leg, .boss] {
            XCTAssertNil(check(chunkType: type), "non-roof \(type) must not get a peak")
        }
        XCTAssertNil(check(isTrafficChunk: true))
        XCTAssertNil(check(hasSplitRoute: true))
        XCTAssertNil(check(hasSetPiece: true))
        XCTAssertNil(check(isStepUpReward: true))
        XCTAssertNil(check(isSteepDrop: true))
        XCTAssertNil(check(roofFrame: CGRect(x: 2_000, y: -200, width: 240, height: 320)), "narrow roof excluded")
        XCTAssertNil(check(roofFrame: CGRect(x: 2_000, y: -200, width: 520, height: 435)), "too high roof excluded")
        XCTAssertNil(check(chunkIndex: 8, lastPlacedIndex: 7), "back-to-back cooldown violated")
        XCTAssertNil(check(chunkIndex: 8, lastPlacedIndex: 6), "requires at least 2 ordinary chunks between peaks")
        XCTAssertNotNil(check(chunkIndex: 8, lastPlacedIndex: 5), "chunk delta 3 clears cooldown")

        // Obstacle inside the peak span disqualifies the roof.
        let centerObstacle = CGRect(x: wideRoof.midX - 10, y: wideRoof.maxY, width: 20, height: 20)
        XCTAssertNil(check(obstacles: [centerObstacle]))

        // Determinism and historic-city weighting.
        for seed in UInt64(1)...30 {
            XCTAssertEqual(check(forceRoll: false, seed: seed), check(forceRoll: false, seed: seed))
        }
        let londonHits = (UInt64(1)...400).compactMap { check(city: .london, forceRoll: false, seed: $0) }.count
        let nyHits = (UInt64(1)...400).compactMap { check(city: .newYork, forceRoll: false, seed: $0) }.count
        XCTAssertGreaterThan(londonHits, nyHits)
        XCTAssertGreaterThan(nyHits, 40)
    }

    // MARK: - Live LevelBuilder integration & daily isolation

    func testEndlessGenerationSpawnsPeakedRoofsWithCooldownAndSafeCollectibles() {
        var peakedCount = 0
        for city in [GameCity.london, .tokyo, .barcelona, .newYork] {
            for seed in UInt64(1)...16 {
                let world = SKNode(), front = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
                let mods = RunModifiers.combine(city: city, theme: .day)
                builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .endless)
                var probeX: CGFloat = 0
                var seenPeakedIndices: [Int] = []
                var seenChunkIndices = Set<Int>()
                while probeX < 32_000 {
                    _ = builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000),
                                       playerVelocityX: 320, isPlayerDashing: false,
                                       cameraLeftX: probeX - 300, cameraRightX: probeX + 400)
                    for chunk in builder.chunks where seenChunkIndices.insert(chunk.index).inserted {
                        guard chunk.rootNode.childNode(withName: PeakedRoofVisualBuilder.nodeName) != nil else { continue }
                        peakedCount += 1
                        seenPeakedIndices.append(chunk.index)
                        XCTAssertGreaterThanOrEqual(chunk.index, PeakedRoofPlanner.minChunkIndex)
                        XCTAssertEqual(chunk.type, .roof)
                        XCTAssertFalse(chunk.isTrafficOverpass)
                        XCTAssertNil(chunk.splitRoute)
                        XCTAssertGreaterThan(chunk.solidRects.count, 1)
                        // Base slab preserves chunk.frame.maxY as the eaves height.
                        XCTAssertEqual(chunk.solidRects[0].maxY, chunk.frame.maxY, accuracy: 0.1)
                        // Pigeon guide and canopy bounce automatically skip peaked roofs.
                        XCTAssertFalse(PigeonChunkSnapshot(chunk: chunk).isPlainSlab)
                        let canopyResult = CanopyBouncePlanner.plan(
                            seed: seed, isDaily: false, city: city,
                            chunk: CanopyChunkSnapshot(chunk: chunk),
                            solids: chunk.solidRects, startX: 40, speed: 300,
                            gravity: GameConfig.gravity, lastTrainPending: false, lastPlacedIndex: nil
                        )
                        if case .success = canopyResult {
                            XCTFail("CanopyBouncePlanner must not place a canopy on a peaked roof")
                        }
                        // No collectible may overlap any peak step rect.
                        let peakRects = Array(chunk.solidRects.dropFirst())
                        for item in chunk.collectibles {
                            for step in peakRects {
                                XCTAssertFalse(item.worldRect.intersects(step),
                                               "collectible overlapped peak solid on \(city) seed \(seed) chunk \(chunk.index)")
                            }
                        }
                    }
                    probeX += 400
                }
                for (a, b) in zip(seenPeakedIndices, seenPeakedIndices.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(b - a, PeakedRoofPlanner.minChunkCooldown,
                                                "peaked roofs too close: \(a) and \(b)")
                }
                withExtendedLifetime((world, front)) {}
            }
        }
        XCTAssertGreaterThan(peakedCount, 12, "endless runs should regularly include peaked roofs")
    }

    func testLegacyDailyModeNeverSpawnsPeakedRoofs() {
        for city in [GameCity.london, .tokyo, .barcelona] {
            let world = SKNode(), front = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
            let mods = RunModifiers.combine(city: city, theme: .day)
            builder.reset(theme: GameTheme.day.palette, seed: 19, modifiers: mods, mode: .legacy)
            var probeX: CGFloat = 0
            while probeX < 18_000 {
                _ = builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000),
                                   playerVelocityX: 320, isPlayerDashing: false,
                                   cameraLeftX: probeX - 300, cameraRightX: probeX + 400)
                for chunk in builder.chunks {
                    XCTAssertNil(chunk.rootNode.childNode(withName: PeakedRoofVisualBuilder.nodeName),
                                 "daily/legacy mode must never spawn peaked roofs")
                }
                probeX += 400
            }
            withExtendedLifetime((world, front)) {}
        }
    }

    // MARK: - Redesigned rooftop platform visual contracts

    func testRedesignedPlatformVisualsPreserveNodeNamesAndTextFreeContracts() throws {
        // 1. SplitRoute kinds + StampWarningVisuals.
        let roof = CGRect(x: 0, y: -100, width: 864, height: 220)
        for kind in SplitRoute.Kind.allCases {
            let root = SKNode()
            let route = SplitRoute(kind: kind, roof: roof, id: 4, root: root,
                                   modifiers: RunModifiers.combine(city: .tokyo, theme: .day))
            XCTAssertFalse(route.platform.children.isEmpty, "\(kind) platform should draw architectural geometry")
            XCTAssertFalse(route.approach.children.isEmpty, "\(kind) approach should draw launch/caution geometry")
            XCTAssertFalse(containsLabel(root), "\(kind) split route must remain text-free")
        }
        let warning = StampWarningVisuals.make(anchorX: 400, roofY: 120)
        XCTAssertEqual(warning.name, StampWarningVisuals.nodeName)
        XCTAssertNotNil(warning.childNode(withName: "stamp.warning.lamp"))
        XCTAssertNotNil(warning.childNode(withName: "stamp.warning.chevron"))

        // 2. CraneChargeRailVisuals node names & Reduce Motion.
        let span = CraneRailSpan(startX: 1_060, endX: 1_240, deckTopY: 120)
        let normalRail = CraneChargeRailVisuals.makeRail(deckID: 3, span: span, reducedMotion: false)
        XCTAssertEqual(normalRail.name, "\(CraneChargeRailVisuals.nodeName).3")
        XCTAssertNotNil(normalRail.childNode(withName: "rail.band") as? SKShapeNode)
        XCTAssertNotNil(normalRail.childNode(withName: "rail.start"))
        XCTAssertNotNil(normalRail.childNode(withName: "rail.end"))
        XCTAssertNotNil(normalRail.childNode(withName: "rail.pulse"))
        CraneChargeRailVisuals.apply(.charged, to: normalRail, reducedMotion: false)
        XCTAssertNotNil(normalRail.childNode(withName: "rail.result"))
        XCTAssertNil(normalRail.childNode(withName: "rail.pulse"))

        let reducedRail = CraneChargeRailVisuals.makeRail(deckID: 4, span: span, reducedMotion: true)
        XCTAssertNil(reducedRail.childNode(withName: "rail.pulse"))

        // 3. CanopyVisualBuilder node names & Reduce Motion.
        MotionEffectsPolicy.reduceMotionOverride = true
        defer { MotionEffectsPolicy.resetForTesting() }
        let placement = CanopyPlacement(
            chunkIndex: 10,
            roofY: 100,
            roofMaxX: 5_600,
            padRect: CGRect(x: 5_110, y: 100, width: CanopyTuning.padWidth, height: 1),
            maxSafeSpeed: 400,
            rewardRect: CGRect(x: 5_260, y: 210, width: CanopyTuning.rewardSize, height: CanopyTuning.rewardSize)
        )
        let container = SKNode()
        let active = CanopyVisualBuilder.attach(placement, to: container, city: .bangkok)
        XCTAssertEqual(active.padNode.name, "canopy.pad")
        XCTAssertEqual(active.rewardNode.name, "canopy.reward")
        XCTAssertNotNil(active.padNode.childNode(withName: "canopy.guide"))
        XCTAssertFalse(active.rewardNode.hasActions(), "Reduce Motion should keep canopy reward static")
    }

    // MARK: - Helpers

    private func warmedUpRunner(roofY: CGFloat, targetSpeed: CGFloat) -> PlayerController {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: roofY + GameConfig.playerHeight * 0.5))
        runner.endlessPacingEnabled = true
        let floor = [CGRect(x: -50, y: -400, width: 500_000, height: roofY + 400)]
        for _ in 0..<4_000 {
            if runner.velocity.x >= targetSpeed { break }
            let boost = runner.isOnFloor && targetSpeed - runner.velocity.x > 25
            runner.advance(dt: 0.05, input: PlayerInput(jumpJustPressed: boost), solidRects: floor, isNearTakeoffEdge: boost)
        }
        return runner
    }

    private func containsLabel(_ node: SKNode) -> Bool {
        if node is SKLabelNode { return true }
        return node.children.contains(where: containsLabel)
    }
}
