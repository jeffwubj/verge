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
    //
    // Each city gets its own outline: height, width, hat, and stance. A recolour of one
    // shared body still reads as the same boss at play size. The throwing fist stays at
    // the top-right so the device still leaves from `BossVisualMetrics.handOffset`.

    /// Tall, narrow landlord. Fedora brim sticks out past a long overcoat.
    private static func drawNewYork(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(28, 88, 5, 14, shadow)
        pen.rect(37, 88, 5, 14, shadow)
        pen.rect(26, 100, 9, 8, ink)
        pen.rect(35, 100, 9, 8, ink)
        pen.rect(24, 36, 22, 54, suit)
        pen.rect(24, 36, 3, 54, shadow)
        pen.rect(43, 36, 3, 54, shadow)
        pen.rect(32, 38, 6, 16, shirt)
        pen.rect(33, 38, 4, 3, accent)
        pen.rect(34, 41, 2, 18, accent)
        pen.rect(14, 40, 10, 30, suit)
        pen.rect(15, 68, 7, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 34)
        pen.rect(27, 16, 16, 20, skin)
        pen.rect(25, 24, 2, 6, skin)
        pen.rect(43, 24, 2, 6, skin)
        pen.rect(30, 24, 3, 3, ink)
        pen.rect(37, 24, 3, 3, ink)
        pen.rect(29, 20, 5, 2, hair)
        pen.rect(36, 20, 5, 2, hair)
        pen.rect(31, 31, 8, 2, ink)
        pen.rect(32, 36, 6, 2, skin)
        pen.rect(26, 4, 18, 12, shadow)
        pen.rect(12, 15, 44, 3, shadow)
        pen.rect(26, 12, 18, 3, accent)
    }

    /// Short, wide producer. Ball-cap brim, sunglasses, open blazer, planted stance.
    private static func drawLosAngeles(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(12, 84, 12, 16, shadow)
        pen.rect(40, 84, 12, 16, shadow)
        pen.rect(8, 98, 18, 8, ink)
        pen.rect(38, 98, 18, 8, ink)
        pen.rect(8, 48, 46, 38, shirt)
        pen.rect(6, 46, 16, 40, suit)
        pen.rect(40, 46, 14, 40, suit)
        pen.rect(6, 46, 4, 40, shadow)
        pen.rect(50, 46, 4, 40, shadow)
        pen.rect(24, 50, 16, 10, skin)
        pen.rect(2, 52, 8, 22, suit)
        pen.rect(2, 72, 8, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 40)
        pen.rect(16, 22, 28, 24, skin)
        pen.rect(14, 30, 2, 7, skin)
        pen.rect(44, 30, 2, 7, skin)
        pen.rect(18, 30, 10, 6, ink)
        pen.rect(32, 30, 10, 6, ink)
        pen.rect(28, 32, 4, 2, ink)
        pen.rect(24, 40, 12, 2, ink)
        pen.rect(18, 12, 26, 12, hair)
        pen.rect(16, 10, 28, 8, accent)
        pen.rect(8, 16, 16, 4, accent)
    }

    /// Boxy founder. Quilted vest, square glasses, hair with no hat.
    private static func drawSanFrancisco(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(16, 82, 12, 18, shadow)
        pen.rect(36, 82, 12, 18, shadow)
        pen.rect(14, 98, 16, 8, ink)
        pen.rect(34, 98, 16, 8, ink)
        pen.rect(10, 42, 44, 42, shirt)
        pen.rect(12, 42, 40, 42, suit)
        for y in stride(from: 48, to: 80, by: 6) {
            pen.rect(12, CGFloat(y), 40, 2, shadow)
        }
        pen.rect(2, 46, 10, 24, shirt)
        pen.rect(2, 68, 8, 6, skin)
        drawThrowingArm(pen: pen, sleeve: shirt, skin: skin, top: 36)
        pen.rect(18, 16, 24, 24, skin)
        pen.rect(16, 24, 2, 7, skin)
        pen.rect(42, 24, 2, 7, skin)
        pen.rect(20, 22, 9, 7, accent)
        pen.rect(31, 22, 9, 7, accent)
        pen.rect(29, 24, 2, 2, accent)
        pen.rect(22, 24, 5, 3, ink)
        pen.rect(33, 24, 5, 3, ink)
        pen.rect(24, 34, 12, 2, ink)
        pen.rect(16, 8, 28, 10, hair)
        pen.rect(14, 14, 6, 8, hair)
        pen.rect(40, 12, 6, 10, hair)
    }

    /// Very short and round. Huge head, bowl cut, lanyard, almost no neck.
    private static func drawTokyo(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(16, 90, 12, 10, shadow)
        pen.rect(36, 90, 12, 10, shadow)
        pen.rect(14, 98, 16, 8, ink)
        pen.rect(34, 98, 16, 8, ink)
        pen.rect(6, 58, 48, 34, suit)
        pen.rect(6, 58, 5, 34, shadow)
        pen.rect(49, 58, 5, 34, shadow)
        pen.rect(24, 58, 14, 12, shirt)
        pen.rect(22, 58, 2, 16, accent)
        pen.rect(38, 58, 2, 16, accent)
        pen.rect(26, 72, 10, 6, shirt)
        pen.rect(0, 62, 8, 18, suit)
        pen.rect(0, 78, 7, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 48)
        pen.rect(12, 24, 32, 32, skin)
        pen.rect(10, 36, 2, 8, skin)
        pen.rect(44, 36, 2, 8, skin)
        pen.rect(18, 36, 5, 4, ink)
        pen.rect(33, 36, 5, 4, ink)
        pen.rect(17, 31, 7, 2, hair)
        pen.rect(32, 31, 7, 2, hair)
        pen.rect(22, 48, 12, 2, ink)
        pen.rect(24, 54, 8, 4, skin)
        pen.rect(12, 16, 32, 12, hair)
        pen.rect(12, 26, 4, 10, hair)
        pen.rect(40, 26, 4, 10, hair)
    }

    /// Wide trench, round bowler, and a mustache that breaks the face outline.
    private static func drawLondon(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(18, 92, 10, 10, shadow)
        pen.rect(36, 92, 10, 10, shadow)
        pen.rect(16, 100, 14, 8, ink)
        pen.rect(34, 100, 14, 8, ink)
        pen.rect(8, 44, 46, 50, suit)
        pen.rect(8, 44, 5, 50, shadow)
        pen.rect(49, 44, 5, 50, shadow)
        pen.rect(4, 70, 8, 22, suit)
        pen.rect(50, 70, 6, 22, suit)
        pen.rect(26, 44, 10, 14, shirt)
        pen.rect(22, 44, 6, 5, accent)
        pen.rect(34, 44, 6, 5, accent)
        pen.rect(28, 45, 6, 3, shadow)
        pen.rect(2, 48, 8, 22, suit)
        pen.rect(2, 68, 7, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 38)
        pen.rect(20, 18, 22, 24, skin)
        pen.rect(18, 26, 2, 7, skin)
        pen.rect(42, 26, 2, 7, skin)
        pen.rect(24, 26, 4, 3, ink)
        pen.rect(34, 26, 4, 3, ink)
        pen.rect(23, 22, 6, 2, hair)
        pen.rect(33, 22, 6, 2, hair)
        pen.rect(18, 34, 26, 4, hair)
        pen.rect(16, 36, 4, 3, hair)
        pen.rect(42, 36, 4, 3, hair)
        pen.rect(22, 6, 20, 12, shadow)
        pen.rect(18, 4, 28, 6, shadow)
        pen.rect(10, 16, 42, 4, shadow)
        pen.rect(22, 13, 20, 3, accent)
    }

    /// Sun-hat brim wider than the body, bare legs, sandals, short sleeves.
    private static func drawBarcelona(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(20, 78, 8, 18, skin)
        pen.rect(36, 78, 8, 18, skin)
        pen.rect(18, 96, 12, 6, accent)
        pen.rect(34, 96, 12, 6, accent)
        pen.rect(20, 72, 8, 10, suit)
        pen.rect(36, 72, 8, 10, suit)
        pen.rect(14, 42, 36, 32, suit)
        pen.rect(8, 42, 8, 12, suit)
        pen.rect(8, 54, 8, 12, skin)
        pen.rect(28, 42, 8, 8, accent)
        pen.rect(30, 50, 4, 8, accent)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 36)
        pen.rect(22, 20, 20, 20, skin)
        pen.rect(20, 28, 2, 6, skin)
        pen.rect(42, 28, 2, 6, skin)
        pen.rect(26, 28, 4, 3, ink)
        pen.rect(34, 28, 4, 3, ink)
        pen.rect(25, 24, 5, 2, hair)
        pen.rect(34, 24, 5, 2, hair)
        pen.rect(28, 35, 8, 2, ink)
        pen.rect(28, 40, 6, 2, skin)
        pen.rect(22, 8, 20, 8, accent)
        pen.rect(4, 14, 52, 5, accent)
        pen.rect(22, 12, 20, 2, shadow)
    }

    /// Ushanka ear flaps and a changshan that falls straight to the shoes.
    private static func drawBeijing(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(22, 100, 10, 6, ink)
        pen.rect(36, 100, 10, 6, ink)
        pen.rect(14, 36, 40, 66, suit)
        pen.rect(14, 36, 4, 66, shadow)
        pen.rect(50, 36, 4, 66, shadow)
        pen.rect(30, 36, 8, 62, shadow)
        pen.rect(26, 36, 16, 6, accent)
        pen.rect(32, 46, 3, 3, accent)
        pen.rect(32, 56, 3, 3, accent)
        pen.rect(32, 66, 3, 3, accent)
        pen.rect(32, 76, 3, 3, accent)
        pen.rect(4, 42, 10, 28, suit)
        pen.rect(5, 68, 7, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 34)
        pen.rect(22, 18, 22, 18, skin)
        pen.rect(20, 24, 2, 6, skin)
        pen.rect(44, 24, 2, 6, skin)
        pen.rect(26, 24, 4, 3, ink)
        pen.rect(36, 24, 4, 3, ink)
        pen.rect(28, 31, 10, 2, ink)
        pen.rect(18, 4, 30, 12, shadow)
        pen.rect(14, 12, 8, 22, shadow)
        pen.rect(44, 12, 8, 22, shadow)
        pen.rect(18, 14, 30, 3, accent)
    }

    /// Flat-cap brim to one side and a scarf that hangs to the hem.
    private static func drawShanghai(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(18, 84, 10, 16, shadow)
        pen.rect(36, 84, 10, 16, shadow)
        pen.rect(16, 98, 14, 8, ink)
        pen.rect(34, 98, 14, 8, ink)
        pen.rect(12, 40, 40, 46, suit)
        pen.rect(12, 40, 4, 46, shadow)
        pen.rect(48, 40, 4, 46, shadow)
        pen.rect(12, 58, 40, 4, accent)
        pen.rect(20, 36, 22, 6, accent)
        pen.rect(34, 42, 6, 40, accent)
        pen.rect(4, 44, 8, 24, suit)
        pen.rect(4, 66, 7, 6, skin)
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 34)
        pen.rect(20, 16, 22, 20, skin)
        pen.rect(18, 24, 2, 6, skin)
        pen.rect(42, 24, 2, 6, skin)
        pen.rect(24, 24, 4, 3, ink)
        pen.rect(34, 24, 4, 3, ink)
        pen.rect(23, 20, 6, 2, hair)
        pen.rect(33, 20, 6, 2, hair)
        pen.rect(26, 31, 10, 2, ink)
        pen.rect(18, 8, 26, 8, shadow)
        pen.rect(40, 12, 16, 4, shadow)
    }

    /// Headband with a hanging tail, flower lei, shorts, bare legs.
    private static func drawBangkok(pen: PixelPen, suit: UIColor, shadow: UIColor, shirt: UIColor, accent: UIColor, skin: UIColor, hair: UIColor, ink: UIColor) {
        pen.rect(18, 76, 9, 20, skin)
        pen.rect(36, 76, 9, 20, skin)
        pen.rect(16, 96, 13, 5, accent)
        pen.rect(34, 96, 13, 5, accent)
        pen.rect(16, 68, 12, 12, suit)
        pen.rect(34, 68, 12, 12, suit)
        pen.rect(12, 40, 40, 30, suit)
        pen.rect(6, 40, 8, 12, suit)
        pen.rect(6, 52, 8, 12, skin)
        for i in 0..<6 {
            pen.rect(CGFloat(18 + i * 4), CGFloat(42 + (i % 2) * 3), 3, 3, i % 2 == 0 ? accent : shirt)
        }
        drawThrowingArm(pen: pen, sleeve: suit, skin: skin, top: 34)
        pen.rect(18, 16, 26, 22, skin)
        pen.rect(16, 24, 2, 7, skin)
        pen.rect(44, 24, 2, 7, skin)
        pen.rect(23, 24, 4, 3, ink)
        pen.rect(35, 24, 4, 3, ink)
        pen.rect(22, 20, 6, 2, hair)
        pen.rect(34, 20, 6, 2, hair)
        pen.rect(26, 32, 10, 2, ink)
        pen.rect(18, 8, 26, 8, hair)
        pen.rect(16, 14, 30, 4, accent)
        pen.rect(44, 16, 5, 16, accent)
    }

    /// Raised sleeve and fist. `top` is where the sleeve leaves the shoulder.
    private static func drawThrowingArm(pen: PixelPen, sleeve: UIColor, skin: UIColor, top: CGFloat) {
        pen.rect(53, top, 8, max(8, 32 - top), sleeve)
        pen.rect(55, 22, 8, 10, skin)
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
