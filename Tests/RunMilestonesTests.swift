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

    func testScoreMarksEvery250DollarsWithMajorAt1000() {
        var milestones = RunMilestones()
        XCTAssertNil(milestones.updateScore(249))
        XCTAssertEqual(milestones.updateScore(250), Milestone(kind: .score, value: 250, isMajor: false))
        XCTAssertEqual(milestones.updateScore(750)?.isMajor, false)
        XCTAssertEqual(milestones.updateScore(1_020), Milestone(kind: .score, value: 1_000, isMajor: true))
    }

    func testResetStartsOver() {
        var milestones = RunMilestones()
        _ = milestones.updateDistance(3_000)
        _ = milestones.updateScore(900)
        milestones.reset()
        XCTAssertEqual(milestones.updateDistance(500)?.value, 500)
        XCTAssertEqual(milestones.updateScore(250)?.value, 250)
    }

    func testNextDistanceMark() {
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 0), 500)
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 500), 1_000)
        XCTAssertEqual(RunMilestones.nextDistanceMark(after: 4_999), 5_000)
    }
}
