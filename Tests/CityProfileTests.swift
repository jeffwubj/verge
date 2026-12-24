import XCTest
@testable import Verge

final class CityProfileTests: XCTestCase {
    private var savedLanguage: AppLanguage = .system
    private var defaultsSuiteName: String!
    private var testDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        savedLanguage = L10n.preferredLanguage
        defaultsSuiteName = "verge.tests.city.\(UUID().uuidString)"
        testDefaults = UserDefaults(suiteName: defaultsSuiteName)
    }

    override func tearDown() {
        L10n.preferredLanguage = savedLanguage
        testDefaults.removePersistentDomain(forName: defaultsSuiteName)
        testDefaults = nil
        defaultsSuiteName = nil
        super.tearDown()
    }

    func testAllNineCitiesExistInOrderAndAreUnlockedForPreview() {
        let expectedOrder: [GameCity] = [
            .newYork, .losAngeles, .sanFrancisco, .tokyo,
            .london, .barcelona, .beijing, .shanghai, .bangkok
        ]
        XCTAssertEqual(GameCity.allCases, expectedOrder)
        XCTAssertEqual(GameCity.allCases.count, 9)
        XCTAssertEqual(GameCity.allCases[0], .newYork)
        XCTAssertEqual(GameCity.allCases[1], .losAngeles)
        XCTAssertEqual(GameCity.allCases[2], .sanFrancisco)

        var shortCodes = Set<String>()
        for city in GameCity.allCases {
            XCTAssertTrue(city.isPlayable(ownsCityPack: true), "\(city) should be playable with the pack")
            XCTAssertTrue(GameTheme.allCases.contains(city.recommendedTheme))
            XCTAssertEqual(city.assetSubdirectory, "city/\(city.rawValue.lowercased())")
            XCTAssertEqual(city.id, city.rawValue)
            XCTAssertFalse(city.profile.shortCode.isEmpty)
            shortCodes.insert(city.profile.shortCode)
        }
        XCTAssertEqual(shortCodes.count, 9, "Every city should have a unique shortCode")
    }

    func testCityMetadataAndRecommendedThemes() {
        let expectedLevels: [GameCity: Int] = [
            .newYork: 1, .tokyo: 1, .beijing: 1, .bangkok: 1,
            .london: 2, .shanghai: 2,
            .losAngeles: 3, .sanFrancisco: 3,
            .barcelona: 4
        ]
        let expectedThemes: [GameCity: GameTheme] = [
            .newYork: .sunny,
            .losAngeles: .sunny,
            .sanFrancisco: .rain,
            .tokyo: .night,
            .london: .rain,
            .barcelona: .sunny,
            .beijing: .day,
            .shanghai: .night,
            .bangkok: .night
        ]
        let expectedCodes: [GameCity: String] = [
            .newYork: "NYC", .losAngeles: "LA", .sanFrancisco: "SF",
            .tokyo: "TYO", .london: "LDN", .barcelona: "BCN",
            .beijing: "BJ", .shanghai: "SH", .bangkok: "BKK"
        ]

        for city in GameCity.allCases {
            XCTAssertTrue(city.hasCustomArtPack, "\(city) should have a custom art pack")
            XCTAssertEqual(city.requiredLevel, expectedLevels[city], "\(city)")
            XCTAssertEqual(city.recommendedTheme, expectedThemes[city], "\(city)")
            XCTAssertEqual(city.profile.shortCode, expectedCodes[city], "\(city)")
        }

        let tokyo = GameCity.tokyo.profile
        XCTAssertEqual(tokyo.speedScale, 1.04)
        XCTAssertEqual(tokyo.fallSpeedScale, 1.0)
        XCTAssertEqual(tokyo.perfectEdgeWindowScale, 1.08)
        XCTAssertEqual(tokyo.energyGainScale, 1.08)
        XCTAssertEqual(tokyo.flightPickupDensityScale, 1.15)
        XCTAssertEqual(tokyo.weights.hallway, 1.35)
        XCTAssertEqual(tokyo.weights.overheadRateScale, 1.25)
        XCTAssertEqual(tokyo.skyAccentHex, 0xFF5C8A)
    }

    func testPersistenceRoundTripAndDefaultFallback() {
        XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults), .newYork)

        testDefaults.set("nonexistent_city", forKey: GameCity.storageKey)
        XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults), .newYork)

        for city in GameCity.allCases {
            city.save(defaults: testDefaults)
            // Owning the pack, every saved city comes back as saved.
            XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults, ownsCityPack: true), city)
            // Without it, a paid city saved by an earlier build falls back to New York.
            XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults, ownsCityPack: false), city.isFreeCity ? city : .newYork)
        }
    }

    func testOnlyNewYorkIsFreeAndThePackOpensEveryCity() {
        XCTAssertEqual(GameCity.allCases.filter(\.isFreeCity), [.newYork])
        XCTAssertEqual(GameCity.paidCities.count, 8)
        XCTAssertFalse(GameCity.paidCities.contains(.newYork))
        for city in GameCity.allCases {
            XCTAssertEqual(city.isPlayable(ownsCityPack: false), city == .newYork, "\(city)")
            XCTAssertTrue(city.isPlayable(ownsCityPack: true), "\(city)")
        }
        XCTAssertEqual(CityPack.productID, "net.hyperpurity.offtheclock.cities.pack")
    }

    func testUnplayableCityFallsBackToNewYork() {
        XCTAssertEqual(GameCity.playableCity(.tokyo, ownsCityPack: false), .newYork)
        XCTAssertEqual(GameCity.playableCity(.tokyo, ownsCityPack: true), .tokyo)
        XCTAssertEqual(GameCity.playableCity(.newYork, ownsCityPack: false), .newYork)
    }

    @MainActor
    func testAssetManifestSwitchingCitiesClearsCachesSafely() {
        let manifest = AssetManifest.shared
        let originalCity = manifest.activeCity
        defer { manifest.setActiveCity(originalCity) }

        manifest.setActiveCity(.beijing)
        let firstTexture = manifest.texture(named: "player")
        let cachedTexture = manifest.texture(named: "player")
        XCTAssertTrue(firstTexture === cachedTexture, "Same city should reuse cached texture")

        // Setting the same city again should not churn caches.
        manifest.setActiveCity(.beijing)
        let unchangedCityTexture = manifest.texture(named: "player")
        XCTAssertTrue(firstTexture === unchangedCityTexture)

        // Switching to a different city must update activeCity and invalidate caches.
        manifest.setActiveCity(.bangkok)
        XCTAssertEqual(manifest.activeCity, .bangkok)
        let afterSwitchTexture = manifest.texture(named: "player")
        XCTAssertFalse(firstTexture === afterSwitchTexture, "Switching city should clear texture cache")
    }

    func testEachCityPackShipsItsOwnSkylineAndLandmarkBuilding() {
        let cities = GameCity.allCases
        var skylineBytes = Set<Data>()
        var landmarkBytes = Set<Data>()
        for city in cities {
            let subdirectory = "images/\(city.assetSubdirectory)"
            let skyline = Bundle.main.url(forResource: "background-trimmed", withExtension: "png", subdirectory: subdirectory)
            let landmark = Bundle.main.url(forResource: "dark_tower-filled", withExtension: "png", subdirectory: subdirectory)
            XCTAssertNotNil(skyline, "\(city) is missing its far skyline")
            XCTAssertNotNil(landmark, "\(city) is missing its landmark building")
            if let skyline, let data = try? Data(contentsOf: skyline) {
                skylineBytes.insert(data)
            }
            if let landmark, let data = try? Data(contentsOf: landmark) {
                landmarkBytes.insert(data)
            }
        }
        XCTAssertEqual(skylineBytes.count, cities.count, "Each city needs a distinct far skyline")
        XCTAssertEqual(landmarkBytes.count, cities.count, "Each city needs a distinct landmark building")

        let sharedTower = Bundle.main.url(forResource: "dark_tower", withExtension: "png", subdirectory: "images")
        let beijingTower = Bundle.main.url(
            forResource: "dark_tower-filled",
            withExtension: "png",
            subdirectory: "images/\(GameCity.beijing.assetSubdirectory)"
        )
        XCTAssertNotNil(sharedTower)
        XCTAssertNotNil(beijingTower)
        if let sharedTower, let beijingTower,
           let sharedData = try? Data(contentsOf: sharedTower),
           let beijingData = try? Data(contentsOf: beijingTower) {
            XCTAssertNotEqual(sharedData, beijingData, "Beijing must not reuse the shared clock tower")
        }
    }

    func testCityAndModifierLocalizationInEveryShippedLanguage() {
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            for city in GameCity.allCases {
                XCTAssertFalse(L10n.cityLabel(for: city).isEmpty, "\(language) \(city) label")
                XCTAssertFalse(L10n.cityTagline(for: city).isEmpty, "\(language) \(city) tagline")
            }
            for theme in GameTheme.allCases {
                XCTAssertFalse(L10n.themeEffectLabel(for: theme).isEmpty, "\(language) \(theme) effect")
            }
            XCTAssertFalse(L10n.shieldSavedCallout.isEmpty, "\(language)")
            XCTAssertFalse(L10n.windTailwindLabel.isEmpty, "\(language)")
            XCTAssertFalse(L10n.windHeadwindLabel.isEmpty, "\(language)")
            XCTAssertFalse(L10n.beatBonusCallout.isEmpty, "\(language)")
            XCTAssertFalse(L10n.artComingSoonTag.isEmpty, "\(language)")
        }
    }
}
