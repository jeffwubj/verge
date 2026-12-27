import SpriteKit
import XCTest
@testable import Verge

/// Endless tower collapse: spacing, triggers, water exclusions, late falls, and reproducibility.
@MainActor
final class TowerCollapseTests: XCTestCase {
    private var retained: [SKNode] = []

    private static let cities: [GameCity] = [
        .newYork, .losAngeles, .sanFrancisco, .tokyo, .london, .barcelona, .beijing, .shanghai, .bangkok
    ]

    /// Builds a stretch with the runner kept above every roof, so no tower starts on its own.
    private func build(city: GameCity, seed: UInt64, theme: GameTheme = .day, mode: LevelGenerationMode = .endless, untilX: CGFloat) -> LevelBuilder {
        let world = SKNode(), front = SKNode()
        retained.append(contentsOf: [world, front])
        let palette = theme.palette
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: palette)
        builder.reset(theme: palette, seed: seed, modifiers: .combine(city: city, theme: theme), mode: mode)
        var probe: CGFloat = 0
        while probe < untilX {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 900), playerVelocityX: 360,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            probe += 280
        }
        return builder
    }

    private func towers(_ builder: LevelBuilder) -> [SequenceChunk] {
        builder.chunks.filter { $0.collapseState != nil }
    }

    private func meters(_ chunk: SequenceChunk) -> Int {
        max(0, Int((chunk.baseFrame.minX / 10).rounded()))
    }

    func testEveryCityMeetsATowerInTheFirstTwelveHundredMeters() {
        for city in Self.cities {
            for seed in [UInt64(1), 4, 11] {
                let builder = build(city: city, seed: seed, untilX: 14_000)
                let first = towers(builder).map(meters).min()
                XCTAssertNotNil(first, "\(city) seed \(seed) built no collapsing tower")
                if let first {
                    XCTAssertGreaterThanOrEqual(first, 700, "\(city) seed \(seed) collapsed before the teaching stretch ended")
                    XCTAssertLessThanOrEqual(first, 1_200, "\(city) seed \(seed) first tower at \(first)m")
                }
            }
        }
    }

    func testTowersStaySpacedAndLondonEscapeCounts() {
        for city in Self.cities {
            for seed in UInt64(1)...12 {
                let builder = build(city: city, seed: seed, untilX: 60_000)
                let placed = towers(builder).map(meters).sorted()
                XCTAssertFalse(placed.isEmpty, "\(city) seed \(seed) built no tower")
                if let first = placed.first {
                    XCTAssertLessThanOrEqual(first, 1_200, "\(city) seed \(seed) first tower at \(first)m")
                }
                for (a, b) in zip(placed, placed.dropFirst()) {
                    let spansTheatre = builder.chunks.contains { chunk in
                        let m = meters(chunk)
                        return m > a && m < b && (chunk.citySetPiece?.isTerrainTheatre == true)
                    }
                    let maxGap = spansTheatre ? 1_000 : 800
                    XCTAssertLessThanOrEqual(b - a, maxGap, "\(city) seed \(seed) gap \(b - a)m between \(a) and \(b)")
                    if b < 1_600 {
                        XCTAssertGreaterThanOrEqual(b - a, 480, "\(city) seed \(seed) towers \(a) and \(b) are too close")
                    }
                }
                // Before 1600 m the runner always gets an ordinary roof between two towers.
                let early = towers(builder).filter { meters($0) < 1_600 }.sorted { $0.index < $1.index }
                for (a, b) in zip(early, early.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(b.index - a.index, 2, "\(city) put two towers together before 1600m")
                }
                if city == .london {
                    XCTAssertTrue(builder.chunks.contains { $0.citySetPiece == .collapseEscape && $0.collapseState != nil },
                                  "London seed \(seed) never built its escape roof")
                }
                // Each stretch keeps its nodes alive until the asserts finish. Holding all 108
                // stretches at once jetsams the simulator.
                retained.removeAll()
            }
        }
    }

    func testStandingFlyingOverAndGrazingStartTheSinkAndAFarRunnerDoesNot() throws {
        let builder = build(city: .newYork, seed: 4, untilX: 16_000)
        let roof = try XCTUnwrap(towers(builder).first { $0.collapseState?.proximityTriggered == true })
        let top = roof.baseFrame.maxY

        func hold(_ position: CGPoint, frames: Int = 24) {
            for _ in 0..<frames {
                _ = builder.update(dt: 1 / 60, playerPosition: position, playerVelocityX: 320,
                                   isPlayerDashing: false, cameraLeftX: 0, cameraRightX: position.x + 500,
                                   groundedFeetY: nil)
            }
        }

        hold(CGPoint(x: roof.baseFrame.minX - 800, y: top + 40))
        XCTAssertFalse(roof.collapseState?.triggered ?? true, "a far runner woke the tower")
        XCTAssertEqual(roof.frame.maxY, top, accuracy: 0.01)

        // Flying over, feet well above the roof.
        hold(CGPoint(x: roof.baseFrame.midX, y: top + 80), frames: 8)
        XCTAssertTrue(roof.collapseState?.triggered ?? false, "flying over did not start the tower")
        hold(CGPoint(x: roof.baseFrame.midX, y: top + 80), frames: 40)
        XCTAssertLessThan(roof.frame.maxY, top - 1, "a fly-over did not sink the roof")
    }

    func testStandingAndGrazingEachStartTheirOwnTower() throws {
        let standing = build(city: .tokyo, seed: 11, untilX: 16_000)
        let standRoof = try XCTUnwrap(towers(standing).first { $0.collapseState?.proximityTriggered == true })
        let standTop = standRoof.baseFrame.maxY
        for _ in 0..<36 {
            _ = standing.update(dt: 1 / 60,
                                playerPosition: CGPoint(x: standRoof.baseFrame.minX + 40, y: standTop + GameConfig.playerHeight / 2),
                                playerVelocityX: 0, isPlayerDashing: false,
                                cameraLeftX: 0, cameraRightX: standRoof.baseFrame.maxX + 400,
                                groundedFeetY: standTop)
        }
        XCTAssertTrue(standRoof.collapseState?.triggered ?? false)
        XCTAssertLessThan(standRoof.frame.maxY, standTop - 1, "standing on the roof did not sink it")

        let grazing = build(city: .barcelona, seed: 4, untilX: 16_000)
        let grazeRoof = try XCTUnwrap(towers(grazing).first { $0.collapseState?.proximityTriggered == true })
        let grazeTop = grazeRoof.baseFrame.maxY
        // Just past the far edge, falling beside the tower.
        for _ in 0..<20 {
            _ = grazing.update(dt: 1 / 60,
                               playerPosition: CGPoint(x: grazeRoof.baseFrame.maxX + 24, y: grazeTop - 40),
                               playerVelocityX: 300, isPlayerDashing: false,
                               cameraLeftX: 0, cameraRightX: grazeRoof.baseFrame.maxX + 400)
        }
        XCTAssertTrue(grazeRoof.collapseState?.triggered ?? false, "grazing the edge did not start the tower")
    }

    func testBoatsCarsAndCrossingBanksNeverCollapse() {
        for city in Self.cities {
            let builder = build(city: city, seed: 4, theme: .rain, untilX: 36_000)
            for chunk in builder.chunks {
                if chunk.isSetPieceBoat || !chunk.waterRects.isEmpty || chunk.isTrafficOverpass {
                    XCTAssertNil(chunk.collapseState, "\(city) put collapse on a boat, canal bank, or road at \(meters(chunk))m")
                }
                if chunk.citySetPiece == .carRoofs {
                    XCTAssertNil(chunk.collapseState, "\(city) put collapse on a car roof")
                }
            }
            // The roofs a crossing is entered from and left onto stay ordinary.
            for (index, chunk) in builder.chunks.enumerated() where chunk.citySetPiece == .waterCrossing {
                if index > 0, builder.chunks[index - 1].citySetPiece != .waterCrossing {
                    XCTAssertNil(builder.chunks[index - 1].collapseState, "\(city) collapse sits on the jump onto a crossing")
                }
                if index + 1 < builder.chunks.count, builder.chunks[index + 1].citySetPiece != .waterCrossing {
                    XCTAssertNil(builder.chunks[index + 1].collapseState, "\(city) collapse sits on the jump off a crossing")
                }
            }
        }
    }

    func testStandingOnALateTowerDropsTheRunnerAndALeftTowerFallsPastTheStreet() throws {
        var late: SequenceChunk?
        var level: LevelBuilder?
        for seed in UInt64(1)...8 {
            let builder = build(city: .newYork, seed: seed, untilX: 40_000)
            if let roof = towers(builder).first(where: { meters($0) >= 3_200 && $0.collapseState?.proximityTriggered == true && $0.baseFrame.width >= 240 }) {
                late = roof
                level = builder
                break
            }
        }
        let builder = try XCTUnwrap(level)
        let roof = try XCTUnwrap(late)
        let top = roof.baseFrame.maxY
        let runner = PlayerController(startPosition: CGPoint(x: roof.baseFrame.minX + 40, y: top + GameConfig.playerHeight / 2))
        runner.reset(at: CGPoint(x: roof.baseFrame.minX + 40, y: top + GameConfig.playerHeight / 2))
        // Stay put and never jump. A late roof keeps dropping, and the runner has to leave it
        // and fall into the abyss. A roof that only sinks a little does not count.
        var leftTheRoof = false
        for _ in 0..<720 {
            runner.advance(dt: 1 / 60, input: PlayerInput(), solidRects: builder.solidRects(nearX: runner.position.x), isNearTakeoffEdge: false)
            _ = builder.update(dt: 1 / 60, playerPosition: runner.position, playerVelocityX: runner.velocity.x,
                               isPlayerDashing: false, cameraLeftX: runner.position.x - 200, cameraRightX: runner.position.x + 400,
                               groundedFeetY: runner.isOnFloor ? runner.hitbox.minY : nil)
            if runner.isOnFloor, let shift = builder.supportShift(playerX: runner.position.x, feetY: runner.hitbox.minY) {
                runner.rideSupport(deltaY: shift)
            }
            if !runner.isOnFloor, runner.hitbox.minY < roof.frame.maxY - 8 { leftTheRoof = true }
            if runner.isDead { break }
        }
        XCTAssertTrue(runner.isDead, "a late runner who stayed was still alive after the tower fell: y \(runner.position.y), roof \(roof.frame.maxY) from \(top)")
        XCTAssertTrue(leftTheRoof || runner.position.y < GameConfig.abyssY + 40,
                      "the runner died without leaving the roof or reaching the abyss: y \(runner.position.y)")
        XCTAssertLessThan(runner.position.y, top - 80, "the runner never dropped with the tower")

        // A tower the runner has already left keeps falling until it sits below the street.
        let left = build(city: .shanghai, seed: 4, untilX: 40_000)
        let tower = try XCTUnwrap(towers(left).first { meters($0) >= 3_200 && $0.collapseState?.proximityTriggered == true })
        let built = tower.baseFrame.maxY
        // Come close enough to start it, then leave. A tower nobody approached stays put.
        for _ in 0..<12 {
            _ = left.update(dt: 1 / 60,
                            playerPosition: CGPoint(x: tower.baseFrame.midX, y: built + 30),
                            playerVelocityX: 360, isPlayerDashing: false,
                            cameraLeftX: tower.baseFrame.minX - 200, cameraRightX: tower.baseFrame.maxX + 500)
        }
        XCTAssertTrue(tower.collapseState?.triggered ?? false)
        for _ in 0..<240 {
            _ = left.update(dt: 1 / 60,
                            playerPosition: CGPoint(x: tower.baseFrame.maxX + 80, y: built + 30),
                            playerVelocityX: 360, isPlayerDashing: false,
                            cameraLeftX: tower.baseFrame.maxX, cameraRightX: tower.baseFrame.maxX + 500)
        }
        XCTAssertLessThan(tower.frame.maxY, 0, "a left late tower stayed above the street at \(tower.frame.maxY) from \(built)")
    }

    func testSameSeedRepeatsTowersAndNeighborsDiffer() {
        let a = build(city: .london, seed: 7, theme: .rain, untilX: 36_000)
        let b = build(city: .london, seed: 7, theme: .rain, untilX: 36_000)
        func signature(_ builder: LevelBuilder) -> [String] {
            towers(builder).map {
                let state = $0.collapseState!
                return "\($0.index):\(Int($0.baseFrame.minX)):\(state.style?.rawValue ?? "-"):\(Int(state.crossingSink)):\(Int(state.contactDelay * 100)):\(Int(state.finalDepth))"
            }
        }
        XCTAssertEqual(signature(a), signature(b))
        let placed = towers(a)
        XCTAssertGreaterThan(placed.count, 2)
        var differed = false
        for (left, right) in zip(placed, placed.dropFirst()) {
            let l = left.collapseState!, r = right.collapseState!
            if l.style != r.style || abs(l.crossingSink - r.crossingSink) >= 1 || abs(l.contactDelay - r.contactDelay) >= 0.01 {
                differed = true
            }
        }
        XCTAssertTrue(differed, "neighboring towers used the same collapse")
    }

    func testDailyLayoutIgnoresTheEndlessTowerRules() {
        // Daily hashes recorded before this change. Weather does not change a daily route.
        let expected: [(GameCity, UInt64, String)] = [
            (.newYork, 4, "724849e4102a9809"),
            (.newYork, 11, "3e35a8fb59e3d0f6"),
            (.losAngeles, 4, "75be78bb7db6a326"),
            (.tokyo, 11, "dd46dfeb88725c0"),
            (.bangkok, 4, "b7522095d49640aa")
        ]
        for (city, seed, hash) in expected {
            // Same probe the pre-change daily hashes were recorded with.
            let world = SKNode(), front = SKNode()
            retained.append(contentsOf: [world, front])
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
            builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: .combine(city: city, theme: .day), mode: .legacy)
            var probe: CGFloat = 0
            while probe < 14_000 {
                _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 200), playerVelocityX: 360,
                                   isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
                probe += 350
            }
            let sig = builder.chunks.map { c in
                "\(c.index):\(c.type.rawValue):\(Int(c.baseFrame.minX)):\(Int(c.baseFrame.maxY)):\(Int(c.baseFrame.width)):\(c.collapseState.map { Int(($0.contactDelay * 1000).rounded()) } ?? -1):\(c.citySetPiece?.rawValue ?? "-")"
            }.joined(separator: "|")
            var h: UInt64 = 1_469_598_103_934_665_603
            for byte in sig.utf8 { h = (h ^ UInt64(byte)) &* 1_099_511_628_211 }
            XCTAssertEqual(String(h, radix: 16), hash, "daily \(city) seed \(seed) changed")
            XCTAssertFalse(builder.chunks.contains { $0.collapseState?.proximityTriggered == true },
                           "daily \(city) used an endless tower")
        }
    }

    func testTowerNeverTeleportsOnRunnerExitFrame() {
        var rng = TowerCollapseRules.stream(seed: 7, chunkIndex: 12)
        var state = TowerCollapseRules.makeState(
            meters: 2_400, width: 320, topY: 160, referenceSpeed: 360, previous: nil, rng: &rng
        )
        state.triggered = true
        let dt = 1.0 / 60.0
        for _ in 0..<110 {
            TowerCollapseRules.advance(&state, dt: dt, runnerOnRoof: true, runnerPast: false)
        }
        let depthBeforeExit = state.sunkDepth
        TowerCollapseRules.advance(&state, dt: dt, runnerOnRoof: false, runnerPast: true)
        let delta = state.sunkDepth - depthBeforeExit
        let maxStep = state.leaveSpeed * CGFloat(dt) + 2.0
        XCTAssertLessThanOrEqual(delta, maxStep, "Tower roof must never teleport downward on the exit frame (jumped \(delta)pt)")
    }
}
