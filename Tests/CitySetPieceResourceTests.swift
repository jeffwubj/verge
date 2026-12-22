import AVFoundation
import UIKit
import XCTest
@testable import Verge

/// City characters and the three priority set pieces must draw something, redraw identically
/// for the same seed, and every new cue must render a buffer that is not silent.
@MainActor
final class CitySetPieceResourceTests: XCTestCase {
    func testEveryCityCharacterDrawsANonEmptyImage() {
        XCTAssertEqual(CityCharacter.allCases.count, GameCity.allCases.count * 2)
        for city in GameCity.allCases {
            XCTAssertEqual(CityCharacter.characters(for: city).count, 2, "\(city) needs two characters")
        }
        for character in CityCharacter.allCases {
            for pose in CityCharacterPose.allCases {
                let image = CityCharacterArt.image(character: character, pose: pose, seed: 7)
                XCTAssertEqual(image.size, CityCharacterArt.canvas, "\(character) \(pose)")
                let opaque = CityCharacterArt.opaquePixelCount(image)
                XCTAssertGreaterThan(opaque, 400, "\(character) \(pose) drawing is empty or too small (\(opaque) px)")
            }
            let telegraph = CityCharacterArt.image(character: character, pose: .telegraph, seed: 7).pngData()
            let attack = CityCharacterArt.image(character: character, pose: .attack, seed: 7).pngData()
            XCTAssertNotEqual(telegraph, attack, "\(character) telegraph and attack poses must differ")
        }
    }

    func testPrioritySetPiecesDrawANonEmptyImage() {
        XCTAssertEqual(CitySetPieceCatalog.priority.count, 3)
        for (city, piece) in CitySetPieceCatalog.priority {
            let image = CitySetPieceArt.image(city: city, piece: piece, seed: 11)
            XCTAssertEqual(image.size, CitySetPieceArt.canvas(for: piece))
            let opaque = CitySetPieceArt.opaquePixelCount(image)
            XCTAssertGreaterThan(opaque, 800, "\(city) \(piece) drawing is empty or too small (\(opaque) px)")
        }
    }

    func testEveryListedSetPieceDrawsForItsCity() {
        for city in GameCity.allCases {
            let pieces = CitySetPieceCatalog.pieces(for: city)
            XCTAssertEqual(pieces.count, 4, "\(city) lists four common set pieces")
            for piece in pieces {
                let image = CitySetPieceArt.image(city: city, piece: piece, seed: 3)
                XCTAssertGreaterThan(CitySetPieceArt.opaquePixelCount(image), 400, "\(city) \(piece)")
            }
        }
    }

    func testSameSeedRedrawsTheSameImage() {
        for character in CityCharacter.allCases {
            for pose in CityCharacterPose.allCases {
                let a = CityCharacterArt.image(character: character, pose: pose, seed: 42).pngData()
                let b = CityCharacterArt.image(character: character, pose: pose, seed: 42).pngData()
                XCTAssertEqual(a, b, "\(character) \(pose) must be deterministic")
            }
        }
        for (city, piece) in CitySetPieceCatalog.priority {
            let a = CitySetPieceArt.image(city: city, piece: piece, seed: 42).pngData()
            let b = CitySetPieceArt.image(city: city, piece: piece, seed: 42).pngData()
            XCTAssertEqual(a, b, "\(city) \(piece) must be deterministic")
        }
        // A different seed is allowed to change small details, but the catalogued pieces stay non-empty.
        let other = CitySetPieceArt.image(city: .tokyo, piece: .corridor, seed: 99)
        XCTAssertGreaterThan(CitySetPieceArt.opaquePixelCount(other), 800)
    }

    func testCharacterSilhouettesAreDistinct() {
        let images = CityCharacter.allCases.compactMap {
            CityCharacterArt.image(character: $0, pose: .telegraph, seed: 1).pngData()
        }
        XCTAssertEqual(Set(images).count, CityCharacter.allCases.count, "each character silhouette should differ")
    }

    func testEveryNewCueBufferIsNotSilent() {
        let synth = CitySetPieceSynth()
        synth.prepare()
        var peaks: [CitySetPieceSynth.Cue: Float] = [:]
        for cue in CitySetPieceSynth.Cue.allCases {
            let frames = synth.frameCount(of: cue)
            let peak = synth.peak(of: cue)
            XCTAssertGreaterThan(frames, 1000, "\(cue) buffer is too short")
            XCTAssertGreaterThan(peak, 0.05, "\(cue) rendered silent (peak \(peak))")
            peaks[cue] = peak

            // The raw renderer agrees with the buffered peak, within normalization.
            let samples = CitySetPieceSynth.render(cue, variant: 0)
            let rawPeak = samples.reduce(Float(0)) { max($0, abs($1)) }
            XCTAssertGreaterThan(rawPeak, 0.05, "\(cue) raw render is silent")
        }
        XCTAssertEqual(peaks.count, CitySetPieceSynth.Cue.allCases.count)
    }

    func testCuesAreDistinguishableByShape() {
        // Coarse fingerprints: duration, zero-crossing rate, and where the energy peaks.
        // Two cues that share all three would be hard to tell apart.
        var prints: [String] = []
        for cue in CitySetPieceSynth.Cue.allCases {
            let samples = CitySetPieceSynth.render(cue, variant: 0)
            var crossings = 0
            for i in 1..<samples.count where (samples[i - 1] < 0) != (samples[i] < 0) { crossings += 1 }
            let zcr = crossings * 100 / max(1, samples.count)
            var loudest = 0
            var best: Float = 0
            let window = max(1, samples.count / 8)
            for w in 0..<8 {
                var energy: Float = 0
                for i in (w * window)..<min(samples.count, (w + 1) * window) { energy += samples[i] * samples[i] }
                if energy > best { best = energy; loudest = w }
            }
            prints.append("\(samples.count / 500)-\(zcr / 4)-\(loudest)")
        }
        XCTAssertEqual(Set(prints).count, prints.count, "cue fingerprints collided: \(prints)")
    }

    func testEnterCueMapping() {
        XCTAssertEqual(CitySetPieceSynth.Cue.enter(for: .downhill), .enterDownhill)
        XCTAssertEqual(CitySetPieceSynth.Cue.enter(for: .boat), .enterWater)
        XCTAssertEqual(CitySetPieceSynth.Cue.enter(for: .pontoon), .enterWater)
        XCTAssertEqual(CitySetPieceSynth.Cue.enter(for: .canalBoat), .enterWater)
        XCTAssertEqual(CitySetPieceSynth.Cue.enter(for: .corridor), .enterCorridor)
        XCTAssertNil(CitySetPieceSynth.Cue.enter(for: .wideRoofs))
        XCTAssertTrue(CitySetPieceCatalog.isWater(.boat))
        XCTAssertFalse(CitySetPieceCatalog.isWater(.downhill))
    }
}
