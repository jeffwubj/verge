import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class OfficeMeetingTests: XCTestCase {
    private func roofs() -> [SequenceChunk] {
        (2...5).map { index in
            let frame = CGRect(x: 1800 + (index - 2) * 480, y: 0, width: 400, height: 120)
            return SequenceChunk(type: .roof, index: index, frame: frame, rootNode: SKNode(), solidRects: [frame],
                                 takeoffEdge: TakeoffEdge(x: frame.maxX, y: frame.maxY))
        }
    }

    func testZeroEnergySlideOrSkipAndSinglePayout() throws {
        for slide in [false, true] {
            let chunks = roofs()
            let meeting = OfficeMeeting()
            meeting.plan(chunks: chunks, edge: 1600, startX: 40, nextBossX: 16000, reserved: [])
            let invite = try XCTUnwrap(meeting.invitation)
            let reward = try XCTUnwrap(meeting.envelope)
            XCTAssertEqual(reward.index, invite.index + 1)
            let runner = PlayerController(startPosition: CGPoint(x: 1810, y: 129))
            var events = [OfficeMeeting.Event]()
            for _ in 0..<200 {
                let previous = runner.hitbox
                let input = PlayerInput(slideHeld: slide && previous.midX >= invite.point.x - 64)
                runner.advance(dt: 1/60, input: input, solidRects: [chunks[0].frame], isNearTakeoffEdge: false)
                if let event = meeting.advance(previous: previous, player: runner.hitbox,
                                               grounded: runner.isOnFloor, sliding: runner.isSliding) {
                    events.append(event)
                }
                if runner.position.x >= invite.point.x + 72 { break }
            }
            XCTAssertEqual(events, [slide ? .declined : .skipped])
            XCTAssertFalse(runner.isDead)
            let before = CGRect(x: reward.point.x - 40, y: 120, width: 10, height: 18)
            for attempt in 0...1 {
                let result = meeting.advance(previous: before, player: before.offsetBy(dx: 80, dy: 0),
                                             grounded: true, sliding: false)
                XCTAssertEqual(result, slide && attempt == 0 ? .paid : nil)
            }
            XCTAssertTrue(meeting.finished)
            // A declined invitation and a paid envelope are spent like pickups. Anything the
            // runner merely passed stays on its roof until the chunk scrolls off.
            XCTAssertEqual(invite.node.parent == nil, slide)
            XCTAssertEqual(reward.node.parent == nil, slide)
            meeting.reset()
            XCTAssertFalse(meeting.declined)
            XCTAssertFalse(meeting.finished)
            XCTAssertTrue(meeting.reservedRoofs.isEmpty)
        }
    }

    func testOffscreenReservationsSetPiecesAndDeadline() throws {
        let chunks = roofs()
        let meeting = OfficeMeeting()
        chunks[1].splitRoute = SplitRoute(kind: .gallery, roof: chunks[1].frame, id: 3, root: chunks[1].rootNode)
        meeting.plan(chunks: chunks, edge: 1990, startX: 40, nextBossX: 16000, reserved: [4])
        XCTAssertNil(meeting.invitation)
        meeting.plan(chunks: chunks, edge: 1600, startX: 40, nextBossX: 2600, reserved: [])
        XCTAssertNil(meeting.invitation)
        meeting.plan(chunks: chunks, edge: 1600, startX: 40, nextBossX: 16000, reserved: [4])
        let invite = try XCTUnwrap(meeting.invitation)
        let reward = try XCTUnwrap(meeting.envelope)
        XCTAssertEqual(reward.index, invite.index, "A safe same-roof fallback should remain playable")
        let runner = CGRect(x: invite.point.x, y: 120, width: 10, height: 10)
        XCTAssertEqual(meeting.advance(previous: runner, player: runner, grounded: true, sliding: true), .declined)
        let beforeReward = CGRect(x: reward.point.x - 30, y: 120, width: 10, height: 18)
        XCTAssertEqual(meeting.advance(previous: beforeReward, player: beforeReward.offsetBy(dx: 60, dy: 0),
                                       grounded: true, sliding: false), .paid)
        XCTAssertTrue(meeting.reservedRoofs.isEmpty)
    }

    func testTrainExclusionAndOverflyingEnvelope() throws {
        let chunks = roofs()
        let meeting = OfficeMeeting()
        meeting.plan(chunks: chunks, edge: 1600, startX: -7000, nextBossX: 16000, reserved: [])
        XCTAssertNil(meeting.invitation)
        meeting.plan(chunks: chunks, edge: 1600, startX: 40, nextBossX: 16000, reserved: [])
        let invite = try XCTUnwrap(meeting.invitation)
        let reward = try XCTUnwrap(meeting.envelope)
        XCTAssertFalse(invite.node.hasActions())
        XCTAssertFalse(reward.node.hasActions())
        let slide = CGRect(x: invite.point.x, y: 120, width: 10, height: 10)
        XCTAssertEqual(meeting.advance(previous: slide, player: slide, grounded: true, sliding: true), .declined)
        let high = CGRect(x: reward.point.x - 40, y: 180, width: 10, height: 18)
        XCTAssertEqual(meeting.advance(previous: high, player: high.offsetBy(dx: 80, dy: 0),
                                       grounded: false, sliding: false), .expired)
        XCTAssertNotNil(reward.node.parent, "an expired envelope stays drawn until its roof scrolls off")
    }

    func testGeneratedOffers() {
        var offers = [Int](), rewards = 0
        for city in GameCity.allCases {
            for seed in UInt64(1)...4 {
                let world = SKNode(), front = SKNode()
                let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
                let mods = RunModifiers.combine(city: city, theme: .day)
                builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .endless)
                let meeting = OfficeMeeting()
                let canopy = CanopyBounceSystem()
                let start = builder.startingPlayerPosition.x
                canopy.reset(seed: seed, isDaily: false, city: city, gravityScale: mods.gravityScale, startX: start)
                for x in stride(from: CGFloat(40), through: 8200, by: 32) {
                    let edge = x + 540
                    _ = builder.update(dt: 1/60, playerPosition: CGPoint(x: x, y: 500), playerVelocityX: 320,
                                       isPlayerDashing: false, cameraLeftX: x - 160, cameraRightX: edge)
                    canopy.sync(chunks: builder.chunks, solids: builder.allSolidRects, speed: 320,
                                lastTrainPending: true, cameraRightX: edge)
                    meeting.plan(chunks: builder.chunks, edge: edge, startX: start, nextBossX: builder.nextBossWorldX,
                                 reserved: Set(canopy.active.keys))
                    guard let invite = meeting.invitation else { continue }
                    XCTAssertTrue(meeting.reservedRoofs.isDisjoint(with: canopy.active.keys))
                    if meeting.envelope != nil || x > invite.point.x + OfficeMeeting.deadline || x >= 8192 {
                        offers.append(Int((invite.point.x - start) / 10))
                        if meeting.envelope != nil { rewards += 1 }
                        break
                    }
                }
                withExtendedLifetime((world, front)) {}
            }
        }
        print("Office meeting first offers", offers.sorted(), "rewards", rewards)
        XCTAssertGreaterThanOrEqual(offers.count, 30)
        // A deadline may elapse without a safe second roof. Monitor the share
        // of actual invitations that can pay out as well as early visibility.
        XCTAssertGreaterThanOrEqual(rewards * 5, offers.count * 3)
        XCTAssertGreaterThanOrEqual(offers.filter { $0 < 400 }.count, 20)
    }
}
