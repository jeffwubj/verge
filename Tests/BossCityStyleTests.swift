import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// The computer-throwing boss must have a complete, distinct, deterministic look in all nine cities.
@MainActor
final class BossCityStyleTests: XCTestCase {
    func testEveryCityHasACompleteStyle() {
        XCTAssertEqual(BossCityStyles.all.count, GameCity.allCases.count)
        var titles = Set<String>()
        var seeds = Set<UInt64>()
        for city in GameCity.allCases {
            let style = city.bossStyle
            XCTAssertEqual(style.city, city)
            XCTAssertFalse(style.title.isEmpty, "\(city) boss needs a title")
            XCTAssertTrue(titles.insert(style.title).inserted, "\(city) boss title should be unique")
            XCTAssertTrue(seeds.insert(style.styleSeed).inserted, "\(city) style seed should be unique")
            XCTAssertEqual(style.bossAssetName, "boss")
            XCTAssertEqual(style.projectile.assetName, "boss-projectile")
            XCTAssertGreaterThan(style.dressing.skylineTileWidth, 0)
            XCTAssertGreaterThan(style.dressing.bossScale, 0)
        }
    }

    func testCityLooksAreDistinct() {
        let styles = BossCityStyles.all
        XCTAssertEqual(Set(styles.map(\.outfit)).count, styles.count, "each city boss has a distinct outfit")
        XCTAssertEqual(Set(styles.map(\.projectile)).count, styles.count, "each city boss throws a distinct computer")
        XCTAssertEqual(Set(styles.map(\.projectile.kind)).count, styles.count, "each city boss holds a different device")
        XCTAssertEqual(Set(styles.map(\.dressing.landmark)).count, styles.count, "each city shows a different landmark")
        XCTAssertEqual(Set(styles.map(\.dressing.roofProp)).count, styles.count, "each city places a different roof prop")
        XCTAssertEqual(Set(styles.map(\.effects.ambient)).count, styles.count, "each city has its own ambient effect")
    }

    func testPlacementSeedIsDeterministicAndVariesByInputs() {
        let a = BossCityStyles.placementSeed(runSeed: 42, chunkIndex: 3, city: .tokyo, salt: 7)
        let b = BossCityStyles.placementSeed(runSeed: 42, chunkIndex: 3, city: .tokyo, salt: 7)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, BossCityStyles.placementSeed(runSeed: 43, chunkIndex: 3, city: .tokyo, salt: 7))
        XCTAssertNotEqual(a, BossCityStyles.placementSeed(runSeed: 42, chunkIndex: 4, city: .tokyo, salt: 7))
        XCTAssertNotEqual(a, BossCityStyles.placementSeed(runSeed: 42, chunkIndex: 3, city: .london, salt: 7))
        XCTAssertNotEqual(a, BossCityStyles.placementSeed(runSeed: 42, chunkIndex: 3, city: .tokyo, salt: 8))
    }

    func testGeneratedArtIsDeterministicAndCitySpecific() throws {
        for city in GameCity.allCases {
            let style = city.bossStyle
            let bossA = try XCTUnwrap(BossArtGenerator.bossImage(style: style).pngData())
            let bossB = try XCTUnwrap(BossArtGenerator.bossImage(style: style).pngData())
            XCTAssertEqual(bossA, bossB, "\(city) boss art must be deterministic")
            XCTAssertEqual(BossArtGenerator.bossImage(style: style).size, BossArtGenerator.bossCanvas)

            let propA = try XCTUnwrap(BossArtGenerator.projectileImage(style: style).pngData())
            let propB = try XCTUnwrap(BossArtGenerator.projectileImage(style: style).pngData())
            XCTAssertEqual(propA, propB, "\(city) projectile art must be deterministic")
            XCTAssertEqual(BossArtGenerator.projectileImage(style: style).size, BossArtGenerator.projectileCanvas)
        }

        let bossImages = Set(GameCity.allCases.compactMap { BossArtGenerator.bossImage(style: $0.bossStyle).pngData() })
        XCTAssertEqual(bossImages.count, GameCity.allCases.count, "every city boss silhouette should differ")
        let projectileImages = Set(GameCity.allCases.compactMap { BossArtGenerator.projectileImage(style: $0.bossStyle).pngData() })
        XCTAssertEqual(projectileImages.count, GameCity.allCases.count, "every city projectile should differ")
    }

    func testAssetManifestFallsBackToGeneratedBossArtForEveryCity() {
        for city in GameCity.allCases {
            let silhouette = AssetManifest.shared.bossSilhouetteTexture(for: city)
            let projectile = AssetManifest.shared.bossProjectileTexture(for: city)
            XCTAssertGreaterThan(silhouette.size().width, 0, "\(city) silhouette texture")
            XCTAssertGreaterThan(projectile.size().width, 0, "\(city) projectile texture")
            XCTAssertEqual(silhouette.filteringMode, .nearest)
            // Cached lookups return the same texture instance.
            XCTAssertTrue(silhouette === AssetManifest.shared.bossSilhouetteTexture(for: city))
        }
        XCTAssertEqual(AssetManifest.shared.bossPixelTexture().size(), CGSize(width: 1, height: 1))
        XCTAssertNil(BossArtGenerator.image(named: "not-a-boss-image", city: .tokyo))
        XCTAssertNotNil(BossArtGenerator.image(named: "boss.png", city: .tokyo))
    }

    func testEncounterVisualsCoverEveryCityThemeAndAreDeterministic() {
        let frame = CGRect(x: 400, y: -280, width: 240, height: 420)
        for city in GameCity.allCases {
            for theme in GameTheme.allCases {
                let palette = theme.palette
                let visuals = BossVisualBuilders.buildBossEncounter(city: city, theme: palette, frame: frame, seed: 99)
                XCTAssertEqual(visuals.style.city, city)
                XCTAssertEqual(visuals.bossNode.position, BossVisualMetrics.bossPosition(in: frame))
                XCTAssertTrue(visuals.projectileNode.isHidden, "projectile stays hidden until the core launches it")
                XCTAssertNotNil(visuals.bossNode.childNode(withName: BossVisualBuilders.NodeName.silhouette))
                XCTAssertNotNil(visuals.bossNode.childNode(withName: BossVisualBuilders.NodeName.telegraphRing))
                XCTAssertNotNil(visuals.projectileNode.childNode(withName: BossVisualBuilders.NodeName.projectileSprite))
                XCTAssertNotNil(visuals.dressingNode.childNode(withName: BossVisualBuilders.NodeName.landmark))
                XCTAssertNotNil(visuals.dressingNode.childNode(withName: BossVisualBuilders.NodeName.roofProp))
                XCTAssertNotNil(visuals.dressingNode.childNode(withName: BossVisualBuilders.NodeName.skyline))
                XCTAssertEqual(
                    visuals.dressingNode.childNode(withName: BossVisualBuilders.NodeName.skyline)?.children.count,
                    1,
                    "static skyline should be one cached draw node"
                )
                XCTAssertFalse(visuals.tintableSprites.isEmpty)

                let again = BossVisualBuilders.buildBossEncounter(city: city, theme: palette, frame: frame, seed: 99)
                XCTAssertEqual(dressingSignature(visuals.dressingNode), dressingSignature(again.dressingNode), "\(city)/\(theme) dressing must be deterministic")
            }
        }
    }

    func testDressingDiffersBetweenCitiesAndSeeds() {
        let frame = CGRect(x: 0, y: -280, width: 240, height: 420)
        let palette = GameTheme.day.palette
        let tokyo = dressingSignature(CitySceneBuilders.buildBossDressing(frame: frame, city: .tokyo, theme: palette, seed: 1))
        let london = dressingSignature(CitySceneBuilders.buildBossDressing(frame: frame, city: .london, theme: palette, seed: 1))
        let tokyoOtherSeed = dressingSignature(CitySceneBuilders.buildBossDressing(frame: frame, city: .tokyo, theme: palette, seed: 2))
        XCTAssertNotEqual(tokyo, london)
        XCTAssertNotEqual(tokyo, tokyoOtherSeed)
    }

    func testShapeNodeProjectileCarriesCitySpriteAndPhaseHooksRun() {
        let style = GameCity.bangkok.bossStyle
        let palette = GameTheme.night.palette
        let boss = BossVisualBuilders.makeBossNode(style: style, theme: palette)
        let projectile = BossVisualBuilders.makeProjectileShapeNode(style: style, theme: palette)
        XCTAssertNotNil(projectile.childNode(withName: BossVisualBuilders.NodeName.projectileSprite))
        XCTAssertNotNil(projectile.childNode(withName: BossVisualBuilders.NodeName.projectileTrail))
        XCTAssertEqual(projectile.fillColor.cgColor.alpha, 0, "shape container must not paint over the city sprite")

        let ring = boss.childNode(withName: BossVisualBuilders.NodeName.telegraphRing)
        XCTAssertEqual(ring?.isHidden, true)
        BossVisualBuilders.showTelegraph(on: boss, style: style, theme: palette)
        XCTAssertEqual(ring?.isHidden, false)

        BossVisualBuilders.playThrow(bossNode: boss, projectileNode: projectile, style: style, theme: palette)
        XCTAssertEqual(ring?.isHidden, true)
        XCTAssertFalse(projectile.isHidden)

        BossVisualBuilders.settleProjectile(projectile)
        XCTAssertTrue(projectile.isHidden)
        XCTAssertEqual(projectile.zRotation, 0)

        let parent = SKNode()
        let burst = BossVisualBuilders.playImpact(at: CGPoint(x: 10, y: 20), in: parent, style: style, theme: palette, hit: true)
        XCTAssertTrue(burst.parent === parent)
        XCTAssertEqual(burst.position, CGPoint(x: 10, y: 20))

        BossVisualBuilders.applyTheme(GameTheme.rain.palette, style: style, bossNode: boss, projectileNode: projectile, tintable: [])
    }

    func testMetricsMatchCoreFootprint() {
        XCTAssertEqual(BossVisualMetrics.silhouetteSize, CGSize(width: 70, height: 110))
        let frame = CGRect(x: 100, y: -280, width: 200, height: 400)
        let boss = BossVisualMetrics.bossPosition(in: frame)
        // Near-edge inset is half the silhouette plus a small margin, inside this 200pt roof.
        XCTAssertEqual(boss, CGPoint(x: 151, y: 190))
        let hand = BossVisualMetrics.handPosition(bossPosition: boss)
        XCTAssertGreaterThan(hand.x, boss.x, "throwing hand is on the runner-facing side")
        XCTAssertGreaterThan(hand.y, frame.maxY)
    }

    /// Stable description of dressing geometry (names, positions, sizes) for determinism checks.
    private func dressingSignature(_ node: SKNode) -> String {
        var parts: [String] = []
        func walk(_ n: SKNode) {
            let size = (n as? SKSpriteNode)?.size ?? .zero
            parts.append("\(n.name ?? "-"):\(Int(n.position.x * 10)),\(Int(n.position.y * 10)),\(Int(size.width * 10)),\(Int(size.height * 10))")
            for child in n.children { walk(child) }
        }
        walk(node)
        return parts.joined(separator: "|")
    }
}
