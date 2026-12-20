import XCTest
@testable import Verge

final class ThemeSkinTests: XCTestCase {
    func testAllSevenGameThemesHaveNamesAndExpectedRequiredLevels() {
        XCTAssertEqual(GameTheme.allCases.count, 7)

        let expectedLevels: [GameTheme: Int] = [
            .classic: 1,
            .dusk: 1,
            .cyber: 1,
            .rain: 1,
            .aurora: 2,
            .crimson: 3,
            .abyss: 4
        ]

        for theme in GameTheme.allCases {
            XCTAssertFalse(theme.palette.displayName.isEmpty, "\(theme) displayName should not be empty")
            XCTAssertFalse(theme.palette.shortName.isEmpty, "\(theme) shortName should not be empty")
            XCTAssertEqual(theme.requiredLevel, expectedLevels[theme], "Unexpected requiredLevel for \(theme)")
        }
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
