import XCTest
@testable import Verge

final class LastTrainEventTests: XCTestCase {
    func testEligibilityBoundsAndExclusions() {
        XCTAssertFalse(LastTrainEvent.isEligible(distanceMeters: 899))
        XCTAssertTrue(LastTrainEvent.isEligible(distanceMeters: 900))
        XCTAssertTrue(LastTrainEvent.isEligible(distanceMeters: 1_100))
        XCTAssertFalse(LastTrainEvent.isEligible(distanceMeters: 1_101))
        XCTAssertFalse(LastTrainEvent.isEligible(distanceMeters: 950, flying: true))
    }

    func testOneShotAfterCompletion() {
        var event = LastTrainEvent()
        XCTAssertEqual(event.update(distanceMeters: 900, dt: 0, canStart: true), .started)
        _ = event.update(distanceMeters: 900, dt: LastTrainEvent.warningDuration, canStart: true)
        _ = event.update(distanceMeters: 900, dt: LastTrainEvent.collectionDuration, canStart: true)
        XCTAssertEqual(event.state, .completed)
        XCTAssertEqual(event.update(distanceMeters: 900, dt: 0, canStart: true), .none)
    }

    func testTwoOfThreePaysBonus() {
        var event = LastTrainEvent()
        _ = event.update(distanceMeters: 980, dt: 0, canStart: true)
        _ = event.update(distanceMeters: 980, dt: LastTrainEvent.warningDuration, canStart: true)
        XCTAssertTrue(event.collectTicket(0))
        XCTAssertTrue(event.collectTicket(1))
        XCTAssertEqual(event.update(distanceMeters: 980, dt: LastTrainEvent.collectionDuration, canStart: true),
                       .completed(success: true, bonus: LastTrainEvent.bonus))
    }

    func testSkipCannotRestart() {
        var event = LastTrainEvent()
        event.skip()
        XCTAssertEqual(event.state, .skipped)
        XCTAssertEqual(event.update(distanceMeters: 950, dt: 0, canStart: true), .none)
    }

    func testFlightAndDeathCancellation() {
        var event = LastTrainEvent()
        _ = event.update(distanceMeters: 950, dt: 0, canStart: true)
        event.cancel()
        XCTAssertEqual(event.state, .cancelled)
        event.reset()
        _ = event.update(distanceMeters: 950, dt: 0, canStart: true)
        event.cancel()
        XCTAssertTrue(event.hasEnded)
    }

    func testOnlyOneOffscreenRowFitsBeforeTimeout() {
        var event = LastTrainEvent()
        let roof = CGRect(x: 500, y: 0, width: 800, height: 160)
        func reserve() -> CGPoint? {
            event.reserveRow(roof: roof, exclusions: [CGRect(x: 660, y: 160, width: 20, height: 20)],
                             rightEdge: 610, playerX: 0, speed: 300)
        }
        _ = event.update(distanceMeters: 950, dt: 0, canStart: true)
        XCTAssertNil(reserve())
        _ = event.update(distanceMeters: 950, dt: LastTrainEvent.warningDuration, canStart: true)
        XCTAssertEqual(reserve(), CGPoint(x: 736, y: 169))
        XCTAssertNil(reserve())
        event.reset()
        _ = event.update(distanceMeters: 950, dt: 0, canStart: true)
        _ = event.update(distanceMeters: 950, dt: LastTrainEvent.warningDuration, canStart: true)
        _ = event.update(distanceMeters: 950, dt: 3, canStart: true)
        XCTAssertNil(reserve())
    }
}
