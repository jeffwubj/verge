import SpriteKit
import XCTest
@testable import Verge

/// Endless city characters stay occasional: none before the first boss is passed, about one every
/// 600 to 900 m afterwards, no long silence, and both characters of a city over a long run.
@MainActor
final class CityCastFrequencyTests: XCTestCase {
    private var retained: [SKNode] = []

    private struct Meeting {
        let meters: Int
        let character: CityCastCharacter
        let chunk: SequenceChunk
        let figureX: CGFloat
        let hazard: CGRect
    }

    /// Builds the run the way play does and keeps every chunk, so a character is judged on the
    /// roof it was placed on rather than on whatever is still alive at the end of the probe.
    private func run(city: GameCity, seed: UInt64, untilMeters: Int) -> (builder: LevelBuilder, meetings: [Meeting], bosses: [CGRect]) {
        let world = SKNode(), front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                      modifiers: .combine(city: city, theme: city.recommendedTheme), mode: .endless)
        var meetings: [Meeting] = []
        var bosses: [CGRect] = []
        var seen = Set<Int>()
        var probe: CGFloat = 0
        let untilX = CGFloat(untilMeters * 10)
        while probe < untilX {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 200), playerVelocityX: 360,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            for chunk in builder.chunks where !seen.contains(chunk.index) {
                seen.insert(chunk.index)
                if chunk.bossState != nil { bosses.append(chunk.frame) }
                if let cast = chunk.cityCast {
                    meetings.append(Meeting(
                        meters: Int((cast.figure.position.x / 10).rounded()),
                        character: cast.character,
                        chunk: chunk,
                        figureX: cast.figure.position.x,
                        hazard: cast.hazardRect
                    ))
                }
            }
            probe += 350
        }
        return (builder, meetings, bosses)
    }

    func testCharactersStayOccasionalAfterTheFirstBossAndShowBothOfTheCity() {
        XCTAssertEqual(CityCastRules.leadIntroductionMeters, 1_800)
        XCTAssertEqual(CityCastRules.minimumSpacingMeters, 600)
        for city in GameCity.allCases {
            for seed: UInt64 in [1, 2, 3, 4] {
                let sample = run(city: city, seed: seed, untilMeters: 5_400)
                let firstBoss = sample.bosses.first
                XCTAssertNotNil(firstBoss, "\(city) seed \(seed) never reached the first boss")
                let startMeters = max(CityCastRules.leadIntroductionMeters, Int(((firstBoss?.maxX ?? 17_000) / 10).rounded()))
                let label = "\(city) seed \(seed)"

                XCTAssertTrue(sample.meetings.allSatisfy { $0.meters >= startMeters },
                              "\(label) showed a character before the first boss was passed")
                XCTAssertEqual(sample.meetings.first?.character.billing, .lead, "\(label) did not open with the lead")

                let billings = sample.meetings.map(\.character.billing)
                for pair in zip(billings, billings.dropFirst()) {
                    XCTAssertNotEqual(pair.0, pair.1, "\(label) repeated a character")
                }
                XCTAssertEqual(Set(sample.meetings.map(\.character.id)).count, CityCastRules.charactersPerCity,
                               "\(label) did not show both characters by 5400 m")
                if let second = sample.meetings.first(where: { $0.character.billing == .second }) {
                    XCTAssertGreaterThanOrEqual(second.meters, CityCastRules.secondIntroductionMeters, "\(label)")
                } else {
                    XCTFail("\(label) never showed the second character")
                }

                let positions = sample.meetings.map(\.meters)
                for pair in zip(positions, positions.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(pair.1 - pair.0, CityCastRules.minimumSpacingMeters,
                                                "\(label) placed characters \(pair.1 - pair.0) m apart")
                }
                let spanKm = Double(5_400 - startMeters) / 1_000
                let perKm = Double(sample.meetings.count) / spanKm
                XCTAssertGreaterThanOrEqual(perKm, 1.0, "\(label) was quieter than one character per kilometer (\(perKm))")
                XCTAssertLessThanOrEqual(perKm, 2.2, "\(label) was busier than the occasional rhythm (\(perKm))")

                var previous = startMeters
                var widest = 0
                var widestRange: ClosedRange<Int> = startMeters...startMeters
                for meters in positions {
                    if meters - previous > widest {
                        widest = meters - previous
                        widestRange = previous...meters
                    }
                    previous = meters
                }
                if 5_400 - previous > widest {
                    widest = 5_400 - previous
                    widestRange = previous...5_400
                }
                let spannedTerrainTheatre = sample.builder.chunks.contains { chunk in
                    guard let kind = chunk.citySetPiece, kind.isTerrainTheatre else { return false }
                    let chunkMeters = Int((chunk.frame.midX / 10).rounded())
                    return widestRange.contains(chunkMeters)
                }
                let limit = spannedTerrainTheatre ? 1_200 : 1_000
                XCTAssertLessThanOrEqual(widest, limit, "\(label) left a \(widest) m gap between characters (limit \(limit))")

                for meeting in sample.meetings {
                    assertFair(meeting, bosses: sample.bosses, label: label)
                }
            }
        }
    }

    func testDailyRunsStillPlaceNoCharacters() {
        let world = SKNode(), front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameCity.beijing.recommendedTheme.palette)
        builder.reset(theme: GameCity.beijing.recommendedTheme.palette, seed: 3,
                      modifiers: .combine(city: .beijing, theme: GameCity.beijing.recommendedTheme), mode: .legacy)
        var probe: CGFloat = 0
        var sawCharacter = false
        while probe < 32_000 {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 200), playerVelocityX: 360,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            if builder.chunks.contains(where: { $0.cityCast != nil }) { sawCharacter = true }
            probe += 350
        }
        XCTAssertFalse(sawCharacter, "daily generation must not gain iconic characters")
    }

    private func assertFair(_ meeting: Meeting, bosses: [CGRect], label: String) {
        let chunk = meeting.chunk
        XCTAssertEqual(chunk.type, .roof, "\(label) placed a character off a roof")
        XCTAssertNil(chunk.bossState, "\(label)")
        XCTAssertFalse(chunk.isTrafficOverpass, "\(label) placed a character on traffic")
        XCTAssertNil(chunk.splitRoute, "\(label) placed a character on a split roof")
        XCTAssertFalse(chunk.forcesDownhillSlide, "\(label) placed a character on a slope")
        XCTAssertGreaterThanOrEqual(chunk.frame.width, 240, "\(label)")
        if chunk.citySetPiece != nil {
            XCTAssertFalse(chunk.isSetPieceBoat, "\(label) placed a character on a boat")
            XCTAssertTrue(chunk.waterRects.isEmpty, "\(label) placed a character over water")
            XCTAssertNil(chunk.collapseState, "\(label) placed a character on a falling roof")
        }
        XCTAssertGreaterThanOrEqual(
            meeting.hazard.minX, chunk.frame.minX + CityCastRules.landingClearance,
            "\(label) hazard sits on the landing"
        )
        XCTAssertLessThanOrEqual(
            meeting.hazard.maxX, chunk.frame.maxX - CityCastRules.takeoffClearance,
            "\(label) hazard sits on the takeoff lip"
        )
        let clearance = chunk.citySetPiece == nil ? CityCastRules.obstacleClearance : CityCastRules.setPieceObstacleClearance
        for obstacle in chunk.obstacles {
            let clear = obstacle.rect.maxX < meeting.hazard.minX - clearance || obstacle.rect.minX > meeting.hazard.maxX + clearance
            XCTAssertTrue(clear, "\(label) hazard overlaps an obstacle")
        }
        for boss in bosses where boss.minX >= chunk.frame.maxX {
            XCTAssertGreaterThanOrEqual(
                boss.minX - chunk.frame.maxX, CityCastRules.bossApproachClearance,
                "\(label) placed a character inside a boss approach"
            )
        }
        for boss in bosses {
            XCTAssertTrue(meeting.figureX < boss.minX || meeting.figureX > boss.maxX, "\(label) placed a character on a boss roof")
        }
        XCTAssertGreaterThanOrEqual(meeting.character.attack.telegraphSeconds, CityCastRules.minimumTelegraphSeconds)
    }
}
