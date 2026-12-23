import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class WorkdayStoryTests: XCTestCase {
    private func course(_ xPositions: [CGFloat] = [500, 4_000, 7_000]) -> [SequenceChunk] {
        xPositions.enumerated().map { index, x in
            let roof = CGRect(x: x, y: 0, width: 420, height: 140)
            return SequenceChunk(type: .roof, index: index + 1, frame: roof, rootNode: SKNode(),
                                 solidRects: [roof], takeoffEdge: TakeoffEdge(x: roof.maxX, y: roof.maxY))
        }
    }

    private static func performed(_ action: WorkdayStory.Action) -> WorkdayStory.PerformedActions {
        switch action {
        case .jump:
            return WorkdayStory.performedActions(events: [.jumped(isDouble: false, isPerfect: false)],
                                                  isSliding: false, isDashing: false)
        case .slide:
            return WorkdayStory.performedActions(events: [.slideStarted], isSliding: true, isDashing: false)
        case .dash:
            return WorkdayStory.performedActions(events: [.dashStarted], isSliding: false, isDashing: true)
        }
    }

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

    func testEveryStoryAndBranchUsesItsOwnFollowupAction() {
        XCTAssertEqual(WorkdayStory.requiredAction(story: .recoverFile, branch: .careful), .jump)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .recoverFile, branch: .fast), .slide)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .coverClockIn, branch: .careful), .slide)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .coverClockIn, branch: .fast), .dash)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .catchLastTrain, branch: .careful), .jump)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .catchLastTrain, branch: .fast), .dash)
        for story in WorkdayStory.Story.allCases {
            XCTAssertNotEqual(WorkdayStory.reward(story: story, branch: .careful),
                              WorkdayStory.reward(story: story, branch: .fast))
        }
    }

    func testActualPlayerJumpChoosesOnlyWhenGrounded() throws {
        let chunks = course()
        let story = WorkdayStory()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        let marker = try XCTUnwrap(story.first)
        let floor = CGRect(x: 0, y: marker.position.y - 100, width: 5_000, height: 100)
        let runner = PlayerController(startPosition: CGPoint(x: marker.position.x - 12,
                                                             y: marker.position.y + GameConfig.playerHeight / 2))
        _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        let previous = runner.hitbox
        let wasGrounded = runner.isOnFloor
        XCTAssertTrue(wasGrounded, "Runner must be grounded before the cue input")
        let jump = PlayerInput(jumpHeld: true, jumpJustPressed: true)
        let jumpEvents = runner.advance(dt: 1.0 / 60, input: jump, solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertFalse(runner.isOnFloor, "Controller should have consumed the real jump input")
        let jumpActions = WorkdayStory.performedActions(events: jumpEvents, isSliding: runner.isSliding,
                                                        isDashing: runner.isDashing)
        XCTAssertEqual(story.advance(previous: previous, player: runner.hitbox, grounded: wasGrounded,
                                     actions: jumpActions), .branchChosen(.careful))

        let airborne = WorkdayStory()
        airborne.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                      city: .sanFrancisco, reserved: [])
        let airborneMarker = try XCTUnwrap(airborne.first)
        XCTAssertNil(airborne.advance(
            previous: CGRect(x: airborneMarker.position.x - 45, y: 20, width: 30, height: 30),
            player: CGRect(x: airborneMarker.position.x - 20, y: 30, width: 30, height: 30),
            grounded: false, actions: Self.performed(.jump)
        ))
        XCTAssertNil(airborne.branch)
    }

    func testUnexecutedLowEnergyDashDoesNotChooseFastBranch() throws {
        let suite = "WorkdayStoryTests.energy.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let story = WorkdayStory(defaults: defaults)
        let chunks = course()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        let marker = try XCTUnwrap(story.first)
        let floor = CGRect(x: 0, y: marker.position.y - 100, width: 5_000, height: 100)
        let runner = PlayerController(startPosition: CGPoint(x: marker.position.x - 12,
                                                             y: marker.position.y + GameConfig.playerHeight / 2))
        _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertFalse(runner.isDashReady)
        let previous = runner.hitbox
        let wasGrounded = runner.isOnFloor
        let attemptedDash = PlayerInput(dashJustPressed: true)
        let events = runner.advance(dt: 1.0 / 60, input: attemptedDash, solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertFalse(events.contains(.dashStarted))
        let actions = WorkdayStory.performedActions(events: events, isSliding: runner.isSliding,
                                                     isDashing: runner.isDashing)
        XCTAssertNil(story.advance(previous: previous, player: runner.hitbox, grounded: wasGrounded,
                                   actions: actions))
        XCTAssertNil(story.branch, "A raw dash press without energy must not choose a branch")
        defaults.removePersistentDomain(forName: suite)
    }

    func testBlockedSlideCannotPayStoryFollowup() throws {
        let suite = "WorkdayStoryTests.blocked.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let city = GameCity.losAngeles
        let citySalt = city.rawValue.utf8.reduce(UInt64(0)) { $0 &* 31 &+ UInt64($1) }
        let story = WorkdayStory(defaults: defaults)
        story.reset(seed: citySalt)
        let chunks = course()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity, city: city, reserved: [])
        XCTAssertEqual(story.story, .coverClockIn)
        let first = try XCTUnwrap(story.first)
        XCTAssertEqual(story.advance(previous: CGRect(x: first.position.x - 30, y: 2, width: 30, height: 30),
                                     player: CGRect(x: first.position.x - 10, y: 2, width: 30, height: 30),
                                     grounded: true, actions: Self.performed(.jump)), .branchChosen(.careful))
        story.plan(chunks: chunks, edge: 200, playerX: first.position.x, nextBossX: .infinity,
                   city: city, reserved: [])
        let followup = try XCTUnwrap(story.followup)
        XCTAssertEqual(WorkdayStory.requiredAction(story: .coverClockIn, branch: .careful), .slide)

        let floor = CGRect(x: 0, y: followup.position.y - 100, width: 8_000, height: 100)
        let runner = PlayerController(startPosition: CGPoint(x: followup.position.x - 70,
                                                             y: followup.position.y + GameConfig.playerHeight / 2))
        _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        runner.addEnergy(1)
        _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(dashJustPressed: true),
                           solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(runner.isDashing)
        let previous = runner.hitbox
        let blockedEvents = runner.advance(dt: 1.0 / 60,
                                           input: PlayerInput(slideHeld: true, slideJustPressed: true),
                                           solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertFalse(blockedEvents.contains(.slideStarted))
        XCTAssertFalse(runner.isSliding)
        let blockedActions = WorkdayStory.performedActions(events: blockedEvents, isSliding: runner.isSliding,
                                                            isDashing: runner.isDashing)
        let result = story.advance(previous: previous,
                                   player: CGRect(x: followup.position.x - 20, y: followup.position.y + 2,
                                                  width: 30, height: 30),
                                   grounded: true, actions: blockedActions)
        XCTAssertNotEqual(result, .paid(WorkdayStory.reward(story: .coverClockIn, branch: .careful)))
        XCTAssertFalse(story.settled, "Blocked slide must leave the payout unsettled")
        defaults.removePersistentDomain(forName: suite)
    }

    func testActualPlayerPassingWithoutChoiceMissesAndStartsCooldown() throws {
        let chunks = course()
        let story = WorkdayStory()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        let marker = try XCTUnwrap(story.first)
        let floor = CGRect(x: 0, y: marker.position.y - 100, width: 10_000, height: 100)
        let runner = PlayerController(startPosition: CGPoint(x: marker.position.x - 100,
                                                             y: marker.position.y + GameConfig.playerHeight / 2))
        var outcome: WorkdayStory.Result?
        for _ in 0..<80 where outcome == nil {
            let previous = runner.hitbox
            let grounded = runner.isOnFloor
            _ = runner.advance(dt: 1.0 / 60, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            let actions = WorkdayStory.performedActions(events: [], isSliding: runner.isSliding,
                                                         isDashing: runner.isDashing)
            outcome = story.advance(previous: previous, player: runner.hitbox, grounded: grounded, actions: actions)
        }
        XCTAssertEqual(outcome, .missed)
        story.plan(chunks: chunks, edge: marker.position.x + 100, playerX: runner.position.x,
                   nextBossX: .infinity, city: .sanFrancisco, reserved: [])
        XCTAssertNil(story.first, "A missed cue must respect its cooldown")
    }

    func testMissedFollowupWaitsForCooldownBeforeNextStory() throws {
        let chunks = course()
        let story = WorkdayStory()
        story.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        let first = try XCTUnwrap(story.first)
        XCTAssertEqual(story.advance(previous: CGRect(x: first.position.x - 30, y: 2, width: 30, height: 30),
                                     player: CGRect(x: first.position.x - 10, y: 2, width: 30, height: 30),
                                     grounded: true, actions: Self.performed(.jump)),
                       .branchChosen(.careful))
        story.plan(chunks: chunks, edge: 200, playerX: first.position.x, nextBossX: .infinity,
                   city: .sanFrancisco, reserved: [])
        let followup = try XCTUnwrap(story.followup)
        let target = followup.position
        XCTAssertEqual(story.advance(previous: CGRect(x: target.x + 40, y: 2, width: 30, height: 30),
                                     player: CGRect(x: target.x + 60, y: 2, width: 30, height: 30),
                                     grounded: true,
                                     actions: WorkdayStory.performedActions(events: [], isSliding: false, isDashing: false)), .missed)
        story.plan(chunks: chunks, edge: target.x + 100, playerX: target.x + 100,
                   nextBossX: .infinity, city: .sanFrancisco, reserved: [])
        XCTAssertNil(story.first)
        story.plan(chunks: chunks, edge: target.x + 2_800, playerX: target.x + 2_800,
                   nextBossX: .infinity, city: .sanFrancisco, reserved: [])
        XCTAssertNotNil(story.first)
    }

    func testDailyIsolationAndMutualExclusionWithReservedRoof() {
        let chunks = course()
        let daily = WorkdayStory()
        daily.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                   city: .tokyo, reserved: [], mode: .daily(dateKey: "2026-12-22"))
        XCTAssertNil(daily.first)

        let exclusive = WorkdayStory()
        exclusive.plan(chunks: chunks, edge: 200, playerX: 0, nextBossX: .infinity,
                       city: .tokyo, reserved: [1])
        XCTAssertNotEqual(exclusive.reservedIndex, 1)
        XCTAssertEqual(exclusive.reservedIndex, 2)
    }

    func testNineCitiesGenerateAndCompleteRealTwoStageStories() throws {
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
            let firstPoint = first.position
            let firstResult = story.advance(
                previous: CGRect(x: firstPoint.x - 70, y: firstPoint.y + 2, width: 30, height: 30),
                player: CGRect(x: firstPoint.x - 20, y: firstPoint.y + 2, width: 30, height: 30),
                grounded: true, actions: Self.performed(.jump)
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
            let action = WorkdayStory.requiredAction(story: try XCTUnwrap(story.story), branch: .careful)
            let payout = story.advance(
                previous: CGRect(x: target.x - 70, y: target.y + 2, width: 30, height: 30),
                player: CGRect(x: target.x - 20, y: target.y + 2, width: 30, height: 30),
                grounded: true, actions: Self.performed(action)
            )
            guard case .paid = payout else { return XCTFail("No payout on generated follow-up for \(city)") }
            XCTAssertTrue(story.settled)
            // Towers can occupy the roofs this search used to use. The next story still has to appear.
            for right in stride(from: target.x + 100, through: target.x + 12_000, by: 100) where story.first == nil {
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
}
