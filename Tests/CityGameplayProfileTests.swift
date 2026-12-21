import XCTest
@testable import Verge

final class CityGameplayProfileTests: XCTestCase {
    func testEveryCityHasFourDistrictsAndCollectibles() {
        XCTAssertEqual(GameCity.allCases.count, 9)
        for city in GameCity.allCases {
            let profile = city.gameplayProfile
            XCTAssertEqual(profile.city, city)
            XCTAssertEqual(profile.districts.map(\.index), [0, 1, 2, 3])
            XCTAssertEqual(profile.districts.count, 4)
            XCTAssertFalse(profile.collectibleItemIdentifiers.isEmpty)
            XCTAssertTrue(profile.collectibleItemIdentifiers.allSatisfy { !$0.isEmpty })
            for index in 0..<4 {
                XCTAssertEqual(CityGameplayCatalog.district(for: city, index: index), profile.district(at: index))
            }
        }
    }

    func testLookupIsStable() {
        for city in GameCity.allCases {
            XCTAssertEqual(CityGameplayCatalog.profile(for: city), CityGameplayCatalog.profile(for: city))
            for index in 0..<4 {
                XCTAssertEqual(CityGameplayCatalog.district(for: city, index: index), CityGameplayCatalog.district(for: city, index: index))
            }
        }
    }

    func testIntendedCityIdentitiesRemainDistinct() {
        let primary = GameCity.allCases.map { $0.gameplayProfile.primaryPatternFamily }
        XCTAssertEqual(Set(primary).count, GameCity.allCases.count, "Each city needs a recognizable primary identity")
        XCTAssertEqual(GameCity.tokyo.gameplayProfile.primaryPatternFamily, .slideEmphasis)
        XCTAssertEqual(GameCity.shanghai.gameplayProfile.primaryPatternFamily, .hallwayTransition)
        XCTAssertEqual(GameCity.bangkok.gameplayProfile.primaryPatternFamily, .vehicleRhythm)
        XCTAssertEqual(GameCity.sanFrancisco.gameplayProfile.primaryPatternFamily, .heightChanges)
        XCTAssertEqual(GameCity.barcelona.gameplayProfile.primaryPatternFamily, .shortRoofCadence)
        XCTAssertEqual(GameCity.london.gameplayProfile.primaryPatternFamily, .longRecoveryRun)
    }
}
