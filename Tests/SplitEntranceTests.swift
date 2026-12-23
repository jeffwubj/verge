import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class SplitEntranceTests: XCTestCase {
    #if DEBUG
    func testOfficeThroughFirstRoof() throws {
        for fps in [30, 60, 120] {
            for (width, inset) in [(428, 0), (696, 46)] {
                let hud = HUDState(phase: .menu, selectedTheme: .day, selectedCity: .tokyo)
                hud.runMode = .endless
                let scene = GameScene(hud: hud)
                scene.resize(to: CGSize(width: width, height: 320), safeAreaInsets: UIEdgeInsets(top: 0, left: CGFloat(inset), bottom: 0, right: CGFloat(inset)))
                for delay in [-1, 0, 100, 200] {
                    scene.startRun()
                    let player = scene.routeRunner
                    let office = scene.routeChunks[0], roof = scene.routeChunks[1]
                    let route = try XCTUnwrap(roof.splitRoute)
                    XCTAssertEqual(roof.obstacles.map(\.kind), [.low, .overhead])
                    let upper = delay >= 0
                    var targets = office.obstacles.map { ($0.rect.minX - 42, 0.04) }
                    targets.append((office.frame.maxX - 12, 0.14))
                    if !upper { targets.append((roof.obstacles[0].rect.minX - 42, 0.04)) }
                    var reachedPaint: Double?
                    var recognizer = TouchGestureRecognizer()
                    var release: Double?, firstSeen: Double?, pressed: Double?
                    var onDeck = false, slid = false
                    var rewardClaims = 0
                    var shots: [CGFloat] = fps == 60 && delay == 100 ? [760, 972, 1170, 1440] : []
                    let label = "office fps=\(fps) width=\(width) delay=\(delay)ms"
                    for frame in 1...fps*14 {
                        let t = Double(frame) / Double(fps)
                        let x = player.position.x
                        if upper && x >= route.entry.minX && reachedPaint == nil {
                            reachedPaint = t
                        }
                        if let reachedPaint, pressed == nil, t - reachedPaint >= Double(delay) / 1000 - 0.0001 {
                            targets.append((x, 0.32))
                        }
                        if let target = targets.first, x >= target.0 {
                            _ = recognizer.touchBegan(id: 1, location: .zero, time: t)
                            release = t + target.1
                            targets.removeFirst()
                            if targets.isEmpty && (!upper || reachedPaint != nil) { pressed = t }
                        }
                        var actions = recognizer.commitPendingJumps(now: t)
                        if let end = release, t >= end {
                            actions += recognizer.touchEnded(id: 1, time: t, cancelled: false)
                            release = nil
                        }
                        for action in actions {
                            if case .jumpPressed = action { scene.setJumpPressed(true) }
                            if case .jumpReleased = action { scene.setJumpPressed(false) }
                        }
                        if !upper, !slid, x >= roof.obstacles[1].rect.minX - 36 {
                            scene.triggerSwipeSlide()
                            slid = true
                        }
                        let wasPaid = route.paid
                        scene.update(t)
                        if !wasPaid && route.paid {
                            rewardClaims += 1
                            XCTAssertTrue(player.isOnFloor, label)
                            XCTAssertEqual(player.hitbox.minY, upper ? route.deck.maxY : roof.frame.maxY, accuracy: 0.1, label)
                            if !upper {
                                XCTAssertNotNil(route.perks, label)
                                XCTAssertTrue(player.isSliding, label)
                            }
                        }
                        if let shot = shots.first, x >= shot, let camera = scene.camera {
                            shots.removeFirst()
                            let view = SKView(frame: CGRect(origin: .zero, size: scene.size))
                            let frame = CGRect(x: camera.position.x - scene.size.width / 2,
                                               y: camera.position.y - scene.size.height / 2,
                                               width: scene.size.width, height: scene.size.height)
                            if let texture = view.texture(from: scene, crop: frame) {
                                let image = UIImage(cgImage: texture.cgImage())
                                let attachment = XCTAttachment(image: image)
                                attachment.name = "office-\(width)-\(Int(shot))"
                                attachment.lifetime = .keepAlways
                                add(attachment)
                            }
                        }
                        if !route.instruction.isHidden, let camera = scene.camera {
                            firstSeen = firstSeen ?? t
                            let rect = route.instruction.calculateAccumulatedFrame()
                            XCTAssertGreaterThan(rect.minX, player.hitbox.maxX, label)
                            XCTAssertLessThan(rect.maxX, camera.position.x + CGFloat(width) * camera.xScale / 2, label)
                            XCTAssertLessThan(rect.maxY - camera.position.y, 75, label)
                        }
                        if player.isOnFloor && player.hitbox.minY == route.deck.maxY { onDeck = true }
                        if player.isDead || player.position.x > roof.frame.maxX - 40 { break }
                    }
                    print(label, "lead", (pressed ?? 0) - (firstSeen ?? 0), "speed", player.velocity.x, "x", player.position.x, "hits", (office.obstacles + roof.obstacles).map(\.triggered))
                    XCTAssertGreaterThan(try XCTUnwrap(pressed) - (try XCTUnwrap(firstSeen)), 1.25, label)
                    XCTAssertTrue((office.obstacles + roof.obstacles).allSatisfy { !$0.triggered }, label)
                    XCTAssertEqual(onDeck, upper, label)
                    XCTAssertEqual(rewardClaims, 1, label)
                    XCTAssertTrue(roof.obstacles[1].clearedRewarded, label)
                    XCTAssertGreaterThan(player.position.x, roof.frame.maxX - 40, label)
                    XCTAssertEqual(player.hitbox.minY, roof.frame.maxY, accuracy: 0.1, label)
                }
            }
        }
    }
    #endif

    func testTextFreeRoutesDoNotCatchPassiveArrivals() {
        let roof = CGRect(x: 0, y: 0, width: 816, height: 140)
        for kind in SplitRoute.Kind.allCases where kind != .stamp {
            let root = SKNode()
            let route = SplitRoute(kind: kind, roof: roof, id: 4, root: root)
            func hasLabel(_ node: SKNode) -> Bool {
                node is SKLabelNode || node.children.contains(where: hasLabel)
            }
            XCTAssertFalse(hasLabel(root))
            let player = PlayerController(startPosition: CGPoint(x: route.deck.minX, y: route.deck.maxY + 40))
            player.splitRoute = route
            for _ in 0..<60 {
                player.advance(dt: 1/60, input: PlayerInput(), solidRects: [roof], isNearTakeoffEdge: false)
                XCTAssertNotEqual(player.hitbox.minY, route.deck.maxY)
            }
            XCTAssertEqual(player.hitbox.minY, roof.maxY)
            XCTAssertFalse(route.launched)
        }
    }

    func testGeneratedEntrancesAfterGap() throws {
        for speed: CGFloat in [260, 410] {
            var kinds = Set<SplitRoute.Kind>()
            // Collapse exits now leave from a sunk lip, which shifts later roofs.
            // Twelve seeds can miss one entrance kind; keep sampling until every kind appears.
            for seed in UInt64(1)...24 where kinds.count < 5 {
            let world = SKNode(), foreground = SKNode()
            defer { withExtendedLifetime((world, foreground)) {} }
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
            let mods = RunModifiers.combine(city: .tokyo, theme: .day)
            builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .endless)
            _ = builder.update(dt: 1/60, playerPosition: .zero, playerVelocityX: speed, isPlayerDashing: false,
                               cameraLeftX: 0, cameraRightX: 24_000)
            for (prev, chunk) in zip(builder.chunks, builder.chunks.dropFirst()) where chunk.index > 1 {
                guard let route = chunk.splitRoute, route.kind != .stamp, route.deck.width <= 1_000, let obstacle = chunk.obstacles.first,
                      kinds.insert(route.kind).inserted else { continue }
                for fps in [30, 60, 120] {
                    for delay in [-1, 0, 50, 100, 150, 200] {
                        let label = "\(route.kind) #\(chunk.index) speed=\(speed) fps=\(fps) delay=\(delay)ms"
                        let runner = PlayerController()
                        runner.modifiers = mods
                        runner.reset(at: CGPoint(x: 0, y: prev.frame.maxY + 9))
                        let floor = [CGRect(x: -10, y: -500, width: 500_000, height: prev.frame.maxY + 500)]
                        for _ in 0..<4000 {
                            if runner.velocity.x >= speed { break }
                            let boost = runner.isOnFloor && speed - runner.velocity.x > 30
                            runner.advance(dt: 0.05, input: PlayerInput(jumpJustPressed: boost), solidRects: floor, isNearTakeoffEdge: boost)
                        }
                        XCTAssertEqual(runner.velocity.x, speed, accuracy: 1)
                        runner.endlessPacingEnabled = true
                        runner.addEnergy(1)
                        let dx = runner.position.x - (prev.frame.maxX - 100)
                        let solids = (prev.solidRects + chunk.solidRects).map { $0.offsetBy(dx: dx, dy: 0) }
                        let split = SplitRoute(kind: route.kind, roof: chunk.frame.offsetBy(dx: dx, dy: 0), id: chunk.index, root: SKNode())
                        let dt = 1.0 / Double(fps)
                        var jumped = false, acted = false, second = false, landed = false, hit = false
                        var hold = 0.0, slide = 0.0, payouts = 0
                        let upper = delay >= 0
                        for _ in 0..<fps*6 {
                            let x = runner.position.x
                            if x >= split.roof.minX { runner.splitRoute = split }
                            var input = PlayerInput()
                            if !jumped && x >= prev.frame.maxX + dx - 32 {
                                jumped = true
                                input.jumpJustPressed = true
                                hold = 0.11
                            }
                            // Simulate gesture recognition after finger-down, including the slide tail.
                            let lag = route.kind == .canopy || route.kind == .vent ? 0.05 : TouchGestureRecognizer.jumpCommitDelay
                            let press = split.entry.minX + speed * (Double(delay) / 1000 + lag)
                            if upper && !acted && x >= press {
                                acted = true
                                if route.kind == .canopy {
                                    input.slideJustPressed = true
                                    slide = GameConfig.slideDuration
                                } else {
                                    input.jumpJustPressed = true
                                    hold = route.kind == .vent ? 0 : 0.30
                                }
                            }
                            if upper && !second && x >= split.panel.minX - speed * (0.33 - Double(delay) / 1000) {
                                second = true
                                if route.kind == .skylight {
                                    input.slideJustPressed = true
                                    slide = GameConfig.slideDuration
                                } else if route.kind == .wall { input.dashJustPressed = true }
                            }
                            if !upper && !acted && x >= obstacle.rect.minX + dx - speed * 0.15 {
                                acted = true
                                if obstacle.kind == .low { input.jumpJustPressed = true }
                                else { input.slideJustPressed = true; slide = GameConfig.slideDuration }
                            }
                            input.jumpHeld = hold > 0
                            input.slideHeld = slide > 0
                            hold -= dt
                            slide -= dt
                            let previous = runner.hitbox
                            runner.advance(dt: dt, input: input, solidRects: solids, isNearTakeoffEdge: false)
                            let feet = runner.isOnFloor ? runner.hitbox.minY : nil
                            if feet == split.deck.maxY { landed = true }
                            let events = split.update(rect: runner.hitbox, previous: previous, feet: feet, dashing: runner.isDashing)
                            for event in events { if case .collectibleCollected = event { payouts += 1 } }
                            hit = hit || events.contains(.routeWallHit) || runner.hitbox.intersects(obstacle.rect.offsetBy(dx: dx, dy: 0))
                            if runner.isDead || runner.position.x >= split.roof.maxX - 40 { break }
                        }
                        XCTAssertTrue(!hit && !runner.isDead && runner.position.x >= split.roof.maxX - 40 && runner.hitbox.minY == split.roof.maxY && payouts == (upper ? 1 : 0) && landed == upper,
                                      "\(label) hit=\(hit) x=\(runner.position.x - split.roof.minX) y=\(runner.hitbox.minY - split.roof.maxY) launched=\(split.launched) landed=\(landed) payouts=\(payouts)")
                    }
                }
            }
            }
            XCTAssertEqual(kinds.count, 5, "all entrance kinds should be covered across seeds at \(speed) pt/s; got \(kinds)")
        }
    }
}
