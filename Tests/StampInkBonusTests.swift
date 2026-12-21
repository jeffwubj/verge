import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// Endless wet-ink reward after a REJECT stamp. Daily runs and the default builder
/// keep the original lethal stamp.
@MainActor
final class StampInkBonusTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    private struct Encounter {
        let world: SKNode
        let foreground: SKNode
        let builder: LevelBuilder
        let chunkIndex: Int
    }

    private func makeEncounter(ink: Bool, seedLimit: UInt64 = 80) -> Encounter? {
        let theme = GameTheme.day.palette
        let modifiers = RunModifiers.combine(city: .beijing, theme: .day)
        for seed in UInt64(1)...seedLimit {
            let world = SKNode()
            let foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
            builder.stampInkEnabled = ink
            builder.reset(theme: theme, seed: seed, modifiers: modifiers)
            var probeX: CGFloat = 0
            for _ in 0..<500 {
                _ = builder.update(
                    dt: dt,
                    playerPosition: CGPoint(x: probeX, y: -1_000),
                    playerVelocityX: 300,
                    isPlayerDashing: false,
                    cameraLeftX: probeX - 300,
                    cameraRightX: probeX + 420
                )
                if let idx = builder.chunks.firstIndex(where: { $0.type == .leg && $0.legState?.phase == .waiting }),
                   idx + 1 < builder.chunks.count {
                    return Encounter(world: world, foreground: foreground, builder: builder, chunkIndex: idx)
                }
                guard let last = builder.chunks.last else { break }
                probeX = last.frame.maxX - 200
            }
        }
        return nil
    }

    private func step(
        _ encounter: Encounter,
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        sliding: Bool = false,
        dashing: Bool = false
    ) -> [LevelBuilder.LevelEvent] {
        encounter.builder.update(
            dt: dt,
            playerPosition: CGPoint(x: x, y: y),
            playerVelocityX: vx,
            isPlayerDashing: dashing,
            isPlayerSliding: sliding,
            cameraLeftX: x - 300,
            cameraRightX: x + 420
        )
    }

    func testPlanStaysOnTheSafeRoofPastTheStamp() {
        let roof = CGRect(x: 1000, y: 0, width: 384, height: 200)
        let plan = StampInkBonus.plan(roof: roof, anchorX: roof.midX)
        let imprint = try! XCTUnwrap(plan).rect
        let crush = CGRect(
            x: roof.midX - StampInkBonus.crushHalfWidth,
            y: roof.maxY,
            width: StampInkBonus.crushHalfWidth * 2,
            height: 30
        )
        XCTAssertFalse(imprint.intersects(crush), "imprint must not overlap the stamp face")
        XCTAssertGreaterThanOrEqual(imprint.minX, crush.maxX)
        XCTAssertLessThanOrEqual(imprint.maxX, roof.maxX - StampInkBonus.lipClearance)
        XCTAssertNil(StampInkBonus.plan(roof: CGRect(x: 0, y: 0, width: 180, height: 80), anchorX: 90))
    }

    func testStandingRunnerDoesNotCollectAndSlideCollectsOnce() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
        let builder = encounter.builder
        let chunk = builder.chunks[encounter.chunkIndex]
        let leg = try XCTUnwrap(chunk.legState)
        let roofY = chunk.frame.maxY
        let standY = roofY + GameConfig.playerHeight * 0.5

        // Hold the runner left of the roof until the stamp lands and the ink opens.
        var opened = false
        for _ in 0..<240 {
            _ = step(encounter, x: leg.anchorX - 470, y: standY, vx: 0)
            if builder.chunks[encounter.chunkIndex].legState?.ink?.phase == .open {
                opened = true
                break
            }
        }
        XCTAssertTrue(opened, "wet ink should open after the stamp settles")
        let plan = try XCTUnwrap(builder.chunks[encounter.chunkIndex].legState?.ink?.plan)

        // Standing overlap pays nothing.
        var paid = 0
        for _ in 0..<8 {
            let events = step(encounter, x: plan.rect.midX, y: standY, vx: 0, sliding: false)
            paid += events.filter {
                if case .stampInkCollected = $0 { return true }
                return false
            }.count
            XCTAssertFalse(events.contains(.giantLegCrushedPlayer), "crush must be clear once the ink is open")
        }
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(builder.chunks[encounter.chunkIndex].legState?.ink?.phase, .open)

        // A slide through the same imprint pays exactly once, even if the overlap lasts.
        let slideY = roofY + GameConfig.slideHeight * 0.5
        for _ in 0..<10 {
            let events = step(encounter, x: plan.rect.midX, y: slideY, vx: 280, sliding: true)
            paid += events.filter {
                if case .stampInkCollected = $0 { return true }
                return false
            }.count
        }
        XCTAssertEqual(paid, 1)
        XCTAssertEqual(builder.chunks[encounter.chunkIndex].legState?.ink?.phase, .claimed)
    }

    func testInkDoesNotPayWhileTheStampIsStillLethal() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
        let leg = try XCTUnwrap(encounter.builder.chunks[encounter.chunkIndex].legState)
        let roofY = encounter.builder.chunks[encounter.chunkIndex].frame.maxY

        // Land the stamp while the runner waits well left of it.
        for _ in 0..<180 {
            _ = step(encounter, x: leg.anchorX - 470, y: roofY + 9, vx: 0)
            if encounter.builder.chunks[encounter.chunkIndex].legState?.phase == .stomped { break }
        }
        XCTAssertEqual(encounter.builder.chunks[encounter.chunkIndex].legState?.ink?.phase, .settling)

        // During the settle the face is still lethal, and a slide under it must not pay.
        let events = step(
            encounter,
            x: leg.anchorX,
            y: roofY + GameConfig.slideHeight * 0.5,
            vx: 200,
            sliding: true
        )
        XCTAssertTrue(events.contains(.giantLegCrushedPlayer))
        XCTAssertFalse(events.contains { if case .stampInkCollected = $0 { return true }; return false })
    }

    func testDailyBuilderKeepsTheStampLethalAfterLanding() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: false), "no stamp chunk")
        let builder = encounter.builder
        let leg = try XCTUnwrap(builder.chunks[encounter.chunkIndex].legState)
        XCTAssertNil(leg.ink)
        let roofY = builder.chunks[encounter.chunkIndex].frame.maxY

        for _ in 0..<180 {
            _ = step(encounter, x: builder.chunks[encounter.chunkIndex].frame.minX + 14, y: roofY + 9, vx: 0)
            if builder.chunks[encounter.chunkIndex].legState?.phase == .stomped { break }
        }
        XCTAssertEqual(builder.chunks[encounter.chunkIndex].legState?.phase, .stomped)

        // Original behavior: standing under the landed stamp is still crushed.
        var crushed = false
        for _ in 0..<30 {
            let events = step(encounter, x: leg.anchorX, y: roofY + 9, vx: 0)
            if events.contains(.giantLegCrushedPlayer) { crushed = true; break }
        }
        XCTAssertTrue(crushed)
        XCTAssertNil(builder.chunks[encounter.chunkIndex].legState?.ink)
    }

    func testPlayableWindowIsAheadOfTheRunnerAtRealisticSpeeds() throws {
        // Constant-speed approaches matching the live stamp trigger (fall starts 480pt
        // before the anchor, face drops at 1600pt/s). The imprint must open only after
        // the crush lifts, and the runner must still be short of it with time to slide.
        let speeds: [CGFloat] = [220, 360, 520, 740]
        var checked = 0
        for speed in speeds {
            let encounter = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
            let builder = encounter.builder
            let chunkIndex = encounter.chunkIndex
            let leg = try XCTUnwrap(builder.chunks[chunkIndex].legState)
            let roof = builder.chunks[chunkIndex].frame
            var x = leg.anchorX - 520
            var sawCrushWhileInkOpen = false
            var openLead: CGFloat?
            var opened = false

            for _ in 0..<360 {
                let y = roof.maxY + GameConfig.playerHeight * 0.5
                let events = step(encounter, x: x, y: y, vx: speed)
                let ink = builder.chunks.first(where: { $0.index == builder.chunks[chunkIndex].index })?.legState?.ink
                    ?? builder.chunks.first(where: { $0.legState?.anchorX == leg.anchorX })?.legState?.ink
                if ink?.phase == .open {
                    opened = true
                    if events.contains(.giantLegCrushedPlayer) { sawCrushWhileInkOpen = true }
                    if openLead == nil, let plan = ink?.plan {
                        openLead = plan.rect.minX - x
                        XCTAssertFalse(plan.rect.intersects(CGRect(
                            x: leg.anchorX - StampInkBonus.crushHalfWidth,
                            y: roof.maxY,
                            width: StampInkBonus.crushHalfWidth * 2,
                            height: 24
                        )))
                        XCTAssertLessThanOrEqual(plan.rect.maxX, roof.maxX - StampInkBonus.lipClearance + 0.5)
                    }
                }
                if x > roof.maxX + 40 { break }
                x += speed * CGFloat(dt)
            }

            if opened {
                checked += 1
                let lead = try XCTUnwrap(openLead)
                // Still ahead of the runner, and far enough that a slide can be started.
                XCTAssertGreaterThan(lead, StampInkBonus.minimumReactionDistance - 8, "speed \(speed) lead \(lead)")
                // At this speed the remaining lead is a readable window, not a frame-perfect tap.
                XCTAssertGreaterThan(lead / speed, 0.12, "speed \(speed) window \(lead / speed)s")
                XCTAssertFalse(sawCrushWhileInkOpen)
            } else {
                // Skipping is allowed only when the roof could not host a safe imprint.
                let plan = StampInkBonus.plan(roof: roof, anchorX: leg.anchorX)
                XCTAssertNil(plan, "speed \(speed) skipped a roof that could hold the imprint")
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 3, "most realistic approaches should open a reachable imprint")
    }

    // MARK: - Integration regressions

    /// A stamp roof found for one city, with the ink reward armed.
    private struct CityStamp {
        let world: SKNode
        let foreground: SKNode
        let builder: LevelBuilder
        let chunkIndex: Int
    }

    /// Scans seeds of `city` for a stamp roof that `matches` the wanted width.
    private func findStamp(city: GameCity, seedLimit: UInt64 = 400, matches: (CGRect) -> Bool) -> CityStamp? {
        let theme = GameTheme.day.palette
        let modifiers = RunModifiers.combine(city: city, theme: .day)
        for seed in UInt64(1)...seedLimit {
            let world = SKNode()
            let foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
            builder.stampInkEnabled = true
            builder.reset(theme: theme, seed: seed, modifiers: modifiers)
            var probeX: CGFloat = 0
            for _ in 0..<900 {
                _ = builder.update(
                    dt: dt,
                    playerPosition: CGPoint(x: probeX, y: -1_000),
                    playerVelocityX: 300,
                    isPlayerDashing: false,
                    cameraLeftX: probeX - 300,
                    cameraRightX: probeX + 420
                )
                if let idx = builder.chunks.firstIndex(where: { $0.type == .leg && $0.legState?.phase == .waiting }),
                   idx + 1 < builder.chunks.count {
                    if matches(builder.chunks[idx].baseFrame) {
                        // Store the stable sequence index, not the array position.
                        return CityStamp(world: world, foreground: foreground, builder: builder, chunkIndex: builder.chunks[idx].index)
                    }
                    break
                }
                guard let last = builder.chunks.last else { break }
                probeX = last.frame.maxX - 200
            }
        }
        return nil
    }

    private func inkFits(_ roof: CGRect) -> Bool {
        StampInkBonus.plan(roof: roof, anchorX: roof.midX) != nil
    }

    @discardableResult
    private func step(
        _ stamp: CityStamp,
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        step dt: TimeInterval? = nil,
        sliding: Bool = false
    ) -> [LevelBuilder.LevelEvent] {
        stamp.builder.update(
            dt: dt ?? self.dt,
            playerPosition: CGPoint(x: x, y: y),
            playerVelocityX: vx,
            isPlayerDashing: false,
            isPlayerSliding: sliding,
            cameraLeftX: x - 300,
            cameraRightX: x + 420
        )
    }

    /// Looks the stamp chunk up by its stable sequence index; earlier chunks get culled mid-test.
    private func legChunk(_ stamp: CityStamp) -> SequenceChunk? {
        stamp.builder.chunks.first { $0.index == stamp.chunkIndex }
    }

    private func ink(_ stamp: CityStamp) -> StampInkState? {
        legChunk(stamp)?.legState?.ink
    }

    func testShortStampRoofKeepsTheOriginalLethalStamp() throws {
        // Barcelona biases toward short roofs; find a stamp too narrow to host the imprint.
        var found: CityStamp?
        for city in [GameCity.barcelona, .tokyo, .bangkok, .beijing] where found == nil {
            found = findStamp(city: city) { !self.inkFits($0) }
        }
        let stamp = try XCTUnwrap(found, "no short stamp roof in the scanned seeds")
        let builder = stamp.builder
        let chunk = try XCTUnwrap(legChunk(stamp))
        let leg = try XCTUnwrap(chunk.legState)
        let standY = chunk.frame.maxY + GameConfig.playerHeight * 0.5
        let safeX = chunk.frame.minX + 12

        for _ in 0..<60 {
            _ = step(stamp, x: safeX, y: standY, vx: 0)
        }
        XCTAssertEqual(legChunk(stamp)?.legState?.phase, .stomped)
        XCTAssertEqual(ink(stamp)?.phase, .expired)
        XCTAssertEqual(ink(stamp)?.crushLifted, false)
        XCTAssertNil(ink(stamp)?.previewNode, "a roof that cannot pay must not advertise ink")
        XCTAssertNil(ink(stamp)?.imprintNode)

        // Original behavior: the landed face is still lethal.
        var crushed = false
        for _ in 0..<30 where !crushed {
            crushed = step(stamp, x: leg.anchorX, y: standY, vx: 0).contains(.giantLegCrushedPlayer)
        }
        XCTAssertTrue(crushed, "short roof must keep the original stamp danger")
    }

    func testFastRunnerIsNeverOfferedInkItCannotReactTo() throws {
        // Late-run pace with the level clamped to its longest step. A fixed point lead that
        // is comfortable at the opening pace is only a few frames here.
        let speed: CGFloat = 900
        let longStep: TimeInterval = 0.05
        var opened = 0
        var skipped = 0
        for seedCity in [GameCity.beijing, .newYork, .london] {
            guard let stamp = findStamp(city: seedCity, matches: { self.inkFits($0) }) else { continue }
            let chunk = try XCTUnwrap(legChunk(stamp))
            let leg = try XCTUnwrap(chunk.legState)
            let standY = chunk.frame.maxY + GameConfig.playerHeight * 0.5
            var x = leg.anchorX - 520
            var sawOpen = false
            for _ in 0..<400 {
                let events = step(stamp, x: x, y: standY, vx: speed, step: longStep)
                if let state = ink(stamp), state.phase == .open, !sawOpen {
                    sawOpen = true
                    let plan = try XCTUnwrap(state.plan)
                    XCTAssertGreaterThanOrEqual(
                        (plan.rect.minX - x) / speed,
                        CGFloat(StampInkBonus.reactionTime) - 0.001,
                        "\(seedCity): imprint opened with too little time to react"
                    )
                }
                if sawOpen {
                    XCTAssertFalse(events.contains(.giantLegCrushedPlayer))
                }
                if let state = ink(stamp), state.phase == .expired, !state.crushLifted {
                    // Skipped: the stamp is still the original hazard.
                    var crushed = false
                    for _ in 0..<10 where !crushed {
                        crushed = step(stamp, x: leg.anchorX, y: standY, vx: 0).contains(.giantLegCrushedPlayer)
                    }
                    XCTAssertTrue(crushed, "\(seedCity): skipped ink must leave the stamp lethal")
                    XCTAssertNil(ink(stamp)?.imprintNode)
                    break
                }
                if x > chunk.frame.maxX + 40 { break }
                x += speed * CGFloat(longStep)
            }
            if sawOpen { opened += 1 } else { skipped += 1 }
        }
        XCTAssertGreaterThan(opened + skipped, 0, "no stamp roof found")
    }

    func testCrushHoldsWhileTheRunnerIsUnderTheLandedFace() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
        let builder = encounter.builder
        let chunk = builder.chunks[encounter.chunkIndex]
        let leg = try XCTUnwrap(chunk.legState)
        let standY = chunk.frame.maxY + GameConfig.playerHeight * 0.5

        // Stand just inside the face's edge, on the safe side of nothing: the runner is under it.
        let underX = leg.anchorX + StampInkBonus.crushHalfWidth - 4
        for _ in 0..<40 {
            _ = step(encounter, x: chunk.frame.minX + 12, y: standY, vx: 0)
        }
        XCTAssertEqual(builder.chunks[encounter.chunkIndex].legState?.ink?.phase, .open)

        // Reset the encounter: land the stamp, then put the runner under the face during the settle
        // and keep them there well past it. The crush must hold and the ink must not open.
        let fresh = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
        let freshLeg = try XCTUnwrap(fresh.builder.chunks[fresh.chunkIndex].legState)
        let freshY = fresh.builder.chunks[fresh.chunkIndex].frame.maxY + GameConfig.playerHeight * 0.5
        for _ in 0..<180 {
            _ = step(fresh, x: freshLeg.anchorX - 470, y: freshY, vx: 0)
            if fresh.builder.chunks[fresh.chunkIndex].legState?.phase == .stomped { break }
        }
        XCTAssertEqual(fresh.builder.chunks[fresh.chunkIndex].legState?.ink?.phase, .settling)
        let freshUnderX = freshLeg.anchorX + StampInkBonus.crushHalfWidth - 4
        var crushed = false
        for _ in 0..<30 {
            let events = step(fresh, x: freshUnderX, y: freshY, vx: 0)
            if events.contains(.giantLegCrushedPlayer) { crushed = true }
            XCTAssertNotEqual(fresh.builder.chunks[fresh.chunkIndex].legState?.ink?.phase, .open)
        }
        XCTAssertTrue(crushed, "contact with the landed face must stay dangerous until the crush lifts")
        XCTAssertEqual(fresh.builder.chunks[fresh.chunkIndex].legState?.ink?.crushLifted, false)
    }

    func testRunningPhysicsReachesTheInkAndCollectsOnce() throws {
        // Drive the real controller instead of a constant-speed probe: acceleration, landing
        // settle and the slide all move the runner differently from `x += v * dt`.
        var stamp: CityStamp?
        for city in [GameCity.beijing, .london, .newYork] where stamp == nil {
            stamp = findStamp(city: city) { self.inkFits($0) && $0.width >= 320 }
        }
        let s = try XCTUnwrap(stamp, "no wide stamp roof")
        let builder = s.builder
        let chunk = try XCTUnwrap(legChunk(s))
        let roofY = chunk.frame.maxY
        let controller = PlayerController(
            startPosition: CGPoint(x: chunk.frame.minX + 14, y: roofY + GameConfig.playerHeight * 0.5)
        )
        controller.modifiers = RunModifiers.combine(city: .beijing, theme: .day)

        var collected = 0
        var openedLead: CGFloat?
        var crushed = false
        for _ in 0..<600 {
            let solids = builder.solidRects(nearX: controller.position.x)
            let nearEdge = builder.isPlayerNearTakeoffEdge(playerX: controller.position.x, playerBottomY: controller.hitbox.minY)
            // Slide once the imprint is showing and the runner is close enough to cover it.
            let plan = ink(s)?.phase == .open ? ink(s)?.plan : nil
            let wantSlide = plan.map { controller.position.x > $0.rect.minX - 30 } ?? false
            let input = PlayerInput(slideHeld: wantSlide, slideJustPressed: wantSlide && !controller.isSliding)
            _ = controller.advance(dt: dt, input: input, solidRects: solids, isNearTakeoffEdge: nearEdge)
            let events = builder.update(
                dt: dt,
                playerPosition: controller.position,
                playerVelocityX: controller.velocity.x,
                isPlayerDashing: controller.isDashing,
                isPlayerSliding: controller.isSliding,
                cameraLeftX: controller.position.x - 300,
                cameraRightX: controller.position.x + 420
            )
            if events.contains(.giantLegCrushedPlayer) { crushed = true }
            collected += events.filter { if case .stampInkCollected = $0 { return true }; return false }.count
            if openedLead == nil, ink(s)?.phase == .open, let rect = ink(s)?.plan?.rect {
                openedLead = rect.minX - controller.position.x
                XCTAssertGreaterThanOrEqual(openedLead ?? 0, controller.velocity.x * CGFloat(StampInkBonus.reactionTime) - 0.5)
            }
            if controller.position.x > chunk.frame.maxX + 10 || !controller.isOnFloor && controller.position.y < roofY - 40 { break }
        }
        XCTAssertFalse(crushed, "a runner who waited out the stamp should not be crushed")
        XCTAssertNotNil(openedLead, "ink never opened for a physics-driven runner")
        XCTAssertEqual(collected, 1, "sliding through the open imprint pays exactly once")
    }

    func testResetAndCullDropInkNodes() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: true), "no stamp chunk")
        let builder = encounter.builder
        let leg = try XCTUnwrap(builder.chunks[encounter.chunkIndex].legState)
        let roofY = builder.chunks[encounter.chunkIndex].frame.maxY
        for _ in 0..<240 {
            _ = step(encounter, x: leg.anchorX - 470, y: roofY + 9, vx: 0)
            if builder.chunks[encounter.chunkIndex].legState?.ink?.phase == .open { break }
        }
        let imprint = try XCTUnwrap(builder.chunks[encounter.chunkIndex].legState?.ink?.imprintNode)
        XCTAssertNotNil(imprint.parent)

        builder.reset(theme: GameTheme.day.palette, seed: 3, modifiers: RunModifiers.combine(city: .beijing, theme: .day))
        XCTAssertNil(imprint.parent)
        XCTAssertTrue(builder.chunks.allSatisfy { $0.legState?.ink?.imprintNode?.parent == nil })
    }
}
