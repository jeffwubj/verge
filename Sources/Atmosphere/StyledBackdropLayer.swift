import SpriteKit
import UIKit

/// Self-contained parallax backdrop layer rendered for the three papercraft styles
/// (`.diorama`, `.lightbox`, `.cardboard`). Kept separate from legacy pixel-art layers
/// in `ParallaxBackground` so Classic mode stays 100% untouched and switching is instant.
@MainActor
public final class StyledBackdropLayer: SKNode {
    private var style: ArtStyle = .classic
    private var palette: ThemePalette
    private var viewportSize: CGSize
    private var elapsed: TimeInterval = 0

    private let skySprite = SKSpriteNode()
    private let orbSprite = SKSpriteNode()
    private let glowSprite = SKSpriteNode()
    private let cloudLayer = SKNode()
    private let skylineContainer = SKNode()
    private let vignetteSprite = SKSpriteNode()

    private struct ParallaxStrip {
        let node: SKNode
        var tiles: [SKSpriteNode]
        let skirt: SKSpriteNode?
        let speed: CGFloat
        let baseYFrac: CGFloat
        let tileWidth: CGFloat
    }

    private var strips: [ParallaxStrip] = []
    private var clouds: [(node: SKSpriteNode, baseX: CGFloat, yFrac: CGFloat, speed: CGFloat)] = []

    public init(viewportSize: CGSize, palette: ThemePalette, style: ArtStyle) {
        self.viewportSize = viewportSize
        self.palette = palette
        self.style = style
        super.init()

        skySprite.zPosition = 0
        skySprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(skySprite)

        glowSprite.zPosition = 0.5
        glowSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(glowSprite)

        orbSprite.zPosition = 1.0
        orbSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(orbSprite)

        cloudLayer.zPosition = 1.6
        addChild(cloudLayer)

        skylineContainer.zPosition = 2.0
        addChild(skylineContainer)

        vignetteSprite.zPosition = 9.0
        vignetteSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(vignetteSprite)

        rebuild()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func configure(viewportSize: CGSize, palette: ThemePalette, style: ArtStyle) {
        self.viewportSize = viewportSize
        self.palette = palette
        self.style = style
        rebuild()
    }

    public func rebuild() {
        cloudLayer.removeAllChildren()
        clouds.removeAll()
        skylineContainer.removeAllChildren()
        strips.removeAll()
        orbSprite.isHidden = true
        glowSprite.isHidden = true
        vignetteSprite.isHidden = true

        guard style != .classic else {
            isHidden = true
            return
        }
        isHidden = false

        let w = max(640, viewportSize.width + 64)
        let h = max(360, viewportSize.height + 64)

        switch style {
        case .classic:
            return

        case .diorama:
            buildDiorama(w: w, h: h)

        case .lightbox:
            buildLightbox(w: w, h: h)

        case .cardboard:
            buildCardboard(w: w, h: h)
        }

        layout(cameraX: 0, cameraY: 0)
    }

    private func buildDiorama(w: CGFloat, h: CGFloat) {
        let skyTex = makeCardstockSkyTexture(
            size: CGSize(width: w, height: h),
            top: palette.weatherKind == .neon
                ? palette.skyTop
                : UIColor(red: 0.72, green: 0.80, blue: 0.82, alpha: 1),
            bottom: palette.weatherKind == .neon
                ? palette.skyBottom
                : UIColor(red: 0.93, green: 0.89, blue: 0.80, alpha: 1)
        )
        skySprite.texture = skyTex
        skySprite.size = CGSize(width: w, height: h)

        // Paper sun disc
        orbSprite.isHidden = false
        orbSprite.texture = DioramaPapercraftArt.sunTexture()
        orbSprite.size = CGSize(width: 96, height: 96)
        orbSprite.alpha = palette.weatherKind == .neon ? 0.55 : 0.98

        // Fluffy cream cardstock clouds
        let cloudTexs = DioramaPapercraftArt.cloudTextures()
        let cloudSpecs: [(CGFloat, CGFloat, CGFloat, CGFloat, Int)] = [
            (0.16, 0.28, 0.92, 0.030, 0),
            (0.45, 0.34, 0.72, 0.022, 1),
            (0.75, 0.25, 0.86, 0.038, 0),
            (0.92, 0.16, 0.64, 0.026, 2)
        ]
        for (bx, yf, sc, spd, idx) in cloudSpecs {
            let tex = cloudTexs[idx % cloudTexs.count]
            let s = SKSpriteNode(texture: tex, size: CGSize(width: tex.size().width * sc, height: tex.size().height * sc))
            s.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            cloudLayer.addChild(s)
            clouds.append((node: s, baseX: bx, yFrac: yf, speed: spd))
        }

        // 4 parallel paper-cut skyline layers
        let baseColors: [UIColor] = [
            DioramaPapercraftArt.Palette.skylineFarCream,
            DioramaPapercraftArt.Palette.skylineMistBlue,
            DioramaPapercraftArt.Palette.skylineBlueGrey,
            DioramaPapercraftArt.Palette.skylineSlateNear
        ]
        let speeds: [CGFloat] = [0.05, 0.09, 0.15, 0.22]
        let yFracs: [CGFloat] = [0.36, 0.31, 0.26, 0.20]

        for i in 0..<4 {
            let fill = palette.weatherKind == .neon
                ? blendColor(baseColors[i], with: palette.skyTop, fraction: 0.58)
                : baseColors[i]
            let rim = blendColor(fill, with: UIColor(red: 0.99, green: 0.96, blue: 0.89, alpha: 1), fraction: 0.45)
            let tex = DioramaPapercraftArt.skylineSheetTexture(
                layer: i,
                city: AssetManifest.shared.activeCity,
                baseColor: fill,
                rimColor: rim
            )
            addStrip(texture: tex, z: CGFloat(i) * 1.1, speed: speeds[i], baseYFrac: yFracs[i], skirtColor: fill)
        }
    }

    private func buildLightbox(w: CGFloat, h: CGFloat) {
        let lp = LightboxPaperRenderer.LayerPalette.from(theme: palette)
        let renderer = LightboxPaperRenderer.shared

        skySprite.texture = renderer.skyTexture(palette: lp)
        skySprite.size = CGSize(width: w, height: h)

        glowSprite.isHidden = false
        glowSprite.texture = renderer.horizonBacklightTexture(palette: lp)
        glowSprite.size = CGSize(width: w, height: h * 0.72)

        orbSprite.isHidden = false
        orbSprite.texture = renderer.orbTexture(palette: lp)
        let orbSize: CGFloat = 136
        orbSprite.size = CGSize(width: orbSize, height: orbSize)
        orbSprite.alpha = 0.98

        // Scalloped paper clouds hanging across the top
        let backCloudTex = renderer.cloudLayerTexture(palette: lp, front: false)
        let frontCloudTex = renderer.cloudLayerTexture(palette: lp, front: true)
        addHangingStrip(texture: backCloudTex, z: 1.5, speed: 0.04, topOffset: 10)
        addHangingStrip(texture: frontCloudTex, z: 2.2, speed: 0.07, topOffset: -6)

        // 3 backlit glowing skyline planes
        let farTex = renderer.farSkylineTexture(palette: lp)
        let midTex = renderer.midSkylineTexture(palette: lp)
        let nearTex = renderer.nearSkylineTexture(palette: lp)
        addStrip(texture: farTex, z: 0.5, speed: 0.06, baseYFrac: 0.30, skirtColor: lp.skylineFar)
        addStrip(texture: midTex, z: 1.4, speed: 0.12, baseYFrac: 0.25, skirtColor: lp.skylineMid)
        addStrip(texture: nearTex, z: 2.5, speed: 0.20, baseYFrac: 0.18, skirtColor: lp.skylineNear)

        // Subtle shadow-box frame around viewport edges
        vignetteSprite.isHidden = false
        vignetteSprite.texture = renderer.shadowBoxFrameTexture(palette: lp, size: viewportSize)
        vignetteSprite.size = viewportSize
    }

    private func buildCardboard(w: CGFloat, h: CGFloat) {
        let isNight = (palette.weatherKind == .neon)
        let city = AssetManifest.shared.activeCity

        skySprite.texture = CardboardCraftArt.skyPaperBackdropTexture(
            size: CGSize(width: w, height: h),
            weatherKind: palette.weatherKind
        )
        skySprite.size = CGSize(width: w, height: h)

        // Pinned fluffy cotton clouds
        let specs: [(CGFloat, CGFloat, CGFloat, CGFloat, UInt64)] = [
            (0.16, 0.30, 0.95, 0.030, 11),
            (0.42, 0.25, 0.78, 0.020, 22),
            (0.76, 0.31, 1.02, 0.035, 33),
            (0.95, 0.20, 0.72, 0.022, 44)
        ]
        for (bx, yf, sc, spd, seed) in specs {
            let tex = CardboardCraftArt.cottonCloudTexture(seed: seed)
            let s = SKSpriteNode(texture: tex, size: CGSize(width: tex.size().width * sc, height: tex.size().height * sc))
            s.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            cloudLayer.addChild(s)
            clouds.append((node: s, baseX: bx, yFrac: yf, speed: spd))
        }

        // Far + near kraft cardboard skyline cutouts
        let bgTex = CardboardCraftArt.skylineTexture(
            size: CGSize(width: 560, height: 150),
            layer: 0,
            city: city,
            seed: 101,
            isNight: isNight
        )
        let midTex = CardboardCraftArt.skylineTexture(
            size: CGSize(width: 540, height: 220),
            layer: 1,
            city: city,
            seed: 202,
            isNight: isNight
        )
        addStrip(texture: bgTex, z: 0.6, speed: 0.08, baseYFrac: 0.28, skirtColor: UIColor(red: 0.65, green: 0.50, blue: 0.36, alpha: 1))
        addStrip(texture: midTex, z: 1.6, speed: 0.16, baseYFrac: 0.20, skirtColor: UIColor(red: 0.54, green: 0.40, blue: 0.27, alpha: 1))
    }

    private func addStrip(texture: SKTexture, z: CGFloat, speed: CGFloat, baseYFrac: CGFloat, skirtColor: UIColor) {
        texture.filteringMode = .linear
        let container = SKNode()
        container.zPosition = z
        let tw = max(240, texture.size().width)
        let th = max(60, texture.size().height)
        let count = max(3, Int(ceil(viewportSize.width / tw)) + 2)
        var tiles: [SKSpriteNode] = []
        for _ in 0..<count {
            let s = SKSpriteNode(texture: texture, size: CGSize(width: tw, height: th))
            s.anchorPoint = CGPoint(x: 0.0, y: 0.0)
            container.addChild(s)
            tiles.append(s)
        }
        let skirt = SKSpriteNode(color: skirtColor, size: CGSize(width: viewportSize.width + 200, height: viewportSize.height))
        skirt.anchorPoint = CGPoint(x: 0.5, y: 1.0)
        skirt.zPosition = -0.1
        container.addChild(skirt)
        skylineContainer.addChild(container)
        strips.append(ParallaxStrip(node: container, tiles: tiles, skirt: skirt, speed: speed, baseYFrac: baseYFrac, tileWidth: tw))
    }

    private func addHangingStrip(texture: SKTexture, z: CGFloat, speed: CGFloat, topOffset: CGFloat) {
        texture.filteringMode = .linear
        let container = SKNode()
        container.zPosition = z
        let tw = max(240, texture.size().width)
        let th = max(60, texture.size().height)
        let count = max(3, Int(ceil(viewportSize.width / tw)) + 2)
        var tiles: [SKSpriteNode] = []
        for _ in 0..<count {
            let s = SKSpriteNode(texture: texture, size: CGSize(width: tw, height: th))
            s.anchorPoint = CGPoint(x: 0.0, y: 1.0)
            container.addChild(s)
            tiles.append(s)
        }
        cloudLayer.addChild(container)
        strips.append(ParallaxStrip(node: container, tiles: tiles, skirt: nil, speed: speed, baseYFrac: 1.0 + topOffset / max(1, viewportSize.height), tileWidth: tw))
    }

    public func update(dt: TimeInterval, cameraX: CGFloat, cameraY: CGFloat) {
        guard !isHidden else { return }
        elapsed += dt
        layout(cameraX: cameraX, cameraY: cameraY)
    }

    private func layout(cameraX: CGFloat, cameraY: CGFloat) {
        let halfW = viewportSize.width * 0.5
        let halfH = viewportSize.height * 0.5

        glowSprite.position = CGPoint(x: 0, y: -halfH * 0.06)

        switch style {
        case .diorama:
            orbSprite.position = CGPoint(x: halfW * 0.36, y: halfH * 0.44)
        case .lightbox:
            orbSprite.position = CGPoint(x: -halfW * 0.38, y: halfH * 0.42)
        default:
            break
        }

        // Clouds drift gently with camera + elapsed time
        let span = viewportSize.width + 260
        for c in clouds {
            let raw = (c.baseX * span - cameraX * c.speed - CGFloat(elapsed) * 6.0 * c.speed * 10.0)
            var wrapped = raw.truncatingRemainder(dividingBy: span)
            if wrapped < 0 { wrapped += span }
            c.node.position = CGPoint(x: wrapped - span * 0.5, y: halfH * (1.0 - c.yFrac * 1.45))
        }

        for strip in strips {
            let isHanging = (strip.skirt == nil)
            let y: CGFloat
            if isHanging {
                y = halfH + (strip.baseYFrac - 1.0) * viewportSize.height
            } else {
                y = -halfH + viewportSize.height * strip.baseYFrac
                strip.skirt?.position = CGPoint(x: 0, y: y + 1.5)
            }
            let scroll = cameraX * strip.speed
            var offset = -scroll.truncatingRemainder(dividingBy: strip.tileWidth)
            if offset > 0 { offset -= strip.tileWidth }
            let startX = -halfW + offset - strip.tileWidth * 0.1
            for (idx, tile) in strip.tiles.enumerated() {
                tile.position = CGPoint(x: startX + CGFloat(idx) * strip.tileWidth, y: y)
            }
        }
    }

    private func makeCardstockSkyTexture(size: CGSize, top: UIColor, bottom: UIColor) -> SKTexture {
        DioramaPapercraftArt.renderTexture(size: size, scale: 1.0) { ctx, s in
            let rect = CGRect(origin: .zero, size: s)
            let cs = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(colorsSpace: cs, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s.height), end: CGPoint(x: 0, y: 0), options: [])
            } else {
                ctx.setFillColor(bottom.cgColor)
                ctx.fill(rect)
            }
            DioramaPapercraftArt.overlayPaperGrain(in: ctx, rect: rect, alpha: 0.72)
        }
    }

    private func blendColor(_ a: UIColor, with b: UIColor, fraction: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, fraction))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: 1.0)
    }
}
