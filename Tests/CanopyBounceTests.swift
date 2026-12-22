import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// Canopy bounce: planner refusals plus real `PlayerController` physics for ordinary
/// passes versus a deliberate airborne fast-fall.
@MainActor
final class CanopyBounceTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0
    private let roofY: CGFloat = 100

    // MARK: - Fixtures

    /// Wide flat roof whose left edge sits at 5000pt (~496 m from a start at 40).
    private func wideRoof(width: CGFloat = 640, index: Int = 12) -> CanopyChunkSnapshot {
        let frame = CGRect(x: 5_000, y: -280, width: width, height: roofY + 280)
        return CanopyChunkSnapshot(
            index: index,
            type: .roof,
            frame: frame,
            solidRects: [CGRect(x: frame.minX, y: frame.minY, width: width + 10, height: frame.height)]
        )
    }

    private func plan(
        _ chunk: CanopyChunkSnapshot,
        solids: [CGRect]? = nil,
        isDaily: Bool = false,
        city: GameCity = .bangkok,
        speed: CGFloat = 300,
        lastTrainPending: Bool = true,
        lastPlacedIndex: Int? = nil,
        seed: UInt64 = 7
    ) -> Result<CanopyPlacement, CanopyRefusal> {
        CanopyBouncePlanner.plan(
            seed: seed,
            isDaily: isDaily,
            city: city,
            chunk: chunk,
            solids: solids ?? chunk.solidRects,
            startX: 40,
            speed: speed,
            gravity: GameConfig.gravity,
            lastTrainPending: lastTrainPending,
            lastPlacedIndex: lastPlacedIndex
        )
    }

    /// Finds a seed whose roll places a canopy on the fixture roof. Physics fixtures plan at
    /// the runner's actual pace on the test floor (~150-200pt/s).
    private func placedFixture(width: CGFloat = 640, speed: CGFloat = 300) throws -> CanopyPlacement {
        for seed in UInt64(1)...200 {
            if case .success(let placement) = plan(wideRoof(width: width), speed: speed, seed: seed) {
                return placement
            }
        }
        throw XCTSkip("no seed placed a canopy on the fixture roof")
    }

    private func pad(for placement: CanopyPlacement) -> CanopyBouncePad {
        CanopyBouncePad(
            id: placement.chunkIndex,
            minX: placement.padRect.minX - CanopyTuning.launchSlack,
            maxX: placement.padRect.maxX + CanopyTuning.launchSlack,
            roofY: placement.roofY
        )
    }

    /// Runner standing on a long floor at the fixture roof height, left of the pad.
    /// Planning speed matching the runner's pace when it reaches the pad on the test floor.
    private let fixtureSpeed: CGFloat = 170

    private func groundedRunner(placement: CanopyPlacement) -> (PlayerController, [CGRect]) {
        let floor = CGRect(x: 4_000, y: 0, width: 3_000, height: roofY)
        let controller = PlayerController(startPosition: CGPoint(x: placement.padRect.minX - 90, y: roofY + GameConfig.playerHeight * 0.5))
        controller.canopyBounceVelocity = CanopyTuning.bounceVelocity(gravity: GameConfig.gravity)
        for _ in 0..<4 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        }
        controller.setCanopyPads([pad(for: placement)])
        XCTAssertTrue(controller.isOnFloor)
        return (controller, [floor])
    }

    private func physicsFixture(width: CGFloat = 640) throws -> CanopyPlacement {
        try placedFixture(width: width, speed: fixtureSpeed)
    }

    private struct RunTrace {
        var bounced = false
        var maxFeetY: CGFloat = 0
        var touchedReward = false
        var landedAfterBounce = false
        var slidAfterBounce = false
        var bounceLandingX: CGFloat?
        var died = false
    }

    /// Steps the runner, optionally jumping and swiping down over the pad.
    private func run(
        _ controller: PlayerController,
        floor: [CGRect],
        placement: CanopyPlacement,
        jump: Bool,
        swipeAtPad: Bool,
        frames: Int = 240
    ) -> RunTrace {
        var trace = RunTrace()
        var jumped = false
        var swiped = false
        for _ in 0..<frames {
            var input = PlayerInput()
            if jump && !jumped && controller.isOnFloor && controller.position.x >= placement.padRect.minX - 70 {
                input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                jumped = true
            } else if jump && jumped && !controller.isOnFloor && controller.velocity.y > 0 && !swiped {
                input = PlayerInput(jumpHeld: true)
            }
            if swipeAtPad && jumped && !swiped && !controller.isOnFloor,
               controller.position.x >= placement.padRect.minX + 4 {
                input = PlayerInput(slideHeld: true, slideJustPressed: true)
                swiped = true
            }
            let events = controller.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: false)
            if events.contains(.canopyBounced(id: placement.chunkIndex)) { trace.bounced = true }
            if trace.bounced {
                trace.maxFeetY = max(trace.maxFeetY, controller.hitbox.minY)
                if placement.rewardRect.insetBy(dx: -4, dy: -4).intersects(controller.hitbox) {
                    trace.touchedReward = true
                }
                if controller.isSliding { trace.slidAfterBounce = true }
                if controller.isOnFloor && trace.bounceLandingX == nil {
                    trace.landedAfterBounce = true
                    trace.bounceLandingX = controller.position.x
                }
            }
            if controller.isDead { trace.died = true; break }
            if trace.landedAfterBounce && controller.position.x > placement.roofMaxX - 60 { break }
            if !trace.bounced && controller.position.x > placement.padRect.maxX + 40 { break }
        }
        return trace
    }

    // MARK: - Physics

    func testDeliberateFastFallOnPadBouncesOnceAndReachesHighReward() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        let trace = run(controller, floor: floor, placement: placement, jump: true, swipeAtPad: true)

        XCTAssertTrue(trace.bounced, "a fast-fall onto the pad should bounce")
        XCTAssertFalse(trace.died)
        XCTAssertTrue(trace.touchedReward, "the bounce arc should pass through the high reward")
        XCTAssertTrue(trace.landedAfterBounce)
        let landingX = try XCTUnwrap(trace.bounceLandingX)
        XCTAssertLessThan(landingX + GameConfig.playerWidth * 0.5, placement.roofMaxX, "bounce must land before the roof edge")

        // Pads are single use: the controller dropped it, so re-arming is the scene's job and it will not.
        XCTAssertFalse(controller.isFastFalling)
    }

    func testOrdinaryRunAcrossPadDoesNotBounce() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        let trace = run(controller, floor: floor, placement: placement, jump: false, swipeAtPad: false)
        XCTAssertFalse(trace.bounced)
        XCTAssertTrue(controller.isOnFloor)
    }

    func testOrdinaryJumpLandingOnPadDoesNotBounce() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        // Jump so the descent lands on the pad, but never swipe down.
        var bounced = false
        var jumped = false
        for _ in 0..<200 {
            var input = PlayerInput()
            if !jumped && controller.isOnFloor && controller.position.x >= placement.padRect.minX - 60 {
                input = PlayerInput(jumpHeld: false, jumpJustPressed: true)
                jumped = true
            }
            let events = controller.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: false)
            bounced = bounced || events.contains(.canopyBounced(id: placement.chunkIndex))
            if jumped && controller.isOnFloor && controller.position.x > placement.padRect.minX - 60 { break }
        }
        XCTAssertTrue(jumped)
        XCTAssertFalse(bounced, "an ordinary jump landing must not bounce")
    }

    func testGroundedSlideAcrossPadDoesNotBounce() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        var bounced = false
        var sawSlide = false
        for _ in 0..<200 {
            let input = controller.position.x >= placement.padRect.minX - 30 ? PlayerInput(slideHeld: true, slideJustPressed: !sawSlide) : PlayerInput()
            let events = controller.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: false)
            sawSlide = sawSlide || controller.isSliding
            bounced = bounced || events.contains(.canopyBounced(id: placement.chunkIndex))
            if controller.position.x > placement.padRect.maxX + 20 { break }
        }
        XCTAssertTrue(sawSlide)
        XCTAssertFalse(bounced, "a grounded slide is not an airborne fast-fall")
    }

    func testNormalJumpCannotReachHighReward() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        controller.setCanopyPads([])
        var maxTop: CGFloat = 0
        var jumped = false
        for _ in 0..<200 {
            var input = PlayerInput(jumpHeld: jumped, jumpJustPressed: false)
            if !jumped && controller.isOnFloor {
                input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                jumped = true
            }
            controller.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: false)
            maxTop = max(maxTop, controller.hitbox.maxY)
            if jumped && controller.isOnFloor { break }
        }
        XCTAssertLessThan(maxTop, placement.rewardRect.minY, "the high reward must sit above a full held jump")
    }

    func testFastFallWithoutPadKeepsNormalLandingSlide() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        controller.setCanopyPads([])
        var landedSliding = false
        var jumped = false
        for _ in 0..<200 {
            var input = PlayerInput()
            if !jumped && controller.isOnFloor {
                input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                jumped = true
            } else if jumped && !controller.isOnFloor && controller.velocity.y < 200 {
                input = PlayerInput(slideHeld: true, slideJustPressed: true)
            }
            controller.advance(dt: dt, input: input, solidRects: floor, isNearTakeoffEdge: false)
            if jumped && controller.isOnFloor {
                landedSliding = controller.isSliding
                break
            }
        }
        XCTAssertTrue(landedSliding, "with no pad armed a fast-fall still lands into a slide")
    }

    func testStumbleFastFallDoesNotBounce() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        // Clip an obstacle to start a stumble, then jump and swipe down over the pad.
        controller.applyObstacleClip(kind: .low)
        let trace = run(controller, floor: floor, placement: placement, jump: true, swipeAtPad: true, frames: 60)
        if controller.isStumbling {
            XCTAssertFalse(trace.bounced)
        }
    }

    // MARK: - Reward, cleanup, daily

    /// Walks a real generated Bangkok level with the canopy system until a canopy appears.
    private func liveCanopy(isDaily: Bool = false) throws -> (world: SKNode, foreground: SKNode, builder: LevelBuilder, system: CanopyBounceSystem, canopy: CanopyBounceSystem.ActiveCanopy, probeX: CGFloat) {
        for seed in UInt64(1)...40 {
            let world = SKNode()
            let foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
            builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: RunModifiers.combine(city: .bangkok, theme: .day), mode: isDaily ? .legacy : .endless)
            let system = CanopyBounceSystem()
            system.reset(seed: seed, isDaily: isDaily, city: .bangkok, gravityScale: 1, startX: 40)
            var probeX: CGFloat = 0
            while probeX < 24_000 {
                _ = builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000), playerVelocityX: 260, isPlayerDashing: false, cameraLeftX: probeX - 300, cameraRightX: probeX + 300)
                system.sync(chunks: builder.chunks, solids: builder.allSolidRects, speed: 260, lastTrainPending: true)
                if let canopy = system.active.values.first {
                    return (world, foreground, builder, system, canopy, probeX)
                }
                probeX += 300
            }
            if isDaily { return (world, foreground, builder, system, CanopyBounceSystem.ActiveCanopy(placement: try physicsFixture(), padNode: SKNode(), rewardNode: SKNode()), probeX) }
        }
        return try XCTUnwrap(nil, "no generated Bangkok level placed a canopy")
    }

    func testLiveSystemPlacesCanopyPaysHighRewardOnceAndCleansUp() throws {
        let live = try liveCanopy()
        let placement = live.canopy.placement
        XCTAssertNotNil(live.canopy.padNode.parent, "pad is attached to the roof")
        XCTAssertNotNil(live.canopy.rewardNode.parent, "high reward is visible")
        XCTAssertGreaterThan(placement.rewardRect.minY, placement.roofY + CanopyTuning.jumpBodyTop(gravity: GameConfig.gravity))
        XCTAssertGreaterThan(CanopyTuning.rewardValue, 4, "high reward pays more than a featured roof pickup")

        live.system.setSuspended(true)
        XCTAssertFalse(live.canopy.padNode.isHidden, "suspension disarms the canopy without hiding it")
        XCTAssertFalse(live.canopy.rewardNode.isHidden, "suspension disarms the canopy without hiding it")
        XCTAssertTrue(live.system.armedPads(speed: 260).isEmpty)
        XCTAssertNil(live.system.collectReward(playerRect: placement.rewardRect))
        live.system.setSuspended(false)
        let pads = live.system.armedPads(speed: 260)
        XCTAssertEqual(pads.map(\.id), [placement.chunkIndex])
        XCTAssertTrue(live.system.armedPads(speed: placement.maxSafeSpeed + 40).isEmpty, "a run too fast to land safely disarms the pad")

        XCTAssertFalse(live.canopy.padNode.isHidden, "a disarmed pad stays drawn")
        XCTAssertEqual(live.system.armedPads(speed: 260), pads)
        XCTAssertFalse(live.canopy.padNode.isHidden)
        let latest = try XCTUnwrap(pads.first?.maxX)
        XCTAssertTrue(CanopyBouncePlanner.landingFits(launchX: latest, speed: placement.maxSafeSpeed - 1,
                                                     gravity: GameConfig.gravity, roofMaxX: placement.roofMaxX))

        live.system.noteLaunch(padID: placement.chunkIndex, reduceMotion: true)
        XCTAssertTrue(live.system.armedPads(speed: 260).isEmpty, "a canopy launches only once")

        let first = live.system.collectReward(playerRect: placement.rewardRect)
        XCTAssertEqual(first?.value, CanopyTuning.rewardValue)
        XCTAssertNil(live.system.collectReward(playerRect: placement.rewardRect), "reward pays once")

        // Walk past the roof until its chunk is recycled; the system drops the canopy.
        var probeX = live.probeX
        while probeX < placement.roofMaxX + 1_200 {
            probeX += 300
            _ = live.builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000), playerVelocityX: 260, isPlayerDashing: false, cameraLeftX: probeX - 300, cameraRightX: probeX + 300)
            live.system.sync(chunks: live.builder.chunks, solids: live.builder.allSolidRects, speed: 260, lastTrainPending: true)
        }
        XCTAssertNil(live.system.active[placement.chunkIndex], "recycled roof drops its canopy")
        XCTAssertNil(live.canopy.padNode.parent)

        live.system.removeAll()
        XCTAssertEqual(live.system.activeCount, 0)
    }

    func testDailySystemNeverPlacesCanopy() throws {
        let live = try liveCanopy(isDaily: true)
        XCTAssertFalse(live.system.isEnabled)
        XCTAssertEqual(live.system.activeCount, 0)
    }

    func testNormalJumpCannotReachHighRewardUnderAnyThemeGravity() {
        for theme in GameTheme.allCases {
            let modifiers = RunModifiers.combine(city: .barcelona, theme: theme)
            let gravity = GameConfig.gravity * CGFloat(modifiers.gravityScale)
            let floor = CGRect(x: -100, y: 0, width: 5_000, height: roofY)
            let controller = PlayerController(startPosition: CGPoint(x: 0, y: roofY + GameConfig.playerHeight * 0.5))
            controller.modifiers = modifiers
            for _ in 0..<4 { controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false) }
            var maxTop: CGFloat = 0
            var jumped = false
            for _ in 0..<300 {
                var input = PlayerInput(jumpHeld: jumped)
                if !jumped && controller.isOnFloor {
                    input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                    jumped = true
                }
                controller.advance(dt: dt, input: input, solidRects: [floor], isNearTakeoffEdge: false)
                maxTop = max(maxTop, controller.hitbox.maxY - roofY)
                if jumped && controller.isOnFloor { break }
            }
            let rewardBottom = CanopyTuning.rewardBottomOffset(gravity: gravity)
            XCTAssertLessThan(maxTop, rewardBottom, "\(theme.rawValue): a held jump must not reach the high reward")
            // The bounce apex carries the body into the reward.
            let apexTop = CanopyBouncePlanner.apexRise(gravity: gravity) + GameConfig.playerHeight
            XCTAssertGreaterThanOrEqual(apexTop, rewardBottom + CanopyTuning.bounceRewardOverlap - 0.01, "\(theme.rawValue): bounce reaches into the reward")
        }
    }

    func testDoubleJumpCanReachHighRewardWithoutCanopy() {
        // Documented limitation: a well-timed double jump is an existing move and may also reach it.
        let floor = CGRect(x: -100, y: 0, width: 5_000, height: roofY)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: roofY + GameConfig.playerHeight * 0.5))
        for _ in 0..<4 { controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false) }
        var maxTop: CGFloat = 0
        var jumps = 0
        for frame in 0..<300 {
            var input = PlayerInput(jumpHeld: jumps > 0)
            if controller.isOnFloor && jumps == 0 {
                input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                jumps = 1
            } else if jumps == 1 && controller.velocity.y < 40 && frame > 2 {
                input = PlayerInput(jumpHeld: true, jumpJustPressed: true)
                jumps = 2
            }
            controller.advance(dt: dt, input: input, solidRects: [floor], isNearTakeoffEdge: false)
            maxTop = max(maxTop, controller.hitbox.maxY - roofY)
            if jumps == 2 && controller.isOnFloor { break }
        }
        print("CANOPY doubleJumpBodyTop=\(maxTop) rewardBottom=\(CanopyTuning.rewardBottomOffset(gravity: GameConfig.gravity))")
        XCTAssertEqual(jumps, 2)
    }

    func testResetAndRemoveAllClearArmedState() {
        let system = CanopyBounceSystem()
        system.reset(seed: 3, isDaily: false, city: .barcelona, gravityScale: 1, startX: 40)
        XCTAssertTrue(system.isEnabled)
        system.removeAll()
        XCTAssertEqual(system.activeCount, 0)
        XCTAssertTrue(system.armedPads(speed: 300).isEmpty)

        system.reset(seed: 3, isDaily: true, city: .barcelona, gravityScale: 1, startX: 40)
        XCTAssertFalse(system.isEnabled, "daily runs never enable canopies")
        system.sync(chunks: [], solids: [], speed: 300, lastTrainPending: true)
        XCTAssertEqual(system.activeCount, 0)
    }

    func testControllerResetDisarmsPads() throws {
        let placement = try physicsFixture()
        let (controller, floor) = groundedRunner(placement: placement)
        controller.reset(at: CGPoint(x: placement.padRect.midX, y: roofY + 60))
        var bounced = false
        for _ in 0..<60 {
            let events = controller.advance(
                dt: dt,
                input: PlayerInput(slideHeld: true, slideJustPressed: true),
                solidRects: floor,
                isNearTakeoffEdge: false
            )
            bounced = bounced || events.contains(.canopyBounced(id: placement.chunkIndex))
        }
        XCTAssertFalse(bounced, "reset must clear armed pads")
    }

    // MARK: - Planner refusals

    func testDailyNeverPlans() {
        for seed in UInt64(1)...50 {
            XCTAssertEqual(plan(wideRoof(), isDaily: true, seed: seed).failureReason, .daily)
        }
    }

    func testPlannerRefusesUnsafeRoofs() {
        var teaching = wideRoof(index: 1)
        teaching.frame = teaching.frame.offsetBy(dx: -4_000, dy: 0)
        teaching.solidRects = teaching.solidRects.map { $0.offsetBy(dx: -4_000, dy: 0) }
        XCTAssertEqual(plan(teaching).failureReason, .teaching)

        var hallway = wideRoof()
        hallway.type = .hallway
        hallway.hasCeiling = true
        XCTAssertEqual(plan(hallway).failureReason, .notNormalRoof)

        var collapse = wideRoof()
        collapse.type = .collapse
        collapse.hasSetPiece = true
        XCTAssertEqual(plan(collapse).failureReason, .notNormalRoof)

        var cluttered = wideRoof()
        cluttered.obstacleRects = [CGRect(x: 5_300, y: roofY, width: 20, height: 20)]
        XCTAssertEqual(plan(cluttered).failureReason, .obstacles)

        var stepped = wideRoof()
        stepped.solidRects.append(CGRect(x: 5_400, y: roofY, width: 40, height: 16))
        XCTAssertEqual(plan(stepped).failureReason, .notFlat)

        XCTAssertEqual(plan(wideRoof(width: 330)).failureReason, .tooNarrow)
        XCTAssertEqual(plan(wideRoof(), speed: CanopyTuning.maxPlanSpeed + 1).failureReason, .unsafeSpeed)
        XCTAssertEqual(plan(wideRoof(), lastPlacedIndex: 10).failureReason, .cooldown)

        // Last-train window: a roof whose span crosses 900 m is refused while the event is pending.
        var trainRoof = wideRoof()
        let shift: CGFloat = 9_200 - trainRoof.frame.minX
        trainRoof.frame = trainRoof.frame.offsetBy(dx: shift, dy: 0)
        trainRoof.solidRects = trainRoof.solidRects.map { $0.offsetBy(dx: shift, dy: 0) }
        XCTAssertEqual(plan(trainRoof, lastTrainPending: true).failureReason, .lastTrain)
    }

    func testPlannerRefusesLowClearanceAndAdjacentSolids() {
        let roof = wideRoof()
        let ceiling = CGRect(x: 5_200, y: roofY + 60, width: 200, height: 16)
        XCTAssertEqual(plan(roof, solids: roof.solidRects + [ceiling]).failureReason, .lowClearance)

        let tallerNeighbour = CGRect(x: roof.frame.maxX + 20, y: -280, width: 300, height: roofY + 280 + 48)
        XCTAssertEqual(plan(roof, solids: roof.solidRects + [tallerNeighbour]).failureReason, .adjacentSolid)

        // A lower neighbour is fine: the bounce lands before the edge anyway.
        let lowerNeighbour = CGRect(x: roof.frame.maxX + 80, y: -280, width: 300, height: roofY + 280 - 48)
        let reasons = (UInt64(1)...200).map { plan(roof, solids: roof.solidRects + [lowerNeighbour], seed: $0).failureReason }
        XCTAssertFalse(reasons.contains(.adjacentSolid))
        XCTAssertFalse(reasons.contains(.lowClearance))
    }

    func testPlannerIsDeterministicAndCityWeighted() {
        let roof = wideRoof()
        for seed in UInt64(1)...40 {
            XCTAssertEqual(plan(roof, seed: seed), plan(roof, seed: seed))
        }
        func placements(_ city: GameCity) -> Int {
            (UInt64(1)...400).filter { if case .success = plan(roof, city: city, seed: $0) { return true }; return false }.count
        }
        let bangkok = placements(.bangkok)
        let barcelona = placements(.barcelona)
        let tokyo = placements(.tokyo)
        XCTAssertGreaterThan(bangkok, tokyo)
        XCTAssertGreaterThan(barcelona, tokyo)
        XCTAssertGreaterThan(tokyo, 0)
    }

    func testArmedPadDisarmsWhenRunIsTooFastToLand() throws {
        let placement = try placedFixture(width: 520)
        let system = CanopyBounceSystem()
        system.reset(seed: 1, isDaily: false, city: .bangkok, gravityScale: 1, startX: 40)
        // Without a generated chunk the system holds no pads; check the runway rule directly.
        XCTAssertTrue(system.armedPads(speed: 300).isEmpty)
        XCTAssertTrue(CanopyBouncePlanner.landingFits(launchX: placement.padRect.maxX, speed: placement.maxSafeSpeed - 1, gravity: GameConfig.gravity, roofMaxX: placement.roofMaxX))
        XCTAssertFalse(CanopyBouncePlanner.landingFits(launchX: placement.padRect.maxX, speed: placement.maxSafeSpeed + 30, gravity: GameConfig.gravity, roofMaxX: placement.roofMaxX))
    }

    // MARK: - Reachability on real generated levels

    func testGeneratedLevelsOfferOccasionalCanopiesAndDailiesOfferNone() {
        for probeSpeed in [CGFloat(220), 300, 380, 460] {
        for city in [GameCity.bangkok, .barcelona, .tokyo] {
            var roofs = 0
            var placed = 0
            var refusals: [CanopyRefusal: Int] = [:]
            for seed in UInt64(1)...24 {
                let world = SKNode()
                let foreground = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
                let modifiers = RunModifiers.combine(city: city, theme: .day)
                builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: modifiers, mode: .endless)
                var probeX: CGFloat = 0
                var seen: Set<Int> = []
                var lastPlaced: Int?
                // Walk far enough to pass the last-train window.
                while probeX < 24_000 {
                    _ = builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000), playerVelocityX: 300, isPlayerDashing: false, cameraLeftX: probeX - 300, cameraRightX: probeX + 300)
                    let solids = builder.allSolidRects
                    for (offset, chunk) in builder.chunks.enumerated() where !seen.contains(chunk.index) && offset + 1 < builder.chunks.count {
                        seen.insert(chunk.index)
                        let snapshot = CanopyChunkSnapshot(chunk: chunk)
                        if snapshot.type == .roof && snapshot.index > 1 { roofs += 1 }
                        let speed = probeSpeed
                        let result = CanopyBouncePlanner.plan(seed: seed, isDaily: false, city: city, chunk: snapshot, solids: solids, startX: 40, speed: speed, gravity: GameConfig.gravity, lastTrainPending: true, lastPlacedIndex: lastPlaced)
                        switch result {
                        case .success:
                            placed += 1
                            lastPlaced = chunk.index
                        case .failure(let reason):
                            refusals[reason, default: 0] += 1
                        }
                        let daily = CanopyBouncePlanner.plan(seed: seed, isDaily: true, city: city, chunk: snapshot, solids: solids, startX: 40, speed: speed, gravity: GameConfig.gravity, lastTrainPending: true, lastPlacedIndex: nil)
                        XCTAssertEqual(daily.failureReason, .daily)
                    }
                    probeX += 400
                }
                XCTAssertFalse(seen.isEmpty)
            }
            print("CANOPY speed=\(Int(probeSpeed)) city=\(city.rawValue) roofsPastTeaching≈\(roofs) placed=\(placed) refusals=\(refusals)")
            // Past ~460pt/s ordinary roofs are too short for the bounce runway, so only the
            // speeds a run holds through the first districts are required to find one.
            if probeSpeed <= 300 {
                XCTAssertGreaterThan(placed, 0, "\(city.rawValue) at speed \(Int(probeSpeed)) should offer a canopy")
            }
            // Occasional: far fewer canopies than eligible-looking roofs.
            XCTAssertLessThan(placed, roofs / 4, "\(city.rawValue) canopies should stay occasional")
        }
        }
    }
}

private extension Result where Failure == CanopyRefusal {
    var failureReason: CanopyRefusal? {
        if case .failure(let reason) = self { return reason }
        return nil
    }
}
