import SpriteKit
import XCTest
@testable import Verge

/// A visible element may leave the screen only by scrolling past the left edge, or by being
/// hit, collected or deliberately withdrawn ahead of the runner. These tests step a real
/// LevelBuilder, with the optional rooftop systems the scene drives alongside it, and fail
/// when anything the runner already passed disappears while still inside the camera.
@MainActor
final class VanishingElementTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60
    /// iPhone 16 Pro landscape viewport in world points, matching GameScene's 320pt-tall view.
    private let viewWidth: CGFloat = 320 * 874 / 402
    private let runnerInset: CGFloat = 64

    /// Nodes kept alive so recycled art can be inspected after its chunk is gone.
    private var retained: [SKNode] = []

    private struct Seen {
        let node: SKNode
        let label: String
        let chunkIndex: Int
    }

    /// Transient cues and effects that are meant to come and go: gesture prompts, warnings,
    /// previews, birds, traffic, projectiles and debris. Everything else must persist.
    private static let transientNames = [
        "pigeonGuide", "trafficVehicle", "boss.projectile", "boss.impact", "dove", "gib", "shard",
        "setPieceSlideCue", "setPieceBrokenLip", "demo_gibs"
    ]

    private func label(_ node: SKNode) -> String {
        var parts: [String] = []
        var current: SKNode? = node
        while let n = current {
            parts.append(n.name ?? String(describing: type(of: n)))
            current = n.parent
        }
        return parts.reversed().joined(separator: "/")
    }

    private func isTransient(_ path: String) -> Bool {
        let lower = path.lowercased()
        return Self.transientNames.contains { lower.contains($0.lowercased()) }
    }

    /// Visible leaves under `root` whose own drawing intersects the camera span.
    private func onScreenLeaves(in root: SKNode, cameraLeft: CGFloat, cameraRight: CGFloat) -> [(SKNode, CGRect)] {
        var out: [(SKNode, CGRect)] = []
        func walk(_ node: SKNode, alpha: CGFloat, path: String) {
            if node.isHidden || alpha * node.alpha < 0.05 { return }
            let here = node.name.map { path + "/" + $0 } ?? path
            if node.children.isEmpty {
                let frame = node.calculateAccumulatedFrame()
                if (frame.width > 0.5 || frame.height > 0.5), frame.maxX >= cameraLeft, frame.minX <= cameraRight,
                   !isTransient(here) {
                    out.append((node, frame))
                }
            }
            for child in node.children { walk(child, alpha: alpha * node.alpha, path: here) }
        }
        walk(root, alpha: 1, path: root.name ?? "root")
        return out
    }

    private func stillDrawn(_ node: SKNode) -> Bool {
        guard node.parent != nil else { return false }
        var current: SKNode? = node
        var alpha: CGFloat = 1
        while let n = current {
            if n.isHidden { return false }
            alpha *= n.alpha
            current = n.parent
        }
        return alpha >= 0.05
    }

    /// Nodes the runner legitimately consumed on this step: pickups, smashed windows,
    /// broken route glass and a claimed stamp imprint.
    private func consumedNodes(in chunks: [SequenceChunk], hitbox: CGRect) -> Set<ObjectIdentifier> {
        var ids = Set<ObjectIdentifier>()
        let reach = hitbox.insetBy(dx: -30, dy: -40)
        for chunk in chunks {
            for pickup in chunk.collectibles where pickup.worldRect.intersects(reach) {
                ids.insert(ObjectIdentifier(pickup.node))
                pickup.node.enumerateChildNodes(withName: "//*") { child, _ in ids.insert(ObjectIdentifier(child)) }
            }
            for window in chunk.windows where window.rect.insetBy(dx: -24, dy: -24).intersects(reach) {
                ids.insert(ObjectIdentifier(window.node))
                window.node.enumerateChildNodes(withName: "//*") { child, _ in ids.insert(ObjectIdentifier(child)) }
            }
            if let route = chunk.splitRoute, route.broken || route.paid {
                for container in [route.glass, route.sign] {
                    ids.insert(ObjectIdentifier(container))
                    container.enumerateChildNodes(withName: "//*") { child, _ in ids.insert(ObjectIdentifier(child)) }
                }
            }
            if chunk.legState?.ink?.phase == .claimed, let imprint = chunk.legState?.ink?.imprintNode {
                ids.insert(ObjectIdentifier(imprint))
                imprint.enumerateChildNodes(withName: "//*") { child, _ in ids.insert(ObjectIdentifier(child)) }
            }
        }
        return ids
    }

    /// One endless run. Returns the number of on-screen leaves checked.
    @discardableResult
    private func runEndless(city: GameCity, seed: UInt64, mode: LevelGenerationMode, seconds: Double,
                            file: StaticString = #filePath, line: UInt = #line) -> Int {
        let world = SKNode(), foreground = SKNode()
        retained += [world, foreground]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        let modifiers = RunModifiers.combine(city: city, theme: .day)
        builder.stampInkEnabled = mode == .endless
        builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: modifiers, mode: mode)

        let runner = PlayerController(startPosition: builder.startingPlayerPosition)
        runner.endlessPacingEnabled = mode == .endless
        runner.addEnergy(1)

        let meeting = OfficeMeeting()
        let story = WorkdayStory()
        story.reset(seed: seed)
        let signature = CitySignatureTraversal()
        signature.reset(city: city, mode: .endless, startX: runner.startX)
        let canopy = CanopyBounceSystem()
        canopy.reset(seed: seed, isDaily: false, city: city, gravityScale: 1, startX: runner.startX)
        let encounter = CityEncounter(defaults: UserDefaults(suiteName: "vanish.\(UUID().uuidString)")!)
        encounter.reset(seed: seed, mode: .endless, startX: runner.startX)

        var seen: [ObjectIdentifier: Seen] = [:]
        var lastFrame: [ObjectIdentifier: CGRect] = [:]
        var checked = 0
        var jumpCooldown = 0
        var falls = 0
        let steps = Int(seconds / dt)

        for step in 0..<steps {
            let cameraLeft = runner.position.x - runnerInset
            let cameraRight = cameraLeft + viewWidth
            let previous = runner.hitbox

            // Simple autopilot: jump at the takeoff lip, and slide now and then so the
            // slide-gated markers (meeting, cast threats) are exercised too.
            var input = PlayerInput()
            let nearEdge = builder.isPlayerNearTakeoffEdge(playerX: runner.position.x, playerBottomY: runner.hitbox.minY)
            if runner.isOnFloor, jumpCooldown == 0, nearEdge || step % 97 == 0 {
                input.jumpJustPressed = true
                input.jumpHeld = true
                jumpCooldown = 14
            } else if !runner.isOnFloor, jumpCooldown > 0 {
                input.jumpHeld = true
            }
            if runner.isOnFloor, step % 211 < 24 { input.slideHeld = true; input.slideJustPressed = step % 211 == 0 }
            jumpCooldown = max(0, jumpCooldown - 1)

            runner.setCityPlatforms(signature.platforms(nearX: runner.position.x))
            runner.splitRoute = builder.splitRoute(nearX: runner.position.x)
            runner.setCanopyPads(canopy.armedPads(speed: runner.velocity.x))
            _ = runner.advance(dt: dt, input: input, solidRects: builder.solidRects(nearX: runner.position.x), isNearTakeoffEdge: nearEdge)
            if runner.isDead {
                // Falling ends the run in the game; here the runner is revived on the next roof
                // so the same generated course keeps scrolling.
                falls += 1
                let nextRoof = builder.chunks.first { $0.frame.minX > runner.position.x - 20 && !$0.solidRects.isEmpty }
                guard let roof = nextRoof, falls < 40 else { break }
                runner.reset(at: CGPoint(x: roof.frame.minX + 40, y: roof.frame.maxY + GameConfig.playerHeight / 2))
                runner.endlessPacingEnabled = mode == .endless
                runner.addEnergy(1)
                continue
            }

            _ = builder.update(dt: dt, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                               isPlayerDashing: runner.isDashing, isPlayerSliding: runner.isSliding,
                               cameraLeftX: cameraLeft, cameraRightX: cameraRight, previousPickupRect: previous,
                               groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil, isPlayerFlying: false)

            // Optional rooftop systems, endless only, in the scene's order. Every 9 seconds a
            // "busy" stretch suspends them, which used to hide or remove art still on screen.
            let busy = (step / 60) % 9 == 8
            if mode == .endless {
            canopy.sync(chunks: builder.chunks, solids: builder.allSolidRects, speed: runner.velocity.x,
                        lastTrainPending: false, cameraRightX: cameraRight, reservedRoofs: [])
            canopy.setSuspended(busy, cameraRightX: cameraRight)
            _ = canopy.collectReward(playerRect: runner.hitbox, previous: previous)
            if busy || runner.isFlying {
                if meeting.invitation != nil { meeting.finish() }
                story.clear(removeMarkers: false)
            } else {
                if !meeting.finished {
                    meeting.plan(chunks: builder.chunks, edge: cameraRight, startX: runner.startX,
                                 nextBossX: builder.nextBossWorldX, reserved: Set(canopy.active.keys))
                    _ = meeting.advance(previous: previous, player: runner.hitbox,
                                        grounded: runner.isOnFloor, sliding: runner.isSliding)
                }
                story.plan(chunks: builder.chunks, edge: cameraRight, playerX: runner.position.x,
                           nextBossX: builder.nextBossWorldX, city: city, reserved: [])
                let actions = WorkdayStory.performedActions(events: [], isSliding: runner.isSliding, isDashing: runner.isDashing)
                _ = story.advance(previous: previous, player: runner.hitbox, grounded: runner.isOnFloor, actions: actions)
            }
            signature.sync(chunks: builder.chunks, cameraRight: cameraRight, runner: runner,
                           nextBossX: builder.nextBossWorldX, reserved: { _ in false }, cameraLeft: cameraLeft)
            _ = signature.update(runner: runner, input: input, cameraRight: cameraRight)
            _ = encounter.update(chunks: builder.chunks, runner: runner, previous: previous, city: city, theme: .day,
                                 camera: cameraLeft...cameraRight, nextBossX: builder.nextBossWorldX,
                                 suspended: busy, reserved: { _ in false })
            }

            // Anything seen last step and already behind the runner must still be drawn
            // unless it has scrolled past the left edge or the runner consumed it.
            let consumed = consumedNodes(in: builder.chunks, hitbox: runner.hitbox.union(previous))
            let liveChunks = Set(builder.chunks.map(\.index))
            for (id, record) in seen {
                guard let frame = lastFrame[id], frame.maxX < previous.minX else { continue }
                checked += 1
                if frame.maxX < cameraLeft { continue } // scrolled past the left edge, free to go
                if consumed.contains(id) { continue }
                if !liveChunks.contains(record.chunkIndex) {
                    XCTFail("\(city) seed \(seed): chunk \(record.chunkIndex) recycled while \(record.label) was on screen at \(frame), camera left \(cameraLeft)", file: file, line: line)
                    seen[id] = nil
                    continue
                }
                if !stillDrawn(record.node) {
                    XCTFail("\(city) seed \(seed): \(record.label) vanished at \(frame) while on screen (camera \(cameraLeft)...\(cameraRight), runner \(runner.position.x))", file: file, line: line)
                    seen[id] = nil
                }
            }

            // Record what is on screen now.
            seen.removeAll(keepingCapacity: true)
            lastFrame.removeAll(keepingCapacity: true)
            for chunk in builder.chunks where chunk.frame.minX < cameraRight + 40 && chunk.frame.maxX > cameraLeft - 40 {
                var leaves = onScreenLeaves(in: chunk.rootNode, cameraLeft: cameraLeft, cameraRight: cameraRight)
                for detached in chunk.detachedNodes where detached.parent != nil {
                    leaves += onScreenLeaves(in: detached, cameraLeft: cameraLeft, cameraRight: cameraRight)
                }
                for (node, frame) in leaves {
                    let id = ObjectIdentifier(node)
                    seen[id] = Seen(node: node, label: "\(chunk.index):" + label(node), chunkIndex: chunk.index)
                    lastFrame[id] = frame
                }
            }
        }
        signature.clear()
        encounter.clear()
        canopy.removeAll()
        meeting.reset()
        story.reset()
        return checked
    }

    func testEndlessElementsStayUntilOffScreenOrConsumed() {
        var total = 0
        for (city, seed) in [(GameCity.shanghai, UInt64(0x5EED)), (.tokyo, 0x70C1), (.barcelona, 0xBA12)] {
            total += runEndless(city: city, seed: seed, mode: .endless, seconds: 45)
        }
        // Daily runs share the level builder, so they get the same check.
        total += runEndless(city: .shanghai, seed: 0x1E6A, mode: .legacy, seconds: 30)
        XCTAssertGreaterThan(total, 10_000, "the runs should have checked a meaningful number of elements")
    }

    func testSpentMarkersStayDrawnUntilTheirRoofScrollsOff() throws {
        // Meeting: skipping the invitation and overflying the envelope end the encounter,
        // but neither marker may disappear while its roof is on screen.
        let roofs = (2...5).map { index -> SequenceChunk in
            let frame = CGRect(x: 1800 + CGFloat(index - 2) * 480, y: 0, width: 400, height: 120)
            return SequenceChunk(type: .roof, index: index, frame: frame, rootNode: SKNode(), solidRects: [frame],
                                 takeoffEdge: TakeoffEdge(x: frame.maxX, y: frame.maxY))
        }
        let meeting = OfficeMeeting()
        meeting.plan(chunks: roofs, edge: 1600, startX: 40, nextBossX: 16000, reserved: [])
        let invite = try XCTUnwrap(meeting.invitation)
        let envelope = try XCTUnwrap(meeting.envelope)
        let past = CGRect(x: invite.point.x + 60, y: 120, width: 10, height: 18)
        XCTAssertEqual(meeting.advance(previous: past, player: past.offsetBy(dx: 10, dy: 0), grounded: true, sliding: false), .skipped)
        XCTAssertTrue(meeting.finished)
        XCTAssertNotNil(invite.node.parent)
        XCTAssertNotNil(envelope.node.parent)
        XCTAssertTrue(meeting.reservedRoofs.isEmpty)
        // The skipped markers ride their chunks; when the level drops a chunk its nodes go too.
        roofs[invite.index - 2].rootNode.removeAllChildren()
        roofs[envelope.index - 2].rootNode.removeAllChildren()
        meeting.reset()
        XCTAssertNil(invite.node.parent)

        // Workday story: a missed first marker and a suspended story keep their markers.
        let story = WorkdayStory()
        story.plan(chunks: roofs, edge: 200, playerX: 0, nextBossX: .infinity, city: .sanFrancisco, reserved: [])
        let first = try XCTUnwrap(story.first)
        let beyond = CGRect(x: first.position.x + 60, y: first.position.y + 2, width: 30, height: 30)
        XCTAssertEqual(story.advance(previous: beyond, player: beyond.offsetBy(dx: 10, dy: 0), grounded: true,
                                     actions: WorkdayStory.performedActions(events: [], isSliding: false, isDashing: false)), .missed)
        XCTAssertNotNil(first.parent)
        story.reset()
        story.plan(chunks: roofs, edge: 200, playerX: 0, nextBossX: .infinity, city: .sanFrancisco, reserved: [])
        let marker = try XCTUnwrap(story.first)
        story.clear(removeMarkers: false)
        XCTAssertNotNil(marker.parent)
        story.clear()
        XCTAssertNil(marker.parent)
    }

    func testCityRouteAndGateStayDrawnUntilLeftOfTheCamera() throws {
        let slab = CGRect(x: 500, y: -100, width: 550, height: 100)
        let chunk = SequenceChunk(type: .roof, index: 2, frame: slab, rootNode: SKNode(),
                                  solidRects: [slab], takeoffEdge: TakeoffEdge(x: slab.maxX, y: 0))
        let runner = PlayerController(startPosition: CGPoint(x: 400, y: GameConfig.playerHeight / 2))
        let signature = CitySignatureTraversal()
        signature.reset(city: .tokyo, mode: .endless, startX: 0)
        signature.sync(chunks: [chunk], cameraRight: 400, runner: runner, nextBossX: .infinity, reserved: { _ in false })
        let offer = try XCTUnwrap(signature.offer)
        // The runner is far past the deck, but the deck is still inside the camera.
        runner.reset(at: CGPoint(x: offer.deck.maxX + 400, y: 9))
        signature.sync(chunks: [chunk], cameraRight: offer.deck.maxX + 700, runner: runner,
                       nextBossX: .infinity, reserved: { _ in false }, cameraLeft: offer.deck.maxX - 40)
        XCTAssertNotNil(signature.offer, "route art stays while any of it is on screen")
        XCTAssertNotNil(offer.root.parent)
        signature.sync(chunks: [chunk], cameraRight: offer.deck.maxX + 900, runner: runner,
                       nextBossX: .infinity, reserved: { _ in false }, cameraLeft: offer.deck.maxX + 200)
        XCTAssertNil(signature.offer)
        XCTAssertNil(offer.root.parent, "route art retires once it is left of the camera")
    }
}
