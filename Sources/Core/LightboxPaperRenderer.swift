import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Theme-aware palette and cached anti-aliased CoreGraphics texture generator
/// for the **Backlit Paper-Cut Lightbox** visual style.
///
/// Every generated texture uses smooth vector paths, subtle fibrous matte cardstock grain,
/// warm horizon backlighting, and `.linear` filtering so the game looks like a real
/// illuminated multi-layer paper shadow-box instead of pixel art.
@MainActor
public final class LightboxPaperRenderer {
    public static let shared = LightboxPaperRenderer()

    // MARK: - Palette

    public struct LayerPalette: Equatable {
        public let key: String
        public let isNight: Bool
        // Backlight & sky sheet
        public let skyTop: UIColor
        public let skyMid: UIColor
        public let skyHorizon: UIColor
        public let horizonGlow: UIColor
        public let horizonGlowWarm: UIColor
        public let orbCore: UIColor
        public let orbHalo: UIColor
        public let orbIsMoon: Bool
        // Layered clouds
        public let cloudBack: UIColor
        public let cloudFront: UIColor
        public let cloudRim: UIColor
        // 3 paper-cut skyline layers (far -> mid -> near)
        public let skylineFar: UIColor
        public let skylineFarRim: UIColor
        public let skylineMid: UIColor
        public let skylineMidRim: UIColor
        public let skylineNear: UIColor
        public let skylineNearRim: UIColor
        public let waterTint: UIColor
        // Foreground cardstock rooftops
        public let facadeBase: UIColor
        public let facadeDark: UIColor
        public let facadeTrim: UIColor
        public let corniceTop: UIColor
        public let corniceEdge: UIColor
        public let corniceShadow: UIColor
        // Die-cut glowing windows
        public let windowLitCore: UIColor
        public let windowLitEdge: UIColor
        public let windowLitGlow: UIColor
        public let windowDim: UIColor
        public let windowFrame: UIColor
        // Shadow-box frame
        public let frameColor: UIColor
        public let frameInnerEdge: UIColor
        // Props (water tower, pavilion, runner, boss)
        public let pavilionCream: UIColor
        public let pavilionGlow: UIColor
        public let waterTowerWood: UIColor
        public let waterTowerDark: UIColor
        public let runnerPaper: UIColor
        public let runnerAccent: UIColor
        public let runnerShadow: UIColor
        public let runnerRim: UIColor
        public let bossSuit: UIColor
        public let bossSuitDark: UIColor
        public let bossRim: UIColor
        public let grainStrength: CGFloat

        public static func from(theme: ThemePalette) -> LayerPalette {
            switch theme.weatherKind {
            case .neon:
                // Night: jaw-dropping backlit indigo/teal/navy paper lightbox with warm amber glow
                return LayerPalette(
                    key: "night",
                    isNight: true,
                    skyTop: UIColor(hex: 0x162940),
                    skyMid: UIColor(hex: 0x456A84),
                    skyHorizon: UIColor(hex: 0xD9E2DA),
                    horizonGlow: UIColor(hex: 0xFFDF96),
                    horizonGlowWarm: UIColor(hex: 0xF5B75B),
                    orbCore: UIColor(hex: 0xFFFDF2),
                    orbHalo: UIColor(hex: 0xFFE9A8),
                    orbIsMoon: true,
                    cloudBack: UIColor(hex: 0x5C7888),
                    cloudFront: UIColor(hex: 0x2F4B60),
                    cloudRim: UIColor(hex: 0xF6D99B),
                    skylineFar: UIColor(hex: 0x6F8E9B),
                    skylineFarRim: UIColor(hex: 0xFFE3A1),
                    skylineMid: UIColor(hex: 0x2B495F),
                    skylineMidRim: UIColor(hex: 0xF7CD7C),
                    skylineNear: UIColor(hex: 0x1B3146),
                    skylineNearRim: UIColor(hex: 0xB89B6E),
                    waterTint: UIColor(hex: 0x9BB5B8),
                    facadeBase: UIColor(hex: 0x2E3148),
                    facadeDark: UIColor(hex: 0x1E2133),
                    facadeTrim: UIColor(hex: 0x464B68),
                    corniceTop: UIColor(hex: 0xEAD9B7),
                    corniceEdge: UIColor(hex: 0xC6B293),
                    corniceShadow: UIColor(hex: 0x141726),
                    windowLitCore: UIColor(hex: 0xFFF3CA),
                    windowLitEdge: UIColor(hex: 0xF2B862),
                    windowLitGlow: UIColor(hex: 0xFFCA6B),
                    windowDim: UIColor(hex: 0x1D2134),
                    windowFrame: UIColor(hex: 0x131624),
                    frameColor: UIColor(hex: 0x09101A),
                    frameInnerEdge: UIColor(hex: 0x1A283A),
                    pavilionCream: UIColor(hex: 0xE7D6B7),
                    pavilionGlow: UIColor(hex: 0xFFD987),
                    waterTowerWood: UIColor(hex: 0xB09576),
                    waterTowerDark: UIColor(hex: 0x6B5847),
                    runnerPaper: UIColor(hex: 0xF8F1DE),
                    runnerAccent: UIColor(hex: 0x6BA9BE),
                    runnerShadow: UIColor(hex: 0x1D2F44),
                    runnerRim: UIColor(hex: 0xFFE6A8),
                    bossSuit: UIColor(hex: 0x262A3E),
                    bossSuitDark: UIColor(hex: 0x141726),
                    bossRim: UIColor(hex: 0xF2DFB8),
                    grainStrength: 0.085
                )

            case .rain:
                return LayerPalette(
                    key: "rain",
                    isNight: true,
                    skyTop: UIColor(hex: 0x1A3042),
                    skyMid: UIColor(hex: 0x46667A),
                    skyHorizon: UIColor(hex: 0xC6D8DF),
                    horizonGlow: UIColor(hex: 0xD8ECF2),
                    horizonGlowWarm: UIColor(hex: 0xA8C8D8),
                    orbCore: UIColor(hex: 0xF4FBFF),
                    orbHalo: UIColor(hex: 0xB6DCEB),
                    orbIsMoon: true,
                    cloudBack: UIColor(hex: 0x526E80),
                    cloudFront: UIColor(hex: 0x2E4759),
                    cloudRim: UIColor(hex: 0xCAE3EC),
                    skylineFar: UIColor(hex: 0x6C8999),
                    skylineFarRim: UIColor(hex: 0xD6ECF2),
                    skylineMid: UIColor(hex: 0x314D60),
                    skylineMidRim: UIColor(hex: 0xB6D3DE),
                    skylineNear: UIColor(hex: 0x1E3445),
                    skylineNearRim: UIColor(hex: 0x7A9BAE),
                    waterTint: UIColor(hex: 0x8CAAB5),
                    facadeBase: UIColor(hex: 0x2C3A48),
                    facadeDark: UIColor(hex: 0x1D2733),
                    facadeTrim: UIColor(hex: 0x45586B),
                    corniceTop: UIColor(hex: 0xDCE5E8),
                    corniceEdge: UIColor(hex: 0xB2C2C9),
                    corniceShadow: UIColor(hex: 0x141D26),
                    windowLitCore: UIColor(hex: 0xFFF0C4),
                    windowLitEdge: UIColor(hex: 0xE8B968),
                    windowLitGlow: UIColor(hex: 0xF7C972),
                    windowDim: UIColor(hex: 0x1E2934),
                    windowFrame: UIColor(hex: 0x121A22),
                    frameColor: UIColor(hex: 0x0A1219),
                    frameInnerEdge: UIColor(hex: 0x1E303E),
                    pavilionCream: UIColor(hex: 0xDFE3DF),
                    pavilionGlow: UIColor(hex: 0xFFE29E),
                    waterTowerWood: UIColor(hex: 0x9C9286),
                    waterTowerDark: UIColor(hex: 0x5C564F),
                    runnerPaper: UIColor(hex: 0xF6F2E8),
                    runnerAccent: UIColor(hex: 0x6EB4CC),
                    runnerShadow: UIColor(hex: 0x1D2F40),
                    runnerRim: UIColor(hex: 0xDCF2FF),
                    bossSuit: UIColor(hex: 0x232B3A),
                    bossSuitDark: UIColor(hex: 0x131922),
                    bossRim: UIColor(hex: 0xD2E4EC),
                    grainStrength: 0.08
                )

            case .snow:
                return LayerPalette(
                    key: "snow",
                    isNight: false,
                    skyTop: UIColor(hex: 0x587D9B),
                    skyMid: UIColor(hex: 0x9BB8CA),
                    skyHorizon: UIColor(hex: 0xF1F4EF),
                    horizonGlow: UIColor(hex: 0xFFF8E6),
                    horizonGlowWarm: UIColor(hex: 0xE2ECF2),
                    orbCore: UIColor(hex: 0xFFFFFF),
                    orbHalo: UIColor(hex: 0xFFEFC9),
                    orbIsMoon: false,
                    cloudBack: UIColor(hex: 0xC8D9E3),
                    cloudFront: UIColor(hex: 0x8BA8BA),
                    cloudRim: UIColor(hex: 0xFFFFFF),
                    skylineFar: UIColor(hex: 0x9BB6C6),
                    skylineFarRim: UIColor(hex: 0xFFFDF5),
                    skylineMid: UIColor(hex: 0x5D7E94),
                    skylineMidRim: UIColor(hex: 0xEFF5F7),
                    skylineNear: UIColor(hex: 0x3D5B70),
                    skylineNearRim: UIColor(hex: 0xD5E6EE),
                    waterTint: UIColor(hex: 0xB8D2DE),
                    facadeBase: UIColor(hex: 0x4E5C6E),
                    facadeDark: UIColor(hex: 0x374352),
                    facadeTrim: UIColor(hex: 0x6C7D91),
                    corniceTop: UIColor(hex: 0xF7F9FA),
                    corniceEdge: UIColor(hex: 0xD4DFE6),
                    corniceShadow: UIColor(hex: 0x26313E),
                    windowLitCore: UIColor(hex: 0xFFF2C6),
                    windowLitEdge: UIColor(hex: 0xEDB55F),
                    windowLitGlow: UIColor(hex: 0xFFD075),
                    windowDim: UIColor(hex: 0x364352),
                    windowFrame: UIColor(hex: 0x27313D),
                    frameColor: UIColor(hex: 0x1B2836),
                    frameInnerEdge: UIColor(hex: 0x334759),
                    pavilionCream: UIColor(hex: 0xF2EDE2),
                    pavilionGlow: UIColor(hex: 0xFFDC8F),
                    waterTowerWood: UIColor(hex: 0xA89684),
                    waterTowerDark: UIColor(hex: 0x6B5D50),
                    runnerPaper: UIColor(hex: 0xFFFDF6),
                    runnerAccent: UIColor(hex: 0x4E94B2),
                    runnerShadow: UIColor(hex: 0x2A3B4C),
                    runnerRim: UIColor(hex: 0xFFFFFF),
                    bossSuit: UIColor(hex: 0x2C3448),
                    bossSuitDark: UIColor(hex: 0x181E2B),
                    bossRim: UIColor(hex: 0xF4ECE0),
                    grainStrength: 0.08
                )

            case .ash, .embers:
                // Check if sunny (warmer sky) vs day (dusty blue-teal backlit paper)
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
                theme.accent.getRed(&r, green: &g, blue: &b, alpha: &a)
                let isSunny = r > 0.9 && b < 0.55
                if isSunny {
                    return LayerPalette(
                        key: "sunny",
                        isNight: false,
                        skyTop: UIColor(hex: 0x5C8DA8),
                        skyMid: UIColor(hex: 0xA4C4CC),
                        skyHorizon: UIColor(hex: 0xFFF0CB),
                        horizonGlow: UIColor(hex: 0xFFE6A3),
                        horizonGlowWarm: UIColor(hex: 0xF5BE68),
                        orbCore: UIColor(hex: 0xFFFDF0),
                        orbHalo: UIColor(hex: 0xFFE394),
                        orbIsMoon: false,
                        cloudBack: UIColor(hex: 0xEDE4D0),
                        cloudFront: UIColor(hex: 0xC6D2CF),
                        cloudRim: UIColor(hex: 0xFFF7DC),
                        skylineFar: UIColor(hex: 0x8CAAB0),
                        skylineFarRim: UIColor(hex: 0xFFF1C6),
                        skylineMid: UIColor(hex: 0x4D7182),
                        skylineMidRim: UIColor(hex: 0xF7DFA0),
                        skylineNear: UIColor(hex: 0x355162),
                        skylineNearRim: UIColor(hex: 0xDFBF84),
                        waterTint: UIColor(hex: 0xB8D0CE),
                        facadeBase: UIColor(hex: 0x5E5654),
                        facadeDark: UIColor(hex: 0x433B3A),
                        facadeTrim: UIColor(hex: 0x7A6D67),
                        corniceTop: UIColor(hex: 0xF7EBD2),
                        corniceEdge: UIColor(hex: 0xD7C19E),
                        corniceShadow: UIColor(hex: 0x2F2726),
                        windowLitCore: UIColor(hex: 0xFFF5D4),
                        windowLitEdge: UIColor(hex: 0xF0BE6E),
                        windowLitGlow: UIColor(hex: 0xFFD57D),
                        windowDim: UIColor(hex: 0x463E3E),
                        windowFrame: UIColor(hex: 0x2E2726),
                        frameColor: UIColor(hex: 0x1D2832),
                        frameInnerEdge: UIColor(hex: 0x364754),
                        pavilionCream: UIColor(hex: 0xF4E7CE),
                        pavilionGlow: UIColor(hex: 0xFFE094),
                        waterTowerWood: UIColor(hex: 0xB8946E),
                        waterTowerDark: UIColor(hex: 0x755940),
                        runnerPaper: UIColor(hex: 0xFFF8E8),
                        runnerAccent: UIColor(hex: 0x4B8CA4),
                        runnerShadow: UIColor(hex: 0x2C3540),
                        runnerRim: UIColor(hex: 0xFFF3CA),
                        bossSuit: UIColor(hex: 0x2E3040),
                        bossSuitDark: UIColor(hex: 0x1B1D28),
                        bossRim: UIColor(hex: 0xF7E9CC),
                        grainStrength: 0.08
                    )
                } else {
                    return LayerPalette(
                        key: "day",
                        isNight: false,
                        skyTop: UIColor(hex: 0x5E7E94),
                        skyMid: UIColor(hex: 0x9BB2BE),
                        skyHorizon: UIColor(hex: 0xF0EADF),
                        horizonGlow: UIColor(hex: 0xFFE8BE),
                        horizonGlowWarm: UIColor(hex: 0xE6C48C),
                        orbCore: UIColor(hex: 0xFFFDF4),
                        orbHalo: UIColor(hex: 0xF7E4BA),
                        orbIsMoon: false,
                        cloudBack: UIColor(hex: 0xDCE1DE),
                        cloudFront: UIColor(hex: 0xB4C2C7),
                        cloudRim: UIColor(hex: 0xFAF5E8),
                        skylineFar: UIColor(hex: 0x8AA0AA),
                        skylineFarRim: UIColor(hex: 0xF5EBD2),
                        skylineMid: UIColor(hex: 0x4B6273),
                        skylineMidRim: UIColor(hex: 0xE6D3AC),
                        skylineNear: UIColor(hex: 0x334756),
                        skylineNearRim: UIColor(hex: 0xC4B08B),
                        waterTint: UIColor(hex: 0xBAC8CA),
                        facadeBase: UIColor(hex: 0x4F4E59),
                        facadeDark: UIColor(hex: 0x383640),
                        facadeTrim: UIColor(hex: 0x6A6775),
                        corniceTop: UIColor(hex: 0xF0E5D1),
                        corniceEdge: UIColor(hex: 0xCEC0A7),
                        corniceShadow: UIColor(hex: 0x26242C),
                        windowLitCore: UIColor(hex: 0xFFF2CC),
                        windowLitEdge: UIColor(hex: 0xE8B968),
                        windowLitGlow: UIColor(hex: 0xF7C972),
                        windowDim: UIColor(hex: 0x393842),
                        windowFrame: UIColor(hex: 0x25232B),
                        frameColor: UIColor(hex: 0x18212C),
                        frameInnerEdge: UIColor(hex: 0x2D3C4D),
                        pavilionCream: UIColor(hex: 0xEFE3CE),
                        pavilionGlow: UIColor(hex: 0xFFD987),
                        waterTowerWood: UIColor(hex: 0xAD9278),
                        waterTowerDark: UIColor(hex: 0x6B5847),
                        runnerPaper: UIColor(hex: 0xFCF6E8),
                        runnerAccent: UIColor(hex: 0x4F8DA4),
                        runnerShadow: UIColor(hex: 0x26323F),
                        runnerRim: UIColor(hex: 0xFFF0CC),
                        bossSuit: UIColor(hex: 0x292C3B),
                        bossSuitDark: UIColor(hex: 0x161822),
                        bossRim: UIColor(hex: 0xF0E2C6),
                        grainStrength: 0.08
                    )
                }
            }
        }
    }

    // MARK: - Caches

    private var paperGrainCGImage: CGImage?
    private var textureCache: [String: SKTexture] = [:]

    private init() {}

    public func clearCache() {
        textureCache.removeAll()
    }

    // MARK: - Matte Fibrous Paper Grain

    private func paperGrainImage() -> CGImage? {
        if let paperGrainCGImage { return paperGrainCGImage }
        let side = 128
        var rng = SeededRNG(seed: 0xC0FFEE_71B3A1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let cg = ctx.cgContext
            // Subtle warm/cool pulp speckles
            for _ in 0..<1800 {
                let x = CGFloat(rng.double(in: 0...1)) * CGFloat(side)
                let y = CGFloat(rng.double(in: 0...1)) * CGFloat(side)
                let isLight = rng.double(in: 0...1) > 0.48
                let alpha = CGFloat(0.08 + rng.double(in: 0...1) * 0.20)
                let sz = CGFloat(1.0 + rng.double(in: 0...1) * 2.2)
                cg.setFillColor((isLight ? UIColor.white : UIColor(white: 0.08, alpha: 1.0)).withAlphaComponent(alpha).cgColor)
                cg.fillEllipse(in: CGRect(x: x, y: y, width: sz, height: sz * 0.8))
            }
            // Fine cellulose fiber threads
            cg.setLineCap(.round)
            for _ in 0..<140 {
                let x = CGFloat(rng.double(in: 0...1)) * CGFloat(side)
                let y = CGFloat(rng.double(in: 0...1)) * CGFloat(side)
                let len = CGFloat(4.0 + rng.double(in: 0...1) * 10.0)
                let ang = CGFloat(rng.double(in: 0...1)) * .pi * 2
                let cx = x + cos(ang + 0.4) * len * 0.5
                let cy = y + sin(ang + 0.4) * len * 0.5
                let ex = x + cos(ang) * len
                let ey = y + sin(ang) * len
                let isLight = rng.double(in: 0...1) > 0.42
                cg.setStrokeColor((isLight ? UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 0.22) : UIColor(white: 0.1, alpha: 0.16)).cgColor)
                cg.setLineWidth(0.7)
                cg.move(to: CGPoint(x: x, y: y))
                cg.addQuadCurve(to: CGPoint(x: ex, y: ey), control: CGPoint(x: cx, y: cy))
                cg.strokePath()
            }
        }
        paperGrainCGImage = image.cgImage
        return paperGrainCGImage
    }

    private func applyPaperGrain(to cg: CGContext, rect: CGRect, strength: CGFloat) {
        guard strength > 0, let grain = paperGrainImage() else { return }
        cg.saveGState()
        cg.setAlpha(strength)
        cg.setBlendMode(.softLight)
        cg.draw(grain, in: CGRect(x: 0, y: 0, width: 128, height: 128), byTiling: true)
        cg.restoreGState()
    }

    private func linearTexture(from image: UIImage) -> SKTexture {
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private func cached(key: String, size: CGSize, opaque: Bool = false, draw: (CGContext, CGSize) -> Void) -> SKTexture {
        if let existing = textureCache[key] {
            return existing
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = opaque
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            draw(cg, size)
        }
        let tex = linearTexture(from: image)
        textureCache[key] = tex
        return tex
    }

    // MARK: - 1. Sky Sheet & Glowing Orb

    public func skyTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 64, height: 256)
        return cached(key: "sky:\(palette.key)", size: size, opaque: true) { cg, sz in
            let colors = [
                palette.skyTop.cgColor,
                palette.skyMid.cgColor,
                palette.skyHorizon.cgColor,
                palette.horizonGlowWarm.cgColor
            ] as CFArray
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.42, 0.72, 1.0]
            ) {
                cg.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: sz.height),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
            applyPaperGrain(to: cg, rect: CGRect(origin: .zero, size: sz), strength: palette.grainStrength * 1.1)
        }
    }

    public func orbTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 180, height: 180)
        return cached(key: "orb:\(palette.key)", size: size, opaque: false) { cg, sz in
            let center = CGPoint(x: sz.width * 0.5, y: sz.height * 0.5)
            // Soft outer backlit halo
            let haloColors = [
                palette.orbHalo.withAlphaComponent(0.75).cgColor,
                palette.orbHalo.withAlphaComponent(0.32).cgColor,
                palette.orbHalo.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: haloColors, locations: [0.0, 0.48, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 12, endCenter: center, endRadius: sz.width * 0.48, options: [])
            }
            // Main glowing paper moon / sun disc
            let discR: CGFloat = 38
            let discRect = CGRect(x: center.x - discR, y: center.y - discR, width: discR * 2, height: discR * 2)
            cg.saveGState()
            cg.addEllipse(in: discRect)
            cg.clip()
            cg.setFillColor(palette.orbCore.cgColor)
            cg.fill(discRect)
            if palette.orbIsMoon {
                // Soft watercolor/paper moon craters
                let craters: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (-12, -10, 14, 0.12),
                    (11, -12, 10, 0.10),
                    (6, 10, 16, 0.11),
                    (-15, 11, 9, 0.09),
                    (2, -2, 8, 0.08),
                    (-4, -19, 7, 0.07)
                ]
                for (dx, dy, r, a) in craters {
                    cg.setFillColor(UIColor(hex: 0x8CA6B5).withAlphaComponent(a).cgColor)
                    cg.fillEllipse(in: CGRect(x: center.x + dx - r, y: center.y + dy - r, width: r * 2, height: r * 2))
                }
            }
            applyPaperGrain(to: cg, rect: discRect, strength: 0.14)
            cg.restoreGState()
            // Subtle crisp ring edge
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.55).cgColor)
            cg.setLineWidth(1.2)
            cg.strokeEllipse(in: discRect.insetBy(dx: 0.5, dy: 0.5))
        }
    }

    // MARK: - 2. Laser-Cut Layered Clouds

    public func cloudLayerTexture(palette: LayerPalette, front: Bool) -> SKTexture {
        let size = CGSize(width: 640, height: 150)
        return cached(key: "clouds:\(palette.key):\(front ? "f" : "b")", size: size, opaque: false) { cg, sz in
            let fill = front ? palette.cloudFront : palette.cloudBack
            let rim = palette.cloudRim
            // Soft billowing scalloped paper cloud puffs hanging from top (rounded lobes curving downward)
            let basePath = CGMutablePath()
            let lobes: [(x0: CGFloat, x1: CGFloat, y: CGFloat, drop: CGFloat)] = front
                ? [
                    (0, 78, 30, 34),
                    (78, 168, 22, 42),
                    (168, 246, 32, 22),
                    (246, 338, 18, 26),
                    (338, 422, 26, 30),
                    (422, 514, 22, 44),
                    (514, 640, 28, 38)
                ]
                : [
                    (0, 96, 46, 40),
                    (96, 198, 38, 48),
                    (198, 294, 48, 30),
                    (294, 392, 34, 36),
                    (392, 494, 42, 46),
                    (494, 640, 46, 42)
                ]

            basePath.move(to: CGPoint(x: -10, y: -10))
            basePath.addLine(to: CGPoint(x: sz.width + 10, y: -10))
            basePath.addLine(to: CGPoint(x: sz.width + 10, y: lobes.last!.y))
            for lobe in lobes.reversed() {
                let midX = (lobe.x0 + lobe.x1) * 0.5
                let r = (lobe.x1 - lobe.x0) * 0.5
                let y = lobe.y
                let d = lobe.drop
                basePath.addCurve(
                    to: CGPoint(x: lobe.x0, y: y),
                    control1: CGPoint(x: midX + r * 0.65, y: y + d),
                    control2: CGPoint(x: midX - r * 0.65, y: y + d)
                )
            }
            basePath.closeSubpath()

            // Soft downward shadow onto layer behind
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 5), blur: 10, color: UIColor.black.withAlphaComponent(front ? 0.34 : 0.22).cgColor)
            cg.addPath(basePath)
            cg.setFillColor(fill.cgColor)
            cg.fillPath()
            cg.restoreGState()

            // Clip for paper grain & warm backlit underside glow
            cg.saveGState()
            cg.addPath(basePath)
            cg.clip()
            applyPaperGrain(to: cg, rect: CGRect(origin: .zero, size: sz), strength: palette.grainStrength * 1.4)
            // Warm backlit glow along the bottom cut edge
            cg.setStrokeColor(rim.withAlphaComponent(front ? 0.42 : 0.55).cgColor)
            cg.setLineWidth(front ? 4.0 : 5.5)
            cg.addPath(basePath)
            cg.strokePath()
            cg.restoreGState()

            // Crisp scissor-cut highlight edge
            cg.saveGState()
            cg.setStrokeColor(rim.withAlphaComponent(front ? 0.32 : 0.45).cgColor)
            cg.setLineWidth(1.0)
            cg.addPath(basePath)
            cg.strokePath()
            cg.restoreGState()
        }
    }

    // MARK: - 3. Five-Layer Paper-Cut NYC Skyline Sheets

    /// Far skyline (Statue of Liberty, Chrysler spire, distant bridge & harbor mist).
    public func farSkylineTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 640, height: 220)
        return cached(key: "skylineFar:\(palette.key)", size: size, opaque: false) { cg, sz in
            let bottom = sz.height
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: bottom))

            func rect(_ x: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                path.addLine(to: CGPoint(x: x, y: bottom - h))
                path.addLine(to: CGPoint(x: x + w, y: bottom - h))
            }
            func setback(_ x: CGFloat, _ w: CGFloat, _ baseH: CGFloat, _ topH: CGFloat) {
                path.addLine(to: CGPoint(x: x, y: bottom - baseH))
                path.addLine(to: CGPoint(x: x + w * 0.22, y: bottom - baseH))
                path.addLine(to: CGPoint(x: x + w * 0.22, y: bottom - topH))
                path.addLine(to: CGPoint(x: x + w * 0.78, y: bottom - topH))
                path.addLine(to: CGPoint(x: x + w * 0.78, y: bottom - baseH))
                path.addLine(to: CGPoint(x: x + w, y: bottom - baseH))
            }

            // Left harbor & low distant towers
            rect(0, 38, 62)
            // Classic distant suspension bridge silhouette (left)
            let b1x: CGFloat = 38
            let b1w: CGFloat = 112
            let deckY = bottom - 56
            path.addLine(to: CGPoint(x: b1x, y: deckY))
            path.addLine(to: CGPoint(x: b1x + 18, y: deckY))
            path.addLine(to: CGPoint(x: b1x + 18, y: bottom - 96))
            path.addLine(to: CGPoint(x: b1x + 28, y: bottom - 96))
            path.addLine(to: CGPoint(x: b1x + 28, y: deckY))
            path.addLine(to: CGPoint(x: b1x + 84, y: deckY))
            path.addLine(to: CGPoint(x: b1x + 84, y: bottom - 96))
            path.addLine(to: CGPoint(x: b1x + 94, y: bottom - 96))
            path.addLine(to: CGPoint(x: b1x + 94, y: deckY))
            path.addLine(to: CGPoint(x: b1x + b1w, y: deckY))

            // Open harbor water gap with Statue of Liberty on pedestal island!
            let waterY = bottom - 34
            path.addLine(to: CGPoint(x: 150, y: waterY))
            path.addLine(to: CGPoint(x: 204, y: waterY))
            // Liberty island pedestal
            path.addLine(to: CGPoint(x: 208, y: bottom - 42))
            path.addLine(to: CGPoint(x: 215, y: bottom - 42))
            path.addLine(to: CGPoint(x: 215, y: bottom - 68))
            path.addLine(to: CGPoint(x: 219, y: bottom - 68))
            // Statue body + raised torch arm
            path.addLine(to: CGPoint(x: 217, y: bottom - 86))
            path.addLine(to: CGPoint(x: 214, y: bottom - 102)) // torch arm up-left
            path.addLine(to: CGPoint(x: 211, y: bottom - 106)) // torch flame
            path.addLine(to: CGPoint(x: 216, y: bottom - 106))
            path.addLine(to: CGPoint(x: 219, y: bottom - 92)) // shoulder
            path.addLine(to: CGPoint(x: 221, y: bottom - 98)) // crown head
            path.addLine(to: CGPoint(x: 225, y: bottom - 98))
            path.addLine(to: CGPoint(x: 227, y: bottom - 84))
            path.addLine(to: CGPoint(x: 228, y: bottom - 68))
            path.addLine(to: CGPoint(x: 232, y: bottom - 68))
            path.addLine(to: CGPoint(x: 232, y: bottom - 42))
            path.addLine(to: CGPoint(x: 240, y: bottom - 42))
            path.addLine(to: CGPoint(x: 244, y: waterY))
            path.addLine(to: CGPoint(x: 274, y: waterY))

            // Midtown distant skyline rising smoothly
            rect(274, 34, 78)
            setback(308, 42, 88, 120)
            // Slanted Citigroup-style tower
            path.addLine(to: CGPoint(x: 354, y: bottom - 110))
            path.addLine(to: CGPoint(x: 354, y: bottom - 148))
            path.addLine(to: CGPoint(x: 386, y: bottom - 130))
            path.addLine(to: CGPoint(x: 386, y: bottom - 72))
            rect(390, 30, 96)
            setback(420, 44, 102, 134)

            // Chrysler Building silhouette (tiered arched crown + spire!)
            let cx: CGFloat = 486
            path.addLine(to: CGPoint(x: 464, y: bottom - 108))
            path.addLine(to: CGPoint(x: 472, y: bottom - 108))
            path.addLine(to: CGPoint(x: 472, y: bottom - 138))
            path.addLine(to: CGPoint(x: 476, y: bottom - 150))
            path.addLine(to: CGPoint(x: 480, y: bottom - 158))
            path.addLine(to: CGPoint(x: 483, y: bottom - 165))
            path.addLine(to: CGPoint(x: cx, y: bottom - 196)) // needle spire
            path.addLine(to: CGPoint(x: 489, y: bottom - 165))
            path.addLine(to: CGPoint(x: 492, y: bottom - 158))
            path.addLine(to: CGPoint(x: 496, y: bottom - 150))
            path.addLine(to: CGPoint(x: 500, y: bottom - 138))
            path.addLine(to: CGPoint(x: 500, y: bottom - 108))
            path.addLine(to: CGPoint(x: 510, y: bottom - 108))

            // Right-side receding towers
            rect(512, 34, 86)
            setback(548, 38, 92, 118)
            rect(588, 52, 66)
            path.addLine(to: CGPoint(x: sz.width, y: bottom))
            path.closeSubpath()

            // Golden backlit edge halo behind paper sheet
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -3), blur: 12, color: palette.skylineFarRim.withAlphaComponent(0.90).cgColor)
            cg.addPath(path)
            cg.setFillColor(palette.skylineFar.cgColor)
            cg.fillPath()
            cg.restoreGState()

            // Paper grain + crisp glowing cut edge
            cg.saveGState()
            cg.addPath(path)
            cg.clip()
            // Subtle bottom-to-top backlight bleed
            if let g = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    palette.skylineFar.cgColor,
                    palette.skylineFar.blended(with: palette.skylineFarRim, fraction: 0.24).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(g, start: CGPoint(x: 0, y: bottom - 170), end: CGPoint(x: 0, y: bottom), options: [])
            }
            applyPaperGrain(to: cg, rect: CGRect(origin: .zero, size: sz), strength: palette.grainStrength * 1.4)
            cg.restoreGState()

            // Delicate bridge suspension cables
            cg.saveGState()
            cg.setStrokeColor(palette.skylineFar.cgColor)
            cg.setLineWidth(1.6)
            cg.move(to: CGPoint(x: b1x, y: deckY))
            cg.addQuadCurve(to: CGPoint(x: b1x + 23, y: bottom - 95), control: CGPoint(x: b1x + 12, y: bottom - 72))
            cg.addQuadCurve(to: CGPoint(x: b1x + 89, y: bottom - 95), control: CGPoint(x: b1x + 56, y: bottom - 60))
            cg.addQuadCurve(to: CGPoint(x: b1x + b1w, y: deckY), control: CGPoint(x: b1x + 100, y: bottom - 72))
            cg.strokePath()
            cg.restoreGState()

            // Crisp cream-amber backlit rim along top contour
            cg.saveGState()
            cg.setStrokeColor(palette.skylineFarRim.withAlphaComponent(0.75).cgColor)
            cg.setLineWidth(1.2)
            cg.addPath(path)
            cg.strokePath()
            cg.restoreGState()

            // Shimmering harbor water reflection band
            cg.setFillColor(palette.waterTint.withAlphaComponent(0.35).cgColor)
            for i in 0..<4 {
                let y = waterY + 6 + CGFloat(i) * 5
                cg.fill(CGRect(x: 156 + CGFloat(i * 4), y: y, width: 108 - CGFloat(i * 10), height: 2))
            }
        }
    }

    /// Mid skyline (Empire State Building hero silhouette, Art Deco towers, Brooklyn Bridge).
    public func midSkylineTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 640, height: 210)
        return cached(key: "skylineMid:\(palette.key)", size: size, opaque: false) { cg, sz in
            let bottom = sz.height
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: bottom))

            func block(_ x: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                path.addLine(to: CGPoint(x: x, y: bottom - h))
                path.addLine(to: CGPoint(x: x + w, y: bottom - h))
            }
            func deco(_ x: CGFloat, _ w: CGFloat, _ h1: CGFloat, _ h2: CGFloat, _ spire: CGFloat = 0) {
                path.addLine(to: CGPoint(x: x, y: bottom - h1))
                path.addLine(to: CGPoint(x: x + w * 0.2, y: bottom - h1))
                path.addLine(to: CGPoint(x: x + w * 0.2, y: bottom - h2))
                if spire > 0 {
                    path.addLine(to: CGPoint(x: x + w * 0.44, y: bottom - h2))
                    path.addLine(to: CGPoint(x: x + w * 0.5, y: bottom - (h2 + spire)))
                    path.addLine(to: CGPoint(x: x + w * 0.56, y: bottom - h2))
                }
                path.addLine(to: CGPoint(x: x + w * 0.8, y: bottom - h2))
                path.addLine(to: CGPoint(x: x + w * 0.8, y: bottom - h1))
                path.addLine(to: CGPoint(x: x + w, y: bottom - h1))
            }

            // Left Art Deco cluster
            deco(0, 48, 86, 122, 26)
            block(52, 34, 68)
            block(90, 42, 92)
            deco(136, 46, 76, 108, 14)
            // Lower harbor notch to showcase far Statue of Liberty!
            block(186, 36, 42)
            block(224, 34, 36)
            block(262, 32, 64)
            block(296, 36, 84)

            // Iconic Empire State Building (hero spire in mid layer!)
            let ex: CGFloat = 382
            path.addLine(to: CGPoint(x: ex - 44, y: bottom - 76))
            path.addLine(to: CGPoint(x: ex - 30, y: bottom - 76))
            path.addLine(to: CGPoint(x: ex - 30, y: bottom - 118))
            path.addLine(to: CGPoint(x: ex - 22, y: bottom - 118))
            path.addLine(to: CGPoint(x: ex - 22, y: bottom - 144))
            path.addLine(to: CGPoint(x: ex - 13, y: bottom - 144))
            path.addLine(to: CGPoint(x: ex - 13, y: bottom - 166))
            path.addLine(to: CGPoint(x: ex - 7, y: bottom - 166))
            path.addLine(to: CGPoint(x: ex - 7, y: bottom - 178))
            path.addLine(to: CGPoint(x: ex - 2.5, y: bottom - 178))
            path.addLine(to: CGPoint(x: ex, y: bottom - 204)) // lightning spire
            path.addLine(to: CGPoint(x: ex + 2.5, y: bottom - 178))
            path.addLine(to: CGPoint(x: ex + 7, y: bottom - 178))
            path.addLine(to: CGPoint(x: ex + 7, y: bottom - 166))
            path.addLine(to: CGPoint(x: ex + 13, y: bottom - 166))
            path.addLine(to: CGPoint(x: ex + 13, y: bottom - 144))
            path.addLine(to: CGPoint(x: ex + 22, y: bottom - 144))
            path.addLine(to: CGPoint(x: ex + 22, y: bottom - 118))
            path.addLine(to: CGPoint(x: ex + 30, y: bottom - 118))
            path.addLine(to: CGPoint(x: ex + 30, y: bottom - 76))
            path.addLine(to: CGPoint(x: ex + 44, y: bottom - 76))

            // Right downtown silhouettes
            block(430, 34, 96)
            deco(468, 46, 84, 118, 12)
            block(518, 36, 78)
            block(558, 32, 102)
            block(592, 48, 86)
            path.addLine(to: CGPoint(x: sz.width, y: bottom))
            path.closeSubpath()

            // Warm golden backlit edge halo behind mid skyline
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -3), blur: 13, color: palette.skylineMidRim.withAlphaComponent(0.88).cgColor)
            cg.addPath(path)
            cg.setFillColor(palette.skylineMid.cgColor)
            cg.fillPath()
            cg.restoreGState()

            // Texture + subtle vertical light shading
            cg.saveGState()
            cg.addPath(path)
            cg.clip()
            applyPaperGrain(to: cg, rect: CGRect(origin: .zero, size: sz), strength: palette.grainStrength * 1.45)

            // Crisp die-cut golden lit ribs on Empire State Building facade
            cg.setFillColor(palette.windowLitGlow.withAlphaComponent(palette.isNight ? 0.34 : 0.16).cgColor)
            for col in -2...2 {
                let wx = ex + CGFloat(col) * 7 - 1.5
                cg.fill(CGRect(x: wx, y: bottom - 140, width: 3, height: 92))
            }
            // Faint warm backlit pinhole windows on nearby mid towers
            if palette.isNight {
                var rng = SeededRNG(seed: 0x314159_B1)
                let clusters: [(CGFloat, CGFloat, CGFloat)] = [
                    (8, 32, 82), (96, 30, 86), (144, 30, 74),
                    (436, 22, 88), (476, 30, 80), (564, 20, 94), (600, 32, 80)
                ]
                for (bx, bw, bh) in clusters {
                    var y = bottom - bh + 10
                    while y < bottom - 28 {
                        var x = bx
                        while x < bx + bw - 5 {
                            if rng.double(in: 0...1) > 0.62 {
                                cg.setFillColor(palette.windowLitCore.withAlphaComponent(CGFloat(0.28 + rng.double(in: 0...1) * 0.32)).cgColor)
                                cg.fill(CGRect(x: x, y: y, width: 3.5, height: 5))
                            }
                            x += 7.5
                        }
                        y += 10
                    }
                }
            }
            cg.restoreGState()

            // Crisp backlit top rim
            cg.saveGState()
            cg.setStrokeColor(palette.skylineMidRim.withAlphaComponent(0.68).cgColor)
            cg.setLineWidth(1.1)
            cg.addPath(path)
            cg.strokePath()
            cg.restoreGState()
        }
    }

    /// Near background rooftops layer (dark indigo silhouettes with warm glowing die-cut windows + tiny water towers).
    public func nearSkylineTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 640, height: 145)
        return cached(key: "skylineNear:\(palette.key)", size: size, opaque: false) { cg, sz in
            let bottom = sz.height
            let buildings: [(x: CGFloat, w: CGFloat, h: CGFloat, tower: Bool)] = [
                (0, 72, 74, false),
                (76, 62, 92, true),
                (142, 84, 62, false),
                (232, 68, 84, false),
                (306, 58, 56, false),
                (370, 90, 88, true),
                (466, 66, 68, false),
                (538, 102, 78, false)
            ]

            // Soft layer shadow separating near from mid
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: UIColor.black.withAlphaComponent(0.38).cgColor)
            cg.setFillColor(palette.skylineNear.cgColor)
            for b in buildings {
                cg.fill(CGRect(x: b.x, y: bottom - b.h, width: b.w, height: b.h))
                // Small parapet lip
                cg.fill(CGRect(x: b.x - 2, y: bottom - b.h - 4, width: b.w + 4, height: 5))
                if b.tower {
                    let tx = b.x + b.w * 0.62
                    let ty = bottom - b.h - 4
                    // Tiny silhouetted paper water tower
                    cg.setLineWidth(1.5)
                    cg.setStrokeColor(palette.skylineNear.cgColor)
                    cg.move(to: CGPoint(x: tx - 7, y: ty))
                    cg.addLine(to: CGPoint(x: tx - 4, y: ty - 14))
                    cg.move(to: CGPoint(x: tx + 7, y: ty))
                    cg.addLine(to: CGPoint(x: tx + 4, y: ty - 14))
                    cg.strokePath()
                    cg.fill(CGRect(x: tx - 8, y: ty - 27, width: 16, height: 13))
                    let roof = CGMutablePath()
                    roof.move(to: CGPoint(x: tx - 10, y: ty - 27))
                    roof.addLine(to: CGPoint(x: tx, y: ty - 35))
                    roof.addLine(to: CGPoint(x: tx + 10, y: ty - 27))
                    roof.closeSubpath()
                    cg.addPath(roof)
                    cg.fillPath()
                }
            }
            cg.restoreGState()

            // Glowing die-cut windows + subtle rim highlight
            var rng = SeededRNG(seed: 0x9E3779B9)
            for b in buildings {
                let topY = bottom - b.h
                // Thin rim highlight along parapet top
                cg.setFillColor(palette.skylineNearRim.withAlphaComponent(0.55).cgColor)
                cg.fill(CGRect(x: b.x - 2, y: topY - 4, width: b.w + 4, height: 1.5))

                // Warm die-cut window grid
                var wy = topY + 12
                while wy < bottom - 18 {
                    var wx = b.x + 11
                    while wx < b.x + b.w - 14 {
                        let lit = rng.double(in: 0...1) > (palette.isNight ? 0.56 : 0.72)
                        let wRect = CGRect(x: wx, y: wy, width: 8, height: 12)
                        if lit {
                            // Soft glow bleed
                            cg.setFillColor(palette.windowLitGlow.withAlphaComponent(palette.isNight ? 0.34 : 0.22).cgColor)
                            cg.fillRoundedRect(wRect.insetBy(dx: -2.5, dy: -2.5), cornerRadius: 2.5)
                            // Lit warm cream-amber opening
                            cg.setFillColor(palette.windowLitCore.withAlphaComponent(0.92).cgColor)
                            cg.fill(wRect)
                            // Subtle mullion bar
                            cg.setFillColor(palette.skylineNear.withAlphaComponent(0.5).cgColor)
                            cg.fill(CGRect(x: wx, y: wy + 5.5, width: 8, height: 1.0))
                        } else {
                            cg.setFillColor(palette.windowDim.withAlphaComponent(0.75).cgColor)
                            cg.fill(wRect)
                        }
                        wx += 16
                    }
                    wy += 22
                }
            }
        }
    }

    // MARK: - 4. Horizon Backlight & Shadow-Box Frame

    public func horizonBacklightTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 256, height: 160)
        return cached(key: "horizonGlow:\(palette.key)", size: size, opaque: false) { cg, sz in
            let center = CGPoint(x: sz.width * 0.5, y: sz.height * 0.72)
            let colors = [
                palette.horizonGlow.withAlphaComponent(palette.isNight ? 0.72 : 0.58).cgColor,
                palette.horizonGlowWarm.withAlphaComponent(palette.isNight ? 0.36 : 0.28).cgColor,
                UIColor.clear.cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.45, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 6, endCenter: center, endRadius: sz.width * 0.62, options: [.drawsAfterEndLocation])
            }
        }
    }

    /// Subtle dark shadow-box bezel framing the edges to sell "peering into a lit paper lightbox".
    public func shadowBoxFrameTexture(palette: LayerPalette, size: CGSize) -> SKTexture {
        let w = Int(max(320, size.width.rounded()))
        let h = Int(max(200, size.height.rounded()))
        let key = "frame:\(palette.key):\(w)x\(h)"
        return cached(key: key, size: CGSize(width: w, height: h), opaque: false) { cg, sz in
            let borderX: CGFloat = max(12, sz.width * 0.018)
            let borderY: CGFloat = max(10, sz.height * 0.024)
            let innerRect = CGRect(x: borderX, y: borderY, width: sz.width - borderX * 2, height: sz.height - borderY * 2)

            // Soft inner vignette inside the frame opening
            let center = CGPoint(x: sz.width * 0.5, y: sz.height * 0.5)
            let maxR = hypot(sz.width * 0.5, sz.height * 0.5)
            let vigColors = [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(0.08).cgColor,
                UIColor.black.withAlphaComponent(palette.isNight ? 0.34 : 0.20).cgColor
            ] as CFArray
            if let vig = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: vigColors, locations: [0.52, 0.80, 1.0]) {
                cg.drawRadialGradient(vig, startCenter: center, startRadius: 0, endCenter: center, endRadius: maxR, options: [.drawsAfterEndLocation])
            }

            // Inner soft shadow cast by the shadow-box cardboard frame
            cg.saveGState()
            let outer = CGMutablePath()
            outer.addRect(CGRect(origin: .zero, size: sz))
            outer.addRect(innerRect)
            cg.setShadow(offset: .zero, blur: 18, color: UIColor.black.withAlphaComponent(0.68).cgColor)
            cg.addPath(outer)
            cg.setFillColor(palette.frameColor.cgColor)
            cg.fillPath(using: .evenOdd)
            cg.restoreGState()

            // Crisp inner frame lip bevel line
            cg.setStrokeColor(palette.frameInnerEdge.withAlphaComponent(0.82).cgColor)
            cg.setLineWidth(1.5)
            cg.stroke(innerRect.insetBy(dx: 0.75, dy: 0.75))
        }
    }

    // MARK: - 5. Foreground Rooftop Cardstock Facade & Props

    /// Seamless matte fibrous cardstock facade with recessed glowing die-cut windows.
    public func rooftopFacadeTexture(palette: LayerPalette, width: CGFloat, height: CGFloat, seed: UInt64) -> SKTexture {
        let quantW = min(640, max(96, Int((width / 64).rounded()) * 64))
        let quantH = min(512, max(96, Int((height / 64).rounded()) * 64))
        let bucket = Int(seed % 3)
        let key = "facade:\(palette.key):\(quantW)x\(quantH):\(bucket)"
        return cached(key: key, size: CGSize(width: quantW, height: quantH), opaque: true) { cg, sz in
            let rect = CGRect(origin: .zero, size: sz)
            // Matte fibrous cardstock gradient (slightly deeper at bottom)
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    palette.facadeBase.cgColor,
                    palette.facadeDark.cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: sz.height), options: [])
            }
            applyPaperGrain(to: cg, rect: rect, strength: palette.grainStrength * 1.85)

            // Side vertical architectural pilasters
            cg.setFillColor(palette.facadeTrim.withAlphaComponent(0.58).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: 10, height: sz.height))
            cg.fill(CGRect(x: sz.width - 10, y: 0, width: 10, height: sz.height))

            // Recessed subtle horizontal molding bands
            let rowStep: CGFloat = 34
            var bandY: CGFloat = 20
            while bandY < sz.height - 16 {
                cg.setFillColor(palette.corniceShadow.withAlphaComponent(0.28).cgColor)
                cg.fill(CGRect(x: 0, y: bandY - 2, width: sz.width, height: 2))
                bandY += rowStep
            }

            // Recessed die-cut windows glowing warm amber/cream from behind!
            var rng = SeededRNG(seed: 0x12345678 ^ UInt64(bucket * 997))
            let winW: CGFloat = 16
            let winH: CGFloat = 22
            let colStep: CGFloat = 28
            let startX: CGFloat = 18
            let endX = sz.width - 18

            var wy: CGFloat = 26
            while wy + winH < sz.height - 8 {
                var wx = startX
                while wx + winW <= endX {
                    let wRect = CGRect(x: wx, y: wy, width: winW, height: winH)
                    let roll = rng.double(in: 0...1)
                    let isLit = roll > (palette.isNight ? 0.36 : 0.50)

                    // Outer recessed bevel / sill
                    cg.setFillColor(palette.facadeTrim.withAlphaComponent(0.65).cgColor)
                    cg.fill(CGRect(x: wx - 2, y: wy + winH, width: winW + 4, height: 3))
                    cg.setFillColor(palette.corniceShadow.withAlphaComponent(0.60).cgColor)
                    cg.fill(wRect.insetBy(dx: -1.5, dy: -1.5))

                    if isLit {
                        // Warm backlit bleed onto surrounding cardstock
                        cg.setFillColor(palette.windowLitGlow.withAlphaComponent(palette.isNight ? 0.30 : 0.16).cgColor)
                        cg.fillRoundedRect(wRect.insetBy(dx: -4, dy: -4), cornerRadius: 3)

                        // Inner glowing warm amber-to-cream gradient
                        cg.saveGState()
                        cg.addRect(wRect)
                        cg.clip()
                        if let wg = CGGradient(
                            colorsSpace: CGColorSpaceCreateDeviceRGB(),
                            colors: [
                                palette.windowLitEdge.cgColor,
                                palette.windowLitCore.cgColor,
                                palette.windowLitCore.cgColor
                            ] as CFArray,
                            locations: [0.0, 0.55, 1.0]
                        ) {
                            cg.drawLinearGradient(wg, start: CGPoint(x: wx, y: wy), end: CGPoint(x: wx, y: wy + winH), options: [])
                        }
                        cg.restoreGState()
                    } else {
                        cg.setFillColor(palette.windowDim.cgColor)
                        cg.fill(wRect)
                    }

                    // Crisp die-cut mullion crossbars
                    cg.setFillColor(palette.windowFrame.withAlphaComponent(0.75).cgColor)
                    cg.fill(CGRect(x: wx + winW * 0.5 - 0.8, y: wy, width: 1.6, height: winH))
                    cg.fill(CGRect(x: wx, y: wy + winH * 0.52 - 0.8, width: winW, height: 1.6))

                    wx += colStep
                }
                wy += rowStep
            }
        }
    }

    /// Crisp cream-lit folded roof cornice ledge with dentil molding band (walkable top surface!).
    public func roofCorniceTexture(palette: LayerPalette, width: CGFloat) -> SKTexture {
        let quantW = max(64, Int((width / 32).rounded()) * 32)
        let h: CGFloat = 20
        let key = "cornice:\(palette.key):\(quantW)"
        return cached(key: key, size: CGSize(width: CGFloat(quantW), height: h), opaque: false) { cg, sz in
            // Shadow cast underneath the projecting cornice ledge
            cg.setFillColor(palette.corniceShadow.withAlphaComponent(0.58).cgColor)
            cg.fill(CGRect(x: 0, y: 12, width: sz.width, height: 8))

            // Cream folded top parapet surface (high contrast readable play edge!)
            cg.setFillColor(palette.corniceTop.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: sz.width, height: 7))

            // Lower beveled lip
            cg.setFillColor(palette.corniceEdge.cgColor)
            cg.fill(CGRect(x: 0, y: 7, width: sz.width, height: 4))

            // Crisp sunlit/moonlit highlight on very top edge
            cg.setFillColor(UIColor.white.withAlphaComponent(0.65).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: sz.width, height: 1.5))

            // Classic dentil molding blocks along cornice underside
            var x: CGFloat = 4
            while x + 6 < sz.width {
                cg.setFillColor(palette.corniceEdge.withAlphaComponent(0.92).cgColor)
                cg.fill(CGRect(x: x, y: 11, width: 5, height: 4))
                cg.setFillColor(palette.corniceShadow.withAlphaComponent(0.55).cgColor)
                cg.fill(CGRect(x: x, y: 15, width: 5, height: 1.5))
                x += 9
            }
            applyPaperGrain(to: cg, rect: CGRect(x: 0, y: 0, width: sz.width, height: 12), strength: palette.grainStrength * 1.2)
        }
    }

    /// Sleek folded paper rooftop office pavilion / gazebo glowing warmly from inside (concept hero prop!).
    public func rooftopPavilionTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 112, height: 64)
        return cached(key: "pavilion:\(palette.key)", size: size, opaque: false) { cg, sz in
            let baseY = sz.height - 6
            let centerX = sz.width * 0.5

            // Soft warm amber light spill onto roof surface
            let spillColors = [
                palette.pavilionGlow.withAlphaComponent(0.52).cgColor,
                UIColor.clear.cgColor
            ] as CFArray
            if let spill = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: spillColors, locations: [0.0, 1.0]) {
                cg.drawRadialGradient(
                    spill,
                    startCenter: CGPoint(x: centerX, y: baseY - 12),
                    startRadius: 6,
                    endCenter: CGPoint(x: centerX, y: baseY - 4),
                    endRadius: 52,
                    options: []
                )
            }

            // Faceted glowing glass/paper walls (left, center, right panels)
            let bodyTop = baseY - 26
            let leftPanel = CGRect(x: centerX - 36, y: bodyTop, width: 22, height: 26)
            let midPanel = CGRect(x: centerX - 14, y: bodyTop, width: 28, height: 26)
            let rightPanel = CGRect(x: centerX + 14, y: bodyTop, width: 22, height: 26)

            for (i, panel) in [leftPanel, midPanel, rightPanel].enumerated() {
                cg.saveGState()
                cg.addRect(panel)
                cg.clip()
                let topCol = i == 1 ? palette.pavilionGlow : palette.pavilionGlow.blended(with: palette.pavilionCream, fraction: 0.35)
                let botCol = palette.windowLitCore
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [topCol.cgColor, botCol.cgColor] as CFArray, locations: [0.0, 1.0]) {
                    cg.drawLinearGradient(g, start: CGPoint(x: 0, y: bodyTop), end: CGPoint(x: 0, y: baseY), options: [])
                }
                cg.restoreGState()
                cg.setStrokeColor(palette.pavilionCream.cgColor)
                cg.setLineWidth(2.6)
                cg.stroke(panel)
            }

            // Folded octagonal cream paper roof with shadowed facets
            let apex = CGPoint(x: centerX, y: 12)
            let eaveLeft = CGPoint(x: centerX - 42, y: bodyTop + 1)
            let eaveMidL = CGPoint(x: centerX - 16, y: bodyTop + 3)
            let eaveMidR = CGPoint(x: centerX + 16, y: bodyTop + 3)
            let eaveRight = CGPoint(x: centerX + 42, y: bodyTop + 1)

            func tri(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ col: UIColor) {
                let p = CGMutablePath()
                p.move(to: a); p.addLine(to: b); p.addLine(to: c); p.closeSubpath()
                cg.addPath(p); cg.setFillColor(col.cgColor); cg.fillPath()
                cg.addPath(p); cg.setStrokeColor(palette.corniceShadow.withAlphaComponent(0.28).cgColor); cg.setLineWidth(0.9); cg.strokePath()
            }
            tri(apex, eaveLeft, eaveMidL, palette.pavilionCream.blended(with: .black, fraction: 0.14))
            tri(apex, eaveMidL, eaveMidR, palette.pavilionCream)
            tri(apex, eaveMidR, eaveRight, palette.pavilionCream.blended(with: .black, fraction: 0.22))

            // Tiny cupola cap
            cg.setFillColor(palette.corniceTop.cgColor)
            cg.fillEllipse(in: CGRect(x: centerX - 6, y: 9, width: 12, height: 6))

            // Crisp cream base plinth
            cg.setFillColor(palette.pavilionCream.cgColor)
            cg.fill(CGRect(x: centerX - 40, y: baseY - 2, width: 80, height: 4))
        }
    }

    /// Clean silhouetted paper water tower with conical roof & cross-braced stilts.
    public func waterTowerTexture(palette: LayerPalette) -> SKTexture {
        let size = CGSize(width: 58, height: 84)
        return cached(key: "waterTower:\(palette.key)", size: size, opaque: false) { cg, sz in
            let cx = sz.width * 0.5
            let baseY = sz.height - 4
            let deckY = baseY - 30
            let tankH: CGFloat = 28
            let tankTopY = deckY - tankH

            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 2, height: 3), blur: 6, color: UIColor.black.withAlphaComponent(0.32).cgColor)

            // Cross-braced stilts
            cg.setStrokeColor(palette.waterTowerDark.cgColor)
            cg.setLineWidth(3.0)
            cg.setLineCap(.round)
            let legs: [(CGFloat, CGFloat)] = [(cx - 17, cx - 12), (cx + 17, cx + 12), (cx - 5, cx - 4), (cx + 5, cx + 4)]
            for (bx, tx) in legs {
                cg.move(to: CGPoint(x: bx, y: baseY))
                cg.addLine(to: CGPoint(x: tx, y: deckY))
            }
            cg.strokePath()
            // Diagonal X-brace
            cg.setLineWidth(1.8)
            cg.move(to: CGPoint(x: cx - 15, y: baseY - 4))
            cg.addLine(to: CGPoint(x: cx + 13, y: deckY + 4))
            cg.move(to: CGPoint(x: cx + 15, y: baseY - 4))
            cg.addLine(to: CGPoint(x: cx - 13, y: deckY + 4))
            cg.strokePath()

            // Deck platform
            cg.setFillColor(palette.waterTowerDark.cgColor)
            cg.fill(CGRect(x: cx - 21, y: deckY - 3, width: 42, height: 5))

            // Cylindrical wooden cardstock tank body
            let tankRect = CGRect(x: cx - 17, y: tankTopY, width: 34, height: tankH)
            cg.saveGState()
            cg.addRect(tankRect)
            cg.clip()
            if let tg = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    palette.waterTowerDark.cgColor,
                    palette.waterTowerWood.cgColor,
                    palette.waterTowerDark.cgColor
                ] as CFArray,
                locations: [0.0, 0.35, 1.0]
            ) {
                cg.drawLinearGradient(tg, start: CGPoint(x: tankRect.minX, y: 0), end: CGPoint(x: tankRect.maxX, y: 0), options: [])
            }
            applyPaperGrain(to: cg, rect: tankRect, strength: 0.14)
            // Tank horizontal hoops
            cg.setFillColor(palette.waterTowerDark.withAlphaComponent(0.7).cgColor)
            cg.fill(CGRect(x: tankRect.minX, y: tankTopY + 7, width: tankRect.width, height: 1.5))
            cg.fill(CGRect(x: tankRect.minX, y: tankTopY + 18, width: tankRect.width, height: 1.5))
            cg.restoreGState()

            // Conical folded paper roof
            let roofPath = CGMutablePath()
            roofPath.move(to: CGPoint(x: cx - 21, y: tankTopY))
            roofPath.addLine(to: CGPoint(x: cx, y: tankTopY - 15))
            roofPath.addLine(to: CGPoint(x: cx + 21, y: tankTopY))
            roofPath.closeSubpath()
            cg.addPath(roofPath)
            cg.setFillColor(palette.waterTowerWood.cgColor)
            cg.fillPath()
            // Shadowed right cone facet
            let rightCone = CGMutablePath()
            rightCone.move(to: CGPoint(x: cx, y: tankTopY - 15))
            rightCone.addLine(to: CGPoint(x: cx + 21, y: tankTopY))
            rightCone.addLine(to: CGPoint(x: cx + 2, y: tankTopY))
            rightCone.closeSubpath()
            cg.addPath(rightCone)
            cg.setFillColor(palette.waterTowerDark.withAlphaComponent(0.42).cgColor)
            cg.fillPath()

            cg.restoreGState()
        }
    }

    /// Glowing warm-gold die-cut paper coffee cup collectible with curling steam wisps!
    public func coffeeCupTexture() -> SKTexture {
        let size = CGSize(width: 64, height: 64)
        return cached(key: "collectible:coffeeCup", size: size, opaque: false) { cg, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.56

            // Soft golden outer halo
            let haloColors = [
                UIColor(hex: 0xFFE38C, alpha: 0.85).cgColor,
                UIColor(hex: 0xF5B54D, alpha: 0.36).cgColor,
                UIColor.clear.cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: haloColors, locations: [0.0, 0.5, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: cy), startRadius: 4, endCenter: CGPoint(x: cx, y: cy), endRadius: 30, options: [])
            }

            // Little sparkle stars around cup
            cg.setFillColor(UIColor(hex: 0xFFF7D6).cgColor)
            for (sx, sy, sr) in [(cx - 19, cy - 10, CGFloat(3.5)), (cx + 18, cy - 12, 3.0), (cx + 17, cy + 8, 2.2)] {
                let sp = CGMutablePath()
                sp.move(to: CGPoint(x: sx, y: sy - sr))
                sp.addLine(to: CGPoint(x: sx + sr * 0.3, y: sy - sr * 0.3))
                sp.addLine(to: CGPoint(x: sx + sr, y: sy))
                sp.addLine(to: CGPoint(x: sx + sr * 0.3, y: sy + sr * 0.3))
                sp.addLine(to: CGPoint(x: sx, y: sy + sr))
                sp.addLine(to: CGPoint(x: sx - sr * 0.3, y: sy + sr * 0.3))
                sp.addLine(to: CGPoint(x: sx - sr, y: sy))
                sp.addLine(to: CGPoint(x: sx - sr * 0.3, y: sy - sr * 0.3))
                sp.closeSubpath()
                cg.addPath(sp)
                cg.fillPath()
            }

            // Curling steam wisps
            cg.setStrokeColor(UIColor(hex: 0xFFF3CA, alpha: 0.92).cgColor)
            cg.setLineWidth(2.2)
            cg.setLineCap(.round)
            for dx in [-6.0, 0.0, 6.0] {
                let sx = cx + CGFloat(dx)
                cg.move(to: CGPoint(x: sx, y: cy - 10))
                cg.addCurve(
                    to: CGPoint(x: sx + 1, y: cy - 23),
                    control1: CGPoint(x: sx - 4, y: cy - 15),
                    control2: CGPoint(x: sx + 4, y: cy - 18)
                )
            }
            cg.strokePath()

            // Cup handle
            cg.setStrokeColor(UIColor(hex: 0xFFF2C6).cgColor)
            cg.setLineWidth(3.2)
            cg.addArc(center: CGPoint(x: cx + 10, y: cy - 1), radius: 6.5, startAngle: -.pi * 0.5, endAngle: .pi * 0.5, clockwise: false)
            cg.strokePath()

            // Die-cut paper cup body
            let cup = CGMutablePath()
            cup.move(to: CGPoint(x: cx - 12, y: cy - 8))
            cup.addLine(to: CGPoint(x: cx + 12, y: cy - 8))
            cup.addCurve(to: CGPoint(x: cx + 7, y: cy + 12), control1: CGPoint(x: cx + 12, y: cy + 4), control2: CGPoint(x: cx + 10, y: cy + 10))
            cup.addLine(to: CGPoint(x: cx - 7, y: cy + 12))
            cup.addCurve(to: CGPoint(x: cx - 12, y: cy - 8), control1: CGPoint(x: cx - 10, y: cy + 10), control2: CGPoint(x: cx - 12, y: cy + 4))
            cup.closeSubpath()

            cg.saveGState()
            cg.addPath(cup)
            cg.clip()
            if let cgGrad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor(hex: 0xFFF8D6).cgColor,
                    UIColor(hex: 0xF5B952).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(cgGrad, start: CGPoint(x: cx - 10, y: cy - 8), end: CGPoint(x: cx + 10, y: cy + 12), options: [])
            }
            cg.restoreGState()

            cg.setStrokeColor(UIColor(hex: 0xFFFDF2).cgColor)
            cg.setLineWidth(1.8)
            cg.addPath(cup)
            cg.strokePath()

            // Rim ellipse
            cg.setFillColor(UIColor(hex: 0x9C6B32).cgColor)
            cg.fillEllipse(in: CGRect(x: cx - 11.5, y: cy - 10.5, width: 23, height: 5))
            cg.setStrokeColor(UIColor(hex: 0xFFFDF2).cgColor)
            cg.setLineWidth(1.5)
            cg.strokeEllipse(in: CGRect(x: cx - 11.5, y: cy - 10.5, width: 23, height: 5))
        }
    }

    // MARK: - 6. Runner Die-Cut Paper Silhouette Frames (38-frame cycle)

    /// Crisp cream-and-cyan accented die-cut paper runner with subtle glowing rim edge.
    /// Rendered smoothly at 90×90 (for 30×30 world size with `.linear` filtering).
    public func playerPaperFrames(stage: Int = 0) -> [SKTexture] {
        let cacheKey = "playerPaper:\(stage)"
        if let first = textureCache["\(cacheKey):0"] {
            return (0..<38).compactMap { textureCache["\(cacheKey):\($0)"] }
        }
        var frames: [SKTexture] = []
        let size = CGSize(width: 90, height: 90)
        for i in 0..<38 {
            let tex = cached(key: "\(cacheKey):\(i)", size: size, opaque: false) { cg, sz in
                drawPaperRunnerFrame(cg: cg, size: sz, index: i, stage: stage)
            }
            frames.append(tex)
        }
        return frames
    }

    private func drawPaperRunnerFrame(cg: CGContext, size: CGSize, index: Int, stage: Int) {
        // Compute pose parameters matching Verge's 38-frame sheet:
        // 0...15 run, 16...19 jump, 20...26 fall, 27...37 stumble (28 = slide)
        let hipY: CGFloat
        let lean: CGFloat
        let frontLegA: CGFloat
        let frontKneeA: CGFloat
        let backLegA: CGFloat
        let backKneeA: CGFloat
        let frontArmA: CGFloat
        let backArmA: CGFloat
        let tieSwing: CGFloat

        if index <= 15 {
            let phase = (CGFloat(index) / 16.0) * .pi * 2
            let stride = sin(phase)
            hipY = 50 - abs(cos(phase)) * 4.5
            lean = 0.28
            frontLegA = stride * 0.92
            frontKneeA = max(0.15, -stride * 0.95 + 0.35)
            backLegA = -stride * 0.92
            backKneeA = max(0.15, stride * 0.95 + 0.35)
            frontArmA = -stride * 0.88
            backArmA = stride * 0.88
            tieSwing = -0.35 - abs(stride) * 0.25
        } else if index <= 19 {
            let t = CGFloat(index - 16) / 3.0
            hipY = 44 - t * 4
            lean = 0.30
            frontLegA = 0.95
            frontKneeA = 0.72
            backLegA = -0.82
            backKneeA = 0.45
            frontArmA = -1.10
            backArmA = 0.85
            tieSwing = -0.62
        } else if index <= 26 {
            let t = CGFloat(index - 20) / 6.0
            hipY = 47 + sin(t * .pi) * 2
            lean = 0.14
            frontLegA = 0.55 - t * 0.15
            frontKneeA = 0.65
            backLegA = -0.58 + t * 0.15
            backKneeA = 0.52
            frontArmA = -0.85
            backArmA = -0.45
            tieSwing = -0.78
        } else if index == 28 {
            // Slide pose
            hipY = 58
            lean = -0.55
            frontLegA = 1.28
            frontKneeA = 0.12
            backLegA = 0.92
            backKneeA = 0.85
            frontArmA = -0.45
            backArmA = 0.90
            tieSwing = -0.20
        } else {
            // Stumble / recover
            let phase = CGFloat(index - 27) * 0.6
            hipY = 51 + sin(phase) * 2
            lean = 0.42
            frontLegA = 0.55 + sin(phase) * 0.3
            frontKneeA = 0.50
            backLegA = -0.55 - sin(phase) * 0.3
            backKneeA = 0.60
            frontArmA = 0.35
            backArmA = -0.65
            tieSwing = -0.50
        }

        let cream = UIColor(hex: 0xFBF4E3)
        let shirtShadow = UIColor(hex: 0xE6DAC2)
        let pants = UIColor(hex: 0x6AA8BC) // Signature cyan-teal paper accent from concept!
        let pantsDark = UIColor(hex: 0x4E869A)
        let hair = UIColor(hex: 0x294459)
        let skin = UIColor(hex: 0xF4DEC2)
        let shoe = UIColor(hex: 0x253B4E)
        let rimColor = UIColor(hex: 0xFFE9AE, alpha: 0.92)

        // Subtle glowing backlit rim halo around entire silhouette
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: 6.5, color: rimColor.cgColor)
        cg.beginTransparencyLayer(auxiliaryInfo: nil)

        let hip = CGPoint(x: 44, y: hipY)
        let torsoLen: CGFloat = 22
        let shoulder = CGPoint(x: hip.x + sin(lean) * torsoLen, y: hip.y - cos(lean) * torsoLen)
        let headCenter = CGPoint(x: shoulder.x + sin(lean) * 9, y: shoulder.y - cos(lean) * 9.5)

        func drawLimb(start: CGPoint, angle1: CGFloat, len1: CGFloat, bend2: CGFloat, len2: CGFloat, width: CGFloat, color: UIColor, footColor: UIColor? = nil) {
            let mid = CGPoint(x: start.x + sin(angle1) * len1, y: start.y + cos(angle1) * len1)
            let end = CGPoint(x: mid.x + sin(angle1 - bend2) * len2, y: mid.y + cos(angle1 - bend2) * len2)
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(width)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.move(to: start)
            cg.addLine(to: mid)
            cg.addLine(to: end)
            cg.strokePath()
            if let footColor {
                cg.setStrokeColor(footColor.cgColor)
                cg.setLineWidth(width * 0.85)
                cg.move(to: end)
                cg.addLine(to: CGPoint(x: end.x + 6.5, y: end.y + 1.5))
                cg.strokePath()
            }
        }

        // Back arm & back leg
        drawLimb(start: shoulder, angle1: backArmA, len1: 11, bend2: -0.75, len2: 10, width: 5.8, color: shirtShadow)
        drawLimb(start: hip, angle1: backLegA, len1: 15, bend2: backKneeA, len2: 14, width: 7.4, color: pantsDark, footColor: shoe)

        // Fluttering paper tie
        if stage <= 3 {
            let tie = CGMutablePath()
            tie.move(to: CGPoint(x: shoulder.x + 1, y: shoulder.y + 2))
            tie.addLine(to: CGPoint(x: shoulder.x - 16 + tieSwing * 6, y: shoulder.y - 2 - tieSwing * 8))
            tie.addLine(to: CGPoint(x: shoulder.x - 21 + tieSwing * 6, y: shoulder.y + 1 - tieSwing * 8))
            tie.addLine(to: CGPoint(x: shoulder.x - 14 + tieSwing * 5, y: shoulder.y + 4 - tieSwing * 7))
            tie.closeSubpath()
            cg.addPath(tie)
            cg.setFillColor(pants.cgColor)
            cg.fillPath()
        }

        // Crisp folded cream torso shirt
        cg.saveGState()
        cg.translateBy(x: hip.x, y: hip.y)
        cg.rotate(by: lean)
        let torsoRect = CGRect(x: -7.5, y: -torsoLen - 2, width: 15, height: torsoLen + 4)
        let torsoPath = UIBezierPath(roundedRect: torsoRect, cornerRadius: 4.5)
        cg.addPath(torsoPath.cgPath)
        cg.setFillColor(cream.cgColor)
        cg.fillPath()
        // Subtle fold crease shadow along chest
        cg.setStrokeColor(pants.withAlphaComponent(0.35).cgColor)
        cg.setLineWidth(1.2)
        cg.move(to: CGPoint(x: 1, y: -torsoLen + 2))
        cg.addLine(to: CGPoint(x: 1, y: -2))
        cg.strokePath()
        cg.restoreGState()

        // Front leg
        drawLimb(start: hip, angle1: frontLegA, len1: 15, bend2: frontKneeA, len2: 14, width: 7.8, color: pants, footColor: shoe)

        // Head (crisp profile cutout)
        cg.setFillColor(skin.cgColor)
        cg.fillEllipse(in: CGRect(x: headCenter.x - 7, y: headCenter.y - 7.5, width: 14, height: 15))
        // Styled dark-teal swept hair cutout
        let hairPath = CGMutablePath()
        hairPath.move(to: CGPoint(x: headCenter.x - 8, y: headCenter.y + 2))
        hairPath.addCurve(
            to: CGPoint(x: headCenter.x + 6, y: headCenter.y - 5),
            control1: CGPoint(x: headCenter.x - 9, y: headCenter.y - 10),
            control2: CGPoint(x: headCenter.x + 4, y: headCenter.y - 12)
        )
        hairPath.addLine(to: CGPoint(x: headCenter.x + 2, y: headCenter.y - 3))
        hairPath.addLine(to: CGPoint(x: headCenter.x - 4, y: headCenter.y - 1))
        hairPath.closeSubpath()
        cg.addPath(hairPath)
        cg.setFillColor(hair.cgColor)
        cg.fillPath()

        // Front arm + hand
        drawLimb(start: shoulder, angle1: frontArmA, len1: 11, bend2: -0.85, len2: 10, width: 6.2, color: cream)

        cg.endTransparencyLayer()
        cg.restoreGState()
    }
}

// MARK: - Helpers

private extension CGContext {
    func fillRoundedRect(_ rect: CGRect, cornerRadius: CGFloat) {
        addPath(CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
        fillPath()
    }
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }

    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        let f = max(0, min(1, fraction))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * f,
            green: g1 + (g2 - g1) * f,
            blue: b1 + (b2 - b1) * f,
            alpha: a1 + (a2 - a1) * f
        )
    }
}
