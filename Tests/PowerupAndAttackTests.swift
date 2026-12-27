import CoreGraphics
import SpriteKit
import UIKit
import XCTest
@testable import Verge

@MainActor
final class PowerupAndAttackTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    override func tearDown() {
        MotionEffectsPolicy.resetForTesting()
        super.tearDown()
    }

    // MARK: - Part A: Power-up Pixel Art Assets

    func testDollarPickupSheetHasTwoDistinct16x16Frames() {
        let frames = AssetManifest.shared.sliceHorizontalSheet(named: "dollar-pickup", frameWidth: 16, frameHeight: 16)
        XCTAssertEqual(frames.count, 2, "dollar-pickup.png must slice into two 16x16 frames ($1 and $4)")
        for (idx, tex) in frames.enumerated() {
            XCTAssertEqual(tex.size().width, 16, accuracy: 0.01, "dollar frame \(idx) width")
            XCTAssertEqual(tex.size().height, 16, accuracy: 0.01, "dollar frame \(idx) height")
        }
        // Frame 0 ($1) and Frame 1 ($4) should be visually distinct.
        let img0 = UIImage(cgImage: frames[0].cgImage()).pngData()
        let img1 = UIImage(cgImage: frames[1].cgImage()).pngData()
        XCTAssertNotNil(img0)
        XCTAssertNotNil(img1)
        XCTAssertNotEqual(img0, img1, "$4 featured dollar frame should be visibly richer than $1 frame")
    }

    func testAllNineCitiesHaveCrisp16x16AbilityPickupArt() {
        let originalCity = AssetManifest.shared.activeCity
        defer { AssetManifest.shared.setActiveCity(originalCity) }

        var seenPNGs = Set<Data>()
        for city in GameCity.allCases {
            AssetManifest.shared.setActiveCity(city)
            XCTAssertTrue(AssetManifest.shared.hasImage(named: "ability-pickup"), "\(city.rawValue) missing ability-pickup.png")
            let tex = AssetManifest.shared.texture(named: "ability-pickup")
            XCTAssertEqual(tex.size().width, 16, accuracy: 0.01, "\(city.rawValue) ability width")
            XCTAssertEqual(tex.size().height, 16, accuracy: 0.01, "\(city.rawValue) ability height")
            if let data = UIImage(cgImage: tex.cgImage()).pngData() {
                seenPNGs.insert(data)
            }
        }
        XCTAssertEqual(seenPNGs.count, GameCity.allCases.count, "Every city must have unique ability art")
    }

    // MARK: - Part B: RoofCollectibleSystem Pickup VFX

    func testDollarPickupHasCompactGleamAndHonorsReduceMotion() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let normal = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 40, y: 200), style: .dollars)
        XCTAssertEqual(normal.name, "reward.pickup")
        XCTAssertNil(normal.childNode(withName: "reward.halo"))
        XCTAssertNil(normal.childNode(withName: "reward.groundGlow"))
        let icon = try XCTUnwrap(normal.childNode(withName: "reward.icon") as? SKSpriteNode)
        XCTAssertEqual(icon.size, dollarIconSize)
        let glint = try XCTUnwrap(icon.childNode(withName: "reward.dollarGlint"))
        let gleam = try XCTUnwrap(icon.childNode(withName: "reward.dollarGleam"))
        XCTAssertTrue(glint.hasActions())
        XCTAssertTrue(gleam.hasActions())

        MotionEffectsPolicy.reduceMotionOverride = true
        let reduced = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 40, y: 200), style: .dollars)
        let reducedIcon = try XCTUnwrap(reduced.childNode(withName: "reward.icon") as? SKSpriteNode)
        XCTAssertFalse(reducedIcon.hasActions())
        XCTAssertNil(reducedIcon.childNode(withName: "reward.dollarGleam"))
        let reducedGlint = try XCTUnwrap(reducedIcon.childNode(withName: "reward.dollarGlint"))
        XCTAssertFalse(reducedGlint.hasActions())
    }

    func testAbilityPickupHasDiamondBeaconAndFloatingMotes() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let node = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 60, y: 220), style: .ability)
        XCTAssertEqual(node.name, "reward.ability")
        XCTAssertNotNil(node.childNode(withName: "reward.halo"))
        XCTAssertNotNil(node.childNode(withName: "reward.groundGlow"))
        let diamond = try XCTUnwrap(node.childNode(withName: "reward.abilityDiamond"))
        XCTAssertTrue(diamond.hasActions())
        let motes = node.children.filter { $0.name == "reward.abilityMote" }
        XCTAssertGreaterThanOrEqual(motes.count, 2)

        MotionEffectsPolicy.reduceMotionOverride = true
        let reduced = RoofCollectibleVisualBuilder.make(texture: nil, at: CGPoint(x: 60, y: 220), style: .ability)
        let reducedDiamond = try XCTUnwrap(reduced.childNode(withName: "reward.abilityDiamond"))
        XCTAssertFalse(reducedDiamond.hasActions())
        XCTAssertTrue(reduced.children.filter { $0.name == "reward.abilityMote" }.isEmpty)
    }

    func testAbilityBurstTakeoffAndMagnetTrailHonorsReduceMotion() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let layer = SKNode()
        RoofCollectibleVisualBuilder.playAbilityBurst(at: CGPoint(x: 100, y: 120), in: layer)
        let burst = try XCTUnwrap(layer.childNode(withName: "reward.abilityBurst"))
        XCTAssertNotNil(burst.childNode(withName: "reward.burstCore"))
        XCTAssertNotNil(burst.childNode(withName: "reward.burstRing"))
        XCTAssertGreaterThan(burst.children.count, 10, "Full burst includes shock rings, star rays, and sparks")

        RoofCollectibleVisualBuilder.playAbilityTakeoff(at: CGPoint(x: 100, y: 100), spring: true, in: layer)
        RoofCollectibleVisualBuilder.playAbilityTakeoff(at: CGPoint(x: 120, y: 100), spring: false, in: layer)
        XCTAssertEqual(layer.children.filter { $0.name == "reward.abilityTakeoff" }.count, 2)

        let dollarNode = SKNode()
        RoofCollectibleVisualBuilder.showMagnetTrail(on: dollarNode, dx: 40, dy: 0)
        let trail = try XCTUnwrap(dollarNode.childNode(withName: "reward.magnetTrail"))
        XCTAssertGreaterThanOrEqual(trail.children.count, 3)

        // Reduced motion simplifies burst and suppresses magnet trail.
        MotionEffectsPolicy.reduceMotionOverride = true
        let reducedLayer = SKNode()
        RoofCollectibleVisualBuilder.playAbilityBurst(at: CGPoint(x: 100, y: 120), in: reducedLayer)
        let reducedBurst = try XCTUnwrap(reducedLayer.childNode(withName: "reward.abilityBurst"))
        XCTAssertLessThan(reducedBurst.children.count, burst.children.count)

        let reducedDollar = SKNode()
        RoofCollectibleVisualBuilder.showMagnetTrail(on: reducedDollar, dx: 40, dy: 0)
        XCTAssertNil(reducedDollar.childNode(withName: "reward.magnetTrail"))
    }

    // MARK: - Part C: PlayerNode Attack, Squash/Stretch, Shield & Ability Aura

    func testDashShowsForwardSlashArcAndResetsCleanly() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
        controller.addEnergy(1.0)

        let parent = SKNode()
        let player = PlayerNode()
        player.trailSkin = .ember
        parent.addChild(player)

        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        let slash = try XCTUnwrap(player.childNode(withName: "player.dashSlash"))
        XCTAssertTrue(slash.isHidden, "Dash slash should be hidden while running")

        controller.advance(dt: dt, input: PlayerInput(dashJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        XCTAssertTrue(controller.isDashing)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)

        XCTAssertFalse(slash.isHidden, "Dash slash crescent should appear while dashing")
        XCTAssertGreaterThan(player.sprite.xScale, 1.15)
        XCTAssertLessThan(player.sprite.yScale, 0.95)
        XCTAssertLessThan(player.sprite.zRotation, -0.10)

        player.resetVisuals()
        XCTAssertTrue(slash.isHidden, "resetVisuals must hide dash slash")
    }

    func testSpawnSmashBurstEmitsImpactNodesAndRespectsReduceMotion() {
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        MotionEffectsPolicy.reduceMotionOverride = false
        player.spawnSmashBurst(at: CGPoint(x: 50, y: 120), in: parent, color: .cyan)
        let normalCount = MotionEffectsPolicy.liveTransientCount(in: parent)
        XCTAssertGreaterThanOrEqual(normalCount, 5, "Smash burst spawns core burst + flying splinters")

        parent.removeAllChildren()
        parent.addChild(player)
        MotionEffectsPolicy.reduceMotionOverride = true
        player.spawnSmashBurst(at: CGPoint(x: 50, y: 120), in: parent, color: .cyan)
        let reducedCount = MotionEffectsPolicy.liveTransientCount(in: parent)
        XCTAssertEqual(reducedCount, 1, "Reduced motion emits only the calm static impact core")
        XCTAssertLessThan(reducedCount, normalCount)
    }

    func testJumpStretchAndLandingSquashKeepFeetAnchoredWithoutPositionDrift() {
        MotionEffectsPolicy.reduceMotionOverride = false
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        // Settle on floor.
        for _ in 0..<4 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        }

        // Jump takeoff -> vertical stretch with anchored feet.
        controller.advance(dt: dt, input: PlayerInput(jumpHeld: true, jumpJustPressed: true), solidRects: [floor], isNearTakeoffEdge: false)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        XCTAssertFalse(controller.isOnFloor)
        XCTAssertGreaterThan(player.sprite.yScale, 1.05, "Takeoff should stretch vertically")
        XCTAssertLessThan(player.sprite.xScale, 0.95, "Takeoff should narrow horizontally")
        XCTAssertEqual(player.position.y, controller.position.y, accuracy: 0.001, "Squash/stretch must never alter node root position")
        let takeoffFeetY = player.sprite.position.y - 15.0 * player.sprite.yScale
        XCTAssertEqual(takeoffFeetY, -9.0, accuracy: 0.05, "Sprite feet must stay anchored during stretch")

        // Let the runner fall back onto the roof.
        var landed = false
        for _ in 0..<120 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            let wasGrounded = controller.isOnFloor
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
            if wasGrounded {
                landed = true
                break
            }
        }
        XCTAssertTrue(landed)
        XCTAssertGreaterThan(player.sprite.xScale, 1.05, "Landing should squash horizontally")
        XCTAssertLessThan(player.sprite.yScale, 0.95, "Landing should compress vertically")
        XCTAssertEqual(player.position.y, controller.position.y, accuracy: 0.001)
        let landedFeetY = player.sprite.position.y - 15.0 * player.sprite.yScale
        XCTAssertEqual(landedFeetY, -9.0, accuracy: 0.05, "Sprite feet must stay anchored during squash")

        // Recover smoothly back to (1, 1) after ~0.14s.
        for _ in 0..<12 {
            controller.advance(dt: dt, input: PlayerInput(), solidRects: [floor], isNearTakeoffEdge: false)
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        }
        XCTAssertEqual(player.sprite.xScale, 1.0, accuracy: 0.02)
        XCTAssertEqual(player.sprite.yScale, 1.0, accuracy: 0.02)
    }

    func testUpgradedShieldBarrierAndAbilityAuraSignifiers() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        let player = PlayerNode()

        let shield = try XCTUnwrap(player.childNode(withName: "player.shieldRing"))
        XCTAssertNotNil(shield.childNode(withName: "player.shieldTicks"))
        let aura = try XCTUnwrap(player.childNode(withName: "player.abilityAura"))

        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        XCTAssertTrue(shield.isHidden)
        XCTAssertTrue(aura.isHidden)

        // Briefcase guard keeps outer rings hidden; the held pixel-art briefcase + buckler communicates the guard.
        controller.setAbility(.briefcaseGuard)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        XCTAssertTrue(shield.isHidden)
        XCTAssertTrue(aura.isHidden)

        // Switching to a non-guard ability hides the shield barrier; PlayerAbilityRig communicates the ability.
        controller.setAbility(.magnet)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        XCTAssertTrue(shield.isHidden)
        XCTAssertTrue(aura.isHidden)

        // Clearing ability keeps both hidden.
        controller.setAbility(nil)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        XCTAssertTrue(shield.isHidden)
        XCTAssertTrue(aura.isHidden)
    }

    // MARK: - Part C: BossParry Upgraded VFX

    func testBossParryTelegraphDeflectArcAndImpactBurst() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let parent = SKNode()
        let bossNode = SKNode()
        bossNode.position = CGPoint(x: 300, y: 120)
        let projectileNode = SKNode()
        projectileNode.position = CGPoint(x: 180, y: 120)
        parent.addChild(bossNode)
        parent.addChild(projectileNode)

        // Sharper telegraph: counter-rotating inner diamond + timing glint.
        BossParryVisuals.showParryTelegraph(on: bossNode, city: .tokyo)
        let cue = try XCTUnwrap(bossNode.childNode(withName: BossParryVisuals.NodeName.telegraphCue))
        let innerDiamond = try XCTUnwrap(cue.childNode(withName: "boss.parry.innerDiamond"))
        let timingGlint = try XCTUnwrap(cue.childNode(withName: "boss.parry.timingGlint"))
        XCTAssertTrue(innerDiamond.hasActions())
        XCTAssertTrue(timingGlint.hasActions())

        // Deflect slash arc + impact shock ring on beginReturn.
        BossParryVisuals.beginReturn(
            bossNode: bossNode,
            projectileNode: projectileNode,
            from: projectileNode.position,
            style: GameCity.tokyo.bossStyle
        )
        let deflectNode = try XCTUnwrap(parent.children.first { $0.name == MotionEffectsPolicy.transientNodeName })
        XCTAssertNotNil(deflectNode.childNode(withName: "boss.parry.slashArc"))
        XCTAssertNotNil(deflectNode.childNode(withName: "boss.parry.shockRing"))

        // Comic action star burst on finishReturn.
        let foreground = SKNode()
        BossParryVisuals.finishReturn(
            bossNode: bossNode,
            projectileNode: projectileNode,
            foreground: foreground,
            style: GameCity.tokyo.bossStyle
        )
        let impactNode = try XCTUnwrap(foreground.children.first { $0.name == MotionEffectsPolicy.transientNodeName })
        XCTAssertNotNil(impactNode.childNode(withName: "boss.parry.impactBurst"))
    }
}
