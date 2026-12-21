import CoreGraphics
import Foundation
import UIKit

/// Deterministic pixel-art fallback for the computer-throwing boss.
///
/// `AssetManifest` consults this generator only when neither the city pack nor the base
/// `images/` folder ships a `boss` / `boss-projectile` PNG, so a bundled art pack always wins.
/// Every pixel is derived from the city's `BossCityStyle`; nothing here is random.
public enum BossArtGenerator {
    /// Boss silhouette canvas (points). Matches `BossVisualMetrics.silhouetteSize`.
    public static let bossCanvas = CGSize(width: 70, height: 110)
    /// Projectile canvas (points). Matches `BossVisualMetrics.projectileSize`.
    public static let projectileCanvas = CGSize(width: 24, height: 20)

    /// Returns a generated image for `boss` / `boss-projectile` (with or without `.png`), else nil.
    public static func image(named name: String, city: GameCity) -> UIImage? {
        let key = name.lowercased().hasSuffix(".png") ? String(name.dropLast(4)) : name
        switch key {
        case "boss":
            return bossImage(style: city.bossStyle)
        case "boss-projectile":
            return projectileImage(style: city.bossStyle)
        default:
            return nil
        }
    }

    // MARK: - Boss Silhouette

    /// Draws the shared boss body with the city's wardrobe. Canvas is Y-down (UIKit).
    public static func bossImage(style: BossCityStyle) -> UIImage {
        let size = bossCanvas
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setShouldAntialias(false)
            cg.interpolationQuality = .none
            var pen = PixelPen(context: cg)
            let outfit = style.outfit

            let suit = uiColor(outfit.suit)
            let shadow = uiColor(outfit.suitShadow)
            let shirt = uiColor(outfit.shirt)
            let accent = uiColor(outfit.accent)
            let skin = uiColor(outfit.skin)
            let hair = uiColor(outfit.hair)
            let ink = UIColor(white: 0.08, alpha: 1)

            // Legs and shoes.
            pen.rect(24, 78, 9, 26, shadow)
            pen.rect(37, 78, 9, 26, shadow)
            pen.rect(22, 102, 12, 6, ink)
            pen.rect(36, 102, 12, 6, ink)

            // Torso: outerwear silhouette differs slightly per city.
            switch outfit.outerwear {
            case .overcoat, .trenchCoat, .changshan:
                pen.rect(14, 40, 42, 44, suit)
                pen.rect(14, 40, 6, 44, shadow)
                pen.rect(50, 40, 6, 44, shadow)
            case .shortSleeveShirt:
                pen.rect(16, 40, 38, 34, suit)
                pen.rect(16, 40, 5, 34, shadow)
                pen.rect(49, 40, 5, 34, shadow)
                pen.rect(14, 40, 8, 16, suit)
                pen.rect(48, 40, 8, 16, suit)
                pen.rect(14, 56, 8, 8, skin)
                pen.rect(48, 56, 8, 8, skin)
            case .pufferVest:
                pen.rect(16, 40, 38, 38, shirt)
                pen.rect(18, 40, 34, 38, suit)
                for y in stride(from: 46, to: 76, by: 8) {
                    pen.rect(18, CGFloat(y), 34, 1, shadow)
                }
            case .windbreaker:
                pen.rect(15, 40, 40, 38, suit)
                pen.rect(15, 52, 40, 3, accent)
                pen.rect(15, 40, 5, 38, shadow)
            case .suitJacket, .blazer:
                pen.rect(16, 40, 38, 38, suit)
                pen.rect(16, 40, 5, 38, shadow)
                pen.rect(49, 40, 5, 38, shadow)
                pen.rect(30, 40, 10, 14, shirt)
            }

            // Shirt placket, neckwear, and buttons.
            if outfit.outerwear != .shortSleeveShirt && outfit.outerwear != .pufferVest {
                pen.rect(32, 40, 6, 22, shirt)
            }
            switch outfit.neckwear {
            case .necktie:
                pen.rect(33, 40, 4, 4, accent)
                pen.rect(34, 44, 3, 16, accent)
            case .bowTie:
                pen.rect(28, 40, 5, 4, accent)
                pen.rect(37, 40, 5, 4, accent)
                pen.rect(33, 41, 4, 3, shadow)
            case .lanyard:
                pen.rect(30, 40, 1, 12, accent)
                pen.rect(39, 40, 1, 12, accent)
                pen.rect(31, 52, 8, 6, shirt)
                pen.rect(32, 54, 6, 2, accent)
            case .scarf:
                pen.rect(27, 38, 16, 5, accent)
                pen.rect(38, 43, 5, 14, accent)
            case .openCollar:
                pen.rect(30, 40, 4, 6, shirt)
                pen.rect(36, 40, 4, 6, shirt)
            case .boloTie:
                pen.rect(33, 40, 4, 4, accent)
                pen.rect(34, 44, 2, 14, accent)
            case .mandarinCollar:
                pen.rect(28, 38, 14, 4, accent)
                pen.rect(34, 44, 2, 2, accent)
                pen.rect(34, 50, 2, 2, accent)
                pen.rect(34, 56, 2, 2, accent)
            case .ascot:
                pen.rect(30, 40, 10, 6, accent)
                pen.rect(33, 46, 4, 6, accent)
            case .flowerLei:
                for i in 0..<5 {
                    pen.rect(CGFloat(26 + i * 4), CGFloat(40 + (i % 2) * 2), 3, 3, i % 2 == 0 ? accent : shirt)
                }
            }
            if outfit.outerwear == .suitJacket || outfit.outerwear == .blazer || outfit.outerwear == .overcoat {
                pen.rect(34, 62, 2, 2, accent)
                pen.rect(34, 68, 2, 2, accent)
            }

            // Resting arm on the left, throwing arm raised on the right holding the device.
            pen.rect(8, 42, 8, 30, suit)
            pen.rect(8, 70, 8, 6, skin)
            pen.rect(54, 30, 8, 16, suit)
            pen.rect(56, 22, 8, 10, skin)
            pen.rect(52, 14, 16, 10, uiColor(style.projectile.shell))
            pen.rect(54, 16, 12, 6, uiColor(style.projectile.screen))

            // Head, ears, eyes, and angry brows.
            pen.rect(24, 14, 22, 24, skin)
            pen.rect(22, 22, 2, 6, skin)
            pen.rect(46, 22, 2, 6, skin)
            pen.rect(28, 24, 4, 3, ink)
            pen.rect(38, 24, 4, 3, ink)
            pen.rect(27, 20, 6, 2, hair)
            pen.rect(37, 20, 6, 2, hair)
            pen.rect(31, 32, 8, 2, ink)
            pen.rect(30, 31, 2, 1, ink)
            pen.rect(38, 31, 2, 1, ink)
            // Neck.
            pen.rect(31, 38, 8, 3, skin)

            drawHeadwear(outfit.headwear, hair: hair, accent: accent, shadow: shadow, pen: &pen)
        }
    }

    private static func drawHeadwear(_ headwear: BossHeadwear, hair: UIColor, accent: UIColor, shadow: UIColor, pen: inout PixelPen) {
        switch headwear {
        case .slickBack:
            pen.rect(23, 10, 24, 8, hair)
            pen.rect(23, 16, 3, 6, hair)
            pen.rect(44, 16, 3, 6, hair)
            pen.rect(26, 11, 10, 1, UIColor(white: 1, alpha: 0.25))
        case .flatCap:
            pen.rect(22, 10, 26, 6, shadow)
            pen.rect(22, 15, 30, 2, shadow)
            pen.rect(24, 11, 8, 1, UIColor(white: 1, alpha: 0.2))
        case .ushanka:
            pen.rect(21, 6, 28, 12, shadow)
            pen.rect(19, 14, 5, 12, shadow)
            pen.rect(46, 14, 5, 12, shadow)
            pen.rect(23, 8, 24, 3, UIColor(white: 1, alpha: 0.18))
        case .bowler:
            pen.rect(24, 6, 22, 10, shadow)
            pen.rect(19, 15, 32, 2, shadow)
            pen.rect(24, 12, 22, 2, accent)
        case .baseballCap:
            pen.rect(23, 8, 24, 8, accent)
            pen.rect(44, 14, 10, 2, accent)
            pen.rect(31, 10, 6, 3, UIColor(white: 1, alpha: 0.6))
        case .sunHat:
            pen.rect(24, 6, 22, 9, accent)
            pen.rect(16, 14, 38, 3, accent)
            pen.rect(24, 12, 22, 2, shadow)
        case .fedora:
            pen.rect(24, 5, 22, 11, shadow)
            pen.rect(17, 15, 36, 2, shadow)
            pen.rect(24, 12, 22, 2, accent)
            pen.rect(30, 5, 10, 2, UIColor(white: 0, alpha: 0.25))
        case .hardHat:
            pen.rect(22, 8, 26, 8, accent)
            pen.rect(19, 15, 32, 2, accent)
            pen.rect(33, 5, 4, 4, accent)
        case .headband:
            pen.rect(23, 10, 24, 8, hair)
            pen.rect(22, 17, 26, 3, accent)
            pen.rect(46, 18, 4, 6, accent)
        }
    }

    // MARK: - Projectile

    /// Draws the city-specific device the boss throws. Canvas is Y-down (UIKit).
    public static func projectileImage(style: BossCityStyle) -> UIImage {
        let size = projectileCanvas
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setShouldAntialias(false)
            cg.interpolationQuality = .none
            let pen = PixelPen(context: cg)
            let projectile = style.projectile
            let shell = uiColor(projectile.shell)
            let shadow = uiColor(projectile.shellShadow)
            let screen = uiColor(projectile.screen)
            let glyph = uiColor(projectile.glyph)

            switch projectile.kind {
            case .laptop:
                pen.rect(3, 2, 18, 11, shell)
                pen.rect(5, 4, 14, 7, screen)
                pen.rect(6, 5, 4, 1, glyph)
                pen.rect(1, 13, 22, 4, shadow)
                pen.rect(9, 14, 6, 1, glyph)
            case .tablet:
                pen.rect(4, 1, 16, 18, shell)
                pen.rect(6, 3, 12, 13, screen)
                pen.rect(11, 17, 2, 1, glyph)
                pen.rect(8, 6, 8, 1, glyph)
            case .monitor:
                pen.rect(2, 1, 20, 13, shell)
                pen.rect(4, 3, 16, 9, screen)
                pen.rect(6, 5, 5, 1, glyph)
                pen.rect(10, 14, 4, 3, shadow)
                pen.rect(6, 17, 12, 2, shadow)
            case .keyboard:
                pen.rect(1, 5, 22, 10, shell)
                for row in 0..<2 {
                    for col in 0..<6 {
                        pen.rect(CGFloat(3 + col * 3), CGFloat(7 + row * 3), 2, 2, screen)
                    }
                }
                pen.rect(6, 13, 12, 1, glyph)
            case .towerPC:
                pen.rect(6, 1, 12, 18, shell)
                pen.rect(8, 3, 8, 4, screen)
                pen.rect(8, 9, 8, 1, glyph)
                pen.rect(8, 12, 8, 1, glyph)
                pen.rect(14, 16, 2, 1, shadow)
            case .calculator:
                pen.rect(5, 1, 14, 18, shell)
                pen.rect(7, 3, 10, 4, screen)
                for row in 0..<3 {
                    for col in 0..<3 {
                        pen.rect(CGFloat(7 + col * 3), CGFloat(9 + row * 3), 2, 2, glyph)
                    }
                }
            case .smartphone:
                pen.rect(7, 1, 10, 18, shell)
                pen.rect(8, 3, 8, 13, screen)
                pen.rect(11, 17, 2, 1, glyph)
                pen.rect(10, 6, 4, 1, glyph)
            case .cashRegister:
                pen.rect(2, 8, 20, 11, shell)
                pen.rect(6, 2, 12, 6, screen)
                pen.rect(8, 4, 8, 2, glyph)
                for col in 0..<4 {
                    pen.rect(CGFloat(4 + col * 4), 11, 3, 2, glyph)
                }
                pen.rect(4, 15, 16, 2, shadow)
            case .abacus:
                pen.rect(2, 2, 20, 16, shell)
                pen.rect(3, 3, 18, 14, shadow)
                for row in 0..<4 {
                    let y = CGFloat(4 + row * 3)
                    pen.rect(3, y + 1, 18, 1, glyph)
                    pen.rect(CGFloat(5 + (row * 3) % 9), y, 2, 3, screen)
                    pen.rect(CGFloat(12 + (row * 2) % 6), y, 2, 3, screen)
                }
            }
        }
    }

    // MARK: - Helpers

    static func uiColor(_ color: BossColor, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: alpha)
    }

    /// Minimal integer-pixel fill helper (UIKit Y-down coordinates).
    private struct PixelPen {
        let context: CGContext

        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor) {
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        }
    }
}
