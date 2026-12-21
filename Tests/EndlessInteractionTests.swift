import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class EndlessInteractionTests: XCTestCase {
    struct Offers {
        var canopies = Set<Int>()
        var flocks = Set<Int>()
        var rails = Set<Int>()
        var ink = Set<Int>()
        var early = false
    }

    // A clean pace probe, not a bot: the controller accelerates on a flat runway while
    // the real level and bonus systems stream at that position. Count only usable offers.
    private func sample(city: GameCity, seed: UInt64) -> Offers {
        let world = SKNode(), front = SKNode()
        let mods = RunModifiers.combine(city: city, theme: .day)
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
        builder.stampInkEnabled = true
        builder.reset(theme: GameTheme.day.palette, seed: seed, modifiers: mods, mode: .endless)
        let runner = PlayerController()
        runner.endlessPacingEnabled = true
        runner.modifiers = mods
        runner.reset(at: builder.startingPlayerPosition)
        let runway = [CGRect(x: 0, y: 0, width: 15_000, height: runner.hitbox.minY)]
        let canopy = CanopyBounceSystem(), guide = RooftopPigeonGuide()
        canopy.reset(seed: seed, isDaily: false, city: city, gravityScale: mods.gravityScale, startX: runner.startX)
        guide.reset(seed: seed, endless: true, worldLayer: world)
        var offers = Offers()
        var seenCanopies = Set<Int>()
        var seenArcs = Set<Int>()
        let dt = 1.0 / 30.0
        for _ in 0..<2400 {
            _ = runner.advance(dt: dt, input: PlayerInput(), solidRects: runway, isNearTakeoffEdge: false)
            let x = runner.position.x, speed = runner.velocity.x
            _ = builder.update(dt: dt, playerPosition: runner.position, playerVelocityX: speed,
                               isPlayerDashing: false, cameraLeftX: x - 170, cameraRightX: x + 500)
            canopy.sync(chunks: builder.chunks, solids: builder.allSolidRects, speed: speed, lastTrainPending: runner.distanceMeters < 1100, cameraRightX: x + 500)
            for (id, active) in canopy.active where seenCanopies.insert(id).inserted {
                XCTAssertGreaterThan(active.placement.rewardRect.minX, x + 500)
            }
            let tickets = (900...1100).contains(runner.distanceMeters)
            canopy.setSuspended(tickets, cameraRightX: x + 500)
            if tickets {
                guide.dismiss()
            } else {
                var frame = RooftopPigeonFrame(dt: dt, playerRect: runner.hitbox, playerX: x, playerSpeed: speed,
                    isPlayerOnFloor: true, distanceMeters: runner.distanceMeters,
                    chunks: builder.chunks.map { PigeonChunkSnapshot(chunk: $0) },
                    nextBossWorldX: builder.nextBossWorldX, attentionBusy: false, cameraLeftX: x - 170)
                frame.cameraRightX = x + 500
                guide.update(frame, reservedRoofs: Set(canopy.active.keys))
            }
            if let id = guide.activeChunkIndex {
                XCTAssertNil(canopy.active[id])
                if guide.activeArc != nil, seenArcs.insert(id).inserted {
                    XCTAssertTrue(guide.activeRewardRects.allSatisfy { $0.minX > x + 500 })
                }
                if guide.isFlockFlying, let arc = guide.activeArc, x >= arc.lipX {
                    offers.flocks.insert(id)
                }
            }
            for pad in canopy.armedPads(speed: speed) where (pad.minX...pad.maxX).contains(x) {
                offers.canopies.insert(pad.id)
            }
            for chunk in builder.chunks where chunk.frame.minX <= x && x < chunk.frame.maxX {
                if chunk.isCrane, let floor = chunk.solidRects.first {
                    let deck = CraneRailDeck(id: chunk.index, deckMinX: chunk.frame.minX,
                                             deckMaxX: chunk.frame.maxX, deckTopY: floor.maxY)
                    if let span = CraneChargeRailRules.span(for: deck), (span.startX...span.endX).contains(x) {
                        offers.rails.insert(chunk.index)
                    }
                }
                if let ink = chunk.legState?.ink, ink.phase == .open, let rect = ink.plan?.rect,
                   (rect.minX...rect.maxX).contains(x) { offers.ink.insert(chunk.index) }
            }
            if runner.distanceMeters < 400 && !(offers.flocks.isEmpty && offers.canopies.isEmpty && offers.rails.isEmpty && offers.ink.isEmpty) {
                offers.early = true
            }
            if runner.distanceMeters >= 1200 { break }
        }
        XCTAssertGreaterThanOrEqual(runner.distanceMeters, 1200)
        XCTAssertEqual(Set(builder.endlessPlanRecords.keys), Set(builder.chunks.map(\.index).filter { $0 >= 2 }))
        return offers
    }

    func testRewardStepsCanBeRunWithoutJumping() {
        let roof = CGRect(x: 0, y: 0, width: 576, height: 180)
        let solids = [roof] + LevelBuilder.rewardSteps(on: roof)
        for fps in [30, 60] {
            let runner = PlayerController()
            runner.reset(at: CGPoint(x: 40, y: roof.maxY + GameConfig.playerHeight / 2))
            var highest = roof.maxY
            for _ in 0..<(fps * 3) where !runner.isDead && runner.position.x < roof.maxX - 40 {
                _ = runner.advance(dt: 1.0 / Double(fps), input: PlayerInput(), solidRects: solids, isNearTakeoffEdge: false)
                highest = max(highest, runner.hitbox.minY)
            }
            XCTAssertFalse(runner.isDead)
            XCTAssertGreaterThan(runner.position.x, roof.midX + 80)
            XCTAssertEqual(highest, roof.maxY + LevelBuilder.endlessStepHeight, accuracy: 0.1)
        }
    }

    func testGeneratedHallwayEntrancesAcceptAnOrdinaryJump() {
        let world = SKNode(), front = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
        var checked = 0
        for seed in UInt64(1)...6 {
            builder.reset(theme: GameTheme.day.palette, seed: seed,
                          modifiers: RunModifiers(city: .shanghai, theme: .day), mode: .endless)
            var seen = Set<Int>()
            for x in stride(from: CGFloat(0), through: 14_000, by: 400) {
                _ = builder.update(dt: 1.0 / 60, playerPosition: CGPoint(x: x, y: -1000), playerVelocityX: 300,
                                   isPlayerDashing: false, cameraLeftX: x - 200, cameraRightX: x + 500)
                for (prev, hall) in zip(builder.chunks, builder.chunks.dropFirst())
                where hall.type == .hallway && seen.insert(hall.index).inserted {
                    // Isolate the entrance. A flat run-in gets the real runner up to cruising speed.
                    let edge = prev.frame.maxX
                    let runway = CGRect(x: edge - 4000, y: 0, width: 4010, height: prev.frame.maxY)
                    let solids = [runway] + hall.solidRects
                    let runner = PlayerController()
                    runner.reset(at: CGPoint(x: edge - 3400, y: runway.maxY + GameConfig.playerHeight / 2))
                    var jumpFrame: Int?
                    for frame in 0..<1300 {
                        if runner.position.x >= edge - 26 && jumpFrame == nil { jumpFrame = frame }
                        let input = PlayerInput(jumpHeld: jumpFrame.map { frame - $0 < 7 } ?? false,
                                                jumpJustPressed: jumpFrame == frame)
                        _ = runner.advance(dt: 1.0 / 60, input: input, solidRects: solids, isNearTakeoffEdge: false)
                        if runner.isDead || (runner.position.x > hall.frame.minX + 20 && runner.isOnFloor) { break }
                    }
                    XCTAssertFalse(runner.isDead, "seed \(seed), chunk \(hall.index)")
                    XCTAssertGreaterThan(runner.position.x, hall.frame.minX)
                    XCTAssertEqual(runner.hitbox.minY, hall.frame.maxY, accuracy: 0.1)
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testOptionalRoutesOnAcceleratingRuns() {
        let count = ProcessInfo.processInfo.environment["VERGE_SAMPLE_ALL"] == "1" ? 12 : 2
        var totalPads = 0, totalBirds = 0, totalRails = 0, totalInk = 0
        for city in GameCity.allCases {
            let runs = (1...count).map { seed in autoreleasepool { sample(city: city, seed: UInt64(seed)) } }
            let pads = runs.filter { !$0.canopies.isEmpty }.count
            let birds = runs.filter { !$0.flocks.isEmpty }.count
            let rails = runs.filter { !$0.rails.isEmpty }.count
            let inks = runs.filter { !$0.ink.isEmpty }.count
            let early = runs.filter(\.early).count
            print("OFFERS \(city) runs=\(count) early=\(early) pads=\(pads) birds=\(birds) rails=\(rails) ink=\(inks)")
            if count == 12 {
                XCTAssertGreaterThan(birds, 0, "Offscreen planning left \(city) without a pigeon route")
            }
            totalPads += pads
            totalBirds += birds
            totalRails += rails
            totalInk += inks
        }
        for total in [totalPads, totalBirds, totalRails, totalInk] {
            XCTAssertGreaterThanOrEqual(total, count, "An optional route rarely appears across the nine cities")
        }
    }
}
