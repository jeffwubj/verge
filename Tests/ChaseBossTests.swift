import SpriteKit
import UIKit
import XCTest
@testable import Verge

@MainActor
final class ChaseBossTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    /// An endless flat roof strip from x = 0 to `length`, tops at y = 200.
    private func flatTerrain(length: CGFloat = 400_000) -> ChaseBossTerrain {
        ChaseBossTerrain(surfaces: [ChaseBossSurface(minX: 0, maxX: length, top: 200)])
    }

    /// Roofs of `width` separated by `gap`, starting at x = 0.
    private func gappedTerrain(width: CGFloat, gap: CGFloat, count: Int, rise: CGFloat = 0) -> ChaseBossTerrain {
        var surfaces: [ChaseBossSurface] = []
        var x: CGFloat = 0
        for i in 0..<count {
            surfaces.append(ChaseBossSurface(minX: x, maxX: x + width, top: 200 + CGFloat(i) * rise))
            x += width + gap
        }
        return ChaseBossTerrain(surfaces: surfaces)
    }

    /// Runs the chase with a runner moving at `speed(t)`, returning every event.
    @discardableResult
    private func run(
        _ chase: ChaseBoss,
        seconds: TimeInterval,
        startX: CGFloat,
        speed: (TimeInterval) -> CGFloat,
        terrain: ChaseBossTerrain,
        isEndless: Bool = true,
        exclusion: ChaseBossExclusion? = nil,
        startMeters: Int = ChaseBossTuning.startDistanceMeters,
        onFrame: ((ChaseBoss, CGFloat) -> Void)? = nil
    ) -> (events: [ChaseBossEvent], runnerX: CGFloat) {
        var runnerX = startX
        var t: TimeInterval = 0
        var events: [ChaseBossEvent] = []
        while t < seconds {
            let v = speed(t)
            runnerX += v * CGFloat(dt)
            let meters = startMeters + Int((runnerX - startX) / 10)
            events += chase.update(ChaseBossFrame(
                dt: dt, isEndless: isEndless, distanceMeters: meters, runnerX: runnerX, runnerSpeed: v,
                runnerFeetY: 200, runnerAlive: true, exclusion: exclusion, terrain: terrain
            ))
            onFrame?(chase, runnerX)
            t += dt
            if events.contains(.caught) { break }
        }
        return (events, runnerX)
    }

    /// Brings a fresh chase to the point just after the boss appears, runner at 300 pt/s.
    private func startedChase(terrain: ChaseBossTerrain) -> (ChaseBoss, CGFloat) {
        let chase = ChaseBoss()
        // Warm the 4 s window at a normal pace, past 1000 m.
        let warm = run(chase, seconds: 5, startX: 20_000, speed: { _ in 420 }, terrain: terrain)
        XCTAssertEqual(chase.phase, .idle)
        // Then stay slow until he appears.
        var x = warm.runnerX
        var t: TimeInterval = 0
        while chase.phase != .chasing, t < 10 {
            x += 300 * CGFloat(dt)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2200, runnerX: x, runnerSpeed: 300,
                                        runnerFeetY: 200, runnerAlive: true, exclusion: nil, terrain: terrain))
            t += dt
        }
        XCTAssertEqual(chase.phase, .chasing)
        return (chase, x)
    }

    // MARK: - Summoning

    func testSustainedSlownessSummonsTheBoss() {
        let chase = ChaseBoss()
        let terrain = flatTerrain()
        let warm = run(chase, seconds: 5, startX: 20_000, speed: { _ in 420 }, terrain: terrain)
        XCTAssertFalse(chase.isActive)
        // Stay slow until he appears, then stop so the catch that follows is a separate test.
        var x = warm.runnerX
        var events: [ChaseBossEvent] = []
        var t: TimeInterval = 0
        while !events.contains(.appeared), t < 8 {
            x += 300 * CGFloat(dt)
            events += chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2200 + Int((x - warm.runnerX) / 10),
                                                 runnerX: x, runnerSpeed: 300, runnerFeetY: 200, runnerAlive: true,
                                                 exclusion: nil, terrain: terrain))
            t += dt
        }
        XCTAssertTrue(events.contains(.warned))
        XCTAssertTrue(events.contains(.appeared))
        XCTAssertEqual(chase.phase, .chasing)
        // He appears behind the runner, not on top of him.
        XCTAssertEqual(chase.gap(runnerX: x), ChaseBossTuning.spawnBehind, accuracy: 0.01)
    }

    func testBriefSlownessDoesNotSummonTheBoss() {
        let chase = ChaseBoss()
        let terrain = flatTerrain()
        let warm = run(chase, seconds: 5, startX: 20_000, speed: { _ in 420 }, terrain: terrain)
        // A single stumble: half a second at 60% speed, then back to pace. Repeated every 3 s.
        var x = warm.runnerX
        var events: [ChaseBossEvent] = []
        for _ in 0..<6 {
            let dip = run(chase, seconds: 0.5, startX: x, speed: { _ in 250 }, terrain: terrain, startMeters: 2200)
            events += dip.events
            let cruise = run(chase, seconds: 2.5, startX: dip.runnerX, speed: { _ in 420 }, terrain: terrain, startMeters: 2200)
            events += cruise.events
            x = cruise.runnerX
        }
        // A short slowdown box: 1.2 s at 280 pt/s.
        let box = run(chase, seconds: 1.2, startX: x, speed: { _ in 280 }, terrain: terrain, startMeters: 2200)
        events += box.events
        let after = run(chase, seconds: 3, startX: box.runnerX, speed: { _ in 420 }, terrain: terrain, startMeters: 2200)
        events += after.events
        XCTAssertFalse(events.contains(.warned), "brief dips summoned the boss: \(events)")
        XCTAssertEqual(chase.phase, .idle)
    }

    func testBossDoesNotAppearBeforeTheStartDistance() {
        let chase = ChaseBoss()
        let result = run(chase, seconds: 12, startX: 0, speed: { _ in 250 }, terrain: flatTerrain(), startMeters: 0)
        XCTAssertFalse(result.events.contains(.warned))
        XCTAssertEqual(chase.phase, .idle)
    }

    func testSpeedingUpDuringTheWarningCallsItOff() {
        let chase = ChaseBoss()
        let terrain = flatTerrain()
        let warm = run(chase, seconds: 5, startX: 20_000, speed: { _ in 420 }, terrain: terrain)
        var x = warm.runnerX
        var t: TimeInterval = 0
        while chase.phase != .warning, t < 8 {
            x += 300 * CGFloat(dt)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2200, runnerX: x, runnerSpeed: 300,
                                        runnerFeetY: 200, runnerAlive: true, exclusion: nil, terrain: terrain))
            t += dt
        }
        XCTAssertEqual(chase.phase, .warning)
        let fast = run(chase, seconds: 1.0, startX: x, speed: { _ in 520 }, terrain: terrain, startMeters: 2200)
        XCTAssertTrue(fast.events.contains(.warningCancelled))
        XCTAssertFalse(fast.events.contains(.appeared))
    }

    // MARK: - Traversal

    func testBossJumpsGapsUsingChunkGeometry() throws {
        // Real generated endless level: read the roof tops from the live chunks.
        let world = SKNode(), front = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameCity.beijing.recommendedTheme.palette)
        builder.reset(theme: GameCity.beijing.recommendedTheme.palette, seed: 7,
                      modifiers: .combine(city: .beijing, theme: GameCity.beijing.recommendedTheme), mode: .endless)
        var probe: CGFloat = 0
        while probe < 14_000 {
            // Above the approach band, so building the stretch does not sink a tower before the check.
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 900), playerVelocityX: 380,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 600)
            probe += 300
        }
        let terrain = ChaseBossTerrain.from(chunks: builder.chunks)
        XCTAssertGreaterThan(terrain.surfaces.count, 10)

        // Gaps between the real roofs the boss will cross.
        let roofs = terrain.surfaces.filter { $0.maxX - $0.minX >= 40 }.sorted { $0.minX < $1.minX }
        func gapAhead(of x: CGFloat) -> (CGFloat, CGFloat)? {
            guard let i = roofs.lastIndex(where: { $0.minX <= x }), i + 1 < roofs.count else { return nil }
            return (roofs[i].maxX, roofs[i + 1].minX)
        }

        // Start the chase on a roof whose next stretch is ordinary gaps, not a gallery deck
        // laid over the roofs. A tower can move where that stretch begins.
        let chase = ChaseBoss()
        let startRoof = try XCTUnwrap(roofs.first { roof in
            guard roof.minX > 8_000 else { return false }
            // A gallery deck spans several roofs. Skip any stretch one of those covers.
            let spanEnd = roof.maxX + 3_600
            if roofs.contains(where: { $0.minX < roof.minX && $0.maxX > roof.maxX }) { return false }
            let ahead = roofs.filter { $0.minX >= roof.maxX - 1 && $0.minX < spanEnd && $0.maxX <= spanEnd + 800 }
            if ahead.contains(where: { candidate in
                roofs.contains { $0.minX < candidate.minX - 1 && $0.maxX > candidate.maxX + 1 }
            }) { return false }
            let gaps = zip(ahead, ahead.dropFirst()).filter { $1.minX - $0.maxX > 40 }.count
            return gaps >= 3
        })
        startedChaseOn(chase, terrain: terrain, runnerStart: startRoof.minX + (startRoof.maxX - startRoof.minX) * 0.5)
        var runnerX = chase.boss.x + 150
        var airborneOverGap = 0
        var landings = 0
        var wasAirborne = false
        var previousX = chase.boss.x
        var maxStep: CGFloat = 0
        var frames = 0
        while frames < 900, landings < 4, chase.phase != .caught {
            // Keep the runner just ahead so the boss keeps running the roofs instead of catching.
            runnerX = max(runnerX + 360 * CGFloat(dt), chase.boss.x + 120)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2300, runnerX: runnerX, runnerSpeed: 360,
                                        runnerFeetY: terrain.surface(at: runnerX)?.top ?? 200, runnerAlive: true,
                                        exclusion: nil, terrain: terrain))
            let body = chase.boss
            maxStep = max(maxStep, body.x - previousX)
            if !body.grounded, let (gapStart, gapEnd) = gapAhead(of: previousX), body.x > gapStart, body.x < gapEnd {
                airborneOverGap += 1
            }
            previousX = body.x
            if wasAirborne, body.grounded {
                landings += 1
                let roof = try XCTUnwrap(terrain.surface(at: body.x), "boss landed where there is no roof at \(body.x)")
                XCTAssertEqual(body.y, roof.top, accuracy: 0.01)
            }
            wasAirborne = !body.grounded
            XCTAssertGreaterThan(body.y, GameConfig.abyssY, "boss fell into a gap")
            frames += 1
            if body.y < GameConfig.abyssY { break }
        }
        XCTAssertGreaterThan(airborneOverGap, 0, "boss never jumped a gap")
        XCTAssertGreaterThanOrEqual(landings, 3, "boss did not land on the roofs after jumping")
        // No teleport: each step moved at most one frame of the fastest chase speed.
        XCTAssertLessThanOrEqual(maxStep, ChaseBossTuning.maximumJumpSpeed * CGFloat(dt) + 0.01)
    }

    /// Starts a chase so the boss stands on real terrain behind `runnerStart`.
    private func startedChaseOn(_ chase: ChaseBoss, terrain: ChaseBossTerrain, runnerStart: CGFloat) {
        func feet(_ x: CGFloat) -> CGFloat { terrain.surface(at: x)?.top ?? 200 }
        var x = runnerStart - 5 * 420
        for _ in 0..<300 {
            x += 420 * CGFloat(dt)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2300, runnerX: x, runnerSpeed: 420,
                                        runnerFeetY: feet(x), runnerAlive: true, exclusion: nil, terrain: terrain))
        }
        var t: TimeInterval = 0
        while chase.phase != .chasing, t < 10 {
            x += 300 * CGFloat(dt)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2300, runnerX: x, runnerSpeed: 300,
                                        runnerFeetY: feet(x), runnerAlive: true, exclusion: nil, terrain: terrain))
            t += dt
        }
        XCTAssertEqual(chase.phase, .chasing)
    }

    func testBossClearsSyntheticGapsAndLandsOnEachRoof() {
        let terrain = gappedTerrain(width: 260, gap: 110, count: 120)
        let (chase, startX) = startedChase(terrain: terrain)
        var jumps = 0
        var wasGrounded = true
        var fell = false
        var x = startX
        for _ in 0..<600 {
            // Runner keeps a slow but steady pace so the chase stays on.
            x = max(x + 300 * CGFloat(dt), chase.boss.x + 120)
            chase.update(ChaseBossFrame(dt: dt, isEndless: true, distanceMeters: 2300, runnerX: x, runnerSpeed: 300,
                                        runnerFeetY: 200, runnerAlive: true, exclusion: nil, terrain: terrain))
            if wasGrounded, !chase.boss.grounded { jumps += 1 }
            wasGrounded = chase.boss.grounded
            if chase.boss.grounded { XCTAssertEqual(chase.boss.y, 200, accuracy: 0.01) }
            if chase.boss.y < 150 { fell = true; break }
            if chase.phase == .caught || jumps >= 5 { break }
        }
        XCTAssertFalse(fell)
        XCTAssertGreaterThanOrEqual(jumps, 5)
    }

    // MARK: - Escape and catch

    func testSustainedSpeedMakesTheBossGiveUp() {
        let terrain = flatTerrain()
        let (chase, x) = startedChase(terrain: terrain)
        var gaveUp = false
        var disappeared = false
        let result = run(chase, seconds: 12, startX: x, speed: { _ in 520 }, terrain: terrain, startMeters: 2300) { chase, runnerX in
            if chase.phase == .givingUp { gaveUp = true }
            if gaveUp, chase.phase == .idle { disappeared = true }
            if chase.phase == .chasing || chase.phase == .givingUp {
                XCTAssertGreaterThan(chase.gap(runnerX: runnerX), 0, "boss passed the runner while being outrun")
            }
        }
        XCTAssertFalse(result.events.contains(.caught))
        XCTAssertTrue(gaveUp, "boss never gave up")
        XCTAssertTrue(disappeared, "boss never left after giving up")
    }

    func testDashCarryLetsASlowRunnerPullAway() {
        let terrain = flatTerrain()
        let (chase, x) = startedChase(terrain: terrain)
        // Match the carry a right swipe leaves: burst for the dash, then the retained gain.
        let carried: CGFloat = 300 + 150
        var gaveUp = false
        let result = run(chase, seconds: 8, startX: x, speed: { t in
            t < GameConfig.dashDuration ? 300 + GameConfig.dashSpeedBoost : carried
        }, terrain: terrain, startMeters: 2300) { chase, _ in
            if chase.phase == .givingUp { gaveUp = true }
        }
        XCTAssertFalse(result.events.contains(.caught))
        XCTAssertTrue(gaveUp, "holding the speed left after a swipe should shake the boss")
    }

    func testBossAheadOfTheRunnerIsNotACatch() {
        // Jumping past the runner used to count, because any gap under 18 did, including a negative one.
        XCTAssertFalse(ChaseBoss.bodiesTouch(
            bossX: 140, bossFeetY: 200,
            runnerX: 100, runnerFeetY: 200, runnerHeight: GameConfig.playerHeight
        ))
        // Standing just behind, the bodies overlap and that is a catch.
        XCTAssertTrue(ChaseBoss.bodiesTouch(
            bossX: 84, bossFeetY: 200,
            runnerX: 100, runnerFeetY: 200, runnerHeight: GameConfig.playerHeight
        ))
        // A jump that clears the runner's head does not touch.
        XCTAssertFalse(ChaseBoss.bodiesTouch(
            bossX: 100, bossFeetY: 200 + GameConfig.playerHeight + 4,
            runnerX: 100, runnerFeetY: 200, runnerHeight: GameConfig.playerHeight
        ))
    }

    func testSustainedSlownessLetsTheBossCatchTheRunner() {
        let terrain = flatTerrain()
        let (chase, x) = startedChase(terrain: terrain)
        let result = run(chase, seconds: 15, startX: x, speed: { _ in 300 }, terrain: terrain, startMeters: 2300)
        XCTAssertTrue(result.events.contains(.caught))
        XCTAssertEqual(chase.phase, .caught)
        XCTAssertTrue(chase.touchesRunner(ChaseBossFrame(
            dt: dt, isEndless: true, distanceMeters: 2300, runnerX: result.runnerX, runnerSpeed: 0,
            runnerFeetY: 200, runnerAlive: true, exclusion: nil, terrain: terrain
        )))

        // The catch ends the run with the new death reason and its epitaph.
        let runner = PlayerController(startPosition: CGPoint(x: 100, y: 209))
        let events = runner.kill(reason: .bossCatch)
        XCTAssertEqual(events, [.died(reason: .bossCatch)])
        XCTAssertEqual(runner.deathReason, .bossCatch)
        XCTAssertEqual(runner.epitaphKey, "bossCatch")

        let world = SKNode(), front = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameTheme.day.palette)
        builder.reset(theme: GameTheme.day.palette, seed: 1)
        let epitaph = builder.epitaph(for: runner.epitaphKey, distanceMeters: 1234, nearX: 100)
        XCTAssertEqual(epitaph.title, L10n.epitaphBossCatchTitle)
        XCTAssertTrue(epitaph.subtitle.contains("1234m"))
    }

    func testBossCatchEpitaphIsLocalizedAndMentionsTheBossInChinese() {
        let saved = L10n.preferredLanguage
        defer { L10n.preferredLanguage = saved }
        var seen = Set<String>()
        for language in [AppLanguage.zh, .ja, .ko, .en, .fr, .es] {
            L10n.preferredLanguage = language
            XCTAssertFalse(L10n.epitaphBossCatchTitle.isEmpty, "\(language)")
            XCTAssertFalse(L10n.epitaphBossCatchFlavor.isEmpty, "\(language)")
            XCTAssertFalse(L10n.chaseBossWarning.isEmpty, "\(language)")
            seen.insert(L10n.epitaphBossCatchTitle)
        }
        XCTAssertEqual(seen.count, 6, "each language needs its own text")
        L10n.preferredLanguage = .zh
        XCTAssertTrue(L10n.epitaphBossCatchTitle.contains("老板"))
        XCTAssertTrue(L10n.epitaphBossCatchTitle.contains("上班") || L10n.epitaphBossCatchTitle.contains("工作"))
        XCTAssertTrue(L10n.epitaphBossCatchFlavor.contains("老板"))
        XCTAssertFalse(L10n.epitaphBossCatchFlavor.contains("老爸"))
        L10n.preferredLanguage = .en
        XCTAssertTrue(L10n.epitaphBossCatchFlavor.contains("boss"))
        XCTAssertFalse(L10n.epitaphBossCatchFlavor.contains("Dad"))
    }

    /// The catch ends the run. The boss stays on the roof instead of being cleared with the death.
    func testCaughtBossStaysAfterTheRunEnds() {
        let terrain = flatTerrain()
        let (chase, x) = startedChase(terrain: terrain)
        let result = run(chase, seconds: 15, startX: x, speed: { _ in 300 }, terrain: terrain, startMeters: 2300)
        XCTAssertTrue(result.events.contains(.caught))
        let caughtX = chase.boss.x
        for _ in 0..<30 {
            chase.update(ChaseBossFrame(
                dt: dt, isEndless: true, distanceMeters: 2300, runnerX: result.runnerX, runnerSpeed: 0,
                runnerFeetY: 200, runnerAlive: false, exclusion: nil, terrain: terrain
            ))
        }
        XCTAssertEqual(chase.phase, .caught)
        XCTAssertTrue(chase.isVisible)
        XCTAssertEqual(chase.boss.x, caughtX)
    }

    // MARK: - Fairness

    func testChaseNeverStartsInDailyMode() {
        let chase = ChaseBoss()
        let result = run(chase, seconds: 20, startX: 20_000, speed: { _ in 220 }, terrain: flatTerrain(), isEndless: false, startMeters: 1500)
        XCTAssertTrue(result.events.isEmpty)
        XCTAssertEqual(chase.phase, .idle)

        let runner = PlayerController(startPosition: .zero)
        XCTAssertEqual(ChaseBossSystem.exclusion(isDaily: true, runner: runner, chunks: [], activeBoss: false, onSplit: false), .daily)
        XCTAssertNil(ChaseBossSystem.exclusion(isDaily: false, runner: runner, chunks: [], activeBoss: false, onSplit: false))
    }

    func testChaseNeverStartsDuringExcludedEncounters() {
        for exclusion in [ChaseBossExclusion.bossEncounter, .cityCast, .setPiece, .split, .flying, .revive] {
            let chase = ChaseBoss()
            let result = run(chase, seconds: 12, startX: 20_000, speed: { _ in 220 }, terrain: flatTerrain(),
                             exclusion: exclusion, startMeters: 1500)
            XCTAssertFalse(result.events.contains(.appeared), "\(exclusion) let the boss appear")
            XCTAssertEqual(chase.phase, .idle, "\(exclusion)")
        }
    }

    func testExclusionDuringAChasePausesItAndPreventsACatch() {
        let terrain = flatTerrain()
        let (chase, x) = startedChase(terrain: terrain)
        let gapBefore = chase.gap(runnerX: x)
        // A long set piece while the runner crawls: the boss must not close in or catch.
        let held = run(chase, seconds: 8, startX: x, speed: { _ in 200 }, terrain: terrain, exclusion: .setPiece, startMeters: 2300)
        XCTAssertFalse(held.events.contains(.caught))
        XCTAssertEqual(chase.phase, .paused)
        // The runner ran on while the boss held still.
        XCTAssertGreaterThan(chase.gap(runnerX: held.runnerX), gapBefore + 1000)
        XCTAssertGreaterThan(chase.gap(runnerX: held.runnerX), ChaseBossTuning.catchGap)
        // Once clear, the chase resumes and can still catch a slow runner.
        let resumed = run(chase, seconds: 15, startX: held.runnerX, speed: { _ in 300 }, terrain: terrain, startMeters: 2400)
        XCTAssertTrue(resumed.events.contains(.caught))
    }

    func testExclusionIsDetectedFromLiveLevelState() {
        let world = SKNode(), front = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: front, theme: GameCity.shanghai.recommendedTheme.palette)
        builder.reset(theme: GameCity.shanghai.recommendedTheme.palette, seed: 5,
                      modifiers: .combine(city: .shanghai, theme: GameCity.shanghai.recommendedTheme), mode: .endless)
        var probe: CGFloat = 0
        var sawSetPiece = false, sawBoss = false, sawCast = false, sawSplit = false
        let runner = PlayerController(startPosition: CGPoint(x: 40, y: 250))
        while probe < 40_000 {
            // Above the approach band, so building the stretch does not sink a tower before the check.
            _ = builder.update(dt: 1 / 60, playerPosition: CGPoint(x: probe, y: 900), playerVelocityX: 380,
                               isPlayerDashing: false, cameraLeftX: 0, cameraRightX: probe + 600)
            probe += 300
        }
        for chunk in builder.chunks {
            runner.reset(at: CGPoint(x: chunk.frame.midX, y: chunk.frame.maxY + 9))
            let exclusion = ChaseBossSystem.exclusion(isDaily: false, runner: runner, chunks: builder.chunks,
                                                      activeBoss: false, onSplit: false)
            if chunk.type == .boss { XCTAssertEqual(exclusion, .bossEncounter); sawBoss = true }
            else if chunk.citySetPiece != nil {
                // The chase checks a city character before a set piece. A character standing on
                // this roof is the nearer hazard; otherwise the set piece itself holds the chase.
                if let cast = chunk.cityCast, cast.phase != .resolved {
                    XCTAssertEqual(exclusion, .cityCast)
                    sawCast = true
                } else {
                    XCTAssertEqual(exclusion, .setPiece)
                    sawSetPiece = true
                }
            }
            else if chunk.splitRoute != nil { XCTAssertEqual(exclusion, .split); sawSplit = true }
            else if let cast = chunk.cityCast, cast.phase != .resolved { XCTAssertEqual(exclusion, .cityCast); sawCast = true }
        }
        XCTAssertTrue(sawSetPiece && sawBoss && sawSplit, "level sample missed an encounter kind: \(sawSetPiece) \(sawBoss) \(sawSplit) \(sawCast)")
        XCTAssertEqual(ChaseBossSystem.exclusion(isDaily: false, runner: runner, chunks: [], activeBoss: true, onSplit: false), .bossEncounter)
        XCTAssertEqual(ChaseBossSystem.exclusion(isDaily: false, runner: runner, chunks: [], activeBoss: false, onSplit: true), .split)
    }

    func testReviveGraceHoldsTheBossOff() {
        let chase = ChaseBoss()
        let terrain = flatTerrain()
        let warm = run(chase, seconds: 5, startX: 20_000, speed: { _ in 420 }, terrain: terrain)
        chase.noteRevive()
        let slow = run(chase, seconds: 2.5, startX: warm.runnerX, speed: { _ in 250 }, terrain: terrain, startMeters: 2200)
        XCTAssertFalse(slow.events.contains(.warned))
    }

    func testSwimmingNeverPoisonsSpeedOrLeavesFloatingBoss() {
        // 1. Live swimming runner always excludes the chasing boss even without chunk metadata.
        let water = SwimWaterVolume(
            id: 99, minX: 0, maxX: 1200, surfaceY: 40, bedY: -30,
            currentBoostX: 0, exitRampSpan: 80, exitTopY: 40
        )
        let swimmer = PlayerController(startPosition: CGPoint(x: 100, y: 42))
        swimmer.setSwimWaters([water])
        _ = swimmer.advance(dt: 1.0 / 60.0, input: PlayerInput(), solidRects: [], isNearTakeoffEdge: false)
        XCTAssertTrue(swimmer.isSwimming)
        XCTAssertEqual(ChaseBossSystem.exclusion(isDaily: false, runner: swimmer, chunks: [], activeBoss: false, onSplit: false), .setPiece)

        // 2. Slow swimming inside a setPiece must not poison the average speed window and ambush on exit.
        let chase = ChaseBoss()
        let terrain = flatTerrain()
        let swimPhase = run(chase, seconds: 6, startX: 20_000, speed: { _ in 170 }, terrain: terrain, exclusion: .setPiece, startMeters: 2300)
        let rightAfterExit = run(chase, seconds: 0.4, startX: swimPhase.runnerX, speed: { _ in 420 }, terrain: terrain, exclusion: nil, startMeters: 2400)
        XCTAssertFalse(rightAfterExit.events.contains(.warned), "Slow swimming must not trigger an immediate ambush right after exiting")

        // 3. If the boss's roof behind a huge culled theatre is gone and gap > 900, he gracefully calls off the chase.
        let (activeChase, x) = startedChase(terrain: terrain)
        let culledAhead = ChaseBossTerrain(surfaces: [ChaseBossSurface(minX: x + 1_100, maxX: x + 2_200, top: 80)])
        let events = activeChase.update(ChaseBossFrame(
            dt: 1.0 / 60.0, isEndless: true, distanceMeters: 1400,
            runnerX: x + 1_200, runnerSpeed: 360, runnerFeetY: 80, runnerHeight: 18,
            runnerAlive: true, exclusion: nil, terrain: culledAhead, briefcaseActive: false
        ))
        XCTAssertTrue(events.contains(.calledOff))
        XCTAssertEqual(activeChase.phase, .idle)
    }

    // MARK: - Art and sound

    func testArtPosesAreDrawnAndDistinct() {
        let poses: [ChaseBossPose] = [.idle, .run(0), .run(1), .run(2), .run(3), .jump, .grab, .laugh, .giveUp]
        var images: [Data] = []
        for pose in poses {
            let image = ChaseBossArt.image(pose: pose)
            XCTAssertGreaterThan(ChaseBossArt.opaquePixelCount(image), 400, "\(pose)")
            images.append(image.pngData() ?? Data())
        }
        XCTAssertEqual(Set(images).count, poses.count, "poses should differ")
        for cue in ChaseBossSynth.Cue.allCases {
            XCTAssertGreaterThan(ChaseBossSynth.shared.peak(of: cue), 0.2, "\(cue)")
        }
    }

    /// Saves a sheet of the boss art to /tmp/verge-chase-dd/art.png for a visual check.
    func testRenderArtSheet() throws {
        let poses: [(String, ChaseBossPose)] = [("idle", .idle), ("run0", .run(0)), ("run1", .run(1)), ("run2", .run(2)),
                                                ("run3", .run(3)), ("jump", .jump), ("grab", .grab), ("laugh", .laugh), ("giveUp", .giveUp)]
        let scale: CGFloat = 4
        let cell = CGSize(width: ChaseBossArt.canvas.width * scale, height: ChaseBossArt.canvas.height * scale)
        let size = CGSize(width: cell.width * CGFloat(poses.count), height: cell.height + 28)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.55, green: 0.72, blue: 0.86, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.36, green: 0.33, blue: 0.31, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: cell.height - 4, width: size.width, height: size.height - cell.height + 4))
            ctx.cgContext.interpolationQuality = .none
            for (i, entry) in poses.enumerated() {
                let rect = CGRect(x: CGFloat(i) * cell.width, y: 0, width: cell.width, height: cell.height)
                ChaseBossArt.image(pose: entry.1).draw(in: rect)
                (entry.0 as NSString).draw(at: CGPoint(x: rect.minX + 8, y: cell.height + 6),
                                           withAttributes: [.font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.white])
            }
        }
        let dir = URL(fileURLWithPath: "/tmp/verge-chase-dd", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("art.png")
        try XCTUnwrap(sheet.pngData()).write(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }
}
