import AVFoundation
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class TerrainArtAudioTests: XCTestCase {

    // MARK: - Slope Nodes

    func testSlopeNodeProducesFullCutawayBodyAcrossCities() {
        let downhill = [
            CGPoint(x: 0, y: 240),
            CGPoint(x: 160, y: 180),
            CGPoint(x: 340, y: 110),
            CGPoint(x: 420, y: 132),
        ]

        for city in GameCity.allCases {
            let node = TerrainArtGenerator.makeSlopeNode(
                points: downhill,
                depth: 140,
                city: city,
                isUphill: false,
                hasKicker: true
            )
            XCTAssertFalse(node.children.isEmpty, "Slope node should have children for \(city)")
            let frame = node.calculateAccumulatedFrame()
            XCTAssertGreaterThan(frame.width, 400, "Slope width should match polyline for \(city)")
            XCTAssertGreaterThanOrEqual(frame.height, 250, "Slope body should extend down by depth for \(city)")
            XCTAssertNotNil(node.childNode(withName: "terrain.slope.kicker"), "Kicker lip missing for \(city)")

            let body = node.childNode(withName: "terrain.slope.body") as? SKSpriteNode
            XCTAssertEqual(body?.texture?.filteringMode, .nearest, "Slope texture must use .nearest filtering")
        }
    }

    func testSlopeNodeDegenerateInputReturnsEmptyNode() {
        XCTAssertTrue(
            TerrainArtGenerator.makeSlopeNode(points: [], depth: 100, city: .newYork, isUphill: false, hasKicker: false)
                .children.isEmpty
        )
        XCTAssertTrue(
            TerrainArtGenerator.makeSlopeNode(points: [.zero], depth: 100, city: .tokyo, isUphill: true, hasKicker: false)
                .children.isEmpty
        )
    }

    func testSlopeNodeWithoutKickerOmitsKickerAccent() {
        let uphill = [CGPoint(x: 0, y: 100), CGPoint(x: 240, y: 180)]
        let node = TerrainArtGenerator.makeSlopeNode(
            points: uphill,
            depth: 100,
            city: .sanFrancisco,
            isUphill: true,
            hasKicker: false
        )
        XCTAssertNil(node.childNode(withName: "terrain.slope.kicker"))
        XCTAssertGreaterThan(node.calculateAccumulatedFrame().height, 150)
    }

    // MARK: - Swimmable Water Nodes

    func testSwimWaterNodeBuildsReadableBasinAcrossCities() {
        let rect = CGRect(x: 100, y: 40, width: 320, height: 96)
        let cities: [GameCity] = [.losAngeles, .bangkok, .barcelona, .newYork, .shanghai, .london]

        for city in cities {
            let node = TerrainArtGenerator.makeSwimWaterNode(
                rect: rect,
                exitRampSpan: 72,
                exitTopY: rect.maxY + 8,
                city: city
            )
            XCTAssertFalse(node.children.isEmpty, "Water node empty for \(city)")
            let body = node.childNode(withName: "terrain.swimWater.body") as? SKSpriteNode
            XCTAssertNotNil(body)
            XCTAssertEqual(body?.texture?.filteringMode, .nearest)

            let seabed = node.childNode(withName: "terrain.swimWater.seabed") as? SKSpriteNode
            XCTAssertNotNil(seabed)

            let ramp = node.childNode(withName: "terrain.swimWater.exitRamp") as? SKShapeNode
            XCTAssertNotNil(ramp)

            let crest = node.childNode(withName: "terrain.swimWater.foamCrest")
            XCTAssertNotNil(crest)
            XCTAssertTrue(crest?.hasActions() ?? false, "Foam crest should animate")

            let arrow = node.childNode(withName: "terrain.swimWater.entryChevron")
            XCTAssertNotNil(arrow)
            XCTAssertEqual(arrow!.position.x, rect.minX + 18, accuracy: 0.5)
        }
    }

    // MARK: - Subway Train Cars & Props

    func testSubwayTrainCarsAllStylesAndDeterminism() {
        for style in TerrainArtGenerator.SubwayCarStyle.allCases {
            let a = TerrainArtGenerator.makeSubwayTrainCar(width: 180, height: 54, style: style, seed: 42)
            let b = TerrainArtGenerator.makeSubwayTrainCar(width: 180, height: 54, style: style, seed: 42)

            XCTAssertFalse(a.children.isEmpty)
            let frameA = a.calculateAccumulatedFrame()
            let frameB = b.calculateAccumulatedFrame()
            XCTAssertEqual(frameA.size.width, frameB.size.width, accuracy: 0.01)
            XCTAssertEqual(frameA.size.height, frameB.size.height, accuracy: 0.01)

            let sprite = a.childNode(withName: "terrain.subway.car.sprite") as? SKSpriteNode
            XCTAssertEqual(sprite?.texture?.filteringMode, .nearest)

            if style == .nyExpress {
                XCTAssertNotNil(a.childNode(withName: "terrain.subway.car.headlight"))
            }
        }
    }

    func testSubwayStationSignsAllStyles() {
        let names = ["CANAL ST", "FULTON", "TIMES SQ", "14 ST", "OXFORD"]
        for (style, text) in zip(TerrainArtGenerator.SubwayCarStyle.allCases, names) {
            let sign = TerrainArtGenerator.makeSubwayStationSign(text: text, style: style)
            let frame = sign.calculateAccumulatedFrame()
            XCTAssertGreaterThan(frame.width, 40)
            XCTAssertGreaterThan(frame.height, 20)
            if style == .londonTube {
                XCTAssertNotNil(sign.childNode(withName: "terrain.subway.sign.roundel"))
            } else {
                XCTAssertNotNil(sign.childNode(withName: "terrain.subway.sign.plate"))
            }
        }
    }

    func testSignalLightHasYellowTelegraphLamp() {
        let signal = TerrainArtGenerator.makeSignalLightNode()
        XCTAssertEqual(signal.name, "subway.signal")
        XCTAssertNotNil(signal.childNode(withName: "subway.signal.yellow"))
        XCTAssertNotNil(signal.childNode(withName: "subway.signal.red"))
        XCTAssertNotNil(signal.childNode(withName: "subway.signal.green"))

        let custom = TerrainArtGenerator.makeSignalLightNode(name: "custom.signal")
        XCTAssertEqual(custom.name, "custom.signal")
        XCTAssertNotNil(custom.childNode(withName: "subway.signal.yellow"))
    }

    func testSteamGrateNodeBuildsAnimatedPuffs() {
        let grate = TerrainArtGenerator.makeSteamGrateNode(width: 96)
        XCTAssertNotNil(grate.childNode(withName: "terrain.steamGrate.iron"))
        let puffs = grate.children.filter { $0.name == "terrain.steamGrate.puff" }
        XCTAssertGreaterThanOrEqual(puffs.count, 3)
        XCTAssertTrue(puffs.allSatisfy { $0.hasActions() })
    }

    // MARK: - TerrainSynth

    func testAllSynthCuesAreNonEmptyNonSilentAndNonClipping() {
        let synth = TerrainSynth()
        synth.prepare()

        for cue in TerrainSynth.Cue.allCases {
            let frames = synth.frameCount(of: cue)
            let peak = synth.peak(of: cue)
            XCTAssertGreaterThan(frames, 0, "\(cue.rawValue) has zero frames")
            XCTAssertGreaterThan(peak, 0.05, "\(cue.rawValue) is too quiet (peak=\(peak))")
            XCTAssertLessThanOrEqual(peak, 1.0, "\(cue.rawValue) clips (peak=\(peak))")

            let buffer = synth.nextBuffer(for: cue)
            XCTAssertNotNil(buffer, "\(cue.rawValue) returned nil buffer")
            XCTAssertEqual(buffer?.format.sampleRate, TerrainSynth.sampleRate)
            XCTAssertEqual(buffer?.format.channelCount, 1)

            // Determinism check.
            let r1 = TerrainSynth.render(cue, variant: 0)
            let r2 = TerrainSynth.render(cue, variant: 0)
            XCTAssertEqual(r1, r2, "\(cue.rawValue) must render deterministically")
        }

        // Calling play in simulator (with or without VERGE_HEADLESS_AUDIO=1) must not hang or throw.
        synth.play(.subwayHorn, volume: 0.5)
    }
}
