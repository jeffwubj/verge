import XCTest
@testable import Verge

final class CityDistrictTests: XCTestCase {
    func testEveryCityHasFourValidDistricts() {
        XCTAssertEqual(CityDistrictCatalog.metersPerDistrict, 400)

        for city in GameCity.allCases {
            let districts = CityDistrictCatalog.districts(for: city)
            XCTAssertEqual(districts.count, 4, "\(city) should have exactly 4 districts")

            var seenKeys = Set<String>()
            var previousSpeedBonus = -1.0
            for (expectedIndex, district) in districts.enumerated() {
                XCTAssertEqual(district.index, expectedIndex, "\(city) district index mismatch")
                XCTAssertFalse(district.nameKey.isEmpty, "\(city) district nameKey should not be empty")
                XCTAssertTrue(seenKeys.insert(district.nameKey).inserted, "\(city) has duplicate nameKey \(district.nameKey)")
                XCTAssertGreaterThanOrEqual(district.trafficChance, 0.0, "\(city) \(district.nameKey)")
                XCTAssertLessThanOrEqual(district.trafficChance, 0.65, "\(city) \(district.nameKey)")
                XCTAssertGreaterThanOrEqual(district.skyTintStrength, 0.0, "\(city) \(district.nameKey)")
                XCTAssertLessThanOrEqual(district.skyTintStrength, 0.45, "\(city) \(district.nameKey)")
                XCTAssertGreaterThanOrEqual(district.speedBonusScale, 0.0, "\(city) \(district.nameKey)")
                XCTAssertGreaterThan(district.speedBonusScale, previousSpeedBonus, "\(city) speed bonus should escalate")
                XCTAssertGreaterThanOrEqual(district.overheadBonusScale, 1.0, "\(city) \(district.nameKey)")
                previousSpeedBonus = district.speedBonusScale
            }
        }
    }

    func testDistrictTransitionsAndLapWrapping() {
        for city in GameCity.allCases {
            let districts = CityDistrictCatalog.districts(for: city)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 0), districts[0])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 0), 0)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 0), 1)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 399), districts[0])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 399), 0)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 399), 1)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 400), districts[1])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 400), 1)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 400), 1)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 800), districts[2])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 800), 2)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 800), 1)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 1200), districts[3])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 1200), 3)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 1200), 1)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 1599), districts[3])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 1599), 3)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 1599), 1)

            // Wraps smoothly at 1600m into lap 2.
            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 1600), districts[0])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 1600), 4)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 1600), 2)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 2000), districts[1])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 2000), 5)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 2000), 2)

            XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: 3200), districts[0])
            XCTAssertEqual(CityDistrictCatalog.districtIndex(for: 3200), 8)
            XCTAssertEqual(CityDistrictCatalog.lap(for: 3200), 3)
        }
    }

    func testNegativeDistancesClampToDistrictZero() {
        for city in GameCity.allCases {
            let first = CityDistrictCatalog.districts(for: city)[0]
            for negativeDistance in [-1, -400, -10_000, Int.min + 1] {
                XCTAssertEqual(CityDistrictCatalog.district(for: city, distanceMeters: negativeDistance), first)
                XCTAssertEqual(CityDistrictCatalog.districtIndex(for: negativeDistance), 0)
                XCTAssertEqual(CityDistrictCatalog.lap(for: negativeDistance), 1)
            }
        }
    }

    func testHeroCityOpeningDistrictsAndCatalogKeys() {
        let beijing = CityDistrictCatalog.districts(for: .beijing)
        XCTAssertEqual(beijing.map(\.nameKey), ["bj_hutong", "bj_ring2", "bj_cbd", "bj_changan"])
        XCTAssertEqual(beijing[0].primaryStyle, .beijingHutong)
        XCTAssertEqual(beijing[1].primaryStyle, .trafficOverpass)
        XCTAssertEqual(beijing[2].primaryStyle, .classicOffice)
        XCTAssertEqual(beijing[3].primaryStyle, .beijingHutong)

        let bangkok = CityDistrictCatalog.districts(for: .bangkok)
        XCTAssertEqual(bangkok.map(\.nameKey), ["bkk_traffic", "bkk_bts", "bkk_market", "bkk_river"])
        XCTAssertEqual(bangkok[0].primaryStyle, .trafficOverpass)
        XCTAssertEqual(bangkok[0].trafficChance, 0.60)
        XCTAssertEqual(bangkok[1].primaryStyle, .bangkokBTS)
        XCTAssertEqual(bangkok[2].primaryStyle, .bangkokNightMarket)
        XCTAssertEqual(bangkok[3].primaryStyle, .bangkokBTS)

        let newYork = CityDistrictCatalog.districts(for: .newYork)
        XCTAssertEqual(newYork.map(\.nameKey), ["ny_brownstone", "ny_bridge", "ny_times", "ny_spire"])
        XCTAssertEqual(newYork[0].primaryStyle, .newYorkBrownstone)
        XCTAssertEqual(newYork[1].primaryStyle, .trafficOverpass)
        XCTAssertEqual(newYork[2].primaryStyle, .timesSquare)
        XCTAssertEqual(newYork[3].primaryStyle, .newYorkBrownstone)

        let genericCities: [GameCity] = [.shanghai, .losAngeles, .sanFrancisco, .london, .barcelona, .newDelhi]
        for city in genericCities {
            let districts = CityDistrictCatalog.districts(for: city)
            XCTAssertEqual(districts.map(\.nameKey), ["generic_downtown", "generic_traffic", "generic_neon", "generic_express"])
            XCTAssertEqual(districts[0].primaryStyle, .cityAccent)
            XCTAssertEqual(districts[1].primaryStyle, .trafficOverpass)
            XCTAssertEqual(districts[2].primaryStyle, .timesSquare)
            XCTAssertEqual(districts[3].primaryStyle, .cityAccent)
            XCTAssertEqual(districts[0].skyTintHex, city.profile.skyAccentHex)
        }
    }

    func testCityDistrictInitClampsOutOfRangeValues() {
        let clampedLow = CityDistrict(
            index: 0,
            nameKey: "low",
            primaryStyle: .classicOffice,
            secondaryStyle: .cityAccent,
            trafficChance: -0.5,
            speedBonusScale: -0.2,
            skyTintHex: 0x000000,
            skyTintStrength: -0.1,
            overheadBonusScale: -1.0
        )
        XCTAssertEqual(clampedLow.trafficChance, 0.0)
        XCTAssertEqual(clampedLow.speedBonusScale, 0.0)
        XCTAssertEqual(clampedLow.skyTintStrength, 0.0)
        XCTAssertEqual(clampedLow.overheadBonusScale, 0.0)

        let clampedHigh = CityDistrict(
            index: 1,
            nameKey: "high",
            primaryStyle: .trafficOverpass,
            secondaryStyle: .timesSquare,
            trafficChance: 1.5,
            speedBonusScale: 0.25,
            skyTintHex: 0xFFFFFF,
            skyTintStrength: 0.9,
            overheadBonusScale: 2.0
        )
        XCTAssertEqual(clampedHigh.trafficChance, 0.65)
        XCTAssertEqual(clampedHigh.speedBonusScale, 0.25)
        XCTAssertEqual(clampedHigh.skyTintStrength, 0.45)
        XCTAssertEqual(clampedHigh.overheadBonusScale, 2.0)
    }
}
