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
            .zh: "准点下班",
            .ja: "定時退社",
            .ko: "정시 퇴근",
            .en: "OFF THE CLOCK",
            .fr: "FIN DE SERVICE",
            .es: "FIN DE JORNADA"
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
}
