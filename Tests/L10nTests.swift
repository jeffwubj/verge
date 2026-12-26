import XCTest
@testable import Verge

final class L10nTests: XCTestCase {
    private var savedLanguage: AppLanguage = .system

    override func setUp() {
        super.setUp()
        savedLanguage = L10n.preferredLanguage
    }

    override func tearDown() {
        L10n.preferredLanguage = savedLanguage
        super.tearDown()
    }

    func testSystemLanguageFollowsFirstSupportedPreferredLanguage() {
        XCTAssertEqual(L10n.systemLanguage(preferred: ["ja-JP", "en-US"]), .ja)
        XCTAssertEqual(L10n.systemLanguage(preferred: ["ko-KR"]), .ko)
        XCTAssertEqual(L10n.systemLanguage(preferred: ["fr-CA"]), .fr)
        XCTAssertEqual(L10n.systemLanguage(preferred: ["es-MX"]), .es)
        XCTAssertEqual(L10n.systemLanguage(preferred: ["zh-Hans-CN"]), .zh)
        // Traditional Chinese devices read the shipped Simplified strings.
        XCTAssertEqual(L10n.systemLanguage(preferred: ["zh-Hant-TW"]), .zh)
        // Unsupported languages are skipped in favor of the next supported one.
        XCTAssertEqual(L10n.systemLanguage(preferred: ["de-DE", "es-ES"]), .es)
        XCTAssertEqual(L10n.systemLanguage(preferred: ["de-DE"]), .en)
        XCTAssertEqual(L10n.systemLanguage(preferred: []), .en)
    }

    func testEveryShippedLanguageResolvesItsOwnTitle() {
        let expected: [AppLanguage: String] = [
            .zh: "准点下班：逃离",
            .ja: "定時退社：脱出",
            .ko: "정시 퇴근: 탈출",
            .en: "OFF THE CLOCK: ESCAPE",
            .fr: "FIN DE SERVICE : ÉVASION",
            .es: "FIN DE JORNADA: ESCAPE"
        ]
        for (language, title) in expected {
            L10n.preferredLanguage = language
            XCTAssertEqual(L10n.appTitle, title, "\(language)")
            XCTAssertFalse(L10n.playButton.isEmpty, "\(language)")
            XCTAssertFalse(L10n.epitaphGapFlavor.isEmpty, "\(language)")
        }
    }

    func testFormattedStringsKeepTheirNumbersInEveryLanguage() {
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            XCTAssertTrue(L10n.surgeReadyCue(75).contains("75"), "\(language)")
            XCTAssertTrue(L10n.missionCompletedToast(shortTitle: "X", xp: 35).contains("35"), "\(language)")
            XCTAssertTrue(L10n.levelUpToast(level: 7).contains("7"), "\(language)")
        }
    }

    func testSalaryReadsAsDollarsInEveryLanguage() {
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            XCTAssertEqual(L10n.salaryText(12345), "$12,345", "\(language)")
            XCTAssertEqual(L10n.salaryText(0), "$0", "\(language)")
            XCTAssertEqual(L10n.salaryGainText(240), "+$240", "\(language)")
            XCTAssertEqual(L10n.milestoneScoreTitle(10000), "$10,000", "\(language)")
        }
    }

    func testPayslipCopyKeepsDistanceAndSalaryInEveryLanguage() {
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            let message = L10n.shareMessage(meters: 1284, salary: 12196, outfitStage: 2, isDaily: false)
            XCTAssertTrue(message.contains(L10n.groupedNumber(1284)), "\(language)")
            XCTAssertTrue(message.contains("$12,196"), "\(language)")
            XCTAssertTrue(message.contains("#OffTheClock"), "\(language)")
            XCTAssertTrue(L10n.shareMessage(meters: 10, salary: 20, outfitStage: 0, isDaily: true).contains("$20"), "\(language)")
            XCTAssertTrue(L10n.bestSalaryLine(5000, isRecord: true, isDaily: false).contains("$5,000"), "\(language)")
            XCTAssertFalse(L10n.payRemark(forSalary: 300).isEmpty, "\(language)")
            XCTAssertNotEqual(L10n.payRemark(forSalary: 300), L10n.payRemark(forSalary: 60000), "\(language)")
        }
    }

    func testTrickCalloutsAreLocalizedInEveryLanguage() {
        L10n.preferredLanguage = .zh
        XCTAssertEqual(L10n.calloutDoubleJump, "二段跳!")
        XCTAssertEqual(L10n.calloutPerfect, "完美起跳!")
        for language in [AppLanguage.zh, .ja, .ko] {
            L10n.preferredLanguage = language
            for callout in [L10n.calloutDoubleJump, L10n.calloutPerfect, L10n.calloutBeatPerfect, L10n.calloutSurge, L10n.calloutBeatSurge, L10n.calloutSlide] {
                XCTAssertFalse(callout.isEmpty, "\(language)")
                XCTAssertNil(callout.range(of: "[A-Z]{3,}", options: .regularExpression), "\(language): \(callout)")
            }
        }
    }

    func testHighlightStringsAreLocalizedInAllSixLanguages() {
        var english: [String] = []
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            let strings = [
                L10n.highlightTitle, L10n.highlightPreparing, L10n.highlightExporting, L10n.highlightSave,
                L10n.highlightShareClip, L10n.highlightSaved, L10n.highlightSaveDenied, L10n.highlightSaveFailed,
                L10n.highlightFailed, L10n.highlightSkippedLowStorage, L10n.highlightDeleteHint,
                L10n.highlightRecordingIndicator, L10n.highlightToggle, L10n.highlightDuration(14)
            ]
            for string in strings {
                XCTAssertFalse(string.isEmpty, "\(language)")
            }
            XCTAssertTrue(L10n.highlightDuration(14).contains("14"), "\(language)")
            if language == .en {
                english = strings
            } else if !english.isEmpty {
                // Every language translates the title and the save/skip copy; "REC" may stay shared.
                XCTAssertNotEqual(strings[0], english[0], "\(language) title")
                XCTAssertNotEqual(strings[9], english[9], "\(language) low storage")
            }
        }
        L10n.preferredLanguage = .zh
        XCTAssertEqual(L10n.highlightTitle, "精彩片段")
    }

    func testIdeographicTitleLayoutCoversChineseJapaneseAndKorean() {
        for language in [AppLanguage.zh, .ja, .ko] {
            L10n.preferredLanguage = language
            XCTAssertTrue(L10n.usesIdeographicTitle, "\(language)")
        }
        for language in [AppLanguage.en, .fr, .es] {
            L10n.preferredLanguage = language
            XCTAssertFalse(L10n.usesIdeographicTitle, "\(language)")
        }
    }

    func testFiveThemeLabelsInAllSixLanguages() {
        let expected: [AppLanguage: [GameTheme: String]] = [
            .zh: [.sunny: "晴天", .day: "白天", .night: "晚上", .rain: "雨", .snow: "雪"],
            .ja: [.sunny: "晴れ", .day: "昼", .night: "夜", .rain: "雨", .snow: "雪"],
            .ko: [.sunny: "맑음", .day: "낮", .night: "밤", .rain: "비", .snow: "눈"],
            .en: [.sunny: "SUNNY", .day: "DAY", .night: "NIGHT", .rain: "RAIN", .snow: "SNOW"],
            .fr: [.sunny: "SOLEIL", .day: "JOUR", .night: "NUIT", .rain: "PLUIE", .snow: "NEIGE"],
            .es: [.sunny: "SOLEADO", .day: "DÍA", .night: "NOCHE", .rain: "LLUVIA", .snow: "NIEVE"]
        ]
        for (language, labels) in expected {
            L10n.preferredLanguage = language
            for theme in GameTheme.allCases {
                XCTAssertEqual(L10n.themeLabel(for: theme), labels[theme], "\(language) \(theme)")
                XCTAssertFalse(L10n.themeEffectLabel(for: theme).isEmpty, "\(language) \(theme) effect")
            }
        }
    }

    func testTokyoCityAndAll36DistrictTitlesAreLocalized() {
        let expectedTokyoLabels: [AppLanguage: String] = [
            .zh: "东京", .ja: "東京", .ko: "도쿄",
            .en: "Tokyo", .fr: "Tokyo", .es: "Tokio"
        ]
        let expectedTokyoTaglines: [AppLanguage: String] = [
            .zh: "霓虹电车 rush", .ja: "ネオン電車", .ko: "네온 전철",
            .en: "Neon rail rush", .fr: "Néons & rails", .es: "Neón y tren"
        ]

        let allDistrictKeys = GameCity.allCases.flatMap { CityDistrictCatalog.districts(for: $0).map(\.nameKey) }
        let eventKeys = GameCity.allCases.flatMap { CityDistrictCatalog.districts(for: $0).compactMap(\.trafficTitleKey) }
        XCTAssertEqual(Set(eventKeys).count, 9)
        XCTAssertEqual(allDistrictKeys.count, 36)
        XCTAssertEqual(Set(allDistrictKeys).count, 36)

        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            XCTAssertEqual(L10n.cityLabel(for: .tokyo), expectedTokyoLabels[language], "\(language)")
            XCTAssertEqual(L10n.cityTagline(for: .tokyo), expectedTokyoTaglines[language], "\(language)")
            for key in allDistrictKeys + eventKeys {
                let localized = L10n.districtTitle(key: key)
                XCTAssertFalse(localized.isEmpty, "\(language) \(key) should not be empty")
                XCTAssertNotEqual(localized, key, "\(language) \(key) should be localized, not raw key")
            }
        }
    }

    func testCityPackFreeBadgeAndMenuOptionsLocalizedInAllSixLanguages() {
        let expectedBadge: [AppLanguage: String] = [
            .zh: "纽约免费",
            .ja: "NY無料",
            .ko: "뉴욕 무료",
            .en: "NYC FREE",
            .fr: "NY GRATUIT",
            .es: "NY GRATIS"
        ]
        for (language, badge) in expectedBadge {
            L10n.preferredLanguage = language
            XCTAssertEqual(L10n.cityPackFreeBadge, badge, "\(language)")
            XCTAssertFalse(L10n.menuOptionsAction.isEmpty, "\(language)")
            XCTAssertFalse(L10n.menuOptionsThemeLabel.isEmpty, "\(language)")
            XCTAssertFalse(L10n.menuOptionsMusicLabel.isEmpty, "\(language)")
        }
    }
}
