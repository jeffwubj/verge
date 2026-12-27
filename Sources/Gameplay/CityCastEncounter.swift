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
    static let cueName = "cityCastCue"
    static let previewName = "cityCastPreview"
    static let strikeName = "cityCastStrike"

    @MainActor
    static func build(
        character: CityCastCharacter,
        roofY: CGFloat,
        characterX: CGFloat,
        seed: UInt64
    ) -> (figure: SKSpriteNode, threat: SKNode, hazard: CGRect) {
        let art = character.artCharacter
        let cityPalette = CityArtPalette.palette(for: character.city)
        let accent = UIColor(
            red: CGFloat(cityPalette.accent.r) / 255.0,
            green: CGFloat(cityPalette.accent.g) / 255.0,
            blue: CGFloat(cityPalette.accent.b) / 255.0,
            alpha: 1.0
        )

        let texture = SKTexture(image: CityCharacterArt.image(character: art, pose: .telegraph, seed: seed))
        texture.filteringMode = .nearest
        let figure = SKSpriteNode(texture: texture, size: CGSize(width: 96, height: 128))
        figure.anchorPoint = CGPoint(x: 0.5, y: 0)
        figure.position = CGPoint(x: characterX, y: roofY)
        figure.zPosition = 7
        figure.name = figureName

        // Grounded contact shadow beneath every city character silhouette.
        let shadow = SKShapeNode(ellipseOf: CGSize(width: 56, height: 10))
        shadow.fillColor = UIColor(white: 0.04, alpha: 0.42)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: 2)
        shadow.zPosition = -0.2
        figure.addChild(shadow)

        // Unified telegraph badge showing the exact dodge action (zero text, all languages).
        let cue = buildDodgeCueBadge(dodge: character.dodge, accent: accent)
        cue.name = cueName
        cue.position = CGPoint(x: -36, y: 78)
        cue.zPosition = 0.5
        figure.addChild(cue)

        if !MotionEffectsPolicy.prefersReducedMotion {
            // Subtle wind-up breathe & cue bob while telegraphing.
            let bob = SKAction.repeatForever(.sequence([
                .moveBy(x: 0, y: 4, duration: 0.24),
                .moveBy(x: 0, y: -4, duration: 0.24)
            ]))
            cue.run(bob, withKey: "cue.bob")

            let windUp = SKAction.repeatForever(.sequence([
                .scaleX(to: 1.02, y: 0.98, duration: 0.30),
                .scaleX(to: 0.99, y: 1.02, duration: 0.30)
            ]))
            figure.run(windUp, withKey: "figure.windup")
        }

        let hazard = CityCastEncounter.hazardRect(dodge: character.dodge, roofY: roofY, characterX: characterX)
        let threat = SKNode()
        threat.name = threatName
        threat.zPosition = 6
        threat.isHidden = false

        // Unified dashed danger-zone preview visible during telegraph so players read the attack band early.
        let preview = SKShapeNode(rect: hazard, cornerRadius: 3)
        preview.name = previewName
        preview.fillColor = accent.withAlphaComponent(character.dodge == .leaveMark ? 0.14 : 0.18)
        preview.strokeColor = accent.withAlphaComponent(0.92)
        preview.lineWidth = 1.6
        if !MotionEffectsPolicy.prefersReducedMotion {
            preview.run(.repeatForever(.sequence([
                .fadeAlpha(to: 0.45, duration: 0.26),
                .fadeAlpha(to: 0.95, duration: 0.26)
            ])), withKey: "preview.pulse")
        }
        threat.addChild(preview)

        // The hazard picture covers exactly the collision rect.
        let image = CityCastHazardArt.image(dodge: character.dodge, size: hazard.size, city: character.city)
        let hazardTexture = SKTexture(image: image)
        hazardTexture.filteringMode = .nearest
        let picture = SKSpriteNode(texture: hazardTexture, size: hazard.size)
        picture.name = markName
        picture.position = CGPoint(x: hazard.midX, y: hazard.midY)
        picture.zPosition = 0.2
        if character.dodge == .leaveMark {
            picture.isHidden = false
            if !MotionEffectsPolicy.prefersReducedMotion {
                picture.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.72, duration: 0.36),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.36)
                ])))
            }
        } else {
            picture.isHidden = true
        }
        threat.addChild(picture)

        return (figure, threat, hazard)
    }

    @MainActor
    static func showAttack(on encounter: inout CityCastEncounter, seed: UInt64) {
        let cityPalette = CityArtPalette.palette(for: encounter.character.city)
        let accent = UIColor(
            red: CGFloat(cityPalette.accent.r) / 255.0,
            green: CGFloat(cityPalette.accent.g) / 255.0,
            blue: CGFloat(cityPalette.accent.b) / 255.0,
            alpha: 1.0
        )

        let texture = SKTexture(image: CityCharacterArt.image(character: encounter.character.artCharacter, pose: .attack, seed: seed))
        texture.filteringMode = .nearest
        encounter.figure.texture = texture
        encounter.figure.removeAction(forKey: "figure.windup")
        encounter.figure.childNode(withName: cueName)?.isHidden = true

        encounter.threat.isHidden = false
        encounter.threat.childNode(withName: previewName)?.isHidden = true
        encounter.threat.childNode(withName: markName)?.isHidden = false

        guard !MotionEffectsPolicy.prefersReducedMotion else { return }

        // Dynamic per-character attack choreography: heavy slams, weapon slashes, lunging pounces, or roof stamps.
        let art = encounter.character.artCharacter
        let lunge: SKAction
        switch art {
        case .giantApe, .giantPanda, .elephant, .seaLion:
            // Heavy beast slam: big upward wind-up pop, violent squash onto the roof, settle.
            lunge = .sequence([
                .group([.moveBy(x: 4, y: 8, duration: 0.06), .scaleX(to: 0.94, y: 1.08, duration: 0.06)]),
                .group([.moveBy(x: -16, y: -8, duration: 0.08), .scaleX(to: 1.14, y: 0.88, duration: 0.08), .rotate(toAngle: 0.06, duration: 0.08)]),
                .group([.moveBy(x: 12, y: 0, duration: 0.20), .scaleX(to: 1.0, y: 1.0, duration: 0.20), .rotate(toAngle: 0, duration: 0.20)])
            ])
        case .coyote, .ravenKeeper, .mosaicDragon:
            // Fierce forward pounce arc.
            lunge = .sequence([
                .group([.moveBy(x: -18, y: 6, duration: 0.09), .scaleX(to: 1.10, y: 0.94, duration: 0.09), .rotate(toAngle: 0.11, duration: 0.09)]),
                .group([.moveBy(x: 18, y: -6, duration: 0.18), .scaleX(to: 1.0, y: 1.0, duration: 0.18), .rotate(toAngle: 0, duration: 0.18)])
            ])
        case .filmStar, .broadRival, .casteller, .dockWorker:
            // Sharp downward stamp / flash snap onto the marked roof zone.
            lunge = .sequence([
                .group([.moveBy(x: 0, y: 6, duration: 0.05), .scaleX(to: 0.96, y: 1.06, duration: 0.05)]),
                .group([.moveBy(x: -6, y: -6, duration: 0.07), .scaleX(to: 1.08, y: 0.92, duration: 0.07)]),
                .group([.moveBy(x: 6, y: 0, duration: 0.16), .scaleX(to: 1.0, y: 1.0, duration: 0.16)])
            ])
        default:
            // Held-weapon slash lunge (Lady Liberty, Gripman, Tall Hero, Royal Guard, Hutong Local, Qipao, Tuk-Tuk).
            lunge = .sequence([
                .group([.moveBy(x: 5, y: 0, duration: 0.05), .rotate(toAngle: -0.06, duration: 0.05)]),
                .group([.moveBy(x: -18, y: 0, duration: 0.08), .scaleX(to: 1.08, y: 0.95, duration: 0.08), .rotate(toAngle: 0.09, duration: 0.08)]),
                .group([.moveBy(x: 13, y: 0, duration: 0.18), .scaleX(to: 1.0, y: 1.0, duration: 0.18), .rotate(toAngle: 0, duration: 0.18)])
            ])
        }
        encounter.figure.run(lunge, withKey: "figure.attackLunge")

        // Kinetic slash / dust wave sweeping across the exact hazard rect.
        let strike = buildStrikeEffect(dodge: encounter.character.dodge, hazard: encounter.hazardRect, accent: accent)
        strike.name = strikeName
        encounter.threat.childNode(withName: strikeName)?.removeFromParent()
        encounter.threat.addChild(strike)
    }

    @MainActor
    private static func buildDodgeCueBadge(dodge: CityDodge, accent: UIColor) -> SKNode {
        let root = SKNode()
        let bg = SKShapeNode(circleOfRadius: 12)
        bg.fillColor = UIColor(white: 0.07, alpha: 0.88)
        bg.strokeColor = accent
        bg.lineWidth = 2.0
        root.addChild(bg)

        let icon = CGMutablePath()
        switch dodge {
        case .slide:
            // Crisp downward chevron + floor bar (slide under).
            icon.move(to: CGPoint(x: -4.5, y: 3.5))
            icon.addLine(to: CGPoint(x: 0, y: -1.5))
            icon.addLine(to: CGPoint(x: 4.5, y: 3.5))
            icon.move(to: CGPoint(x: -5.5, y: -4.5))
            icon.addLine(to: CGPoint(x: 5.5, y: -4.5))
        case .jump:
            // Crisp upward chevron (jump over).
            icon.move(to: CGPoint(x: -5.0, y: -2.5))
            icon.addLine(to: CGPoint(x: 0, y: 4.0))
            icon.addLine(to: CGPoint(x: 5.0, y: -2.5))
        case .leaveMark:
            // Crisp exclamation mark (leave the marked spot).
            icon.move(to: CGPoint(x: 0, y: 5.0))
            icon.addLine(to: CGPoint(x: 0, y: -1.2))
            icon.move(to: CGPoint(x: 0, y: -4.6))
            icon.addLine(to: CGPoint(x: 0, y: -4.8))
        }
        let arrow = SKShapeNode(path: icon)
        arrow.strokeColor = .white
        arrow.lineWidth = 2.2
        arrow.lineCap = .round
        arrow.lineJoin = .round
        arrow.zPosition = 0.2
        root.addChild(arrow)
        return root
    }

    @MainActor
    private static func buildStrikeEffect(dodge: CityDodge, hazard: CGRect, accent: UIColor) -> SKNode {
        let root = SKNode()
        root.zPosition = 0.4

        switch dodge {
        case .slide:
            for i in 0..<2 {
                let y = hazard.minY + (i == 0 ? 4.0 : hazard.height - 4.0)
                let streak = SKShapeNode(rect: CGRect(x: -18, y: -1.5, width: 36, height: 3), cornerRadius: 1.5)
                streak.fillColor = i == 0 ? .white : accent
                streak.strokeColor = .clear
                streak.position = CGPoint(x: hazard.maxX - 8, y: y)
                root.addChild(streak)
                let sweep = SKAction.moveTo(x: hazard.minX + 6, duration: 0.16)
                sweep.timingMode = .easeOut
                streak.run(.sequence([.group([sweep, .fadeOut(withDuration: 0.20)]), .removeFromParent()]))
            }
        case .jump:
            for i in 0..<3 {
                let puff = SKShapeNode(circleOfRadius: 5.5)
                puff.fillColor = i.isMultiple(of: 2) ? .white.withAlphaComponent(0.9) : accent.withAlphaComponent(0.85)
                puff.strokeColor = .clear
                puff.position = CGPoint(x: hazard.maxX - 8 - CGFloat(i) * 10, y: hazard.minY + 4)
                root.addChild(puff)
                let move = SKAction.moveBy(x: -30 - CGFloat(i) * 8, y: CGFloat(6 + i * 3), duration: 0.24)
                move.timingMode = .easeOut
                puff.run(.sequence([.group([move, .scale(to: 1.5, duration: 0.24), .fadeOut(withDuration: 0.24)]), .removeFromParent()]))
            }
        case .leaveMark:
            let flash = SKShapeNode(rect: hazard.insetBy(dx: -2, dy: -2), cornerRadius: 3)
            flash.fillColor = UIColor(red: 1.0, green: 0.72, blue: 0.28, alpha: 0.65)
            flash.strokeColor = .white
            flash.lineWidth = 1.6
            root.addChild(flash)
            flash.run(.sequence([.group([.scaleY(to: 1.8, duration: 0.16), .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
        }
        return root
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
