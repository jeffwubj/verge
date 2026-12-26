import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

// MARK: - Logic

final class RooftopPigeonPlannerTests: XCTestCase {
    private func roof(
        index: Int = 6,
        type: SequenceType = .roof,
        minX: CGFloat = 3_000,
        width: CGFloat = 520,
        roofY: CGFloat = 180,
        plain: Bool = true,
        obstacles: [CGRect] = [],
        setPiece: Bool = false
    ) -> PigeonChunkSnapshot {
        PigeonChunkSnapshot(index: index, type: type, roofY: roofY, minX: minX, maxX: minX + width,
                            isPlainSlab: plain, obstacleRects: obstacles, hasSetPiece: setPiece)
    }

    private func next(after roof: PigeonChunkSnapshot, roofY: CGFloat = 170) -> PigeonChunkSnapshot {
        PigeonChunkSnapshot(index: roof.index + 1, type: .roof, roofY: roofY, minX: roof.maxX + 80,
                            maxX: roof.maxX + 480, isPlainSlab: true, obstacleRects: [], hasSetPiece: false)
    }

    func testSafeOpenRoofAcceptsPlainEmptyWideRoof() {
        let r = roof()
        XCTAssertTrue(RooftopPigeonPlanner.isSafeOpenRoof(r, neighbours: [r, next(after: r)]))
    }

    func testUnsafeRoofsAreRejected() {
        let cases: [(String, PigeonChunkSnapshot)] = [
            ("obstacles", roof(obstacles: [CGRect(x: 3_200, y: 180, width: 20, height: 20)])),
            ("narrow", roof(width: 240)),
            ("hallway", roof(type: .hallway)),
            ("crane deck", roof(plain: false)),
            ("set piece", roof(setPiece: true)),
            ("boss", roof(type: .boss, width: 900)),
            ("early chunk", roof(index: 2))
        ]
        for (label, r) in cases {
            XCTAssertFalse(RooftopPigeonPlanner.isSafeOpenRoof(r, neighbours: [r, next(after: r)]), label)
        }
    }

    func testTallerNextBuildingAndNearbyBossRejectRoof() {
        let r = roof()
        XCTAssertFalse(RooftopPigeonPlanner.isSafeOpenRoof(r, neighbours: [r, next(after: r, roofY: r.roofY + 32)]))
        let boss = PigeonChunkSnapshot(index: r.index + 2, type: .boss, roofY: 170, minX: r.maxX + 300,
                                       maxX: r.maxX + 1_200, isPlainSlab: true, obstacleRects: [], hasSetPiece: true)
        XCTAssertFalse(RooftopPigeonPlanner.isSafeOpenRoof(r, neighbours: [r, next(after: r), boss]))
    }

    func testTeachingAndLastTrainStretchesAreExcluded() {
        XCTAssertTrue(RooftopPigeonPlanner.isExcludedStretch(roof(minX: 900)))
        let trainX = CGFloat(LastTrainEvent.lowerBound) * 10
        XCTAssertTrue(RooftopPigeonPlanner.isExcludedStretch(roof(minX: trainX - 100)))
        XCTAssertTrue(RooftopPigeonPlanner.isExcludedStretch(roof(minX: CGFloat(LastTrainEvent.upperBound) * 10)))
        XCTAssertFalse(RooftopPigeonPlanner.isExcludedStretch(roof(minX: 4_000)))
        XCTAssertFalse(RooftopPigeonPlanner.isExcludedStretch(roof(minX: 20_000)))
    }

    func testOfferRollIsDeterministicAndOrderIndependent() {
        let forward = (0..<40).map { RooftopPigeonPlanner.offerRoll(seed: 99, chunkIndex: $0) }
        let backward = (0..<40).reversed().map { RooftopPigeonPlanner.offerRoll(seed: 99, chunkIndex: $0) }.reversed()
        XCTAssertEqual(forward, Array(backward))
        XCTAssertNotEqual(forward, (0..<40).map { RooftopPigeonPlanner.offerRoll(seed: 100, chunkIndex: $0) })
        XCTAssertTrue(forward.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    func testArcStaysOnItsRoofAndRewardsSitOverIt() {
        for speed in stride(from: CGFloat(150), through: 430, by: 20) {
            for seed in UInt64(1)...30 {
                let r = roof(minX: 6_000, width: 760)
                guard let arc = RooftopPigeonPlanner.fitArc(seed: seed, roof: r, speed: speed) else { continue }
                XCTAssertGreaterThanOrEqual(arc.lipX, r.minX)
                XCTAssertLessThanOrEqual(arc.safeLandingEndX + RooftopPigeonTuning.landingMargin, r.maxX, "speed \(speed)")
                for pickup in arc.pickups {
                    let p = arc.pickupPoint(pickup)
                    XCTAssertGreaterThan(p.x, r.minX)
                    XCTAssertLessThan(p.x, r.maxX)
                    // Far above a standing runner's head.
                    XCTAssertGreaterThan(p.y - RooftopPigeonTuning.pickupHitRadius, r.roofY + GameConfig.playerHeight + 8)
                }
                XCTAssertLessThanOrEqual(arc.pickups.reduce(0) { $0 + $1.value }, RooftopPigeonTuning.maximumFlockPayout)
            }
        }
    }

    func testFastRunsOnlyOfferSingleJumpArcs() {
        let r = roof(minX: 6_000, width: 760)
        for seed in UInt64(1)...60 {
            if let arc = RooftopPigeonPlanner.fitArc(seed: seed, roof: r, speed: RooftopPigeonTuning.doubleJumpMaximumSpeed + 20) {
                XCTAssertFalse(arc.wantsDoubleJump)
            }
        }
        let offered = (UInt64(1)...60).compactMap { RooftopPigeonPlanner.fitArc(seed: $0, roof: r, speed: 260) }
        XCTAssertTrue(offered.contains { $0.wantsDoubleJump })
        XCTAssertTrue(offered.contains { !$0.wantsDoubleJump })
    }

    func testArcRefusedWhenTooFastOrRoofTooShort() {
        let r = roof(minX: 6_000, width: 760)
        XCTAssertNil(RooftopPigeonPlanner.fitArc(seed: 3, roof: r, speed: RooftopPigeonTuning.maximumOfferSpeed + 1))
        XCTAssertNil(RooftopPigeonPlanner.fitArc(seed: 3, roof: r, speed: 100))
        let short = roof(minX: 6_000, width: 300)
        XCTAssertNil(RooftopPigeonPlanner.fitArc(seed: 3, roof: short, speed: 420))
    }

    func testEarlyRoofsNeverAskForDoubleJump() {
        for seed in UInt64(1)...50 {
            XCTAssertFalse(RooftopPigeonPlanner.wantsDoubleJump(seed: seed, roof: roof(minX: 2_000)))
        }
    }
}

// MARK: - Reachability with the real controller

@MainActor
final class RooftopPigeonReachabilityTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private struct Envelope {
        let city: GameCity
        let theme: GameTheme
        let speedScale: Double
        let gravityScale: Double
        let fallSpeedScale: Double
        let wind: CGFloat
    }

    /// Lowest and highest jump of every city and theme.
    private func envelopes() -> [Envelope] {
        var result: [Envelope] = []
        for city in GameCity.allCases {
            for theme in GameTheme.allCases {
                let m = RunModifiers.combine(city: city, theme: theme)
                let wind: CGFloat = m.hasWindCycles ? CGFloat(m.windSpeedAmplitude) : 0
                result.append(Envelope(city: city, theme: theme, speedScale: m.speedScale,
                                       gravityScale: RunModifiers.gravityScaleRange.upperBound,
                                       fallSpeedScale: RunModifiers.fallSpeedScaleRange.upperBound, wind: -wind))
                result.append(Envelope(city: city, theme: theme, speedScale: m.speedScale,
                                       gravityScale: RunModifiers.gravityScaleRange.lowerBound,
                                       fallSpeedScale: RunModifiers.fallSpeedScaleRange.lowerBound, wind: wind))
            }
        }
        return result
    }

    private struct Sample {
        let dx: CGFloat
        let centreHeight: CGFloat
        let rect: CGRect
    }

    /// Runs the controller up to `speed`, jumps at the lip and optionally double-jumps at the apex.
    private var effectiveSpeed: CGFloat = 0

    private func flight(speed: CGFloat, env: Envelope, doubleJump: Bool, hold: Bool) -> [Sample] {
        let floor = CGRect(x: -100, y: -100, width: 20_000_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: GameConfig.playerHeight * 0.5))
        controller.modifiers = RunModifiers(city: env.city, theme: env.theme, speedScale: env.speedScale,
                                            gravityScale: env.gravityScale, fallSpeedScale: env.fallSpeedScale)
        controller.windSpeedBias = env.wind
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        // Night and fast cities cannot run as slowly as the base speed; their slowest pace is used.
        var guardFrames = 0
        var previous = controller.velocity.x
        while controller.velocity.x < speed && guardFrames < 60_000 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            guardFrames += 1
            if guardFrames > 600 && controller.velocity.x <= previous + 0.0001 { break }
            previous = controller.velocity.x
        }
        effectiveSpeed = controller.velocity.x
        let lipX = controller.position.x
        var samples: [Sample] = []
        var secondDone = !doubleJump
        for frame in 0..<300 {
            let first = frame == 0
            let second = !secondDone && frame > 4 && controller.velocity.y <= 40
            if second { secondDone = true }
            let held = hold ? true : (first || second)
            controller.advance(dt: dt, input: PlayerInput(jumpHeld: held, jumpJustPressed: first || second),
                               solidRects: [floor], isNearTakeoffEdge: false)
            samples.append(Sample(dx: controller.position.x - lipX, centreHeight: controller.position.y, rect: controller.hitbox.offsetBy(dx: -lipX, dy: 0)))
            if frame > 5 && controller.isOnFloor { break }
        }
        return samples
    }

    private func collects(_ samples: [Sample], _ pickup: PigeonArcPickup) -> Bool {
        let r = RooftopPigeonTuning.pickupHitRadius
        let reward = CGRect(x: pickup.dx - r, y: pickup.height - r, width: r * 2, height: r * 2)
        return samples.contains { $0.rect.intersects(reward) }
    }

    /// Finds seeds that produce a single-jump arc and a double-jump arc on the same roof.
    private func arcs(speed: CGFloat, roof: PigeonChunkSnapshot) -> (single: PigeonArc?, double: PigeonArc?) {
        var single: PigeonArc?
        var double: PigeonArc?
        for seed in UInt64(1)...200 where single == nil || double == nil {
            guard let arc = RooftopPigeonPlanner.fitArc(seed: seed, roof: roof, speed: speed) else { continue }
            if arc.wantsDoubleJump { double = double ?? arc } else { single = single ?? arc }
        }
        return (single, double)
    }

    func testHeldJumpAndDoubleJumpCollectEveryRewardAcrossEnvelope() {
        let roof = PigeonChunkSnapshot(index: 8, type: .roof, roofY: 0, minX: 6_000, maxX: 6_760,
                                       isPlainSlab: true, obstacleRects: [], hasSetPiece: false)
        var checked = 0
        for speed in [CGFloat(160), 220, 280, 340, 400, 430] {
            let pair = arcs(speed: speed, roof: roof)
            for env in envelopes() {
                if pair.single != nil {
                    let samples = flight(speed: speed, env: env, doubleJump: false, hold: true)
                    // The arc is fitted to the speed the runner actually has.
                    guard let single = arcs(speed: effectiveSpeed, roof: roof).single else { continue }
                    for pickup in single.pickups {
                        XCTAssertTrue(collects(samples, pickup),
                                      "single \(env.city) \(env.theme) v=\(speed) g=\(env.gravityScale) missed \(pickup)")
                    }
                    checked += 1
                }
                if pair.double != nil {
                    let samples = flight(speed: speed, env: env, doubleJump: true, hold: true)
                    guard let double = arcs(speed: effectiveSpeed, roof: roof).double else { continue }
                    for pickup in double.pickups {
                        XCTAssertTrue(collects(samples, pickup),
                                      "double \(env.city) \(env.theme) v=\(speed) g=\(env.gravityScale) missed \(pickup)")
                    }
                    // The first reward of a double arc is also reachable with one held jump; the
                    // second is not, so it really asks for the double jump.
                    let oneJump = flight(speed: speed, env: env, doubleJump: false, hold: true)
                    XCTAssertTrue(collects(oneJump, double.pickups[0]), "first reward needs only one jump, v=\(speed)")
                    XCTAssertFalse(collects(oneJump, double.pickups[1]), "second reward must need the double jump, v=\(speed)")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 500)
    }

    func testLongestJumpLandsInsideTheSafeRoof() {
        let roof = PigeonChunkSnapshot(index: 8, type: .roof, roofY: 0, minX: 6_000, maxX: 6_760,
                                       isPlainSlab: true, obstacleRects: [], hasSetPiece: false)
        for speed in [CGFloat(160), 220, 280, 340, 400, 430] {
            let pair = arcs(speed: speed, roof: roof)
            for arc in [pair.single, pair.double].compactMap({ $0 }) {
                for env in envelopes() {
                    let samples = flight(speed: speed, env: env, doubleJump: arc.wantsDoubleJump, hold: true)
                    let landing = samples.last!.dx + arc.lipX
                    XCTAssertLessThanOrEqual(landing, arc.safeLandingEndX + 1,
                                             "landing past safe end v=\(speed) \(env.city) \(env.theme)")
                    XCTAssertLessThan(landing, roof.maxX)
                }
            }
        }
    }

    func testRunningAndTapJumpsDoNotCollectRewards() {
        let roof = PigeonChunkSnapshot(index: 8, type: .roof, roofY: 0, minX: 6_000, maxX: 6_760,
                                       isPlainSlab: true, obstacleRects: [], hasSetPiece: false)
        let env = Envelope(city: .beijing, theme: .day, speedScale: 1, gravityScale: 1, fallSpeedScale: 1, wind: 0)
        for speed in [CGFloat(160), 260, 360] {
            let pair = arcs(speed: speed, roof: roof)
            for arc in [pair.single, pair.double].compactMap({ $0 }) {
                let tapped = flight(speed: speed, env: env, doubleJump: false, hold: false)
                for pickup in arc.pickups {
                    XCTAssertFalse(collects(tapped, pickup), "tap jump should not reach \(pickup) at v=\(speed)")
                }
                // A runner who never leaves the roof: body spans 0...18 above it.
                let r = RooftopPigeonTuning.pickupHitRadius
                for pickup in arc.pickups {
                    XCTAssertGreaterThan(pickup.height - r, GameConfig.playerHeight)
                }
            }
        }
    }
}

// MARK: - Runtime system

@MainActor
final class RooftopPigeonGuideRuntimeTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private func roofChunk(index: Int, minX: CGFloat, width: CGFloat = 700, roofY: CGFloat = 180) -> PigeonChunkSnapshot {
        PigeonChunkSnapshot(index: index, type: .roof, roofY: roofY, minX: minX, maxX: minX + width,
                            isPlainSlab: true, obstacleRects: [], hasSetPiece: false)
    }

    /// A short strip of safe roofs far past teaching, with the last-train stretch avoided.
    private func strip() -> [PigeonChunkSnapshot] {
        var chunks: [PigeonChunkSnapshot] = []
        var x: CGFloat = 3_000
        for i in 6..<40 {
            chunks.append(roofChunk(index: i, minX: x))
            x += 780
        }
        return chunks
    }

    private func frame(chunks: [PigeonChunkSnapshot], x: CGFloat, speed: CGFloat = 240, onFloor: Bool = true,
                       rect: CGRect? = nil, meters: Int? = nil, busy: Bool = false) -> RooftopPigeonFrame {
        RooftopPigeonFrame(
            dt: dt,
            playerRect: rect ?? CGRect(x: x - 8, y: 180, width: 16, height: 18),
            playerX: x,
            playerSpeed: speed,
            isPlayerOnFloor: onFloor,
            distanceMeters: meters ?? Int(x / 10),
            chunks: chunks,
            attentionBusy: busy,
            cameraLeftX: x - 200
        )
    }

    /// Walks the runner forward until a flock appears; returns its chunk index.
    @discardableResult
    private func advanceUntilFlock(_ guide: RooftopPigeonGuide, chunks: [PigeonChunkSnapshot], from startX: CGFloat) -> CGFloat? {
        var x = startX
        for _ in 0..<4_000 {
            guide.update(frame(chunks: chunks, x: x))
            if guide.hasActiveFlock { return x }
            x += 4
            if x > chunks.last!.maxX - 400 { return nil }
        }
        return nil
    }

    func testDailyRunsNeverOfferFlocks() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        guide.reset(seed: 7, endless: false, worldLayer: world)
        XCTAssertNil(advanceUntilFlock(guide, chunks: strip(), from: 2_600))
        XCTAssertEqual(guide.offeredFlockCount, 0)
        XCTAssertEqual(world.children.count, 0)
    }

    func testEndlessRunOffersFlockOnSafeRoofAndResetClearsIt() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        var offered = false
        for seed in UInt64(1)...20 where !offered {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            offered = advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil
        }
        XCTAssertTrue(offered)
        XCTAssertNotNil(world.childNode(withName: RooftopPigeonGuide.rootNodeName))
        let index = try! XCTUnwrap(guide.activeChunkIndex)
        let roof = chunks.first { $0.index == index }!
        XCTAssertTrue(RooftopPigeonPlanner.isSafeOpenRoof(roof, neighbours: chunks))
        XCTAssertFalse(RooftopPigeonPlanner.isExcludedStretch(roof))

        guide.reset(seed: 1, endless: true, worldLayer: world)
        XCTAssertFalse(guide.hasActiveFlock)
        XCTAssertNil(world.childNode(withName: RooftopPigeonGuide.rootNodeName))
        XCTAssertEqual(guide.awardedTotal, 0)
    }

    func testNoFlockDuringTeachingOrWhileAttentionIsBusy() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        guide.reset(seed: 3, endless: true, worldLayer: world)
        for step in 0..<200 {
            guide.update(frame(chunks: chunks, x: 2_600 + CGFloat(step), meters: 100))
        }
        XCTAssertEqual(guide.offeredFlockCount, 0)

        for seed in UInt64(1)...20 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            var x: CGFloat = 2_600
            for _ in 0..<3_000 {
                guide.update(frame(chunks: chunks, x: x, busy: true))
                x += 4
            }
            XCTAssertEqual(guide.offeredFlockCount, 0, "seed \(seed)")
        }
    }

    func testCooldownSeparatesFlocks() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        var roofStarts: [CGFloat] = []
        for seed in UInt64(1)...12 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            var x: CGFloat = 2_600
            var lastIndex: Int?
            while x < chunks.last!.maxX - 400 {
                guide.update(frame(chunks: chunks, x: x))
                if let index = guide.activeChunkIndex, index != lastIndex {
                    roofStarts.append(chunks.first { $0.index == index }!.minX)
                    lastIndex = index
                }
                if guide.activeChunkIndex == nil { lastIndex = nil }
                x += 4
            }
        }
        XCTAssertGreaterThan(roofStarts.count, 1)
        // Consecutive offers on the same run are at least the cooldown apart.
        for seed in UInt64(1)...12 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            var x: CGFloat = 2_600
            var lastIndex: Int?
            var starts: [CGFloat] = []
            while x < chunks.last!.maxX - 400 {
                guide.update(frame(chunks: chunks, x: x))
                if let index = guide.activeChunkIndex, index != lastIndex {
                    starts.append(chunks.first { $0.index == index }!.minX)
                    lastIndex = index
                }
                if guide.activeChunkIndex == nil { lastIndex = nil }
                x += 4
            }
            for i in 1..<starts.count {
                let previousRoofMaxX = starts[i - 1] + 700
                XCTAssertGreaterThanOrEqual(starts[i] - previousRoofMaxX, RooftopPigeonTuning.cooldownDistance, "seed \(seed)")
            }
        }
    }

    func testChasingArcPaysOncePerPickupAndSkippingCostsNothing() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        var seedUsed: UInt64 = 0
        for seed in UInt64(1)...30 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            if advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil { seedUsed = seed; break }
        }
        XCTAssertNotEqual(seedUsed, 0)

        // Approach until the arc is fitted and the flock flies.
        var x = guide.activeArc == nil ? chunks.first { $0.index == guide.activeChunkIndex }!.minX - 250 : 0
        var flushed = false
        for _ in 0..<400 {
            let events = guide.update(frame(chunks: chunks, x: x))
            if events.contains(.flockFlushed) { flushed = true; break }
            x += 4
        }
        XCTAssertTrue(flushed)
        let arc = try! XCTUnwrap(guide.activeArc)
        XCTAssertFalse(guide.activeRewardRects.isEmpty)

        // Rewards are not collected by a grounded runner, even if the rect overlaps.
        let first = arc.pickupPoint(arc.pickups[0])
        let overlap = CGRect(x: first.x - 8, y: first.y - 9, width: 16, height: 18)
        var events = guide.update(frame(chunks: chunks, x: first.x, onFloor: true, rect: overlap))
        XCTAssertFalse(events.contains { if case .pickupCollected = $0 { return true }; return false })

        // Airborne overlap pays once, and a second overlap pays nothing.
        events = guide.update(frame(chunks: chunks, x: first.x, onFloor: false, rect: overlap))
        let paid = events.compactMap { event -> Int? in
            if case .pickupCollected(let value, _) = event { return value }
            return nil
        }
        XCTAssertEqual(paid, [arc.pickups[0].value])
        events = guide.update(frame(chunks: chunks, x: first.x, onFloor: false, rect: overlap))
        XCTAssertFalse(events.contains { if case .pickupCollected = $0 { return true }; return false })
        XCTAssertEqual(guide.collectedPickupCount, 1)
        XCTAssertLessThanOrEqual(guide.awardedTotal, RooftopPigeonTuning.maximumFlockPayout)

        // Skipping: a fresh flock the runner ignores simply leaves, with no payout.
        guide.reset(seed: seedUsed, endless: true, worldLayer: world)
        XCTAssertNotNil(advanceUntilFlock(guide, chunks: chunks, from: 2_600))
        var skipX = chunks.first { $0.index == guide.activeChunkIndex }!.minX - 250
        var skipEvents: [RooftopPigeonEvent] = []
        for _ in 0..<600 {
            skipEvents += guide.update(frame(chunks: chunks, x: skipX))
            skipX += 4
            if !guide.hasActiveFlock && skipX > chunks.first!.minX { break }
        }
        XCTAssertFalse(skipEvents.contains { if case .pickupCollected = $0 { return true }; return false })
        XCTAssertEqual(guide.awardedTotal, 0)
    }

    func testBossThresholdProtectsRoofsBeforeTheBossIsGenerated() throws {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        var sample = frame(chunks: chunks, x: 2_600)
        guide.reset(seed: 7, endless: true, worldLayer: world)
        guide.update(sample)
        let roof = try XCTUnwrap(chunks.first { $0.index == guide.activeChunkIndex })
        sample.nextBossWorldX = roof.maxX + RooftopPigeonTuning.bossClearance - 1
        guide.reset(seed: 7, endless: true, worldLayer: world)
        guide.update(sample)
        XCTAssertFalse(guide.hasActiveFlock)
    }

    func testCanopyReservationLeavesOtherRoofsAvailable() throws {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        let sample = frame(chunks: chunks, x: 2_600)
        guide.reset(seed: 7, endless: true, worldLayer: world)
        guide.update(sample)
        let reserved = try XCTUnwrap(guide.activeChunkIndex)
        guide.reset(seed: 7, endless: true, worldLayer: world)
        guide.update(sample, reservedRoofs: [reserved])
        let alternative = try XCTUnwrap(guide.activeChunkIndex)
        XCTAssertNotEqual(alternative, reserved)
        guide.update(sample, reservedRoofs: Set(chunks.map(\.index)))
        // Reserving every roof stops new offers, but the perched flock stays drawn until its roof scrolls off.
        XCTAssertEqual(guide.activeChunkIndex, alternative)
        XCTAssertNotNil(world.childNode(withName: RooftopPigeonGuide.rootNodeName))
    }

    func testFlockThatOutrunsItsArcLeavesOnce() throws {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        guide.reset(seed: 7, endless: true, worldLayer: world)
        guide.update(frame(chunks: chunks, x: 2_600))
        let roof = try XCTUnwrap(chunks.first { $0.index == guide.activeChunkIndex })
        for _ in 0..<60 {
            guide.update(frame(chunks: chunks, x: roof.minX - 200, speed: 500))
        }
        XCTAssertFalse(guide.hasActiveFlock)
        XCTAssertEqual(guide.awardedTotal, 0)
    }

    func testDismissRemovesFlockNodes() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        for seed in UInt64(1)...30 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            if advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil { break }
        }
        XCTAssertTrue(guide.hasActiveFlock)
        guide.dismiss()
        XCTAssertFalse(guide.hasActiveFlock)
        XCTAssertNil(world.childNode(withName: RooftopPigeonGuide.rootNodeName))
        XCTAssertTrue(guide.activeRewardRects.isEmpty)
    }

    func testRecycledRoofTakesItsFlockWithIt() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        for seed in UInt64(1)...30 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            if advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil { break }
        }
        let index = try! XCTUnwrap(guide.activeChunkIndex)
        let remaining = chunks.filter { $0.index != index }
        guide.update(frame(chunks: remaining, x: 2_600))
        XCTAssertNotEqual(guide.activeChunkIndex, index)
        // The recycled roof's flock node is gone even if a later roof offered a new one.
        let flockRoots = world.children.filter { $0.name == RooftopPigeonGuide.rootNodeName }
        XCTAssertEqual(flockRoots.count, guide.hasActiveFlock ? 1 : 0)
    }

    func testFlockVisualsUseShapeCuesAndOriginalDoveArt() {
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        for seed in UInt64(1)...30 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            if advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil { break }
        }
        let root = try! XCTUnwrap(guide.flockRootNode)
        XCTAssertEqual(root.children.filter { $0.name == "pigeonGuide.bird" }.count, 5)
        XCTAssertNotNil(root.childNode(withName: "pigeonGuide.marker"))
        let bird = try! XCTUnwrap(root.childNode(withName: "pigeonGuide.bird") as? SKSpriteNode)
        XCTAssertNotNil(bird.texture)

        // Fit the arc and check the floating arrow cues stay removed while reward rings remain.
        var x = chunks.first { $0.index == guide.activeChunkIndex }!.minX - 250
        for _ in 0..<50 { guide.update(frame(chunks: chunks, x: x)); x += 4 }
        XCTAssertNil(root.childNode(withName: "pigeonGuide.trail"))
        XCTAssertNil(root.childNode(withName: "pigeonGuide.lip"))
        XCTAssertEqual(root.children.filter { $0.name == "pigeonGuide.reward" }.count, guide.activeArc?.pickups.count)
    }

    func testReduceMotionHoldsBirdPoseAndStopsMarkerBob() {
        MotionEffectsPolicy.reduceMotionOverride = true
        defer { MotionEffectsPolicy.resetForTesting() }
        let world = SKNode()
        let guide = RooftopPigeonGuide()
        let chunks = strip()
        for seed in UInt64(1)...30 {
            guide.reset(seed: seed, endless: true, worldLayer: world)
            if advanceUntilFlock(guide, chunks: chunks, from: 2_600) != nil { break }
        }
        let root = try! XCTUnwrap(guide.flockRootNode)
        let marker = try! XCTUnwrap(root.childNode(withName: "pigeonGuide.marker"))
        XCTAssertFalse(marker.hasActions())
        var x = chunks.first { $0.index == guide.activeChunkIndex }!.minX - 250
        for _ in 0..<200 {
            guide.update(frame(chunks: chunks, x: x))
            x += 4
            if guide.isFlockFlying { break }
        }
        XCTAssertTrue(guide.isFlockFlying)
        let bird = try! XCTUnwrap(root.childNode(withName: "pigeonGuide.bird"))
        XCTAssertNil(bird.action(forKey: "pigeonGuide.fly"))
    }
}

// MARK: - Level integration

@MainActor
final class RooftopPigeonLevelIntegrationTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private struct Offer {
        let chunkIndex: Int
        let roofMinX: CGFloat
        let arc: PigeonArc?
    }

    /// Drives a real seeded level and the guide together, with a runner advancing at a steady pace.
    private func runGuide(seed: UInt64, endless: Bool = true, city: GameCity = .beijing, theme: GameTheme = .day) -> (offers: [Offer], snapshots: [Int: PigeonChunkSnapshot]) {
        let world = SKNode()
        let foreground = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme.palette)
        builder.reset(theme: theme.palette, seed: seed, modifiers: RunModifiers.combine(city: city, theme: theme), mode: endless ? .endless : .legacy)
        let guide = RooftopPigeonGuide()
        guide.reset(seed: seed, endless: endless, worldLayer: world)

        var x: CGFloat = 40
        var speed: CGFloat = 200
        var offers: [Offer] = []
        var seen: Set<Int> = []
        var snapshots: [Int: PigeonChunkSnapshot] = [:]
        for _ in 0..<12_000 {
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: x, y: 100), playerVelocityX: speed,
                               isPlayerDashing: false, cameraLeftX: x - 240, cameraRightX: x + 300)
            let chunks = builder.chunks.map { PigeonChunkSnapshot(chunk: $0) }
            for c in chunks { snapshots[c.index] = c }
            let events = guide.update(RooftopPigeonFrame(
                dt: dt, playerRect: CGRect(x: x - 8, y: 100, width: 16, height: 18), playerX: x,
                playerSpeed: speed, isPlayerOnFloor: true, distanceMeters: Int(x / 10),
                chunks: chunks, nextBossWorldX: builder.nextBossWorldX,
                attentionBusy: false, cameraLeftX: x - 240))
            if events.contains(.flockAppeared), let index = guide.activeChunkIndex, !seen.contains(index) {
                seen.insert(index)
                offers.append(Offer(chunkIndex: index, roofMinX: chunks.first { $0.index == index }!.minX, arc: nil))
            }
            // Record the fitted arc once it exists.
            if let arc = guide.activeArc, let i = offers.firstIndex(where: { $0.chunkIndex == arc.chunkIndex && $0.arc == nil }) {
                offers[i] = Offer(chunkIndex: arc.chunkIndex, roofMinX: offers[i].roofMinX, arc: arc)
            }
            x += speed * CGFloat(dt)
            speed = min(speed + 0.02, 420)
            if x > 30_000 { break }
        }
        return (offers, snapshots)
    }

    func testGuideNeverChangesLevelGeneration() {
        // The same seed builds the same chunks whether or not the guide runs beside it.
        let world = SKNode()
        let foreground = SKNode()
        let plain = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        plain.reset(theme: GameTheme.day.palette, seed: 42, modifiers: RunModifiers.combine(city: .beijing, theme: .day), mode: .endless)
        var x: CGFloat = 40
        var speed: CGFloat = 200
        for _ in 0..<3_000 {
            _ = plain.update(dt: dt, playerPosition: CGPoint(x: x, y: 100), playerVelocityX: speed,
                             isPlayerDashing: false, cameraLeftX: x - 240, cameraRightX: x + 300)
            x += speed * CGFloat(dt)
            speed = min(speed + 0.02, 420)
        }
        let plainFrames = plain.chunks.map { "\($0.index):\($0.type):\($0.frame):\($0.obstacles.count):\($0.doves.count)" }

        let guided = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        guided.reset(theme: GameTheme.day.palette, seed: 42, modifiers: RunModifiers.combine(city: .beijing, theme: .day), mode: .endless)
        let guide = RooftopPigeonGuide()
        guide.reset(seed: 42, endless: true, worldLayer: world)
        x = 40
        speed = 200
        for _ in 0..<3_000 {
            _ = guided.update(dt: dt, playerPosition: CGPoint(x: x, y: 100), playerVelocityX: speed,
                              isPlayerDashing: false, cameraLeftX: x - 240, cameraRightX: x + 300)
            _ = guide.update(RooftopPigeonFrame(
                dt: dt, playerRect: CGRect(x: x - 8, y: 100, width: 16, height: 18), playerX: x,
                playerSpeed: speed, isPlayerOnFloor: true, distanceMeters: Int(x / 10),
                chunks: guided.chunks.map { PigeonChunkSnapshot(chunk: $0) }, attentionBusy: false, cameraLeftX: x - 240))
            x += speed * CGFloat(dt)
            speed = min(speed + 0.02, 420)
        }
        let guidedFrames = guided.chunks.map { "\($0.index):\($0.type):\($0.frame):\($0.obstacles.count):\($0.doves.count)" }
        XCTAssertEqual(plainFrames, guidedFrames)
    }

    func testOffersOnRealLevelsAreSafeReproducibleAndSpaced() {
        var totalOffers = 0
        for seed in UInt64(1)...8 {
            let first = runGuide(seed: seed)
            let second = runGuide(seed: seed)
            XCTAssertEqual(first.offers.map(\.chunkIndex), second.offers.map(\.chunkIndex), "seed \(seed) not reproducible")
            totalOffers += first.offers.count

            var previousMaxX: CGFloat = -.greatestFiniteMagnitude
            for offer in first.offers {
                let roof = try! XCTUnwrap(first.snapshots[offer.chunkIndex])
                let neighbours = Array(first.snapshots.values)
                XCTAssertTrue(RooftopPigeonPlanner.isSafeOpenRoof(roof, neighbours: neighbours),
                              "seed \(seed) roof \(roof) nearby \(neighbours.filter { abs($0.index - roof.index) <= 2 })")
                XCTAssertFalse(RooftopPigeonPlanner.isExcludedStretch(roof))
                XCTAssertGreaterThanOrEqual(roof.minX - previousMaxX, RooftopPigeonTuning.cooldownDistance, "cooldown seed \(seed)")
                previousMaxX = roof.maxX
                if let arc = offer.arc {
                    XCTAssertGreaterThanOrEqual(arc.lipX, roof.minX)
                    XCTAssertLessThanOrEqual(arc.safeLandingEndX, roof.maxX)
                }
            }
        }
        // Occasional, not absent: across eight long runs the guide should find some safe roofs.
        XCTAssertGreaterThan(totalOffers, 0)
    }

    func testDailyLevelRunProducesNoOffers() {
        let result = runGuide(seed: 5, endless: false)
        XCTAssertTrue(result.offers.isEmpty)
    }
}
