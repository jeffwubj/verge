import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class TraversalProbeTests: XCTestCase {
    private let dt = 1.0 / 60

    /// Barcelona seed 3 puts a beam and then a box on the roof after the water crossing.
    /// Sliding the beam and hopping the box has to carry the runner onto the next roof.
    func testSlideThenHopAfterTheBarcelonaCrossingStaysCompletable() throws {
        let world = SKNode(), foreground = SKNode()
        let mods = RunModifiers.combine(city: .barcelona, theme: .day)
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: mods.theme.palette)
        builder.reset(theme: mods.theme.palette, seed: 3, modifiers: mods, mode: .endless)
        _ = builder.update(dt: dt, playerPosition: CGPoint(x: 0, y: 900), playerVelocityX: 640,
                           isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 15_000)
        let chunk = try XCTUnwrap(builder.chunks.first {
            $0.index >= 2 && $0.index + 1 < builder.chunks.count &&
            $0.slopeSurface == nil && $0.swimWater == nil && $0.subwaySection == nil &&
            $0.obstacles.contains { $0.kind == .overhead } && $0.obstacles.contains { $0.kind == .low }
        })
        let prev = builder.chunks[chunk.index - 1]
        let following = builder.chunks[chunk.index + 1]
        let start = prev.frame.maxX - 210
        var passed = false
        for lead: CGFloat in [44, 60, 80, 110, 140, 175, 200] where lead < prev.frame.maxX - start {
            for hold in [0, 2, 4, 6, 12] {
                if traverse(prev, chunk, mods, 640, start, lead, hold, stumble: false, following: following) {
                    passed = true
                    break
                }
            }
            if passed { break }
        }
        XCTAssertTrue(passed, "slide then hop on the roof after the Barcelona crossing could not be cleared")
        withExtendedLifetime((world, foreground)) {}
    }

    // Sample each seam independently, starting after the previous action. Require a
    // clean landing before the next takeoff. Moving set pieces need a live update.
    func testOrdinarySeamsAndActions() throws {
        var patterns = Set<EndlessPattern>()
        var trafficCities = Set<GameCity>()
        var checked = 0, recovered = 0
        for (city, weather, speed, seed) in [
            (GameCity.shanghai, GameTheme.day, CGFloat(300), UInt64(4)),
            (.losAngeles, .day, 300, 17), (.beijing, .day, 320, 3), (.beijing, .day, 320, 6), (.beijing, .day, 320, 9),
            (.beijing, .rain, 300, 1), (.beijing, .day, 410, 17), (.newYork, .night, 260, 2),
            (.london, .sunny, 320, 5), (.tokyo, .snow, 420, 6),
            (.bangkok, .day, 640, 1), (.barcelona, .day, 640, 3),
            (.shanghai, .day, 640, 4), (.sanFrancisco, .rain, 420, 3)
        ] {
            let world = SKNode(), foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: weather.palette)
            let mods = RunModifiers.combine(city: city, theme: weather)
            builder.reset(theme: weather.palette, seed: seed, modifiers: mods, mode: .endless)
            // Above the approach band, so building the stretch does not sink a tower under the probe.
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: 0, y: 900), playerVelocityX: speed, isPlayerDashing: false,
                               cameraLeftX: 0, cameraRightX: 15_000)
            for index in builder.chunks.indices where builder.chunks[index].index >= 2 && index > 0 {
                let prev = builder.chunks[index - 1]
                let chunk = builder.chunks[index]
                let following = index + 1 < builder.chunks.count ? builder.chunks[index + 1] : nil
                guard [.roof, .hallway].contains(chunk.type), prev.type != .collapse else { continue }
                if prev.citySetPiece?.isTerrainTheatre == true || chunk.citySetPiece?.isTerrainTheatre == true { continue }
                // Start beyond the raised reward platform. On traffic roofs the
                // vehicles themselves are the runway, right up to the edge.
                let isStep = builder.endlessPlanRecords[prev.index]?.planned == .stepUpReward
                let lastPlatform = isStep ? prev.solidRects.last?.maxX : nil
                let start = max(prev.frame.maxX - 210, (prev.obstacles.map(\.rect.maxX).max() ?? prev.frame.minX) + 10,
                                lastPlatform.map { $0 + 30 } ?? prev.frame.minX)
                let gap = chunk.frame.minX - prev.frame.maxX
                let rise = chunk.frame.maxY - prev.frame.maxY
                let record = try XCTUnwrap(builder.endlessPlanRecords[chunk.index])
                if let pattern = record.planned { patterns.insert(pattern) }
                let label = "\(city) \(weather) \(speed) seed \(seed) #\(chunk.index) \(record.builtToken) from \(prev.type) gap \(gap) rise \(rise) width \(chunk.frame.width) runway \(prev.frame.maxX-start)"
                let stumble = city == .shanghai && speed == 300
                if stumble { recovered += 1 }
                checked += 1
                var passed = false
                for lead: CGFloat in [44, 60, 80, 110, 140, 175, 200] where lead < prev.frame.maxX - start {
                    for hold in [0, 2, 4, 6, 12] {
                        if traverse(prev, chunk, mods, speed, start, lead, hold, stumble: stumble, following: following) { passed = true; break }
                    }
                    if passed { break }
                }
                XCTAssertTrue(passed, label)
                if passed && chunk.isTrafficOverpass { trafficCities.insert(city) }
            }
            withExtendedLifetime((world, foreground)) {}
        }
        print("Checked \(checked) generated seams including \(recovered) after a stumble")
        for expected: EndlessPattern in [.hopSlide, .slideHop, .trafficJam, .stepUpReward, .lowHallway, .hutongHops] {
            XCTAssertTrue(patterns.contains(expected), "Missing \(expected)")
        }
        XCTAssertEqual(trafficCities, Set(GameCity.allCases))
        XCTAssertGreaterThan(recovered, 0)
    }

    private func traverse(_ prev: SequenceChunk, _ chunk: SequenceChunk, _ mods: RunModifiers, _ speed: CGFloat,
                          _ start: CGFloat, _ lead: CGFloat, _ hold: Int, stumble: Bool,
                          following: SequenceChunk? = nil) -> Bool {
        let player = runner(at: prev.frame.maxY, mods: mods, speed: speed)
        if stumble { player.applyObstacleClip(kind: .low) }
        let speed = player.velocity.x
        let dx = player.position.x - start
        let solids = (prev.solidRects + chunk.solidRects).map { $0.offsetBy(dx: dx, dy: 0) }
        // A nil hold requests a slide, zero a tap, positive values a held jump in frames.
        var actions: [(x: CGFloat, hold: Int?)] = [(prev.frame.maxX - lead, hold)]
        let ordered = chunk.obstacles.sorted(by: { $0.rect.minX < $1.rect.minX })
        for (offset, o) in ordered.enumerated() {
            var actionX = o.rect.minX - 8 - speed * (o.kind == .low ? 0.21 : 0.08)
            // A hop planned from the box can land while the runner is still under the beam.
            // The jump is spent there, and the box is hit. Hop only after the beam ends.
            if o.kind == .low, offset > 0, ordered[offset - 1].kind == .overhead {
                actionX = max(actionX, ordered[offset - 1].rect.maxX + 4)
            }
            actions.append((actionX, o.kind == .low ? 0 : nil))
        }
        if chunk.type == .roof && chunk.solidRects.count == 2 {
            actions.append((chunk.solidRects[1].minX - 8 - speed * 0.20, 2))
        }
        var slideUntil: CGFloat = -.infinity
        var remaining = 0
        for _ in 0..<400 {
            let x = player.position.x - dx
            var input = PlayerInput()
            if let action = actions.first, x >= action.x, player.isOnFloor {
                actions.removeFirst()
                if let frames = action.hold {
                    input.jumpJustPressed = true
                    remaining = frames
                } else {
                    input.slideJustPressed = true
                    slideUntil = chunk.obstacles.filter { $0.kind == .overhead }.map(\.rect.maxX).max()! + 8
                }
            }
            input.slideHeld = x < slideUntil
            input.jumpHeld = remaining > 0
            remaining -= 1
            let events = player.advance(dt: dt, input: input, solidRects: solids, isNearTakeoffEdge: false)
            if player.isDead || events.contains(.shieldSaved) || player.doubleJumpCounter > 0 { return false }
            let box = player.hitbox.offsetBy(dx: -dx, dy: 0)
            for o in chunk.obstacles where box.intersects(o.rect) { return false }
            if box.midX >= chunk.frame.maxX - 40 {
                guard actions.isEmpty else { return false }
                // A hop that clears the last box can still be in the air at the lip.
                // That is a clear if the same jump lands on the next roof.
                if !player.isOnFloor, let following, hopCarriesPastTheLip(chunk) {
                    return landsOn(following, after: chunk, player: player, dx: dx, solids: solids + following.solidRects.map { $0.offsetBy(dx: dx, dy: 0) })
                }
                guard abs(box.minY - chunk.frame.maxY) < 5 else { return false }
                if player.isOnFloor { return true }
                // A 2pt step down between cars can briefly clear isOnFloor at this exact
                // sample. Require a real ground jump from the seam, without an air jump.
                guard chunk.type == .roof, chunk.solidRects.first?.maxY != chunk.frame.maxY else { return false }
                let jump = player.advance(dt: dt, input: PlayerInput(jumpJustPressed: true),
                                          solidRects: solids, isNearTakeoffEdge: false)
                return jump.contains(.jumped(isDouble: false, isPerfect: false)) && !player.isDead
            }
        }
        return false
    }

    /// True when a box sits close enough to the lip that the hop over it is still in the air at the edge.
    private func hopCarriesPastTheLip(_ chunk: SequenceChunk) -> Bool {
        let ordered = chunk.obstacles.sorted { $0.rect.minX < $1.rect.minX }
        guard let box = ordered.last, box.kind == .low, ordered.dropLast().last?.kind == .overhead else { return false }
        return chunk.frame.maxX - box.rect.maxX < 160
    }

    /// Continues a hop that left the roof in the air. Success is a landing on the next roof.
    private func landsOn(_ next: SequenceChunk, after chunk: SequenceChunk, player: PlayerController,
                         dx: CGFloat, solids: [CGRect]) -> Bool {
        for _ in 0..<180 {
            let events = player.advance(dt: dt, input: PlayerInput(), solidRects: solids, isNearTakeoffEdge: false)
            if player.isDead || events.contains(.shieldSaved) { return false }
            let box = player.hitbox.offsetBy(dx: -dx, dy: 0)
            for o in next.obstacles where box.intersects(o.rect) { return false }
            for o in chunk.obstacles where box.intersects(o.rect) { return false }
            if player.isOnFloor, box.midX > next.frame.minX + 8, abs(box.minY - next.frame.maxY) < 6 {
                return true
            }
        }
        return false
    }

    private func runner(at top: CGFloat, mods: RunModifiers, speed: CGFloat) -> PlayerController {
        let player = PlayerController()
        player.modifiers = mods
        player.reset(at: CGPoint(x: 0, y: top + GameConfig.playerHeight / 2))
        let floor = [CGRect(x: -50, y: -500, width: 500_000, height: top + 500)]
        // Accelerate on a private runway, then translate the real geometry to
        // the runner. Perfect boosts are used only during this warmup.
        for _ in 0..<4_000 {
            if player.velocity.x >= speed { break }
            let boost = player.isOnFloor && speed - player.velocity.x > 30
            player.advance(dt: 0.05, input: PlayerInput(jumpJustPressed: boost), solidRects: floor, isNearTakeoffEdge: boost)
        }
        XCTAssertEqual(player.velocity.x, speed, accuracy: 1)
        player.endlessPacingEnabled = true
        player.addEnergy(-1)
        return player
    }

    func testCollapseExit() throws {
        let world = SKNode(), foreground = SKNode()
        defer { withExtendedLifetime((world, foreground)) {} }
        let mods = RunModifiers.combine(city: .shanghai, theme: .day)
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: mods.theme.palette)
        builder.reset(theme: mods.theme.palette, seed: 4, modifiers: mods, mode: .endless)
        // High enough that building the stretch does not start a tower before the runner is placed.
        _ = builder.update(dt: dt, playerPosition: CGPoint(x: 0, y: 900), playerVelocityX: 300, isPlayerDashing: false,
                           cameraLeftX: 0, cameraRightX: 45_000)
        let roof = try XCTUnwrap(builder.chunks.first { $0.type == .collapse })
        let next = builder.chunks[roof.index + 1]
        let player = runner(at: roof.frame.maxY, mods: mods, speed: 300)
        let dx = player.position.x - roof.frame.minX
        var jumped = false
        for _ in 0..<240 {
            let x = player.position.x - dx
            let jump = !jumped && x >= roof.frame.maxX - 48
            let events = player.advance(dt: dt, input: PlayerInput(jumpHeld: true, jumpJustPressed: jump),
                                        solidRects: builder.solidRects(nearX: x).map { $0.offsetBy(dx: dx, dy: 0) },
                                        isNearTakeoffEdge: false)
            if jump {
                XCTAssertTrue(events.contains(.jumped(isDouble: false, isPerfect: false)))
                // Contact starts the sink. By the lip the roof has already dropped.
                XCTAssertLessThan(roof.frame.maxY, roof.baseFrame.maxY)
                jumped = true
            }
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: player.position.x - dx, y: player.position.y),
                               playerVelocityX: player.velocity.x, isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 15_000,
                               groundedFeetY: player.isOnFloor ? player.hitbox.minY : nil)
            if player.isOnFloor,
               let shift = builder.supportShift(playerX: player.position.x - dx, feetY: player.hitbox.minY) {
                player.rideSupport(deltaY: shift)
            }
            if player.isDead || player.doubleJumpCounter > 0 { break }
            if x > next.frame.minX && player.isOnFloor { break }
        }
        XCTAssertTrue(jumped && !player.isDead && player.isOnFloor && player.doubleJumpCounter == 0)
        XCTAssertGreaterThan(player.position.x - dx, next.frame.minX)
        let landingBox = player.hitbox.offsetBy(dx: -dx, dy: 0)
        let landingSurfaces = next.solidRects.filter { $0.minX < landingBox.maxX && $0.maxX > landingBox.minX }
        XCTAssertTrue(landingSurfaces.contains { abs($0.maxY - player.hitbox.minY) < 0.1 })
        XCTAssertGreaterThanOrEqual(player.hitbox.minY, next.frame.maxY - 0.1)
    }
}
