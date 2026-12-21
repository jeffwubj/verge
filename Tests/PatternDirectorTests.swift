import XCTest
@testable import Verge

final class PatternDirectorTests: XCTestCase {
    func testPhaseProgression() {
        var director = PatternDirector(seed: 7)
        XCTAssertEqual(director.phase, .buildUp)
        director.advance(); XCTAssertEqual(director.phase, .peak)
        director.advance(); XCTAssertEqual(director.phase, .fade)
        director.advance(); XCTAssertEqual(director.phase, .relax)
        director.advance(); XCTAssertEqual(director.phase, .buildUp)
    }

    func testDeterministicBag() {
        var a = PatternDirector(seed: 42), b = PatternDirector(seed: 42)
        XCTAssertEqual((0..<10).map { _ in a.nextPattern().name }, (0..<10).map { _ in b.nextPattern().name })
    }

    func testFamiliesDoNotRepeat() {
        var director = PatternDirector(seed: 19)
        var previous: PatternFamily?
        for _ in 0..<10 {
            let pattern = director.nextPattern()
            if let previous { XCTAssertNotEqual(pattern.family, previous) }
            previous = pattern.family
        }
    }

    func testStumbleCoolsSelections() {
        var director = PatternDirector(seed: 4)
        director.signalStumble()
        XCTAssertEqual(director.phase, .relax)
        XCTAssertLessThanOrEqual(director.nextPattern().intensity, 1)
        XCTAssertLessThanOrEqual(director.nextPattern().intensity, 1)
    }
}
