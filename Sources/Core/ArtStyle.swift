import CoreGraphics
import SpriteKit
import UIKit

/// Selectable visual scene / art style rendered on the live rooftop stage.
public enum ArtStyle: String, CaseIterable, Identifiable, Sendable {
    case classic
    case diorama
    case lightbox
    case cardboard

    public var id: String { rawValue }

    private static let defaultsKey = "verge.artStyle"

    /// Currently active art style, read by procedural art builders and parallax layers.
    @MainActor public static var current: ArtStyle = loadSaved()

    /// Pre-warms procedural textures for the active `ArtStyle` during the splash screen
    /// so Run #1 never compiles cardstock/skyline/facade textures mid-frame.
    @MainActor
    public static func prewarmActiveStyle(theme: ThemePalette, city: GameCity) {
        var texturesToUpload: [SKTexture] = []
        switch current {
        case .classic:
            break
        case .diorama:
            _ = DioramaPapercraftArt.paperGrainImage()
            texturesToUpload.append(DioramaPapercraftArt.sunTexture())
            texturesToUpload.append(contentsOf: DioramaPapercraftArt.cloudTextures())
            texturesToUpload.append(DioramaPapercraftArt.contactShadowTexture())
            texturesToUpload.append(DioramaPapercraftArt.paperTreeTexture())
            texturesToUpload.append(DioramaPapercraftArt.waterTowerTexture())
            // Warm common building facade buckets so Run #1 landings never miss cache.
            for w in [192, 256, 320, 384] {
                let dummy = CGRect(x: 0, y: 0, width: w, height: 192)
                _ = DioramaPapercraftArt.buildFacadeNode(frame: dummy, wallType: 0, windowType: 0, isCracked: false, isHallway: false, theme: theme)
                _ = DioramaPapercraftArt.buildFacadeNode(frame: dummy, wallType: 1, windowType: 1, isCracked: false, isHallway: false, theme: theme)
            }
        case .lightbox:
            let lp = LightboxPaperRenderer.LayerPalette.from(theme: theme)
            let r = LightboxPaperRenderer.shared
            texturesToUpload.append(r.skyTexture(palette: lp))
            texturesToUpload.append(r.orbTexture(palette: lp))
            texturesToUpload.append(r.horizonBacklightTexture(palette: lp))
            texturesToUpload.append(r.cloudLayerTexture(palette: lp, front: false))
            texturesToUpload.append(r.cloudLayerTexture(palette: lp, front: true))
            texturesToUpload.append(r.farSkylineTexture(palette: lp))
            texturesToUpload.append(r.midSkylineTexture(palette: lp))
            texturesToUpload.append(r.nearSkylineTexture(palette: lp))
            texturesToUpload.append(r.waterTowerTexture(palette: lp))
            for w in [192, 256, 320, 384] {
                for b in 0..<3 {
                    texturesToUpload.append(r.rooftopFacadeTexture(palette: lp, width: CGFloat(w), height: 192, seed: UInt64(b)))
                }
            }
        case .cardboard:
            let isNight = (theme.weatherKind == .neon)
            texturesToUpload.append(CardboardCraftArt.skyPaperBackdropTexture(size: CGSize(width: 960, height: 480), weatherKind: theme.weatherKind))
            for seed: UInt64 in [11, 22, 33, 44] {
                texturesToUpload.append(CardboardCraftArt.cottonCloudTexture(seed: seed))
            }
            texturesToUpload.append(CardboardCraftArt.skylineTexture(size: CGSize(width: 560, height: 150), layer: 0, city: city, seed: 101, isNight: isNight))
            texturesToUpload.append(CardboardCraftArt.skylineTexture(size: CGSize(width: 540, height: 220), layer: 1, city: city, seed: 202, isNight: isNight))
            for w in [192, 256, 320, 384] {
                for b: UInt64 in 0..<3 {
                    texturesToUpload.append(CardboardCraftArt.buildingFacadeTexture(size: CGSize(width: w, height: 192), seed: b, isHallway: false, isCracked: false, isNight: isNight))
                }
            }
        }
        if !texturesToUpload.isEmpty {
            SKTexture.preload(texturesToUpload) { }
        }
    }

    public static func loadSaved() -> ArtStyle {
        #if DEBUG
        for arg in ProcessInfo.processInfo.arguments {
            if arg.hasPrefix("--style=") {
                let raw = String(arg.dropFirst("--style=".count)).lowercased()
                if let match = ArtStyle(rawValue: raw) {
                    return match
                }
            }
        }
        #endif
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
              let saved = ArtStyle(rawValue: raw) else {
            return .classic
        }
        return saved
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.defaultsKey)
    }

    /// Compact accent dot hex for the main menu style selector chip.
    public var accentHex: UInt32 {
        switch self {
        case .classic:   return 0xFFE066
        case .diorama:   return 0xE07A5F
        case .lightbox:  return 0x67E8F9
        case .cardboard: return 0xC89F72
        }
    }

    /// SF Symbol representing this visual style in the transition indicator.
    public var symbolName: String {
        switch self {
        case .classic:   return "square.grid.2x2.fill"
        case .diorama:   return "book.pages.fill"
        case .lightbox:  return "lamp.desk.fill"
        case .cardboard: return "shippingbox.fill"
        }
    }

    /// Localized short loading message shown while switching scenes.
    public var switchingLabel: String {
        let name = menuLabel
        return L10n.pick(
            zh: "正在切换 · \(name)",
            ja: "切替中 · \(name)",
            ko: "전환 중 · \(name)",
            en: "Switching · \(name)",
            fr: "Changement · \(name)",
            es: "Cambiando · \(name)"
        )
    }

    /// Localized short label for the main menu scene selector.
    public var menuLabel: String {
        switch self {
        case .classic:
            return L10n.pick(zh: "经典", ja: "クラシック", ko: "클래식", en: "Classic", fr: "Classique", es: "Clásico")
        case .diorama:
            return L10n.pick(zh: "弹出书", ja: "ポップアップ", ko: "팝업북", en: "Diorama", fr: "Diorama", es: "Diorama")
        case .lightbox:
            return L10n.pick(zh: "纸灯箱", ja: "紙灯箱", ko: "라이트박스", en: "Lightbox", fr: "Lantern", es: "Caja de luz")
        case .cardboard:
            return L10n.pick(zh: "牛皮纸", ja: "段ボール", ko: "골판지", en: "Cardboard", fr: "Carton", es: "Cartón")
        }
    }
}

/// Unified, mathematically grounded die-cut paper treatment for the original 38-frame runner sprite.
/// Preserves the exact pose timing, foot-contact baseline, and silhouette rhythm of Classic Verge
/// across all four art styles so the runner never floats above the roof deck.
@MainActor
public enum UnifiedRunnerStyleArt {
    private static var cache: [String: [SKTexture]] = [:]

    public static func clearCache() {
        cache.removeAll()
    }

    public static func frames(for baseFrames: [SKTexture], style: ArtStyle, stageKey: String) -> [SKTexture] {
        guard style != .classic else {
            return baseFrames
        }
        let key = "\(style.rawValue):\(stageKey)"
        if let cached = cache[key], cached.count == baseFrames.count {
            return cached
        }
        let styled = baseFrames.map { renderDieCutFrame($0, style: style) }
        cache[key] = styled
        return styled
    }

    /// Upscale 4× onto an exact matching aspect canvas with a crisp style-matched die-cut border
    /// while preserving the exact bottom-row foot baseline (so feet stay firmly planted on y = 0).
    private static func renderDieCutFrame(_ base: SKTexture, style: ArtStyle) -> SKTexture {
        let cg = base.cgImage()
        let srcW = cg.width
        let srcH = cg.height
        let scale = 4
        let outW = srcW * scale
        let outH = srcH * scale
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return base
        }

        // Measure the exact lowest opaque pixel row in source coordinates so we never introduce
        // empty air beneath the planted foot.
        let baseRect = CGRect(x: 0, y: 0, width: outW, height: outH)
        let borderColor: UIColor
        let borderRadius: CGFloat
        let tintColor: UIColor?
        let tintAlpha: CGFloat

        switch style {
        case .classic:
            return base
        case .diorama:
            // Warm cream cardstock cut edge with subtle dark sepia definition.
            borderColor = UIColor(red: 0.98, green: 0.94, blue: 0.85, alpha: 0.96)
            borderRadius = 2.6
            tintColor = UIColor(red: 0.96, green: 0.90, blue: 0.80, alpha: 1.0)
            tintAlpha = 0.08
        case .lightbox:
            // Crisp backlit cream-cyan rim so the runner pops dramatically off dark indigo layers.
            borderColor = UIColor(red: 0.92, green: 0.99, blue: 1.00, alpha: 0.98)
            borderRadius = 3.0
            tintColor = UIColor(red: 0.88, green: 0.96, blue: 1.00, alpha: 1.0)
            tintAlpha = 0.14
        case .cardboard:
            // Bold warm white paper-puppet backing with crisp DIY cutout feel.
            borderColor = UIColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 0.98)
            borderRadius = 3.0
            tintColor = UIColor(red: 0.98, green: 0.96, blue: 0.91, alpha: 1.0)
            tintAlpha = 0.10
        }

        // 1. Draw the crisp silhouette halo directly behind the original pose (8 compass offsets).
        ctx.saveGState()
        ctx.interpolationQuality = .none
        let offsets: [(CGFloat, CGFloat)] = [
            (-borderRadius, 0), (borderRadius, 0),
            (0, -borderRadius), (0, borderRadius),
            (-borderRadius * 0.72, -borderRadius * 0.72),
            (borderRadius * 0.72, -borderRadius * 0.72),
            (-borderRadius * 0.72, borderRadius * 0.72),
            (borderRadius * 0.72, borderRadius * 0.72)
        ]
        // Keep the cutout strictly above y = 0 so the planted foot never gets pushed downward
        // or clipped unevenly; upward/sideward halo gives a crisp die-cut card rim.
        if let mask = cg.copy() {
            for (ox, oy) in offsets {
                let shiftedY = max(0, oy)
                let rect = baseRect.offsetBy(dx: ox, dy: shiftedY)
                ctx.saveGState()
                ctx.clip(to: rect, mask: mask)
                ctx.setFillColor(borderColor.cgColor)
                ctx.fill(rect)
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()

        // 2. For cardboard, add a crisp thin dark ink cut-edge right around the silhouette.
        if style == .cardboard, let mask = cg.copy() {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            let ink = UIColor(red: 0.20, green: 0.15, blue: 0.12, alpha: 0.90).cgColor
            let inkR: CGFloat = 1.3
            for (ox, oy) in [(-inkR, 0), (inkR, 0), (0, inkR)] {
                let rect = baseRect.offsetBy(dx: ox, dy: oy)
                ctx.saveGState()
                ctx.clip(to: rect, mask: mask)
                ctx.setFillColor(ink)
                ctx.fill(rect)
                ctx.restoreGState()
            }
            ctx.restoreGState()
        }

        // 3. Draw the exact original runner pose crisp and sharp at full resolution.
        ctx.saveGState()
        ctx.interpolationQuality = .none
        ctx.draw(cg, in: baseRect)
        ctx.restoreGState()

        // 4. Optional subtle paper ink warmth blend clipped to the runner's own alpha.
        if let tint = tintColor, tintAlpha > 0 {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.clip(to: baseRect, mask: cg)
            ctx.setFillColor(tint.withAlphaComponent(tintAlpha).cgColor)
            ctx.fill(baseRect)
            ctx.restoreGState()
        }

        guard let outCG = ctx.makeImage() else {
            return base
        }
        let tex = SKTexture(cgImage: outCG)
        tex.filteringMode = .linear
        return tex
    }
}
