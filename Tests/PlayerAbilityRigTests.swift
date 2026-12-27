import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

@MainActor
final class PlayerAbilityRigTests: XCTestCase {
    private let dt: TimeInterval = 1.0 / 60.0

    override func tearDown() {
        MotionEffectsPolicy.resetForTesting()
        super.tearDown()
    }

    private func expectedNodeName(for ability: RunAbility) -> String {
        switch ability {
        case .grow: return PlayerAbilityRig.NodeName.grow
        case .shrink: return PlayerAbilityRig.NodeName.shrink
        case .slowMotion: return PlayerAbilityRig.NodeName.slowMotion
        case .springShoes: return PlayerAbilityRig.NodeName.springShoes
        case .umbrellaGlide: return PlayerAbilityRig.NodeName.umbrellaGlide
        case .tripleJump: return PlayerAbilityRig.NodeName.tripleJump
        case .briefcaseGuard: return PlayerAbilityRig.NodeName.briefcaseGuard
        case .magnet: return PlayerAbilityRig.NodeName.magnet
        case .rush: return PlayerAbilityRig.NodeName.rush
        }
    }

    func testEveryRunAbilityShowsOnlyItsOwnBodyAnchoredRig() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        // Initially no rig is visible.
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        for ability in RunAbility.allCases {
            let node = try XCTUnwrap(player.abilityRig.childNode(withName: expectedNodeName(for: ability)))
            XCTAssertTrue(node.isHidden, "\(ability) rig should be hidden when inactive")
        }

        // Switching through every single ability activates strictly that one rig inside PlayerNode.
        for ability in RunAbility.allCases {
            controller.setAbility(ability)
            player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
            XCTAssertEqual(player.abilityRig.activeAbility, ability)

            for other in RunAbility.allCases {
                let node = try XCTUnwrap(player.abilityRig.childNode(withName: expectedNodeName(for: other)))
                XCTAssertEqual(node.isHidden, other != ability, "\(other) visibility mismatch when \(ability) active")
            }
        }

        // Reset hides everything cleanly.
        player.resetVisuals()
        XCTAssertNil(player.abilityRig.activeAbility)
        for ability in RunAbility.allCases {
            let node = try XCTUnwrap(player.abilityRig.childNode(withName: expectedNodeName(for: ability)))
            XCTAssertTrue(node.isHidden)
        }
    }

    func testUmbrellaAndBriefcaseAndSpringRespondToStatesAndTriggers() throws {
        MotionEffectsPolicy.reduceMotionOverride = false
        let floor = CGRect(x: -100, y: 0, width: 10_000, height: 100)
        let controller = PlayerController(startPosition: CGPoint(x: 0, y: floor.maxY + GameConfig.playerHeight * 0.5))
        let parent = SKNode()
        let player = PlayerNode()
        parent.addChild(player)

        // Briefcase block & eject cleanly spawn transient detached case.
        controller.setAbility(.briefcaseGuard)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        player.triggerBriefcaseBlock(big: true)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        player.ejectAbilityBriefcase(into: parent)
        XCTAssertNotNil(parent.childNode(withName: "//ability.briefcaseEjected"))

        // Spring bounce trigger works across run -> airborne.
        controller.setAbility(.springShoes)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        player.triggerSpringBounce()
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)

        // Umbrella gliding and sliding update cleanly.
        controller.setAbility(.umbrellaGlide)
        controller.advance(dt: dt, input: PlayerInput(slideHeld: true), solidRects: [floor], isNearTakeoffEdge: false)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        let umbrella = try XCTUnwrap(player.abilityRig.childNode(withName: PlayerAbilityRig.NodeName.umbrellaGlide))
        XCTAssertFalse(umbrella.isHidden)

        // Triple jump flap trigger + reduced motion check.
        MotionEffectsPolicy.reduceMotionOverride = true
        controller.setAbility(.tripleJump)
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        player.abilityRig.triggerTripleJumpFlap()
        player.sync(with: controller, theme: GameTheme.day.palette, dt: dt)
        let wings = try XCTUnwrap(player.abilityRig.childNode(withName: PlayerAbilityRig.NodeName.tripleJump))
        XCTAssertFalse(wings.isHidden)
    }
}
