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
            XCTAssertNotEqual(first.pattern, base.pattern, "\(city) should shift to its preferred second-lap route after 1600m")
            let weather = LongRunEvolution.plan(from: base, meters: 2_400, city: city, weather: .rain, seed: 12)
            XCTAssertGreaterThanOrEqual(weather.pattern.intensity, 1)
            XCTAssertEqual(weather, LongRunEvolution.plan(from: base, meters: 2_400, city: city, weather: .rain, seed: 12))
        }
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
