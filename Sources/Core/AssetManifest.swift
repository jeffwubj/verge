import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Centralized texture loader, sprite-sheet slicer, and tiling generator for Verge.
///
/// All textures are loaded from `Bundle.main/images/<name>.png` with `.nearest` filtering
/// to preserve crisp pixel art. Verge ships its own original art pack in `Assets/images`,
/// copied into `images/` in the app bundle; `ProceduralArtGenerator` remains only as a
/// safety fallback.
@MainActor
public final class AssetManifest {
    public static let shared = AssetManifest()

    /// Active city used to resolve optional per-city art overrides under `images/city/<rawValue>/`.
    public private(set) var activeCity: GameCity = GameCity.loadSaved()

    private var textureCache: [String: SKTexture] = [:]
    private var uiImageCache: [String: UIImage] = [:]
    private var tiledCache: [String: SKTexture] = [:]
    private var superTileCache: [String: SKTexture] = [:]
    private var sliceCache: [String: [SKTexture]] = [:]
    private var bossTextureCache: [String: SKTexture] = [:]
    private var bossPixel: SKTexture?

    private init() {}

    /// Switches the active city art pack. If changed, clears all texture caches so city
    /// sprites and base fallbacks reload cleanly without stale textures.
    public func setActiveCity(_ city: GameCity) {
        guard city != activeCity else { return }
        activeCity = city
        clearAllCaches()
    }

    // MARK: - Boss Textures

    /// Boss silhouette for `city`: bundled `boss.png` from the city pack or base `images/`
    /// when present, otherwise the deterministic `BossArtGenerator` drawing for that city.
    public func bossSilhouetteTexture(for city: GameCity) -> SKTexture {
        bossTexture(named: city.bossStyle.bossAssetName, city: city)
    }

    /// Device the boss throws in `city`, resolved like `bossSilhouetteTexture(for:)`.
    public func bossProjectileTexture(for city: GameCity) -> SKTexture {
        bossTexture(named: city.bossStyle.projectile.assetName, city: city)
    }

    /// True when a bundled boss image exists for `city` (city pack first, then base images).
    public func hasBundledBossImage(named name: String, city: GameCity) -> Bool {
        bossImageURL(forKey: normalizedName(name), city: city) != nil
    }

    /// 1×1 white pixel used by boss particle effects (tinted per particle).
    public func bossPixelTexture() -> SKTexture {
        if let bossPixel {
            return bossPixel
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        bossPixel = texture
        return texture
    }

    private func bossTexture(named name: String, city: GameCity) -> SKTexture {
        let key = "boss:\(city.rawValue):\(normalizedName(name))"
        if let cached = bossTextureCache[key] {
            return cached
        }
        let image: UIImage
        if let url = bossImageURL(forKey: normalizedName(name), city: city),
           let bundled = UIImage(contentsOfFile: url.path) {
            image = bundled
        } else if let generated = BossArtGenerator.image(named: name, city: city) {
            image = generated
        } else {
            image = UIImage()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        bossTextureCache[key] = texture
        return texture
    }

    private func bossImageURL(forKey key: String, city: GameCity) -> URL? {
        if let cityURL = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "images/\(city.assetSubdirectory)") {
            return cityURL
        }
        return Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "images")
    }

    // MARK: - Typed Sprite Sheet Accessors

    /// 38 frames from `player.png` (1140×30, each 30×30).
    /// Indices: `0...15` run, `16...19` jump, `20...26` fall, `27...37` stumble (`28` = slide).
    public var playerFrames: [SKTexture] {
        playerFrames(stage: 0)
    }

    /// 38 frames for a progressive outfit-shedding stage (`0` full suit + briefcase,
    /// `1` no briefcase, `2` barefoot, `3` shirt + loose tie, `4` undershirt).
    public func playerFrames(stage: Int) -> [SKTexture] {
        let clamped = max(0, min(4, stage))
        let name = clamped == 0 ? "player" : "player-stage\(clamped)"
        if clamped > 0 && !hasImage(named: name) {
            return sliceHorizontalSheet(named: "player", frameWidth: 30, frameHeight: 30)
        }
        return sliceHorizontalSheet(named: name, frameWidth: 30, frameHeight: 30)
    }

    /// 4 frames from `obstacles.png` (72×18, each 18×18).
    public var obstacles1: [SKTexture] {
        sliceHorizontalSheet(named: "obstacles", frameWidth: 18, frameHeight: 18)
    }

    /// 2 frames from `obstacles2.png` (36×18, each 18×18).
    public var obstacles2: [SKTexture] {
        sliceHorizontalSheet(named: "obstacles2", frameWidth: 18, frameHeight: 18)
    }

    /// 4 frames from `dove.png` (40×10, each 10×10). Indices `0...2` fly, `3` idle.
    public var doveFrames: [SKTexture] {
        sliceHorizontalSheet(named: "dove", frameWidth: 10, frameHeight: 10)
    }

    /// 4 frames from `doors.png` (60×24, each 15×24).
    public var doorFrames: [SKTexture] {
        sliceHorizontalSheet(named: "doors", frameWidth: 15, frameHeight: 24)
    }

    /// 48 frames from `glass.png` (384×8, each 8×8).
    public var glassShards: [SKTexture] {
        sliceHorizontalSheet(named: "glass", frameWidth: 8, frameHeight: 8)
    }

    /// 4 frames from `smoke.png` (128×32, each 32×32).
    public var smokeFrames: [SKTexture] {
        sliceHorizontalSheet(named: "smoke", frameWidth: 32, frameHeight: 32)
    }

    /// 2 frames from `bomb.png` (40×80, vertical 1×2 grid of 40×40).
    public var bombFrames: [SKTexture] {
        sliceGridSheet(named: "bomb", columns: 1, rows: 2)
    }

    /// 12 frames from `walker.png` (1440×80, each 120×80).
    /// Indices: `0...5` walk, `6...11` fire.
    public var walkerFrames: [SKTexture] {
        sliceHorizontalSheet(named: "walker", frameWidth: 120, frameHeight: 80)
    }

    // MARK: - Single Texture Loading

    /// Loads and caches a single PNG texture from `BundleAssets/images`.
    /// Accepts either `"player"` or `"player.png"`.
    public func texture(named name: String) -> SKTexture {
        let key = normalizedName(name)
        if let cached = textureCache[key] {
            return cached
        }

        let texture: SKTexture
        if let image = loadSourceImage(named: key) {
            texture = SKTexture(image: image)
        } else {
            texture = makePlaceholderTexture(size: CGSize(width: 16, height: 16))
        }
        texture.filteringMode = .nearest
        textureCache[key] = texture
        return texture
    }

    /// Checks whether an image file exists in the active city pack or base `images/` folder.
    public func hasImage(named name: String) -> Bool {
        let key = normalizedName(name)
        return imageURL(forKey: key) != nil
    }

    // MARK: - Sprite Sheet Slicing

    /// Slices a horizontal sprite sheet left-to-right into crisp `.nearest` `SKTexture` frames.
    ///
    /// SpriteKit's `SKTexture(rect:in:)` uses normalized bottom-left origin coordinates.
    public func sliceHorizontalSheet(
        named name: String,
        frameWidth: CGFloat,
        frameHeight: CGFloat
    ) -> [SKTexture] {
        let key = normalizedName(name)
        let cacheKey = "h:\(key):\(Int(frameWidth))x\(Int(frameHeight))"
        if let cached = sliceCache[cacheKey] {
            return cached
        }

        let sheet = texture(named: key)
        let sheetSize = sheet.size()
        guard sheetSize.width > 0, sheetSize.height > 0, frameWidth > 0, frameHeight > 0 else {
            return [sheet]
        }

        let count = Int(floor(sheetSize.width / frameWidth))
        guard count > 0 else {
            return [sheet]
        }

        let normW = frameWidth / sheetSize.width
        let normH = min(frameHeight / sheetSize.height, 1.0)
        // Anchor to top row in image space (top-left origin -> high Y in bottom-left origin).
        let normY = max(0, (sheetSize.height - frameHeight) / sheetSize.height)

        var frames: [SKTexture] = []
        frames.reserveCapacity(count)
        for index in 0..<count {
            let normX = (CGFloat(index) * frameWidth) / sheetSize.width
            let rect = CGRect(x: normX, y: normY, width: normW, height: normH)
            let frame = SKTexture(rect: rect, in: sheet)
            frame.filteringMode = .nearest
            frames.append(frame)
        }

        sliceCache[cacheKey] = frames
        return frames
    }

    /// Slices a grid sprite sheet in reading order (top-to-bottom rows, left-to-right columns).
    ///
    /// Correctly maps top-down rows into SpriteKit's bottom-left normalized texture coordinates.
    public func sliceGridSheet(
        named name: String,
        columns: Int,
        rows: Int
    ) -> [SKTexture] {
        let key = normalizedName(name)
        let cacheKey = "g:\(key):\(columns)x\(rows)"
        if let cached = sliceCache[cacheKey] {
            return cached
        }

        let sheet = texture(named: key)
        guard columns > 0, rows > 0 else {
            return [sheet]
        }

        let cellW = 1.0 / CGFloat(columns)
        let cellH = 1.0 / CGFloat(rows)

        var frames: [SKTexture] = []
        frames.reserveCapacity(columns * rows)
        for row in 0..<rows {
            let normY = CGFloat(rows - 1 - row) * cellH
            for col in 0..<columns {
                let normX = CGFloat(col) * cellW
                let rect = CGRect(x: normX, y: normY, width: cellW, height: cellH)
                let frame = SKTexture(rect: rect, in: sheet)
                frame.filteringMode = .nearest
                frames.append(frame)
            }
        }

        sliceCache[cacheKey] = frames
        return frames
    }

    // MARK: - Tiling Helper

    /// Returns a crisp, non-stretched texture created by repeating `named` across `width × height` pixels.
    public func tiledTexture(named name: String, width: CGFloat, height: CGFloat) -> SKTexture {
        let key = normalizedName(name)
        let w = max(1, Int(ceil(width)))
        let h = max(1, Int(ceil(height)))
        let cacheKey = "t:\(key):\(w)x\(h)"

        if let cached = tiledCache[cacheKey] {
            return cached
        }

        guard let sourceImage = loadSourceImage(named: key),
              let cgSource = sourceImage.cgImage,
              cgSource.width > 0,
              cgSource.height > 0 else {
            return texture(named: key)
        }

        let tileW = cgSource.width
        let tileH = cgSource.height

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        let tiledImage = renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            ctx.interpolationQuality = .none
            ctx.setShouldAntialias(false)

            // Draw with standard UIKit top-left origin so repeating rows align cleanly.
            var y = 0
            while y < h {
                var x = 0
                while x < w {
                    sourceImage.draw(in: CGRect(x: x, y: y, width: tileW, height: tileH))
                    x += tileW
                }
                y += tileH
            }
        }

        let skTexture = SKTexture(image: tiledImage)
        skTexture.filteringMode = .nearest
        tiledCache[cacheKey] = skTexture
        return skTexture
    }

    /// Returns a pre-tiled super-tile (~128×128, an exact multiple of the base tile size)
    /// cached once per texture name. Cuts building wall child node counts from ~900 (for 16×16 tiles)
    /// down to ~16 while avoiding unbounded per-size bitmap allocation.
    public func superTileTexture(named name: String, maxDimension: Int = 128) -> SKTexture {
        let key = normalizedName(name)
        if let cached = superTileCache[key] {
            return cached
        }
        let baseTex = texture(named: key)
        guard let sourceImage = loadSourceImage(named: key),
              let cgSource = sourceImage.cgImage,
              cgSource.width > 0,
              cgSource.height > 0 else {
            superTileCache[key] = baseTex
            return baseTex
        }
        let tileW = cgSource.width
        let tileH = cgSource.height
        // If already large enough, reuse the single base texture directly.
        if tileW >= maxDimension && tileH >= maxDimension {
            superTileCache[key] = baseTex
            return baseTex
        }
        let cols = max(1, maxDimension / tileW)
        let rows = max(1, maxDimension / tileH)
        let w = tileW * cols
        let h = tileH * rows

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        let image = renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            ctx.interpolationQuality = .none
            ctx.setShouldAntialias(false)
            for row in 0..<rows {
                let y = row * tileH
                for col in 0..<cols {
                    sourceImage.draw(in: CGRect(x: col * tileW, y: y, width: tileW, height: tileH))
                }
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .nearest
        superTileCache[key] = tex
        return tex
    }

    /// Clears cached generated textures (e.g., on memory warning).
    public func clearTiledCache() {
        tiledCache.removeAll()
        superTileCache.removeAll()
    }

    /// Clears all cached textures, UI images, tiled textures, and sprite-sheet slices.
    public func clearAllCaches() {
        textureCache.removeAll()
        uiImageCache.removeAll()
        tiledCache.removeAll()
        superTileCache.removeAll()
        sliceCache.removeAll()
        bossTextureCache.removeAll()
        bossPixel = nil
    }

    /// Preloads the boss silhouette, projectile, and particle pixel for `city` so the first
    /// boss encounter never triggers synchronous drawing mid-run.
    public func prewarmBossTextures(for city: GameCity) {
        let textures = [bossSilhouetteTexture(for: city), bossProjectileTexture(for: city), bossPixelTexture()]
        SKTexture.preload(textures) {}
    }

    /// Preloads all gameplay sprite sheets and prop textures once after the first frame
    /// so spawning a bomb, hallway, crane, billboard, giant leg, or glass shatter never
    /// triggers synchronous image generation mid-run.
    public func prewarmGameplayTextures() {
        _ = playerFrames
        for stage in 1...4 {
            _ = playerFrames(stage: stage)
        }
        _ = obstacles1
        _ = obstacles2
        _ = doveFrames
        _ = doorFrames
        _ = glassShards
        _ = smokeFrames
        _ = bombFrames
        _ = walkerFrames

        let names: [String] = [
            "demo_gibs",
            "shed-briefcase", "shed-paper", "shed-shoe", "shed-jacket", "shed-shirt",
            "hall1", "hall2",
            "ac-trimmed", "access", "dishes-trimmed", "fence-trimmed",
            "reservoir-trimmed", "skylight", "escape-trimmed-filled",
            "antenna-left", "antenna-right",
            "antenna2-trimmed", "antenna3-trimmed", "antenna4-trimmed",
            "antenna5-trimmed", "antenna6-trimmed",
            "crane1", "crane2-filled", "crane3", "crane4", "crane5",
            "billboard_bottom-left", "billboard_bottom-middle", "billboard_bottom-right",
            "billboard_catwalk-left", "billboard_catwalk-middle", "billboard_catwalk-right",
            "billboard_middle-left", "billboard_middle-right", "billboard_post2",
            "billboard_top-left", "billboard_top-middle", "billboard_top-right",
            "pipe1-left", "pipe1-right", "pipe2-left", "pipe2-middle", "pipe2-right",
            "giant_leg_bottom", "giant_leg_top",
            "jet", "mothership", "dark_tower",
            "background-trimmed", "midground1-trimmed", "midground2-trimmed"
        ]
        var prewarmList: [SKTexture] = []
        prewarmList.reserveCapacity(names.count + 48)
        for name in names {
            prewarmList.append(texture(named: name))
        }
        for i in 1...4 {
            prewarmList.append(superTileTexture(named: "wall\(i)-left"))
            prewarmList.append(superTileTexture(named: "wall\(i)-right"))
            if i <= 2 {
                prewarmList.append(superTileTexture(named: "floor\(i)-left"))
                prewarmList.append(superTileTexture(named: "floor\(i)-middle"))
                prewarmList.append(superTileTexture(named: "floor\(i)-right"))
            }
            prewarmList.append(superTileTexture(named: "roof\(i)-left"))
            prewarmList.append(superTileTexture(named: "roof\(i)-middle"))
            prewarmList.append(superTileTexture(named: "roof\(i)-right"))
            prewarmList.append(texture(named: "roof\(i)-left-cracked"))
            prewarmList.append(texture(named: "roof\(i)-middle-cracked"))
            prewarmList.append(texture(named: "roof\(i)-right-cracked"))
        }
        prewarmList.append(superTileTexture(named: "hall1"))
        prewarmList.append(superTileTexture(named: "hall2"))
        prewarmList.append(bossSilhouetteTexture(for: activeCity))
        prewarmList.append(bossProjectileTexture(for: activeCity))
        prewarmList.append(bossPixelTexture())
        SKTexture.preload(prewarmList) {}
    }

    // MARK: - Private Helpers

    private func normalizedName(_ name: String) -> String {
        if name.lowercased().hasSuffix(".png") {
            return String(name.dropLast(4))
        }
        return name
    }

    /// Bundled PNG if present, otherwise the original procedural image for that name.
    private func loadSourceImage(named key: String) -> UIImage? {
        if let cached = uiImageCache[key] {
            return cached
        }
        if let bundled = loadBundledImage(named: key) {
            uiImageCache[key] = bundled
            return bundled
        }
        guard let generated = ProceduralArtGenerator.image(named: key) else {
            return nil
        }
        uiImageCache[key] = generated
        return generated
    }

    private func imageURL(forKey key: String) -> URL? {
        let citySubdirectory = "images/\(activeCity.assetSubdirectory)"
        if let cityURL = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: citySubdirectory) {
            return cityURL
        }
        return Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "images")
    }

    private func loadBundledImage(named key: String) -> UIImage? {
        guard let url = imageURL(forKey: key) else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }

    private func makePlaceholderTexture(size: CGSize) -> SKTexture {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            UIColor.magenta.withAlphaComponent(0.7).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.black.withAlphaComponent(0.5).setStroke()
            ctx.stroke(CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .nearest
        return tex
    }
}
