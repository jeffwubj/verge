import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CityEncounterTests: XCTestCase {
    private let runway = [CGRect(x: -100, y: -100, width: 60_000, height: 100)]

    private func runner() -> PlayerController {
        let runner = PlayerController(startPosition: CGPoint(x: 0, y: 9))
        runner.endlessPacingEnabled = true
        runner.addEnergy(1)
        return runner
    }

    func testWeightsAndCues() {
        let tunnel = CityEncounter.Kind.tunnel, courier = CityEncounter.Kind.courier
        XCTAssertGreaterThan(tunnel.weight(city: .london, theme: .rain, recent: nil),
                             tunnel.weight(city: .london, theme: .sunny, recent: nil))
        XCTAssertGreaterThan(courier.weight(city: .sanFrancisco, theme: .day, recent: nil),
                             courier.weight(city: .tokyo, theme: .day, recent: nil))
        for kind in CityEncounter.Kind.allCases {
            for city in GameCity.allCases {
                for theme in GameTheme.allCases {
                    XCTAssertLessThan(kind.weight(city: city, theme: theme, recent: kind),
                                      kind.weight(city: city, theme: theme, recent: nil))
                }
            }
            for language in AppLanguage.allCases {
                XCTAssertTrue(kind.cue.text(for: language).hasPrefix(kind == .tunnel ? "↓" : "→"))
            }
        }
    }

    func testHistoryChangesOddsWithoutChangingTheRoof() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let player = runner()
        while player.position.x < 4020 {
            player.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
        }
        let slab = CGRect(x: 4800, y: -100, width: 384, height: 100)
        let chunk = SequenceChunk(type: .billboard, index: 10, frame: slab, rootNode: SKNode(),
                                  solidRects: [slab], takeoffEdge: TakeoffEdge(x: slab.maxX, y: 0))
        func replay(after last: CityEncounter.Kind) -> [CityEncounter.Kind] {
            defaults.set(last.rawValue, forKey: CityEncounter.historyKey)
            let gate = CityEncounter(defaults: defaults)
            defer { gate.clear() }
            return (UInt64(1)...64).compactMap { seed in
                gate.reset(seed: seed, mode: .endless, startX: 0)
                _ = gate.update(chunks: [chunk], runner: player, previous: player.hitbox, city: .shanghai,
                                theme: .rain, camera: 3800...4550, nextBossX: .infinity,
                                suspended: false, reserved: { _ in false })
                XCTAssertEqual(gate.index, chunk.index)
                XCTAssertEqual(chunk.solidRects, [slab])
                return gate.kind
            }
        }
        let afterTunnel = replay(after: .tunnel)
        XCTAssertEqual(afterTunnel, replay(after: .tunnel))
        XCTAssertLessThan(afterTunnel.filter { $0 == .tunnel }.count, replay(after: .courier).filter { $0 == .tunnel }.count)
    }

    func testActionsMissRecyclingAndDailyIsolation() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let gate = CityEncounter(defaults: defaults)
        let floor = CGRect(x: 4800, y: -100, width: 480, height: 100)
        let chunks = [0, 1].map { i in
            let slab = floor.offsetBy(dx: CGFloat(i) * 600, dy: 0)
            return SequenceChunk(type: .roof, index: 10 + i, frame: slab, rootNode: SKNode(),
                                 solidRects: [slab], takeoffEdge: TakeoffEdge(x: slab.maxX, y: 0))
        }
        for fps in [30, 60, 120] {
            for take in [false, true] {
                var covered = Set<CityEncounter.Kind>()
                for seed in UInt64(1)...20 where covered.count < 2 {
                    let player = runner()
                    gate.reset(seed: seed, mode: .endless, startX: 0)
                    func tick(_ previous: CGRect, reserved: Bool = false, busy: Bool = false, boss: CGFloat = .infinity) -> Int? {
                        let x = player.position.x
                        return gate.update(chunks: chunks, runner: player, previous: previous,
                                           city: .shanghai, theme: .rain, camera: (x - 180)...(x + 530),
                                           nextBossX: boss, suspended: busy, reserved: { _ in reserved })
                    }
                    while player.position.x < 4020 {
                        player.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
                        if player.distanceMeters < 400 { _ = tick(player.hitbox); XCTAssertNil(gate.index) }
                    }
                    _ = tick(player.hitbox, reserved: true)
                    _ = tick(player.hitbox, busy: true)
                    _ = tick(player.hitbox, boss: 5400)
                    XCTAssertNil(gate.index)
                    let prior = defaults.string(forKey: CityEncounter.historyKey)
                    _ = tick(player.hitbox)
                    let kind = try XCTUnwrap(gate.kind)
                    XCTAssertEqual(defaults.string(forKey: CityEncounter.historyKey), prior)
                    covered.insert(kind)
                    var bonuses = [Int](), acted = false
                    for _ in 0..<(fps * 8) where player.position.x < 5400 {
                        var input = PlayerInput()
                        if take && !acted && player.position.x >= floor.midX - 64 {
                            input.slideJustPressed = kind == .tunnel
                            input.dashJustPressed = kind == .courier
                            acted = true
                        }
                        let previous = player.hitbox
                        player.advance(dt: 1 / Double(fps), input: input, solidRects: runway, isNearTakeoffEdge: false)
                        if let value = tick(previous) { bonuses.append(value) }
                    }
                    XCTAssertEqual(bonuses, take ? [kind == .tunnel ? 45 : 75] : [])
                    XCTAssertFalse(player.isDead)
                    XCTAssertNil(gate.index)
                    XCTAssertTrue(chunks[0].rootNode.children.isEmpty)
                    XCTAssertEqual(defaults.string(forKey: CityEncounter.historyKey), kind.rawValue)
                    gate.reset(seed: seed, mode: .endless, startX: 0)
                    let next = runner()
                    while next.position.x < 4020 {
                        next.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
                    }
                    func offer() {
                        _ = gate.update(chunks: chunks, runner: next, previous: next.hitbox, city: .london,
                                        theme: .rain, camera: 3800...4550, nextBossX: .infinity,
                                        suspended: false, reserved: { _ in false })
                    }
                    offer()
                    XCTAssertNotNil(gate.index)
                    gate.reset(seed: seed, mode: .daily(dateKey: "2026-04-12"), startX: 0)
                    offer()
                    XCTAssertNil(gate.index)
                    XCTAssertTrue(chunks[0].rootNode.children.isEmpty)
                    XCTAssertEqual(defaults.string(forKey: CityEncounter.historyKey), kind.rawValue)
                }
                XCTAssertEqual(covered.count, 2)
            }
        }
    }

    // Replay the real generator and roof reservations with a flat, invulnerable pacing runway.
    func testLongRunOffers() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var totals = [Int](), counts = [CityEncounter.Kind: Int]()
        for city in GameCity.allCases {
            for theme in GameTheme.allCases {
                autoreleasepool {
                    let seed = UInt64(totals.count + 1)
                    let world = SKNode(), front = SKNode()
                    let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: theme.palette)
                    let mods = RunModifiers.combine(city: city, theme: theme)
                    builder.stampInkEnabled = true
                    builder.reset(theme: theme.palette, seed: seed, modifiers: mods, mode: .endless)
                    let gate = CityEncounter(defaults: defaults), player = runner()
                    player.modifiers = mods
                    var rails = Set<Int>()
                    let canopies = CanopyBounceSystem(), birds = RooftopPigeonGuide()
                    canopies.reset(seed: seed, isDaily: false, city: city, gravityScale: mods.gravityScale, startX: 0)
                    birds.reset(seed: seed, endless: true, worldLayer: world)
                    gate.reset(seed: seed, mode: .endless, startX: 0)
                    var seen = Set<Int>(), lastEnd: CGFloat = 0
                    for _ in 0..<3500 where player.distanceMeters < 4000 {
                        let previous = player.hitbox
                        player.advance(dt: 0.05, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
                        let x = player.position.x, speed = player.velocity.x, edge = x + 530
                        _ = builder.update(dt: 0.05, playerPosition: player.position, playerVelocityX: speed,
                                           isPlayerDashing: false, cameraLeftX: x - 180, cameraRightX: edge)
                        let chunks = builder.chunks
                        canopies.sync(chunks: chunks, solids: builder.allSolidRects, speed: speed,
                                      lastTrainPending: x < 11600, cameraRightX: edge)
                        var frame = RooftopPigeonFrame(dt: 0.05, playerRect: player.hitbox, playerX: x, playerSpeed: speed,
                                                      isPlayerOnFloor: true, distanceMeters: player.distanceMeters,
                                                      chunks: chunks.map { PigeonChunkSnapshot(chunk: $0) },
                                                      nextBossWorldX: builder.nextBossWorldX, attentionBusy: false, cameraLeftX: x - 180)
                        frame.cameraRightX = edge
                        var reserved = Set(canopies.active.keys)
                        if let index = gate.index { reserved.insert(index) }
                        _ = birds.update(frame, reservedRoofs: reserved)
                        _ = gate.update(chunks: chunks, runner: player, previous: previous, city: city, theme: theme,
                                        camera: (x - 180)...edge, nextBossX: builder.nextBossWorldX,
                                        suspended: (9000...11600).contains(x),
                                        reserved: { canopies.active[$0] != nil || birds.activeChunkIndex == $0 || rails.contains($0) })
                        rails = Set(chunks.filter { $0.isCrane && $0.index != gate.reservedCrane }.map(\.index))
                        guard let index = gate.index, let kind = gate.kind,
                              let chunk = chunks.first(where: { $0.index == index }) else { continue }
                        XCTAssertFalse(rails.contains(index))
                        XCTAssertNil(canopies.active[index])
                        XCTAssertNotEqual(birds.activeChunkIndex, index)
                        guard seen.insert(index).inserted else { continue }
                        XCTAssertNil(chunk.splitRoute)
                        XCTAssertTrue(chunk.type == .roof || chunk.type == .billboard || chunk.isCrane)
                        XCTAssertTrue(chunk.obstacles.isEmpty)
                        XCTAssertGreaterThanOrEqual(player.distanceMeters, 400)
                        XCTAssertTrue(chunk.frame.maxX < 9000 || chunk.frame.minX > 11000)
                        if lastEnd > 0 { XCTAssertGreaterThanOrEqual(chunk.frame.minX - lastEnd, 5200) }
                        lastEnd = chunk.frame.maxX
                        counts[kind, default: 0] += 1
                    }
                    XCTAssertGreaterThanOrEqual(player.distanceMeters, 4000)
                    totals.append(seen.count)
                    withExtendedLifetime((world, front)) {}
                }
            }
        }
        print("CITY ENCOUNTERS 4000m min/median/max", totals.min()!, totals.sorted()[totals.count / 2], totals.max()!, counts, totals)
        XCTAssertGreaterThanOrEqual(totals.sorted()[totals.count / 2], 2)
        for kind in CityEncounter.Kind.allCases { XCTAssertGreaterThan(counts[kind, default: 0], 0) }
    }
}
