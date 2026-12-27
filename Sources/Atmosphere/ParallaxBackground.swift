import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Camera-relative multi-layer parallax atmosphere for Verge.
///
/// Anchored to `(0, 0)` in screen/camera space covering
/// `(-viewportSize.width / 2 ... viewportSize.width / 2, -viewportSize.height / 2 ... viewportSize.height / 2)`.
/// All scrolling uses periodic modulo wrapping so coordinates remain numerically exact even past 10,000 m.
@MainActor
public final class ParallaxBackground: SKNode {
    // MARK: - Public Hooks

    /// Invoked whenever an ambient fighter jet begins a high-speed flyby so `GameScene` can play `flyby.caf`.
    public var onJetFlyby: (() -> Void)?

    // MARK: - Constants

    private enum ScrollFactor {
        static let easterEgg: CGFloat = 0.015
        static let walker: CGFloat = 0.08
        static let background: CGFloat = 0.15
        static let midground: CGFloat = 0.40
    }

    private enum LayerZ {
        static let sky: CGFloat = 0
        static let horizonGlow: CGFloat = 1
        static let easterEggs: CGFloat = 2
        static let walkersAndSmoke: CGFloat = 3
        static let backgroundSkyline: CGFloat = 4
        static let farHaze: CGFloat = 5
        static let jet: CGFloat = 6
        static let midgroundSkyline: CGFloat = 7
        static let bottomFog: CGFloat = 8
        static let vignette: CGFloat = 9
        static let scanlines: CGFloat = 10
    }

    private static let backgroundBaseRGB = (r: CGFloat(134) / 255, g: CGFloat(134) / 255, b: CGFloat(150) / 255)
    private static let midgroundBaseRGB = (r: CGFloat(100) / 255, g: CGFloat(106) / 255, b: CGFloat(125) / 255)

    // MARK: - State

    private var viewportSize: CGSize
    private var palette: ThemePalette

    private var lastCameraX: CGFloat = 0
    private var lastCameraY: CGFloat = 0
    private var elapsed: TimeInterval = 0

    // MARK: - Textures

    private var backgroundTexture: SKTexture
    private var midground1Texture: SKTexture
    private var midground2Texture: SKTexture
    private var mothershipTexture: SKTexture?
    private var darkTowerTexture: SKTexture?
    private var walkerFrames: [SKTexture]
    private var smokeFrames: [SKTexture]
    private var jetTexture: SKTexture

    // MARK: - Layer Nodes

    private let skySprite = SKSpriteNode()
    private var styledBackdrop: StyledBackdropLayer?
    private let horizonGlowSprite = SKSpriteNode()
    private let easterEggLayer = SKNode()
    private let mothershipSprite = SKSpriteNode()
    private let darkTowerSprite = SKSpriteNode()

    private let walkerSmokeLayer = SKNode()
    private struct WalkerInstance {
        let sprite: SKSpriteNode
        let baseXOffset: CGFloat
        let baseYOffset: CGFloat
        let scale: CGFloat
        var patrolPhase: CGFloat
        var patrolSpeed: CGFloat
        var frameTimer: TimeInterval
        var frameIndex: Int
        var isFiring: Bool
        var stateTimer: TimeInterval
    }
    private var walkers: [WalkerInstance] = []

    private struct SmokePlume {
        let sprite: SKSpriteNode
        let originFactor: CGFloat
        let originYOffset: CGFloat
        var age: TimeInterval
        let lifetime: TimeInterval
        let driftX: CGFloat
        let driftY: CGFloat
        let maxScale: CGFloat
        let baseAlpha: CGFloat
    }
    private var smokePlumes: [SmokePlume] = []

    private let backgroundLayer = SKNode()
    private var backgroundTiles: [SKSpriteNode] = []
    private let backgroundSkirt = SKSpriteNode()

    private let farHazeSprite = SKSpriteNode()

    private let jetLayer = SKNode()
    private let jetSprite = SKSpriteNode()
    private let jetContrail = SKSpriteNode()
    private let jetAfterburner = SKSpriteNode()
    private var jetActive = false
    private var jetCooldown: TimeInterval = 8.5
    private var jetSpeed: CGFloat = 520

    private let midgroundLayer = SKNode()
    private var midgroundTiles: [SKSpriteNode] = []
    private let midgroundSkirt = SKSpriteNode()

    private let bottomFogSprite = SKSpriteNode()
    private let vignetteSprite = SKSpriteNode()
    private let scanlinesSprite = SKSpriteNode()

    // MARK: - Init

    public init(viewportSize: CGSize, theme: ThemePalette) {
        self.viewportSize = Self.sanitizedSize(viewportSize)
        self.palette = theme

        let assets = AssetManifest.shared
        self.backgroundTexture = assets.texture(named: "background-trimmed")
        self.midground1Texture = assets.texture(named: "midground1-trimmed")
        self.midground2Texture = assets.texture(named: "midground2-trimmed")
        self.mothershipTexture = Self.loadCityLandmarkTexture(assets: assets, filledName: "mothership-filled")
        self.darkTowerTexture = Self.loadCityLandmarkTexture(assets: assets, filledName: "dark_tower-filled")
        self.walkerFrames = assets.walkerFrames
        self.smokeFrames = assets.smokeFrames
        self.jetTexture = assets.texture(named: "jet")

        super.init()

        setupLayerHierarchy()
        setupWalkersAndSmoke()
        setupJet()
        rebuildTiledLayers()
        rebuildAtmosphereTextures()
        applyPaletteVisuals()
        layoutStaticLayers()
        updateParallaxPositions(cameraX: 0, cameraY: 0)
        applyArtStyle(ArtStyle.current)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public API

    public func resize(to viewportSize: CGSize) {
        let safe = Self.sanitizedSize(viewportSize)
        guard abs(safe.width - self.viewportSize.width) > 0.5 ||
              abs(safe.height - self.viewportSize.height) > 0.5 else {
            return
        }
        self.viewportSize = safe
        rebuildTiledLayers()
        rebuildAtmosphereTextures()
        applyPaletteVisuals()
        layoutStaticLayers()
        styledBackdrop?.configure(viewportSize: safe, palette: palette, style: ArtStyle.current)
        updateParallaxPositions(cameraX: lastCameraX, cameraY: lastCameraY)
    }

    public func applyTheme(_ theme: ThemePalette) {
        self.palette = theme
        rebuildAtmosphereTextures()
        applyPaletteVisuals()
        styledBackdrop?.configure(viewportSize: viewportSize, palette: theme, style: ArtStyle.current)
    }

    public func applyArtStyle(_ style: ArtStyle) {
        let isClassic = (style == .classic)
        skySprite.isHidden = !isClassic
        horizonGlowSprite.isHidden = !isClassic
        easterEggLayer.isHidden = !isClassic
        walkerSmokeLayer.isHidden = !isClassic
        backgroundLayer.isHidden = !isClassic
        farHazeSprite.isHidden = !isClassic
        midgroundLayer.isHidden = !isClassic
        vignetteSprite.isHidden = !isClassic
        scanlinesSprite.isHidden = !isClassic || !palette.scanlines

        if isClassic {
            styledBackdrop?.isHidden = true
        } else {
            if let existing = styledBackdrop {
                existing.configure(viewportSize: viewportSize, palette: palette, style: style)
            } else {
                let layer = StyledBackdropLayer(viewportSize: viewportSize, palette: palette, style: style)
                layer.zPosition = LayerZ.sky + 0.2
                addChild(layer)
                styledBackdrop = layer
            }
            styledBackdrop?.isHidden = false
            styledBackdrop?.update(dt: 0, cameraX: lastCameraX, cameraY: lastCameraY)
        }
    }

    /// Re-fetches skyline, landmark, walker, smoke, and jet textures from `AssetManifest.shared`
    /// after switching cities so active city overrides take effect immediately.
    public func reloadCityTextures() {
        let assets = AssetManifest.shared
        backgroundTexture = assets.texture(named: "background-trimmed")
        midground1Texture = assets.texture(named: "midground1-trimmed")
        midground2Texture = assets.texture(named: "midground2-trimmed")
        mothershipTexture = Self.loadCityLandmarkTexture(assets: assets, filledName: "mothership-filled")
        darkTowerTexture = Self.loadCityLandmarkTexture(assets: assets, filledName: "dark_tower-filled")
        walkerFrames = assets.walkerFrames
        smokeFrames = assets.smokeFrames
        jetTexture = assets.texture(named: "jet")

        applyLandmarkTextures()
        styledBackdrop?.configure(viewportSize: viewportSize, palette: palette, style: ArtStyle.current)

        let jetScale: CGFloat = 0.28
        let jetSize = CGSize(width: jetTexture.size().width * jetScale, height: jetTexture.size().height * jetScale)
        jetSprite.texture = jetTexture
        jetSprite.size = jetSize
        jetContrail.position = CGPoint(x: jetSize.width * 0.34, y: -2.0)
        jetAfterburner.position = CGPoint(x: jetSize.width * 0.36, y: -1.8)

        if !walkerFrames.isEmpty {
            for i in walkers.indices {
                let safeIdx = min(max(walkers[i].frameIndex, 0), walkerFrames.count - 1)
                walkers[i].sprite.texture = walkerFrames[safeIdx]
            }
        }
        if !smokeFrames.isEmpty {
            for i in smokePlumes.indices {
                let t = CGFloat(smokePlumes[i].age / smokePlumes[i].lifetime)
                let frameIdx = min(smokeFrames.count - 1, Int(t * CGFloat(smokeFrames.count)))
                smokePlumes[i].sprite.texture = smokeFrames[frameIdx]
            }
        }

        rebuildTiledLayers()
        applyPaletteVisuals()
        layoutStaticLayers()
        updateParallaxPositions(cameraX: lastCameraX, cameraY: lastCameraY)
    }

    /// City packs supply their own landmark sprites. A missing file hides that slot
    /// instead of falling back to the shared saucer or clock tower, which would put
    /// the same silhouette behind every city.
    private static func loadCityLandmarkTexture(
        assets: AssetManifest,
        filledName: String
    ) -> SKTexture? {
        let citySubdirectory = "images/\(assets.activeCity.assetSubdirectory)"
        guard Bundle.main.url(forResource: filledName, withExtension: "png", subdirectory: citySubdirectory) != nil else {
            return nil
        }
        return assets.texture(named: filledName)
    }

    private func applyLandmarkTextures() {
        if let mothershipTexture {
            mothershipSprite.texture = mothershipTexture
            mothershipSprite.isHidden = false
        } else {
            mothershipSprite.isHidden = true
        }
        if let darkTowerTexture {
            darkTowerSprite.texture = darkTowerTexture
            darkTowerSprite.isHidden = false
        } else {
            darkTowerSprite.isHidden = true
        }
    }

    public func update(dt: TimeInterval, cameraX: CGFloat, cameraY: CGFloat, worldSpeedX: CGFloat) {
        let clampedDT = min(max(dt, 0), 0.05)
        elapsed += clampedDT

        lastCameraX = cameraX
        lastCameraY = cameraY

        updateParallaxPositions(cameraX: cameraX, cameraY: cameraY)
        styledBackdrop?.update(dt: dt, cameraX: cameraX, cameraY: cameraY)
        updateWalkers(dt: clampedDT)
        updateSmokePlumes(dt: clampedDT, cameraX: cameraX, worldSpeedX: worldSpeedX)
        updateJet(dt: clampedDT)

        // Subtle pulse on horizon glow in cyber mode
        if palette.scanlines {
            let pulse = 0.85 + 0.15 * sin(elapsed * 1.4)
            horizonGlowSprite.alpha = CGFloat(pulse) * 0.58
        }
    }

    public func reset() {
        elapsed = 0
        lastCameraX = 0
        lastCameraY = 0
        jetActive = false
        jetLayer.isHidden = true
        jetCooldown = TimeInterval.random(in: 7.5...12.5)

        for i in walkers.indices {
            walkers[i].frameTimer = 0
            walkers[i].frameIndex = 0
            walkers[i].isFiring = false
            walkers[i].stateTimer = TimeInterval.random(in: 5.0...10.0)
            walkers[i].patrolPhase = CGFloat(i) * 1.8
        }

        for i in smokePlumes.indices {
            smokePlumes[i].age = smokePlumes[i].lifetime * Double(i) / Double(max(1, smokePlumes.count))
        }

        updateParallaxPositions(cameraX: 0, cameraY: 0)
    }

    // MARK: - Setup

    private func setupLayerHierarchy() {
        skySprite.zPosition = LayerZ.sky
        skySprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(skySprite)

        horizonGlowSprite.zPosition = LayerZ.horizonGlow
        horizonGlowSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(horizonGlowSprite)

        easterEggLayer.zPosition = LayerZ.easterEggs
        mothershipSprite.anchorPoint = CGPoint(x: 0.5, y: 1.0)
        mothershipSprite.alpha = 0.72
        easterEggLayer.addChild(mothershipSprite)

        darkTowerSprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        darkTowerSprite.alpha = 0.78
        easterEggLayer.addChild(darkTowerSprite)
        applyLandmarkTextures()
        styledBackdrop?.configure(viewportSize: viewportSize, palette: palette, style: ArtStyle.current)
        addChild(easterEggLayer)

        walkerSmokeLayer.zPosition = LayerZ.walkersAndSmoke
        addChild(walkerSmokeLayer)

        backgroundLayer.zPosition = LayerZ.backgroundSkyline
        backgroundSkirt.anchorPoint = CGPoint(x: 0.5, y: 1.0)
        backgroundLayer.addChild(backgroundSkirt)
        addChild(backgroundLayer)

        farHazeSprite.zPosition = LayerZ.farHaze
        farHazeSprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        addChild(farHazeSprite)

        jetLayer.zPosition = LayerZ.jet
        jetLayer.isHidden = true
        addChild(jetLayer)

        midgroundLayer.zPosition = LayerZ.midgroundSkyline
        midgroundSkirt.anchorPoint = CGPoint(x: 0.5, y: 1.0)
        midgroundLayer.addChild(midgroundSkirt)
        addChild(midgroundLayer)

        bottomFogSprite.zPosition = LayerZ.bottomFog
        bottomFogSprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        addChild(bottomFogSprite)

        vignetteSprite.zPosition = LayerZ.vignette
        vignetteSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(vignetteSprite)

        scanlinesSprite.zPosition = LayerZ.scanlines
        scanlinesSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(scanlinesSprite)
    }

    private func setupWalkersAndSmoke() {
        let initialTex = walkerFrames.first
        let specs: [(baseX: CGFloat, baseY: CGFloat, scale: CGFloat, speed: CGFloat, phase: CGFloat)] = [
            (baseX: 0.22, baseY: -0.02, scale: 0.70, speed: 0.14, phase: 0.2),
            (baseX: 0.74, baseY: -0.05, scale: 0.54, speed: 0.11, phase: 2.6)
        ]

        for spec in specs {
            let sprite = SKSpriteNode(texture: initialTex)
            sprite.size = CGSize(width: 120 * spec.scale, height: 80 * spec.scale)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            sprite.zPosition = 0.2
            walkerSmokeLayer.addChild(sprite)

            walkers.append(
                WalkerInstance(
                    sprite: sprite,
                    baseXOffset: spec.baseX,
                    baseYOffset: spec.baseY,
                    scale: spec.scale,
                    patrolPhase: spec.phase,
                    patrolSpeed: spec.speed,
                    frameTimer: 0,
                    frameIndex: 0,
                    isFiring: false,
                    stateTimer: TimeInterval.random(in: 4.5...9.5)
                )
            )
        }

        // Distant rising smoke plumes anchored near skyline horizon
        let plumeSpecs: [(factor: CGFloat, yOff: CGFloat, life: TimeInterval, maxScale: CGFloat, alpha: CGFloat)] = [
            (0.14, -22, 4.4, 1.45, 0.34),
            (0.16, -24, 5.2, 1.65, 0.26),
            (0.49, -18, 4.8, 1.35, 0.30),
            (0.51, -20, 5.6, 1.55, 0.22),
            (0.82, -25, 4.6, 1.40, 0.28),
            (0.84, -22, 5.8, 1.75, 0.20)
        ]

        let smokeTex = smokeFrames.first
        for (idx, spec) in plumeSpecs.enumerated() {
            let sprite = SKSpriteNode(texture: smokeTex)
            sprite.size = CGSize(width: 32, height: 32)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.15)
            sprite.zPosition = 0.1
            walkerSmokeLayer.addChild(sprite)

            smokePlumes.append(
                SmokePlume(
                    sprite: sprite,
                    originFactor: spec.factor,
                    originYOffset: spec.yOff,
                    age: spec.life * Double(idx) / Double(plumeSpecs.count),
                    lifetime: spec.life,
                    driftX: CGFloat.random(in: -18 ... -9),
                    driftY: CGFloat.random(in: 28 ... 42),
                    maxScale: spec.maxScale,
                    baseAlpha: spec.alpha
                )
            )
        }
    }

    private func setupJet() {
        let jetScale: CGFloat = 0.28
        let jetSize = CGSize(width: jetTexture.size().width * jetScale, height: jetTexture.size().height * jetScale)

        jetSprite.texture = jetTexture
        jetSprite.size = jetSize
        jetSprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        jetSprite.zPosition = 0.3

        let contrailTex = Self.makeHorizontalFadeTexture(
            width: 140,
            height: 6,
            leadingAlpha: 0.52,
            trailingAlpha: 0.0
        )
        jetContrail.texture = contrailTex
        jetContrail.size = CGSize(width: 185, height: 5.5)
        jetContrail.anchorPoint = CGPoint(x: 0.0, y: 0.5)
        jetContrail.position = CGPoint(x: jetSize.width * 0.34, y: -2.0)
        jetContrail.zPosition = 0.1

        let burnerTex = Self.makeHorizontalFadeTexture(
            width: 28,
            height: 6,
            leadingAlpha: 0.92,
            trailingAlpha: 0.0
        )
        jetAfterburner.texture = burnerTex
        jetAfterburner.size = CGSize(width: 22, height: 4.5)
        jetAfterburner.anchorPoint = CGPoint(x: 0.0, y: 0.5)
        jetAfterburner.position = CGPoint(x: jetSize.width * 0.36, y: -1.8)
        jetAfterburner.blendMode = .add
        jetAfterburner.zPosition = 0.2

        jetLayer.addChild(jetContrail)
        jetLayer.addChild(jetAfterburner)
        jetLayer.addChild(jetSprite)
    }

    private func rebuildTiledLayers() {
        // Background skyline tiles (480×48)
        for tile in backgroundTiles {
            tile.removeFromParent()
        }
        backgroundTiles.removeAll()

        let bgSize = backgroundTexture.size().width > 0 ? backgroundTexture.size() : CGSize(width: 480, height: 48)
        let bgTileCount = max(3, Int(ceil(viewportSize.width / bgSize.width)) + 2)
        for _ in 0..<bgTileCount {
            let sprite = SKSpriteNode(texture: backgroundTexture)
            sprite.size = bgSize
            sprite.anchorPoint = CGPoint(x: 0.0, y: 0.0)
            sprite.zPosition = 0.1
            backgroundLayer.addChild(sprite)
            backgroundTiles.append(sprite)
        }

        // Midground skyline tiles alternating midground1 / midground2 (480×97)
        for tile in midgroundTiles {
            tile.removeFromParent()
        }
        midgroundTiles.removeAll()

        let midSize = midground1Texture.size().width > 0 ? midground1Texture.size() : CGSize(width: 480, height: 97)
        let midTileCount = max(3, Int(ceil(viewportSize.width / midSize.width)) + 2)
        for _ in 0..<midTileCount {
            let sprite = SKSpriteNode(texture: midground1Texture)
            sprite.size = midSize
            sprite.anchorPoint = CGPoint(x: 0.0, y: 0.0)
            sprite.zPosition = 0.1
            midgroundLayer.addChild(sprite)
            midgroundTiles.append(sprite)
        }
    }

    private func layoutStaticLayers() {
        let w = viewportSize.width
        let h = viewportSize.height

        // Overscan slightly so camera shake never reveals a border pixel.
        skySprite.size = CGSize(width: w + 80, height: h + 80)
        horizonGlowSprite.size = CGSize(width: w + 80, height: h * 0.62)
        horizonGlowSprite.position = CGPoint(x: 0, y: -h * 0.02)

        backgroundSkirt.size = CGSize(width: w + 120, height: h + 80)
        midgroundSkirt.size = CGSize(width: w + 120, height: h + 80)

        farHazeSprite.size = CGSize(width: w + 80, height: h * 0.34)
        farHazeSprite.position = CGPoint(x: 0, y: -h * 0.5 - 20)

        bottomFogSprite.size = CGSize(width: w + 80, height: h * 0.38)
        bottomFogSprite.position = CGPoint(x: 0, y: -h * 0.5 - 20)

        vignetteSprite.size = CGSize(width: w + 64, height: h + 64)
        scanlinesSprite.size = CGSize(width: w + 64, height: h + 64)

        if let mothershipTexture {
            mothershipSprite.size = CGSize(
                width: mothershipTexture.size().width * 0.92,
                height: mothershipTexture.size().height * 0.92
            )
        }
        if let darkTowerTexture {
            darkTowerSprite.size = CGSize(
                width: darkTowerTexture.size().width * 0.95,
                height: darkTowerTexture.size().height * 0.95
            )
        }
    }

    private func rebuildAtmosphereTextures() {
        let skyTex = Self.makeSkyGradientTexture(
            size: CGSize(width: 16, height: 256),
            top: palette.skyTop,
            mid: palette.farFog,
            bottom: palette.skyBottom,
            isCyber: palette.scanlines
        )
        skySprite.texture = skyTex

        let glowTex = Self.makeHorizonGlowTexture(
            size: CGSize(width: 256, height: 128),
            color: palette.scanlines ? palette.secondaryAccent : palette.accent,
            secondary: palette.farFog,
            strength: palette.scanlines ? 0.42 : (palette.weatherKind == .embers ? 0.34 : 0.16)
        )
        horizonGlowSprite.texture = glowTex

        let farHazeTex = Self.makeVerticalGradientTexture(
            size: CGSize(width: 8, height: 128),
            topColor: palette.farFog.withAlphaComponent(0.0),
            bottomColor: palette.farFog.withAlphaComponent((palette.weatherKind == .ash || palette.weatherKind == .snow) ? 0.18 : 0.22)
        )
        farHazeSprite.texture = farHazeTex

        let fogBottomColor = palette.farFog.withAlphaComponent(palette.weatherKind == .neon ? 0.20 : 0.16)
        let bottomFogTex = Self.makeVerticalGradientTexture(
            size: CGSize(width: 8, height: 128),
            topColor: palette.farFog.withAlphaComponent(0.0),
            bottomColor: fogBottomColor
        )
        bottomFogSprite.texture = bottomFogTex

        let vignetteTex = Self.makeVignetteTexture(
            size: CGSize(width: 256, height: 160),
            edgeAlpha: max(0.0, min(0.75, palette.vignetteAlpha))
        )
        vignetteSprite.texture = vignetteTex

        if palette.scanlines {
            let scanTex = Self.makeScanlinesTexture(
                width: 4,
                height: max(120, Int(viewportSize.height.rounded()))
            )
            scanlinesSprite.texture = scanTex
            scanlinesSprite.isHidden = false
            scanlinesSprite.alpha = 0.10
        } else {
            scanlinesSprite.isHidden = true
        }
    }

    private func applyPaletteVisuals() {
        // Compute effective multiplicative tint matching SpriteKit's colorBlendFactor formula:
        // rendered = base * (1 - blend) + (base * tintColor) * blend
        let bgBlend = min(0.92, palette.tintStrength * 1.35)
        let midBlend = min(0.94, palette.tintStrength * 1.45)

        let bgTint = palette.farFog
        let midTint = palette.midTint

        let bgSkirtColor = Self.multipliedColor(base: Self.backgroundBaseRGB, tint: bgTint, blend: bgBlend)
        let midSkirtColor = Self.multipliedColor(base: Self.midgroundBaseRGB, tint: midTint, blend: midBlend)

        for tile in backgroundTiles {
            tile.color = bgTint
            tile.colorBlendFactor = bgBlend
        }
        backgroundSkirt.color = bgSkirtColor

        for tile in midgroundTiles {
            tile.color = midTint
            tile.colorBlendFactor = midBlend
        }
        midgroundSkirt.color = midSkirtColor

        mothershipSprite.color = bgTint
        mothershipSprite.colorBlendFactor = min(0.88, bgBlend + 0.1)
        mothershipSprite.alpha = palette.weatherKind == .neon ? 0.56 : 0.72

        darkTowerSprite.color = bgTint
        darkTowerSprite.colorBlendFactor = min(0.85, bgBlend)
        darkTowerSprite.alpha = palette.weatherKind == .neon ? 0.62 : 0.78

        for walker in walkers {
            walker.sprite.color = palette.midTint
            walker.sprite.colorBlendFactor = min(0.88, palette.tintStrength * 1.3)
            walker.sprite.alpha = palette.weatherKind == .rain ? 0.78 : 0.9
        }

        for plume in smokePlumes {
            plume.sprite.color = palette.farFog
            plume.sprite.colorBlendFactor = min(0.85, palette.tintStrength * 1.2 + 0.12)
        }

        jetSprite.color = palette.midTint
        jetSprite.colorBlendFactor = min(0.75, palette.tintStrength * 1.1)
        jetContrail.color = palette.scanlines ? palette.accent : UIColor.white
        jetContrail.colorBlendFactor = 0.85
        jetAfterburner.color = palette.secondaryAccent
        jetAfterburner.colorBlendFactor = 0.9

        horizonGlowSprite.alpha = palette.scanlines ? 0.55 : (palette.weatherKind == .embers ? 0.7 : 0.45)
    }

    // MARK: - Frame Updates

    private static func verticalParallaxOffsets(cameraY: CGFloat) -> (bg: CGFloat, mid: CGFloat) {
        let delta = min(286, max(-36, cameraY)) - 140
        let bg = max(-22, min(22, -delta * 0.12))
        let mid = max(-50, min(50, -delta * 0.28))
        return (bg, mid)
    }

    private func updateParallaxPositions(cameraX: CGFloat, cameraY: CGFloat) {
        let w = viewportSize.width
        let h = viewportSize.height
        let halfW = w * 0.5
        let halfH = h * 0.5

        // Clamped vertical parallax relative to neutral cameraY (140) keeps skirts covering the bottom at extreme depths/heights.
        let (camYBg, camYMid) = Self.verticalParallaxOffsets(cameraY: cameraY)

        // Far easter eggs (0.015x)
        let eggPeriod = max(w + 480, 1120)
        let mothershipX = Self.wrappedScreenX(
            baseOffset: eggPeriod * 0.34,
            scrollDistance: cameraX * ScrollFactor.easterEgg,
            period: eggPeriod
        )
        mothershipSprite.position = CGPoint(x: mothershipX, y: halfH + 6 + camYBg * 0.4)

        let towerX = Self.wrappedScreenX(
            baseOffset: eggPeriod * 0.78,
            scrollDistance: cameraX * ScrollFactor.easterEgg,
            period: eggPeriod
        )
        darkTowerSprite.position = CGPoint(x: towerX, y: -halfH + h * 0.25 + camYBg * 0.6)

        // Background skyline (0.15x) + seamless skirt
        let bgTileW = backgroundTexture.size().width > 0 ? backgroundTexture.size().width : 480
        let bgBaselineY = -halfH + h * 0.32 + camYBg
        let bgScroll = cameraX * ScrollFactor.background
        let bgSub = Self.positiveModulo(bgScroll, period: bgTileW)
        let bgStartX = -halfW - bgTileW

        for (index, tile) in backgroundTiles.enumerated() {
            let x = bgStartX + CGFloat(index) * bgTileW - bgSub + bgTileW * 0.5
            tile.position = CGPoint(x: x, y: bgBaselineY)
        }
        backgroundSkirt.position = CGPoint(x: 0, y: bgBaselineY + 1)

        // Midground alternating skyline (0.40x) + seamless skirt
        let midTileW = midground1Texture.size().width > 0 ? midground1Texture.size().width : 480
        let midBaselineY = -halfH + h * 0.06 + camYMid
        let midScroll = cameraX * ScrollFactor.midground
        let midBaseIndex = Int(floor(midScroll / midTileW))
        let midSub = midScroll - CGFloat(midBaseIndex) * midTileW
        let midStartX = -halfW - midTileW

        for (index, tile) in midgroundTiles.enumerated() {
            let slotIndex = midBaseIndex + index
            let useSecond = (slotIndex & 1) != 0
            let expectedTexture = useSecond ? midground2Texture : midground1Texture
            if tile.texture !== expectedTexture {
                tile.texture = expectedTexture
            }
            let x = midStartX + CGFloat(index) * midTileW - midSub + midTileW * 0.5
            tile.position = CGPoint(x: x, y: midBaselineY)
        }
        midgroundSkirt.position = CGPoint(x: 0, y: midBaselineY + 1)

        // Walkers (0.08x) positioned right behind background skyline horizon
        let walkerPeriod = max(w + 520, 1280)
        let walkerScroll = cameraX * ScrollFactor.walker
        for walker in walkers {
            let patrolDrift = sin(walker.patrolPhase) * 32
            let x = Self.wrappedScreenX(
                baseOffset: walker.baseXOffset * walkerPeriod + patrolDrift,
                scrollDistance: walkerScroll,
                period: walkerPeriod
            )
            let y = bgBaselineY + 26 + walker.baseYOffset * 40
            walker.sprite.position = CGPoint(x: x, y: y)
        }
    }

    private func updateWalkers(dt: TimeInterval) {
        guard !walkerFrames.isEmpty else { return }

        for i in walkers.indices {
            walkers[i].patrolPhase += walkers[i].patrolSpeed * CGFloat(dt)
            walkers[i].stateTimer -= dt
            walkers[i].frameTimer += dt

            if walkers[i].stateTimer <= 0 {
                walkers[i].isFiring.toggle()
                walkers[i].frameIndex = walkers[i].isFiring ? 6 : 0
                walkers[i].stateTimer = walkers[i].isFiring
                    ? TimeInterval.random(in: 1.4...2.4)
                    : TimeInterval.random(in: 5.5...10.5)
            }

            let stepDuration: TimeInterval = walkers[i].isFiring ? 0.14 : 0.22
            if walkers[i].frameTimer >= stepDuration {
                walkers[i].frameTimer -= stepDuration
                if walkers[i].isFiring && walkerFrames.count >= 12 {
                    let next = walkers[i].frameIndex + 1
                    walkers[i].frameIndex = next > 11 ? 6 : next
                } else {
                    let walkCount = min(6, walkerFrames.count)
                    walkers[i].frameIndex = (walkers[i].frameIndex + 1) % max(1, walkCount)
                }
            }

            let safeIdx = min(max(walkers[i].frameIndex, 0), walkerFrames.count - 1)
            let tex = walkerFrames[safeIdx]
            if walkers[i].sprite.texture !== tex {
                walkers[i].sprite.texture = tex
            }
        }
    }

    private func updateSmokePlumes(dt: TimeInterval, cameraX: CGFloat, worldSpeedX: CGFloat) {
        guard !smokeFrames.isEmpty else { return }
        let period = max(viewportSize.width + 320, 960)
        let (camYBg, _) = Self.verticalParallaxOffsets(cameraY: lastCameraY)
        let bgBaselineY = -viewportSize.height * 0.5 + viewportSize.height * 0.32 + camYBg
        let scroll = cameraX * ScrollFactor.background

        for i in smokePlumes.indices {
            smokePlumes[i].age += dt
            if smokePlumes[i].age >= smokePlumes[i].lifetime {
                smokePlumes[i].age = smokePlumes[i].age.truncatingRemainder(dividingBy: smokePlumes[i].lifetime)
            }

            let t = CGFloat(smokePlumes[i].age / smokePlumes[i].lifetime)
            let baseX = Self.wrappedScreenX(
                baseOffset: smokePlumes[i].originFactor * period,
                scrollDistance: scroll,
                period: period
            )
            let windPush = min(22, max(0, worldSpeedX * 0.03))
            let x = baseX + (smokePlumes[i].driftX - windPush) * t
            let y = bgBaselineY + smokePlumes[i].originYOffset + 42 + smokePlumes[i].driftY * t

            smokePlumes[i].sprite.position = CGPoint(x: x, y: y)
            let scale = 0.55 + t * smokePlumes[i].maxScale
            smokePlumes[i].sprite.setScale(scale)

            // Fade in quickly, hold softly, fade out smoothly near top.
            let fadeIn = min(1.0, t / 0.16)
            let fadeOut = min(1.0, (1.0 - t) / 0.42)
            smokePlumes[i].sprite.alpha = smokePlumes[i].baseAlpha * fadeIn * fadeOut

            let frameIdx = min(smokeFrames.count - 1, Int(t * CGFloat(smokeFrames.count)))
            let tex = smokeFrames[frameIdx]
            if smokePlumes[i].sprite.texture !== tex {
                smokePlumes[i].sprite.texture = tex
            }
        }
    }

    private func updateJet(dt: TimeInterval) {
        if jetActive {
            jetLayer.position.x -= jetSpeed * CGFloat(dt)
            // Subtle high-frequency flicker on afterburner
            jetAfterburner.alpha = 0.72 + 0.22 * CGFloat(sin(elapsed * 18.0))
            if jetLayer.position.x < -viewportSize.width * 0.5 - 290 {
                jetActive = false
                jetLayer.isHidden = true
                jetCooldown = TimeInterval.random(in: 13.0...25.0)
            }
        } else {
            jetCooldown -= dt
            if jetCooldown <= 0 {
                spawnJetFlyby()
            }
        }
    }

    private func spawnJetFlyby() {
        jetActive = true
        jetLayer.isHidden = false
        jetSpeed = CGFloat.random(in: 470...660)
        let y = CGFloat.random(in: viewportSize.height * 0.14 ... viewportSize.height * 0.36)
        jetLayer.position = CGPoint(x: viewportSize.width * 0.5 + 110, y: y)
        onJetFlyby?()
    }

    // MARK: - Math Helpers

    private static func sanitizedSize(_ size: CGSize) -> CGSize {
        CGSize(width: max(320, size.width), height: max(200, size.height))
    }

    private static func positiveModulo(_ value: CGFloat, period: CGFloat) -> CGFloat {
        guard period > 0 else { return 0 }
        var mod = value.truncatingRemainder(dividingBy: period)
        if mod < 0 { mod += period }
        return mod
    }

    private static func wrappedScreenX(baseOffset: CGFloat, scrollDistance: CGFloat, period: CGFloat) -> CGFloat {
        let mod = positiveModulo(baseOffset - scrollDistance, period: period)
        return mod - period * 0.5
    }

    private static func multipliedColor(
        base: (r: CGFloat, g: CGFloat, b: CGFloat),
        tint: UIColor,
        blend: CGFloat
    ) -> UIColor {
        var tr: CGFloat = 1
        var tg: CGFloat = 1
        var tb: CGFloat = 1
        var ta: CGFloat = 1
        tint.getRed(&tr, green: &tg, blue: &tb, alpha: &ta)

        let r = base.r * ((1 - blend) + tr * blend)
        let g = base.g * ((1 - blend) + tg * blend)
        let b = base.b * ((1 - blend) + tb * blend)
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }

    // MARK: - Procedural Texture Generators

    private static func makeSkyGradientTexture(
        size: CGSize,
        top: UIColor,
        mid: UIColor,
        bottom: UIColor,
        isCyber: Bool
    ) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let midColor = isCyber ? mid.withAlphaComponent(0.95) : bottom
            let colors: [CGColor] = isCyber
                ? [top.cgColor, bottom.cgColor, midColor.cgColor]
                : [top.cgColor, mid.cgColor, bottom.cgColor]
            let locations: [CGFloat] = isCyber ? [0.0, 0.58, 1.0] : [0.0, 0.64, 1.0]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors as CFArray,
                locations: locations
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeVerticalGradientTexture(
        size: CGSize,
        topColor: UIColor,
        bottomColor: UIColor
    ) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [topColor.cgColor, bottomColor.cgColor] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeHorizonGlowTexture(
        size: CGSize,
        color: UIColor,
        secondary: UIColor,
        strength: CGFloat
    ) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.52, y: size.height * 0.62)
            let colors = [
                color.withAlphaComponent(strength).cgColor,
                secondary.withAlphaComponent(strength * 0.45).cgColor,
                UIColor.clear.cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.42, 1.0]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 2,
                    endCenter: center,
                    endRadius: size.width * 0.52,
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeVignetteTexture(size: CGSize, edgeAlpha: CGFloat) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let maxR = hypot(size.width * 0.5, size.height * 0.5)
            let colors = [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(edgeAlpha * 0.35).cgColor,
                UIColor.black.withAlphaComponent(edgeAlpha).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.46, 0.78, 1.0]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: maxR,
                    options: [.drawsAfterEndLocation]
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeScanlinesTexture(width: Int, height: Int) -> SKTexture {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            UIColor.black.withAlphaComponent(0.22).setFill()
            var y = 0
            while y < height {
                ctx.fill(CGRect(x: 0, y: y, width: width, height: 1))
                y += 3
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .nearest
        return tex
    }

    private static func makeHorizontalFadeTexture(
        width: Int,
        height: Int,
        leadingAlpha: CGFloat,
        trailingAlpha: CGFloat
    ) -> SKTexture {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor.white.withAlphaComponent(leadingAlpha).cgColor,
                UIColor.white.withAlphaComponent(trailingAlpha).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: CGFloat(width), y: 0),
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }
}
