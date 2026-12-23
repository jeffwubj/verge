import SpriteKit
import XCTest
@testable import Verge

/// Read-only pacing baseline for PACING_BUDGET.md section 5.
///
/// This drives the real endless generator and scores what it actually built. It never
/// changes generation. Set `TEST_RUNNER_VERGE_PACING_BASELINE=1` to print the report;
/// without it the test only checks that scoring and generation stay deterministic.
///
/// Scope: the generator's own output. Scene-side offers (pigeon guides, meetings,
/// stories, crane rails, canopy bounces, last-train tickets) are planned later by
/// `GameScene` and are not counted here, so the reward numbers are a lower bound.
@MainActor
final class PacingBaselineTests: XCTestCase {
    private let dt = 1.0 / 60.0

    // MARK: - Scoring (PACING_BUDGET.md 3.1)

    private struct RoofSample {
        let index: Int
        let type: SequenceType
        let minX: CGFloat
        let maxX: CGFloat
        let topY: CGFloat
        let obstacles: Int
        let hasAbility: Bool
        let hasSplit: Bool
        let setPiece: CitySetPieceKind?
        let isSetPieceExit: Bool
        let hasCast: Bool
        let forcedSlide: Bool
        let isSpecialPlan: Bool
        /// Which multi-roof stretch this roof belongs to, if any: a city set piece or a long split.
        let stretch: String?

        var meters: Int { max(0, Int((minX / 10).rounded())) }
    }

    private struct ScoredRoof {
        let sample: RoofSample
        let skeleton: Int
        let reward: Int
        let punctuation: Bool
        let ordinary: Bool
        let seconds: Double
    }

    /// One point for the gap jump, one per required roof action, one more for a big drop.
    /// Punctuation roofs score at least two: the gap in and whatever the set piece asks.
    private func score(_ roofs: [RoofSample], speed: CGFloat) -> [ScoredRoof] {
        var result: [ScoredRoof] = []
        for (i, roof) in roofs.enumerated() {
            let next = i + 1 < roofs.count ? roofs[i + 1] : nil
            let gap = max(0, (next?.minX ?? roof.maxX) - roof.maxX)
            let drop = next.map { roof.topY - $0.topY } ?? 0
            let punctuation = roof.stretch != nil || roof.hasCast || roof.isSpecialPlan
                || !(roof.type == .roof || roof.type == .hallway)
            var skeleton = 1 + roof.obstacles + (roof.forcedSlide ? 1 : 0)
            if drop >= 3 * GameConfig.tileSize - 1 { skeleton += 1 }
            if punctuation { skeleton = max(skeleton, 2) }
            // Dollars are picked up in passing and do not count; ability items and split routes ask for a choice.
            let reward = (roof.hasAbility ? 1 : 0) + (roof.hasSplit ? 1 : 0)
            let ordinary = (roof.type == .roof || roof.type == .hallway) && !punctuation && !roof.isSetPieceExit
            let seconds = Double((roof.maxX - roof.minX + gap) / max(speed, 1))
            result.append(ScoredRoof(sample: roof, skeleton: skeleton, reward: reward,
                                     punctuation: punctuation, ordinary: ordinary, seconds: seconds))
        }
        return result
    }

    // MARK: - Generation

    private func generate(seed: UInt64, city: GameCity, theme: GameTheme, speed: CGFloat, untilX: CGFloat) -> [RoofSample] {
        let world = SKNode(), foreground = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme.palette)
        builder.reset(theme: theme.palette, seed: seed,
                      modifiers: RunModifiers.combine(city: city, theme: theme), mode: .endless)
        var seen = Set<Int>()
        var samples: [RoofSample] = []
        var probe: CGFloat = 0
        while probe < untilX {
            _ = builder.update(dt: dt, playerPosition: CGPoint(x: probe, y: -1_000), playerVelocityX: speed,
                               isPlayerDashing: false, cameraLeftX: probe - 300, cameraRightX: probe + 300)
            for chunk in builder.chunks where !seen.contains(chunk.index) {
                seen.insert(chunk.index)
                // A long split spans several roofs; count it once, on the roof where it starts.
                let splitStarts = chunk.splitRoute.map { $0.roof.minX == chunk.frame.minX } ?? false
                // A long split's deck runs far past its entry roof; a normal split's deck stays on it.
                let longSplit = chunk.splitRoute.map { $0.deck.maxX > $0.roof.maxX + 1 } ?? false
                let stretch: String? = chunk.citySetPiece.map { "piece:\($0.rawValue)" }
                    ?? (longSplit ? "longSplit:\(chunk.splitRoute!.id)" : nil)
                samples.append(RoofSample(
                    index: chunk.index, type: chunk.type, minX: chunk.frame.minX, maxX: chunk.frame.maxX,
                    topY: chunk.frame.maxY, obstacles: chunk.obstacles.count,
                    hasAbility: chunk.collectibles.contains { $0.kind == .ability },
                    hasSplit: splitStarts,
                    setPiece: chunk.citySetPiece, isSetPieceExit: chunk.isSetPieceExit,
                    hasCast: chunk.cityCast != nil, forcedSlide: chunk.forcesDownhillSlide,
                    isSpecialPlan: builder.endlessPlanRecords[chunk.index]?.isSpecial ?? false,
                    stretch: stretch
                ))
            }
            probe += 300
        }
        _ = world
        return samples.sorted { $0.index < $1.index }.filter { $0.minX < untilX }
    }

    // MARK: - Metrics

    private struct BandStats {
        var roofs = 0
        var ordinary = 0
        var breathing = 0
        var loadSeconds = 0.0
        var seconds = 0.0
        var longestStreak = 0
        var gapTotal = 0.0
        var gapCount = 0
        var shortestGap = Double.infinity
        var punctuationOverlaps = 0
        var rewardOnHeavy = 0
        var rewardOnPunctuation = 0
        var maxOnScreenHazards = 0
        var maxOnScreenRewards = 0
        var multiRewardFrames = 0
        var onScreenSamples = 0
        var runs = 0

        mutating func merge(_ other: BandStats) {
            roofs += other.roofs; ordinary += other.ordinary; breathing += other.breathing
            loadSeconds += other.loadSeconds; seconds += other.seconds
            longestStreak = max(longestStreak, other.longestStreak)
            gapTotal += other.gapTotal; gapCount += other.gapCount
            shortestGap = min(shortestGap, other.shortestGap)
            punctuationOverlaps += other.punctuationOverlaps
            rewardOnHeavy += other.rewardOnHeavy; rewardOnPunctuation += other.rewardOnPunctuation
            maxOnScreenHazards = max(maxOnScreenHazards, other.maxOnScreenHazards)
            maxOnScreenRewards = max(maxOnScreenRewards, other.maxOnScreenRewards)
            multiRewardFrames += other.multiRewardFrames; onScreenSamples += other.onScreenSamples
            runs += other.runs
        }
    }

    private static let bands: [(String, Range<Int>)] = [
        ("0-400", 0..<400), ("400-1600", 400..<1_600), ("1600-3200", 1_600..<3_200), ("3200-4000", 3_200..<4_000)
    ]

    private func band(for meters: Int) -> Int? {
        Self.bands.firstIndex { $0.1.contains(meters) }
    }

    private func measure(_ scored: [ScoredRoof], viewWidth: CGFloat, into stats: inout [BandStats]) {
        for i in stats.indices { stats[i].runs += 1 }
        // The opening office and first roof are the fixed intro and are skipped.
        var streak = 0
        var sinceLastStreak: Double?
        var previousPunctuation: ScoredRoof?
        for roof in scored where roof.sample.index >= 2 {
            let isPunctuationRoof = roof.punctuation
            defer { previousPunctuation = roof }
            guard let b = band(for: roof.sample.meters) else { continue }
            stats[b].roofs += 1
            stats[b].loadSeconds += Double(roof.skeleton) * roof.seconds
            stats[b].seconds += roof.seconds
            if roof.ordinary {
                stats[b].ordinary += 1
                if roof.skeleton <= 1 { stats[b].breathing += 1 }
            }
            if roof.reward > 0 && roof.skeleton >= 3 { stats[b].rewardOnHeavy += 1 }
            if roof.reward > 0 && roof.punctuation { stats[b].rewardOnPunctuation += 1 }
            // Two punctuation roofs back to back count as an overlap unless they belong to one stretch.
            if roof.punctuation, let prev = previousPunctuation, prev.punctuation,
               roof.sample.stretch == nil || roof.sample.stretch != prev.sample.stretch {
                stats[b].punctuationOverlaps += 1
            }

            // A multi-roof stretch keeps its own internal rhythm and is not split into streaks.
            let high = roof.skeleton >= 3 && roof.sample.stretch == nil
            if high {
                if streak == 0, let gap = sinceLastStreak {
                    stats[b].gapTotal += gap
                    stats[b].gapCount += 1
                    stats[b].shortestGap = min(stats[b].shortestGap, gap)
                }
                streak += 1
                stats[b].longestStreak = max(stats[b].longestStreak, streak)
                sinceLastStreak = 0
            } else {
                streak = 0
                if sinceLastStreak != nil { sinceLastStreak! += roof.seconds }
            }
        }

        // On-screen information, sampled every 120 points with the runner 36% across the view.
        let lastX = scored.last?.sample.maxX ?? 0
        var x: CGFloat = 400
        while x < lastX - viewWidth {
            let left = x - viewWidth * 0.36, right = left + viewWidth
            var hazards = 0, rewards = 0
            for roof in scored {
                let s = roof.sample
                guard s.maxX >= left, s.minX <= right else { continue }
                hazards += s.obstacles
                if roof.punctuation { hazards += 1 }
                // The gap into a roof is a hazard once its takeoff edge is on screen.
                if s.minX >= left && s.minX <= right && s.index >= 2 { hazards += 1 }
                rewards += roof.reward
            }
            if let b = band(for: Int(x / 10)) {
                stats[b].maxOnScreenHazards = max(stats[b].maxOnScreenHazards, hazards)
                stats[b].maxOnScreenRewards = max(stats[b].maxOnScreenRewards, rewards)
                if rewards > 1 { stats[b].multiRewardFrames += 1 }
                stats[b].onScreenSamples += 1
            }
            x += 120
        }
    }

    private func report(_ title: String, _ stats: [BandStats]) {
        print("PACING \(title)")
        for (i, s) in stats.enumerated() {
            let breath = s.ordinary > 0 ? Double(s.breathing) / Double(s.ordinary) : 0
            let load = s.seconds > 0 ? s.loadSeconds / s.seconds : 0
            let avgGap = s.gapCount > 0 ? s.gapTotal / Double(s.gapCount) : 0
            let shortest = s.shortestGap.isFinite ? String(format: "%.1f", s.shortestGap) : "-"
            let multi = s.onScreenSamples > 0 ? Double(s.multiRewardFrames) / Double(s.onScreenSamples) : 0
            let overlapsPerRun = s.runs > 0 ? Double(s.punctuationOverlaps) / Double(s.runs) : 0
            print(String(format: "PACING   %@ roofs=%d ordinary=%d breathing=%.0f%% load/s=%.2f longestStreak=%d streakGap min/avg=",
                         Self.bands[i].0, s.roofs, s.ordinary, breath * 100, load, s.longestStreak)
                  + "\(shortest)/" + String(format: "%.1fs punctOverlap/run=%.2f rewardOnHeavy=%d rewardOnPunct=%d onScreen hazardsMax=%d rewardsMax=%d multiReward=%.0f%%",
                         avgGap, overlapsPerRun, s.rewardOnHeavy, s.rewardOnPunctuation,
                         s.maxOnScreenHazards, s.maxOnScreenRewards, multi * 100))
        }
    }

    // MARK: - Tests

    func testPacingScoresAreDeterministic() {
        let a = generate(seed: 5, city: .tokyo, theme: .rain, speed: 410, untilX: 8_000)
        let b = generate(seed: 5, city: .tokyo, theme: .rain, speed: 410, untilX: 8_000)
        let sa = score(a, speed: 410), sb = score(b, speed: 410)
        XCTAssertEqual(sa.map(\.skeleton), sb.map(\.skeleton))
        XCTAssertEqual(sa.map(\.reward), sb.map(\.reward))
        XCTAssertFalse(sa.isEmpty)
        XCTAssertTrue(sa.allSatisfy { $0.skeleton >= 1 })
    }

    func testPacingBaselineReport() throws {
        guard ProcessInfo.processInfo.environment["VERGE_PACING_BASELINE"] == "1" else {
            throw XCTSkip("Set TEST_RUNNER_VERGE_PACING_BASELINE=1 to print the pacing baseline.")
        }
        let seeds: [UInt64] = [11, 12, 13]
        let viewWidth: CGFloat = 480 * 1.06
        for speed: CGFloat in [410, 500] {
            var total = Array(repeating: BandStats(), count: Self.bands.count)
            var perCityBreathing: [String: [Double]] = [:]
            for city in GameCity.allCases {
                var cityStats = Array(repeating: BandStats(), count: Self.bands.count)
                for theme in GameTheme.allCases {
                    for seed in seeds {
                        let roofs = generate(seed: seed, city: city, theme: theme, speed: speed, untilX: 40_000)
                        measure(score(roofs, speed: speed), viewWidth: viewWidth, into: &cityStats)
                    }
                }
                perCityBreathing[city.rawValue] = cityStats.map { $0.ordinary > 0 ? Double($0.breathing) / Double($0.ordinary) : 0 }
                for i in total.indices { total[i].merge(cityStats[i]) }
            }
            report("speed=\(Int(speed)) all cities, 5 themes, seeds \(seeds)", total)
            for city in GameCity.allCases {
                let rates = perCityBreathing[city.rawValue]!.map { String(format: "%.0f%%", $0 * 100) }.joined(separator: " / ")
                print("PACING   breathing \(city.rawValue) @\(Int(speed)) by band: \(rates)")
            }
        }
    }
}
