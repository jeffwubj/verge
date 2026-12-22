import XCTest
@testable import Verge

/// Every city fields two iconic characters, distinct from the boss, with readable dodges and deterministic selection.
final class CityCastTests: XCTestCase {
    func testNineCitiesEachFieldTwoCharacters() {
        XCTAssertEqual(GameCity.allCases.count, 9)
        XCTAssertEqual(CityCast.all.count, 9 * CityCastRules.charactersPerCity)
        for city in GameCity.allCases {
            let cast = city.cast
            XCTAssertEqual(cast.count, CityCastRules.charactersPerCity, "\(city) needs exactly two iconic characters")
            XCTAssertEqual(cast.map(\.billing), [.lead, .second], "\(city) cast is listed lead first")
            for character in cast {
                XCTAssertEqual(character.city, city)
                XCTAssertFalse(character.title.isEmpty, "\(character.id) needs a title")
                XCTAssertFalse(character.silhouette.isEmpty, "\(character.id) needs a silhouette description")
                XCTAssertFalse(character.attack.summary.isEmpty, "\(character.id) attack needs a summary")
                XCTAssertEqual(CityCast.character(id: character.id), character)
            }
        }
        XCTAssertEqual(Set(CityCast.all.map(\.id)).count, CityCast.all.count, "character ids are unique")
    }

    func testCharactersAreCityIconsNotTheBoss() {
        let bossTitles = Set(BossCityStyles.all.map(\.title))
        for character in CityCast.all {
            XCTAssertFalse(bossTitles.contains(character.title), "\(character.title) must not reuse a boss title")
        }
        // The cast stays off the roofs until the first boss is behind the runner, and the second follows the lead.
        XCTAssertGreaterThan(CityCastRules.leadIntroductionMeters, CityCastRules.bossEncounterMeters)
        XCTAssertGreaterThan(CityCastRules.secondIntroductionMeters, CityCastRules.leadIntroductionMeters)
    }

    func testTitlesAreUniqueAcrossAllCities() {
        let titles = CityCast.all.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count, "every cast title is unique")
        let silhouettes = CityCast.all.map(\.silhouette)
        XCTAssertEqual(Set(silhouettes).count, silhouettes.count, "every silhouette reads differently")
        let attackIDs = CityCast.all.map(\.attack.id)
        XCTAssertEqual(Set(attackIDs).count, attackIDs.count, "every attack is its own move")
    }

    func testEachCityUsesTwoDifferentDodges() {
        for city in GameCity.allCases {
            let dodges = city.cast.map(\.dodge)
            XCTAssertEqual(Set(dodges).count, 2, "\(city) characters must ask for different dodges")
        }
        for character in CityCast.all {
            XCTAssertTrue(CityDodge.allCases.contains(character.dodge), "\(character.id) uses a readable dodge")
        }
        XCTAssertEqual(Set(CityCast.all.map(\.dodge)), Set(CityDodge.allCases), "all three dodges appear in the catalog")
    }

    func testEveryAttackTelegraphsForAtLeastTheMinimum() {
        XCTAssertEqual(CityCastRules.minimumTelegraphSeconds, 0.8)
        for character in CityCast.all {
            XCTAssertGreaterThanOrEqual(
                character.attack.telegraphSeconds,
                CityCastRules.minimumTelegraphSeconds,
                "\(character.id) telegraph is too short"
            )
        }
        // The initialiser clamps a too-short telegraph up to the minimum.
        let rushed = CityCastAttack(id: "rushed", summary: "Too fast", dodge: .jump, telegraphSeconds: 0.2)
        XCTAssertEqual(rushed.telegraphSeconds, CityCastRules.minimumTelegraphSeconds)
    }

    func testIntroductionDistances() {
        XCTAssertEqual(CityCastRules.leadIntroductionMeters, 1_800)
        XCTAssertEqual(CityCastRules.secondIntroductionMeters, 2_400)
        for city in GameCity.allCases {
            let lead = city.cast[0]
            let second = city.cast[1]
            XCTAssertEqual(lead.introductionMeters, 1_800)
            XCTAssertEqual(second.introductionMeters, 2_400)

            XCTAssertTrue(CityCast.available(in: city, atMeters: 1_799).isEmpty)
            XCTAssertEqual(CityCast.available(in: city, atMeters: 1_800), [lead])
            XCTAssertEqual(CityCast.available(in: city, atMeters: 1_600), [], "the first boss comes before any character")
            XCTAssertEqual(CityCast.available(in: city, atMeters: 2_399), [lead])
            XCTAssertEqual(CityCast.available(in: city, atMeters: 2_400), [lead, second])

            XCTAssertNil(CityCast.select(city: city, distanceMeters: 0, previous: nil, seed: 1))
            XCTAssertNil(CityCast.select(city: city, distanceMeters: 1_799, previous: nil, seed: 1))
            XCTAssertEqual(CityCast.select(city: city, distanceMeters: 1_800, previous: nil, seed: 1), lead)
        }
    }

    func testSelectionNeverRepeatsThePreviousCharacterWhenAnotherIsAvailable() {
        for city in GameCity.allCases {
            let lead = city.cast[0]
            let second = city.cast[1]
            for seed: UInt64 in [0, 1, 7, 42, 1_234_567, .max] {
                for meters in [2_400, 2_401, 3_000, 5_555, 12_000] {
                    XCTAssertEqual(
                        CityCast.select(city: city, distanceMeters: meters, previous: lead, seed: seed),
                        second,
                        "\(city) at \(meters)m seed \(seed) should follow the lead with the second character"
                    )
                    XCTAssertEqual(
                        CityCast.select(city: city, distanceMeters: meters, previous: second, seed: seed),
                        lead,
                        "\(city) at \(meters)m seed \(seed) should follow the second character with the lead"
                    )
                }
                // Only the lead is available early, so repeating it is unavoidable.
                XCTAssertEqual(CityCast.select(city: city, distanceMeters: 2_000, previous: lead, seed: seed), lead)
                // A previous character from another city never blocks either choice.
                let otherCity = GameCity.allCases.first { $0 != city }!
                let pick = CityCast.select(city: city, distanceMeters: 3_000, previous: otherCity.cast[0], seed: seed)
                XCTAssertNotNil(pick)
                XCTAssertEqual(pick?.city, city)
            }

            // A long chain of picks alternates and never shows the same character twice in a row.
            var previous: CityCastCharacter?
            var seen = Set<String>()
            for step in 0..<40 {
                let meters = 2_400 + step * 137
                let pick = CityCast.select(city: city, distanceMeters: meters, previous: previous, seed: 99)
                XCTAssertNotNil(pick)
                if let previous { XCTAssertNotEqual(pick, previous, "\(city) repeated \(previous.title)") }
                if let pick { seen.insert(pick.id) }
                previous = pick
            }
            XCTAssertEqual(seen.count, 2, "\(city) shows both characters over a long run")
        }
    }

    func testSelectionIsStableForTheSameSeedAndInputs() {
        for city in GameCity.allCases {
            for seed: UInt64 in [0, 3, 2_026, .max] {
                for meters in [1_800, 2_000, 2_400, 2_750, 9_001] {
                    for previous in [nil, city.cast[0], city.cast[1]] as [CityCastCharacter?] {
                        let first = CityCast.select(city: city, distanceMeters: meters, previous: previous, seed: seed)
                        let again = CityCast.select(city: city, distanceMeters: meters, previous: previous, seed: seed)
                        XCTAssertEqual(first, again, "\(city) selection must be deterministic")
                        XCTAssertEqual(
                            CityCast.selectionSeed(city: city, distanceMeters: meters, previous: previous, seed: seed),
                            CityCast.selectionSeed(city: city, distanceMeters: meters, previous: previous, seed: seed)
                        )
                        if let first {
                            XCTAssertTrue(first.isIntroduced(atMeters: meters), "\(first.id) appeared before its introduction")
                        }
                    }
                }
            }
        }

        // With no previous character, the seed decides which of the two appears first; across many
        // seeds both must show up, otherwise the seed is being ignored.
        for city in GameCity.allCases {
            var picks = Set<String>()
            for seed: UInt64 in 0..<64 {
                if let pick = CityCast.select(city: city, distanceMeters: 2_400, previous: nil, seed: seed) {
                    picks.insert(pick.id)
                }
            }
            XCTAssertEqual(picks.count, 2, "\(city) opening pick should vary with the seed")
        }

        // Different cities draw from different streams.
        let seeds = Set(GameCity.allCases.map { CityCast.selectionSeed(city: $0, distanceMeters: 2_400, previous: nil, seed: 5) })
        XCTAssertEqual(seeds.count, GameCity.allCases.count)
    }
}
