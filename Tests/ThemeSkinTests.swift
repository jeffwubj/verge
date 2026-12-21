import XCTest
@testable import Verge

final class ThemeSkinTests: XCTestCase {
    func testAllFiveGameThemesHaveNamesAndExpectedRequiredLevels() {
        XCTAssertEqual(GameTheme.allCases, [.sunny, .day, .night, .rain, .snow])
        XCTAssertEqual(GameTheme.allCases.count, 5)

        for theme in GameTheme.allCases {
            XCTAssertFalse(theme.palette.displayName.isEmpty, "\(theme) displayName should not be empty")
            XCTAssertFalse(theme.palette.shortName.isEmpty, "\(theme) shortName should not be empty")
            XCTAssertEqual(theme.requiredLevel, 1, "Unexpected requiredLevel for \(theme)")
            XCTAssertTrue(theme.isUnlockedForPlay, "\(theme) should be unlocked for play")
        }

        XCTAssertEqual(GameTheme.snow.palette.weatherKind, .snow)
        XCTAssertEqual(GameTheme.rain.palette.weatherKind, .rain)
        XCTAssertEqual(GameTheme.night.palette.weatherKind, .neon)
        XCTAssertTrue(GameTheme.night.palette.scanlines)
        XCTAssertFalse(GameTheme.sunny.palette.scanlines)
        XCTAssertFalse(GameTheme.day.palette.scanlines)
        XCTAssertFalse(GameTheme.rain.palette.scanlines)
        XCTAssertFalse(GameTheme.snow.palette.scanlines)

        // Night and rain keep atmosphere without washing rooftops, hallways, or the runner.
        XCTAssertLessThanOrEqual(GameTheme.night.palette.tintStrength, 0.40)
        XCTAssertLessThanOrEqual(GameTheme.night.palette.vignetteAlpha, 0.26)
        XCTAssertLessThanOrEqual(GameTheme.rain.palette.tintStrength, 0.36)
        XCTAssertLessThanOrEqual(GameTheme.rain.palette.vignetteAlpha, 0.24)
        XCTAssertLessThan(GameConfig.weatherZ, GameConfig.playerZ)
        XCTAssertLessThan(GameConfig.playerZ, GameConfig.overheadObstacleZ)

        // Unknown raw values default to .day.
        let key = "verge.selectedTheme"
        let previous = UserDefaults.standard.string(forKey: key)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        UserDefaults.standard.set("legacy_unknown", forKey: key)
        XCTAssertEqual(GameTheme.loadSaved(), .day)
    }

    func testAllFiveTrailSkinsHaveMonotonicRequiredLevelsAndUnlockLogic() {
        let skins = TrailSkin.allCases
        XCTAssertEqual(skins.count, 5)

        var previousLevel = 0
        for skin in skins {
            XCTAssertFalse(skin.displayName.isEmpty, "\(skin) displayName should not be empty")
            XCTAssertFalse(skin.shortName.isEmpty, "\(skin) shortName should not be empty")
            XCTAssertGreaterThan(
                skin.requiredLevel,
                previousLevel,
                "Expected requiredLevel for \(skin) to be strictly greater than \(previousLevel)"
            )
            previousLevel = skin.requiredLevel

            XCTAssertFalse(skin.isUnlocked(forLevel: skin.requiredLevel - 1))
            XCTAssertTrue(skin.isUnlocked(forLevel: skin.requiredLevel))
            XCTAssertTrue(skin.isUnlocked(forLevel: skin.requiredLevel + 1))
        }
    }
}
