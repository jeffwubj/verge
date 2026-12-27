import SpriteKit
import XCTest
@testable import Verge

/// Every way a run can end must read clearly on the payslip, in every shipped language:
/// no empty strings, no raw keys, and no English text standing in for a translation.
@MainActor
final class DeathEpitaphLocalizationTests: XCTestCase {
    private var savedLanguage: AppLanguage = .system
    private var retained: [SKNode] = []

    /// English first, so every other language can be checked against the English text.
    private static let languages: [AppLanguage] = [.en] + AppLanguage.allCases.filter { $0 != .system && $0 != .en }

    override func setUp() {
        super.setUp()
        savedLanguage = L10n.preferredLanguage
    }

    override func tearDown() {
        L10n.preferredLanguage = savedLanguage
        super.tearDown()
    }

    private func build(city: GameCity, seed: UInt64, untilX: CGFloat) -> LevelBuilder {
        let world = SKNode(), front = SKNode()
        retained = [world, front]
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: city.recommendedTheme.palette)
        builder.reset(theme: city.recommendedTheme.palette, seed: seed,
                      modifiers: .combine(city: city, theme: city.recommendedTheme), mode: .endless)
        var probe: CGFloat = 0
        while probe < untilX {
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 200), playerVelocityX: 360,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 400)
            probe += 350
        }
        return builder
    }

    /// Fails when a line is empty, looks like a key, or repeats the English text in another language.
    private func assertLocalized(_ line: String, english: String, language: AppLanguage, context: String,
                                 file: StaticString = #filePath, line lineNumber: UInt = #line) {
        let label = "\(language) \(context): \(line)"
        XCTAssertFalse(line.trimmingCharacters(in: .whitespaces).isEmpty, label, file: file, line: lineNumber)
        XCTAssertNil(line.range(of: "^[a-z]+([._][A-Za-z]+)+$", options: .regularExpression), "raw key " + label, file: file, line: lineNumber)
        XCTAssertFalse(line.lowercased().contains("epitaph"), "raw key " + label, file: file, line: lineNumber)
        XCTAssertFalse(line.lowercased().contains("citycast"), "raw key " + label, file: file, line: lineNumber)
        if language != .en {
            XCTAssertNotEqual(line, english, "English fallback " + label, file: file, line: lineNumber)
        }
    }

    /// Words that name each dodge, so the card teaches the response that was missed.
    private func dodgeWords(for dodge: CityDodge, language: AppLanguage) -> [String] {
        switch (dodge, language) {
        case (.slide, .zh): return ["滑铲"]
        case (.slide, .ja): return ["スライディング"]
        case (.slide, .ko): return ["슬라이딩"]
        case (.slide, .en): return ["slide", "Slide"]
        case (.slide, .fr): return ["glissade"]
        case (.slide, .es): return ["deslizamiento"]
        case (.jump, .zh): return ["跳"]
        case (.jump, .ja): return ["ジャンプ"]
        case (.jump, .ko): return ["점프"]
        case (.jump, .en): return ["jump", "Jump"]
        case (.jump, .fr): return ["saut"]
        case (.jump, .es): return ["salto"]
        case (.leaveMark, .zh): return ["标记"]
        case (.leaveMark, .ja): return ["印"]
        case (.leaveMark, .ko): return ["표시"]
        case (.leaveMark, .en): return ["marked", "patch"]
        case (.leaveMark, .fr): return ["marquée"]
        case (.leaveMark, .es): return ["marcada"]
        case (_, .system): return []
        }
    }

    func testEveryCityCharacterEpitaphIsLocalizedAndNamesTheDodge() {
        XCTAssertEqual(CityCast.all.count, 18)
        for character in CityCast.all {
            L10n.preferredLanguage = .en
            let english = L10n.cityCastEpitaph(for: character)
            for language in Self.languages {
                L10n.preferredLanguage = language
                let copy = L10n.cityCastEpitaph(for: character)
                assertLocalized(copy.title, english: english.title, language: language, context: "\(character.id) title")
                assertLocalized(copy.flavor, english: english.flavor, language: language, context: "\(character.id) flavor")
                XCTAssertFalse(copy.title.contains(character.id), "\(language) \(character.id) title shows the raw id")
                XCTAssertNotEqual(copy.flavor, character.attack.summary, "\(language) \(character.id) shows the English catalog summary")
                // A missing catalog entry still returns the generic line, which passes the checks above.
                // Each live character must name itself, so a roster change cannot ship the fallback.
                let generic = L10n.genericCityCastEpitaph(dodge: character.dodge)
                XCTAssertNotEqual(copy.title, generic.title, "\(language) \(character.id) fell back to the generic title")
                let words = dodgeWords(for: character.dodge, language: language)
                XCTAssertTrue(words.contains { copy.flavor.contains($0) },
                              "\(language) \(character.id) flavor does not name the \(character.dodge) dodge: \(copy.flavor)")
            }
        }
    }

    func testGenericCityCastAndWaterEpitaphsAreLocalized() {
        for dodge in CityDodge.allCases {
            L10n.preferredLanguage = .en
            let english = L10n.genericCityCastEpitaph(dodge: dodge)
            for language in Self.languages {
                L10n.preferredLanguage = language
                let copy = L10n.genericCityCastEpitaph(dodge: dodge)
                assertLocalized(copy.title, english: english.title, language: language, context: "generic \(dodge) title")
                assertLocalized(copy.flavor, english: english.flavor, language: language, context: "generic \(dodge) flavor")
            }
        }
        L10n.preferredLanguage = .en
        let englishWater = (L10n.epitaphWaterTitle, L10n.epitaphWaterFlavor)
        for language in Self.languages {
            L10n.preferredLanguage = language
            assertLocalized(L10n.epitaphWaterTitle, english: englishWater.0, language: language, context: "water title")
            assertLocalized(L10n.epitaphWaterFlavor, english: englishWater.1, language: language, context: "water flavor")
        }
        // The water line names the water in each language.
        let waterWords: [AppLanguage: String] = [.zh: "水", .ja: "水", .ko: "물", .en: "Water", .fr: "eau", .es: "agua"]
        for (language, word) in waterWords {
            L10n.preferredLanguage = language
            XCTAssertTrue(L10n.epitaphWaterTitle.contains(word), "\(language) water title: \(L10n.epitaphWaterTitle)")
        }
    }

    /// Every death reason, resolved through the level the way the scene does it, in all six languages.
    func testEveryDeathReasonProducesALocalizedEpitaph() throws {
        let reasons: [DeathReason] = [.wall, .fall, .bomb, .bossProjectile, .cityCast, .bossCatch, .water]
        for city in [GameCity.tokyo, .shanghai] {
            let builder = build(city: city, seed: 3, untilX: 14_000)
            for reason in reasons {
                var english: (title: String, subtitle: String)?
                for language in Self.languages {
                    L10n.preferredLanguage = language
                    let epitaph = builder.epitaph(for: reason.rawValue, distanceMeters: 1234, nearX: 9_000)
                    if language == .en { english = epitaph }
                    let base = try XCTUnwrap(english)
                    assertLocalized(epitaph.title, english: base.title, language: language, context: "\(city) \(reason) title")
                    // The subtitle is the flavor plus the distance; compare the flavor alone.
                    let flavor = String(epitaph.subtitle.split(separator: "·").first ?? "").trimmingCharacters(in: .whitespaces)
                    let englishFlavor = String(base.subtitle.split(separator: "·").first ?? "").trimmingCharacters(in: .whitespaces)
                    assertLocalized(flavor, english: englishFlavor, language: language, context: "\(city) \(reason) flavor")
                    XCTAssertTrue(epitaph.subtitle.hasSuffix("1234m"), "\(language) \(reason) keeps the distance")
                }
            }
        }
    }

    /// A city cast death names the character that struck, even when the nearest roof is a neighbour.
    func testCityCastDeathOnTheLevelNamesTheCharacter() throws {
        var found: (LevelBuilder, SequenceChunk)?
        outer: for city in GameCity.allCases {
            for seed in UInt64(1)...6 {
                // City characters start after the first boss, at 1800 m.
                let builder = build(city: city, seed: seed, untilX: 26_000)
                if let chunk = builder.chunks.first(where: { $0.cityCast != nil }) {
                    found = (builder, chunk)
                    break outer
                }
            }
        }
        let (builder, chunk) = try XCTUnwrap(found, "no city character appeared in any city")
        let character = try XCTUnwrap(chunk.cityCast?.character)
        for language in Self.languages {
            L10n.preferredLanguage = language
            let expected = L10n.cityCastEpitaph(for: character)
            for nearX in [chunk.frame.midX, chunk.frame.maxX + 30, chunk.frame.minX - 30] {
                let epitaph = builder.epitaph(for: DeathReason.cityCast.rawValue, distanceMeters: 800, nearX: nearX)
                XCTAssertEqual(epitaph.title, expected.title, "\(language) at \(nearX)")
                XCTAssertTrue(epitaph.subtitle.hasPrefix(expected.flavor), "\(language) at \(nearX): \(epitaph.subtitle)")
            }
        }
    }

    /// A fall into set piece water names the water instead of the generic gap.
    func testWaterFallOnTheLevelNamesTheWater() throws {
        var found: (LevelBuilder, CGRect)?
        for seed in UInt64(1)...8 where found == nil {
            let builder = build(city: .shanghai, seed: seed, untilX: 12_000)
            if let water = builder.chunks.flatMap(\.waterRects).first { found = (builder, water) }
        }
        let (builder, water) = try XCTUnwrap(found, "no water crossing in Shanghai seeds 1...8")
        // Just past the lip of the roof before the water, where the runner's body meets it.
        for nearX in [water.midX, water.minX + 4] {
            for language in Self.languages {
                L10n.preferredLanguage = language
                let epitaph = builder.epitaph(for: DeathReason.water.rawValue, distanceMeters: 950, nearX: nearX)
                XCTAssertEqual(epitaph.title, L10n.epitaphWaterTitle, "\(language) at \(nearX)")
                XCTAssertNotEqual(epitaph.title, L10n.epitaphGapTitle, "\(language) water fall still reads as a gap")
            }
        }
        // A fall well away from any water keeps the ordinary gap line.
        L10n.preferredLanguage = .en
        let dry = builder.epitaph(for: DeathReason.fall.rawValue, distanceMeters: 100, nearX: 1_000)
        XCTAssertNotEqual(dry.title, L10n.epitaphWaterTitle)
    }

    func testNewTerrainAndSubwayEpitaphsAreLocalized() {
        for theme in (SubwayTheme.allCases as [SubwayTheme?]) + [nil] {
            L10n.preferredLanguage = .en
            let english = L10n.subwayExpressEpitaph(theme: theme)
            for language in Self.languages {
                L10n.preferredLanguage = language
                let copy = L10n.subwayExpressEpitaph(theme: theme)
                assertLocalized(copy.title, english: english.title, language: language, context: "subwayExpress \(String(describing: theme)) title")
                assertLocalized(copy.flavor, english: english.flavor, language: language, context: "subwayExpress \(String(describing: theme)) flavor")
            }
        }

        let pairs: [(name: String, getter: () -> (String, String))] = [
            ("thirdRail", { (L10n.epitaphThirdRailTitle, L10n.epitaphThirdRailFlavor) }),
            ("subwayWall", { (L10n.epitaphSubwayWallTitle, L10n.epitaphSubwayWallFlavor) }),
            ("subwayFall", { (L10n.epitaphSubwayFallTitle, L10n.epitaphSubwayFallFlavor) }),
            ("swimWall", { (L10n.epitaphSwimWallTitle, L10n.epitaphSwimWallFlavor) }),
            ("swimFall", { (L10n.epitaphSwimFallTitle, L10n.epitaphSwimFallFlavor) }),
            ("slopeWall", { (L10n.epitaphSlopeWallTitle, L10n.epitaphSlopeWallFlavor) }),
            ("slopeFall", { (L10n.epitaphSlopeFallTitle, L10n.epitaphSlopeFallFlavor) }),
            ("carRoofsWall", { (L10n.epitaphCarRoofsWallTitle, L10n.epitaphCarRoofsWallFlavor) }),
            ("carRoofsFall", { (L10n.epitaphCarRoofsFallTitle, L10n.epitaphCarRoofsFallFlavor) }),
            ("brokenBridgeFall", { (L10n.epitaphBrokenBridgeFallTitle, L10n.epitaphBrokenBridgeFallFlavor) }),
            ("boatWall", { (L10n.epitaphBoatWallTitle, L10n.epitaphBoatWallFlavor) }),
        ]

        for pair in pairs {
            L10n.preferredLanguage = .en
            let english = pair.getter()
            for language in Self.languages {
                L10n.preferredLanguage = language
                let copy = pair.getter()
                assertLocalized(copy.0, english: english.0, language: language, context: "\(pair.name) title")
                assertLocalized(copy.1, english: english.1, language: language, context: "\(pair.name) flavor")
            }
        }
    }

    func testSubwayAndStampDeathsExposeExactEpitaphKeys() {
        let express = PlayerController()
        express.reset(at: .zero)
        _ = express.applySubwayExpressHit(liftY: 220)
        XCTAssertEqual(express.deathReason, .wall)
        XCTAssertEqual(express.deathVisualCause, .subwayExpress)
        XCTAssertEqual(express.epitaphKey, "subwayExpress")

        let rail = PlayerController()
        rail.reset(at: .zero)
        _ = rail.applySubwayShock()
        XCTAssertEqual(rail.deathReason, .wall)
        XCTAssertEqual(rail.deathVisualCause, .thirdRail)
        XCTAssertEqual(rail.epitaphKey, "thirdRail")

        let stamp = PlayerController()
        stamp.reset(at: .zero)
        _ = stamp.kill(reason: .wall, epitaphKey: "stamp")
        XCTAssertEqual(stamp.deathReason, .wall)
        XCTAssertEqual(stamp.epitaphKey, "stamp")

        let builder = build(city: .newYork, seed: 3, untilX: 4_000)
        L10n.preferredLanguage = .en
        XCTAssertEqual(builder.epitaph(for: rail.epitaphKey, distanceMeters: 500, nearX: 1_000).title, L10n.epitaphThirdRailTitle)
        XCTAssertEqual(builder.epitaph(for: stamp.epitaphKey, distanceMeters: 500, nearX: 1_000).title, L10n.epitaphStampTitle)
        XCTAssertNotEqual(builder.epitaph(for: express.epitaphKey, distanceMeters: 500, nearX: 1_000).title, L10n.epitaphWallTitle)
    }
}
