import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Handcrafted **Option 1: Pop-Up Book Papercraft Diorama** CoreGraphics rendering engine.
///
/// Generates and caches smooth anti-aliased `.linear`-filtered `SKTexture`s with matte fibrous
/// cardstock grain, pale top-lit cut rims, and soft warm amber directional drop shadows.
/// Zero pixel-art bricks, zero glossy specular, 60fps texture-cached for native SpriteKit.
@MainActor
public enum DioramaPapercraftArt {
    // MARK: - Warm Afternoon Diorama Palette

    public enum Palette {
        // Sky cardstock sheets (back → front)
        public static let skyIvory = UIColor(hex: 0xEFE7D6)
        public static let skyPaleBlue = UIColor(hex: 0xC6D5DC)
        public static let skyMist = UIColor(hex: 0xDAE3E2)
        public static let sunGold = UIColor(hex: 0xEFCC68)
        public static let cloudCream = UIColor(hex: 0xF5EFE2)

        // 4 parallel skyline cardstock sheets (far → near)
        public static let skylineFarCream = UIColor(hex: 0xEAE0CB)
        public static let skylineMistBlue = UIColor(hex: 0xC1D1D6)
        public static let skylineBlueGrey = UIColor(hex: 0x8EA4AE)
        public static let skylineSlateNear = UIColor(hex: 0x5E7585)

        // Foreground 2.5D rooftop cardstock
        public static let facadeTerracotta = UIColor(hex: 0xB36C57)
        public static let facadeTerracottaAlt = UIColor(hex: 0xA45E4A)
        public static let facadeDustyBrick = UIColor(hex: 0x9C6253)
        public static let facadeWarmOchre = UIColor(hex: 0xBD7E60)
        public static let roofDeckTan = UIColor(hex: 0xD9C6A5)
        public static let roofDeckShade = UIColor(hex: 0xC8B28E)
        public static let corniceCream = UIColor(hex: 0xE6D6BA)
        public static let corniceSide = UIColor(hex: 0xC9B390)
        public static let quoinCream = UIColor(hex: 0xDECBA9)
        public static let windowBackCream = UIColor(hex: 0xEFE3CB)
        public static let windowBackTint = UIColor(hex: 0xD9DCD6)
        public static let windowFrameCream = UIColor(hex: 0xE5D5B8)

        // Props
        public static let pavilionTeal = UIColor(hex: 0x5A8692)
        public static let pavilionRoof = UIColor(hex: 0x82A9B2)
        public static let pavilionGlass = UIColor(hex: 0xDAE6E2)
        public static let waterTowerTan = UIColor(hex: 0xCBB088)
        public static let waterTowerBand = UIColor(hex: 0x7A5E42)
        public static let treeOliveDark = UIColor(hex: 0x5D7648)
        public static let treeSageMid = UIColor(hex: 0x75905B)
        public static let treeSageLight = UIColor(hex: 0x8FA96D)
        public static let treeTrunk = UIColor(hex: 0x856044)
        public static let ventGrey = UIColor(hex: 0xB9B2A6)
        public static let ventDark = UIColor(hex: 0x8F877B)

        // Paper craft light & shadow
        public static let warmShadow = UIColor(red: 0.42, green: 0.28, blue: 0.16, alpha: 0.36)
        public static let warmShadowSoft = UIColor(red: 0.46, green: 0.31, blue: 0.18, alpha: 0.24)
        public static let warmShadowDeep = UIColor(red: 0.34, green: 0.22, blue: 0.13, alpha: 0.46)
        public static let paleLitRim = UIColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 0.65)
        public static let cutEdgeInk = UIColor(red: 0.24, green: 0.18, blue: 0.14, alpha: 0.42)
        public static let cardThickness = UIColor(red: 0.94, green: 0.90, blue: 0.82, alpha: 1.0)
    }

    // MARK: - Caches

    private static var cachedGrainImage: CGImage?
    private static var skylineCache: [String: SKTexture] = [:]
    private static var facadeCache: [String: SKTexture] = [:]
    private static var propCache: [String: SKTexture] = [:]
    private static var sunTextureCache: SKTexture?
    private static var cloudTexturesCache: [SKTexture]?
    private static var shadowBlobCache: SKTexture?
    private static var coffeeCutoutCache: SKTexture?

    public static func clearCaches() {
        skylineCache.removeAll()
        facadeCache.removeAll()
        propCache.removeAll()
        sunTextureCache = nil
        cloudTexturesCache = nil
        shadowBlobCache = nil
        coffeeCutoutCache = nil
    }

    // MARK: - Deterministic Matte Paper Fiber Grain

    public static func paperGrainImage() -> CGImage {
        if let cached = cachedGrainImage { return cached }
        let size = 256
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            fatalError("Failed to create paper grain context")
        }

        // Neutral transparent mid-base so grain works cleanly on any cardstock hue.
        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

        var seed: UInt64 = 0x51A7_E9C3_4B2F_019D
        func nextRand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }

        // Subtle organic cellulose mottling (ultra-soft so it reads as cotton cardstock, never spots).
        for _ in 0..<180 {
            let x = nextRand() * CGFloat(size)
            let y = nextRand() * CGFloat(size)
            let r = 6 + nextRand() * 16
            let light = nextRand() > 0.48
            let alpha = 0.008 + nextRand() * 0.012
            ctx.setFillColor((light ? UIColor(white: 1.0, alpha: alpha) : UIColor(red: 0.38, green: 0.28, blue: 0.19, alpha: alpha)).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }

        // Fine matte pulp flecks.
        for _ in 0..<1600 {
            let x = nextRand() * CGFloat(size)
            let y = nextRand() * CGFloat(size)
            let w = 0.7 + nextRand() * 1.1
            let h = 0.7 + nextRand() * 1.0
            let warmDark = nextRand() > 0.42
            let alpha = 0.028 + nextRand() * 0.042
            ctx.setFillColor((warmDark
                ? UIColor(red: 0.35, green: 0.26, blue: 0.18, alpha: alpha)
                : UIColor(red: 1.0, green: 0.98, blue: 0.93, alpha: alpha)).cgColor)
            ctx.fill(CGRect(x: x, y: y, width: w, height: h))
        }

        // Short curved cotton/paper fibers (delicate & authentic).
        ctx.setLineCap(.round)
        for _ in 0..<240 {
            let x = nextRand() * CGFloat(size)
            let y = nextRand() * CGFloat(size)
            let angle = nextRand() * .pi * 2
            let len = 4 + nextRand() * 9
            let bend = (nextRand() - 0.5) * 3.5
            let ex = x + cos(angle) * len
            let ey = y + sin(angle) * len
            let cx = (x + ex) * 0.5 - sin(angle) * bend
            let cy = (y + ey) * 0.5 + cos(angle) * bend
            let isLight = nextRand() > 0.5
            ctx.setStrokeColor((isLight
                ? UIColor(red: 1.0, green: 0.98, blue: 0.92, alpha: 0.045 + nextRand() * 0.04)
                : UIColor(red: 0.36, green: 0.25, blue: 0.17, alpha: 0.035 + nextRand() * 0.035)).cgColor)
            ctx.setLineWidth(0.45 + nextRand() * 0.35)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x, y: y))
            ctx.addQuadCurve(to: CGPoint(x: ex, y: ey), control: CGPoint(x: cx, y: cy))
            ctx.strokePath()
        }

        guard let img = ctx.makeImage() else {
            fatalError("Failed to bake paper grain CGImage")
        }
        cachedGrainImage = img
        return img
    }

    public static func overlayPaperGrain(in ctx: CGContext, rect: CGRect, alpha: CGFloat = 0.85) {
        let grain = paperGrainImage()
        let tileRect = CGRect(x: rect.minX, y: rect.minY, width: CGFloat(grain.width), height: CGFloat(grain.height))
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.setAlpha(alpha)
        ctx.draw(grain, in: tileRect, byTiling: true)
        ctx.restoreGState()
    }

    public static func renderTexture(size: CGSize, scale: CGFloat = 2.0, draw: (CGContext, CGSize) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            draw(renderer.cgContext, size)
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    // MARK: - Sun, Clouds & Contact Shadow

    public static func sunTexture() -> SKTexture {
        if let cached = sunTextureCache { return cached }
        let tex = renderTexture(size: CGSize(width: 112, height: 112), scale: 2.0) { ctx, size in
            let rect = CGRect(x: 16, y: 16, width: size.width - 32, height: size.height - 32)
            // Soft warm amber shadow behind sun disc
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 3, height: 4), blur: 6, color: Palette.warmShadowSoft.cgColor)
            ctx.setFillColor(Palette.sunGold.cgColor)
            ctx.fillEllipse(in: rect)
            ctx.restoreGState()

            // Clip & apply paper fiber grain + subtle top-left lit gradient
            ctx.saveGState()
            ctx.addEllipse(in: rect)
            ctx.clip()
            overlayPaperGrain(in: ctx, rect: rect, alpha: 0.75)
            ctx.setStrokeColor(UIColor(red: 1.0, green: 0.96, blue: 0.80, alpha: 0.65).cgColor)
            ctx.setLineWidth(2.2)
            ctx.strokeEllipse(in: rect.insetBy(dx: 1, dy: 1))
            ctx.restoreGState()

            // Crisp delicate cut edge
            ctx.setStrokeColor(UIColor(red: 0.66, green: 0.49, blue: 0.22, alpha: 0.28).cgColor)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: rect)
        }
        sunTextureCache = tex
        return tex
    }

    public static func cloudTextures() -> [SKTexture] {
        if let cached = cloudTexturesCache { return cached }
        let shapes: [(size: CGSize, lobes: [(CGFloat, CGFloat, CGFloat)])] = [
            (CGSize(width: 132, height: 56), [(36, 30, 18), (60, 24, 21), (86, 29, 17), (104, 34, 12)]),
            (CGSize(width: 108, height: 48), [(28, 27, 15), (50, 21, 18), (74, 26, 15), (90, 30, 11)]),
            (CGSize(width: 88, height: 42), [(26, 23, 13), (44, 18, 16), (63, 23, 13)])
        ]
        let textures = shapes.map { shape in
            renderTexture(size: shape.size, scale: 2.0) { ctx, size in
                let path = CGMutablePath()
                let baseY = size.height - 14
                for lobe in shape.lobes {
                    path.addEllipse(in: CGRect(x: lobe.0 - lobe.2, y: lobe.1 - lobe.2, width: lobe.2 * 2, height: lobe.2 * 2))
                }
                path.addRoundedRect(in: CGRect(x: shape.lobes.first!.0 - 4, y: baseY - 12, width: shape.lobes.last!.0 - shape.lobes.first!.0 + 8, height: 14), cornerWidth: 6, cornerHeight: 6)

                // Soft warm amber shadow cast behind cutout
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 2.5, height: 4.0), blur: 4.5, color: Palette.warmShadow.cgColor)
                ctx.setFillColor(Palette.cloudCream.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                ctx.restoreGState()

                // Paper texture clipped to cloud silhouette
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                overlayPaperGrain(in: ctx, rect: CGRect(origin: .zero, size: size), alpha: 0.65)
                // Subtle warm bottom shading for paper thickness
                let shade = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [
                        UIColor(red: 1.0, green: 0.99, blue: 0.95, alpha: 0.28).cgColor,
                        UIColor(red: 0.72, green: 0.64, blue: 0.52, alpha: 0.14).cgColor
                    ] as CFArray,
                    locations: [0.0, 1.0]
                )
                if let shade {
                    ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: 6), end: CGPoint(x: 0, y: baseY + 2), options: [])
                }
                ctx.restoreGState()
            }
        }
        cloudTexturesCache = textures
        return textures
    }

    /// Soft warm amber elliptical contact shadow cast beneath standing cutouts & props.
    public static func contactShadowTexture() -> SKTexture {
        if let cached = shadowBlobCache { return cached }
        let tex = renderTexture(size: CGSize(width: 64, height: 18), scale: 2.0) { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let colors = [
                UIColor(red: 0.36, green: 0.23, blue: 0.13, alpha: 0.42).cgColor,
                UIColor(red: 0.44, green: 0.29, blue: 0.16, alpha: 0.18).cgColor,
                UIColor(red: 0.48, green: 0.32, blue: 0.18, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.52, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: size.width * 0.5, y: size.height * 0.5)
                ctx.scaleBy(x: 1.0, y: size.height / size.width)
                ctx.drawRadialGradient(
                    grad,
                    startCenter: .zero, startRadius: 0,
                    endCenter: .zero, endRadius: size.width * 0.48,
                    options: []
                )
                ctx.restoreGState()
            }
            _ = rect
        }
        shadowBlobCache = tex
        return tex
    }

    // MARK: - 4 Parallel Paper-Cut Skyline Sheets

    /// Generates a seamless 960pt-wide anti-aliased paper-cut skyline sheet for layer `0...3`
    /// (`0` = far cream, `1` = pale mist-blue, `2` = muted blue-grey, `3` = dusty slate-blue hero sheet).
    public static func skylineSheetTexture(
        layer: Int,
        city: GameCity,
        baseColor: UIColor,
        rimColor: UIColor
    ) -> SKTexture {
        let key = "sky:\(layer):\(city.rawValue):\(hexKey(baseColor))"
        if let cached = skylineCache[key] { return cached }

        let width: CGFloat = 960
        let height: CGFloat = 220
        let tex = renderTexture(size: CGSize(width: width, height: height), scale: 1.0) { ctx, size in
            let w = size.width
            let h = size.height
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: h))

            let cityCode = city.rawValue.utf8.reduce(UInt64(0)) { ($0 &* 31) &+ UInt64($1) }
            let seedVal: UInt64 = 0x9100 &+ UInt64(layer * 1337) &+ (cityCode % 997)
            var rng = Seeded(seed: seedVal)
            let minTowerW: CGFloat = layer == 0 ? 54 : (layer == 1 ? 42 : (layer == 2 ? 34 : 28))
            let maxTowerW: CGFloat = layer == 0 ? 96 : (layer == 1 ? 82 : (layer == 2 ? 68 : 58))
            let baseMinH: CGFloat = layer == 0 ? 115 : (layer == 1 ? 92 : (layer == 2 ? 68 : 52))
            let baseMaxH: CGFloat = layer == 0 ? 168 : (layer == 1 ? 148 : (layer == 2 ? 128 : 110))

            var x: CGFloat = 0
            var empirePlaced = false
            var chryslerPlaced = false
            var libertyPlaced = false

            while x < w - 1 {
                // Hero NY landmarks on the near dusty slate-blue sheet (layer 3)
                if layer == 3 && !empirePlaced && x > 140 && x < 240 {
                    empirePlaced = true
                    appendEmpireState(to: path, startX: x, bottomY: h, height: 184)
                    x += 62
                    continue
                }
                if layer == 3 && !chryslerPlaced && x > 320 && x < 420 {
                    chryslerPlaced = true
                    appendChrysler(to: path, startX: x, bottomY: h, height: 150)
                    x += 48
                    continue
                }
                if layer == 3 && !libertyPlaced && x > 660 && x < 760 {
                    libertyPlaced = true
                    appendStatueOfLiberty(to: path, startX: x, bottomY: h, height: 154)
                    x += 58
                    continue
                }

                // Small gap between some skyline clusters for layered depth peeking through
                if rng.next() < (layer == 3 ? 0.16 : 0.10) && x > 20 && x < w - 60 {
                    let gapW = 14 + rng.next() * 24
                    let gapTop = h - (22 + rng.next() * 18)
                    path.addLine(to: CGPoint(x: x, y: gapTop))
                    path.addLine(to: CGPoint(x: min(w, x + gapW), y: gapTop))
                    x += gapW
                    continue
                }

                let tw = min(w - x, minTowerW + rng.next() * (maxTowerW - minTowerW))
                let th = baseMinH + rng.next() * (baseMaxH - baseMinH)
                let topY = h - th

                let styleRoll = rng.next()
                if styleRoll < 0.24 && tw >= 32 {
                    // Stepped Art Deco setback tower
                    let stepW = tw * 0.22
                    let stepH: CGFloat = 14 + rng.next() * 12
                    path.addLine(to: CGPoint(x: x, y: topY + stepH))
                    path.addLine(to: CGPoint(x: x + stepW, y: topY + stepH))
                    path.addLine(to: CGPoint(x: x + stepW, y: topY))
                    path.addLine(to: CGPoint(x: x + tw - stepW, y: topY))
                    path.addLine(to: CGPoint(x: x + tw - stepW, y: topY + stepH))
                    path.addLine(to: CGPoint(x: x + tw, y: topY + stepH))
                } else if styleRoll < 0.36 && tw >= 28 {
                    // Sloped modern roof
                    path.addLine(to: CGPoint(x: x, y: topY + 12))
                    path.addLine(to: CGPoint(x: x + tw, y: topY))
                } else if styleRoll < 0.48 && tw >= 36 {
                    // Classic spire peak
                    path.addLine(to: CGPoint(x: x, y: topY + 16))
                    path.addLine(to: CGPoint(x: x + tw * 0.35, y: topY + 16))
                    path.addLine(to: CGPoint(x: x + tw * 0.5, y: topY - 12))
                    path.addLine(to: CGPoint(x: x + tw * 0.65, y: topY + 16))
                    path.addLine(to: CGPoint(x: x + tw, y: topY + 16))
                } else {
                    // Crisp flat-top cardstock building
                    path.addLine(to: CGPoint(x: x, y: topY))
                    path.addLine(to: CGPoint(x: x + tw, y: topY))
                }

                x += tw
            }
            path.addLine(to: CGPoint(x: w, y: h))
            path.closeSubpath()

            // Warm amber directional shadow cast backward onto the layer behind
            ctx.saveGState()
            let shadowBlur: CGFloat = layer == 0 ? 4 : (layer == 1 ? 6 : 8)
            ctx.setShadow(
                offset: CGSize(width: -3.5, height: -4.5),
                blur: shadowBlur,
                color: Palette.warmShadowSoft.withAlphaComponent(layer == 0 ? 0.16 : (layer == 1 ? 0.24 : 0.30)).cgColor
            )
            ctx.setFillColor(baseColor.cgColor)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.restoreGState()

            // Clipped interior cardstock shading + matte paper fibers
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            // Subtle vertical gradient (slightly warmer/lighter at top edge)
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    baseColor.dioramaBlended(with: rimColor, fraction: 0.14).cgColor,
                    baseColor.cgColor,
                    baseColor.dioramaBlended(with: UIColor(red: 0.28, green: 0.26, blue: 0.28, alpha: 1), fraction: 0.08).cgColor
                ] as CFArray,
                locations: [0.0, 0.45, 1.0]
            ) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 20), end: CGPoint(x: 0, y: h), options: [])
            }
            overlayPaperGrain(in: ctx, rect: CGRect(origin: .zero, size: size), alpha: 0.72)

            // Subtle faint die-cut window slits ONLY on near sheet (very restrained, not noisy)
            if layer == 3 {
                ctx.setFillColor(rimColor.withAlphaComponent(0.14).cgColor)
                var wx: CGFloat = 18
                while wx < w - 18 {
                    if rng.next() > 0.45 {
                        ctx.fill(CGRect(x: wx, y: h - 38, width: 4, height: 6))
                        ctx.fill(CGRect(x: wx + 8, y: h - 38, width: 4, height: 6))
                    }
                    wx += 24
                }
            }

            // Pale top-lit rim along the cut silhouette edge!
            ctx.addPath(path)
            ctx.setStrokeColor(rimColor.withAlphaComponent(layer == 0 ? 0.50 : 0.40).cgColor)
            ctx.setLineWidth(2.4)
            ctx.strokePath()
            ctx.restoreGState()
        }

        skylineCache[key] = tex
        return tex
    }

    private static func appendEmpireState(to path: CGMutablePath, startX x: CGFloat, bottomY h: CGFloat, height: CGFloat) {
        let baseTop = h - height * 0.62
        let midTop = h - height * 0.76
        let crownTop = h - height * 0.87
        let spireTop = h - height
        path.addLine(to: CGPoint(x: x, y: baseTop))
        path.addLine(to: CGPoint(x: x + 10, y: baseTop))
        path.addLine(to: CGPoint(x: x + 10, y: midTop))
        path.addLine(to: CGPoint(x: x + 17, y: midTop))
        path.addLine(to: CGPoint(x: x + 17, y: crownTop))
        path.addLine(to: CGPoint(x: x + 23, y: crownTop))
        path.addLine(to: CGPoint(x: x + 25, y: spireTop + 20))
        path.addLine(to: CGPoint(x: x + 28, y: spireTop + 20))
        path.addLine(to: CGPoint(x: x + 29, y: spireTop))
        path.addLine(to: CGPoint(x: x + 31, y: spireTop))
        path.addLine(to: CGPoint(x: x + 32, y: spireTop + 20))
        path.addLine(to: CGPoint(x: x + 35, y: spireTop + 20))
        path.addLine(to: CGPoint(x: x + 37, y: crownTop))
        path.addLine(to: CGPoint(x: x + 43, y: crownTop))
        path.addLine(to: CGPoint(x: x + 43, y: midTop))
        path.addLine(to: CGPoint(x: x + 50, y: midTop))
        path.addLine(to: CGPoint(x: x + 50, y: baseTop))
        path.addLine(to: CGPoint(x: x + 60, y: baseTop))
    }

    private static func appendChrysler(to path: CGMutablePath, startX x: CGFloat, bottomY h: CGFloat, height: CGFloat) {
        let shaftTop = h - height * 0.68
        path.addLine(to: CGPoint(x: x, y: shaftTop))
        path.addLine(to: CGPoint(x: x + 8, y: shaftTop))
        // Terraced Art Deco arches tapering to needle spire
        path.addLine(to: CGPoint(x: x + 10, y: shaftTop - 10))
        path.addLine(to: CGPoint(x: x + 13, y: shaftTop - 18))
        path.addLine(to: CGPoint(x: x + 18, y: shaftTop - 25))
        path.addLine(to: CGPoint(x: x + 22, y: h - height))
        path.addLine(to: CGPoint(x: x + 24, y: h - height))
        path.addLine(to: CGPoint(x: x + 28, y: shaftTop - 25))
        path.addLine(to: CGPoint(x: x + 33, y: shaftTop - 18))
        path.addLine(to: CGPoint(x: x + 36, y: shaftTop - 10))
        path.addLine(to: CGPoint(x: x + 38, y: shaftTop))
        path.addLine(to: CGPoint(x: x + 46, y: shaftTop))
    }

    private static func appendStatueOfLiberty(to path: CGMutablePath, startX x: CGFloat, bottomY h: CGFloat, height: CGFloat) {
        let pedTop = h - height * 0.36
        let robeTop = h - height * 0.72
        let headY = h - height * 0.80
        let torchY = h - height
        path.addLine(to: CGPoint(x: x + 6, y: pedTop + 10))
        path.addLine(to: CGPoint(x: x + 10, y: pedTop + 10))
        path.addLine(to: CGPoint(x: x + 12, y: pedTop))
        // Draped figure & raised torch arm
        path.addLine(to: CGPoint(x: x + 18, y: pedTop))
        path.addLine(to: CGPoint(x: x + 17, y: robeTop + 8))
        path.addLine(to: CGPoint(x: x + 13, y: robeTop - 6))
        path.addLine(to: CGPoint(x: x + 11, y: torchY + 6))
        path.addLine(to: CGPoint(x: x + 14, y: torchY))
        path.addLine(to: CGPoint(x: x + 18, y: torchY + 6))
        path.addLine(to: CGPoint(x: x + 20, y: robeTop - 2))
        // Crown spikes
        path.addLine(to: CGPoint(x: x + 23, y: headY))
        path.addLine(to: CGPoint(x: x + 27, y: headY - 5))
        path.addLine(to: CGPoint(x: x + 30, y: headY - 1))
        path.addLine(to: CGPoint(x: x + 34, y: headY - 5))
        path.addLine(to: CGPoint(x: x + 36, y: headY + 2))
        path.addLine(to: CGPoint(x: x + 37, y: robeTop + 8))
        path.addLine(to: CGPoint(x: x + 36, y: pedTop))
        path.addLine(to: CGPoint(x: x + 42, y: pedTop))
        path.addLine(to: CGPoint(x: x + 44, y: pedTop + 10))
        path.addLine(to: CGPoint(x: x + 50, y: pedTop + 10))
    }

    // MARK: - Foreground 2.5D Cardstock Rooftop Facade

    /// Builds a smooth anti-aliased 2.5D pop-up book rooftop facade with:
    /// - Matte terracotta / dusty-brick cardstock wall with visible paper fiber grain
    /// - 2.5D angled tan/cream paper roof deck strip along the top ledge
    /// - Chunky folded cream paper cornice casting a soft warm amber shadow down the wall
    /// - Corner folded quoin cardstock tabs
    /// - Recessed die-cut windows with inner drop shadows & warm cream backing paper
    public static func buildFacadeNode(
        frame: CGRect,
        wallType: Int,
        windowType: Int,
        isCracked: Bool,
        isHallway: Bool,
        theme: ThemePalette
    ) -> SKNode {
        let root = SKNode()
        let w = max(32, frame.width)
        let h = max(32, frame.height)
        let roofDeckHeight: CGFloat = isHallway ? 8 : 13
        let corniceHeight: CGFloat = isHallway ? 6 : 9
        let bodyHeight = max(20, h - corniceHeight)

        // Pick subtle terracotta / brick cardstock variation per wallType
        let facadeVariants = [
            Palette.facadeTerracotta,
            Palette.facadeTerracottaAlt,
            Palette.facadeDustyBrick,
            Palette.facadeWarmOchre
        ]
        let baseWall = facadeVariants[abs(wallType) % facadeVariants.count]
            .dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.42 : (theme.weatherKind == .rain ? 0.25 : 0.08))
        let deckColor = Palette.roofDeckTan
            .dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.34 : 0.06)
        let corniceColor = Palette.corniceCream
            .dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.30 : 0.05)

        // Quantize width/height into coarse 64pt buckets so scrolling buildings reuse cached textures with zero mid-run hitches.
        let quantW = min(640, max(64, (w / 64).rounded() * 64))
        let quantH = min(512, max(64, (h / 64).rounded() * 64))
        let totalTexH = quantH + (isHallway ? 0 : roofDeckHeight)
        let cacheKey = "fac:\(Int(quantW))x\(Int(quantH)):\(abs(wallType) % 2):\(abs(windowType) % 2):\(isCracked ? 1 : 0):\(isHallway ? 1 : 0):\(hexKey(baseWall))"

        let texture: SKTexture
        if let cached = facadeCache[cacheKey] {
            texture = cached
        } else {
            let texSize = CGSize(width: quantW, height: totalTexH)
            texture = renderTexture(size: texSize, scale: 1.0) { ctx, size in
                let deckH: CGFloat = isHallway ? 0 : roofDeckHeight
                let wallTopY = deckH + corniceHeight

                // 1. Terracotta matte cardstock body
                let wallRect = CGRect(x: 0, y: deckH, width: size.width, height: size.height - deckH)
                ctx.saveGState()
                ctx.setFillColor(baseWall.cgColor)
                ctx.fill(wallRect)
                ctx.clip(to: wallRect)

                // Soft warm directional lighting across the wall (lighter top-left, slightly deeper bottom-right)
                if let wallGrad = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [
                        baseWall.dioramaBlended(with: UIColor(red: 1.0, green: 0.90, blue: 0.78, alpha: 1), fraction: 0.10).cgColor,
                        baseWall.cgColor,
                        baseWall.dioramaBlended(with: UIColor(red: 0.30, green: 0.18, blue: 0.14, alpha: 1), fraction: 0.14).cgColor
                    ] as CFArray,
                    locations: [0.0, 0.55, 1.0]
                ) {
                    ctx.drawLinearGradient(wallGrad, start: CGPoint(x: 0, y: wallTopY), end: CGPoint(x: size.width * 0.4, y: size.height), options: [])
                }

                // Visible matte paper fiber grain (NO pixel bricks!)
                overlayPaperGrain(in: ctx, rect: wallRect, alpha: 0.92)

                // Subtle vertical cardstock crease lines (gives broad buildings tactile folded-paper feel)
                if size.width > 120 {
                    ctx.setStrokeColor(Palette.warmShadowSoft.withAlphaComponent(0.14).cgColor)
                    ctx.setLineWidth(1.2)
                    var cx: CGFloat = 128
                    while cx < size.width - 40 {
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: cx, y: wallTopY))
                        ctx.addLine(to: CGPoint(x: cx, y: size.height))
                        ctx.strokePath()
                        cx += 128
                    }
                }

                // 2. Corner folded cream cardstock quoins (like the concept image!)
                let quoinW: CGFloat = 10
                let quoinH: CGFloat = 12
                let quoinColor = Palette.quoinCream.dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.30 : 0.06)
                var qy = wallTopY + 3
                var qRow = 0
                while qy < size.height - 4 {
                    let wide = (qRow % 2 == 0)
                    let qw = wide ? quoinW + 4 : quoinW
                    // Left edge quoin
                    let lRect = CGRect(x: 0, y: qy, width: qw, height: quoinH - 2)
                    ctx.saveGState()
                    ctx.setShadow(offset: CGSize(width: 1.5, height: 1.5), blur: 1.5, color: Palette.warmShadowSoft.cgColor)
                    ctx.setFillColor(quoinColor.cgColor)
                    ctx.fill(lRect)
                    ctx.restoreGState()
                    // Right edge quoin
                    let rRect = CGRect(x: size.width - qw, y: qy, width: qw, height: quoinH - 2)
                    ctx.saveGState()
                    ctx.setShadow(offset: CGSize(width: -1.0, height: 1.5), blur: 1.5, color: Palette.warmShadowSoft.cgColor)
                    ctx.setFillColor(quoinColor.dioramaBlended(with: UIColor(white: 0.25, alpha: 1), fraction: 0.08).cgColor)
                    ctx.fill(rRect)
                    ctx.restoreGState()
                    qy += quoinH
                    qRow += 1
                }

                // 3. Recessed die-cut windows with inner drop shadows & warm cream backing paper
                let winW: CGFloat = (windowType % 2 == 0) ? 20 : 24
                let winH: CGFloat = (windowType % 3 == 0) ? 32 : 28
                let gapX: CGFloat = 22
                let gapY: CGFloat = 20
                let sideMargin: CGFloat = max(22, quoinW + 14)
                let availW = size.width - sideMargin * 2
                let cols = max(1, Int((availW + gapX) / (winW + gapX)))
                let gridW = CGFloat(cols) * winW + CGFloat(max(0, cols - 1)) * gapX
                let startX = (size.width - gridW) * 0.5
                var wy = wallTopY + 18

                while wy + winH < size.height - 6 {
                    for col in 0..<cols {
                        let wx = startX + CGFloat(col) * (winW + gapX)
                        drawRecessedPaperWindow(
                            ctx: ctx,
                            rect: CGRect(x: wx, y: wy, width: winW, height: winH),
                            windowType: windowType,
                            warmNight: theme.weatherKind == .neon,
                            colSeed: col + Int(wy)
                        )
                    }
                    wy += winH + gapY
                }

                // Torn fibrous crack seams for collapsing towers
                if isCracked {
                    drawPaperCrackLines(ctx: ctx, rect: CGRect(x: 0, y: wallTopY, width: size.width, height: size.height - wallTopY))
                }

                // 4. Chunky folded cream paper cornice casting soft warm amber shadow down wall
                let corniceRect = CGRect(x: -1, y: deckH, width: size.width + 2, height: corniceHeight)
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: 4.5), blur: 6.0, color: Palette.warmShadowDeep.cgColor)
                ctx.setFillColor(corniceColor.cgColor)
                ctx.fill(corniceRect)
                ctx.restoreGState()

                // Cornice fiber & folded underside bevel
                ctx.saveGState()
                ctx.clip(to: corniceRect)
                overlayPaperGrain(in: ctx, rect: corniceRect, alpha: 0.72)
                ctx.setFillColor(Palette.corniceSide.dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.30 : 0.05).cgColor)
                ctx.fill(CGRect(x: 0, y: deckH + corniceHeight - 3, width: size.width, height: 3))
                ctx.setFillColor(Palette.paleLitRim.withAlphaComponent(0.70).cgColor)
                ctx.fill(CGRect(x: 0, y: deckH, width: size.width, height: 1.6))
                ctx.restoreGState()

                // Restore wall clip
                ctx.restoreGState()

                // 5. Thin 2.5D angled tan/cream paper roof deck strip above the cornice
                if !isHallway {
                    let inset: CGFloat = min(14, size.width * 0.08)
                    let deckPath = CGMutablePath()
                    deckPath.move(to: CGPoint(x: inset, y: 0))
                    deckPath.addLine(to: CGPoint(x: size.width - inset, y: 0))
                    deckPath.addLine(to: CGPoint(x: size.width, y: deckH))
                    deckPath.addLine(to: CGPoint(x: 0, y: deckH))
                    deckPath.closeSubpath()

                    ctx.saveGState()
                    ctx.addPath(deckPath)
                    ctx.clip()
                    if let deckGrad = CGGradient(
                        colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [
                            deckColor.dioramaBlended(with: UIColor(white: 1, alpha: 1), fraction: 0.14).cgColor,
                            deckColor.cgColor,
                            Palette.roofDeckShade.dioramaBlended(with: theme.buildingTint, fraction: theme.weatherKind == .neon ? 0.30 : 0.05).cgColor
                        ] as CFArray,
                        locations: [0.0, 0.7, 1.0]
                    ) {
                        ctx.drawLinearGradient(deckGrad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: deckH), options: [])
                    }
                    overlayPaperGrain(in: ctx, rect: CGRect(x: 0, y: 0, width: size.width, height: deckH), alpha: 0.75)
                    ctx.restoreGState()

                    // Thin rear parapet rim & crisp cut edge
                    ctx.setStrokeColor(Palette.paleLitRim.withAlphaComponent(0.60).cgColor)
                    ctx.setLineWidth(1.4)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: inset, y: 0.7))
                    ctx.addLine(to: CGPoint(x: size.width - inset, y: 0.7))
                    ctx.strokePath()

                    ctx.setStrokeColor(Palette.cutEdgeInk.withAlphaComponent(0.32).cgColor)
                    ctx.setLineWidth(0.9)
                    ctx.addPath(deckPath)
                    ctx.strokePath()
                }

                // Subtle vertical cardstock cut edges on left/right sides of facade
                ctx.setStrokeColor(Palette.cutEdgeInk.withAlphaComponent(0.30).cgColor)
                ctx.setLineWidth(1.0)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 0.5, y: deckH))
                ctx.addLine(to: CGPoint(x: 0.5, y: size.height))
                ctx.move(to: CGPoint(x: size.width - 0.5, y: deckH))
                ctx.addLine(to: CGPoint(x: size.width - 0.5, y: size.height))
                ctx.strokePath()
            }
            if facadeCache.count > 96 {
                facadeCache.removeAll(keepingCapacity: true)
            }
            facadeCache[cacheKey] = texture
        }

        // Keep exact walkable physics top edge at `frame.maxY`! The angled 2.5D roof deck rises
        // slightly behind the runner's feet (`frame.maxY + deckExtension`), selling depth cleanly.
        let deckExtension: CGFloat = isHallway ? 0 : roofDeckHeight
        let displayH = bodyHeight + corniceHeight + deckExtension
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: w, height: displayH))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        sprite.position = CGPoint(x: frame.midX, y: frame.minY)
        sprite.zPosition = 0.0
        root.addChild(sprite)
        return root
    }

    private static func drawRecessedPaperWindow(
        ctx: CGContext,
        rect: CGRect,
        windowType: Int,
        warmNight: Bool,
        colSeed: Int
    ) {
        // Outer cream paper window frame / trim
        let frameRect = rect.insetBy(dx: -2.2, dy: -2.2)
        ctx.saveGState()
        ctx.setFillColor(Palette.windowFrameCream.cgColor)
        ctx.fill(frameRect)

        // Recessed backing paper (warm cream by day, cozy golden glow on occasional night windows)
        let backing: UIColor
        if warmNight {
            backing = (colSeed % 3 == 0)
                ? UIColor(hex: 0xF5D28A)
                : UIColor(hex: 0x262C3C)
        } else {
            backing = (colSeed % 4 == 0) ? Palette.windowBackTint : Palette.windowBackCream
        }
        ctx.setFillColor(backing.cgColor)
        ctx.fill(rect)

        // Soft warm amber inner drop shadow along top & left inside the die-cut opening!
        ctx.saveGState()
        ctx.clip(to: rect)
        overlayPaperGrain(in: ctx, rect: rect, alpha: 0.55)

        let topShadow = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                Palette.warmShadowDeep.withAlphaComponent(0.45).cgColor,
                UIColor.clear.cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        )
        if let topShadow {
            ctx.drawLinearGradient(topShadow, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.minY + 9), options: [])
        }
        let leftShadow = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                Palette.warmShadow.withAlphaComponent(0.35).cgColor,
                UIColor.clear.cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        )
        if let leftShadow {
            ctx.drawLinearGradient(leftShadow, start: CGPoint(x: rect.minX, y: rect.midY), end: CGPoint(x: rect.minX + 6, y: rect.midY), options: [])
        }

        // Paper window mullion cross-bar
        ctx.setFillColor(Palette.windowFrameCream.cgColor)
        ctx.fill(CGRect(x: rect.minX, y: rect.midY - 1.1, width: rect.width, height: 2.2))
        if windowType % 2 == 1 {
            ctx.fill(CGRect(x: rect.midX - 0.9, y: rect.minY, width: 1.8, height: rect.height))
        }
        ctx.restoreGState()

        // Protruding cream paper window sill lip with tiny drop shadow
        let sillRect = CGRect(x: frameRect.minX - 1.5, y: frameRect.maxY - 1.2, width: frameRect.width + 3, height: 3.6)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 2.2), blur: 2.5, color: Palette.warmShadow.cgColor)
        ctx.setFillColor(Palette.corniceCream.cgColor)
        ctx.fill(sillRect)
        ctx.restoreGState()

        ctx.restoreGState()
    }

    private static func drawPaperCrackLines(ctx: CGContext, rect: CGRect) {
        ctx.saveGState()
        ctx.setStrokeColor(UIColor(red: 0.24, green: 0.16, blue: 0.12, alpha: 0.55).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        let cracks = max(1, Int(rect.width / 110))
        for i in 0..<cracks {
            let sx = rect.minX + rect.width * (CGFloat(i) + 0.5) / CGFloat(cracks)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: sx, y: rect.minY))
            ctx.addLine(to: CGPoint(x: sx - 8, y: rect.minY + 26))
            ctx.addLine(to: CGPoint(x: sx + 5, y: rect.minY + 54))
            ctx.addLine(to: CGPoint(x: sx - 4, y: rect.minY + 86))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    // MARK: - Diorama Rooftop Props

    /// 3-circle layered sage/olive paper tree with inner shadows, kraft trunk & grass base.
    public static func paperTreeTexture() -> SKTexture {
        if let cached = propCache["tree"] { return cached }
        let tex = renderTexture(size: CGSize(width: 56, height: 68), scale: 2.0) { ctx, size in
            // Grass tuft base cutout
            ctx.setFillColor(Palette.treeSageLight.cgColor)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 16, y: 62))
            ctx.addQuadCurve(to: CGPoint(x: 24, y: 56), control: CGPoint(x: 18, y: 54))
            ctx.addQuadCurve(to: CGPoint(x: 32, y: 55), control: CGPoint(x: 28, y: 50))
            ctx.addQuadCurve(to: CGPoint(x: 40, y: 62), control: CGPoint(x: 38, y: 54))
            ctx.closePath()
            ctx.fillPath()

            // Kraft paper trunk
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 1.5, height: 1.5), blur: 2, color: Palette.warmShadowSoft.cgColor)
            ctx.setFillColor(Palette.treeTrunk.cgColor)
            ctx.fill(CGRect(x: 25.5, y: 36, width: 5, height: 26))
            ctx.restoreGState()

            // 3 layered foliage circles (back dark olive → mid sage → front bright sage)
            let circles: [(CGRect, UIColor)] = [
                (CGRect(x: 8, y: 17, width: 25, height: 25), Palette.treeOliveDark),
                (CGRect(x: 16, y: 6, width: 26, height: 26), Palette.treeSageMid),
                (CGRect(x: 25, y: 18, width: 24, height: 24), Palette.treeSageLight)
            ]
            for (rect, color) in circles {
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 2.0, height: 2.8), blur: 3.5, color: Palette.warmShadow.cgColor)
                ctx.setFillColor(color.cgColor)
                ctx.fillEllipse(in: rect)
                ctx.restoreGState()

                ctx.saveGState()
                ctx.addEllipse(in: rect)
                ctx.clip()
                overlayPaperGrain(in: ctx, rect: rect, alpha: 0.72)
                ctx.setStrokeColor(Palette.paleLitRim.withAlphaComponent(0.50).cgColor)
                ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: rect.insetBy(dx: 0.7, dy: 0.7))
                ctx.restoreGState()
            }
            _ = size
        }
        propCache["tree"] = tex
        return tex
    }

    /// Folded teal-blue & cream rooftop glass office pavilion.
    public static func glassPavilionTexture() -> SKTexture {
        if let cached = propCache["pavilion"] { return cached }
        let tex = renderTexture(size: CGSize(width: 96, height: 58), scale: 2.0) { ctx, size in
            // Sloped teal-blue cardstock roof
            let roofPath = CGMutablePath()
            roofPath.move(to: CGPoint(x: 14, y: 10))
            roofPath.addLine(to: CGPoint(x: 82, y: 10))
            roofPath.addLine(to: CGPoint(x: 92, y: 24))
            roofPath.addLine(to: CGPoint(x: 4, y: 24))
            roofPath.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 2.5, height: 3.0), blur: 4.0, color: Palette.warmShadow.cgColor)
            ctx.setFillColor(Palette.pavilionRoof.cgColor)
            ctx.addPath(roofPath)
            ctx.fillPath()
            ctx.restoreGState()

            // Frosted skylight panes on roof
            for i in 0..<4 {
                let px = 14 + CGFloat(i) * 17.5
                ctx.setFillColor(Palette.pavilionGlass.cgColor)
                ctx.fill(CGRect(x: px, y: 13, width: 13, height: 9))
            }

            // Main teal cardstock body
            let bodyRect = CGRect(x: 6, y: 24, width: 84, height: 30)
            ctx.setFillColor(Palette.pavilionTeal.cgColor)
            ctx.fill(bodyRect)
            ctx.saveGState()
            ctx.clip(to: bodyRect)
            overlayPaperGrain(in: ctx, rect: bodyRect, alpha: 0.72)
            ctx.restoreGState()

            // Cream framed frosted glass panels
            for i in 0..<4 {
                let px = 12 + CGFloat(i) * 18.5
                let pane = CGRect(x: px, y: 28, width: 14, height: 22)
                ctx.setFillColor(Palette.windowFrameCream.cgColor)
                ctx.fill(pane.insetBy(dx: -1.3, dy: -1.3))
                ctx.setFillColor(Palette.pavilionGlass.cgColor)
                ctx.fill(pane)
            }

            // Top lit rim on ridge
            ctx.setStrokeColor(Palette.paleLitRim.withAlphaComponent(0.65).cgColor)
            ctx.setLineWidth(1.5)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 14, y: 10.5))
            ctx.addLine(to: CGPoint(x: 82, y: 10.5))
            ctx.strokePath()
            _ = size
        }
        propCache["pavilion"] = tex
        return tex
    }

    /// Warm tan paper water tower on X-braced trestle legs.
    public static func waterTowerTexture() -> SKTexture {
        if let cached = propCache["waterTower"] { return cached }
        let tex = renderTexture(size: CGSize(width: 58, height: 80), scale: 2.0) { ctx, _ in
            // Trestle legs & X-bracing
            ctx.saveGState()
            ctx.setStrokeColor(Palette.waterTowerBand.cgColor)
            ctx.setLineWidth(3.2)
            ctx.setLineCap(.round)
            // Outer legs
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 16, y: 46))
            ctx.addLine(to: CGPoint(x: 11, y: 76))
            ctx.move(to: CGPoint(x: 42, y: 46))
            ctx.addLine(to: CGPoint(x: 47, y: 76))
            ctx.move(to: CGPoint(x: 29, y: 46))
            ctx.addLine(to: CGPoint(x: 29, y: 76))
            ctx.strokePath()
            // X-braces
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 14, y: 52))
            ctx.addLine(to: CGPoint(x: 44, y: 72))
            ctx.move(to: CGPoint(x: 44, y: 52))
            ctx.addLine(to: CGPoint(x: 14, y: 72))
            ctx.move(to: CGPoint(x: 12, y: 60))
            ctx.addLine(to: CGPoint(x: 46, y: 60))
            ctx.strokePath()
            ctx.restoreGState()

            // Tank barrel
            let barrel = CGRect(x: 12, y: 20, width: 34, height: 28)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 2, height: 2.5), blur: 3.5, color: Palette.warmShadow.cgColor)
            ctx.setFillColor(Palette.waterTowerTan.cgColor)
            ctx.fill(barrel)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.clip(to: barrel)
            overlayPaperGrain(in: ctx, rect: barrel, alpha: 0.80)
            // Vertical paper plank lines
            ctx.setStrokeColor(Palette.waterTowerBand.withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(0.9)
            for vx in stride(from: 17, through: 41, by: 6) {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: vx, y: 20))
                ctx.addLine(to: CGPoint(x: vx, y: 48))
                ctx.strokePath()
            }
            // Horizontal barrel hoops
            ctx.setFillColor(Palette.waterTowerBand.cgColor)
            ctx.fill(CGRect(x: 12, y: 27, width: 34, height: 2))
            ctx.fill(CGRect(x: 12, y: 39, width: 34, height: 2))
            ctx.restoreGState()

            // Conical roof cap
            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: 29, y: 6))
            cap.addLine(to: CGPoint(x: 49, y: 21))
            cap.addLine(to: CGPoint(x: 9, y: 21))
            cap.closeSubpath()
            ctx.setFillColor(Palette.waterTowerTan.dioramaBlended(with: UIColor.white, fraction: 0.14).cgColor)
            ctx.addPath(cap)
            ctx.fillPath()
            ctx.setStrokeColor(Palette.waterTowerBand.withAlphaComponent(0.4).cgColor)
            ctx.setLineWidth(1.0)
            ctx.addPath(cap)
            ctx.strokePath()
        }
        propCache["waterTower"] = tex
        return tex
    }

    /// Matte grey-cream paper AC unit with folded louvers.
    public static func acUnitTexture() -> SKTexture {
        if let cached = propCache["ac"] { return cached }
        let tex = renderTexture(size: CGSize(width: 42, height: 30), scale: 2.0) { ctx, _ in
            let top = CGMutablePath()
            top.move(to: CGPoint(x: 8, y: 5))
            top.addLine(to: CGPoint(x: 37, y: 5))
            top.addLine(to: CGPoint(x: 39, y: 12))
            top.addLine(to: CGPoint(x: 3, y: 12))
            top.closeSubpath()
            ctx.setFillColor(Palette.ventGrey.dioramaBlended(with: .white, fraction: 0.18).cgColor)
            ctx.addPath(top)
            ctx.fillPath()

            let body = CGRect(x: 3, y: 12, width: 36, height: 15)
            ctx.setFillColor(Palette.ventGrey.cgColor)
            ctx.fill(body)
            ctx.saveGState()
            ctx.clip(to: body)
            overlayPaperGrain(in: ctx, rect: body, alpha: 0.72)
            ctx.setFillColor(Palette.ventDark.cgColor)
            for i in 0..<4 {
                ctx.fill(CGRect(x: 7, y: 15 + CGFloat(i) * 3, width: 16, height: 1.4))
            }
            ctx.fillEllipse(in: CGRect(x: 27, y: 15, width: 9, height: 9))
            ctx.restoreGState()
        }
        propCache["ac"] = tex
        return tex
    }

    /// Floating golden coffee cup die-cut paper cutout with tiny golden sparkles.
    public static func goldenCoffeeCupTexture() -> SKTexture {
        if let cached = coffeeCutoutCache { return cached }
        let tex = renderTexture(size: CGSize(width: 44, height: 42), scale: 2.0) { ctx, _ in
            // Tiny golden sparkle diamonds above cup
            let drawSparkle: (CGPoint, CGFloat) -> Void = { c, r in
                ctx.setFillColor(UIColor(hex: 0xF5D264).cgColor)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: c.x, y: c.y - r))
                ctx.addLine(to: CGPoint(x: c.x + r * 0.35, y: c.y - r * 0.35))
                ctx.addLine(to: CGPoint(x: c.x + r, y: c.y))
                ctx.addLine(to: CGPoint(x: c.x + r * 0.35, y: c.y + r * 0.35))
                ctx.addLine(to: CGPoint(x: c.x, y: c.y + r))
                ctx.addLine(to: CGPoint(x: c.x - r * 0.35, y: c.y + r * 0.35))
                ctx.addLine(to: CGPoint(x: c.x - r, y: c.y))
                ctx.addLine(to: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.35))
                ctx.closePath()
                ctx.fillPath()
            }
            drawSparkle(CGPoint(x: 13, y: 9), 4.2)
            drawSparkle(CGPoint(x: 23, y: 6), 5.2)
            drawSparkle(CGPoint(x: 31, y: 10), 3.6)

            // Handle
            ctx.saveGState()
            ctx.setStrokeColor(UIColor(hex: 0xE7C055).cgColor)
            ctx.setLineWidth(4.0)
            ctx.strokeEllipse(in: CGRect(x: 27, y: 20, width: 10, height: 11))
            ctx.restoreGState()

            // Cup body
            let cup = CGMutablePath()
            cup.move(to: CGPoint(x: 8, y: 18))
            cup.addLine(to: CGPoint(x: 32, y: 18))
            cup.addQuadCurve(to: CGPoint(x: 27, y: 36), control: CGPoint(x: 32, y: 33))
            cup.addLine(to: CGPoint(x: 13, y: 36))
            cup.addQuadCurve(to: CGPoint(x: 8, y: 18), control: CGPoint(x: 8, y: 33))
            cup.closeSubpath()

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 1.5, height: 2.5), blur: 3.0, color: Palette.warmShadow.cgColor)
            ctx.setFillColor(UIColor(hex: 0xECC85B).cgColor)
            ctx.addPath(cup)
            ctx.fillPath()
            ctx.restoreGState()

            ctx.saveGState()
            ctx.addPath(cup)
            ctx.clip()
            overlayPaperGrain(in: ctx, rect: CGRect(x: 6, y: 16, width: 28, height: 22), alpha: 0.65)
            ctx.restoreGState()

            // Espresso top surface
            ctx.setFillColor(UIColor(hex: 0xF7E6A8).cgColor)
            ctx.fillEllipse(in: CGRect(x: 8, y: 14, width: 24, height: 8))
            ctx.setFillColor(UIColor(hex: 0x6F4A2D).cgColor)
            ctx.fillEllipse(in: CGRect(x: 10, y: 15.5, width: 20, height: 5))
        }
        coffeeCutoutCache = tex
        return tex
    }

    // MARK: - Helpers

    private static func hexKey(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    private struct Seeded {
        var state: UInt64
        init(seed: UInt64) { self.state = seed == 0 ? 1 : seed }
        mutating func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
    }
}

// MARK: - Chunky Die-Cut Cardstock Runner (`PlayerNode`)

@MainActor
public enum DioramaPlayerArt {
    private static var cache: [Int: [SKTexture]] = [:]

    /// Returns 38 smooth anti-aliased die-cut cardstock textures matching the exact
    /// Canabalt animation indices (`0...15` run, `16...19` jump, `20...26` fall, `27...37` stumble/slide).
    public static func frames(stage: Int) -> [SKTexture] {
        let s = max(0, min(4, stage))
        if let cached = cache[s] { return cached }

        var result: [SKTexture] = []
        result.reserveCapacity(38)
        for idx in 0..<38 {
            let pose = poseForIndex(idx)
            let tex = renderRunnerPose(pose, stage: s)
            result.append(tex)
        }
        cache[s] = result
        return result
    }

    public static func clearCache() {
        cache.removeAll()
    }

    private struct RunnerPose {
        var lean: CGFloat
        var bob: CGFloat
        var legA: CGFloat // radians, forward positive
        var legB: CGFloat
        var armA: CGFloat
        var armB: CGFloat
        var tucked: Bool = false
        var sliding: Bool = false
    }

    private static func poseForIndex(_ idx: Int) -> RunnerPose {
        if idx <= 15 {
            // Smooth 16-frame run cycle
            let phase = CGFloat(idx) / 16.0 * .pi * 2
            let s = sin(phase)
            let c = cos(phase)
            return RunnerPose(
                lean: 0.14 + 0.04 * abs(c),
                bob: -abs(c) * 3.0,
                legA: s * 0.78,
                legB: -s * 0.78,
                armA: -s * 0.72,
                armB: s * 0.72
            )
        } else if idx <= 19 {
            // Jump
            return RunnerPose(lean: 0.18, bob: -3, legA: 0.65, legB: -0.58, armA: 0.85, armB: -0.55)
        } else if idx <= 26 {
            // Fall
            let wave = sin(CGFloat(idx) * 0.9) * 0.16
            return RunnerPose(lean: -0.05, bob: 0, legA: 0.35 + wave, legB: -0.25 - wave, armA: -0.85, armB: -0.55, tucked: idx % 2 == 0)
        } else if idx == 28 {
            // Slide
            return RunnerPose(lean: -0.45, bob: 8, legA: 1.05, legB: 0.55, armA: -0.45, armB: 0.25, sliding: true)
        } else {
            // Stumble / recover
            let w = sin(CGFloat(idx) * 1.1)
            return RunnerPose(lean: 0.28, bob: 1.5, legA: w * 0.5, legB: -w * 0.5, armA: 0.55, armB: -0.25)
        }
    }

    private static func renderRunnerPose(_ pose: RunnerPose, stage: Int) -> SKTexture {
        let size = CGSize(width: 96, height: 96)
        return DioramaPapercraftArt.renderTexture(size: size, scale: 1.0) { ctx, _ in
            // Render body twice: first subtle cardstock cream edge backing, then actual colored cutout!
            ctx.saveGState()
            ctx.translateBy(x: 48, y: 50 + pose.bob)
            ctx.rotate(by: pose.lean)

            // Back-pass subtle thick cardstock rim / warm shadow
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 2.0, height: 2.5), blur: 3.0, color: DioramaPapercraftArt.Palette.warmShadow.cgColor)
            drawRunnerGeometry(ctx: ctx, pose: pose, stage: stage, silhouetteColor: DioramaPapercraftArt.Palette.cardThickness, pad: 2.4)
            ctx.restoreGState()

            // Crisp dark warm cut edge
            drawRunnerGeometry(ctx: ctx, pose: pose, stage: stage, silhouetteColor: UIColor(hex: 0x2F231C), pad: 1.1)

            // Actual painted cutout layers
            drawRunnerGeometry(ctx: ctx, pose: pose, stage: stage, silhouetteColor: nil, pad: 0)
            ctx.restoreGState()
        }
    }

    private static func drawRunnerGeometry(
        ctx: CGContext,
        pose: RunnerPose,
        stage: Int,
        silhouetteColor: UIColor?,
        pad: CGFloat
    ) {
        let fill: (UIColor) -> Void = { c in
            ctx.setFillColor((silhouetteColor ?? c).cgColor)
        }
        let stroke: (UIColor) -> Void = { c in
            ctx.setStrokeColor((silhouetteColor ?? c).cgColor)
        }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let hair = UIColor(hex: 0x7A5238)
        let skin = UIColor(hex: 0xF2C59B)
        let shirt = stage >= 4 ? UIColor(hex: 0xE6E0D5) : UIColor(hex: 0xF7F3E9)
        let tie = UIColor(hex: 0x3A373A)
        let pants = UIColor(hex: 0x48464B)
        let shoe = UIColor(hex: 0x5A3D2D)
        let briefcase = UIColor(hex: 0x8F5E3C)

        // Back leg
        stroke(pants.dioramaBlended(with: .black, fraction: 0.14))
        ctx.setLineWidth(8.5 + pad * 2)
        let bKnee = CGPoint(x: sin(pose.legB) * 14, y: 12 + cos(pose.legB) * 13)
        let bFoot = CGPoint(x: bKnee.x - sin(max(0, -pose.legB) + 0.35) * 13, y: bKnee.y + 11)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -2, y: 10))
        ctx.addLine(to: bKnee)
        ctx.addLine(to: bFoot)
        ctx.strokePath()
        if stage < 2 {
            fill(shoe)
            ctx.fillEllipse(in: CGRect(x: bFoot.x - 4 - pad, y: bFoot.y - 3 - pad, width: 11 + pad * 2, height: 6.5 + pad * 2))
        }

        // Back arm + briefcase (stage 0)
        stroke(shirt.dioramaBlended(with: UIColor(hex: 0xC9BFA9), fraction: 0.25))
        ctx.setLineWidth(7.2 + pad * 2)
        let baHand = CGPoint(x: -4 + sin(pose.armB) * 16, y: -4 + cos(pose.armB) * 10 + 4)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -4, y: -11))
        ctx.addLine(to: baHand)
        ctx.strokePath()
        fill(skin)
        ctx.fillEllipse(in: CGRect(x: baHand.x - 3.6 - pad, y: baHand.y - 3.6 - pad, width: 7.2 + pad * 2, height: 7.2 + pad * 2))

        if stage == 0 {
            fill(briefcase)
            let caseRect = CGRect(x: baHand.x - 10 - pad, y: baHand.y + 1 - pad, width: 18 + pad * 2, height: 14 + pad * 2)
            let casePath = CGPath(roundedRect: caseRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
            ctx.addPath(casePath)
            ctx.fillPath()
            if silhouetteColor == nil {
                ctx.setFillColor(UIColor(hex: 0xE5C675).cgColor)
                ctx.fill(CGRect(x: baHand.x - 3, y: baHand.y + 6, width: 3.5, height: 3))
            }
        }

        // Front leg
        stroke(pants)
        ctx.setLineWidth(9.0 + pad * 2)
        let fKnee = CGPoint(x: 2 + sin(pose.legA) * 15, y: 12 + cos(pose.legA) * 12)
        let fFoot = CGPoint(x: fKnee.x + (pose.legA > 0 ? 7 : -6), y: fKnee.y + 11)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 2, y: 10))
        ctx.addLine(to: fKnee)
        ctx.addLine(to: fFoot)
        ctx.strokePath()
        if stage < 2 {
            fill(shoe)
            ctx.fillEllipse(in: CGRect(x: fFoot.x - 4 - pad, y: fFoot.y - 3 - pad, width: 12 + pad * 2, height: 6.8 + pad * 2))
        }

        // Torso (crisp ivory button-up shirt)
        fill(shirt)
        let torsoRect = CGRect(x: -9 - pad, y: -16 - pad, width: 19 + pad * 2, height: 27 + pad * 2)
        ctx.addPath(CGPath(roundedRect: torsoRect, cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.fillPath()

        if silhouetteColor == nil && stage < 4 {
            // Charcoal belt + flapping office tie
            ctx.setFillColor(UIColor(hex: 0x3D3A3C).cgColor)
            ctx.fill(CGRect(x: -8.5, y: 7, width: 18, height: 3.2))
            ctx.setFillColor(tie.cgColor)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 3, y: -13))
            ctx.addLine(to: CGPoint(x: 6, y: -13))
            ctx.addLine(to: CGPoint(x: 1, y: 3))
            ctx.addLine(to: CGPoint(x: -2, y: 0))
            ctx.closePath()
            ctx.fillPath()
        }

        // Front arm
        stroke(shirt)
        ctx.setLineWidth(7.5 + pad * 2)
        let faHand = CGPoint(x: 4 + sin(pose.armA) * 16, y: -6 + cos(pose.armA) * 8)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 3, y: -11))
        ctx.addLine(to: faHand)
        ctx.strokePath()
        fill(skin)
        ctx.fillEllipse(in: CGRect(x: faHand.x - 3.6 - pad, y: faHand.y - 3.6 - pad, width: 7.2 + pad * 2, height: 7.2 + pad * 2))

        // Head
        fill(skin)
        let headRect = CGRect(x: -9.5 - pad, y: -38 - pad, width: 20 + pad * 2, height: 22 + pad * 2)
        ctx.fillEllipse(in: headRect)

        // Warm chestnut swept hair
        fill(hair)
        ctx.beginPath()
        ctx.addArc(center: CGPoint(x: -0.5, y: -30), radius: 11.2 + pad, startAngle: .pi * 0.85, endAngle: .pi * 2.02, clockwise: false)
        ctx.addLine(to: CGPoint(x: 5, y: -35 - pad))
        ctx.closePath()
        ctx.fillPath()

        if silhouetteColor == nil {
            // Cheerful eyes, brow & smile facing right
            ctx.setFillColor(UIColor(hex: 0x3A261B).cgColor)
            ctx.fillEllipse(in: CGRect(x: 3.5, y: -29.5, width: 2.3, height: 2.8))
            ctx.fillEllipse(in: CGRect(x: 7.6, y: -29.5, width: 2.1, height: 2.6))
            ctx.setStrokeColor(UIColor(hex: 0x3A261B).cgColor)
            ctx.setLineWidth(1.5)
            ctx.beginPath()
            ctx.addArc(center: CGPoint(x: 5.5, y: -24.5), radius: 3.4, startAngle: 0.15, endAngle: .pi - 0.15, clockwise: false)
            ctx.strokePath()
        }
    }
}

// MARK: - Private UIColor Helper

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension UIColor {
    func dioramaBlended(with other: UIColor, fraction: CGFloat) -> UIColor {
        let t = max(0, min(1, fraction))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        self.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        )
    }
}
