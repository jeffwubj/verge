import XCTest
@testable import Verge

final class RunTelemetryTests: XCTestCase {
    private func snapshot(id: UUID = UUID(), distance: Int = 10) -> RunTelemetrySnapshot {
        RunTelemetrySnapshot(id: id, seed: 7, mode: .endless, city: .beijing, theme: .day, distance: distance)
    }

    func testStorageIsBounded() {
        let telemetry = RunTelemetry(capacity: 2)
        telemetry.record(snapshot(distance: 1))
        telemetry.record(snapshot(distance: 2))
        telemetry.record(snapshot(distance: 3))
        XCTAssertEqual(telemetry.recentRuns.map(\.distance), [2, 3])
    }

    func testRestartWindowCalculation() {
        let death = Date(timeIntervalSince1970: 100)
        XCTAssertTrue(RunTelemetry.isWithinRestartWindow(deathDate: death, restartDate: Date(timeIntervalSince1970: 105)))
        XCTAssertFalse(RunTelemetry.isWithinRestartWindow(deathDate: death, restartDate: Date(timeIntervalSince1970: 105.01)))
        XCTAssertFalse(RunTelemetry.isWithinRestartWindow(deathDate: death, restartDate: Date(timeIntervalSince1970: 99)))
    }

    func testRecordingIsIdempotentAndRestartMarkIsIdempotent() {
        let telemetry = RunTelemetry(capacity: 4)
        let id = UUID()
        telemetry.record(snapshot(id: id, distance: 1))
        XCTAssertFalse(telemetry.record(snapshot(id: id, distance: 2)))
        XCTAssertEqual(telemetry.recentRuns.count, 1)
        let death = Date(timeIntervalSince1970: 10)
        XCTAssertTrue(telemetry.markRestarted(runID: id, at: Date(timeIntervalSince1970: 12), after: death))
        XCTAssertFalse(telemetry.markRestarted(runID: id, at: Date(timeIntervalSince1970: 12), after: death))
        XCTAssertTrue(telemetry.recentRuns[0].restartedWithinFiveSeconds)
    }
}
