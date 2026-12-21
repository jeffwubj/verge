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

    /// Draws the boss for `style.city`. Each city has its own body, clothes, and face.
    /// The raised hand stays near the top-right so the throw still leaves from the same spot.
    /// Canvas is Y-down (UIKit).
    public static func bossImage(style: BossCityStyle) -> UIImage {
        let size = bossCanvas
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setShouldAntialias(false)
            cg.interpolationQuality = .none
            let pen = PixelPen(context: cg)
            let outfit = style.outfit
            let suit = uiColor(outfit.suit)
            let shadow = uiColor(outfit.suitShadow)
            let shirt = uiColor(outfit.shirt)
            let accent = uiColor(outfit.accent)
            let skin = uiColor(outfit.skin)
            let hair = uiColor(outfit.hair)
            let ink = UIColor(white: 0.08, alpha: 1)

            switch style.city {
            case .newYork:
                drawNewYork(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .losAngeles:
                drawLosAngeles(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .sanFrancisco:
                drawSanFrancisco(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .tokyo:
                drawTokyo(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .london:
                drawLondon(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .barcelona:
                drawBarcelona(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .beijing:
                drawBeijing(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .shanghai:
                drawShanghai(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            case .bangkok:
                drawBangkok(pen: pen, suit: suit, shadow: shadow, shirt: shirt, accent: accent, skin: skin, hair: hair, ink: ink)
            }

            drawHeldDevice(style.projectile, pen: pen)
        }
    }

    // MARK: - City figures

    /// Tall, narrow landlord in a long overcoat and fedora.
    private static func drawNewYork(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(26, 84, 7, 20, shadow)
        pen.rect(37, 84, 7, 20, shadow)
        pen.rect(24, 102, 11, 6, ink)
        pen.rect(35, 102, 11, 6, ink)
        pen.rect(18, 38, 34, 50, suit)
        pen.rect(18, 38, 5, 50, shadow)
        pen.rect(47, 38, 5, 50, shadow)
        pen.rect(32, 40, 6, 18, shirt)
        pen.rect(33, 40, 4, 4, accent)
        pen.rect(34, 44, 3, 18, accent)
        pen.rect(34, 66, 2, 2, accent)
        pen.rect(10, 42, 8, 28, suit)
        pen.rect(10, 68, 8, 6, skin)
        pen.rect(52, 28, 8, 16, suit)
        pen.rect(54, 20, 8, 10, skin)
        drawFace(pen: pen, x: 26, y: 14, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(24, 4, 22, 12, shadow)
        pen.rect(18, 15, 34, 2, shadow)
        pen.rect(24, 12, 22, 2, accent)
    }

    /// Broad producer in sunglasses, a ball cap, and an open blazer.
    private static func drawLosAngeles(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(20, 80, 10, 24, shadow)
        pen.rect(40, 80, 10, 24, shadow)
        pen.rect(17, 102, 14, 6, ink)
        pen.rect(39, 102, 14, 6, ink)
        pen.rect(14, 40, 42, 42, shirt)
        pen.rect(12, 40, 14, 40, suit)
        pen.rect(44, 40, 14, 40, suit)
        pen.rect(12, 40, 4, 40, shadow)
        pen.rect(54, 40, 4, 40, shadow)
        pen.rect(30, 42, 10, 8, skin)
        pen.rect(6, 44, 8, 26, suit)
        pen.rect(6, 68, 8, 6, skin)
        pen.rect(54, 28, 8, 16, suit)
        pen.rect(56, 20, 8, 10, skin)
        drawFace(pen: pen, x: 24, y: 16, skin: skin, hair: hair, ink: ink, wide: true)
        pen.rect(26, 24, 8, 4, ink)
        pen.rect(36, 24, 8, 4, ink)
        pen.rect(34, 25, 2, 2, ink)
        pen.rect(22, 8, 26, 8, accent)
        pen.rect(46, 14, 12, 3, accent)
    }

    /// Square founder in a quilted vest and glasses.
    private static func drawSanFrancisco(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(22, 78, 10, 26, shadow)
        pen.rect(38, 78, 10, 26, shadow)
        pen.rect(20, 102, 13, 6, ink)
        pen.rect(37, 102, 13, 6, ink)
        pen.rect(14, 40, 42, 40, shirt)
        pen.rect(16, 40, 38, 40, suit)
        for y in stride(from: 46, to: 76, by: 7) {
            pen.rect(16, CGFloat(y), 38, 1, shadow)
        }
        pen.rect(8, 42, 8, 28, shirt)
        pen.rect(8, 68, 8, 6, skin)
        pen.rect(54, 28, 8, 16, shirt)
        pen.rect(56, 20, 8, 10, skin)
        drawFace(pen: pen, x: 25, y: 15, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(26, 23, 7, 5, accent)
        pen.rect(37, 23, 7, 5, accent)
        pen.rect(33, 24, 4, 1, accent)
        pen.rect(27, 24, 5, 3, ink)
        pen.rect(38, 24, 5, 3, ink)
        pen.rect(24, 10, 22, 7, hair)
    }

    /// Short, round department chief in a tight suit and lanyard.
    private static func drawTokyo(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(24, 82, 9, 22, shadow)
        pen.rect(37, 82, 9, 22, shadow)
        pen.rect(22, 102, 12, 6, ink)
        pen.rect(36, 102, 12, 6, ink)
        pen.rect(16, 46, 38, 38, suit)
        pen.rect(16, 46, 5, 38, shadow)
        pen.rect(49, 46, 5, 38, shadow)
        pen.rect(30, 46, 10, 16, shirt)
        pen.rect(29, 46, 1, 14, accent)
        pen.rect(40, 46, 1, 14, accent)
        pen.rect(31, 60, 8, 6, shirt)
        pen.rect(10, 48, 7, 24, suit)
        pen.rect(10, 70, 7, 6, skin)
        pen.rect(53, 32, 8, 16, suit)
        pen.rect(55, 24, 8, 10, skin)
        drawFace(pen: pen, x: 23, y: 18, skin: skin, hair: hair, ink: ink, wide: true)
        pen.rect(22, 12, 26, 8, hair)
        pen.rect(22, 18, 3, 6, hair)
        pen.rect(45, 18, 3, 6, hair)
    }

    /// Long trench coat, bowler hat, and a grey mustache.
    private static func drawLondon(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(25, 90, 8, 14, shadow)
        pen.rect(37, 90, 8, 14, shadow)
        pen.rect(23, 102, 12, 6, ink)
        pen.rect(35, 102, 12, 6, ink)
        pen.rect(15, 40, 40, 54, suit)
        pen.rect(15, 40, 6, 54, shadow)
        pen.rect(49, 40, 6, 54, shadow)
        pen.rect(31, 40, 8, 16, shirt)
        pen.rect(27, 40, 6, 4, accent)
        pen.rect(37, 40, 6, 4, accent)
        pen.rect(33, 41, 4, 3, shadow)
        pen.rect(8, 44, 8, 26, suit)
        pen.rect(8, 68, 8, 6, skin)
        pen.rect(53, 30, 8, 16, suit)
        pen.rect(55, 22, 8, 10, skin)
        drawFace(pen: pen, x: 25, y: 16, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(28, 32, 14, 3, hair)
        pen.rect(24, 6, 22, 10, shadow)
        pen.rect(18, 15, 34, 2, shadow)
        pen.rect(24, 12, 22, 2, accent)
    }

    /// Sun hat, bare arms, and a short-sleeve shirt.
    private static func drawBarcelona(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(24, 76, 9, 20, skin)
        pen.rect(37, 76, 9, 20, skin)
        pen.rect(22, 96, 12, 6, accent)
        pen.rect(36, 96, 12, 6, accent)
        pen.rect(24, 74, 9, 8, suit)
        pen.rect(37, 74, 9, 8, suit)
        pen.rect(16, 40, 38, 36, suit)
        pen.rect(12, 40, 8, 14, suit)
        pen.rect(50, 40, 8, 14, suit)
        pen.rect(12, 54, 8, 10, skin)
        pen.rect(50, 28, 8, 16, suit)
        pen.rect(52, 20, 8, 10, skin)
        pen.rect(30, 40, 10, 6, accent)
        pen.rect(33, 46, 4, 6, accent)
        drawFace(pen: pen, x: 25, y: 16, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(24, 6, 22, 9, accent)
        pen.rect(14, 14, 42, 3, accent)
        pen.rect(24, 12, 22, 2, shadow)
    }

    /// Long changshan, ushanka, and a straight mandarin collar.
    private static func drawBeijing(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(26, 92, 7, 12, shadow)
        pen.rect(37, 92, 7, 12, shadow)
        pen.rect(24, 102, 11, 6, ink)
        pen.rect(35, 102, 11, 6, ink)
        pen.rect(16, 38, 38, 56, suit)
        pen.rect(16, 38, 5, 56, shadow)
        pen.rect(49, 38, 5, 56, shadow)
        pen.rect(28, 38, 14, 5, accent)
        pen.rect(34, 46, 2, 2, accent)
        pen.rect(34, 54, 2, 2, accent)
        pen.rect(34, 62, 2, 2, accent)
        pen.rect(8, 42, 8, 28, suit)
        pen.rect(8, 68, 8, 6, skin)
        pen.rect(53, 28, 8, 16, suit)
        pen.rect(55, 20, 8, 10, skin)
        drawFace(pen: pen, x: 25, y: 16, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(20, 6, 30, 12, shadow)
        pen.rect(17, 14, 6, 14, shadow)
        pen.rect(47, 14, 6, 14, shadow)
    }

    /// Windbreaker with a bright stripe and a hanging scarf.
    private static func drawShanghai(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(23, 80, 9, 24, shadow)
        pen.rect(38, 80, 9, 24, shadow)
        pen.rect(21, 102, 12, 6, ink)
        pen.rect(37, 102, 12, 6, ink)
        pen.rect(14, 42, 42, 40, suit)
        pen.rect(14, 42, 5, 40, shadow)
        pen.rect(51, 42, 5, 40, shadow)
        pen.rect(14, 56, 42, 3, accent)
        pen.rect(26, 38, 18, 6, accent)
        pen.rect(38, 44, 5, 16, accent)
        pen.rect(8, 44, 8, 26, suit)
        pen.rect(8, 68, 8, 6, skin)
        pen.rect(54, 30, 8, 16, suit)
        pen.rect(56, 22, 8, 10, skin)
        drawFace(pen: pen, x: 25, y: 16, skin: skin, hair: hair, ink: ink, wide: false)
        pen.rect(22, 10, 26, 6, shadow)
        pen.rect(20, 15, 32, 2, shadow)
    }

    /// Headband, flower lei, yellow shirt, and sandals.
    private static func drawBangkok(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(23, 78, 9, 20, skin)
        pen.rect(38, 78, 9, 20, skin)
        pen.rect(21, 98, 13, 4, accent)
        pen.rect(36, 98, 13, 4, accent)
        pen.rect(23, 74, 9, 8, suit)
        pen.rect(38, 74, 9, 8, suit)
        pen.rect(15, 42, 40, 34, suit)
        pen.rect(11, 42, 8, 14, suit)
        pen.rect(51, 42, 8, 12, suit)
        pen.rect(11, 56, 8, 10, skin)
        pen.rect(52, 30, 8, 16, suit)
        pen.rect(54, 22, 8, 10, skin)
        for i in 0..<5 {
            pen.rect(CGFloat(24 + i * 4), CGFloat(42 + (i % 2) * 2), 3, 3, i % 2 == 0 ? accent : shirt)
        }
        drawFace(pen: pen, x: 24, y: 16, skin: skin, hair: hair, ink: ink, wide: true)
        pen.rect(23, 10, 24, 7, hair)
        pen.rect(22, 16, 26, 3, accent)
        pen.rect(46, 18, 4, 8, accent)
    }

    private static func drawFace(pen: PixelPen, x: CGFloat, y: CGFloat, skin: UIColor, hair: UIColor, ink: UIColor, wide: Bool) {
        let w: CGFloat = wide ? 24 : 20
        pen.rect(x, y, w, 22, skin)
        pen.rect(x - 2, y + 8, 2, 6, skin)
        pen.rect(x + w, y + 8, 2, 6, skin)
        pen.rect(x + 4, y + 10, 4, 3, ink)
        pen.rect(x + w - 8, y + 10, 4, 3, ink)
        pen.rect(x + 3, y + 6, 6, 2, hair)
        pen.rect(x + w - 9, y + 6, 6, 2, hair)
        pen.rect(x + 6, y + 17, 8, 2, ink)
        pen.rect(x + w / 2 - 3, y + 22, 6, 3, skin)
    }

    /// Device in the raised hand. Each kind has its own outline so cities do not all read as a laptop.
    private static func drawHeldDevice(_ projectile: BossProjectileStyle, pen: PixelPen) {
        let shell = uiColor(projectile.shell)
        let shadow = uiColor(projectile.shellShadow)
        let screen = uiColor(projectile.screen)
        let glyph = uiColor(projectile.glyph)
        switch projectile.kind {
        case .laptop:
            pen.rect(48, 4, 20, 12, shell)
            pen.rect(50, 6, 16, 8, screen)
            pen.rect(46, 16, 22, 4, shadow)
        case .tablet:
            pen.rect(52, 1, 14, 20, shell)
            pen.rect(54, 3, 10, 15, screen)
            pen.rect(57, 19, 4, 1, glyph)
        case .monitor:
            pen.rect(46, 1, 22, 14, shell)
            pen.rect(48, 3, 18, 10, screen)
            pen.rect(54, 15, 6, 3, shadow)
            pen.rect(50, 18, 14, 2, shadow)
        case .keyboard:
            pen.rect(45, 8, 24, 12, shell)
            for row in 0..<2 {
                for col in 0..<5 {
                    pen.rect(CGFloat(47 + col * 4), CGFloat(10 + row * 4), 3, 2, screen)
                }
            }
            pen.rect(50, 17, 12, 1, glyph)
        case .towerPC:
            pen.rect(52, 0, 14, 22, shell)
            pen.rect(54, 2, 10, 5, screen)
            pen.rect(54, 10, 10, 1, glyph)
            pen.rect(54, 13, 10, 1, glyph)
            pen.rect(60, 18, 3, 2, shadow)
        case .calculator:
            pen.rect(52, 1, 14, 20, shell)
            pen.rect(54, 3, 10, 4, screen)
            for row in 0..<3 {
                for col in 0..<3 {
                    pen.rect(CGFloat(54 + col * 3), CGFloat(9 + row * 3), 2, 2, glyph)
                }
            }
        case .smartphone:
            pen.rect(55, 0, 10, 20, shell)
            pen.rect(56, 2, 8, 15, screen)
            pen.rect(58, 18, 4, 1, glyph)
        case .cashRegister:
            pen.rect(46, 8, 22, 12, shell)
            pen.rect(50, 1, 14, 7, screen)
            pen.rect(52, 3, 10, 3, glyph)
            for col in 0..<4 {
                pen.rect(CGFloat(48 + col * 5), 12, 3, 3, glyph)
            }
        case .abacus:
            pen.rect(46, 2, 22, 18, shell)
            pen.rect(48, 4, 18, 14, shadow)
            for row in 0..<4 {
                let y = CGFloat(5 + row * 3)
                pen.rect(48, y + 1, 18, 1, glyph)
                pen.rect(CGFloat(50 + (row * 3) % 8), y, 3, 3, screen)
                pen.rect(CGFloat(58 + (row * 2) % 5), y, 3, 3, screen)
            }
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
