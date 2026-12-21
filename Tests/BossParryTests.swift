import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class BossParryTests: XCTestCase {
    override func tearDown() {
        MotionEffectsPolicy.reduceMotionOverride = nil
        super.tearDown()
    }

    // MARK: - Rules

    func testFreshDashParriesOnlyInEndlessAndEverythingElseKeepsLegacyOutcome() {
        let fresh = GameConfig.dashDuration - 0.05
        let stale = GameConfig.dashDuration - BossParryRules.parryDashWindow - 0.02

        XCTAssertEqual(BossParryRules.contact(parryEnabled: true, isDashing: true, isFlying: false, dashRemaining: fresh), .parried)
        // Daily: the same fresh dash keeps the legacy smash.
        XCTAssertEqual(BossParryRules.contact(parryEnabled: false, isDashing: true, isFlying: false, dashRemaining: fresh), .smashed)
        // A dash that started too early still smashes rather than parrying.
        XCTAssertEqual(BossParryRules.contact(parryEnabled: true, isDashing: true, isFlying: false, dashRemaining: stale), .smashed)
        // Flight smash is untouched.
        XCTAssertEqual(BossParryRules.contact(parryEnabled: true, isDashing: false, isFlying: true, dashRemaining: 0), .smashed)
        // No protection: hit, exactly as before.
        XCTAssertEqual(BossParryRules.contact(parryEnabled: true, isDashing: false, isFlying: false, dashRemaining: 0), .struck)
        XCTAssertEqual(BossParryRules.contact(parryEnabled: false, isDashing: false, isFlying: false, dashRemaining: 0), .struck)
    }

    func testParryNeedsNoEnergyBeyondTheDashItself() {
        // Rules read only dash/flight state; nothing gates the parry on stored energy.
        XCTAssertEqual(
            BossParryRules.contact(parryEnabled: true, isDashing: true, isFlying: false, dashRemaining: GameConfig.dashDuration),
            .parried
        )
    }

    // MARK: - Level encounter

    private struct Encounter {
        let world: SKNode
        let foreground: SKNode
        let builder: LevelBuilder
        let chunk: SequenceChunk
        let standPoint: CGPoint
    }

    private func makeEncounter(city: GameCity = .tokyo) throws -> Encounter {
        let world = SKNode()
        let foreground = SKNode()
        let builder = LevelBuilder(worldLayer: world, foregroundLayer: foreground, theme: GameTheme.day.palette)
        builder.reset(theme: GameTheme.day.palette, seed: 42, modifiers: RunModifiers.combine(city: city, theme: .day))
        _ = builder.update(dt: 0, playerPosition: builder.startingPlayerPosition, playerVelocityX: 0, isPlayerDashing: false, cameraLeftX: 0, cameraRightX: 17_000)
        let chunk = try XCTUnwrap(builder.chunks.first { $0.type == .boss })
        let boss = try XCTUnwrap(chunk.bossState)
        let stand = CGPoint(x: boss.bossNode.position.x - BossVisualMetrics.visibleAhead + 12, y: chunk.frame.maxY + GameConfig.playerHeight * 0.5)
        return Encounter(world: world, foreground: foreground, builder: builder, chunk: chunk, standPoint: stand)
    }

    @discardableResult
    private func step(_ e: Encounter, at point: CGPoint, dashing: Bool = false) -> [LevelBuilder.LevelEvent] {
        e.builder.update(dt: 1.0 / 60.0, playerPosition: point, playerVelocityX: 0, isPlayerDashing: dashing, cameraLeftX: point.x - 300, cameraRightX: 17_000)
    }

    /// Runs until the device touches the runner standing at `standPoint`; returns the contact events.
    private func runUntilContact(_ e: Encounter) -> [LevelBuilder.LevelEvent] {
        for _ in 0..<240 {
            let events = step(e, at: e.standPoint)
            if events.contains(.bossProjectileHit) { return events }
        }
        return []
    }

    func testContactIsHeldWithoutSettlingUntilTheSceneResolvesIt() throws {
        let e = try makeEncounter()
        let events = runUntilContact(e)
        XCTAssertEqual(events.filter { $0 == .bossProjectileHit }.count, 1)
        let boss = try XCTUnwrap(e.chunk.bossState)
        XCTAssertEqual(boss.phase, .contact)
        // Nothing settled yet: no burst, and the device is still visible for a possible return.
        XCTAssertFalse(boss.projectileNode.isHidden)
        XCTAssertNil(e.foreground.childNode(withName: "boss.impact"))

        // Further frames neither move the device nor report a second contact.
        let held = boss.projectileNode.position
        for _ in 0..<10 {
            XCTAssertFalse(step(e, at: e.standPoint).contains(.bossProjectileHit))
        }
        XCTAssertEqual(e.chunk.bossState?.projectileNode.position, held)

        XCTAssertTrue(e.builder.resolveBossProjectileContact(.struck))
        XCTAssertNotNil(e.foreground.childNode(withName: "boss.impact"))
        XCTAssertTrue(boss.projectileNode.isHidden)
        XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.struck))
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.parried))
    }

    func testOrdinaryAvoidanceStillMissesWithNoContact() throws {
        let e = try makeEncounter()
        // Stand still until the throw is aimed, then jump well above the locked target.
        for _ in 0..<240 where e.chunk.bossState?.phase != .launched {
            XCTAssertFalse(step(e, at: e.standPoint).contains(.bossProjectileHit))
        }
        XCTAssertEqual(e.chunk.bossState?.phase, .launched)
        let high = CGPoint(x: e.standPoint.x, y: e.standPoint.y + 120)
        var missed = false
        for _ in 0..<240 {
            let events = step(e, at: high)
            XCTAssertFalse(events.contains(.bossProjectileHit))
            if events.contains(where: { if case .bossProjectileMissed = $0 { return true } else { return false } }) {
                missed = true
                break
            }
        }
        XCTAssertTrue(missed)
        XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.parried))
    }

    func testSlideAfterTheThrowIsAimedKeepsTheLegacyContactOutcome() throws {
        let e = try makeEncounter()
        // Stand still until the throw is aimed, then slide. The device was locked on the standing
        // body, and the builder's collision rect has never shrunk for a slide, so this is a contact
        // in Build 16 too. Parry support must not change that legacy outcome.
        for _ in 0..<240 where e.chunk.bossState?.phase != .launched {
            step(e, at: e.standPoint)
        }
        let low = CGPoint(x: e.standPoint.x, y: e.chunk.frame.maxY + GameConfig.slideHeight * 0.5)
        var hits = 0
        for _ in 0..<240 {
            hits += step(e, at: low).filter { $0 == .bossProjectileHit }.count
            if e.chunk.bossState?.phase == .contact || e.chunk.bossState?.phase == .resolved { break }
        }
        XCTAssertEqual(hits, 1, "a slide does not dodge a device locked on the standing body")
        XCTAssertEqual(e.chunk.bossState?.phase, .contact)
        // A slide is neither a dash nor flight, so the scene's decision is the legacy hit, once.
        XCTAssertEqual(
            BossParryRules.contact(parryEnabled: true, isDashing: false, isFlying: false, dashRemaining: 0),
            .struck
        )
        XCTAssertTrue(e.builder.resolveBossProjectileContact(.struck))
        XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.struck))
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.parried))
    }

    func testParryReturnsDeviceToBossOnceAndPaysOnce() throws {
        let e = try makeEncounter(city: .shanghai)
        let encounter = BossParryEncounter()
        let boss = try XCTUnwrap(e.chunk.bossState)
        encounter.beginTelegraph(boss: boss, parryEnabled: true)

        _ = runUntilContact(e)
        XCTAssertEqual(e.chunk.bossState?.phase, .contact)
        XCTAssertTrue(e.builder.resolveBossProjectileContact(.parried))
        let contact = try XCTUnwrap(e.chunk.bossState?.projectilePosition)
        XCTAssertTrue(encounter.beginReturn())
        // SpriteKit rounds node positions to single precision at long world distances.
        let start = try XCTUnwrap(encounter.returnFlight?.start)
        XCTAssertEqual(start.x, contact.x, accuracy: 0.01)
        XCTAssertEqual(start.y, contact.y, accuracy: 0.01)
        XCTAssertFalse(encounter.beginReturn())
        XCTAssertTrue(encounter.claimBonus())
        XCTAssertFalse(encounter.claimBonus())
        XCTAssertEqual(e.chunk.bossState?.phase, .returned)
        // No legacy burst on a parry and the device is still in play.
        XCTAssertNil(e.foreground.childNode(withName: "boss.impact"))
        XCTAssertFalse(boss.projectileNode.isHidden)

        let startX = boss.projectileNode.position.x
        var arrived = false
        for _ in 0..<60 {
            // Level keeps running but never re-hits or moves the returned device itself.
            XCTAssertFalse(step(e, at: e.standPoint, dashing: true).contains(.bossProjectileHit))
            if encounter.advanceReturn(dt: 1.0 / 60.0) {
                arrived = true
                break
            }
        }
        XCTAssertTrue(arrived)
        XCTAssertGreaterThan(boss.projectileNode.position.x, startX)
        let hand = BossParryVisuals.recoilTarget(bossNode: boss.bossNode)
        XCTAssertEqual(boss.projectileNode.position.x, hand.x, accuracy: 0.5)
        XCTAssertTrue(boss.projectileNode.isHidden)
        XCTAssertNotNil(boss.bossNode.childNode(withName: BossVisualBuilders.NodeName.silhouette)?.action(forKey: BossParryVisuals.NodeName.recoil))
        XCTAssertFalse(encounter.claimBonus())

        e.builder.finishBossReturn()
        XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
        XCTAssertFalse(encounter.advanceReturn(dt: 1.0 / 60.0))
    }

    func testDashAndFlightSmashStillResolveAsLegacySmash() throws {
        for flying in [false, true] {
            let e = try makeEncounter()
            _ = runUntilContact(e)
            let outcome = BossParryRules.contact(
                parryEnabled: true,
                isDashing: !flying,
                isFlying: flying,
                dashRemaining: flying ? 0 : GameConfig.dashDuration - BossParryRules.parryDashWindow - 0.03
            )
            XCTAssertEqual(outcome, .smashed)
            XCTAssertTrue(e.builder.resolveBossProjectileContact(outcome))
            XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
            XCTAssertTrue(e.chunk.bossState?.projectileNode.isHidden ?? false)
            XCTAssertNotNil(e.foreground.childNode(withName: "boss.impact"))
        }
    }

    func testDailyRunKeepsLegacySmashAndNoParryCue() throws {
        let e = try makeEncounter()
        let encounter = BossParryEncounter()
        let boss = try XCTUnwrap(e.chunk.bossState)
        encounter.beginTelegraph(boss: boss, parryEnabled: false)
        encounter.noteLaunch()
        XCTAssertNil(boss.bossNode.childNode(withName: BossParryVisuals.NodeName.telegraphCue))
        XCTAssertNil(boss.projectileNode.childNode(withName: BossParryVisuals.NodeName.projectileCue))

        _ = runUntilContact(e)
        let outcome = BossParryRules.contact(parryEnabled: false, isDashing: true, isFlying: false, dashRemaining: GameConfig.dashDuration)
        XCTAssertEqual(outcome, .smashed)
        XCTAssertFalse(encounter.beginReturn())
        XCTAssertFalse(encounter.claimBonus())
        XCTAssertTrue(e.builder.resolveBossProjectileContact(outcome))
        XCTAssertEqual(e.chunk.bossState?.phase, .resolved)
    }

    func testEndlessTelegraphShowsNonColourCueAndLaunchMarksDevice() throws {
        let e = try makeEncounter()
        let encounter = BossParryEncounter()
        let boss = try XCTUnwrap(e.chunk.bossState)
        encounter.beginTelegraph(boss: boss, parryEnabled: true)
        BossParryVisuals.showParryTelegraph(on: boss.bossNode, city: .tokyo)
        let cue = try XCTUnwrap(boss.bossNode.childNode(withName: BossParryVisuals.NodeName.telegraphCue))
        // Cue is built from shapes (diamond + return chevron), not from a colour swap.
        XCTAssertGreaterThanOrEqual(cue.children.compactMap { $0 as? SKShapeNode }.count, 3)

        encounter.noteLaunch()
        XCTAssertNotNil(boss.projectileNode.childNode(withName: BossParryVisuals.NodeName.projectileCue))

        encounter.endWithoutParry()
        XCTAssertNil(boss.bossNode.childNode(withName: BossParryVisuals.NodeName.telegraphCue))
        XCTAssertNil(boss.projectileNode.childNode(withName: BossParryVisuals.NodeName.projectileCue))
    }

    func testReduceMotionKeepsCuesStaticAndRecoilShort() throws {
        MotionEffectsPolicy.reduceMotionOverride = true
        let e = try makeEncounter()
        let boss = try XCTUnwrap(e.chunk.bossState)
        BossParryVisuals.showParryTelegraph(on: boss.bossNode, city: .tokyo)
        let cue = try XCTUnwrap(boss.bossNode.childNode(withName: BossParryVisuals.NodeName.telegraphCue))
        XCTAssertFalse(cue.hasActions())
        for child in cue.children { XCTAssertFalse(child.hasActions()) }

        BossParryVisuals.markParryable(projectileNode: boss.projectileNode)
        XCTAssertFalse(boss.projectileNode.childNode(withName: BossParryVisuals.NodeName.projectileCue)?.hasActions() ?? true)

        BossParryVisuals.playRecoil(on: boss.bossNode, style: GameCity.tokyo.bossStyle)
        XCTAssertNil(boss.bossNode.childNode(withName: MotionEffectsPolicy.transientNodeName))
    }

    func testCleanupOnRestartAndChunkRecycleLeavesNoParryNodes() throws {
        let e = try makeEncounter()
        let encounter = BossParryEncounter()
        let boss = try XCTUnwrap(e.chunk.bossState)
        encounter.beginTelegraph(boss: boss, parryEnabled: true)
        BossParryVisuals.showParryTelegraph(on: boss.bossNode, city: .tokyo)
        _ = runUntilContact(e)
        XCTAssertTrue(e.builder.resolveBossProjectileContact(.parried))
        XCTAssertTrue(encounter.beginReturn())
        _ = encounter.advanceReturn(dt: 1.0 / 60.0)
        XCTAssertTrue(encounter.isReturning)

        // Restart mid-return hides the device and forgets the encounter.
        encounter.reset()
        XCTAssertFalse(encounter.isReturning)
        XCTAssertNil(encounter.boss)
        XCTAssertTrue(boss.projectileNode.isHidden)
        XCTAssertFalse(encounter.claimBonus())
        encounter.reset()

        // Level reset drops the boss chunk and every node it owned.
        e.builder.reset(theme: GameTheme.day.palette, seed: 7, modifiers: RunModifiers.combine(city: .tokyo, theme: .day))
        // The old chunk root is detached from the world, taking the boss and any cue with it.
        XCTAssertNil(e.chunk.rootNode.parent)
        XCTAssertNil(e.builder.activeBossState)
        XCTAssertFalse(e.builder.resolveBossProjectileContact(.parried))
    }

    func testReturnFlightIsDeterministicAndEndsAtTheBoss() {
        var a = BossParryReturnFlight(start: CGPoint(x: 100, y: 80), end: CGPoint(x: 260, y: 140))
        var b = a
        var last = CGPoint.zero
        var steps = 0
        while !a.isComplete && steps < 100 {
            last = a.advance(dt: 1.0 / 60.0)
            XCTAssertEqual(last, b.advance(dt: 1.0 / 60.0))
            steps += 1
        }
        XCTAssertTrue(a.isComplete)
        XCTAssertEqual(last.x, 260, accuracy: 0.001)
        XCTAssertEqual(last.y, 140, accuracy: 0.001)
    }
}
