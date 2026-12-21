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
