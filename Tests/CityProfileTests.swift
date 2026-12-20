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
            .beijing, .shanghai, .newYork, .losAngeles, .sanFrancisco,
            .london, .barcelona, .newDelhi, .bangkok
        ]
        XCTAssertEqual(GameCity.allCases, expectedOrder)
        XCTAssertEqual(GameCity.allCases.count, 9)

        var shortCodes = Set<String>()
        for city in GameCity.allCases {
            XCTAssertTrue(city.isUnlockedForPlay, "\(city) should be unlocked for preview")
            XCTAssertTrue(GameTheme.allCases.contains(city.recommendedTheme))
            XCTAssertEqual(city.assetSubdirectory, "city/\(city.rawValue.lowercased())")
            XCTAssertEqual(city.id, city.rawValue)
            XCTAssertFalse(city.profile.shortCode.isEmpty)
            shortCodes.insert(city.profile.shortCode)
        }
        XCTAssertEqual(shortCodes.count, 9, "Every city should have a unique shortCode")
    }

    func testCityMetadataAndRecommendedThemes() {
        let expectedArtPacks: Set<GameCity> = [.beijing, .newYork, .bangkok]
        let expectedLevels: [GameCity: Int] = [
            .beijing: 1, .newYork: 1, .bangkok: 1,
            .shanghai: 2, .london: 2,
            .sanFrancisco: 3, .losAngeles: 3,
            .barcelona: 4, .newDelhi: 4
        ]
        let expectedThemes: [GameCity: GameTheme] = [
            .beijing: .classic,
            .shanghai: .cyber,
            .newYork: .dusk,
            .losAngeles: .dusk,
            .sanFrancisco: .rain,
            .london: .rain,
            .barcelona: .aurora,
            .newDelhi: .dusk,
            .bangkok: .crimson
        ]
        let expectedCodes: [GameCity: String] = [
            .beijing: "BJ", .shanghai: "SH", .newYork: "NYC",
            .losAngeles: "LA", .sanFrancisco: "SF", .london: "LDN",
            .barcelona: "BCN", .newDelhi: "DEL", .bangkok: "BKK"
        ]

        for city in GameCity.allCases {
            XCTAssertEqual(city.hasCustomArtPack, expectedArtPacks.contains(city), "\(city)")
            XCTAssertEqual(city.requiredLevel, expectedLevels[city], "\(city)")
            XCTAssertEqual(city.recommendedTheme, expectedThemes[city], "\(city)")
            XCTAssertEqual(city.profile.shortCode, expectedCodes[city], "\(city)")
            if expectedArtPacks.contains(city) {
                XCTAssertNil(city.iapProductID, "\(city) should be free sample")
            } else {
                XCTAssertEqual(city.iapProductID, "net.hyperpurity.offtheclock.city.\(city.rawValue)")
            }
        }
    }

    func testPersistenceRoundTripAndDefaultFallback() {
        XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults), .beijing)

        testDefaults.set("nonexistent_city", forKey: GameCity.storageKey)
        XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults), .beijing)

        for city in GameCity.allCases {
            city.save(defaults: testDefaults)
            XCTAssertEqual(GameCity.loadSaved(defaults: testDefaults), city)
        }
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
