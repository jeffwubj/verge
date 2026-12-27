import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Handcrafted **Kraft Cardboard & Collage Craft** procedural renderer.
///
/// Draws smooth anti-aliased CoreGraphics textures baked with corrugated kraft
/// cardboard grain, exposed wavy flute edges, translucent beige masking tape,
/// torn-edge construction paper scraps, charcoal marker doodles, and pinned
/// cotton clouds — all cached for 60 fps SpriteKit rendering with `.linear` filtering.
public enum CardboardCraftArt {
    // MARK: - Palette (from DIY Tabletop Concept)

    public enum Palette {
        // Corrugated kraft cardboard
        public static let kraftLight = UIColor(red: 0.78, green: 0.63, blue: 0.46, alpha: 1)    // #C7A175
        public static let kraftBase  = UIColor(red: 0.72, green: 0.56, blue: 0.39, alpha: 1)    // #B88F64
        public static let kraftMid   = UIColor(red: 0.65, green: 0.49, blue: 0.33, alpha: 1)    // #A67D54
        public static let kraftDark  = UIColor(red: 0.56, green: 0.41, blue: 0.27, alpha: 1)    // #8F6945
        public static let fluteDark  = UIColor(red: 0.36, green: 0.25, blue: 0.16, alpha: 1)    // #5C4029
        public static let fluteLip   = UIColor(red: 0.85, green: 0.73, blue: 0.58, alpha: 1)    // #D9BA94

        // Masking tape & paper scraps
        public static let tapeBase   = UIColor(red: 0.90, green: 0.85, blue: 0.70, alpha: 0.84) // #E6D9B3
        public static let tapeEdge   = UIColor(red: 0.79, green: 0.72, blue: 0.55, alpha: 0.72)
        public static let tapeShadow = UIColor(red: 0.26, green: 0.18, blue: 0.11, alpha: 0.18)

        // Charcoal marker ink
        public static let markerInk  = UIColor(red: 0.18, green: 0.15, blue: 0.13, alpha: 0.94) // #2E2621
        public static let markerSoft = UIColor(red: 0.22, green: 0.18, blue: 0.15, alpha: 0.58)

        // Construction paper windows
        public static let winYellow  = UIColor(red: 0.95, green: 0.83, blue: 0.38, alpha: 1)    // #F2D461
        public static let winGlow    = UIColor(red: 1.00, green: 0.89, blue: 0.48, alpha: 1)    // #FFE37A
        public static let winCream   = UIColor(red: 0.96, green: 0.93, blue: 0.86, alpha: 1)    // #F5EDE0
        public static let winBlue    = UIColor(red: 0.55, green: 0.73, blue: 0.82, alpha: 1)    // #8CBAD1
        public static let winGrey    = UIColor(red: 0.44, green: 0.42, blue: 0.38, alpha: 1)

        // Construction paper sky
        public static let skyBlueDay   = UIColor(red: 0.65, green: 0.81, blue: 0.88, alpha: 1)  // #A6CFE0
        public static let skyCreamDay  = UIColor(red: 0.92, green: 0.89, blue: 0.81, alpha: 1)  // #EBE3CF
        public static let skyBlueRain  = UIColor(red: 0.52, green: 0.64, blue: 0.71, alpha: 1)
        public static let skyCreamRain = UIColor(red: 0.78, green: 0.80, blue: 0.79, alpha: 1)
        public static let skyBlueSnow  = UIColor(red: 0.74, green: 0.84, blue: 0.90, alpha: 1)
        public static let skyCreamSnow = UIColor(red: 0.95, green: 0.94, blue: 0.91, alpha: 1)
        public static let skyNavyNight = UIColor(red: 0.16, green: 0.21, blue: 0.33, alpha: 1)  // #293654
        public static let skySlateNight = UIColor(red: 0.24, green: 0.30, blue: 0.43, alpha: 1) // #3D4D6E

        // Cotton clouds & pushpins
        public static let cloudPaper = UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1)
        public static let cloudShade = UIColor(red: 0.82, green: 0.80, blue: 0.77, alpha: 1)
        public static let pinLight   = UIColor(red: 0.92, green: 0.94, blue: 0.96, alpha: 1)
        public static let pinDark    = UIColor(red: 0.46, green: 0.50, blue: 0.55, alpha: 1)

        // Props & characters
        public static let treeLight  = UIColor(red: 0.51, green: 0.71, blue: 0.44, alpha: 1)
        public static let treeMid    = UIColor(red: 0.38, green: 0.60, blue: 0.34, alpha: 1)
        public static let treeDark   = UIColor(red: 0.27, green: 0.47, blue: 0.25, alpha: 1)
        public static let potKraft   = UIColor(red: 0.67, green: 0.51, blue: 0.37, alpha: 1)
        public static let coffeeCup  = UIColor(red: 0.96, green: 0.84, blue: 0.28, alpha: 1)
        public static let coffeeDark = UIColor(red: 0.36, green: 0.23, blue: 0.12, alpha: 1)
        public static let paperWhite = UIColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1)
        public static let redTie     = UIColor(red: 0.85, green: 0.20, blue: 0.18, alpha: 1)
        public static let suitDark   = UIColor(red: 0.24, green: 0.22, blue: 0.21, alpha: 1)
        public static let shadowWarm = UIColor(red: 0.20, green: 0.13, blue: 0.08, alpha: 0.28)
        public static let tornLip    = UIColor(red: 0.96, green: 0.94, blue: 0.89, alpha: 0.92)
    }

    // MARK: - Deterministic Cache

    private static var cache: [String: UIImage] = [:]
    private static var textureCache: [String: SKTexture] = [:]

    public static func clearCache() {
        cache.removeAll()
        textureCache.removeAll()
    }

    public static func texture(named key: String, scale: CGFloat = 1.0, builder: () -> UIImage) -> SKTexture {
        let fullKey = "\(key)@\(Int(scale))"
        if let existing = textureCache[fullKey] {
            return existing
        }
        let img = image(named: key, builder: builder)
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        textureCache[fullKey] = tex
        return tex
    }

    public static func image(named key: String, builder: () -> UIImage) -> UIImage {
        if let existing = cache[key] {
            return existing
        }
        let built = builder()
        cache[key] = built
        return built
    }

    // MARK: - Asset Overrides for AssetManifest

    /// Returns a smooth, high-res kraft-cardboard replacement for known sprite sheets & props.
    /// High-res images use `scale > 1` so `SKTexture.size()` stays identical in points,
    /// preserving all existing SpriteKit hitboxes and horizontal slice math.
    public static func overrideImage(named name: String) -> UIImage? {
        let key = name.lowercased().hasSuffix(".png") ? String(name.dropLast(4)) : name
        switch key {
        case "player":
            return image(named: "player-v1") { drawPlayerSheet(stage: 0) }
        case "player-stage1":
            return image(named: "player-s1") { drawPlayerSheet(stage: 1) }
        case "player-stage2":
            return image(named: "player-s2") { drawPlayerSheet(stage: 2) }
        case "player-stage3":
            return image(named: "player-s3") { drawPlayerSheet(stage: 3) }
        case "player-stage4":
            return image(named: "player-s4") { drawPlayerSheet(stage: 4) }
        case "obstacles":
            return image(named: "obstacles-v1") { drawObstaclesSheet() }
        case "obstacles2":
            return image(named: "obstacles2-v1") { drawObstaclesAltSheet() }
        case "dove":
            return image(named: "dove-v1") { drawDoveSheet() }
        case "doors":
            return image(named: "doors-v1") { drawDoorSheet() }
        case "smoke":
            return image(named: "smoke-v1") { drawSmokeSheet() }
        case "jet":
            return image(named: "jet-v1") { drawPaperPlane() }
        case "dollar-pickup":
            return image(named: "coffee-cup-pickup") { drawCoffeeCupPickup(winged: false) }
        case "flight-pickup":
            return image(named: "coffee-cup-flight") { drawCoffeeCupPickup(winged: true) }
        case "ac-trimmed":
            return image(named: "ac-v1") { drawACBox() }
        case "access":
            return image(named: "access-v1") { drawAccessBox() }
        case "reservoir-trimmed":
            return image(named: "reservoir-v1") { drawPaperCupWaterTower() }
        case "skylight":
            return image(named: "skylight-v1") { drawSkylight() }
        case "fence-trimmed":
            return image(named: "fence-v1") { drawCardboardFence() }
        case "escape-trimmed-filled":
            return image(named: "escape-v1") { drawFireEscapeTile() }
        case "bomb":
            return image(named: "bomb-v1") { drawCardboardBombSheet() }
        case "walker":
            return image(named: "walker-v1") { drawCardboardWalkerSheet() }
        case "flight-paper-plane":
            return image(named: "flight-plane-v1") { drawPaperPlane() }
        case "flight-coat-wing":
            return image(named: "flight-wing-v1") { drawCardboardWing() }
        case "demo_gibs":
            return image(named: "gibs-v1") { drawCardboardGibs() }
        default:
            return nil
        }
    }

    // MARK: - Deterministic Pseudo-Random

    fileprivate struct MiniRNG {
        var state: UInt64
        init(seed: UInt64) {
            self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        }
        mutating func next() -> UInt64 {
            var x = state
            x ^= x >> 12
            x ^= x << 25
            x ^= x >> 27
            state = x
            return x &* 2_685_821_657_736_338_717
        }
        mutating func unit() -> CGFloat {
            CGFloat(next() % 10_000) / 10_000.0
        }
        mutating func range(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
            lo + (hi - lo) * unit()
        }
    }

    // MARK: - Renderer Helper

    private static func makeRenderer(size: CGSize, scale: CGFloat = 1.0) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format)
    }

    // MARK: - Tactile Kraft & Paper Primitives

    /// Fills `rect` with warm matte kraft cardboard including paper grain speckles,
    /// tiny darker fibers, and subtle corrugation flutes.
    public static func drawKraftCardboard(
        in ctx: CGContext,
        rect: CGRect,
        seed: UInt64,
        baseColor: UIColor = Palette.kraftBase,
        flutesVertical: Bool = true,
        fluteSpacing: CGFloat = 7.0,
        grainCount: Int = 260
    ) {
        var rng = MiniRNG(seed: seed)
        ctx.saveGState()
        ctx.addRect(rect)
        ctx.clip()

        // Base matte gradient (warm desk lamp from top-left)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        baseColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let topColor = UIColor(red: min(1, r + 0.08), green: min(1, g + 0.07), blue: min(1, b + 0.06), alpha: a).cgColor
        let botColor = UIColor(red: max(0, r - 0.08), green: max(0, g - 0.07), blue: max(0, b - 0.06), alpha: a).cgColor
        if let grad = CGGradient(colorsSpace: colorSpace, colors: [topColor, botColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY),
                options: []
            )
        } else {
            ctx.setFillColor(baseColor.cgColor)
            ctx.fill(rect)
        }

        // Subtle corrugation flute shadows showing through the liner paper
        if fluteSpacing > 2 {
            if flutesVertical {
                var x = rect.minX
                while x < rect.maxX {
                    ctx.setFillColor(UIColor(red: 0.24, green: 0.16, blue: 0.09, alpha: 0.065).cgColor)
                    ctx.fill(CGRect(x: x, y: rect.minY, width: fluteSpacing * 0.42, height: rect.height))
                    ctx.setFillColor(UIColor(red: 1.0, green: 0.92, blue: 0.78, alpha: 0.045).cgColor)
                    ctx.fill(CGRect(x: x + fluteSpacing * 0.42, y: rect.minY, width: fluteSpacing * 0.24, height: rect.height))
                    x += fluteSpacing
                }
            } else {
                var y = rect.minY
                while y < rect.maxY {
                    ctx.setFillColor(UIColor(red: 0.24, green: 0.16, blue: 0.09, alpha: 0.06).cgColor)
                    ctx.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: fluteSpacing * 0.42))
                    ctx.setFillColor(UIColor(red: 1.0, green: 0.92, blue: 0.78, alpha: 0.04).cgColor)
                    ctx.fill(CGRect(x: rect.minX, y: y + fluteSpacing * 0.42, width: rect.width, height: fluteSpacing * 0.24))
                    y += fluteSpacing
                }
            }
        }

        // Recycled kraft paper speckles & short fibrous flecks
        for _ in 0..<grainCount {
            let px = rng.range(rect.minX, rect.maxX)
            let py = rng.range(rect.minY, rect.maxY)
            let isDark = rng.unit() < 0.68
            if rng.unit() < 0.25 {
                let len = rng.range(2.0, 5.5)
                let ang = rng.range(0, .pi)
                ctx.setStrokeColor((isDark ? Palette.fluteDark : Palette.fluteLip).withAlphaComponent(isDark ? 0.18 : 0.16).cgColor)
                ctx.setLineWidth(rng.range(0.5, 0.9))
                ctx.move(to: CGPoint(x: px, y: py))
                ctx.addLine(to: CGPoint(x: px + cos(ang) * len, y: py + sin(ang) * len))
                ctx.strokePath()
            } else {
                let sz = rng.range(0.7, 1.8)
                ctx.setFillColor((isDark ? Palette.fluteDark : Palette.fluteLip).withAlphaComponent(isDark ? 0.15 : 0.14).cgColor)
                ctx.fillEllipse(in: CGRect(x: px, y: py, width: sz, height: sz))
            }
        }

        ctx.restoreGState()
    }

    /// Draws the signature wavy corrugated cardboard flute edge seen on roof lips and cut box walls.
    public static func drawCorrugatedEdge(in ctx: CGContext, rect: CGRect) {
        ctx.saveGState()
        // Outer liner strips
        ctx.setFillColor(Palette.kraftLight.cgColor)
        ctx.fill(rect)
        ctx.setFillColor(Palette.fluteDark.cgColor)
        let inner = CGRect(x: rect.minX, y: rect.minY + 1.4, width: rect.width, height: max(1, rect.height - 2.8))
        ctx.fill(inner)

        // Wavy kraft inner flute medium
        let wavePath = CGMutablePath()
        let waveStep: CGFloat = 4.6
        let midY = inner.midY
        let amp = max(1.0, inner.height * 0.44)
        var x = rect.minX
        wavePath.move(to: CGPoint(x: x, y: midY))
        while x <= rect.maxX + waveStep {
            let phase = (x - rect.minX) / waveStep * .pi
            let y = midY + sin(phase) * amp
            wavePath.addLine(to: CGPoint(x: x, y: y))
            x += 1.4
        }
        ctx.setStrokeColor(Palette.fluteLip.cgColor)
        ctx.setLineWidth(1.35)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(wavePath)
        ctx.strokePath()

        // Crisp dark outline along top & bottom liners
        ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(1.1)
        ctx.move(to: CGPoint(x: rect.minX, y: rect.minY + 0.6))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + 0.6))
        ctx.move(to: CGPoint(x: rect.minX, y: rect.maxY - 0.6))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 0.6))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Draws a translucent beige masking tape strip with jagged torn ends and subtle shadow.
    public static func drawMaskingTape(
        in ctx: CGContext,
        center: CGPoint,
        size: CGSize,
        angle: CGFloat,
        seed: UInt64
    ) {
        var rng = MiniRNG(seed: seed)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)

        let hw = size.width * 0.5
        let hh = size.height * 0.5
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -hw, y: -hh))
        path.addLine(to: CGPoint(x: hw, y: -hh + rng.range(-0.6, 0.6)))
        // Right torn edge
        let steps = 5
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let jitter = rng.range(-1.6, 1.4)
            path.addLine(to: CGPoint(x: hw + jitter, y: -hh + t * size.height))
        }
        path.addLine(to: CGPoint(x: -hw, y: hh + rng.range(-0.6, 0.6)))
        // Left torn edge
        for i in (0..<steps).reversed() {
            let t = CGFloat(i) / CGFloat(steps)
            let jitter = rng.range(-1.4, 1.6)
            path.addLine(to: CGPoint(x: -hw + jitter, y: -hh + t * size.height))
        }
        path.closeSubpath()

        // Soft contact shadow
        ctx.saveGState()
        ctx.translateBy(x: 1.0, y: 1.3)
        ctx.addPath(path)
        ctx.setFillColor(Palette.tapeShadow.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Translucent crepe paper body
        ctx.addPath(path)
        ctx.setFillColor(Palette.tapeBase.cgColor)
        ctx.fillPath()

        // Faint horizontal crepe ridges
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.24).cgColor)
        ctx.setLineWidth(0.7)
        var rx = -hw + 2
        while rx < hw {
            ctx.move(to: CGPoint(x: rx, y: -hh))
            ctx.addLine(to: CGPoint(x: rx + rng.range(-1, 1), y: hh))
            rx += rng.range(3.0, 5.2)
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Subtle rim
        ctx.addPath(path)
        ctx.setStrokeColor(Palette.tapeEdge.cgColor)
        ctx.setLineWidth(0.65)
        ctx.strokePath()

        ctx.restoreGState()
    }

    /// Draws a slightly imperfect torn-edge construction paper scrap with soft drop shadow.
    public static func drawTornPaperScrap(
        in ctx: CGContext,
        rect: CGRect,
        color: UIColor,
        seed: UInt64,
        tilt: CGFloat = 0,
        tearBottom: Bool = true,
        drawShadow: Bool = true
    ) {
        var rng = MiniRNG(seed: seed)
        ctx.saveGState()
        ctx.translateBy(x: rect.midX, y: rect.midY)
        ctx.rotate(by: tilt)

        let hw = rect.width * 0.5
        let hh = rect.height * 0.5

        let path = CGMutablePath()
        path.move(to: CGPoint(x: -hw + rng.range(-0.6, 0.8), y: -hh + rng.range(-0.6, 0.6)))
        path.addLine(to: CGPoint(x: hw + rng.range(-0.8, 0.6), y: -hh + rng.range(-0.6, 0.6)))
        // Slightly ragged right edge
        for i in 1...4 {
            let t = CGFloat(i) / 4.0
            path.addLine(to: CGPoint(x: hw + rng.range(-0.8, 1.0), y: -hh + t * rect.height))
        }
        // Torn bottom edge
        if tearBottom {
            let segs = max(4, Int(rect.width / 5))
            for i in (0..<segs).reversed() {
                let t = CGFloat(i) / CGFloat(segs)
                let jitter = (i == 0 || i == segs) ? 0 : rng.range(-1.6, 1.9)
                path.addLine(to: CGPoint(x: -hw + t * rect.width, y: hh + jitter))
            }
        } else {
            path.addLine(to: CGPoint(x: -hw, y: hh))
        }
        // Left edge
        for i in (0..<4).reversed() {
            let t = CGFloat(i) / 4.0
            path.addLine(to: CGPoint(x: -hw + rng.range(-1.0, 0.8), y: -hh + t * rect.height))
        }
        path.closeSubpath()

        if drawShadow {
            ctx.saveGState()
            ctx.translateBy(x: 1.5, y: 2.0)
            ctx.addPath(path)
            ctx.setFillColor(Palette.shadowWarm.cgColor)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // Pale torn fibrous lip peeking at the bottom
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 0.7)
        ctx.addPath(path)
        ctx.setFillColor(Palette.tornLip.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()

        ctx.restoreGState()
    }

    /// Draws hand-sketched dark charcoal marker brick clusters onto a cardboard facade.
    public static func drawMarkerBrickCluster(in ctx: CGContext, origin: CGPoint, seed: UInt64) {
        var rng = MiniRNG(seed: seed)
        ctx.saveGState()
        ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.72).cgColor)
        ctx.setLineWidth(1.25)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let brickW: CGFloat = 10
        let brickH: CGFloat = 5.5
        for row in 0..<3 {
            let count = row == 1 ? 3 : 2
            let offsetX: CGFloat = (row % 2 == 1) ? -4 : 0
            for col in 0..<count {
                if rng.unit() < 0.22 { continue }
                let bx = origin.x + offsetX + CGFloat(col) * brickW + rng.range(-0.6, 0.6)
                let by = origin.y + CGFloat(row) * brickH + rng.range(-0.4, 0.4)
                let r = CGRect(x: bx, y: by, width: brickW - 1.2, height: brickH - 0.8)
                ctx.stroke(r)
            }
        }
        ctx.restoreGState()
    }

    /// Draws a hand-drawn marker fire escape balcony and diagonal stair ladder.
    public static func drawMarkerFireEscape(in ctx: CGContext, balcony: CGRect, dropHeight: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Balcony floor
        ctx.move(to: CGPoint(x: balcony.minX, y: balcony.maxY))
        ctx.addLine(to: CGPoint(x: balcony.maxX, y: balcony.maxY))
        // Top railing
        ctx.move(to: CGPoint(x: balcony.minX, y: balcony.minY))
        ctx.addLine(to: CGPoint(x: balcony.maxX, y: balcony.minY))
        // Vertical pickets
        let pickets = max(4, Int(balcony.width / 6))
        for i in 0...pickets {
            let x = balcony.minX + CGFloat(i) / CGFloat(pickets) * balcony.width
            ctx.move(to: CGPoint(x: x, y: balcony.minY))
            ctx.addLine(to: CGPoint(x: x, y: balcony.maxY))
        }
        // Diagonal stair down to lower floor
        let stairTop = CGPoint(x: balcony.midX + 4, y: balcony.maxY)
        let stairBot = CGPoint(x: balcony.midX - 18, y: balcony.maxY + dropHeight)
        ctx.move(to: stairTop)
        ctx.addLine(to: stairBot)
        ctx.move(to: CGPoint(x: stairTop.x + 8, y: stairTop.y))
        ctx.addLine(to: CGPoint(x: stairBot.x + 8, y: stairBot.y))
        // Steps
        let steps = 5
        for i in 1..<steps {
            let t = CGFloat(i) / CGFloat(steps)
            let sx = stairTop.x + (stairBot.x - stairTop.x) * t
            let sy = stairTop.y + (stairBot.y - stairTop.y) * t
            ctx.move(to: CGPoint(x: sx, y: sy))
            ctx.addLine(to: CGPoint(x: sx + 8, y: sy))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Draws a cute silver pushpin/brad holding up a cloud or cardboard tab.
    public static func drawPushpin(in ctx: CGContext, center: CGPoint, radius: CGFloat = 4.2) {
        ctx.saveGState()
        // Drop shadow
        ctx.setFillColor(UIColor(red: 0.16, green: 0.12, blue: 0.08, alpha: 0.30).cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - radius + 1.8, y: center.y - radius + 2.2, width: radius * 2, height: radius * 2))
        // Metallic body
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.setFillColor(Palette.pinDark.cgColor)
        ctx.fillEllipse(in: rect)
        let inner = rect.insetBy(dx: 0.7, dy: 0.7)
        ctx.setFillColor(Palette.pinLight.cgColor)
        ctx.fillEllipse(in: inner)
        // Specular glint
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - radius * 0.45, y: center.y - radius * 0.48, width: radius * 0.65, height: radius * 0.55))
        ctx.restoreGState()
    }

    // MARK: - Building Facade Panel

    /// Generates a rich full-building corrugated kraft cardboard facade panel with:
    /// - exposed wavy corrugated flute edge along the roof lip
    /// - translucent beige masking tape strips holding corners & roof down
    /// - torn-edge colored construction-paper windows (yellow / cream / blue)
    /// - hand-drawn charcoal marker brick clusters & fire escape balcony
    public static func buildingFacadeTexture(
        size: CGSize,
        seed: UInt64,
        isHallway: Bool,
        isCracked: Bool,
        isNight: Bool
    ) -> SKTexture {
        let w = min(640, max(64, Int((size.width / 64).rounded()) * 64))
        let h = min(512, max(64, Int((size.height / 64).rounded()) * 64))
        let bucket = seed % 3
        let key = "bldg-\(w)x\(h)-\(bucket)-\(isHallway ? 1 : 0)-\(isCracked ? 1 : 0)-\(isNight ? 1 : 0)"
        return texture(named: key) {
            let renderer = makeRenderer(size: CGSize(width: w, height: h), scale: 1.0)
            return renderer.image { rc in
                let ctx = rc.cgContext
                var rng = MiniRNG(seed: seed)
                let rect = CGRect(x: 0, y: 0, width: w, height: h)

                // Main kraft cardboard wall
                let tonePick = rng.unit()
                let baseColor = tonePick < 0.33 ? Palette.kraftLight : (tonePick < 0.66 ? Palette.kraftBase : Palette.kraftMid)
                drawKraftCardboard(
                    in: ctx,
                    rect: rect,
                    seed: seed,
                    baseColor: isNight ? baseColor.blended(with: Palette.skyNavyNight, fraction: 0.32) : baseColor,
                    flutesVertical: true,
                    fluteSpacing: 6.5,
                    grainCount: min(900, max(220, (w * h) / 280))
                )

                // Slight dark marker side borders (hand-cut cardboard edge)
                ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.72).cgColor)
                ctx.setLineWidth(1.6)
                ctx.stroke(rect.insetBy(dx: 0.8, dy: 0.8))

                // Subtle darker inner seam shadow along left & right box folds
                ctx.setFillColor(UIColor(red: 0.25, green: 0.16, blue: 0.08, alpha: 0.18).cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: 6, height: h))
                ctx.fill(CGRect(x: CGFloat(w) - 6, y: 0, width: 6, height: CGFloat(h)))

                // Exposed corrugated flute roof lip along top edge!
                let lipH: CGFloat = isHallway ? 10 : 12
                drawCorrugatedEdge(in: ctx, rect: CGRect(x: 0, y: 0, width: CGFloat(w), height: lipH))

                // Subtle contact shadow directly beneath the roof overhang lip
                ctx.setFillColor(Palette.shadowWarm.cgColor)
                ctx.fill(CGRect(x: 0, y: lipH, width: CGFloat(w), height: 5))

                // Torn-edge construction paper windows!
                let winW: CGFloat = 22
                let winH: CGFloat = 28
                let colStep: CGFloat = 38
                let rowStep: CGFloat = 46
                let startY: CGFloat = lipH + 22
                let maxCols = max(1, Int((CGFloat(w) - 24) / colStep))
                let usedW = CGFloat(maxCols - 1) * colStep + winW
                let startX = (CGFloat(w) - usedW) * 0.5

                var windowCenters: [CGPoint] = []
                var rowY = startY
                var rowIdx = 0
                while rowY + winH < CGFloat(h) - 18 && rowIdx < 7 {
                    for col in 0..<maxCols {
                        let wx = startX + CGFloat(col) * colStep + rng.range(-1.8, 1.8)
                        let wy = rowY + rng.range(-1.6, 1.6)
                        let wRect = CGRect(x: wx, y: wy, width: winW, height: winH)
                        let tilt = rng.range(-0.045, 0.045)
                        let styleRoll = rng.unit()
                        let paperColor: UIColor
                        let drawMullions: Bool
                        if isNight {
                            if styleRoll < 0.42 {
                                paperColor = Palette.winGlow
                                drawMullions = true
                            } else if styleRoll < 0.70 {
                                paperColor = Palette.winYellow
                                drawMullions = true
                            } else {
                                paperColor = Palette.winGrey
                                drawMullions = true
                            }
                        } else {
                            if styleRoll < 0.44 {
                                paperColor = Palette.winYellow
                                drawMullions = rng.unit() < 0.35
                            } else if styleRoll < 0.72 {
                                paperColor = Palette.winBlue
                                drawMullions = true
                            } else {
                                paperColor = Palette.winCream
                                drawMullions = rng.unit() < 0.6
                            }
                        }

                        drawTornPaperScrap(
                            in: ctx,
                            rect: wRect,
                            color: paperColor,
                            seed: seed &+ UInt64(rowIdx * 31 + col * 17),
                            tilt: tilt,
                            tearBottom: true
                        )

                        // Tiny cardboard window sill
                        ctx.saveGState()
                        ctx.translateBy(x: wRect.midX, y: wRect.maxY + 1.5)
                        ctx.rotate(by: tilt)
                        ctx.setFillColor(Palette.kraftLight.cgColor)
                        ctx.fill(CGRect(x: -winW * 0.56, y: -1.5, width: winW * 1.12, height: 3.4))
                        ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.7).cgColor)
                        ctx.setLineWidth(0.9)
                        ctx.stroke(CGRect(x: -winW * 0.56, y: -1.5, width: winW * 1.12, height: 3.4))
                        ctx.restoreGState()

                        if drawMullions {
                            ctx.saveGState()
                            ctx.translateBy(x: wRect.midX, y: wRect.midY)
                            ctx.rotate(by: tilt)
                            ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.84).cgColor)
                            ctx.setLineWidth(1.3)
                            ctx.stroke(CGRect(x: -winW * 0.46, y: -winH * 0.46, width: winW * 0.92, height: winH * 0.92))
                            ctx.move(to: CGPoint(x: 0, y: -winH * 0.46))
                            ctx.addLine(to: CGPoint(x: 0, y: winH * 0.44))
                            ctx.move(to: CGPoint(x: -winW * 0.46, y: 0))
                            ctx.addLine(to: CGPoint(x: winW * 0.46, y: 0))
                            ctx.strokePath()
                            ctx.restoreGState()
                        }

                        windowCenters.append(CGPoint(x: wRect.midX, y: wRect.midY))
                    }
                    rowY += rowStep
                    rowIdx += 1
                }

                // Hand-drawn charcoal marker brick clusters scattered across the cardboard wall
                let clusterCount = max(2, min(8, (w * h) / 14_000))
                for i in 0..<clusterCount {
                    let cx = rng.range(10, max(12, CGFloat(w) - 38))
                    let cy = rng.range(lipH + 8, max(lipH + 14, min(CGFloat(h) - 24, 150)))
                    drawMarkerBrickCluster(in: ctx, origin: CGPoint(x: cx, y: cy), seed: seed &+ UInt64(i * 97))
                }

                // Hand-drawn marker fire escape on taller buildings
                if h > 110 && w > 90 && rng.unit() < 0.72 {
                    let bx = rng.range(18, max(20, CGFloat(w) - 72))
                    let by = lipH + 34
                    let bw = min(54, CGFloat(w) - bx - 10)
                    drawMarkerFireEscape(in: ctx, balcony: CGRect(x: bx, y: by, width: bw, height: 18), dropHeight: 34)
                }

                // Translucent beige masking tape strips visibly holding roof lip & corners!
                if w >= 60 {
                    drawMaskingTape(
                        in: ctx,
                        center: CGPoint(x: rng.range(18, 30), y: lipH + 4),
                        size: CGSize(width: 14, height: 24),
                        angle: rng.range(-0.14, 0.14),
                        seed: seed &+ 501
                    )
                    drawMaskingTape(
                        in: ctx,
                        center: CGPoint(x: CGFloat(w) - rng.range(18, 30), y: lipH + 4),
                        size: CGSize(width: 14, height: 24),
                        angle: rng.range(-0.14, 0.14),
                        seed: seed &+ 502
                    )
                }
                if w >= 180 {
                    drawMaskingTape(
                        in: ctx,
                        center: CGPoint(x: CGFloat(w) * 0.5 + rng.range(-18, 18), y: lipH + 3),
                        size: CGSize(width: 15, height: 22),
                        angle: rng.range(-0.12, 0.12),
                        seed: seed &+ 503
                    )
                }
                // Side tape holding the lower wall flap
                if h > 90 {
                    drawMaskingTape(
                        in: ctx,
                        center: CGPoint(x: rng.range(14, 24), y: lipH + rng.range(52, 74)),
                        size: CGSize(width: 24, height: 12),
                        angle: rng.range(-0.10, 0.10),
                        seed: seed &+ 504
                    )
                }

                // Cracked collapse marker zig-zags
                if isCracked {
                    ctx.setStrokeColor(Palette.markerInk.cgColor)
                    ctx.setLineWidth(2.4)
                    ctx.setLineCap(.round)
                    ctx.move(to: CGPoint(x: CGFloat(w) * 0.35, y: lipH + 2))
                    ctx.addLine(to: CGPoint(x: CGFloat(w) * 0.42, y: lipH + 26))
                    ctx.addLine(to: CGPoint(x: CGFloat(w) * 0.33, y: lipH + 54))
                    ctx.addLine(to: CGPoint(x: CGFloat(w) * 0.46, y: lipH + 88))
                    ctx.strokePath()
                }
            }
        }
    }

    // MARK: - Construction Paper Sky & Torn Horizons

    public static func skyPaperBackdropTexture(size: CGSize, weatherKind: WeatherKind) -> SKTexture {
        let w = max(256, Int(ceil(size.width)))
        let h = max(180, Int(ceil(size.height)))
        let key = "sky-\(w)x\(h)-\(weatherKind.rawValue)"
        return texture(named: key) {
            let renderer = makeRenderer(size: CGSize(width: w, height: h), scale: 1.0)
            return renderer.image { rc in
                let ctx = rc.cgContext
                var rng = MiniRNG(seed: 0xC0FFE1)

                let topColor: UIColor
                let creamColor: UIColor
                switch weatherKind {
                case .neon:
                    topColor = Palette.skyNavyNight
                    creamColor = Palette.skySlateNight
                case .rain:
                    topColor = Palette.skyBlueRain
                    creamColor = Palette.skyCreamRain
                case .snow:
                    topColor = Palette.skyBlueSnow
                    creamColor = Palette.skyCreamSnow
                default:
                    topColor = Palette.skyBlueDay
                    creamColor = Palette.skyCreamDay
                }

                // Bottom construction-paper base sheet (warm cream)
                ctx.setFillColor(creamColor.cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                drawPaperSpeckles(in: ctx, rect: CGRect(x: 0, y: 0, width: w, height: h), count: 320, seed: 44)

                // Layered torn-edge blue construction paper sky band across the upper sky
                let bandPath = CGMutablePath()
                let baseY = CGFloat(h) * 0.62
                bandPath.move(to: CGPoint(x: 0, y: 0))
                bandPath.addLine(to: CGPoint(x: w, y: 0))
                bandPath.addLine(to: CGPoint(x: CGFloat(w), y: baseY - 12))
                var x = CGFloat(w)
                while x >= 0 {
                    let wave = sin(x * 0.012) * 14 + cos(x * 0.031) * 6 + rng.range(-3.0, 3.0)
                    bandPath.addLine(to: CGPoint(x: x, y: baseY + wave))
                    x -= 14
                }
                bandPath.closeSubpath()

                // Soft studio drop shadow cast by the blue sheet onto the cream base
                ctx.saveGState()
                ctx.translateBy(x: 2.0, y: 4.0)
                ctx.addPath(bandPath)
                ctx.setFillColor(UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 0.18).cgColor)
                ctx.fillPath()
                ctx.restoreGState()

                // White/pale torn fiber edge lip
                ctx.saveGState()
                ctx.translateBy(x: 0, y: 1.6)
                ctx.addPath(bandPath)
                ctx.setFillColor(Palette.tornLip.cgColor)
                ctx.fillPath()
                ctx.restoreGState()

                ctx.addPath(bandPath)
                ctx.setFillColor(topColor.cgColor)
                ctx.fillPath()

                ctx.saveGState()
                ctx.addPath(bandPath)
                ctx.clip()
                drawPaperSpeckles(in: ctx, rect: CGRect(x: 0, y: 0, width: w, height: h), count: 280, seed: 99)
                // Vertical overlapping paper sheet seam (just like the concept photo!)
                let seamX = CGFloat(w) * 0.30
                ctx.setFillColor(UIColor.black.withAlphaComponent(0.06).cgColor)
                ctx.fill(CGRect(x: seamX, y: 0, width: 3, height: CGFloat(h)))
                ctx.setFillColor(UIColor.white.withAlphaComponent(0.10).cgColor)
                ctx.fill(CGRect(x: seamX - 1.5, y: 0, width: 1.5, height: CGFloat(h)))
                ctx.restoreGState()

                // Night extras: taped cream-yellow paper moon & crinkled foil stars!
                if weatherKind == .neon {
                    let moonCenter = CGPoint(x: CGFloat(w) * 0.78, y: CGFloat(h) * 0.24)
                    ctx.saveGState()
                    ctx.setFillColor(UIColor.black.withAlphaComponent(0.28).cgColor)
                    ctx.fillEllipse(in: CGRect(x: moonCenter.x - 28, y: moonCenter.y - 26, width: 58, height: 58))
                    ctx.setFillColor(Palette.winGlow.cgColor)
                    ctx.fillEllipse(in: CGRect(x: moonCenter.x - 29, y: moonCenter.y - 29, width: 58, height: 58))
                    ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.4).cgColor)
                    ctx.setLineWidth(1.5)
                    ctx.strokeEllipse(in: CGRect(x: moonCenter.x - 29, y: moonCenter.y - 29, width: 58, height: 58))
                    ctx.restoreGState()
                    drawMaskingTape(in: ctx, center: CGPoint(x: moonCenter.x, y: moonCenter.y - 29), size: CGSize(width: 20, height: 9), angle: 0.14, seed: 771)
                    // Simple paper stars
                    for i in 0..<18 {
                        let sx = rng.range(24, CGFloat(w) - 24)
                        let sy = rng.range(16, baseY - 22)
                        let r = rng.range(2.2, 4.4)
                        drawStar(in: ctx, center: CGPoint(x: sx, y: sy), radius: r, color: i % 3 == 0 ? Palette.winGlow : Palette.paperWhite)
                    }
                }
            }
        }
    }

    private static func drawPaperSpeckles(in ctx: CGContext, rect: CGRect, count: Int, seed: UInt64) {
        var rng = MiniRNG(seed: seed)
        for _ in 0..<count {
            let x = rng.range(rect.minX, rect.maxX)
            let y = rng.range(rect.minY, rect.maxY)
            let sz = rng.range(0.7, 1.8)
            let dark = rng.unit() < 0.55
            ctx.setFillColor((dark ? UIColor.black : UIColor.white).withAlphaComponent(dark ? 0.04 : 0.08).cgColor)
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: sz, height: sz))
        }
    }

    private static func drawStar(in ctx: CGContext, center: CGPoint, radius: CGFloat, color: UIColor) {
        let p = CGMutablePath()
        for i in 0..<8 {
            let r = (i % 2 == 0) ? radius : radius * 0.42
            let a = CGFloat(i) * .pi / 4.0 - .pi / 2.0
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        ctx.addPath(p)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    // MARK: - Pinned Fluffy White Paper & Cotton Clouds

    public static func cottonCloudTexture(seed: UInt64, width: CGFloat = 156, height: CGFloat = 78) -> SKTexture {
        let w = Int(ceil(width))
        let h = Int(ceil(height))
        let key = "cloud-\(w)x\(h)-\(seed % 100)"
        return texture(named: key) {
            let renderer = makeRenderer(size: CGSize(width: w, height: h), scale: 1.0)
            return renderer.image { rc in
                let ctx = rc.cgContext
                var rng = MiniRNG(seed: seed)

                // Flat cut-out white paper cloud backing
                let p = CGMutablePath()
                let cy = CGFloat(h) * 0.64
                p.move(to: CGPoint(x: 16, y: cy))
                let puffs: [(cx: CGFloat, cy: CGFloat, r: CGFloat)] = [
                    (38, cy - 10, 22),
                    (66, cy - 22, 28),
                    (98, cy - 16, 25),
                    (124, cy - 6, 20)
                ]
                ctx.saveGState()
                // Soft warm studio drop shadow
                ctx.translateBy(x: 3.0, y: 5.5)
                ctx.setFillColor(UIColor(red: 0.14, green: 0.12, blue: 0.10, alpha: 0.20).cgColor)
                for puff in puffs {
                    ctx.fillEllipse(in: CGRect(x: puff.cx - puff.r, y: puff.cy - puff.r, width: puff.r * 2, height: puff.r * 2))
                }
                ctx.fill(CGRect(x: 24, y: cy - 10, width: 112, height: 18))
                ctx.restoreGState()

                // Cut white cardstock cloud shape
                ctx.setFillColor(Palette.cloudPaper.cgColor)
                for puff in puffs {
                    ctx.fillEllipse(in: CGRect(x: puff.cx - puff.r, y: puff.cy - puff.r, width: puff.r * 2, height: puff.r * 2))
                }
                ctx.fill(CGRect(x: 24, y: cy - 10, width: 112, height: 18))

                // Subtle cut edge
                ctx.setStrokeColor(UIColor(red: 0.72, green: 0.70, blue: 0.66, alpha: 0.35).cgColor)
                ctx.setLineWidth(1.0)
                for puff in puffs {
                    ctx.strokeEllipse(in: CGRect(x: puff.cx - puff.r, y: puff.cy - puff.r, width: puff.r * 2, height: puff.r * 2))
                }
                _ = p

                // Fluffy glued cotton ball puffs across the bottom-front!
                for i in 0..<24 {
                    let fx = rng.range(28, 128)
                    let fy = rng.range(cy - 18, cy + 4)
                    let fr = rng.range(8, 16)
                    let alpha = rng.range(0.45, 0.85)
                    let shade = (i % 3 == 0) ? Palette.cloudShade : Palette.cloudPaper
                    ctx.setFillColor(shade.withAlphaComponent(alpha).cgColor)
                    ctx.fillEllipse(in: CGRect(x: fx - fr, y: fy - fr * 0.7, width: fr * 2, height: fr * 1.4))
                }

                // Cute shiny silver pushpin at the top peak!
                drawPushpin(in: ctx, center: CGPoint(x: 78 + rng.range(-8, 8), y: 20), radius: 4.3)
            }
        }
    }

    // MARK: - Cardboard Cutout Skyline (Empire State Building, Statue of Liberty & Towers)

    public static func skylineTexture(
        size: CGSize,
        layer: Int, // 0 = far cardboard silhouette, 1 = mid detailed kraft cutouts
        city: GameCity,
        seed: UInt64,
        isNight: Bool
    ) -> SKTexture {
        let w = max(256, Int(ceil(size.width)))
        let h = max(80, Int(ceil(size.height)))
        let key = "skyline-\(w)x\(h)-L\(layer)-\(city.rawValue)-\(seed % 99)-\(isNight ? 1 : 0)"
        return texture(named: key) {
            let renderer = makeRenderer(size: CGSize(width: w, height: h), scale: 1.0)
            return renderer.image { rc in
                let ctx = rc.cgContext
                var rng = MiniRNG(seed: seed)

                let baseTone: UIColor
                if layer == 0 {
                    baseTone = isNight ? UIColor(red: 0.34, green: 0.33, blue: 0.36, alpha: 1) : Palette.kraftLight
                } else {
                    baseTone = isNight ? UIColor(red: 0.42, green: 0.36, blue: 0.30, alpha: 1) : Palette.kraftBase
                }

                // Repeating cardboard towers across the sheet
                var x: CGFloat = -6
                while x < CGFloat(w) + 6 {
                    let bw = rng.range(layer == 0 ? 28 : 42, layer == 0 ? 64 : 88)
                    let bh = rng.range(CGFloat(h) * (layer == 0 ? 0.38 : 0.30), CGFloat(h) * (layer == 0 ? 0.78 : 0.66))
                    let bRect = CGRect(x: x, y: CGFloat(h) - bh, width: bw, height: bh + 4)

                    // Warm desk-lamp drop shadow behind each cutout sheet
                    ctx.saveGState()
                    ctx.translateBy(x: 3.5, y: 2.5)
                    ctx.setFillColor(Palette.shadowWarm.withAlphaComponent(layer == 0 ? 0.16 : 0.24).cgColor)
                    ctx.fill(bRect)
                    ctx.restoreGState()

                    drawKraftCardboard(
                        in: ctx,
                        rect: bRect,
                        seed: seed &+ UInt64(max(1, Int(x * 7))),
                        baseColor: baseTone,
                        flutesVertical: true,
                        fluteSpacing: 6.0,
                        grainCount: layer == 0 ? 28 : 65
                    )

                    ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(layer == 0 ? 0.38 : 0.68).cgColor)
                    ctx.setLineWidth(layer == 0 ? 1.0 : 1.4)
                    ctx.stroke(bRect)

                    // Simple marker windows on mid layer
                    if layer == 1 {
                        let winCols = max(1, Int((bw - 14) / 14))
                        let winRows = max(1, Int((bh - 18) / 18))
                        for r in 0..<min(winRows, 4) {
                            for c in 0..<min(winCols, 4) {
                                let wr = CGRect(x: bRect.minX + 8 + CGFloat(c) * 14, y: bRect.minY + 10 + CGFloat(r) * 16, width: 8, height: 10)
                                if isNight && rng.unit() < 0.48 {
                                    ctx.setFillColor(Palette.winGlow.withAlphaComponent(0.9).cgColor)
                                    ctx.fill(wr)
                                }
                                ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.55).cgColor)
                                ctx.setLineWidth(0.9)
                                ctx.stroke(wr)
                            }
                        }
                        if rng.unit() < 0.32 {
                            drawMaskingTape(in: ctx, center: CGPoint(x: bRect.midX, y: bRect.minY + 3), size: CGSize(width: 14, height: 7), angle: rng.range(-0.18, 0.18), seed: seed &+ UInt64(bitPattern: Int64(x)))
                        }
                    }

                    x += bw - rng.range(4, 14)
                }

                // Signature cardboard cutout Empire State Building & Statue of Liberty on mid layer!
                if layer == 1 && (city == .newYork || city == .losAngeles || city == .chicagoFallback) {
                    drawCutoutEmpireState(in: ctx, baseX: CGFloat(w) * 0.28, bottomY: CGFloat(h), height: CGFloat(h) * 0.96, isNight: isNight)
                    drawCutoutStatueOfLiberty(in: ctx, baseX: CGFloat(w) * 0.68, bottomY: CGFloat(h), height: CGFloat(h) * 0.88, isNight: isNight)
                }
            }
        }
    }

    private static func drawCutoutEmpireState(in ctx: CGContext, baseX: CGFloat, bottomY: CGFloat, height: CGFloat, isNight: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: baseX, y: bottomY)
        ctx.rotate(by: -0.025) // playful handmade tilt

        let tiers: [(w: CGFloat, h: CGFloat)] = [
            (62, height * 0.48),
            (46, height * 0.18),
            (30, height * 0.13),
            (18, height * 0.08),
            (5,  height * 0.13) // spire
        ]

        // Build silhouette path
        let path = CGMutablePath()
        var y: CGFloat = 0
        for (i, tier) in tiers.enumerated() {
            let hw = tier.w * 0.5
            if i == 0 {
                path.move(to: CGPoint(x: -hw, y: y))
            } else {
                path.addLine(to: CGPoint(x: -hw, y: y))
            }
            path.addLine(to: CGPoint(x: -hw, y: y - tier.h))
            y -= tier.h
        }
        for (i, tier) in tiers.reversed().enumerated() {
            let hw = tier.w * 0.5
            if i == 0 {
                path.addLine(to: CGPoint(x: hw, y: y))
            } else {
                path.addLine(to: CGPoint(x: hw, y: y))
            }
            path.addLine(to: CGPoint(x: hw, y: y + tier.h))
            y += tier.h
        }
        path.closeSubpath()

        // Studio drop shadow
        ctx.saveGState()
        ctx.translateBy(x: 4.5, y: 2.0)
        ctx.addPath(path)
        ctx.setFillColor(Palette.shadowWarm.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Kraft fill
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        drawKraftCardboard(
            in: ctx,
            rect: CGRect(x: -40, y: -height, width: 80, height: height),
            seed: 1931,
            baseColor: isNight ? Palette.kraftDark : Palette.kraftLight,
            flutesVertical: true,
            fluteSpacing: 5.5,
            grainCount: 90
        )
        ctx.restoreGState()

        // Hand-drawn vertical Art Deco marker lines
        ctx.addPath(path)
        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.8)
        ctx.strokePath()

        ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(1.1)
        for lx: CGFloat in [-20, -10, 0, 10, 20] {
            ctx.move(to: CGPoint(x: lx, y: -4))
            ctx.addLine(to: CGPoint(x: lx, y: -height * (abs(lx) <= 10 ? 0.65 : 0.46)))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawCutoutStatueOfLiberty(in ctx: CGContext, baseX: CGFloat, bottomY: CGFloat, height: CGFloat, isNight: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: baseX, y: bottomY)
        ctx.rotate(by: 0.02)

        let s = height / 150.0
        let bodyColor = isNight ? Palette.kraftMid : Palette.kraftLight

        // Pedestal
        let ped = CGRect(x: -22 * s, y: -42 * s, width: 44 * s, height: 42 * s)
        let subPed = CGRect(x: -26 * s, y: -14 * s, width: 52 * s, height: 14 * s)
        let capPed = CGRect(x: -25 * s, y: -48 * s, width: 50 * s, height: 7 * s)

        // Shadow offset
        ctx.saveGState()
        ctx.translateBy(x: 4, y: 2)
        ctx.setFillColor(Palette.shadowWarm.cgColor)
        ctx.fill(subPed)
        ctx.fill(ped)
        ctx.fill(capPed)
        ctx.fillEllipse(in: CGRect(x: -14 * s, y: -112 * s, width: 28 * s, height: 66 * s))
        ctx.restoreGState()

        // Fill pedestal kraft
        for r in [subPed, ped, capPed] {
            ctx.setFillColor(bodyColor.cgColor)
            ctx.fill(r)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.5)
            ctx.stroke(r)
        }

        // Robe figure
        let robe = CGMutablePath()
        robe.move(to: CGPoint(x: -15 * s, y: -48 * s))
        robe.addLine(to: CGPoint(x: -11 * s, y: -102 * s))
        robe.addLine(to: CGPoint(x: -6 * s, y: -112 * s))
        robe.addLine(to: CGPoint(x: 6 * s, y: -112 * s))
        robe.addLine(to: CGPoint(x: 13 * s, y: -96 * s))
        robe.addLine(to: CGPoint(x: 16 * s, y: -48 * s))
        robe.closeSubpath()
        ctx.addPath(robe)
        ctx.setFillColor(bodyColor.cgColor)
        ctx.fillPath()
        ctx.addPath(robe)
        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.6)
        ctx.strokePath()

        // Torch arm reaching up
        ctx.setStrokeColor(bodyColor.cgColor)
        ctx.setLineWidth(7 * s)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: -9 * s, y: -102 * s))
        ctx.addLine(to: CGPoint(x: -15 * s, y: -134 * s))
        ctx.strokePath()

        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: -12 * s, y: -104 * s))
        ctx.addLine(to: CGPoint(x: -18 * s, y: -133 * s))
        ctx.move(to: CGPoint(x: -6 * s, y: -102 * s))
        ctx.addLine(to: CGPoint(x: -12 * s, y: -133 * s))
        ctx.strokePath()

        // Torch flame
        ctx.setFillColor(Palette.coffeeCup.cgColor)
        ctx.fillEllipse(in: CGRect(x: -19 * s, y: -146 * s, width: 9 * s, height: 13 * s))
        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: CGRect(x: -19 * s, y: -146 * s, width: 9 * s, height: 13 * s))

        // Head & spiky crown
        ctx.setFillColor(bodyColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: -7 * s, y: -124 * s, width: 14 * s, height: 14 * s))
        ctx.setStrokeColor(Palette.markerInk.cgColor)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: CGRect(x: -7 * s, y: -124 * s, width: 14 * s, height: 14 * s))

        for i in 0..<7 {
            let a = CGFloat(i) / 6.0 * .pi + .pi
            let r1: CGFloat = 6 * s
            let r2: CGFloat = 15 * s
            let cx: CGFloat = 0
            let cy: CGFloat = -119 * s
            ctx.move(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
            ctx.addLine(to: CGPoint(x: cx + cos(a) * r2, y: cy + sin(a) * r2))
        }
        ctx.strokePath()

        // Drape marker folds on robe
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: -5 * s, y: -52 * s))
        ctx.addLine(to: CGPoint(x: -2 * s, y: -104 * s))
        ctx.move(to: CGPoint(x: 4 * s, y: -52 * s))
        ctx.addLine(to: CGPoint(x: 3 * s, y: -100 * s))
        ctx.strokePath()

        ctx.restoreGState()
    }

    // MARK: - Paper-Puppet Office Worker Runner (4× High-Res, 38 frames)

    private static func drawPlayerSheet(stage: Int) -> UIImage {
        let cell: CGFloat = 30
        let scale: CGFloat = 4.0 // 120×120 px per frame, still 30×30 pt in SpriteKit!
        let renderer = makeRenderer(size: CGSize(width: cell * 38, height: cell), scale: scale)
        return renderer.image { rc in
            let ctx = rc.cgContext
            for frame in 0..<38 {
                drawPuppetRunnerFrame(in: ctx, originX: CGFloat(frame) * cell, frame: frame, stage: stage)
            }
        }
    }

    private static func drawPuppetRunnerFrame(in ctx: CGContext, originX: CGFloat, frame: Int, stage: Int) {
        let isRunning = frame <= 15
        let isJumping = frame >= 16 && frame <= 19
        let isFalling = frame >= 20 && frame <= 26
        let isSlide = frame == 28

        let phase: CGFloat = isRunning ? (CGFloat(frame) / 16.0 * .pi * 2.0) : 0
        let swing: CGFloat = isRunning ? sin(phase) : (isJumping ? 0.85 : (isFalling ? -0.45 : 0))
        let bob: CGFloat = isRunning ? abs(sin(phase)) * -1.8 : 0

        ctx.saveGState()
        ctx.translateBy(x: originX + 15, y: 29.0)

        if isSlide {
            ctx.translateBy(x: 0, y: -4)
            ctx.rotate(by: -0.45)
        } else if isJumping {
            ctx.translateBy(x: 0, y: -2.2)
            ctx.rotate(by: 0.10)
        } else if isFalling {
            ctx.rotate(by: -0.06)
        } else {
            ctx.translateBy(x: 0, y: bob)
            ctx.rotate(by: 0.12)
        }

        let ink = Palette.markerInk
        let white = Palette.paperWhite

        func paperLimb(from p0: CGPoint, to p1: CGPoint, width: CGFloat, fill: UIColor) {
            let ang = atan2(p1.y - p0.y, p1.x - p0.x)
            let len = hypot(p1.x - p0.x, p1.y - p0.y)
            ctx.saveGState()
            ctx.translateBy(x: p0.x, y: p0.y)
            ctx.rotate(by: ang)
            let r = CGRect(x: -width * 0.35, y: -width * 0.5, width: len + width * 0.7, height: width)
            let bp = UIBezierPath(roundedRect: r, cornerRadius: width * 0.45).cgPath
            ctx.addPath(bp)
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath()
            ctx.addPath(bp)
            ctx.setStrokeColor(ink.cgColor)
            ctx.setLineWidth(1.05)
            ctx.strokePath()
            // Tiny brass/silver paper-puppet brad joint dot
            ctx.setFillColor(Palette.markerInk.withAlphaComponent(0.65).cgColor)
            ctx.fillEllipse(in: CGRect(x: -0.75, y: -0.75, width: 1.5, height: 1.5))
            ctx.restoreGState()
        }

        let hip = CGPoint(x: 0, y: -10.5)
        let shoulder = CGPoint(x: 0.4, y: -18.5)

        // Back leg & back arm
        let backKnee = CGPoint(x: hip.x - swing * 4.5, y: hip.y + 4.8)
        let backFoot = CGPoint(x: backKnee.x - swing * 3.8 - 1.5, y: backKnee.y + 5.0)
        paperLimb(from: hip, to: backKnee, width: 3.1, fill: UIColor(red: 0.89, green: 0.88, blue: 0.85, alpha: 1))
        paperLimb(from: backKnee, to: backFoot, width: 2.7, fill: UIColor(red: 0.89, green: 0.88, blue: 0.85, alpha: 1))

        let backHand = CGPoint(x: shoulder.x - swing * 5.0 - 2.0, y: shoulder.y + 4.5)
        paperLimb(from: shoulder, to: backHand, width: 2.5, fill: UIColor(red: 0.91, green: 0.90, blue: 0.87, alpha: 1))

        // Kraft cardboard briefcase in back hand (stage 0)
        if stage == 0 {
            let bc = CGRect(x: backHand.x - 4.0, y: backHand.y + 0.5, width: 6.4, height: 4.8)
            ctx.setFillColor(Palette.kraftBase.cgColor)
            ctx.fill(bc)
            ctx.setStrokeColor(ink.cgColor)
            ctx.setLineWidth(0.75)
            ctx.stroke(bc)
            // Handle
            ctx.stroke(CGRect(x: bc.midX - 1.3, y: bc.minY - 1.2, width: 2.6, height: 1.4))
        }

        // Front leg
        let frontKnee = CGPoint(x: hip.x + swing * 5.2 + 1.0, y: hip.y + 4.2)
        let frontFoot = CGPoint(x: frontKnee.x + swing * 3.2 + 0.5, y: frontKnee.y + 5.0)
        paperLimb(from: hip, to: frontKnee, width: 3.3, fill: white)
        paperLimb(from: frontKnee, to: frontFoot, width: 2.8, fill: white)

        // White paper torso shirt cutout
        let torsoRect = CGRect(x: -4.2, y: -19.2, width: 8.8, height: 9.8)
        let torsoPath = UIBezierPath(roundedRect: torsoRect, cornerRadius: 1.8).cgPath
        ctx.addPath(torsoPath)
        ctx.setFillColor(white.cgColor)
        ctx.fillPath()
        ctx.addPath(torsoPath)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.1)
        ctx.strokePath()

        // Signature bright RED TIE fluttering back!
        let tiePath = CGMutablePath()
        tiePath.move(to: CGPoint(x: 1.2, y: -18.5))
        tiePath.addLine(to: CGPoint(x: 2.2, y: -17.5))
        tiePath.addLine(to: CGPoint(x: -2.0 - swing * 1.4, y: -12.6))
        tiePath.addLine(to: CGPoint(x: -3.2 - swing * 1.4, y: -14.2))
        tiePath.closeSubpath()
        ctx.addPath(tiePath)
        ctx.setFillColor(Palette.redTie.cgColor)
        ctx.fillPath()
        ctx.addPath(tiePath)
        ctx.setStrokeColor(ink.withAlphaComponent(0.7).cgColor)
        ctx.setLineWidth(0.5)
        ctx.strokePath()

        // Front arm
        let frontElbow = CGPoint(x: shoulder.x + swing * 3.5 + 1.5, y: shoulder.y + 3.0)
        let frontHand = CGPoint(x: frontElbow.x + 2.8, y: frontElbow.y - (isJumping ? 4.2 : 1.8))
        paperLimb(from: shoulder, to: frontElbow, width: 2.6, fill: white)
        paperLimb(from: frontElbow, to: frontHand, width: 2.4, fill: white)

        // Charming white-paper head with swoopy hair tuft & happy smile!
        let headRect = CGRect(x: -4.8, y: -28.0, width: 10.6, height: 9.8)
        ctx.setFillColor(white.cgColor)
        ctx.fillEllipse(in: headRect)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.1)
        ctx.strokeEllipse(in: headRect)

        // Swoopy hair tuft
        let hair = CGMutablePath()
        hair.move(to: CGPoint(x: -4.6, y: -23.0))
        hair.addLine(to: CGPoint(x: -5.4, y: -26.8))
        hair.addLine(to: CGPoint(x: -1.6, y: -28.8))
        hair.addLine(to: CGPoint(x: 2.6, y: -29.2))
        hair.addLine(to: CGPoint(x: 5.8, y: -27.2))
        hair.addLine(to: CGPoint(x: 3.4, y: -25.8))
        hair.closeSubpath()
        ctx.addPath(hair)
        ctx.setFillColor(white.cgColor)
        ctx.fillPath()
        ctx.addPath(hair)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokePath()

        // Cute eyes & open happy smile
        ctx.setFillColor(ink.cgColor)
        ctx.fillEllipse(in: CGRect(x: 1.4, y: -24.6, width: 1.3, height: 1.6))
        ctx.fillEllipse(in: CGRect(x: 3.8, y: -24.4, width: 1.2, height: 1.5))
        ctx.move(to: CGPoint(x: 1.5, y: -21.6))
        ctx.addQuadCurve(to: CGPoint(x: 4.5, y: -21.6), control: CGPoint(x: 3.1, y: -20.0))
        ctx.setLineWidth(0.85)
        ctx.strokePath()

        ctx.restoreGState()
    }

    // MARK: - Boxy Corrugated Cardboard Chase Boss (4× High-Res)

    public static func chaseBossImage(pose: ChaseBossPose) -> UIImage {
        let key = "boss-\(pose)"
        return image(named: key) {
            let size = CGSize(width: 48, height: 64)
            let renderer = makeRenderer(size: size, scale: 4.0)
            return renderer.image { rc in
                let ctx = rc.cgContext
                let isRun: Int? = {
                    if case .run(let f) = pose { return f }
                    return nil
                }()
                let bob: CGFloat = (isRun ?? 0) % 2 == 1 ? -1.8 : 0
                let stride: CGFloat = {
                    switch isRun {
                    case 0: return 5
                    case 1: return 1
                    case 2: return -5
                    case 3: return -1
                    default: return 0
                    }
                }()

                ctx.saveGState()
                ctx.translateBy(x: 0, y: bob)

                // Boxy cardboard legs
                let backLeg = CGRect(x: 14 - stride * 0.6, y: 44, width: 9, height: 18)
                let frontLeg = CGRect(x: 24 + stride * 0.6, y: 44, width: 9, height: 18)
                for leg in [backLeg, frontLeg] {
                    drawKraftCardboard(in: ctx, rect: leg, seed: 801, baseColor: Palette.kraftMid, flutesVertical: true, fluteSpacing: 3.5, grainCount: 16)
                    ctx.setStrokeColor(Palette.markerInk.cgColor)
                    ctx.setLineWidth(1.2)
                    ctx.stroke(leg)
                }

                // Oversized boxy corrugated cardboard torso in dark marker suit
                let torso = CGRect(x: 10, y: 21, width: 26, height: 24)
                drawKraftCardboard(in: ctx, rect: torso, seed: 802, baseColor: Palette.kraftBase, flutesVertical: true, fluteSpacing: 3.8, grainCount: 45)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.4)
                ctx.stroke(torso)
                // Side corrugated edge strip
                drawCorrugatedEdge(in: ctx, rect: CGRect(x: 6, y: 22, width: 4.5, height: 22))
                // Suit lapels & tie drawn with charcoal marker
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.4)
                ctx.move(to: CGPoint(x: 18, y: 21))
                ctx.addLine(to: CGPoint(x: 23, y: 34))
                ctx.addLine(to: CGPoint(x: 28, y: 21))
                ctx.strokePath()
                ctx.setFillColor(Palette.markerInk.cgColor)
                ctx.fill(CGRect(x: 21.8, y: 23, width: 2.6, height: 10))

                // Arm waving a taped paper clipboard!
                let armRect = CGRect(x: 34, y: 22, width: 10, height: 6)
                drawKraftCardboard(in: ctx, rect: armRect, seed: 803, baseColor: Palette.kraftLight, flutesVertical: false, fluteSpacing: 3.0, grainCount: 12)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.1)
                ctx.stroke(armRect)
                let clipBoard = CGRect(x: 39, y: 12, width: 8, height: 12)
                ctx.setFillColor(Palette.kraftLight.cgColor)
                ctx.fill(clipBoard)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.stroke(clipBoard)
                ctx.setFillColor(Palette.paperWhite.cgColor)
                ctx.fill(clipBoard.insetBy(dx: 1.2, dy: 1.8))

                // Boxy corrugated head with grumpy marker eyebrows!
                let head = CGRect(x: 11, y: 4, width: 24, height: 18)
                drawKraftCardboard(in: ctx, rect: head, seed: 804, baseColor: Palette.kraftBase, flutesVertical: true, fluteSpacing: 3.8, grainCount: 40)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.4)
                ctx.stroke(head)
                drawCorrugatedEdge(in: ctx, rect: CGRect(x: 7, y: 5, width: 4, height: 16))
                // Hair side patch
                ctx.setFillColor(Palette.markerInk.cgColor)
                ctx.fill(CGRect(x: 11, y: 4, width: 7, height: 6))
                // Angry eyebrows & scowl
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.6)
                ctx.move(to: CGPoint(x: 20, y: 9))
                ctx.addLine(to: CGPoint(x: 25, y: 11.5))
                ctx.move(to: CGPoint(x: 32, y: 9))
                ctx.addLine(to: CGPoint(x: 27, y: 11.5))
                ctx.strokePath()
                ctx.setFillColor(Palette.markerInk.cgColor)
                ctx.fillEllipse(in: CGRect(x: 22, y: 12, width: 2.2, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: 28, y: 12, width: 2.2, height: 2.2))
                ctx.move(to: CGPoint(x: 21, y: 18))
                ctx.addQuadCurve(to: CGPoint(x: 31, y: 18), control: CGPoint(x: 26, y: 15.2))
                ctx.strokePath()

                ctx.restoreGState()
            }
        }
    }

    // MARK: - Rooftop Props & Collectibles

    /// Paper-cup water tower on toothpick stilts with a strip of masking tape!
    private static func drawPaperCupWaterTower() -> UIImage {
        let size = CGSize(width: 76, height: 120)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            // Toothpick / wooden skewer cross-braced stilts
            ctx.setStrokeColor(UIColor(red: 0.78, green: 0.65, blue: 0.45, alpha: 1).cgColor)
            ctx.setLineWidth(3.2)
            ctx.setLineCap(.round)
            let legs: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 22, y: 66), CGPoint(x: 12, y: 118)),
                (CGPoint(x: 54, y: 66), CGPoint(x: 64, y: 118)),
                (CGPoint(x: 32, y: 66), CGPoint(x: 28, y: 118)),
                (CGPoint(x: 44, y: 66), CGPoint(x: 48, y: 118)),
                (CGPoint(x: 16, y: 92), CGPoint(x: 60, y: 92)),
                (CGPoint(x: 20, y: 74), CGPoint(x: 58, y: 108)),
                (CGPoint(x: 56, y: 74), CGPoint(x: 18, y: 108))
            ]
            for (a, b) in legs {
                ctx.move(to: a)
                ctx.addLine(to: b)
            }
            ctx.strokePath()
            ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.55).cgColor)
            ctx.setLineWidth(1.0)
            for (a, b) in legs {
                ctx.move(to: a)
                ctx.addLine(to: b)
            }
            ctx.strokePath()

            // Inverted kraft paper cup body
            let cup = CGMutablePath()
            cup.move(to: CGPoint(x: 14, y: 24))
            cup.addLine(to: CGPoint(x: 62, y: 24))
            cup.addLine(to: CGPoint(x: 56, y: 68))
            cup.addLine(to: CGPoint(x: 20, y: 68))
            cup.closeSubpath()
            ctx.saveGState()
            ctx.addPath(cup)
            ctx.clip()
            drawKraftCardboard(in: ctx, rect: CGRect(x: 10, y: 22, width: 56, height: 50), seed: 303, baseColor: Palette.kraftLight, flutesVertical: true, fluteSpacing: 8, grainCount: 40)
            ctx.restoreGState()
            ctx.addPath(cup)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokePath()

            // Conical cardboard roof cap
            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: 10, y: 24))
            cap.addLine(to: CGPoint(x: 38, y: 8))
            cap.addLine(to: CGPoint(x: 66, y: 24))
            cap.closeSubpath()
            ctx.addPath(cap)
            ctx.setFillColor(Palette.kraftMid.cgColor)
            ctx.fillPath()
            ctx.addPath(cap)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokePath()

            // Masking tape patch holding cup
            drawMaskingTape(in: ctx, center: CGPoint(x: 29, y: 48), size: CGSize(width: 11, height: 18), angle: -0.18, seed: 309)
        }
    }

    /// Folded cardboard office box rooftop shed with blue construction-paper windows!
    private static func drawAccessBox() -> UIImage {
        let size = CGSize(width: 60, height: 30)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            let rect = CGRect(x: 2, y: 4, width: 56, height: 26)
            drawKraftCardboard(in: ctx, rect: rect, seed: 404, baseColor: Palette.kraftBase, flutesVertical: true, fluteSpacing: 6, grainCount: 40)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.6)
            ctx.stroke(rect)
            drawCorrugatedEdge(in: ctx, rect: CGRect(x: 1, y: 1, width: 58, height: 5))
            // Cut-out blue paper windows
            for i in 0..<3 {
                let wr = CGRect(x: 9 + CGFloat(i) * 16, y: 11, width: 10, height: 10)
                ctx.setFillColor(Palette.winBlue.cgColor)
                ctx.fill(wr)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.0)
                ctx.stroke(wr)
            }
            drawMaskingTape(in: ctx, center: CGPoint(x: 6, y: 20), size: CGSize(width: 12, height: 7), angle: 0.12, seed: 405)
        }
    }

    /// Bright yellow cardboard coffee cup collectible on a popsicle stick!
    /// Non-winged `dollar-pickup` is a 32×16 two-frame horizontal sheet (two distinct 16×16 frames).
    private static func drawCoffeeCupPickup(winged: Bool) -> UIImage {
        if !winged {
            let size = CGSize(width: 32, height: 16)
            return makeRenderer(size: size, scale: 3.0).image { rc in
                let ctx = rc.cgContext
                // Frame 0 (0..<16): single yellow cardboard coffee cup
                ctx.setFillColor(UIColor(red: 0.85, green: 0.72, blue: 0.54, alpha: 1).cgColor)
                ctx.fill(CGRect(x: 6.8, y: 11.4, width: 2.4, height: 4.2))
                let cup0 = UIBezierPath(roundedRect: CGRect(x: 3.5, y: 4.5, width: 8.6, height: 7.4), cornerRadius: 2.2)
                ctx.setFillColor(Palette.coffeeCup.cgColor)
                ctx.addPath(cup0.cgPath)
                ctx.fillPath()
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.0)
                ctx.addPath(cup0.cgPath)
                ctx.strokePath()
                ctx.strokeEllipse(in: CGRect(x: 11.0, y: 6.0, width: 3.0, height: 3.6))
                ctx.setFillColor(Palette.coffeeDark.cgColor)
                ctx.fillEllipse(in: CGRect(x: 4.4, y: 5.0, width: 6.8, height: 2.1))
                ctx.setStrokeColor(Palette.coffeeCup.cgColor)
                ctx.setLineWidth(0.95)
                ctx.move(to: CGPoint(x: 6.2, y: 3.4)); ctx.addLine(to: CGPoint(x: 5.6, y: 1.4))
                ctx.move(to: CGPoint(x: 9.0, y: 3.4)); ctx.addLine(to: CGPoint(x: 9.6, y: 1.4))
                ctx.strokePath()

                // Frame 1 (16..<32): taller bonus cardboard coffee cup with red sleeve!
                ctx.setFillColor(UIColor(red: 0.85, green: 0.72, blue: 0.54, alpha: 1).cgColor)
                ctx.fill(CGRect(x: 22.8, y: 12.0, width: 2.4, height: 3.8))
                let cup1 = UIBezierPath(roundedRect: CGRect(x: 19.2, y: 3.8, width: 9.2, height: 8.6), cornerRadius: 2.0)
                ctx.setFillColor(Palette.winGlow.cgColor)
                ctx.addPath(cup1.cgPath)
                ctx.fillPath()
                // Red paper sleeve
                ctx.setFillColor(Palette.redTie.cgColor)
                ctx.fill(CGRect(x: 19.6, y: 7.4, width: 8.4, height: 3.0))
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.0)
                ctx.addPath(cup1.cgPath)
                ctx.strokePath()
                ctx.strokeEllipse(in: CGRect(x: 27.2, y: 5.8, width: 3.2, height: 3.8))
                ctx.setFillColor(Palette.coffeeDark.cgColor)
                ctx.fillEllipse(in: CGRect(x: 20.1, y: 4.3, width: 7.4, height: 2.1))
                ctx.setStrokeColor(Palette.winGlow.cgColor)
                ctx.setLineWidth(0.95)
                ctx.move(to: CGPoint(x: 21.5, y: 2.8)); ctx.addLine(to: CGPoint(x: 20.9, y: 1.0))
                ctx.move(to: CGPoint(x: 23.8, y: 2.8)); ctx.addLine(to: CGPoint(x: 23.8, y: 0.8))
                ctx.move(to: CGPoint(x: 26.2, y: 2.8)); ctx.addLine(to: CGPoint(x: 26.8, y: 1.0))
                ctx.strokePath()
            }
        }
        let size = CGSize(width: 24, height: 24)
        return makeRenderer(size: size, scale: 3.0).image { rc in
            let ctx = rc.cgContext
            ctx.setFillColor(Palette.paperWhite.cgColor)
            ctx.fillEllipse(in: CGRect(x: 0, y: 7, width: 9, height: 6))
            ctx.fillEllipse(in: CGRect(x: 15, y: 7, width: 9, height: 6))
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: 0, y: 7, width: 9, height: 6))
            ctx.strokeEllipse(in: CGRect(x: 15, y: 7, width: 9, height: 6))
            // Popsicle stick handle
            ctx.setFillColor(UIColor(red: 0.85, green: 0.72, blue: 0.54, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 10.2, y: 16.5, width: 3.6, height: 7.0))
            ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.7).cgColor)
            ctx.setLineWidth(0.7)
            ctx.stroke(CGRect(x: 10.2, y: 16.5, width: 3.6, height: 7.0))

            // Yellow cardboard cup outline
            let cup = UIBezierPath(roundedRect: CGRect(x: 5.5, y: 6.5, width: 12.0, height: 11.0), cornerRadius: 3.2)
            ctx.setFillColor(Palette.coffeeCup.cgColor)
            ctx.addPath(cup.cgPath)
            ctx.fillPath()
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.2)
            ctx.addPath(cup.cgPath)
            ctx.strokePath()
            // Handle
            ctx.strokeEllipse(in: CGRect(x: 15.5, y: 8.8, width: 4.5, height: 5.2))
            // Coffee top
            ctx.setFillColor(Palette.coffeeDark.cgColor)
            ctx.fillEllipse(in: CGRect(x: 6.8, y: 7.2, width: 9.4, height: 3.2))
            // Yellow steam doodle lines
            ctx.setStrokeColor(UIColor(red: 0.98, green: 0.86, blue: 0.28, alpha: 1).cgColor)
            ctx.setLineWidth(1.3)
            ctx.setLineCap(.round)
            for (sx, dx) in [(8.5, -1.5), (11.5, 0.0), (14.5, 1.5)] {
                ctx.move(to: CGPoint(x: sx, y: 4.8))
                ctx.addLine(to: CGPoint(x: sx + dx, y: 1.5))
            }
            ctx.strokePath()
        }
    }

    private static func drawObstaclesSheet() -> UIImage {
        let size = CGSize(width: 72, height: 18)
        return makeRenderer(size: size, scale: 3.0).image { rc in
            let ctx = rc.cgContext
            // 0: Taped kraft crate
            let r0 = CGRect(x: 2, y: 4, width: 14, height: 14)
            drawKraftCardboard(in: ctx, rect: r0, seed: 11, baseColor: Palette.kraftBase, flutesVertical: true, fluteSpacing: 3.5, grainCount: 18)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.0)
            ctx.stroke(r0)
            drawMaskingTape(in: ctx, center: CGPoint(x: 9, y: 6.5), size: CGSize(width: 10, height: 4), angle: 0.08, seed: 12)

            // 1: Vent box
            let r1 = CGRect(x: 19, y: 5, width: 16, height: 13)
            drawKraftCardboard(in: ctx, rect: r1, seed: 13, baseColor: Palette.kraftLight, flutesVertical: false, fluteSpacing: 3.2, grainCount: 16)
            ctx.stroke(r1)
            for i in 0..<3 {
                ctx.move(to: CGPoint(x: 21.5, y: 8.5 + CGFloat(i) * 3))
                ctx.addLine(to: CGPoint(x: 32.5, y: 8.5 + CGFloat(i) * 3))
            }
            ctx.strokePath()

            // 2: Taped cardboard drum
            let r2 = CGRect(x: 40, y: 3, width: 10, height: 15)
            drawKraftCardboard(in: ctx, rect: r2, seed: 14, baseColor: Palette.kraftMid, flutesVertical: true, fluteSpacing: 3.0, grainCount: 14)
            ctx.stroke(r2)
            drawMaskingTape(in: ctx, center: CGPoint(x: 45, y: 10), size: CGSize(width: 11, height: 3.5), angle: -0.06, seed: 15)

            // 3: Cardboard barrier
            let r3 = CGRect(x: 55, y: 8, width: 16, height: 5.5)
            drawKraftCardboard(in: ctx, rect: r3, seed: 16, baseColor: Palette.kraftLight, flutesVertical: false, fluteSpacing: 2.5, grainCount: 10)
            ctx.stroke(r3)
            ctx.setFillColor(Palette.kraftDark.cgColor)
            ctx.fill(CGRect(x: 57, y: 13, width: 2.5, height: 5))
            ctx.fill(CGRect(x: 66.5, y: 13, width: 2.5, height: 5))
        }
    }

    private static func drawObstaclesAltSheet() -> UIImage {
        let size = CGSize(width: 36, height: 18)
        return makeRenderer(size: size, scale: 3.0).image { rc in
            let ctx = rc.cgContext
            // 0: Crinkled green construction paper tree in kraft pot!
            let pot = CGMutablePath()
            pot.move(to: CGPoint(x: 5, y: 11))
            pot.addLine(to: CGPoint(x: 13, y: 11))
            pot.addLine(to: CGPoint(x: 11.8, y: 18))
            pot.addLine(to: CGPoint(x: 6.2, y: 18))
            pot.closeSubpath()
            ctx.addPath(pot)
            ctx.setFillColor(Palette.potKraft.cgColor)
            ctx.fillPath()
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(0.9)
            ctx.addPath(pot)
            ctx.strokePath()
            // Green layered paper crown
            ctx.setFillColor(Palette.treeDark.cgColor)
            ctx.fillEllipse(in: CGRect(x: 3.5, y: 2.5, width: 11, height: 9))
            ctx.setFillColor(Palette.treeMid.cgColor)
            ctx.fillEllipse(in: CGRect(x: 5, y: 1.5, width: 8.5, height: 8))
            ctx.setFillColor(Palette.treeLight.cgColor)
            ctx.fillEllipse(in: CGRect(x: 6.5, y: 2.2, width: 4.5, height: 4.2))
            ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.7).cgColor)
            ctx.strokeEllipse(in: CGRect(x: 3.5, y: 2.5, width: 11, height: 9))

            // 1: Taped cardboard spool
            let r1 = CGRect(x: 21, y: 5, width: 12, height: 12)
            drawKraftCardboard(in: ctx, rect: r1, seed: 22, baseColor: Palette.kraftBase, flutesVertical: true, fluteSpacing: 3.0, grainCount: 12)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.stroke(r1)
            drawMaskingTape(in: ctx, center: CGPoint(x: 27, y: 11), size: CGSize(width: 9, height: 4), angle: 0.25, seed: 23)
        }
    }

    private static func drawDoveSheet() -> UIImage {
        let size = CGSize(width: 40, height: 10)
        return makeRenderer(size: size, scale: 3.0).image { rc in
            let ctx = rc.cgContext
            for i in 0..<4 {
                let ox = CGFloat(i) * 10
                ctx.setFillColor(Palette.paperWhite.cgColor)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(0.7)
                let body = UIBezierPath()
                body.move(to: CGPoint(x: ox + 2, y: 6))
                body.addLine(to: CGPoint(x: ox + 5.5, y: i == 0 ? 2.0 : (i == 1 ? 4.2 : 6.5)))
                body.addLine(to: CGPoint(x: ox + 8.5, y: 5.5))
                body.addLine(to: CGPoint(x: ox + 5.5, y: 7.5))
                body.close()
                ctx.addPath(body.cgPath)
                ctx.fillPath()
                ctx.addPath(body.cgPath)
                ctx.strokePath()
            }
        }
    }

    private static func drawDoorSheet() -> UIImage {
        let size = CGSize(width: 60, height: 24)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            for i in 0..<4 {
                let r = CGRect(x: CGFloat(i) * 15 + 1, y: 1, width: 13, height: 22)
                drawKraftCardboard(in: ctx, rect: r, seed: UInt64(90 + i), baseColor: Palette.kraftMid, flutesVertical: true, fluteSpacing: 3.5, grainCount: 15)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.0)
                ctx.stroke(r)
                ctx.setFillColor(Palette.winBlue.cgColor)
                ctx.fill(CGRect(x: r.minX + 3, y: 4, width: 7, height: 7))
                ctx.stroke(CGRect(x: r.minX + 3, y: 4, width: 7, height: 7))
            }
        }
    }

    private static func drawSmokeSheet() -> UIImage {
        let size = CGSize(width: 128, height: 32)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            for i in 0..<4 {
                let cx = CGFloat(i) * 32 + 16
                let r: CGFloat = 6 + CGFloat(i) * 2.5
                ctx.setFillColor(Palette.cloudPaper.withAlphaComponent(0.75 - CGFloat(i) * 0.12).cgColor)
                ctx.fillEllipse(in: CGRect(x: cx - r, y: 16 - r * 0.7, width: r * 2, height: r * 1.4))
                ctx.fillEllipse(in: CGRect(x: cx - r * 0.7, y: 11 - r * 0.5, width: r * 1.4, height: r * 1.1))
            }
        }
    }

    private static func drawPaperPlane() -> UIImage {
        let size = CGSize(width: 64, height: 32)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 4, y: 16))
            p.addLine(to: CGPoint(x: 60, y: 6))
            p.addLine(to: CGPoint(x: 50, y: 26))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.setFillColor(Palette.paperWhite.cgColor)
            ctx.fillPath()
            ctx.addPath(p)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokePath()
            // Center crease
            ctx.move(to: CGPoint(x: 4, y: 16))
            ctx.addLine(to: CGPoint(x: 54, y: 17))
            ctx.strokePath()
        }
    }

    private static func drawCardboardWing() -> UIImage {
        let size = CGSize(width: 36, height: 22)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 2, y: 18))
            p.addLine(to: CGPoint(x: 34, y: 4))
            p.addLine(to: CGPoint(x: 28, y: 18))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.setFillColor(Palette.paperWhite.cgColor)
            ctx.fillPath()
            ctx.addPath(p)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.2)
            ctx.strokePath()
        }
    }

    private static func drawACBox() -> UIImage {
        let size = CGSize(width: 19, height: 20)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            let r = CGRect(x: 1, y: 2, width: 17, height: 16)
            drawKraftCardboard(in: ctx, rect: r, seed: 55, baseColor: Palette.kraftLight, flutesVertical: false, fluteSpacing: 3.5, grainCount: 15)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.0)
            ctx.stroke(r)
            for i in 0..<4 {
                ctx.move(to: CGPoint(x: 4, y: 6 + CGFloat(i) * 2.5))
                ctx.addLine(to: CGPoint(x: 15, y: 6 + CGFloat(i) * 2.5))
            }
            ctx.strokePath()
        }
    }

    private static func drawSkylight() -> UIImage {
        let size = CGSize(width: 80, height: 20)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 4, y: 19))
            p.addLine(to: CGPoint(x: 14, y: 4))
            p.addLine(to: CGPoint(x: 66, y: 4))
            p.addLine(to: CGPoint(x: 76, y: 19))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.setFillColor(Palette.winBlue.cgColor)
            ctx.fillPath()
            ctx.addPath(p)
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.6)
            ctx.strokePath()
        }
    }

    private static func drawCardboardFence() -> UIImage {
        let size = CGSize(width: 32, height: 19)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            ctx.setStrokeColor(Palette.markerInk.cgColor)
            ctx.setLineWidth(1.0)
            for x in stride(from: 2, through: 30, by: 6) {
                ctx.move(to: CGPoint(x: x, y: 2))
                ctx.addLine(to: CGPoint(x: x, y: 18))
            }
            ctx.move(to: CGPoint(x: 0, y: 4))
            ctx.addLine(to: CGPoint(x: 32, y: 4))
            ctx.move(to: CGPoint(x: 0, y: 11))
            ctx.addLine(to: CGPoint(x: 32, y: 11))
            ctx.strokePath()
        }
    }

    private static func drawFireEscapeTile() -> UIImage {
        let size = CGSize(width: 16, height: 32)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            drawMarkerFireEscape(in: ctx, balcony: CGRect(x: 1, y: 4, width: 14, height: 9), dropHeight: 16)
        }
    }

    private static func drawCardboardBombSheet() -> UIImage {
        let size = CGSize(width: 40, height: 80)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            for s in 0..<2 {
                let oy = CGFloat(s) * 40
                let body = CGRect(x: 12, y: oy + 10, width: 16, height: 22)
                drawKraftCardboard(in: ctx, rect: body, seed: 700, baseColor: Palette.kraftDark, flutesVertical: true, fluteSpacing: 4, grainCount: 20)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(1.5)
                ctx.stroke(body)
                drawMaskingTape(in: ctx, center: CGPoint(x: 20, y: oy + 21), size: CGSize(width: 16, height: 6), angle: 0.15, seed: 701)
            }
        }
    }

    private static func drawCardboardWalkerSheet() -> UIImage {
        // Minimal paper cutout placeholder — ParallaxBackground uses cardboard skyline cutouts
        makeRenderer(size: CGSize(width: 120, height: 80), scale: 1.0).image { _ in }
    }

    private static func drawCardboardGibs() -> UIImage {
        let size = CGSize(width: 120, height: 20)
        return makeRenderer(size: size, scale: 2.0).image { rc in
            let ctx = rc.cgContext
            for i in 0..<6 {
                let r = CGRect(x: CGFloat(i) * 20 + 4, y: 4, width: 12, height: 12)
                drawKraftCardboard(in: ctx, rect: r, seed: UInt64(900 + i), baseColor: i % 2 == 0 ? Palette.kraftBase : Palette.kraftLight, flutesVertical: true, fluteSpacing: 3, grainCount: 8)
                ctx.setStrokeColor(Palette.markerInk.cgColor)
                ctx.setLineWidth(0.9)
                ctx.stroke(r)
            }
        }
    }

    /// Generates a crinkled green construction-paper potted tree prop to place on rooftops!
    public static func makeCardboardTreeNode(seed: UInt64, scale: CGFloat = 1.0) -> SKSpriteNode {
        let w: CGFloat = 46
        let h: CGFloat = 68
        let tex = texture(named: "tree-\(seed % 50)") {
            makeRenderer(size: CGSize(width: w, height: h), scale: 2.0).image { rc in
                let ctx = rc.cgContext
                var rng = MiniRNG(seed: seed)

                // Soft warm studio shadow on roof
                ctx.setFillColor(Palette.shadowWarm.cgColor)
                ctx.fillEllipse(in: CGRect(x: 10, y: 60, width: 28, height: 6))

                // Little kraft paper pot
                let pot = CGMutablePath()
                pot.move(to: CGPoint(x: 15, y: 48))
                pot.addLine(to: CGPoint(x: 31, y: 48))
                pot.addLine(to: CGPoint(x: 28, y: 64))
                pot.addLine(to: CGPoint(x: 18, y: 64))
                pot.closeSubpath()
                ctx.addPath(pot)
                ctx.setFillColor(Palette.potKraft.cgColor)
                ctx.fillPath()
                ctx.addPath(pot)
                ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.75).cgColor)
                ctx.setLineWidth(1.2)
                ctx.strokePath()

                // Wooden skewer trunk
                ctx.setStrokeColor(Palette.kraftDark.cgColor)
                ctx.setLineWidth(3.2)
                ctx.move(to: CGPoint(x: 23, y: 49))
                ctx.addLine(to: CGPoint(x: 23, y: 26))
                ctx.strokePath()

                // Crinkled layered green construction-paper foliage polygons
                let layers: [(cy: CGFloat, rx: CGFloat, ry: CGFloat, col: UIColor)] = [
                    (28, 17, 15, Palette.treeDark),
                    (24, 15, 13, Palette.treeMid),
                    (20, 11, 9,  Palette.treeLight)
                ]
                for (idx, layer) in layers.enumerated() {
                    let p = CGMutablePath()
                    let pts = 9
                    for i in 0..<pts {
                        let a = CGFloat(i) / CGFloat(pts) * .pi * 2.0
                        let jitter = rng.range(0.84, 1.12)
                        let px = 23 + cos(a) * layer.rx * jitter
                        let py = layer.cy + sin(a) * layer.ry * jitter
                        if i == 0 { p.move(to: CGPoint(x: px, y: py)) } else { p.addLine(to: CGPoint(x: px, y: py)) }
                    }
                    p.closeSubpath()
                    ctx.addPath(p)
                    ctx.setFillColor(layer.col.cgColor)
                    ctx.fillPath()
                    if idx == 0 {
                        ctx.addPath(p)
                        ctx.setStrokeColor(Palette.markerInk.withAlphaComponent(0.6).cgColor)
                        ctx.setLineWidth(1.1)
                        ctx.strokePath()
                    }
                }
            }
        }
        let sprite = SKSpriteNode(texture: tex, size: CGSize(width: w * scale, height: h * scale))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.04)
        return sprite
    }
}

private extension GameCity {
    static var chiFallback: GameCity { .newYork }
    static var chicagoFallback: GameCity { .newYork }
}

private extension UIColor {
    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        let t = max(0, min(1, fraction))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        )
    }
}
