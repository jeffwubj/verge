import XCTest
@testable import Verge

final class RunMilestonesTests: XCTestCase {
    func testDistanceMarksEvery500Metres() {
        var milestones = RunMilestones()
        XCTAssertNil(milestones.updateDistance(499))
        XCTAssertEqual(milestones.updateDistance(500), Milestone(kind: .distance, value: 500, isMajor: false))
        XCTAssertNil(milestones.updateDistance(500))
        XCTAssertNil(milestones.updateDistance(999))
        XCTAssertEqual(milestones.updateDistance(1_000)?.value, 1_000)
    }

    func testMajorDistanceMarksAreMultiplesOf5000() {
        var milestones = RunMilestones()
        XCTAssertEqual(milestones.updateDistance(4_999)?.isMajor, false)
        XCTAssertEqual(milestones.updateDistance(5_000), Milestone(kind: .distance, value: 5_000, isMajor: true))
        XCTAssertEqual(milestones.updateDistance(5_500)?.isMajor, false)
        XCTAssertEqual(milestones.updateDistance(10_000)?.isMajor, true)
    }

    func testJumpAcrossSeveralMarksReportsOnlyTheHighest() {
        var milestones = RunMilestones()
        XCTAssertEqual(milestones.updateDistance(1_600), Milestone(kind: .distance, value: 1_500, isMajor: false))
        XCTAssertNil(milestones.updateDistance(1_700))
    }

    func testScoreMarksEvery2500PointsWithMajorAt10000() {
        var milestones = RunMilestones()
        XCTAssertNil(milestones.updateScore(2_499))
        XCTAssertEqual(milestones.updateScore(2_500), Milestone(kind: .score, value: 2_500, isMajor: false))
        XCTAssertEqual(milestones.updateScore(7_500)?.isMajor, false)
        XCTAssertEqual(milestones.updateScore(10_200), Milestone(kind: .score, value: 10_000, isMajor: true))
    }

    func testResetStartsOver() {
        var milestones = RunMilestones()
        _ = milestones.updateDistance(3_000)
        _ = milestones.updateScore(9_000)
        milestones.reset()
        XCTAssertEqual(milestones.updateDistance(500)?.value, 500)
        XCTAssertEqual(milestones.updateScore(2_500)?.value, 2_500)
    }

    func testNextDistanceMark() {
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 0), 500)
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 500), 1_000)
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 4_999), 5_000)
    }
}
