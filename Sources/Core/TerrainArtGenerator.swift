import CoreGraphics
import SpriteKit
import UIKit

/// Procedural pixel-art node builders for slopes, swimmable clear water, and subway theatre.
///
/// Matches Verge's crisp `.nearest` pixel aesthetic using `PixelCanvas` raster textures
/// and flat pixel-aligned `SKSpriteNode` / `SKShapeNode` geometry. Accepts only primitive
/// geometry so this module compiles standalone.
@MainActor
public enum TerrainArtGenerator {

    public enum SubwayCarStyle: String, CaseIterable, Sendable {
        case nyGraffiti
        case nyExpress
        case londonTube
        case tokyoCommuter
        case bangkokBTS
    }

    // MARK: - Helpers

    private static func makePixelTexture(from canvas: PixelCanvas) -> SKTexture {
        let image = canvas.image() ?? UIImage()
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }

    private static func color(_ rgba: RGBA, alphaOverride: CGFloat? = nil) -> UIColor {
        UIColor(
            red: CGFloat(rgba.r) / 255.0,
            green: CGFloat(rgba.g) / 255.0,
            blue: CGFloat(rgba.b) / 255.0,
            alpha: alphaOverride ?? (CGFloat(rgba.a) / 255.0)
        )
    }

    private static func pixelRect(
        _ size: CGSize,
        color: UIColor,
        anchor: CGPoint = CGPoint(x: 0, y: 0),
        position: CGPoint = .zero,
        zPosition: CGFloat = 0,
        name: String? = nil
    ) -> SKSpriteNode {
        let node = SKSpriteNode(color: color, size: size)
        node.anchorPoint = anchor
        node.position = position
        node.zPosition = zPosition
        node.name = name
        return node
    }

    private static func interpolateY(along sorted: [CGPoint], at x: CGFloat) -> CGFloat {
        guard let first = sorted.first, let last = sorted.last else { return 0 }
        if x <= first.x { return first.y }
        if x >= last.x { return last.y }
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i]
            let b = sorted[i + 1]
            if x >= a.x && x <= b.x {
                let dx = b.x - a.x
                if dx <= 0.0001 { return b.y }
                let t = (x - a.x) / dx
                return a.y + (b.y - a.y) * t
            }
        }
        return last.y
    }

    private static func slopePalette(for city: GameCity) -> (
        body: RGBA, bodyDark: RGBA, accent: RGBA, trim: RGBA, edgeGlow: RGBA, mortar: RGBA, ink: RGBA
    ) {
        let p = CityArtPalette.palette(for: city)
        switch city {
        case .newYork:
            return (
                body: .hex(0x283C4E),
                bodyDark: .hex(0x182534),
                accent: .hex(0x4EE8FF),
                trim: .hex(0x88B6CC),
                edgeGlow: .hex(0x70F4FF),
                mortar: .hex(0x1F3042),
                ink: .hex(0x0E1622)
            )
        case .shanghai:
            return (
                body: .hex(0x2B485E),
                bodyDark: .hex(0x192C3D),
                accent: .hex(0xFFBF4D),
                trim: .hex(0x90DCE8),
                edgeGlow: .hex(0xFFE08C),
                mortar: .hex(0x20394C),
                ink: .hex(0x0E1B28)
            )
        case .beijing:
            return (
                body: .hex(0x5E2C27),
                bodyDark: .hex(0x3B1A17),
                accent: .hex(0xE8B84E),
                trim: .hex(0xC94B3B),
                edgeGlow: .hex(0xFFD878),
                mortar: .hex(0x4A221E),
                ink: .hex(0x210F0D)
            )
        case .tokyo:
            return (
                body: .hex(0x273A4A),
                bodyDark: .hex(0x192633),
                accent: .hex(0x4ECBA8),
                trim: .hex(0xE6B958),
                edgeGlow: .hex(0x8CF2D8),
                mortar: .hex(0x1E2E3B),
                ink: .hex(0x0F1720)
            )
        case .bangkok:
            return (
                body: .hex(0x3B5E54),
                bodyDark: .hex(0x243D36),
                accent: .hex(0xF0C04E),
                trim: .hex(0xDE6248),
                edgeGlow: .hex(0xFFE28A),
                mortar: .hex(0x2F4E45),
                ink: .hex(0x172622)
            )
        case .barcelona:
            return (
                body: .hex(0xC46F4E),
                bodyDark: .hex(0x8F4C34),
                accent: .hex(0xF2C97D),
                trim: .hex(0xE69568),
                edgeGlow: .hex(0xFFE3A8),
                mortar: .hex(0xA65B40),
                ink: .hex(0x3B1E14)
            )
        case .losAngeles:
            return (
                body: .hex(0xD49F77),
                bodyDark: .hex(0x9E7150),
                accent: .hex(0xE86E51),
                trim: .hex(0xF5D4A8),
                edgeGlow: .hex(0xFFF0C9),
                mortar: .hex(0xB88762),
                ink: .hex(0x3F2B1E)
            )
        case .sanFrancisco:
            return (
                body: .hex(0x4E5B6B),
                bodyDark: .hex(0x333D4A),
                accent: .hex(0xD95948),
                trim: .hex(0x9AA9B8),
                edgeGlow: .hex(0xF2DEC2),
                mortar: .hex(0x3F4B59),
                ink: .hex(0x19202B)
            )
        case .london:
            return (
                body: p.wall,
                bodyDark: p.wallDark,
                accent: p.accent,
                trim: .hex(0xB09884),
                edgeGlow: .hex(0xF5DFB3),
                mortar: .hex(0x4A3A36),
                ink: .hex(0x1B1618)
            )
        }
    }

    // MARK: - 1. Slope Node

    /// Builds a full architectural cutaway slope body beneath `points` down to `minY - depth`.
    public static func makeSlopeNode(
        points: [CGPoint],
        depth: CGFloat,
        city: GameCity,
        isUphill: Bool,
        hasKicker: Bool
    ) -> SKNode {
        let root = SKNode()
        root.name = "terrain.slope.\(city.rawValue)"
        guard points.count >= 2 else { return root }

        let sorted = points.sorted { $0.x < $1.x }
        let minX = sorted.first!.x
        let maxX = sorted.last!.x
        let maxY = sorted.map(\.y).max() ?? 0
        let minY = sorted.map(\.y).min() ?? 0
        let baseY = minY - max(24, depth)
        let worldWidth = maxX - minX
        let worldHeight = maxY - baseY
        guard worldWidth > 1, worldHeight > 1 else { return root }

        // 1 pixel in PixelCanvas = `pixelSize` scene points; cap dimensions for fast rasterization.
        let desiredPixelSize: CGFloat = 2.0
        let pixelSize = max(desiredPixelSize, max(worldWidth / 512.0, worldHeight / 256.0))
        let pxW = max(8, Int(ceil(worldWidth / pixelSize)))
        let pxH = max(8, Int(ceil(worldHeight / pixelSize)))

        let canvas = PixelCanvas(width: pxW, height: pxH)
        let sp = slopePalette(for: city)
        var rng = CityArtRNG(
            seed: UInt64(bitPattern: Int64(city.rawValue.hashValue))
                ^ (isUphill ? 0x51A0_0001 : 0xD0B4_0002)
                ^ (hasKicker ? 0xC1C4_0003 : 0)
        )

        // Precompute top surface row (PixelCanvas is Y-down: row 0 = maxY, row pxH-1 = baseY).
        var surfaceRow = [Int](repeating: 0, count: pxW)
        for col in 0..<pxW {
            let wx = minX + (CGFloat(col) + 0.5) * pixelSize
            let wy = interpolateY(along: sorted, at: wx)
            let row = Int(round((maxY - wy) / pixelSize))
            surfaceRow[col] = max(0, min(pxH - 1, row))
        }

        // Fill solid architectural body beneath the polyline.
        for col in 0..<pxW {
            let top = surfaceRow[col]
            let bodyHeight = pxH - top
            guard bodyHeight > 0 else { continue }
            canvas.vLine(col, top, bodyHeight, sp.body)
            // Subtle lower cutaway darkening.
            let shadeStart = min(pxH - 1, top + max(18, bodyHeight * 2 / 3))
            canvas.vLine(col, shadeStart, pxH - shadeStart, sp.bodyDark)
        }

        // City-specific architectural facade inside the cutaway mass.
        switch city {
        case .newYork, .shanghai:
            drawGlassCurtainFacade(canvas, surfaceRow: surfaceRow, sp: sp, rng: &rng)
        case .beijing, .tokyo, .bangkok:
            drawTiledEaveFacade(canvas, surfaceRow: surfaceRow, sp: sp, city: city)
        case .barcelona, .losAngeles:
            drawTerracottaStuccoFacade(canvas, surfaceRow: surfaceRow, sp: sp, city: city)
        case .sanFrancisco, .london:
            drawRivetedViaductFacade(canvas, surfaceRow: surfaceRow, sp: sp)
        }

        // Bottom grounding ink border.
        canvas.hLine(0, pxH - 1, pxW, sp.ink)
        // Left & right crisp side edge outlines.
        canvas.vLine(0, surfaceRow[0], pxH - surfaceRow[0], sp.ink)
        canvas.vLine(pxW - 1, surfaceRow[pxW - 1], pxH - surfaceRow[pxW - 1], sp.ink)

        // Highlighted top running surface (2-3px crisp lit edge).
        let capEdge = isUphill ? CitySetPieceArt.lighten(sp.edgeGlow, 0.1) : sp.edgeGlow
        for col in 0..<pxW {
            let top = surfaceRow[col]
            canvas.set(col, top, capEdge)
            if top + 1 < pxH { canvas.set(col, top + 1, sp.accent) }
            if top + 2 < pxH { canvas.set(col, top + 2, sp.trim) }
            if top + 3 < pxH { canvas.set(col, top + 3, sp.ink) }
        }

        // Kicker launch lip upward chevron stripes along the final section.
        if hasKicker {
            let startCol = max(0, pxW - max(18, pxW / 6))
            for col in startCol..<pxW {
                let top = surfaceRow[col]
                let stripe = (col - startCol) % 6
                if stripe < 3 {
                    let y0 = min(pxH - 2, top + 1)
                    let y1 = min(pxH - 1, top + 5)
                    for py in y0...y1 {
                        canvas.set(col, py, py <= top + 2 ? RGBA.hex(0xFFFFFF) : sp.accent)
                    }
                    // Tiny upward chevron tip above the surface lip.
                    if stripe == 1 && top >= 2 {
                        canvas.set(col, top - 1, sp.edgeGlow)
                    } else if stripe == 1 && top >= 1 {
                        canvas.set(col, top - 1, sp.accent)
                    }
                }
            }
        }

        let texture = makePixelTexture(from: canvas)
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: worldWidth, height: worldHeight))
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: minX, y: baseY)
        sprite.name = "terrain.slope.body"
        root.addChild(sprite)

        // Subtle crisp glow accent line node when kicker is present so tests/effects can query it.
        if hasKicker {
            let lipPath = CGMutablePath()
            let kickerStart = max(0, sorted.count - 2)
            lipPath.move(to: sorted[kickerStart])
            for pt in sorted[(kickerStart + 1)...] {
                lipPath.addLine(to: pt)
            }
            let lip = SKShapeNode(path: lipPath)
            lip.strokeColor = color(sp.edgeGlow)
            lip.lineWidth = 2.0
            lip.isAntialiased = false
            lip.zPosition = 2
            lip.name = "terrain.slope.kicker"
            root.addChild(lip)
        }

        return root
    }

    private static func drawGlassCurtainFacade(
        _ c: PixelCanvas,
        surfaceRow: [Int],
        sp: (body: RGBA, bodyDark: RGBA, accent: RGBA, trim: RGBA, edgeGlow: RGBA, mortar: RGBA, ink: RGBA),
        rng: inout CityArtRNG
    ) {
        let pxW = c.width
        let pxH = c.height
        // Glass curtain wall mullions + diagonal reflections + steel trusses.
        let mullionStep = 12
        for col in stride(from: 6, to: pxW, by: mullionStep) {
            let top = surfaceRow[col] + 4
            if top < pxH {
                c.vLine(col, top, pxH - top, sp.trim)
                if col + 1 < pxW {
                    c.vLine(col + 1, top, pxH - top, sp.ink)
                }
            }
            // Cross steel truss braces inside alternating bays.
            if (col / mullionStep) % 2 == 0 {
                let nextCol = min(pxW - 1, col + mullionStep)
                let midTop = max(surfaceRow[col], surfaceRow[nextCol]) + 10
                if midTop + 14 < pxH {
                    c.line(col + 1, midTop, nextCol, midTop + 14, sp.mortar)
                    c.line(nextCol, midTop, col + 1, midTop + 14, sp.mortar)
                }
            }
        }
        // Horizontal glass transoms and bright interior reflection panes.
        for col in 0..<pxW where col % mullionStep == 2 {
            let top = surfaceRow[col] + 8
            let maxBayEnd = min(pxW, col + mullionStep - 2)
            let bayW = max(1, maxBayEnd - col - 1)
            var y = top
            while y + 6 < pxH - 2 {
                c.hLine(col - 1, y, bayW + 2, sp.mortar)
                let lit = rng.chance(0.42)
                if lit && bayW >= 4 {
                    let pane = RGBA.rgb(Int(sp.accent.r), Int(sp.accent.g), Int(sp.accent.b), 70)
                    c.fillRect(col, y + 1, bayW, 5, pane)
                    c.line(col, y + 5, col + min(4, bayW - 1), y + 1, RGBA.rgb(255, 255, 255, 95))
                }
                y += 10
            }
        }
    }

    private static func drawTiledEaveFacade(
        _ c: PixelCanvas,
        surfaceRow: [Int],
        sp: (body: RGBA, bodyDark: RGBA, accent: RGBA, trim: RGBA, edgeGlow: RGBA, mortar: RGBA, ink: RGBA),
        city: GameCity
    ) {
        let pxW = c.width
        let pxH = c.height
        // Glazed tile rows following the slope profile.
        for col in 0..<pxW {
            let top = surfaceRow[col]
            let tilePhase = col % 6
            for rowOffset in [4, 5, 6, 7, 10, 11] {
                let y = top + rowOffset
                guard y < pxH else { continue }
                if rowOffset < 8 {
                    let shade: RGBA = (tilePhase == 0) ? sp.ink : (rowOffset == 4 ? sp.trim : sp.accent)
                    c.set(col, y, shade)
                } else {
                    c.set(col, y, tilePhase < 3 ? sp.trim : sp.mortar)
                }
            }
            // Curved ridge bead every 12 pixels.
            if col % 12 == 0 && top + 8 < pxH {
                c.vLine(col, top + 3, 6, sp.edgeGlow)
            }
        }
        // Timber / lacquered structural columns below the eaves.
        let pillarStep = city == .beijing ? 20 : 18
        for col in stride(from: 8, to: pxW, by: pillarStep) {
            let top = surfaceRow[col] + 12
            guard top < pxH - 2 else { continue }
            c.fillRect(col, top, 3, pxH - top, sp.trim)
            c.vLine(col, top, pxH - top, sp.ink)
            if col + 6 < pxW && top + 8 < pxH {
                // Decorative bracket beam under the eave.
                c.hLine(col - 3, top, 9, sp.accent)
                c.hLine(col - 2, top + 2, 7, sp.mortar)
            }
        }
    }

    private static func drawTerracottaStuccoFacade(
        _ c: PixelCanvas,
        surfaceRow: [Int],
        sp: (body: RGBA, bodyDark: RGBA, accent: RGBA, trim: RGBA, edgeGlow: RGBA, mortar: RGBA, ink: RGBA),
        city: GameCity
    ) {
        let pxW = c.width
        let pxH = c.height
        // Terracotta clay tile rows directly under the running lip.
        for col in 0..<pxW {
            let top = surfaceRow[col]
            for d in 4..<12 {
                let y = top + d
                guard y < pxH else { continue }
                let row = d / 3
                let stagger = (row % 2) * 2
                let isSeam = ((col + stagger) % 5 == 0) || (d % 3 == 0)
                c.set(col, y, isSeam ? sp.mortar : (d % 3 == 1 ? sp.accent : sp.trim))
            }
        }
        // Sunlit stucco archways cutting into the body.
        let archStep = 24
        let archRadius = 7
        for cx in stride(from: 14, to: pxW - 10, by: archStep) {
            let base = surfaceRow[cx] + 22
            guard base + 12 < pxH else { continue }
            let archColor = city == .barcelona ? RGBA.hex(0x4A2B24) : RGBA.hex(0x52392B)
            c.fillCircle(cx, base, archRadius, archColor)
            c.fillRect(cx - archRadius, base, archRadius * 2 + 1, min(18, pxH - base), archColor)
            c.strokeArcTop(cx: cx, cy: base, radius: archRadius + 1, color: sp.trim)
            c.strokeArcTop(cx: cx, cy: base, radius: archRadius + 2, color: sp.edgeGlow)
        }
    }

    private static func drawRivetedViaductFacade(
        _ c: PixelCanvas,
        surfaceRow: [Int],
        sp: (body: RGBA, bodyDark: RGBA, accent: RGBA, trim: RGBA, edgeGlow: RGBA, mortar: RGBA, ink: RGBA)
    ) {
        let pxW = c.width
        let pxH = c.height
        // Riveted iron girder band immediately below the running surface.
        for col in 0..<pxW {
            let top = surfaceRow[col]
            for d in 4..<10 {
                let y = top + d
                guard y < pxH else { continue }
                c.set(col, y, d == 9 ? sp.ink : sp.bodyDark)
            }
            if col % 6 == 2 && top + 6 < pxH {
                c.set(col, top + 6, sp.trim)
            }
        }
        // Masonry / brick piers with viaduct arches.
        let archStep = 28
        let archRadius = 9
        for cx in stride(from: 16, to: pxW - 12, by: archStep) {
            let top = surfaceRow[cx] + 18
            guard top + 12 < pxH else { continue }
            let cutout = sp.ink
            c.fillCircle(cx, top, archRadius, cutout)
            c.fillRect(cx - archRadius, top, archRadius * 2 + 1, pxH - top, cutout)
            c.strokeArcTop(cx: cx, cy: top, radius: archRadius + 1, color: sp.trim)
            // Pier cobblestone / brick joints beside the arch.
            let pierX = cx - archRadius - 5
            if pierX >= 0 {
                for y in stride(from: top, to: pxH - 1, by: 4) {
                    c.hLine(pierX, y, 4, sp.mortar)
                    if (y / 4) % 2 == 0 { c.set(pierX + 2, y + 2, sp.trim) }
                }
            }
        }
    }

    // MARK: - 2. Swimmable Water Node

    private static func swimPalette(for city: GameCity) -> (
        surface: RGBA, bodyTop: RGBA, bodyBottom: RGBA, caustic: RGBA, foam: RGBA, bed: RGBA, pebble: RGBA, ramp: RGBA
    ) {
        switch city {
        case .losAngeles:
            // Bright swimming pool cyan with ceramic tiles.
            return (
                surface: .hex(0x63F0FF, alpha: 215),
                bodyTop: .hex(0x22C4E8, alpha: 145),
                bodyBottom: .hex(0x0E88BA, alpha: 185),
                caustic: .hex(0xB8FBFF, alpha: 95),
                foam: .hex(0xFFFFFF, alpha: 245),
                bed: .hex(0x74D8E8),
                pebble: .hex(0xFFFFFF, alpha: 120),
                ramp: .hex(0xE8D4B0)
            )
        case .bangkok:
            // Tropical emerald lagoon.
            return (
                surface: .hex(0x52F0C8, alpha: 215),
                bodyTop: .hex(0x16B89A, alpha: 145),
                bodyBottom: .hex(0x0A7A70, alpha: 185),
                caustic: .hex(0xAEFFE8, alpha: 90),
                foam: .hex(0xFFFFFF, alpha: 245),
                bed: .hex(0xD8C48C),
                pebble: .hex(0x8E7B52),
                ramp: .hex(0xB89B62)
            )
        case .barcelona:
            // Sunlit Mediterranean azure.
            return (
                surface: .hex(0x5AE2FF, alpha: 215),
                bodyTop: .hex(0x1BA8E6, alpha: 145),
                bodyBottom: .hex(0x0F6FB8, alpha: 185),
                caustic: .hex(0xC2F4FF, alpha: 95),
                foam: .hex(0xFFFFFF, alpha: 245),
                bed: .hex(0xE8CFA0),
                pebble: .hex(0xC49F6E),
                ramp: .hex(0xD4A878)
            )
        default:
            // New York / Shanghai / London / others: crisp slate-teal rainwater/river with bright sky reflections.
            return (
                surface: .hex(0x6CE4EE, alpha: 215),
                bodyTop: .hex(0x28A6BF, alpha: 145),
                bodyBottom: .hex(0x146C8C, alpha: 185),
                caustic: .hex(0xC0F6FA, alpha: 90),
                foam: .hex(0xF5FFFF, alpha: 245),
                bed: .hex(0x7CA8B0),
                pebble: .hex(0xB4D2D8),
                ramp: .hex(0x8AA6AE)
            )
        }
    }

    /// Builds an unmistakably friendly, translucent swimmable water basin with foam crest,
    /// caustic shafts, bright pebbled/tiled seabed, exit bank ramp, and entry chevron.
    public static func makeSwimWaterNode(
        rect: CGRect,
        exitRampSpan: CGFloat,
        exitTopY: CGFloat,
        city: GameCity
    ) -> SKNode {
        let root = SKNode()
        root.name = "terrain.swimWater.\(city.rawValue)"
        guard rect.width > 1, rect.height > 1 else { return root }

        let wp = swimPalette(for: city)
        let rampSpan = max(0, min(exitRampSpan, rect.width * 0.7))

        // Semi-transparent water body texture (two stepped pixel bands for crispness, no blurry gradient).
        let pxW = max(16, min(256, Int(ceil(rect.width / 2.0))))
        let pxH = max(12, min(128, Int(ceil(rect.height / 2.0))))
        let bodyCanvas = PixelCanvas(width: pxW, height: pxH)
        let splitRow = pxH / 2
        bodyCanvas.fillRect(0, 0, pxW, splitRow, wp.bodyTop)
        bodyCanvas.fillRect(0, splitRow, pxW, pxH - splitRow, wp.bodyBottom)
        // Bright sky-reflection horizontal pixel glints near top.
        for x in stride(from: 2, to: pxW - 4, by: 14) {
            bodyCanvas.hLine(x, 2, 7, wp.surface)
            bodyCanvas.hLine(x + 4, 5, 4, wp.caustic)
        }
        // Subtle pixel caustic angled light columns.
        for startX in stride(from: 6, to: pxW, by: 18) {
            for r in 3..<(pxH - 4) {
                let cx = startX + r / 3
                if cx + 2 < pxW {
                    bodyCanvas.hLine(cx, r, r % 6 < 4 ? 3 : 2, wp.caustic)
                }
            }
        }
        let bodySprite = SKSpriteNode(texture: makePixelTexture(from: bodyCanvas), size: rect.size)
        bodySprite.anchorPoint = .zero
        bodySprite.position = rect.origin
        bodySprite.zPosition = 0
        bodySprite.name = "terrain.swimWater.body"
        root.addChild(bodySprite)

        // Visible bright tiled (LA) or pebbled seabed along rect.minY.
        let bedHeight: CGFloat = min(14, max(6, rect.height * 0.16))
        let bedPxW = max(16, min(256, Int(ceil(rect.width / 2.0))))
        let bedPxH = max(4, Int(ceil(bedHeight / 2.0)))
        let bedCanvas = PixelCanvas(width: bedPxW, height: bedPxH)
        bedCanvas.fillRect(0, 0, bedPxW, bedPxH, wp.bed)
        if city == .losAngeles {
            // Ceramic pool tiles.
            for x in stride(from: 0, to: bedPxW, by: 6) {
                bedCanvas.vLine(x, 0, bedPxH, wp.pebble)
            }
            bedCanvas.hLine(0, 0, bedPxW, RGBA.hex(0xFFFFFF, alpha: 180))
        } else {
            // Bright rounded pebbles along seabed.
            var rng = CityArtRNG(seed: UInt64(bitPattern: Int64(city.rawValue.hashValue)) ^ 0xBEEF_1234)
            for x in stride(from: 2, to: bedPxW - 2, by: 5) {
                let py = rng.int(1..<max(2, bedPxH))
                bedCanvas.fillRect(x, py, 3, 2, wp.pebble)
            }
            bedCanvas.hLine(0, 0, bedPxW, CitySetPieceArt.lighten(wp.bed, 0.25))
        }
        let bedSprite = SKSpriteNode(
            texture: makePixelTexture(from: bedCanvas),
            size: CGSize(width: rect.width, height: bedHeight)
        )
        bedSprite.anchorPoint = .zero
        bedSprite.position = CGPoint(x: rect.minX, y: rect.minY)
        bedSprite.zPosition = 1
        bedSprite.name = "terrain.swimWater.seabed"
        root.addChild(bedSprite)

        // Sloping exit bank ramp rising from (rect.maxX - exitRampSpan, rect.minY) to (rect.maxX, exitTopY).
        if rampSpan > 1 {
            let rampPath = CGMutablePath()
            let rStartX = rect.maxX - rampSpan
            let rTopY = max(rect.minY + 4, exitTopY)
            rampPath.move(to: CGPoint(x: rStartX, y: rect.minY))
            rampPath.addLine(to: CGPoint(x: rect.maxX, y: rTopY))
            rampPath.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            rampPath.closeSubpath()
            let rampNode = SKShapeNode(path: rampPath)
            rampNode.fillColor = color(wp.ramp)
            rampNode.strokeColor = color(CitySetPieceArt.lighten(wp.ramp, 0.28))
            rampNode.lineWidth = 2
            rampNode.isAntialiased = false
            rampNode.zPosition = 2
            rampNode.name = "terrain.swimWater.exitRamp"
            root.addChild(rampNode)
        }

        // Solid recessed structural foundation skirt beneath the basin so pools/canals never float in mid-air.
        let skirtHeight: CGFloat = 220
        let skirtColor = city == .losAngeles
            ? UIColor(red: 0.80, green: 0.83, blue: 0.88, alpha: 1)
            : UIColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 1)
        let skirt = SKSpriteNode(
            color: skirtColor,
            size: CGSize(width: rect.width + 20, height: skirtHeight)
        )
        skirt.anchorPoint = CGPoint(x: 0.5, y: 1)
        skirt.position = CGPoint(x: rect.midX, y: rect.minY)
        skirt.zPosition = -1
        skirt.name = "terrain.swimWater.foundation"
        root.addChild(skirt)

        // Left & right containment bank walls rising ABOVE rect.maxY so water is visibly recessed below dry land.
        let wallTopY = max(rect.maxY + 10, exitTopY)
        let wallWidth: CGFloat = 12
        let wallColor = city == .losAngeles
            ? UIColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 1)
            : color(wp.ramp)
        let copingColor = city == .losAngeles
            ? UIColor.white
            : color(CitySetPieceArt.lighten(wp.ramp, 0.30))

        let leftWall = SKSpriteNode(color: wallColor, size: CGSize(width: wallWidth, height: wallTopY - rect.minY))
        leftWall.anchorPoint = CGPoint(x: 1, y: 0)
        leftWall.position = CGPoint(x: rect.minX + 2, y: rect.minY)
        leftWall.zPosition = 2.5
        root.addChild(leftWall)

        let leftCoping = SKSpriteNode(color: copingColor, size: CGSize(width: wallWidth + 4, height: 4))
        leftCoping.anchorPoint = CGPoint(x: 1, y: 1)
        leftCoping.position = CGPoint(x: rect.minX + 4, y: wallTopY)
        leftCoping.zPosition = 3.5
        root.addChild(leftCoping)

        let rightWall = SKSpriteNode(color: wallColor, size: CGSize(width: wallWidth, height: wallTopY - rect.minY))
        rightWall.anchorPoint = CGPoint(x: 0, y: 0)
        rightWall.position = CGPoint(x: rect.maxX - 2, y: rect.minY)
        rightWall.zPosition = 2.5
        root.addChild(rightWall)

        let rightCoping = SKSpriteNode(color: copingColor, size: CGSize(width: wallWidth + 4, height: 4))
        rightCoping.anchorPoint = CGPoint(x: 0, y: 1)
        rightCoping.position = CGPoint(x: rect.maxX - 4, y: wallTopY)
        rightCoping.zPosition = 3.5
        root.addChild(rightCoping)

        // Crisp animated 2px white foam crest strip kept strictly INSIDE the basin walls (vertical bob only!).
        let crestCanvas = PixelCanvas(width: 64, height: 3)
        for x in 0..<64 {
            let wave = (x % 8 < 5)
            crestCanvas.set(x, 0, wave ? wp.foam : wp.surface)
            crestCanvas.set(x, 1, wave ? wp.foam : wp.caustic)
            if x % 8 == 2 || x % 8 == 3 {
                crestCanvas.set(x, 2, wp.foam)
            }
        }
        let crestTex = makePixelTexture(from: crestCanvas)
        let crestContainer = SKNode()
        crestContainer.name = "terrain.swimWater.foamCrest"
        crestContainer.position = CGPoint(x: rect.minX + 2, y: rect.maxY - 2)
        crestContainer.zPosition = 3

        let innerWidth = max(1, rect.width - 4)
        let tileWidth: CGFloat = 64
        let count = max(1, Int(ceil(innerWidth / tileWidth)))
        for i in 0..<count {
            let w = min(tileWidth, innerWidth - CGFloat(i) * tileWidth)
            guard w > 0.5 else { continue }
            let seg = SKSpriteNode(texture: crestTex, size: CGSize(width: w, height: 3))
            seg.anchorPoint = .zero
            seg.position = CGPoint(x: CGFloat(i) * tileWidth, y: 0)
            crestContainer.addChild(seg)
        }
        // Subtle vertical ripple only so foam never clips outside the left/right bank walls or above the dry rim.
        let shimmer = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.moveBy(x: 0, y: 0.9, duration: 0.65),
                SKAction.moveBy(x: 0, y: -0.9, duration: 0.65),
            ])
        )
        crestContainer.run(shimmer, withKey: "foamShimmer")
        root.addChild(crestContainer)

        // Entry marker: gentle downward chevron foam arrow at rect.minX + 18.
        let arrowCanvas = PixelCanvas(width: 11, height: 9)
        let arrowColor = wp.foam
        for i in 0..<4 {
            arrowCanvas.fillRect(1 + i, i, 2, 2, arrowColor)
            arrowCanvas.fillRect(8 - i, i, 2, 2, arrowColor)
            arrowCanvas.fillRect(1 + i, 4 + i, 2, 2, wp.surface)
            arrowCanvas.fillRect(8 - i, 4 + i, 2, 2, wp.surface)
        }
        // Subtle inset entry indicator just inside the left rim so plunge depth reads cleanly.
        let entryArrow = SKSpriteNode(texture: makePixelTexture(from: arrowCanvas), size: CGSize(width: 18, height: 14))
        entryArrow.position = CGPoint(x: rect.minX + 20, y: rect.maxY + 8)
        entryArrow.alpha = 0.85
        entryArrow.zPosition = 4
        entryArrow.name = "terrain.swimWater.entryChevron"
        let bob = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.moveBy(x: 0, y: -2.5, duration: 0.55),
                SKAction.moveBy(x: 0, y: 2.5, duration: 0.55),
            ])
        )
        entryArrow.run(bob, withKey: "entryBob")
        root.addChild(entryArrow)

        return root
    }

    // MARK: - 3. Subway Train Car

    private static func carPalette(for style: SubwayCarStyle) -> (
        body: RGBA, stripe: RGBA, roof: RGBA, roofHighlight: RGBA, window: RGBA, windowGlow: RGBA, ink: RGBA
    ) {
        switch style {
        case .nyGraffiti:
            return (
                body: .hex(0xA6AEB8),
                stripe: .hex(0x3D6288),
                roof: .hex(0x78808C),
                roofHighlight: .hex(0xF0F6FC),
                window: .hex(0x1E2E3E),
                windowGlow: .hex(0xFFE696),
                ink: .hex(0x141921)
            )
        case .nyExpress:
            return (
                body: .hex(0xC2C9D2),
                stripe: .hex(0xE8512E),
                roof: .hex(0x88909C),
                roofHighlight: .hex(0xFFF6D6),
                window: .hex(0x203042),
                windowGlow: .hex(0xFFE88A),
                ink: .hex(0x141820)
            )
        case .londonTube:
            return (
                body: .hex(0xDCDCE0),
                stripe: .hex(0xC82E2E),
                roof: .hex(0x6E7278),
                roofHighlight: .hex(0xF8F8FA),
                window: .hex(0x1E2838),
                windowGlow: .hex(0xFFF0B4),
                ink: .hex(0x181B24)
            )
        case .tokyoCommuter:
            return (
                body: .hex(0xCFD6DC),
                stripe: .hex(0x2EBA6E),
                roof: .hex(0x848D96),
                roofHighlight: .hex(0xF4FFF8),
                window: .hex(0x223648),
                windowGlow: .hex(0xD8FAFF),
                ink: .hex(0x16202A)
            )
        case .bangkokBTS:
            return (
                body: .hex(0xE8ECEF),
                stripe: .hex(0x1C4E9C),
                roof: .hex(0x9099A3),
                roofHighlight: .hex(0xFFFFFF),
                window: .hex(0x1A2E44),
                windowGlow: .hex(0xD2F4FF),
                ink: .hex(0x141C28)
            )
        }
    }

    /// Builds a crisp pixel-art subway train car side profile with runnable highlighted roof deck.
    public static func makeSubwayTrainCar(
        width: CGFloat,
        height: CGFloat,
        style: SubwayCarStyle,
        seed: UInt64
    ) -> SKNode {
        let root = SKNode()
        root.name = "terrain.subway.car.\(style.rawValue)"
        let safeW = max(48, width)
        let safeH = max(24, height)

        let pxW = max(24, min(256, Int(round(safeW / 2.0))))
        let pxH = max(16, min(96, Int(round(safeH / 2.0))))
        let c = PixelCanvas(width: pxW, height: pxH)
        let cp = carPalette(for: style)
        var rng = CityArtRNG(seed: seed ^ 0x50B8_A400)

        let wheelRadius = max(2, min(4, pxH / 8))
        let chassisBottom = pxH - wheelRadius - 1
        let roofHeight = max(3, pxH / 7)

        // Bogie wheels & underbody undercarriage.
        let bogieH = max(3, wheelRadius + 1)
        c.fillRect(3, chassisBottom - 1, pxW - 6, bogieH, cp.ink)
        let wheelPositions = [pxW / 6, pxW / 6 + wheelRadius * 3, pxW - pxW / 6 - wheelRadius * 3, pxW - pxW / 6]
        for wx in wheelPositions {
            let cx = max(wheelRadius + 1, min(pxW - wheelRadius - 2, wx))
            c.fillCircle(cx, pxH - wheelRadius - 1, wheelRadius, .hex(0x282C34))
            c.fillCircle(cx, pxH - wheelRadius - 1, max(1, wheelRadius - 2), .hex(0x6E7682))
        }

        // Main brushed stainless / painted body.
        c.fillRect(1, roofHeight, pxW - 2, max(1, chassisBottom - roofHeight), cp.body)
        // Lower shaded skirt panel.
        let skirtY = max(roofHeight + 2, chassisBottom - 4)
        c.fillRect(1, skirtY, pxW - 2, max(1, chassisBottom - skirtY), CitySetPieceArt.darken(cp.body, 0.2))
        // Accent livery stripe.
        let stripeY = max(roofHeight + 1, roofHeight + (chassisBottom - roofHeight) * 55 / 100)
        c.fillRect(1, stripeY, pxW - 2, max(2, pxH / 12), cp.stripe)
        if style == .londonTube {
            c.fillRect(1, max(roofHeight + 1, chassisBottom - 6), pxW - 2, 2, .hex(0x1E3A8A))
        }

        // Outer crisp ink frame.
        c.strokeRect(0, roofHeight, pxW, max(1, chassisBottom - roofHeight), cp.ink)

        // Ribbed roof deck with bright readable top highlight edge so players read it as runnable.
        c.fillRect(1, 0, pxW - 2, roofHeight, cp.roof)
        c.hLine(0, 0, pxW, cp.roofHighlight)
        c.hLine(1, 1, pxW - 2, CitySetPieceArt.lighten(cp.roof, 0.22))
        for rx in stride(from: 4, to: pxW - 4, by: 6) {
            c.vLine(rx, 2, max(1, roofHeight - 2), CitySetPieceArt.darken(cp.roof, 0.28))
        }
        c.hLine(0, roofHeight - 1, pxW, cp.ink)

        // Lit rectangular passenger windows + doors.
        let winTop = roofHeight + 3
        let winH = max(4, (stripeY - winTop) - 2)
        let winW = max(5, min(10, pxW / 12))
        let winStep = winW + 4
        var wx = 5
        while wx + winW < pxW - 7 {
            let lit = rng.chance(0.82)
            c.fillRect(wx, winTop, winW, winH, lit ? cp.windowGlow : cp.window)
            c.strokeRect(wx, winTop, winW, winH, cp.ink)
            if lit && winW >= 5 {
                c.hLine(wx + 1, winTop + 1, winW - 2, RGBA.hex(0xFFFFFF, alpha: 180))
            }
            wx += winStep
        }

        // Style-specific hero details.
        switch style {
        case .nyGraffiti:
            // Bold spray-paint graffiti color blocks across the lower body.
            let tags: [RGBA] = [.hex(0xFF4F81), .hex(0x36E0FF), .hex(0xFFE042), .hex(0xA855F7), .hex(0x4ADE80)]
            let bandY = max(winTop + winH, stripeY - 1)
            let bandH = max(3, chassisBottom - bandY - 2)
            var gx = 4
            while gx < pxW - 10 {
                let gw = 6 + rng.int(0..<8)
                let col = tags[rng.int(0..<tags.count)]
                c.fillRect(gx, bandY, min(gw, pxW - gx - 2), max(2, bandH - rng.int(0..<2)), col)
                c.hLine(gx, bandY, min(gw, pxW - gx - 2), CitySetPieceArt.lighten(col, 0.3))
                gx += gw + 1 + rng.int(0..<3)
            }
        case .nyExpress:
            // Hazard stripes along lower front bumper + glowing warm yellow headlight.
            let hazardY = max(roofHeight + 2, chassisBottom - 5)
            for hx in stride(from: 2, to: min(16, pxW - 4), by: 4) {
                c.fillRect(hx, hazardY, 2, 4, .hex(0xFFD633))
                c.fillRect(hx + 2, hazardY, 2, 4, .hex(0x141414))
            }
            let hlY = max(roofHeight + 2, chassisBottom - 9)
            c.fillRect(pxW - 4, hlY, 3, 4, .hex(0xFFF4B0))
            c.fillRect(pxW - 2, hlY + 1, 2, 2, .hex(0xFFFFFF))
        default:
            // Simple headlight lamp at front end.
            let hlY = max(roofHeight + 2, chassisBottom - 7)
            c.fillRect(pxW - 3, hlY, 2, 3, .hex(0xFFF2A6))
        }

        let sprite = SKSpriteNode(texture: makePixelTexture(from: c), size: CGSize(width: safeW, height: safeH))
        sprite.anchorPoint = .zero
        sprite.position = .zero
        sprite.name = "terrain.subway.car.sprite"
        root.addChild(sprite)

        // Subtle warm headlight beam for express train.
        if style == .nyExpress {
            let beam = SKShapeNode(rectOf: CGSize(width: 26, height: 10))
            beam.fillColor = UIColor(red: 1.0, green: 0.92, blue: 0.45, alpha: 0.32)
            beam.strokeColor = .clear
            beam.position = CGPoint(x: safeW + 12, y: safeH * 0.34)
            beam.zPosition = 2
            beam.name = "terrain.subway.car.headlight"
            root.addChild(beam)
        }

        return root
    }

    // MARK: - 4. Subway Station Sign

    /// Builds a retro pixel station sign (NYC black/white bar, or Tube roundel for `.londonTube`).
    public static func makeSubwayStationSign(text: String, style: SubwayCarStyle) -> SKNode {
        let root = SKNode()
        root.name = "terrain.subway.sign.\(style.rawValue)"

        if style == .londonTube {
            let px = 44
            let c = PixelCanvas(width: px, height: 28)
            c.fillCircle(px / 2, 14, 12, .hex(0xD92B2B))
            c.fillCircle(px / 2, 14, 8, .hex(0xF5F5F5))
            c.fillRect(2, 10, px - 4, 8, .hex(0x1E3A8A))
            c.hLine(2, 10, px - 4, .hex(0xFFFFFF))
            c.hLine(2, 17, px - 4, .hex(0xFFFFFF))
            let roundel = SKSpriteNode(texture: makePixelTexture(from: c), size: CGSize(width: 88, height: 56))
            roundel.name = "terrain.subway.sign.roundel"
            root.addChild(roundel)

            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.text = text.uppercased()
            label.fontSize = 9
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.zPosition = 2
            root.addChild(label)
            return root
        }

        let display = text.isEmpty ? "CANAL ST" : text.uppercased()
        let signW: CGFloat = max(84, CGFloat(display.count) * 9.5 + 24)
        let signH: CGFloat = 28

        let pxW = max(32, Int(round(signW / 2.0)))
        let pxH = 14
        let c = PixelCanvas(width: pxW, height: pxH)
        let bg: RGBA
        let stripe: RGBA
        let border: RGBA
        switch style {
        case .nyGraffiti, .nyExpress:
            bg = .hex(0x14161A)
            stripe = .hex(0xFFFFFF)
            border = .hex(0x3E4652)
        case .tokyoCommuter:
            bg = .hex(0xF2F6F8)
            stripe = .hex(0x2EBA6E)
            border = .hex(0x2A3844)
        case .bangkokBTS:
            bg = .hex(0x183A7A)
            stripe = .hex(0xF4C430)
            border = .hex(0x0E224A)
        case .londonTube:
            bg = .hex(0x1E3A8A)
            stripe = .hex(0xD92B2B)
            border = .hex(0xFFFFFF)
        }
        c.fillRect(0, 0, pxW, pxH, bg)
        c.hLine(1, 2, pxW - 2, stripe)
        c.strokeRect(0, 0, pxW, pxH, border)
        // Corner mounting rivets.
        c.set(2, 2, border)
        c.set(pxW - 3, 2, border)
        c.set(2, pxH - 3, border)
        c.set(pxW - 3, pxH - 3, border)

        let plate = SKSpriteNode(texture: makePixelTexture(from: c), size: CGSize(width: signW, height: signH))
        plate.name = "terrain.subway.sign.plate"
        root.addChild(plate)

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = display
        label.fontSize = 11
        label.fontColor = (style == .tokyoCommuter) ? UIColor(red: 0.1, green: 0.16, blue: 0.22, alpha: 1) : .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -1)
        label.zPosition = 2
        root.addChild(label)

        return root
    }

    // MARK: - 5. Trackside Signal Light

    /// Trackside signal pole with red/yellow/green pixel lamps.
    /// Yellow lamp is named `"subway.signal.yellow"` so callers can flash it during telegraph.
    public static func makeSignalLightNode(name: String = "subway.signal") -> SKNode {
        let root = SKNode()
        root.name = name

        // Iron pole base anchored at y = 0.
        let pole = pixelRect(
            CGSize(width: 6, height: 56),
            color: color(.hex(0x3B424D)),
            anchor: CGPoint(x: 0.5, y: 0),
            position: .zero,
            zPosition: 0,
            name: "subway.signal.pole"
        )
        root.addChild(pole)

        // Signal housing box near top of pole.
        let housing = pixelRect(
            CGSize(width: 14, height: 34),
            color: color(.hex(0x16191F)),
            anchor: CGPoint(x: 0.5, y: 0),
            position: CGPoint(x: 0, y: 40),
            zPosition: 1,
            name: "subway.signal.housing"
        )
        root.addChild(housing)

        let redLamp = pixelRect(
            CGSize(width: 8, height: 8),
            color: color(.hex(0xE03A3A)),
            anchor: CGPoint(x: 0.5, y: 0.5),
            position: CGPoint(x: 0, y: 67),
            zPosition: 2,
            name: "subway.signal.red"
        )
        let yellowLamp = pixelRect(
            CGSize(width: 8, height: 8),
            color: color(.hex(0xFFD93B)),
            anchor: CGPoint(x: 0.5, y: 0.5),
            position: CGPoint(x: 0, y: 57),
            zPosition: 2,
            name: "subway.signal.yellow"
        )
        let greenLamp = pixelRect(
            CGSize(width: 8, height: 8),
            color: color(.hex(0x2EE070)),
            anchor: CGPoint(x: 0.5, y: 0.5),
            position: CGPoint(x: 0, y: 47),
            zPosition: 2,
            name: "subway.signal.green"
        )
        root.addChild(redLamp)
        root.addChild(yellowLamp)
        root.addChild(greenLamp)

        return root
    }

    // MARK: - 6. Steam Grate Node

    /// Street/platform iron vent grate with rising pixel steam puff `SKAction`.
    public static func makeSteamGrateNode(width: CGFloat) -> SKNode {
        let root = SKNode()
        root.name = "terrain.steamGrate"
        let safeW = max(24, width)
        let grateH: CGFloat = 10

        let pxW = max(12, min(128, Int(round(safeW / 2.0))))
        let c = PixelCanvas(width: pxW, height: 5)
        c.fillRect(0, 0, pxW, 5, .hex(0x262B33))
        c.hLine(0, 0, pxW, .hex(0x707885))
        c.hLine(0, 4, pxW, .hex(0x12151A))
        for x in stride(from: 2, to: pxW - 2, by: 4) {
            c.fillRect(x, 1, 2, 3, .hex(0x0D0F12))
        }

        let grate = SKSpriteNode(texture: makePixelTexture(from: c), size: CGSize(width: safeW, height: grateH))
        grate.anchorPoint = CGPoint(x: 0.5, y: 0)
        grate.position = .zero
        grate.zPosition = 0
        grate.name = "terrain.steamGrate.iron"
        root.addChild(grate)

        // Rising pixel steam puffs.
        let puffCanvas = PixelCanvas(width: 6, height: 6)
        puffCanvas.fillRect(1, 1, 4, 4, .hex(0xE8F2F6, alpha: 190))
        puffCanvas.fillRect(2, 0, 2, 6, .hex(0xFFFFFF, alpha: 150))
        let puffTex = makePixelTexture(from: puffCanvas)

        let puffCount = max(3, min(6, Int(safeW / 22)))
        for i in 0..<puffCount {
            let frac = CGFloat(i + 1) / CGFloat(puffCount + 1)
            let startX = (frac - 0.5) * safeW * 0.78
            let puff = SKSpriteNode(texture: puffTex, size: CGSize(width: 12, height: 12))
            puff.position = CGPoint(x: startX, y: grateH + 2)
            puff.alpha = 0
            puff.zPosition = 1
            puff.name = "terrain.steamGrate.puff"
            root.addChild(puff)

            let delay = TimeInterval(i) * 0.28
            let rise = SKAction.group([
                SKAction.moveBy(x: CGFloat((i % 2 == 0) ? 8 : -6), y: 42, duration: 1.35),
                SKAction.scale(to: 1.8, duration: 1.35),
                SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.65, duration: 0.25),
                    SKAction.fadeOut(withDuration: 1.1),
                ]),
            ])
            let reset = SKAction.run {
                puff.position = CGPoint(x: startX, y: grateH + 2)
                puff.setScale(1.0)
                puff.alpha = 0
            }
            let loop = SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.repeatForever(SKAction.sequence([rise, reset])),
            ])
            puff.run(loop, withKey: "steamRise")
        }

        return root
    }
}
