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
        XCTAssertTrue(leg.legBottomNode.isHidden && leg.legTopNode.isHidden)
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
            builder.reset(theme: theme, seed: seed, modifiers: modifiers, mode: .endless)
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
                   matches(builder.chunks[idx].baseFrame) {
                    // Wide stamp roofs can still be the last generated chunk when first seen.
                    return CityStamp(world: world, foreground: foreground, builder: builder, chunkIndex: builder.chunks[idx].index)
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
        sliding: Bool = false,
        dashing: Bool = false,
        flying: Bool = false
    ) -> [LevelBuilder.LevelEvent] {
        stamp.builder.update(
            dt: dt ?? self.dt,
            playerPosition: CGPoint(x: x, y: y),
            playerVelocityX: vx,
            isPlayerDashing: dashing,
            isPlayerSliding: sliding,
            cameraLeftX: x - 300,
            cameraRightX: x + 420,
            isPlayerFlying: flying
        )
    }

    /// Looks the stamp chunk up by its stable sequence index; earlier chunks get culled mid-test.
    private func legChunk(_ stamp: CityStamp) -> SequenceChunk? {
        stamp.builder.chunks.first { $0.index == stamp.chunkIndex }
    }

    private func ink(_ stamp: CityStamp) -> StampInkState? {
        legChunk(stamp)?.legState?.ink
    }

    func testEndlessStampHoldsThenRaisesOverTwoRoutes() throws {
        let stamp = try XCTUnwrap(findStamp(city: .barcelona) { _ in true })
        let chunk = try XCTUnwrap(legChunk(stamp))
        let leg = try XCTUnwrap(chunk.legState)
        let route = try XCTUnwrap(chunk.splitRoute)
        let y = chunk.frame.maxY + 9
        XCTAssertEqual(chunk.solidRects.count, 1)
        XCTAssertTrue(chunk.obstacles.isEmpty)
        XCTAssertGreaterThanOrEqual(chunk.frame.width, 672)
        XCTAssertNil(stamp.builder.splitRoute(nearX: leg.anchorX))
        var held = 0, lifting = 0
        for _ in 0..<90 {
            step(stamp, x: leg.anchorX - 336, y: y, vx: 260)
            if abs(leg.legBottomNode.position.y - leg.targetBottomY) < 0.01 { held += 1 }
            if route.lift > 0 && route.lift < 1 { lifting += 1 }
        }
        XCTAssertGreaterThan(held, 16)
        XCTAssertGreaterThan(lifting, 10)
        XCTAssertFalse(leg.legBottomNode.isHidden || leg.legTopNode.isHidden)
        XCTAssertGreaterThan(leg.legBottomNode.position.y, route.deck.maxY + GameConfig.playerHeight)
        XCTAssertTrue(stamp.builder.splitRoute(nearX: leg.anchorX) === route)
        XCTAssertEqual(ink(stamp)?.phase, .open)
        XCTAssertFalse(step(stamp, x: leg.anchorX, y: y, vx: 260).contains(.giantLegCrushedPlayer))
    }

    func testStampCatwalkPaysOnceInsteadOfInkAndRejoins() throws {
        let stamp = try XCTUnwrap(findStamp(city: .beijing) { _ in true })
        let chunk = try XCTUnwrap(legChunk(stamp))
        let route = try XCTUnwrap(chunk.splitRoute)
        let runner = PlayerController(startPosition: CGPoint(x: chunk.frame.minX + 8, y: chunk.frame.maxY + 9))
        var jumped = false, held = 0, paid = 0, releases = 0
        for _ in 0..<400 {
            let x = runner.position.x
            runner.splitRoute = stamp.builder.splitRoute(nearX: x)
            let jump = !jumped && x >= route.deck.minX - 40
            if jump { jumped = true; held = 8 }
            runner.advance(dt: dt, input: PlayerInput(jumpHeld: held > 0, jumpJustPressed: jump),
                           solidRects: chunk.solidRects, isNearTakeoffEdge: false)
            held -= 1
            let events = stamp.builder.update(dt: dt, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                                              isPlayerDashing: false, cameraLeftX: x - 240, cameraRightX: x + 480,
                                              groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil)
            for event in events {
                switch event {
                case .stampRaised: releases += 1
                case .collectibleCollected(let value, _):
                    XCTAssertEqual(value, 10)
                    XCTAssertEqual(runner.hitbox.minY, route.deck.maxY, accuracy: 0.01)
                    paid += 1
                case .stampInkCollected, .giantLegCrushedPlayer: XCTFail("Unexpected stamp event")
                default: break
                }
            }
            if x > chunk.frame.maxX - 40 { break }
        }
        XCTAssertEqual(releases, 1)
        XCTAssertEqual(paid, 1)
        XCTAssertNil(ink(stamp)?.imprintNode)
        XCTAssertGreaterThan(runner.position.x, chunk.frame.maxX - 40)
        XCTAssertEqual(runner.hitbox.minY, chunk.frame.maxY, accuracy: 0.01)
    }

    func testPreviewClearsDuringFlightAndNeverCoversTheRoad() throws {
        let stamp = try XCTUnwrap(findStamp(city: .beijing) { _ in true })
        let chunk = try XCTUnwrap(legChunk(stamp))
        let route = try XCTUnwrap(chunk.splitRoute)
        let right = chunk.frame.midX - 260
        func update(cameraY: CGFloat, flying: Bool = false) {
            route.previewStamp(playerX: right - 360, speed: 690, right: right, cameraY: cameraY,
                               chunks: [chunk], flying: flying)
        }
        let floor = chunk.frame.maxY
        update(cameraY: floor + 18)
        let preview = try XCTUnwrap(route.stampPreview)
        XCTAssertFalse(preview.isHidden)
        XCTAssertLessThan(preview.calculateAccumulatedFrame().maxY, floor)
        update(cameraY: floor + 80)
        XCTAssertFalse(preview.isHidden)
        XCTAssertGreaterThan(preview.calculateAccumulatedFrame().minY, route.deck.maxY)
        update(cameraY: floor + 18, flying: true)
        XCTAssertTrue(preview.isHidden)
    }

    func testStampPreviewFromLiveGenerationToJump() throws {
        for speed: CGFloat in [690, 1000] {
            for fps in [30, 60] {
                try measurePreview(speed: speed, fps: fps)
            }
        }
    }

    func testSprintPreviewJumpPointLandsOnDeck() {
        for speed: CGFloat in [690, 1000] {
            let runner = PlayerController(startPosition: CGPoint(x: 0, y: 129))
            let runway = CGRect(x: -40, y: 0, width: 500000, height: 120)
            // Build up speed on a flat runway before enabling endless pacing.
            for _ in 0..<9000 where runner.velocity.x < speed {
                runner.advance(dt: 0.05, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
            }
            XCTAssertEqual(runner.velocity.x, speed, accuracy: 1)
            runner.endlessPacingEnabled = true
            let root = SKNode()
            let roof = CGRect(x: runner.position.x - speed * 0.04, y: 0, width: speed * 1.16, height: 120)
            let route = SplitRoute(kind: .stamp, roof: roof, id: 1, root: root)
            var landed = false
            for frame in 0..<60 {
                let lead = roof.midX - runner.position.x
                if lead < 300 { _ = route.advancePress(dt: dt, lead: lead, speed: speed) }
                runner.splitRoute = route.isOpen ? route : nil
                runner.advance(dt: dt, input: PlayerInput(jumpHeld: frame < 6, jumpJustPressed: frame == 0),
                               solidRects: [roof], isNearTakeoffEdge: false)
                if runner.isOnFloor && abs(runner.hitbox.minY - route.deck.maxY) < 0.1 {
                    landed = true
                    break
                }
            }
            XCTAssertTrue(landed, "Upper route should accept the measured jump at \(speed)")
        }
    }

    private func measurePreview(speed: CGFloat, fps: Int) throws {
        let world = SKNode(), foreground = SKNode()
        let scene = SKScene(size: CGSize(width: 1024, height: 768))
        let camera = SKCameraNode()
        scene.addChild(world)
        scene.addChild(foreground)
        scene.addChild(camera)
        scene.camera = camera
        let theme = GameTheme.day.palette
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
        builder.stampInkEnabled = true
        let seed: UInt64 = speed < 1000 ? 2 : 1
        builder.reset(theme: theme, seed: seed, modifiers: .combine(city: .beijing, theme: .day), mode: .endless)
        let viewport = ViewportCamera.logicalSize(forViewSize: scene.size)
        let zoom = ViewportCamera.targetZoom(velocityX: speed, isFlying: false, dashZoomPunch: 0)
        let dt = 1.0 / Double(fps)
        var x: CGFloat = 0
        var firstRead: CGFloat?
        let halfWidth = viewport.width * zoom / 2
        camera.position.x = ViewportCamera.targetCameraX(playerX: x, viewportWidth: viewport.width, safeLeftInset: 0)
        while x < 120_000 {
            x += speed * CGFloat(dt)
            let floor = builder.chunks.first { $0.frame.maxX >= x }?.frame.maxY ?? 120
            let y = floor + 9
            let events = builder.update(dt: dt, playerPosition: CGPoint(x: x, y: y), playerVelocityX: speed,
                                        isPlayerDashing: false, cameraLeftX: camera.position.x - halfWidth,
                                        cameraRightX: camera.position.x + halfWidth)
            camera.position.x = ViewportCamera.targetCameraX(playerX: x, viewportWidth: viewport.width, safeLeftInset: 0)
            let target = ViewportCamera.targetCameraY(playerY: y, isOnFloor: true, velocityX: speed)
            camera.position.y += (target - camera.position.y) * CGFloat(dt) * 7.5
            guard let chunk = builder.chunks.first(where: { $0.splitRoute?.kind == .stamp }),
                  let route = chunk.splitRoute, let leg = chunk.legState else { continue }
            XCTAssertFalse(events.contains(.giantLegCrushedPlayer))
            if let sign = route.stampPreview, !sign.isHidden {
                let bounds = sign.calculateAccumulatedFrame()
                XCTAssertGreaterThan(bounds.minX, camera.position.x)
                XCTAssertLessThan(bounds.maxX, camera.position.x + halfWidth)
                XCTAssertGreaterThan(bounds.minY, camera.position.y - 116)
                XCTAssertLessThan(bounds.maxY, camera.position.y + 105)
                XCTAssertEqual(sign.children.compactMap { ($0 as? SKSpriteNode)?.texture }.count, 3)
                XCTAssertFalse((sign.children + route.sign.children + route.approach.children).contains { $0 is SKLabelNode })
                XCTAssertTrue(leg.legBottomNode.isHidden)
                if firstRead == nil { firstRead = x }
            }
            if !leg.legBottomNode.isHidden {
                XCTAssertEqual(route.stampPreview?.isHidden, true)
                let start = try XCTUnwrap(firstRead)
                let jump = leg.anchorX - speed * 0.54
                let seconds = (jump - start) / speed
                print("STAMP PREVIEW 4:3", speed, fps, "to jump", seconds, "to slide", (leg.anchorX + 30 - start) / speed)
                XCTAssertGreaterThanOrEqual(seconds, 0.65)
                return
            }
        }
        XCTFail("No generated stamp")
    }

    func testRenderedStampTimelineAndRecycling() throws {
        for size in [CGSize(width: 1024, height: 768), CGSize(width: 667, height: 375), CGSize(width: 932, height: 430)] {
            for speed: CGFloat in [150, 410, 690, 1000] {
                try measurePress(size: size, speed: speed)
            }
        }
    }

    private func measurePress(size: CGSize, speed: CGFloat) throws {
        let stamp = try XCTUnwrap(findStamp(city: .beijing) { _ in true })
        let chunk = try XCTUnwrap(legChunk(stamp))
        let leg = try XCTUnwrap(chunk.legState)
        let route = try XCTUnwrap(chunk.splitRoute)
        let face = try XCTUnwrap(leg.legBottomNode.childNode(withName: "stamp.reject"))
        let viewport = ViewportCamera.logicalSize(forViewSize: size)
        let inset = ViewportCamera.leadingSafeInset(viewSize: size, safeAreaInsets: UIEdgeInsets(
            top: 0, left: size.width == 932 ? 59 : 0, bottom: 0, right: 0), logicalWidth: viewport.width)
        let zoom = ViewportCamera.targetZoom(velocityX: speed, isFlying: false, dashZoomPunch: 0)
        let y = chunk.frame.maxY + GameConfig.playerHeight / 2
        let cy = ViewportCamera.targetCameraY(playerY: y, isOnFloor: true, velocityX: speed)
        func camera(_ x: CGFloat) -> CGRect {
            let cx = ViewportCamera.targetCameraX(playerX: x, viewportWidth: viewport.width, safeLeftInset: inset)
            return CGRect(x: cx - viewport.width * zoom / 2, y: cy - viewport.height * zoom / 2,
                          width: viewport.width * zoom, height: viewport.height * zoom)
        }
        var x = leg.anchorX - 800
        var frames = [Int](repeating: 0, count: 5)
        var stomps = 0, lifts = 0
        // This probe keeps a constant speed and never leaves the lower lane, so a later
        // close can catch it. The first-press timeline ends once that first window closes.
        var firstWindowClosed = false
        while x < leg.anchorX + 140, !firstWindowClosed {
            // GameScene advances physics against the last camera, then tracks the new position.
            let previous = camera(x)
            x += speed * CGFloat(dt)
            let events = stamp.builder.update(dt: dt, playerPosition: CGPoint(x: x, y: y), playerVelocityX: speed,
                                              isPlayerDashing: false, cameraLeftX: previous.minX, cameraRightX: previous.maxX)
            if route.stampCycleStarted && !route.isOpen { firstWindowClosed = true }
            if !firstWindowClosed { XCTAssertFalse(events.contains(.giantLegCrushedPlayer)) }
            for event in events {
                if case .giantLegStomp = event { stomps += 1 }
                if case .stampRaised = event { lifts += 1 }
            }
            if firstWindowClosed {
                // The probe may be caught by a later close; keep walking so the imprint can expire.
                while x < leg.anchorX + 140 {
                    x += speed * CGFloat(dt)
                    _ = stamp.builder.update(dt: dt, playerPosition: CGPoint(x: x, y: y), playerVelocityX: speed,
                                             isPlayerDashing: false, cameraLeftX: camera(x).minX, cameraRightX: camera(x).maxX)
                }
                break
            }
            if previous.maxX < leg.anchorX + face.frame.maxX {
                XCTAssertTrue(leg.legBottomNode.isHidden)
                XCTAssertEqual(route.lift, 0)
                continue
            }
            let rendered = face.frame.offsetBy(dx: leg.anchorX, dy: leg.legBottomNode.position.y)
            if x <= leg.anchorX {
                XCTAssertFalse(leg.legBottomNode.isHidden)
                XCTAssertTrue(camera(x).contains(rendered))
                XCTAssertNotNil(chunk.rootNode.parent)
                let height = leg.legBottomNode.position.y - leg.targetBottomY
                if route.isOpen { frames[4] += 1 }
                else if route.lift > 0 { frames[3] += 1 }
                else if abs(height) < 0.01 { frames[2] += 1 }
                else if height < StampInkBonus.pressTravel - 0.01 { frames[1] += 1 }
                else { frames[0] += 1 }
            }
            if route.isOpen {
                XCTAssertNotNil(chunk.rootNode.childNode(withName: "stamp.reject"))
                XCTAssertFalse(leg.legBottomNode.isHidden)
            }
        }
        print("STAMP", Int(size.width), Int(speed), "60Hz frames warning/fall/contact/rise/raised to center", frames)
        if speed == 150 || (size.width == 932 && speed == 410) {
            XCTAssertNil(route.stampPreview, "Ample natural preview needs no extra sign")
        }
        XCTAssertEqual(stomps, 1)
        XCTAssertEqual(lifts, 1)
        XCTAssertGreaterThanOrEqual(frames.reduce(0, +), 18, "Full face visible for at least 0.30 s even at top speed")
        XCTAssertGreaterThanOrEqual(frames.min() ?? 0, 3)
        if speed <= 410 {
            XCTAssertGreaterThanOrEqual(frames.min() ?? 0, 7)
        }
        XCTAssertEqual(ink(stamp)?.phase, .expired)
        let past = chunk.frame.maxX + 400
        _ = stamp.builder.update(dt: dt, playerPosition: CGPoint(x: past, y: y), playerVelocityX: speed,
                                 isPlayerDashing: false, cameraLeftX: camera(past).minX, cameraRightX: camera(past).maxX)
        XCTAssertNil(chunk.rootNode.parent)
    }

    func testCruisingRunnerChoosesExactlyOneStampReward() throws {
        for fps in [30, 60, 120] {
            for upper in [false, true] {
                let stamp = try XCTUnwrap(findStamp(city: .beijing) { _ in true })
                let chunk = try XCTUnwrap(legChunk(stamp))
                let route = try XCTUnwrap(chunk.splitRoute)
                let roof = chunk.frame
                let runner = PlayerController(startPosition: CGPoint(x: roof.minX - 16000, y: roof.maxY + 9))
                runner.endlessPacingEnabled = true
                let runway = CGRect(x: roof.minX - 16100, y: roof.minY, width: 16100, height: roof.height)
                for _ in 0..<2000 where runner.position.x < roof.minX - 600 {
                    runner.advance(dt: 0.05, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
                }
                XCTAssertGreaterThan(runner.velocity.x, 380)
                var jumped = false, held = 0, salary = 0, inkCount = 0
                for _ in 0..<(fps * 6) {
                    let x = runner.position.x
                    runner.splitRoute = stamp.builder.splitRoute(nearX: x)
                    let jump = upper && !jumped && x >= route.deck.minX - 96
                    if jump { jumped = true; held = fps / 8 }
                    let slide = x >= roof.midX + 30
                    let input = PlayerInput(jumpHeld: held > 0, jumpJustPressed: jump,
                                            slideHeld: slide, slideJustPressed: slide && !runner.isSliding)
                    held -= 1
                    let previous = runner.hitbox
                    let step = 1.0 / Double(fps)
                    runner.advance(dt: step, input: input, solidRects: [runway] + chunk.solidRects, isNearTakeoffEdge: false)
                    let events = stamp.builder.update(dt: step, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                                                      isPlayerDashing: false, isPlayerSliding: runner.isSliding,
                                                      cameraLeftX: x - 64, cameraRightX: x + 362, previousPickupRect: previous,
                                                      groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil)
                    for event in events {
                        if case .collectibleCollected(10, let point) = event, (roof.minX...roof.maxX).contains(point.x) { salary += 1 }
                        if case .stampInkCollected = event { inkCount += 1 }
                    }
                    XCTAssertFalse(events.contains(.giantLegCrushedPlayer))
                    if runner.position.x > roof.maxX - 40 { break }
                }
                XCTAssertEqual(salary, upper ? 1 : 0)
                XCTAssertEqual(inkCount, upper ? 0 : 1)
                XCTAssertGreaterThan(runner.position.x, roof.maxX - 40)
                XCTAssertEqual(runner.hitbox.minY, roof.maxY, accuracy: 0.1)
                XCTAssertFalse(runner.isDead)
                XCTAssertNotNil(chunk.rootNode.childNode(withName: "stamp.reject"))
            }
        }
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
                XCTAssertFalse(events.contains(.giantLegCrushedPlayer), "\(seedCity): sprint must not enter a closed press")
                if x > chunk.frame.maxX + 40 { break }
                x += speed * CGFloat(longStep)
            }
            if sawOpen { opened += 1 } else { skipped += 1 }
        }
        XCTAssertEqual(opened, 3, "every sampled sprint must have a usable window")
        XCTAssertEqual(skipped, 0)
    }

    func testCrushHoldsWhileTheRunnerIsUnderTheLandedFace() throws {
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
        controller.modifiers = builder.modifiers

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

    // MARK: - Cycling stamp

    /// Raises the first press with the runner waiting well left of the face.
    private func raiseFirstPress(_ stamp: CityStamp) throws -> (SequenceChunk, SplitRoute, LegState) {
        let chunk = try XCTUnwrap(legChunk(stamp))
        let route = try XCTUnwrap(chunk.splitRoute)
        let leg = try XCTUnwrap(chunk.legState)
        let y = chunk.frame.maxY + GameConfig.playerHeight / 2
        for _ in 0..<360 where !route.stampCycleStarted {
            _ = step(stamp, x: leg.anchorX - 336, y: y, vx: 260)
        }
        XCTAssertTrue(route.stampCycleStarted)
        XCTAssertTrue(route.isOpen)
        return (chunk, route, leg)
    }

    func testStampCycleRhythmIsSeededAndTightensWithDistance() {
        let early = StampCycle(seed: 11, routeID: 7, meters: 200, roofWidth: 672)
        let again = StampCycle(seed: 11, routeID: 7, meters: 200, roofWidth: 672)
        let otherRoof = StampCycle(seed: 11, routeID: 8, meters: 200, roofWidth: 672)
        let otherSeed = StampCycle(seed: 12, routeID: 7, meters: 200, roofWidth: 672)
        XCTAssertEqual(early, again)
        XCTAssertTrue(early.closedHold != otherRoof.closedHold || early.openDuration != otherRoof.openDuration)
        XCTAssertTrue(early.closedHold != otherSeed.closedHold || early.openDuration != otherSeed.openDuration)

        let late = StampCycle(seed: 11, routeID: 7, meters: 3_000, roofWidth: 672)
        XCTAssertLessThan(late.warningDuration, early.warningDuration)
        XCTAssertGreaterThan(late.closedHold, early.closedHold)
        // Later roofs may close sooner, but never before a runner at the reference pace
        // can cross the raised face and leave the catwalk.
        for meters in [0, 600, 1_500, 3_000, 6_000] {
            for width: CGFloat in [672, 900] {
                let cycle = StampCycle(seed: 3, routeID: 4, meters: meters, roofWidth: width)
                let half = GameConfig.playerWidth / 2
                let cross = TimeInterval((width / 2 + StampCycle.crushHalfWidth + half + 124 + half) / cycle.referenceSpeed)
                XCTAssertGreaterThanOrEqual(cycle.openDuration, StampCycle.openingDuration + cross,
                                            "\(meters) m roof \(width)")
                XCTAssertGreaterThanOrEqual(cycle.warningDuration, 0.45)
                XCTAssertGreaterThanOrEqual(cycle.closedHold, StampCycle.minimumHold)
            }
        }
    }

    func testStampCycleWarningIsSteadyUnderReduceMotionAndBlinksOtherwise() {
        var cycle = StampCycle(seed: 5, routeID: 2, meters: 100, roofWidth: 672)
        var guard_ = 0
        while cycle.phase != .warning && guard_ < 10_000 {
            cycle.advance(dt: 1.0 / 120)
            guard_ += 1
        }
        XCTAssertEqual(cycle.phase, .warning)
        XCTAssertEqual(cycle.lift, 1, "the face stays raised through the warning")
        let previous = MotionEffectsPolicy.reduceMotionOverride
        defer { MotionEffectsPolicy.reduceMotionOverride = previous }
        MotionEffectsPolicy.reduceMotionOverride = false
        var low: CGFloat = 1, high: CGFloat = 0
        for _ in 0..<20 {
            cycle.advance(dt: 1.0 / 120)
            low = min(low, cycle.warningPulse)
            high = max(high, cycle.warningPulse)
        }
        XCTAssertLessThan(low, 0.3)
        XCTAssertGreaterThan(high, 0.8)
        MotionEffectsPolicy.reduceMotionOverride = true
        cycle.advance(dt: 1.0 / 120)
        XCTAssertEqual(cycle.warningPulse, 1)
    }

    func testEndlessStampCyclesUntilTheRunnerPasses() throws {
        let stamp = try XCTUnwrap(findStamp(city: .barcelona) { _ in true })
        let (chunk, route, leg) = try raiseFirstPress(stamp)
        let y = chunk.frame.maxY + GameConfig.playerHeight / 2
        let warning = try XCTUnwrap(chunk.rootNode.childNode(withName: StampWarningVisuals.nodeName))
        XCTAssertTrue(warning.isHidden)
        let cycle = try XCTUnwrap(route.stampCycle)

        var sawWarning = false, sawClosed = false, reopened = false, crushedWhileClosed = false
        var closes = 0
        var wasOpen = true
        // Hold the runner on the left lip, clear of the face, for two full cycles.
        let span = cycle.openDuration + cycle.warningDuration + StampCycle.closingDuration + cycle.closedSpan
        for _ in 0..<Int((span * 2.2) / dt) {
            let events = step(stamp, x: chunk.frame.minX + 14, y: y, vx: 0)
            XCTAssertFalse(events.contains(.giantLegCrushedPlayer))
            if route.stampCycle?.phase == .warning {
                sawWarning = true
                XCTAssertFalse(warning.isHidden, "warning lamps and chevrons must show before the drop")
                XCTAssertTrue(route.isOpen)
                XCTAssertTrue(stamp.builder.splitRoute(nearX: leg.anchorX) === route)
            }
            if !route.isOpen {
                XCTAssertNil(stamp.builder.splitRoute(nearX: leg.anchorX), "catwalk is gone while the face is down")
            }
            if route.lift == 0 { sawClosed = true }
            if wasOpen && !route.isOpen { closes += 1 }
            if !wasOpen && route.isOpen { reopened = true }
            wasOpen = route.isOpen
        }
        XCTAssertTrue(sawWarning)
        XCTAssertTrue(sawClosed)
        XCTAssertTrue(reopened)
        XCTAssertGreaterThanOrEqual(closes, 2)

        // While closed, the lower lane under the face is crushed exactly as by the first press.
        for _ in 0..<Int(span / dt) where !crushedWhileClosed {
            let events = step(stamp, x: leg.anchorX, y: y, vx: 0)
            if !route.isOpen { crushedWhileClosed = events.contains(.giantLegCrushedPlayer) }
        }
        XCTAssertTrue(crushedWhileClosed)
        // The roof edges beside the face stay safe even while the face is down.
        for _ in 0..<30 {
            XCTAssertFalse(step(stamp, x: chunk.frame.maxX - 14, y: y, vx: 0).contains(.giantLegCrushedPlayer))
        }
    }

    func testDailyStampNeverCycles() throws {
        let encounter = try XCTUnwrap(makeEncounter(ink: false), "no stamp chunk")
        let leg = try XCTUnwrap(encounter.builder.chunks[encounter.chunkIndex].legState)
        XCTAssertNil(leg.ink?.route)
        let roofY = encounter.builder.chunks[encounter.chunkIndex].frame.maxY
        for _ in 0..<600 {
            _ = step(encounter, x: leg.anchorX - 470, y: roofY + 9, vx: 0)
        }
        XCTAssertEqual(encounter.builder.chunks[encounter.chunkIndex].legState?.phase, .stomped)
        XCTAssertNil(encounter.builder.chunks[encounter.chunkIndex].rootNode.childNode(withName: StampWarningVisuals.nodeName))
        var crushed = false
        for _ in 0..<30 where !crushed {
            crushed = step(encounter, x: leg.anchorX, y: roofY + 9, vx: 0).contains(.giantLegCrushedPlayer)
        }
        XCTAssertTrue(crushed, "a daily stamp stays lethal long after landing")
    }

    /// A runner who keeps moving at a normal pace always meets a fully open face, on either lane.
    /// The runner never stops: the only choice is whether to jump for the catwalk while it is open.
    func testNormallyPacedRunnerAlwaysGetsAnOpenCrossing() throws {
        var crossings = 0
        for city in [GameCity.beijing, .barcelona, .london] {
            for target: CGFloat in [260, 420, 690] {
                for lane in ["lower", "upper"] {
                    let stamp = try XCTUnwrap(findStamp(city: city) { _ in true })
                    let chunk = try XCTUnwrap(legChunk(stamp))
                    let route = try XCTUnwrap(chunk.splitRoute)
                    let roof = chunk.frame
                    let runway = CGRect(x: roof.minX - 20_000, y: roof.minY, width: 20_000, height: roof.height)
                    let runner = PlayerController(startPosition: CGPoint(x: roof.minX - 16_000, y: roof.maxY + 9))
                    runner.endlessPacingEnabled = true
                    for _ in 0..<6_000 where runner.position.x < roof.minX - 700 {
                        runner.advance(dt: 0.05, input: PlayerInput(), solidRects: [runway], isNearTakeoffEdge: false)
                    }
                    XCTAssertGreaterThan(runner.velocity.x, 200)
                    XCTAssertTrue(runner.isOnFloor)
                    var jumped = false, held = 0, crushed = false
                    var crossedOpen = false
                    for _ in 0..<(60 * 20) {
                        let x = runner.position.x
                        runner.splitRoute = stamp.builder.splitRoute(nearX: x)
                        let jump = lane == "upper" && !jumped && route.isOpen && x >= route.deck.minX - 48
                        if jump { jumped = true; held = 8 }
                        held -= 1
                        let previous = runner.hitbox
                        runner.advance(dt: dt, input: PlayerInput(jumpHeld: held > 0, jumpJustPressed: jump),
                                       solidRects: [runway] + chunk.solidRects, isNearTakeoffEdge: false)
                        let events = stamp.builder.update(dt: dt, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                                                          isPlayerDashing: false, cameraLeftX: x - 240, cameraRightX: x + 480,
                                                          previousPickupRect: previous,
                                                          groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil)
                        if events.contains(.giantLegCrushedPlayer) { crushed = true; break }
                        let underFace = runner.hitbox.maxX > roof.midX - StampCycle.crushHalfWidth
                            && runner.hitbox.minX < roof.midX + StampCycle.crushHalfWidth
                        if underFace && route.isOpen { crossedOpen = true }
                        if runner.position.x > roof.maxX - 30 { break }
                    }
                    XCTAssertFalse(crushed, "\(city) \(Int(target)) \(lane) was crushed")
                    XCTAssertGreaterThan(runner.position.x, roof.maxX - 30, "\(city) \(Int(target)) \(lane) never crossed")
                    XCTAssertTrue(crossedOpen, "\(city) \(Int(target)) \(lane) never saw an open face")
                    crossings += 1
                }
            }
        }
        XCTAssertEqual(crossings, 18)
    }

    /// A dash through a closed cycling face is only a smash. If the dash ends while the
    /// runner is still under the face, the stamp must crush, and the next close must too.
    func testDashThroughAClosedStampStillCrushesAfterTheDashEnds() throws {
        let stamp = try XCTUnwrap(findStamp(city: .barcelona) { _ in true })
        let (chunk, route, leg) = try raiseFirstPress(stamp)
        let y = chunk.frame.maxY + GameConfig.playerHeight / 2

        func closeFace() {
            for _ in 0..<600 where route.isOpen || route.lift > 0 {
                _ = step(stamp, x: chunk.frame.minX + 14, y: y, vx: 0)
            }
            XCTAssertFalse(route.isOpen)
            XCTAssertEqual(route.lift, 0)
        }

        closeFace()
        var blocked = 0
        // Longer than a 0.22 s dash, and still inside the closed hold.
        for _ in 0..<20 {
            let events = step(stamp, x: leg.anchorX, y: y, vx: 0, dashing: true)
            if events.contains(.giantLegCrushedPlayer) { blocked += 1 }
            XCTAssertFalse(route.isOpen)
        }
        XCTAssertEqual(blocked, 1, "a dash reports the blocked contact once")
        XCTAssertEqual(stamp.builder.chunks.first { $0.index == chunk.index }?.legState?.crushedPlayer, false)

        var crushedAfterDash = false
        for _ in 0..<8 {
            if step(stamp, x: leg.anchorX, y: y, vx: 0).contains(.giantLegCrushedPlayer) {
                crushedAfterDash = true
                break
            }
        }
        XCTAssertTrue(crushedAfterDash, "standing under the face after the dash must crush")

        // Leave the face, let it lift, and stand under the next close.
        for _ in 0..<600 where !route.isOpen {
            _ = step(stamp, x: chunk.frame.minX + 14, y: y, vx: 0)
        }
        XCTAssertTrue(route.isOpen)
        closeFace()
        var crushedNextClose = false
        for _ in 0..<8 {
            if step(stamp, x: leg.anchorX, y: y, vx: 0).contains(.giantLegCrushedPlayer) {
                crushedNextClose = true
                break
            }
        }
        XCTAssertTrue(crushedNextClose, "the next close must crush again after a blocked contact")
    }
}
