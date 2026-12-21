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

    func testAllNineCitiesHaveDedicatedNonGenericDistricts() {
        let expectedSpecs: [GameCity: (keys: [String], styles: [ChunkVisualStyle])] = [
            .newYork: (["ny_brownstone", "ny_bridge", "ny_times", "ny_spire"], [.newYorkBrownstone, .trafficOverpass, .timesSquare, .newYorkBrownstone]),
            .losAngeles: (["la_studio", "la_freeway", "la_sunset", "la_coast"], [.laStudio, .trafficOverpass, .laBoulevard, .laStudio]),
            .sanFrancisco: (["sf_ladies", "sf_cable", "sf_bridge", "sf_fog"], [.sfVictorian, .trafficOverpass, .sfGoldenGate, .sfVictorian]),
            .tokyo: (["tyo_shibuya", "tyo_traffic", "tyo_rail", "tyo_tower"], [.tokyoShibuya, .trafficOverpass, .tokyoSuburban, .tokyoShibuya]),
            .london: (["ldn_brick", "ldn_bus", "ldn_tube", "ldn_bigben"], [.londonVictorian, .trafficOverpass, .londonUnderground, .londonVictorian]),
            .barcelona: (["bcn_gothic", "bcn_cabs", "bcn_mosaic", "bcn_coast"], [.barcelonaTerracotta, .trafficOverpass, .barcelonaPromenade, .barcelonaTerracotta]),
            .beijing: (["bj_hutong", "bj_ring2", "bj_cbd", "bj_changan"], [.beijingHutong, .trafficOverpass, .classicOffice, .beijingHutong]),
            .shanghai: (["sh_shikumen", "sh_elevated", "sh_lujiazui", "sh_bund"], [.shanghaiShikumen, .trafficOverpass, .shanghaiLujiazui, .shanghaiShikumen]),
            .bangkok: (["bkk_traffic", "bkk_bts", "bkk_market", "bkk_river"], [.trafficOverpass, .bangkokBTS, .bangkokNightMarket, .bangkokBTS])
        ]

        var allKeys = Set<String>()
        for city in GameCity.allCases {
            guard let spec = expectedSpecs[city] else {
                XCTFail("Missing expected district spec for \(city)")
                continue
            }
            let districts = CityDistrictCatalog.districts(for: city)
            XCTAssertEqual(districts.map(\.nameKey), spec.keys, "\(city) nameKeys")
            XCTAssertEqual(districts.map(\.primaryStyle), spec.styles, "\(city) primaryStyles")
            for district in districts {
                XCTAssertFalse(district.nameKey.hasPrefix("generic_"), "\(city) should not use generic key \(district.nameKey)")
                XCTAssertTrue(allKeys.insert(district.nameKey).inserted, "Duplicate global district key \(district.nameKey)")
            }
        }
        XCTAssertEqual(allKeys.count, 36, "Expected 36 unique district keys across all 9 cities")
        XCTAssertEqual(CityDistrictCatalog.districts(for: .bangkok)[0].trafficChance, 0.60)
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
