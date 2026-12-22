import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class CityCastEncounterTests: XCTestCase {
    private var retained: [SKNode] = []

    private func build(city: GameCity, seed: UInt64, mode: LevelGenerationMode, untilX: CGFloat) -> LevelBuilder {
        let world = SKNode(), front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                      modifiers: .combine(city: city, theme: city.recommendedTheme), mode: mode)
        var probe: CGFloat = 0
        while probe < untilX {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 220), playerVelocityX: 360,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            probe += 350
        }
        return builder
    }

    func testEveryCityFieldsItsLeadCharacterAfterTheFirstBoss() {
        for city in GameCity.allCases {
            let builder = build(city: city, seed: 3, mode: .endless, untilX: 32_000)
            let firstBoss = builder.chunks.first { $0.bossState != nil }
            XCTAssertNotNil(firstBoss, "\(city) never reached the first boss")
            let casts = builder.chunks.compactMap(\.cityCast)
            XCTAssertFalse(casts.isEmpty, "\(city) placed no character")
            let lead = CityCast.characters(for: city).first { $0.billing == .lead }
            XCTAssertEqual(casts.first?.character.id, lead?.id, "\(city)")
            if let firstBoss {
                XCTAssertGreaterThan(casts.first?.figure.position.x ?? 0, firstBoss.frame.maxX, "\(city) showed a character before the first boss was passed")
            }
            for cast in casts {
                XCTAssertEqual(cast.character.city, city)
                XCTAssertGreaterThanOrEqual(cast.telegraphSeconds, 0.8)
                XCTAssertEqual(cast.character.artCharacter.city, city)
            }
        }
    }

    func testDailyModeDoesNotGainCharacters() {
        let builder = build(city: .beijing, seed: 3, mode: .legacy, untilX: 32_000)
        XCTAssertTrue(builder.chunks.allSatisfy { $0.cityCast == nil })
    }

    func testSlideJumpAndLeaveMarkEachHaveOneSafeResponse() {
        let roof: CGFloat = 100
        let standing = CGRect(x: 0, y: roof, width: GameConfig.playerWidth, height: GameConfig.playerHeight)
        for city in [GameCity.beijing, .newYork, .losAngeles] {
            let builder = build(city: city, seed: 5, mode: .endless, untilX: 32_000)
            guard let chunk = builder.chunks.first(where: { $0.cityCast != nil }),
                  var cast = chunk.cityCast else {
                XCTFail("\(city) missing character")
                continue
            }
            cast.phase = .striking
            let hazard = cast.hazardRect
            // Feet stay on the roof. A slide is shorter than a standing runner.
            let onHazard = CGRect(x: hazard.midX - 4, y: chunk.frame.maxY, width: GameConfig.playerWidth, height: GameConfig.playerHeight)
            switch cast.character.dodge {
            case .slide:
                XCTAssertTrue(cast.hits(runner: onHazard, sliding: false, grounded: true))
                XCTAssertFalse(cast.hits(runner: onHazard, sliding: true, grounded: true))
            case .jump:
                XCTAssertTrue(cast.hits(runner: onHazard, sliding: false, grounded: true))
                let airborne = onHazard.offsetBy(dx: 0, dy: 40)
                XCTAssertFalse(cast.hits(runner: airborne, sliding: false, grounded: false))
            case .leaveMark:
                XCTAssertTrue(cast.hits(runner: onHazard, sliding: false, grounded: true))
                let away = onHazard.offsetBy(dx: -hazard.width - 20, dy: 0)
                XCTAssertFalse(cast.hits(runner: away, sliding: false, grounded: true))
            }
            _ = standing
        }
    }

    func testArtAttackMatchesTheRosterDodge() {
        for character in CityCast.characters(for: .beijing) + CityCast.characters(for: .tokyo) + CityCast.characters(for: .sanFrancisco) {
            let attack = character.artCharacter.attack
            switch character.dodge {
            case .slide: XCTAssertEqual(attack, .heldAtStandingHeight, character.id)
            case .jump: XCTAssertEqual(attack, .lowSweepOrBodyBlock, character.id)
            case .leaveMark: XCTAssertEqual(attack, .markOnRoof, character.id)
            }
        }
    }
}
