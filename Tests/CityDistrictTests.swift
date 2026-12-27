import SpriteKit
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

    func testAnnouncementsWaitForSceneryAndRevalidateAfterInterruptions() throws {
        for city in GameCity.allCases {
            var state = DistrictAnnouncements()
            for i in 0...4 {
                let meters = max(15, i * CityDistrictCatalog.metersPerDistrict)
                let district = CityDistrictCatalog.district(for: city, distanceMeters: meters)
                func update(place: Bool = true, traffic: Bool = false, busy: Bool = false) -> String? {
                    state.update(dt: 0.1, meters: meters, district: district, placeVisible: place,
                                 trafficVisible: traffic, busy: busy)
                }
                XCTAssertNil(update(place: false))
                XCTAssertEqual(state.index, i)
                XCTAssertEqual(state.remaining, 0)
                XCTAssertNil(update(traffic: true, busy: true))
                XCTAssertEqual(update(), district.nameKey)
                XCTAssertNil(update())
                XCTAssertEqual(update(traffic: true), district.trafficTitleKey)
                XCTAssertNil(update(traffic: true))
                XCTAssertNil(update())
                if district.trafficTitleKey != nil { XCTAssertEqual(state.remaining, 0) }
            }
            let first = CityDistrictCatalog.district(for: city, distanceMeters: 0)
            state = DistrictAnnouncements()
            XCTAssertNil(state.update(dt: 0, meters: 0, district: first, placeVisible: true, trafficVisible: true, busy: false))
            XCTAssertEqual(state.update(dt: 0, meters: 20, district: first, placeVisible: true, trafficVisible: true, busy: false),
                           first.trafficTitleKey ?? first.nameKey)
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
            .beijing: (["bj_hutong", "bj_ring2", "bj_cbd", "bj_changan"], [.beijingHutong, .trafficOverpass, .beijingCBD, .beijingHutong]),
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

@MainActor
final class CityRoofTests: XCTestCase {
    // A full 128pt tile keeps the cached texture identity, unlike cropped edge tiles.
    private let frame = CGRect(x: 104, y: -256, width: 320, height: 384)
    private let theme = GameTheme.day.palette

    func testDistrictsAndFallbacksKeepEachCityFacade() throws {
        let references: [GameCity: (CGRect, ThemePalette, Int) -> CitySceneBuilders.BuiltChunkVisuals] = [
            .beijing: CitySceneBuilders.buildBeijingHutong,
            .newYork: CitySceneBuilders.buildNewYorkBrownstone,
            .tokyo: CitySceneBuilders.buildTokyoShibuya,
            .shanghai: CitySceneBuilders.buildShanghaiShikumen,
            .bangkok: CitySceneBuilders.buildBangkokNightMarket,
            .london: CitySceneBuilders.buildLondonVictorian,
            .sanFrancisco: CitySceneBuilders.buildSanFranciscoVictorian,
            .losAngeles: CitySceneBuilders.buildLosAngelesStudio,
            .barcelona: CitySceneBuilders.buildBarcelonaTerracotta
        ]
        for city in GameCity.allCases {
            let build = try XCTUnwrap(references[city])
            let base = build(frame, theme, 42)
            let texture = try XCTUnwrap(base.tintableSprites.first?.texture)
            let districts = CityDistrictCatalog.districts(for: city)
            let choices = districts.flatMap { [$0.primaryStyle, $0.secondaryStyle] }
            XCTAssertFalse(choices.contains(.classicOffice))
            if city != .newYork { XCTAssertFalse(choices.contains(.timesSquare)) }
            var hasDetail = false
            for style in choices + [.classicOffice, .cityAccent, .timesSquare] where style != .trafficOverpass {
                let roof = CitySceneBuilders.buildRoof(frame: frame, city: city, style: style, theme: theme, seed: 42)
                if city == .sanFrancisco, style == .sfGoldenGate {
                    XCTAssertFalse(hasStrokedShape(roof.rootNode))
                    XCTAssertEqual(roof.solidRects, [frame])
                    hasDetail = true
                    continue
                }
                XCTAssertTrue(roof.tintableSprites.first?.texture === texture, "\(city) \(style)")
                XCTAssertEqual(roof.solidRects, [frame])
                if choices.contains(style), style != .cityAccent, roof.decorNodes.count > base.decorNodes.count {
                    hasDetail = true
                }
            }
            XCTAssertTrue(hasDetail, "\(city) lost district dressing")
        }
    }

    func testGeneratedSpecialRoofsKeepBeijingAndNewYorkMaterials() throws {
        var seen = Set<SequenceType>()
        for city in [GameCity.beijing, .newYork] {
            let reference = city == .beijing
                ? CitySceneBuilders.buildBeijingHutong(frame: frame, theme: theme, seed: 1)
                : CitySceneBuilders.buildNewYorkBrownstone(frame: frame, theme: theme, seed: 1)
            let texture = try XCTUnwrap(reference.tintableSprites.first?.texture)
            let world = SKNode(), foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: theme)
            for mode in [LevelGenerationMode.legacy, .endless] {
                builder.reset(theme: theme, seed: 77, modifiers: .combine(city: city, theme: .day), mode: mode)
                var lastIndex = -1
                for x in stride(from: CGFloat.zero, to: 18_000, by: 400) {
                    _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: x, y: -1000), playerVelocityX: 300,
                                       isPlayerDashing: false, cameraLeftX: x - 300, cameraRightX: x + 300)
                    for chunk in builder.chunks where chunk.index > lastIndex {
                        lastIndex = chunk.index
                        guard [.roof, .hallway, .collapse, .bomb, .leg, .boss].contains(chunk.type),
                              chunk.slopeSurface == nil, chunk.swimWater == nil, chunk.subwaySection == nil,
                              chunk.solidRects.first?.maxY == chunk.frame.maxY,
                              (chunk.solidRects.first?.height ?? 0) > GameConfig.tileSize * 2,
                              chunk.frame.width >= 128 else { continue }
                        XCTAssertTrue(chunk.tintableSprites.first?.texture === texture, "\(city) \(mode) \(chunk.index) \(chunk.type)")
                        seen.insert(chunk.type)
                    }
                }
            }
        }
        XCTAssertEqual(seen, [.roof, .hallway, .collapse, .bomb, .leg, .boss])
    }

    func testEveryDistrictSignIsStaticAndScopedToItsRunnerBoundary() throws {
        let world = SKNode()
        for city in GameCity.allCases {
            var scenery = DistrictScenery()
            for index in 0...4 {
                let x = CGFloat(index * 4000) + 104
                let roof = frame.offsetBy(dx: x - frame.minX, dy: 0)
                let district = CityDistrictCatalog.district(for: city, distanceMeters: index * 400)
                let root = SKNode()
                world.addChild(root)
                let chunk = SequenceChunk(type: .roof, index: index, frame: roof, rootNode: root, solidRects: [roof],
                                          takeoffEdge: TakeoffEdge(x: roof.maxX, y: roof.maxY, rewarded: false))
                func observe(_ zone: Int) -> (place: Bool, traffic: Bool) {
                    scenery.update(chunks: [chunk], city: city, startX: 104, index: zone, runnerX: x, view: roof)
                }
                XCTAssertFalse(observe(index + 1).place)
                XCTAssertTrue(observe(index).place, district.nameKey)
                XCTAssertFalse(observe(index).traffic)
                XCTAssertEqual(root.children.count, 1)
                let sign = try XCTUnwrap(root.children.first as? SKSpriteNode)
                XCTAssertEqual(sign.name, district.nameKey)
                XCTAssertTrue(sign.texture === DistrictScenery.makeSign(district)?.texture)
                XCTAssertFalse(sign.hasActions())
                XCTAssertNil(sign.physicsBody)
                XCTAssertLessThan(sign.frame.maxY, roof.maxY - 8)
                root.removeFromParent()
                XCTAssertFalse(observe(index).place)
            }
        }
    }

    func testOnlyVisibleVehicleQueuesAheadInThisDistrictQualify() throws {
        let world = SKNode()
        for city in GameCity.allCases {
            let district = try XCTUnwrap(CityDistrictCatalog.districts(for: city).first { $0.trafficTitleKey != nil })
            let x = CGFloat(district.index * 4000) + 104
            let roof = frame.offsetBy(dx: x - frame.minX, dy: 0)
            let built = CitySceneBuilders.buildTrafficJamOverpass(frame: roof, city: city, theme: theme, seed: 7)
            world.addChild(built.rootNode)
            let chunk = SequenceChunk(type: .roof, index: 0, frame: roof, rootNode: built.rootNode, solidRects: built.solidRects,
                                      isTrafficOverpass: true, takeoffEdge: TakeoffEdge(x: roof.maxX, y: roof.maxY, rewarded: false))
            var scenery = DistrictScenery()
            func traffic(_ view: CGRect, runner: CGFloat) -> Bool {
                scenery.update(chunks: [chunk], city: city, startX: 104, index: district.index, runnerX: runner, view: view).traffic
            }
            XCTAssertFalse(traffic(roof.offsetBy(dx: -400, dy: 0), runner: x))
            XCTAssertFalse(traffic(roof.offsetBy(dx: 0, dy: 400), runner: x))
            XCTAssertFalse(traffic(roof, runner: roof.maxX))
            XCTAssertFalse(traffic(built.solidRects[1], runner: x))
            XCTAssertTrue(traffic(roof, runner: x))
            XCTAssertFalse(scenery.update(chunks: [chunk], city: city, startX: 104, index: district.index + 1,
                                          runnerX: x, view: roof).traffic)
            built.rootNode.removeFromParent()
        }
    }

    func testTrafficRetainsRoadAndVehicleContacts() {
        for city in GameCity.allCases {
            let traffic = CitySceneBuilders.buildRoof(frame: frame, city: city, style: .trafficOverpass, theme: theme, seed: 42)
            let reference = CitySceneBuilders.buildTrafficJamOverpass(frame: frame, city: city, theme: theme, seed: 42)
            XCTAssertEqual(traffic.solidRects, reference.solidRects)
            XCTAssertGreaterThan(traffic.solidRects.count, 1)
            XCTAssertEqual(traffic.solidRects.first?.maxY, frame.maxY - 20)
        }
    }

    private func hasStrokedShape(_ node: SKNode) -> Bool {
        if let shape = node as? SKShapeNode, shape.lineWidth > 0, shape.strokeColor != .clear {
            return true
        }
        return node.children.contains { hasStrokedShape($0) }
    }
}
