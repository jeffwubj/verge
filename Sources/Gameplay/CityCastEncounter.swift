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

        // The hazard picture covers exactly the collision rect, but it is drawn as part of the
        // scene: a motion streak and dust for a sweep, a hard shadow band for something held out
        // at standing height, and a scorched, cracked patch for a mark on the roof.
        let image = CityCastHazardArt.image(dodge: character.dodge, size: hazard.size, city: character.city)
        let hazardTexture = SKTexture(image: image)
        hazardTexture.filteringMode = .nearest
        let picture = SKSpriteNode(texture: hazardTexture, size: hazard.size)
        picture.position = CGPoint(x: hazard.midX, y: hazard.midY)
        threat.addChild(picture)
        if character.dodge == .leaveMark {
            picture.name = markName
            // The mark is the warning. It is visible before the strike, and stays as the hazard.
            picture.isHidden = false
            threat.isHidden = false
            // Telegraph shimmer: the patch breathes faintly until the strike lands.
            if !MotionEffectsPolicy.prefersReducedMotion {
                picture.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.7, duration: 0.4),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.4)
                ])))
            }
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
        case "losAngeles.filmStar": return .filmStar
        case "losAngeles.coyote": return .coyote
        case "sanFrancisco.pierSeaLion": return .seaLion
        case "sanFrancisco.gripman": return .gripman
        case "tokyo.panelHero": return .tallHero
        case "tokyo.panelRival": return .broadRival
        case "london.royalGuard": return .royalGuard
        case "london.ravenKeeper": return .ravenKeeper
        case "barcelona.mosaicDragon": return .mosaicDragon
        case "barcelona.casteller": return .casteller
        case "beijing.giantPanda": return .giantPanda
        case "beijing.hutongLocal": return .hutongLocal
        case "shanghai.bundQipao": return .qipaoSilhouette
        case "shanghai.dockWorker": return .dockWorker
        case "bangkok.elephant": return .elephant
        default: return .tukTukDriver
        }
    }
}

/// Pixel pictures for the cast hazards, sized to the hazard rect at one pixel per point.
enum CityCastHazardArt {
    static func image(dodge: CityDodge, size: CGSize, city: GameCity) -> UIImage {
        let w = max(1, Int(size.width.rounded())), h = max(1, Int(size.height.rounded()))
        let canvas = PixelCanvas(width: w, height: h)
        let accent = CityArtPalette.palette(for: city).accent
        var rng = CityArtRNG(seed: UInt64(w &* 17 &+ h))
        switch dodge {
        case .slide:
            // Something held out at standing height: a dark band with a lit upper edge, streaked
            // sideways so it reads as a swing rather than a floating bar.
            for y in 0..<h {
                let alpha = y == 0 ? 230 : (y < h / 2 ? 170 : 120)
                canvas.hLine(0, y, w, RGBA.rgb(24, 20, 28, alpha))
            }
            canvas.hLine(0, 0, w, RGBA.rgb(255, 236, 190, 220))
            canvas.hLine(0, 1, w, RGBA.rgb(Int(accent.r), Int(accent.g), Int(accent.b), 200))
            for _ in 0..<(w / 4) {
                let x = rng.int(0..<max(1, w - 8))
                let y = rng.int(3..<max(4, h - 1))
                canvas.hLine(x, y, 4 + rng.int(0..<6), RGBA.rgb(255, 255, 255, 70))
            }
            // Tapered ends so the band belongs to the swing, not the screen.
            for i in 0..<4 {
                canvas.vLine(i, 0, h, RGBA.rgb(24, 20, 28, 40 + i * 30))
                canvas.vLine(w - 1 - i, 0, h, RGBA.rgb(24, 20, 28, 40 + i * 30))
            }
        case .jump:
            // A low sweep across the roof: dust kicked up along the ground with motion streaks.
            for y in 0..<h {
                let t = Double(y) / Double(max(1, h - 1))
                canvas.hLine(0, y, w, RGBA.rgb(60, 48, 40, Int(40 + 120 * t)))
            }
            canvas.hLine(0, h - 1, w, RGBA.rgb(30, 24, 20, 220))
            canvas.hLine(0, h - 2, w, RGBA.rgb(Int(accent.r), Int(accent.g), Int(accent.b), 190))
            for _ in 0..<(w / 3) {
                let x = rng.int(0..<max(1, w - 6))
                let y = rng.int(1..<max(2, h - 3))
                canvas.hLine(x, y, 3 + rng.int(0..<5), RGBA.rgb(214, 196, 160, 110))
            }
            for x in stride(from: 2, to: w - 2, by: 7) {
                canvas.set(x, h - 4 - rng.int(0..<3), RGBA.rgb(240, 226, 190, 200))
            }
        case .leaveMark:
            // A scorched patch: cracked roof with a hot rim, clearly a spot to leave.
            for y in 0..<h {
                canvas.hLine(0, y, w, RGBA.rgb(38, 26, 22, y == h - 1 ? 230 : 190))
            }
            canvas.hLine(0, 0, w, RGBA.rgb(255, 150, 60, 230))
            canvas.hLine(0, h - 1, w, RGBA.rgb(255, 120, 40, 200))
            var x = 3
            while x < w - 3 {
                canvas.line(x, 1, x + 2, h - 2, RGBA.rgb(255, 176, 80, 210))
                canvas.set(x + 1, h / 2, RGBA.rgb(255, 226, 140, 230))
                x += 5 + rng.int(0..<3)
            }
            for i in 0..<3 {
                canvas.vLine(i, 0, h, RGBA.rgb(38, 26, 22, 60 + i * 40))
                canvas.vLine(w - 1 - i, 0, h, RGBA.rgb(38, 26, 22, 60 + i * 40))
            }
        }
        return canvas.image() ?? UIImage()
    }
}
