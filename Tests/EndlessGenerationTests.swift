import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// Exercises the real endless generator: actual chunk geometry and obstacles, not plan labels.
@MainActor
final class EndlessGenerationTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    /// One generated chunk reduced to what the runner actually meets.
    struct ChunkSample: Equatable {
        let index: Int
        let type: SequenceType
        let minX: CGFloat
        let maxX: CGFloat
        let topY: CGFloat
        let token: String
        let obstacleKinds: [ObstacleKind]
        let lowBoxes: [CGFloat]
        let solidCount: Int
        let record: EndlessPlanRecord?
        let isTerrainTheatre: Bool
    }

    @MainActor
    private final class Harness {
        let world = SKNode()
        let foreground = SKNode()
        let builder: LevelBuilder
        init(theme: ThemePalette) {
            builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
        }
    }

    /// Generates every chunk whose left edge is below `untilX`, the way play does, and returns
    /// samples for chunks that have not been recycled.
    private func generate(
        seed: UInt64,
        city: GameCity,
        theme: GameTheme,
        mode: LevelGenerationMode,
        untilX: CGFloat,
        speed: CGFloat = 300,
        stumbleAtX: CGFloat? = nil
    ) -> [ChunkSample] {
        let harness = Harness(theme: theme.palette)
        let builder = harness.builder
        builder.reset(theme: theme.palette, seed: seed, modifiers: RunModifiers.combine(city: city, theme: theme), mode: mode)
        var probeX: CGFloat = 0
        var stumbled = false
        var collected: [Int: ChunkSample] = [:]
        while probeX < untilX {
            if let stumbleAtX, !stumbled, probeX >= stumbleAtX {
                builder.signalPlayerStumble()
                stumbled = true
            }
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: probeX, y: -1_000), playerVelocityX: speed, isPlayerDashing: false, cameraLeftX: probeX - 300, cameraRightX: probeX + 300)
            for chunk in builder.chunks where collected[chunk.index] == nil {
                collected[chunk.index] = sample(chunk, previous: nil, builder: builder)
            }
            probeX += 400
        }
        // Recompute tokens with real predecessors now that every chunk is known.
        let ordered = collected.values.sorted { $0.index < $1.index }
        var result: [ChunkSample] = []
        for (i, s) in ordered.enumerated() {
            let prevTop = i > 0 ? ordered[i - 1].topY : s.topY
            result.append(ChunkSample(index: s.index, type: s.type, minX: s.minX, maxX: s.maxX, topY: s.topY,
                                      token: retoken(s, prevTop: prevTop), obstacleKinds: s.obstacleKinds,
                                      lowBoxes: s.lowBoxes, solidCount: s.solidCount, record: s.record,
                                      isTerrainTheatre: s.isTerrainTheatre))
        }
        _ = harness.world
        return result
    }

    private func sample(_ chunk: SequenceChunk, previous: SequenceChunk?, builder: LevelBuilder) -> ChunkSample {
        let token = (chunk.type == .roof || chunk.type == .hallway)
            ? LevelBuilder.endlessBuiltToken(chunk: chunk, previous: previous)
            : "special:\(chunk.type.rawValue)"
        return ChunkSample(
            index: chunk.index, type: chunk.type, minX: chunk.frame.minX, maxX: chunk.frame.maxX, topY: chunk.frame.maxY,
            token: token,
            obstacleKinds: chunk.obstacles.sorted { $0.rect.minX < $1.rect.minX }.map(\.kind),
            lowBoxes: chunk.obstacles.filter { $0.kind == .low }.map(\.rect.midX),
            solidCount: chunk.solidRects.count,
            record: builder.endlessPlanRecords[chunk.index],
            isTerrainTheatre: chunk.citySetPiece?.isTerrainTheatre == true
        )
    }

    private func retoken(_ s: ChunkSample, prevTop: CGFloat) -> String {
        guard s.type == .roof || s.type == .hallway else { return s.token }
        if s.token == "jam:J" { return s.token }
        let drop = prevTop - s.topY
        let shape: String
        if s.type == .hallway { shape = "hall" }
        else if drop >= 5 * GameConfig.tileSize - 1 { shape = "drop" }
        else if abs(drop) >= 3 * GameConfig.tileSize - 1 { shape = "stair" }
        else if s.maxX - s.minX < 18 * GameConfig.tileSize { shape = "short" }
        else if s.solidCount > 1 && s.token != "jam:J" { shape = "up" }
        else { shape = "roof" }
        let acts = s.obstacleKinds.map { $0 == .low ? "J" : "S" }.joined()
        return "\(shape):\(acts.isEmpty ? "R" : acts)"
    }

    /// Ordinary chunks after the fixed teaching intro and before the first boss.
    private func ordinary(_ samples: [ChunkSample]) -> [ChunkSample] {
        // An endless tower is still the roof the runner crosses.
        samples.filter { $0.index >= 2 && ($0.type == .roof || $0.type == .hallway || $0.type == .collapse) && $0.minX < 15_500 }
    }

    // MARK: - Determinism and isolation

    func testEndlessIsDeterministicForSameSeedCityAndTheme() {
        for city in [GameCity.tokyo, .sanFrancisco, .beijing] {
            let a = generate(seed: 77, city: city, theme: .night, mode: .endless, untilX: 9_000)
            let b = generate(seed: 77, city: city, theme: .night, mode: .endless, untilX: 9_000)
            XCTAssertEqual(a, b, "\(city) endless layout must reproduce for the same seed")
        }
    }

    func testLegacyModeKeepsBuild16LayoutAndIgnoresStumbles() {
        // A builder that never chose a mode stays legacy, and a stumble does not change daily layouts.
        let harness = Harness(theme: GameTheme.day.palette)
        let mods = RunModifiers.combine(city: .shanghai, theme: .day)
        harness.builder.reset(theme: GameTheme.day.palette, seed: 5, modifiers: mods)
        XCTAssertEqual(harness.builder.generationMode, .legacy)
        let plain = generate(seed: 5, city: .shanghai, theme: .day, mode: .legacy, untilX: 9_000)
        let stumbled = generate(seed: 5, city: .shanghai, theme: .day, mode: .legacy, untilX: 9_000, stumbleAtX: 2_000)
        XCTAssertEqual(plain, stumbled)
        XCTAssertTrue(plain.allSatisfy { $0.record == nil }, "legacy runs must not use the endless director")
    }

    func testModeSwitchDoesNotLeakBetweenRuns() {
        let harness = Harness(theme: GameTheme.day.palette)
        let mods = RunModifiers.combine(city: .tokyo, theme: .day)
        harness.builder.reset(theme: GameTheme.day.palette, seed: 9, modifiers: mods, mode: .endless)
        var probe: CGFloat = 0
        while probe < 4_000 {
            _ = harness.builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 300, isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
            probe += 400
        }
        XCTAssertFalse(harness.builder.endlessPlanRecords.isEmpty)
        harness.builder.reset(theme: GameTheme.day.palette, seed: 9, modifiers: mods, mode: .legacy)
        XCTAssertTrue(harness.builder.endlessPlanRecords.isEmpty)
        let fresh = Harness(theme: GameTheme.day.palette)
        fresh.builder.reset(theme: GameTheme.day.palette, seed: 9, modifiers: mods)
        XCTAssertEqual(harness.builder.chunks.map(\.frame), fresh.builder.chunks.map(\.frame))
    }

    func testTeachingIntroIsUnchanged() {
        let legacy = generate(seed: 3, city: .london, theme: .rain, mode: .legacy, untilX: 600)
        let endless = generate(seed: 3, city: .london, theme: .rain, mode: .endless, untilX: 600)
        for i in 0...1 {
            XCTAssertEqual(legacy[i].minX, endless[i].minX)
            XCTAssertEqual(legacy[i].topY, endless[i].topY)
            XCTAssertEqual(legacy[i].obstacleKinds, endless[i].obstacleKinds)
        }
    }

    // MARK: - Real variety

    func testFirstTwoKilometersActionReport() {
        for city in GameCity.allCases {
            var adjacent = 0, pairs = 0, repeatedPairs = 0, repeatedTriples = 0, secondLapPairs = 0
            var pairCount = 0, tripleCount = 0, secondLapCount = 0
            var boxGaps: [CGFloat] = []
            var actionCounts: [String: Int] = [:]
            for seed: UInt64 in [11, 12, 13, 14, 15, 16, 17, 18] {
                let generated = generate(seed: seed, city: city, theme: .day, mode: .endless, untilX: 20_000)
                let chunks = generated.filter { $0.index >= 2 && $0.minX < 20_000 && $0.record?.isSpecial == false }
                let actions = chunks.map { String($0.token.split(separator: ":").last ?? "R") }
                for action in actions { actionCounts[action, default: 0] += 1 }
                adjacent += zip(actions, actions.dropFirst()).filter { $0 == $1 }.count
                pairs += max(0, actions.count - 1)
                var seenPairs = Set<String>(), seenTriples = Set<String>(), firstLapPairs = Set<String>()
                for i in 0..<max(0, actions.count - 1) {
                    let key = actions[i...i + 1].joined(separator: "|")
                    if !seenPairs.insert(key).inserted { repeatedPairs += 1 }
                    pairCount += 1
                    if chunks[i].minX < 4_000 { firstLapPairs.insert(key) }
                    else if chunks[i].minX >= 16_000 {
                        secondLapPairs += firstLapPairs.contains(key) ? 1 : 0
                        secondLapCount += 1
                    }
                }
                for i in 0..<max(0, actions.count - 2) {
                    let key = actions[i...i + 2].joined(separator: "|")
                    if !seenTriples.insert(key).inserted { repeatedTriples += 1 }
                    tripleCount += 1
                }
                let boxes = generated.filter {
                    $0.index >= 2 && ($0.type == .roof || $0.type == .collapse || ($0.type == .hallway && $0.record?.isSpecial == false))
                        && $0.token != "jam:J"
                }.flatMap(\.lowBoxes).filter { $0 < 20_000 }.sorted()
                boxGaps += zip(boxes, boxes.dropFirst()).map { ($1 - $0) / 10 }
            }
            boxGaps.sort()
            let top = actionCounts.sorted { $0.value > $1.value }.prefix(3).map { "\($0.key)=\($0.value)" }.joined(separator: ",")
            print("VARIETY \(city.rawValue) adjacent=\(adjacent)/\(pairs) pair=\(repeatedPairs)/\(pairCount) triple=\(repeatedTriples)/\(tripleCount) lap=\(secondLapPairs)/\(secondLapCount) boxP95=\(boxGaps[boxGaps.count * 95 / 100]) boxMax=\(boxGaps.last!) top=\(top)")
            XCTAssertLessThan(Double(adjacent) / Double(pairs), 0.16, "\(city) repeated immediate actions")
            XCTAssertLessThan(Double(repeatedPairs) / Double(pairCount), 0.38, "\(city) repeated action pairs")
            XCTAssertLessThan(Double(repeatedTriples) / Double(tripleCount), 0.12, "\(city) repeated three-action phrases")
            if secondLapCount > 0 {
                XCTAssertLessThan(Double(secondLapPairs) / Double(secondLapCount), 0.48, "\(city) second district lap repeats the first")
            }
            XCTAssertLessThan(boxGaps[boxGaps.count * 95 / 100], 320, "\(city) slowdown box P95")
            XCTAssertLessThan(boxGaps.last!, 420, "\(city) longest slowdown box gap")
        }
    }

    func testEndlessRepeatsLessThanBaselineAcrossNineCities() {
        var report: [String] = []
        var endlessTotal = 0.0, legacyTotal = 0.0
        for city in GameCity.allCases {
            var e = 0.0, l = 0.0
            let seeds: [UInt64] = [11, 12, 13, 14]
            for seed in seeds {
                e += adjacentRepeatRate(ordinary(generate(seed: seed, city: city, theme: city.recommendedTheme, mode: .endless, untilX: 14_000)))
                l += adjacentRepeatRate(ordinary(generate(seed: seed, city: city, theme: city.recommendedTheme, mode: .legacy, untilX: 14_000)))
            }
            e /= Double(seeds.count); l /= Double(seeds.count)
            endlessTotal += e; legacyTotal += l
            report.append("\(city.rawValue): endless \(pct(e)) vs legacy \(pct(l))")
            XCTAssertLessThan(e, l, "\(city) endless adjacent repetition should beat the baseline")
        }
        print("ADJACENT REPEAT\n" + report.joined(separator: "\n"))
        XCTAssertLessThan(endlessTotal, legacyTotal * 0.7)
    }

    func testOpeningsDifferAcrossSeedsAndCities() {
        var legacyOpenings = Set<String>(), endlessOpenings = Set<String>()
        var perCity: [GameCity: Set<String>] = [:]
        for seed in UInt64(1)...12 {
            for city in GameCity.allCases {
                let e = ordinary(generate(seed: seed, city: city, theme: .day, mode: .endless, untilX: 3_200)).prefix(4).map(\.token).joined(separator: "|")
                let l = ordinary(generate(seed: seed, city: city, theme: .day, mode: .legacy, untilX: 3_200)).prefix(4).map(\.token).joined(separator: "|")
                endlessOpenings.insert(e); legacyOpenings.insert(l)
                perCity[city, default: []].insert(e)
            }
        }
        print("OPENINGS endless distinct \(endlessOpenings.count) legacy distinct \(legacyOpenings.count) of \(12 * 9)")
        XCTAssertGreaterThan(endlessOpenings.count, legacyOpenings.count)
        // Same seed, different cities: the opening route should not be identical for every city.
        let sameSeed = Set(GameCity.allCases.map { city in
            ordinary(generate(seed: 21, city: city, theme: .day, mode: .endless, untilX: 3_200)).prefix(4).map(\.token).joined(separator: "|")
        })
        XCTAssertGreaterThanOrEqual(sameSeed.count, 4, "cities should open differently for one seed")
    }

    func testCitySignaturesShowInActualRoutes() {
        func share(_ city: GameCity, where predicate: (ChunkSample) -> Bool) -> Double {
            var hits = 0, total = 0
            // Compare ordinary roof patterns separately from grand terrain theatres.
            for seed in UInt64(31)...38 {
                let chunks = ordinary(generate(seed: seed, city: city, theme: .day, mode: .endless, untilX: 14_000))
                    .filter { !$0.isTerrainTheatre }
                hits += chunks.filter(predicate).count
                total += chunks.count
            }
            return total == 0 ? 0 : Double(hits) / Double(total)
        }
        let tokyoBeams = share(.tokyo) { $0.obstacleKinds.contains(.overhead) }
        let londonBeams = share(.london) { $0.obstacleKinds.contains(.overhead) }
        XCTAssertGreaterThan(tokyoBeams, londonBeams, "Tokyo should slide more than London")

        let barcelonaShort = share(.barcelona) { $0.maxX - $0.minX < 18 * GameConfig.tileSize }
        let londonShort = share(.london) { $0.maxX - $0.minX < 18 * GameConfig.tileSize }
        XCTAssertGreaterThan(barcelonaShort, londonShort, "Barcelona should land on short roofs more often")

        let sfDrops = share(.sanFrancisco) { $0.token.hasPrefix("stair") || $0.token.hasPrefix("drop") }
        let bangkokDrops = share(.bangkok) { $0.token.hasPrefix("stair") || $0.token.hasPrefix("drop") }
        XCTAssertGreaterThan(sfDrops, bangkokDrops, "San Francisco should step down more often")
    }

    func testDistrictChangeShiftsActualRoutes() {
        var differed = 0
        for city in GameCity.allCases {
            var first = [String: Int](), second = [String: Int]()
            for seed in UInt64(41)...44 {
                for chunk in ordinary(generate(seed: seed, city: city, theme: .day, mode: .endless, untilX: 8_000)) {
                    let meters = Int(chunk.minX / 10)
                    if meters < 400 { first[chunk.token, default: 0] += 1 }
                    else if meters < 800 { second[chunk.token, default: 0] += 1 }
                }
            }
            if first.max(by: { $0.value < $1.value })?.key != second.max(by: { $0.value < $1.value })?.key { differed += 1 }
        }
        XCTAssertGreaterThanOrEqual(differed, 3, "district preferences should change the most common real route in several cities")
    }

    // MARK: - Safety

    func testGeneratedChunksAreSafeAcrossCitiesThemesAndSpeeds() {
        for city in GameCity.allCases {
            for theme in GameTheme.allCases {
                for speed: CGFloat in [300, 640] {
                    let samples = generate(seed: 99, city: city, theme: theme, mode: .endless, untilX: 12_000, speed: speed)
                    for (i, chunk) in samples.enumerated() where chunk.index >= 2 {
                        if !chunk.isTerrainTheatre {
                            XCTAssertGreaterThanOrEqual(chunk.topY, 38, "\(city) \(theme) chunk \(chunk.index) below floor")
                            XCTAssertLessThanOrEqual(chunk.topY, 228, "\(city) \(theme) chunk \(chunk.index) above ceiling")
                        }
                        if i > 0 {
                            let prev = samples[i - 1]
                            let gap = chunk.minX - prev.maxX
                            XCTAssertGreaterThanOrEqual(gap, 0, "chunks must not overlap")
                            if !chunk.isTerrainTheatre && !prev.isTerrainTheatre {
                                let reach = safeReach(speed: speed, rise: chunk.topY - prev.topY)
                                // Billboards shift their origin right after the gap is chosen (legacy behavior).
                                if chunk.type != .boss && prev.type != .crane && chunk.type != .billboard {
                                    XCTAssertLessThanOrEqual(gap, reach + GameConfig.tileSize, "\(city) gap \(gap) exceeds reach \(reach) at chunk \(chunk.index)")
                                }
                                XCTAssertLessThanOrEqual(chunk.topY - prev.topY, 4 * GameConfig.tileSize + 0.5, "rise too high at chunk \(chunk.index)")
                            }
                        }
                        if let record = chunk.record, !record.isSpecial, chunk.token != "jam:J" {
                            assertObstacleSpacing(chunk, city: city, theme: theme)
                        }
                    }
                }
            }
        }
    }

    private func assertObstacleSpacing(_ chunk: ChunkSample, city: GameCity, theme: GameTheme) {
        // Re-generate is expensive; spacing is checked through the token and width instead.
        let width = chunk.maxX - chunk.minX
        let count = chunk.obstacleKinds.count
        if count >= 2 {
            XCTAssertGreaterThanOrEqual(width, 2 * 60 + CGFloat(count - 1) * 56, "\(city) \(theme) combination on a roof too narrow: \(chunk)")
        }
        if chunk.token.hasPrefix("short") {
            XCTAssertLessThanOrEqual(count, 1, "short roofs carry at most one action")
        }
    }

    private func safeReach(speed: CGFloat, rise: CGFloat) -> CGFloat {
        let g = GameConfig.gravity
        let vEff = GameConfig.maxJumpSpeed * 1.12
        let disc = max(0, vEff * vEff - 2 * g * rise)
        let air = (vEff + sqrt(disc)) / g
        return max(68, speed * air * 0.66)
    }

    func testFallbackIsBoundedAndRare() {
        var total = 0, fellBack = 0
        for city in GameCity.allCases {
            for seed in UInt64(51)...53 {
                let harness = Harness(theme: GameTheme.day.palette)
                harness.builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: RunModifiers.combine(city: city, theme: .day), mode: .endless)
                var probe: CGFloat = 0
                var seen = Set<Int>()
                while probe < 14_000 {
                    _ = harness.builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 420, isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
                    for (index, record) in harness.builder.endlessPlanRecords where !seen.contains(index) && !record.isSpecial {
                        seen.insert(index)
                        total += 1
                        if record.fallbackReason != nil { fellBack += 1 }
                    }
                    probe += 400
                }
            }
        }
        let rate = Double(fellBack) / Double(max(1, total))
        print("FALLBACK \(fellBack)/\(total) = \(pct(rate))")
        XCTAssertLessThan(rate, 0.25, "geometry fallback should stay bounded and uncommon")
    }

    // MARK: - Pacing

    func testLongRunsOfferRegularOptionalSlowdowns() {
        for speed: CGFloat in [300, 480] {
            var gaps = [CGFloat]()
            for city in GameCity.allCases {
                for seed: UInt64 in [17, 83] {
                    let chunks = generate(seed: seed, city: city, theme: .day, mode: .endless,
                                          untilX: 60_000, speed: speed)
                    let boxes = chunks.filter {
                        $0.type == .roof || $0.type == .collapse || ($0.type == .hallway && $0.record?.isSpecial == false)
                    }.filter { $0.token != "jam:J" }
                        .flatMap(\.lowBoxes).filter { $0 < 60_000 }.sorted()
                    // Include both ends and every special encounter in the measured distance.
                    let points = [CGFloat(0)] + boxes + [60_000]
                    let distances = zip(points, points.dropFirst()).map { ($1 - $0) / 10 }
                    let worstGap = distances.enumerated().max { $0.element < $1.element }!
                    let path = chunks.filter { $0.minX >= points[worstGap.offset] && $0.minX < points[worstGap.offset + 1] }
                        .map { "\($0.index):\($0.token)@\(Int($0.minX / 10))" }.joined(separator: ",")
                    XCTAssertLessThanOrEqual(worstGap.element, 500,
                                             "\(city) seed \(seed), \(speed) pt/s, \(points[worstGap.offset] / 10)...\(points[worstGap.offset + 1] / 10)m [\(path)]")
                    gaps += distances
                }
            }
            gaps.sort()
            let p95 = gaps[gaps.count * 95 / 100]
            print("BOXES \(speed) pt/s gaps=\(gaps.count) median=\(gaps[gaps.count / 2]) p95=\(p95) max=\(gaps.last!) m")
            XCTAssertLessThan(p95, 300)
        }
    }

    func testRelaxAndStumbleReliefProduceCleanFutureChunks() {
        let harness = Harness(theme: GameTheme.day.palette)
        let builder = harness.builder
        builder.reset(theme: GameTheme.day.palette, seed: 61, modifiers: RunModifiers.combine(city: .beijing, theme: .day), mode: .endless)
        var probe: CGFloat = 2_400
        _ = builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 300, isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
        let spawnedBefore = builder.chunks.map { ($0.index, $0.frame, $0.obstacles.count) }
        let lastIndexBefore = builder.chunks.last!.index
        builder.signalPlayerStumble()
        // Nothing already generated may move.
        for (i, before) in spawnedBefore.enumerated() {
            XCTAssertEqual(builder.chunks[i].index, before.0)
            XCTAssertEqual(builder.chunks[i].frame, before.1)
            XCTAssertEqual(builder.chunks[i].obstacles.count, before.2)
        }
        probe += 900
        _ = builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 300, isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
        let relief = builder.chunks.filter { $0.index > lastIndexBefore && $0.index <= lastIndexBefore + 3 }
        XCTAssertFalse(relief.isEmpty)
        for chunk in relief {
            XCTAssertTrue(chunk.obstacles.isEmpty, "relief chunk \(chunk.index) should carry no forced action")
            XCTAssertTrue(chunk.type == .roof, "relief chunk \(chunk.index) should be a plain roof")
        }
    }

    func testPhasesIncludeCleanReliefWithoutFixedCadence() {
        var relaxClean = 0, relaxTotal = 0
        var peakCombos = 0, peakTotal = 0
        for seed in UInt64(71)...74 {
            let harness = Harness(theme: GameTheme.day.palette)
            harness.builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: RunModifiers.combine(city: .newYork, theme: .day), mode: .endless)
            var probe: CGFloat = 0
            var seen = Set<Int>()
            while probe < 14_000 {
                _ = harness.builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: 320, isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
                for chunk in harness.builder.chunks where !seen.contains(chunk.index) {
                    seen.insert(chunk.index)
                    guard let record = harness.builder.endlessPlanRecords[chunk.index], !record.isSpecial else { continue }
                    if record.phase == .relax, chunk.type == .roof || chunk.type == .hallway {
                        relaxTotal += 1
                        if chunk.obstacles.isEmpty { relaxClean += 1 } else { print("RELAX DIRTY \(chunk.index) \(record) \(chunk.obstacles.count) \(chunk.type)") }
                    }
                    if record.phase == .peak { peakTotal += 1; if chunk.obstacles.count >= 2 || record.isTwoBeatFollowUp { peakCombos += 1 } }
                }
                probe += 400
            }
        }
        XCTAssertGreaterThan(relaxTotal, 0)
        XCTAssertEqual(relaxClean, relaxTotal, "every relax chunk must be clean in the actual geometry")
        XCTAssertGreaterThan(peakTotal, 0)
        XCTAssertGreaterThan(Double(peakCombos) / Double(peakTotal), 0.4, "peaks should mostly be combinations or two-beat pairs")
    }

    func testSpecialVarietyAndBossCadenceSurvive() {
        var types = Set<SequenceType>()
        var bossXs: [CGFloat] = []
        for seed in UInt64(81)...86 {
            let samples = generate(seed: seed, city: .losAngeles, theme: .sunny, mode: .endless, untilX: 20_000)
            for s in samples where s.type != .roof { types.insert(s.type) }
            if let boss = samples.first(where: { $0.type == .boss }) { bossXs.append(boss.minX) }
        }
        for expected in [SequenceType.hallway, .collapse, .bomb, .crane, .billboard, .leg] {
            XCTAssertTrue(types.contains(expected), "endless runs should still spawn \(expected)")
        }
        XCTAssertFalse(bossXs.isEmpty)
        for x in bossXs { XCTAssertGreaterThanOrEqual(x, 16_000); XCTAssertLessThan(x, 18_500) }
    }

    // MARK: - Helpers

    private func adjacentRepeatRate(_ chunks: [ChunkSample]) -> Double {
        // Consecutive stair steps are one staircase phrase, so measure phrase-to-phrase repeats.
        var phrases: [String] = []
        for chunk in chunks where !(chunk.token.hasPrefix("stair") && phrases.last == chunk.token) {
            phrases.append(chunk.token)
        }
        guard phrases.count > 1 else { return 0 }
        var repeats = 0
        for i in 1..<phrases.count where phrases[i] == phrases[i - 1] { repeats += 1 }
        return Double(repeats) / Double(phrases.count - 1)
    }

    private func pct(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
}
