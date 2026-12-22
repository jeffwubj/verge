import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class LongRunEvolutionTests: XCTestCase {
    func testThresholdsKeepFirstLapAndSelectPlayableSecondLapPatterns() {
        let base = EndlessRoutePlan(pattern: .singleHop, phase: .buildUp, districtIndex: 0,
                                    isOpening: false, isTwoBeatFollowUp: false, stepsRemaining: 0)
        XCTAssertEqual(LongRunEvolution.plan(from: base, meters: 1_599, city: .tokyo, weather: .rain, seed: 7), base)
        for city in GameCity.allCases {
            let first = LongRunEvolution.plan(from: base, meters: 1_600, city: city, weather: .ash, seed: 12)
            XCTAssertTrue(first.pattern.actions.count >= 3 && first.pattern != base.pattern,
                          "\(city) must keep a new compound route after 1600m")
            let rain = LongRunEvolution.plan(from: base, meters: 2_400, city: city, weather: .rain, seed: 12)
            let snow = LongRunEvolution.plan(from: base, meters: 2_400, city: city, weather: .snow, seed: 12)
            XCTAssertTrue([EndlessPattern.rainFront, .rainBack].contains(rain.pattern))
            XCTAssertTrue([EndlessPattern.snowDrift, .snowTail, .tripleHop].contains(snow.pattern))
            XCTAssertNotEqual(rain.pattern.actions, snow.pattern.actions)
            let cooled = LongRunEvolution.plan(from: base, meters: 2_400, city: city, weather: .rain,
                                               seed: 12, recentTokens: ["roof:\(rain.pattern.actions.map(\.rawValue).joined())"])
            XCTAssertNotEqual(cooled.pattern.actions, rain.pattern.actions, "recent built sequences must cool long-run overrides")
        }
    }

    func testSecondLapNewPatternsPassWithPlayerController() throws {
        let weatherRuns: [(GameTheme, EndlessPattern)] = [
            (.day, .longRunWeave), (.rain, .rainFront), (.snow, .snowDrift), (.night, .neonRelay)
        ]
        let targets: Set<EndlessPattern> = [.longRunWeave, .rainFront, .rainBack, .snowDrift, .snowTail,
                                            .neonRelay, .neonMirror, .rareRelay, .rareHopRelay]
        var passed = Set<EndlessPattern>()
        for (theme, _) in weatherRuns {
            for seed: UInt64 in 1...12 {
                let world = SKNode(), foreground = SKNode()
                let city = GameCity.tokyo
                let mods = RunModifiers.combine(city: city, theme: theme)
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme.palette)
                builder.reset(theme: theme.palette, seed: seed, modifiers: mods, mode: .endless)
                _ = builder.update(dt: 1.0 / 60, playerPosition: .zero, playerVelocityX: 300, isPlayerDashing: false,
                                   cameraLeftX: 0, cameraRightX: 42_000)
                for chunk in builder.chunks where !passed.contains(builder.endlessPlanRecords[chunk.index]?.planned ?? .openRun) {
                    guard let record = builder.endlessPlanRecords[chunk.index], targets.contains(record.planned ?? .openRun),
                          record.distanceMeters >= 1_600, record.fallbackReason == nil,
                          let previous = builder.chunks.first(where: { $0.index == chunk.index - 1 }),
                          [.roof, .hallway].contains(previous.type), [.roof, .hallway].contains(chunk.type),
                          !chunk.obstacles.isEmpty else { continue }
                    XCTAssertEqual(chunk.obstacles.count, record.planned?.actions.count, "\(record.planned!) must build every required action")
                    if traverse(previous, chunk, mods, 300) { passed.insert(record.planned!) }
                }
                withExtendedLifetime((world, foreground)) {}
                if passed == targets { break }
            }
            if passed == targets { break }
        }
        XCTAssertEqual(passed, targets, "Every new sequence, including the rare relay, must pass with ordinary jump/slide input")
    }

    private func traverse(_ previous: SequenceChunk, _ chunk: SequenceChunk, _ mods: RunModifiers, _ speed: CGFloat) -> Bool {
        let player = PlayerController()
        player.modifiers = mods
        player.reset(at: CGPoint(x: 0, y: previous.frame.maxY + GameConfig.playerHeight / 2))
        let floor = [CGRect(x: -50, y: -500, width: 500_000, height: previous.frame.maxY + 500)]
        for _ in 0..<4_000 {
            if player.velocity.x >= speed { break }
            let boost = player.isOnFloor && speed - player.velocity.x > 30
            _ = player.advance(dt: 0.05, input: PlayerInput(jumpJustPressed: boost), solidRects: floor, isNearTakeoffEdge: boost)
        }
        guard abs(player.velocity.x - speed) < 1 else { return false }
        player.endlessPacingEnabled = true
        let offset = player.position.x - previous.frame.minX
        let solids = (previous.solidRects + chunk.solidRects).map { $0.offsetBy(dx: offset, dy: 0) }
        var actions: [(x: CGFloat, hold: Int?, release: CGFloat)] = [(previous.frame.maxX - 120, 6, -.infinity)]
        for obstacle in chunk.obstacles.sorted(by: { $0.rect.minX < $1.rect.minX }) {
            let lead = speed * (obstacle.kind == .low ? 0.21 : 0.08)
            actions.append((obstacle.rect.minX - 8 - lead, obstacle.kind == .low ? 0 : nil,
                            obstacle.kind == .overhead ? obstacle.rect.maxX + 8 : -.infinity))
        }
        var slideUntil: CGFloat = -.infinity
        var jumpFrames = 0
        for _ in 0..<500 {
            let x = player.position.x - offset
            var input = PlayerInput()
            if let action = actions.first, x >= action.x, player.isOnFloor {
                actions.removeFirst()
                if let frames = action.hold {
                    input.jumpJustPressed = true
                    jumpFrames = frames
                } else {
                    input.slideJustPressed = true
                    slideUntil = action.release
                }
            }
            input.slideHeld = x < slideUntil
            input.jumpHeld = jumpFrames > 0
            jumpFrames -= 1
            let events = player.advance(dt: 1.0 / 60, input: input, solidRects: solids, isNearTakeoffEdge: false)
            if player.isDead || events.contains(.shieldSaved) || player.doubleJumpCounter > 0 { return false }
            let box = player.hitbox.offsetBy(dx: -offset, dy: 0)
            if chunk.obstacles.contains(where: { box.intersects($0.rect) }) { return false }
            if box.midX >= chunk.frame.maxX - 40 {
                return actions.isEmpty && abs(box.minY - chunk.frame.maxY) < 5 && !player.isDead
            }
        }
        return false
    }

    func testActualGeneratedSecondLapHasCityAndWeatherRoutes() {
        let base = EndlessRoutePlan(pattern: .singleHop, phase: .buildUp, districtIndex: 0,
                                    isOpening: false, isTwoBeatFollowUp: false, stepsRemaining: 0)
        var cityRouteSets: [GameCity: Set<String>] = [:]
        for city in GameCity.allCases {
            var allRecords: [EndlessPlanRecord] = []
            for seed: UInt64 in [123, 124, 125, 126] {
                let world = SKNode(), foreground = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.rain.palette)
                builder.reset(theme: GameTheme.rain.palette, seed: seed, modifiers: RunModifiers.combine(city: city, theme: .rain), mode: .endless)
                var probe: CGFloat = 0
                var seen = Set<Int>()
                while probe < 40_000 {
                    _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 320,
                                       isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
                    for record in builder.endlessPlanRecords.values where !seen.contains(record.chunkIndex) {
                        seen.insert(record.chunkIndex)
                        if !record.isSpecial && record.distanceMeters >= 1_600 && record.distanceMeters < 4_000 {
                            allRecords.append(record)
                        }
                    }
                    probe += 360
                }
            }
            let bands: [(String, Range<Int>)] = [("1600-2400", 1_600..<2_400), ("2400-3200", 2_400..<3_200), ("3200-4000", 3_200..<4_000)]
            for (name, range) in bands {
                let records = allRecords.filter { range.contains($0.distanceMeters) }
                let actionable = records.filter { $0.builtToken.contains("J") || $0.builtToken.contains("S") }
                print("LONGRUN \(city.rawValue) \(name): chunks=\(records.count), actionable=\(actionable.count), routes=\(Set(records.map(\.builtToken)).count)")
                XCTAssertGreaterThanOrEqual(records.count, 8, "\(city) \(name) should appear across four seeds")
                XCTAssertGreaterThan(actionable.count, 0, "\(city) \(name) should contain traversable action routes")
            }
            let late = allRecords.filter { $0.distanceMeters >= 1_600 }
            cityRouteSets[city] = Set(late.map(\.builtToken))
        }
        let distinct = Set(cityRouteSets.values.map { $0.sorted().joined(separator: "|") })
        XCTAssertGreaterThanOrEqual(distinct.count, 6, "city preferences should change actual second-lap routes")
        let rainy = LongRunEvolution.plan(from: base, meters: 2_400, city: .tokyo, weather: .rain, seed: 1)
        let snowy = LongRunEvolution.plan(from: base, meters: 2_400, city: .tokyo, weather: .snow, seed: 1)
        XCTAssertNotEqual(rainy.pattern, snowy.pattern, "weather must alter the required action route")
    }
}
