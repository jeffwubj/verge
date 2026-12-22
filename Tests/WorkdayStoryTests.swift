import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class WorkdayStoryTests: XCTestCase {
    func testCityPreferencesAndDistributionCoverEveryStory() {
        XCTAssertEqual(WorkdayStory.preferredStory(city: .newYork), .catchLastTrain)
        XCTAssertEqual(WorkdayStory.preferredStory(city: .losAngeles), .coverClockIn)
        XCTAssertEqual(WorkdayStory.preferredStory(city: .sanFrancisco), .recoverFile)
        for city in GameCity.allCases {
            let stories = (0..<12).map { WorkdayStory.weightedStory(city: city, roll: $0) }
            XCTAssertEqual(Set(stories).count, 3, "Story deck for \(city)")
            XCTAssertEqual(stories.filter { $0 == WorkdayStory.preferredStory(city: city) }.count, 8)
        }
    }

    func testChoiceChangesRewardAndOneShotSettlement() {
        XCTAssertNotEqual(WorkdayStory.reward(story: .recoverFile, branch: .careful),
                          WorkdayStory.reward(story: .recoverFile, branch: .fast))
        XCTAssertNotEqual(WorkdayStory.reward(story: .coverClockIn, branch: .careful),
                          WorkdayStory.reward(story: .coverClockIn, branch: .fast))
        XCTAssertNotEqual(WorkdayStory.reward(story: .catchLastTrain, branch: .careful),
                          WorkdayStory.reward(story: .catchLastTrain, branch: .fast))
    }

    func testNineCitiesGenerateStoryOnActualEndlessRoofs() throws {
        for city in GameCity.allCases {
            let world = SKNode()
            let foreground = SKNode()
            let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
            builder.reset(theme: GameTheme.day.palette, seed: 0xC17A,
                          modifiers: RunModifiers.combine(city: city, theme: .day), mode: .endless)
            let story = WorkdayStory()
            story.reset(seed: 0xC17A)
            for right in stride(from: CGFloat(400), through: CGFloat(4_500), by: 100) where story.first == nil {
                _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: right - 320, y: 9),
                                   playerVelocityX: 220, isPlayerDashing: false,
                                   cameraLeftX: right - 650, cameraRightX: right)
                story.plan(chunks: builder.chunks, edge: right, playerX: right - 320,
                           nextBossX: builder.nextBossWorldX, city: city, reserved: [])
            }
            let first = try XCTUnwrap(story.first, "No story roof for \(city)")
            XCTAssertEqual(story.generatedCount, 1)
            XCTAssertNotNil(story.story)
            let firstPoint = first.position
            let firstResult = story.advance(
                previous: CGRect(x: firstPoint.x - 70, y: firstPoint.y + 2, width: 30, height: 30),
                player: CGRect(x: firstPoint.x - 20, y: firstPoint.y + 2, width: 30, height: 30),
                grounded: true, sliding: false, dashing: false
            )
            XCTAssertEqual(firstResult, .branchChosen(.careful), "No first-stage choice for \(city)")
            for right in stride(from: firstPoint.x + 100, through: firstPoint.x + 7_000, by: 100) where story.followup == nil {
                _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: right - 320, y: 9),
                                   playerVelocityX: 220, isPlayerDashing: false,
                                   cameraLeftX: right - 650, cameraRightX: right)
                story.plan(chunks: builder.chunks, edge: right, playerX: right - 320,
                           nextBossX: builder.nextBossWorldX, city: city, reserved: [])
            }
            let followup = try XCTUnwrap(story.followup, "No playable follow-up roof for \(city)")
            let target = followup.position
            let payout = story.advance(
                previous: CGRect(x: target.x - 70, y: target.y + 2, width: 30, height: 30),
                player: CGRect(x: target.x - 20, y: target.y + 2, width: 30, height: 30),
                grounded: true, sliding: false, dashing: false
            )
            guard case .paid = payout else { return XCTFail("No payout on generated follow-up for \(city)") }
            XCTAssertTrue(story.settled)
            for right in stride(from: target.x + 100, through: target.x + 7_000, by: 100) where story.first == nil {
                _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: right - 320, y: 9),
                                   playerVelocityX: 220, isPlayerDashing: false,
                                   cameraLeftX: right - 650, cameraRightX: right)
                story.plan(chunks: builder.chunks, edge: right, playerX: right - 320,
                           nextBossX: builder.nextBossWorldX, city: city, reserved: [])
            }
            XCTAssertNotNil(story.first, "No later endless story after cooldown for \(city)")
            XCTAssertEqual(story.generatedCount, 2)
            story.clear()
        }
    }

    func testMarkersUseSafeGeneratedRoofsAndClearOnReset() throws {
        let nodes = (0..<3).map { _ in SKNode() }
        let chunks = (0..<3).map { i -> SequenceChunk in
            let roof = CGRect(x: CGFloat(500 + i * 500), y: 0, width: 420, height: 140)
            return SequenceChunk(type: .roof, index: i + 1, frame: roof, rootNode: nodes[i],
                                 solidRects: [roof], takeoffEdge: TakeoffEdge(x: roof.maxX, y: roof.maxY))
        }
        let story = WorkdayStory()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        XCTAssertNotNil(story.first)
        XCTAssertEqual(story.generatedCount, 1)
        let first = try XCTUnwrap(story.first)
        XCTAssertEqual(story.advance(previous: CGRect(x: first.position.x - 70, y: 0, width: 30, height: 30),
                                     player: CGRect(x: first.position.x - 20, y: 0, width: 30, height: 30),
                                     grounded: true, sliding: false, dashing: false), .branchChosen(.careful))
        story.plan(chunks: chunks, edge: 200, playerX: first.position.x, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        XCTAssertNotNil(story.followup)
        story.reset()
        XCTAssertNil(story.first)
        XCTAssertNil(story.followup)
        XCTAssertFalse(story.settled)
        XCTAssertTrue(nodes.allSatisfy { $0.children.isEmpty })
    }
}
