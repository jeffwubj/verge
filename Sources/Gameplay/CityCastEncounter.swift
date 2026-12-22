import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// One iconic character standing on an ordinary roof. The warning is the character itself:
/// the figure and its cue are visible for the full telegraph, then the attack lands once.
struct CityCastEncounter {
    enum Phase: Equatable {
        case waiting
        case telegraphing
        case striking
        case resolved
    }

    let character: CityCastCharacter
    let figure: SKSpriteNode
    let threat: SKNode
    let hazardRect: CGRect
    let telegraphSeconds: TimeInterval
    var phase: Phase = .waiting
    var timer: TimeInterval = 0
    /// The runner has already cleared the strike. A later overlap is not a second judgment.
    var cleared = false

    /// Standing hazards sit above a slide. Low hazards stay on the roof. Marks cover a patch.
    static func hazardRect(dodge: CityDodge, roofY: CGFloat, characterX: CGFloat) -> CGRect {
        switch dodge {
        case .slide:
            // Bottom clears a slide (10) and catches a standing runner (18).
            return CGRect(x: characterX - 78, y: roofY + 12, width: 70, height: 16)
        case .jump:
            return CGRect(x: characterX - 70, y: roofY, width: 62, height: 14)
        case .leaveMark:
            return CGRect(x: characterX - 96, y: roofY, width: 72, height: 8)
        }
    }

    func hits(runner: CGRect, sliding: Bool, grounded: Bool) -> Bool {
        guard phase == .striking, !cleared else { return false }
        switch character.dodge {
        case .slide:
            let height = sliding ? GameConfig.slideHeight : runner.height
            let body = CGRect(x: runner.minX, y: runner.minY, width: runner.width, height: height)
            return body.intersects(hazardRect)
        case .jump:
            return grounded && runner.intersects(hazardRect)
        case .leaveMark:
            return grounded && runner.intersects(hazardRect)
        }
    }
}

/// Places the figure, the warning cue, and the attack shape. Collision uses `hazardRect`, not the sprite.
enum CityCastVisuals {
    static let figureName = "cityCastFigure"
    static let threatName = "cityCastThreat"
    static let markName = "cityCastMark"

    @MainActor
    static func build(
        character: CityCastCharacter,
        roofY: CGFloat,
        characterX: CGFloat,
        seed: UInt64
    ) -> (figure: SKSpriteNode, threat: SKNode, hazard: CGRect) {
        let art = character.artCharacter
        let texture = SKTexture(image: CityCharacterArt.image(character: art, pose: .telegraph, seed: seed))
        texture.filteringMode = .nearest
        let figure = SKSpriteNode(texture: texture, size: CGSize(width: 96, height: 128))
        figure.anchorPoint = CGPoint(x: 0.5, y: 0)
        figure.position = CGPoint(x: characterX, y: roofY)
        figure.zPosition = 7
        figure.name = figureName

        let hazard = CityCastEncounter.hazardRect(dodge: character.dodge, roofY: roofY, characterX: characterX)
        let threat = SKNode()
        threat.name = threatName
        threat.zPosition = 6
        threat.isHidden = true

        switch character.dodge {
        case .slide:
            let bar = SKSpriteNode(color: UIColor(white: 0.95, alpha: 0.92), size: hazard.size)
            bar.position = CGPoint(x: hazard.midX, y: hazard.midY)
            threat.addChild(bar)
        case .jump:
            let bar = SKSpriteNode(color: UIColor(red: 0.95, green: 0.55, blue: 0.2, alpha: 0.9), size: hazard.size)
            bar.position = CGPoint(x: hazard.midX, y: hazard.midY)
            threat.addChild(bar)
        case .leaveMark:
            let patch = SKSpriteNode(color: UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 0.55), size: CGSize(width: hazard.width, height: 6))
            patch.position = CGPoint(x: hazard.midX, y: roofY + 3)
            patch.name = markName
            // The mark is the warning. It is visible before the strike, and stays as the hazard.
            patch.isHidden = false
            threat.addChild(patch)
            threat.isHidden = false
        }
        return (figure, threat, hazard)
    }

    @MainActor
    static func showAttack(on encounter: inout CityCastEncounter, seed: UInt64) {
        let texture = SKTexture(image: CityCharacterArt.image(character: encounter.character.artCharacter, pose: .attack, seed: seed))
        texture.filteringMode = .nearest
        encounter.figure.texture = texture
        encounter.threat.isHidden = false
    }
}

extension CityCastCharacter {
    /// Art catalog id for this roster entry. The two lists name the same eighteen figures.
    var artCharacter: CityCharacter {
        switch id {
        case "newYork.liberty": return .ladyLiberty
        case "newYork.harborApe": return .giantApe
        case "losAngeles.walkOfFameStar": return .starSilhouette
        case "losAngeles.palmGiant": return .palmGiant
        case "sanFrancisco.pierSeaLion": return .seaLion
        case "sanFrancisco.bridgeGiant": return .bridgeGiant
        case "tokyo.panelHero": return .tallHero
        case "tokyo.panelRival": return .broadRival
        case "london.royalGuard": return .royalGuard
        case "london.clockTowerGiant": return .clockTowerGiant
        case "barcelona.mosaicDragon": return .mosaicDragon
        case "barcelona.basilicaGiant": return .basilicaGiant
        case "beijing.giantPanda": return .giantPanda
        case "beijing.templeOfHeavenGiant": return .templeOfHeavenGiant
        case "shanghai.bundQipao": return .qipaoSilhouette
        case "shanghai.pearlTowerGiant": return .pearlTowerGiant
        case "bangkok.elephant": return .elephant
        default: return .templeGiant
        }
    }
}
