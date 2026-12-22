import CoreGraphics
import Foundation
import UIKit

// MARK: - Set pieces

/// The common set pieces each city's run is dressed with. Names follow the design list;
/// a piece can appear in several cities, and each city draws it differently.
public enum CitySetPiece: String, CaseIterable, Sendable {
    case wideRoofs
    case shortRoofs
    case lowRoofs
    case carRoofs
    case upperViaduct
    case upperLevel
    case twoLevel
    case brokenBridge
    case billboard
    case downhill
    case stairs
    case corridor
    case interior
    case collapse
    /// Shanghai: a boat on the river.
    case boat
    /// Barcelona: a pontoon on the harbour.
    case pontoon
    /// Bangkok: a boat on the canal.
    case canalBoat
}

/// Which set pieces each city dresses. Pure data so generation and tests can agree on it.
public enum CitySetPieceCatalog {
    public static func pieces(for city: GameCity) -> [CitySetPiece] {
        switch city {
        case .newYork: return [.wideRoofs, .upperViaduct, .brokenBridge, .billboard]
        case .losAngeles: return [.carRoofs, .wideRoofs, .brokenBridge, .shortRoofs]
        case .sanFrancisco: return [.downhill, .stairs, .shortRoofs, .brokenBridge]
        case .tokyo: return [.corridor, .shortRoofs, .upperLevel, .interior]
        case .london: return [.corridor, .collapse, .wideRoofs, .interior]
        case .barcelona: return [.shortRoofs, .pontoon, .stairs, .brokenBridge]
        case .beijing: return [.lowRoofs, .carRoofs, .shortRoofs, .corridor]
        case .shanghai: return [.boat, .corridor, .wideRoofs, .twoLevel]
        case .bangkok: return [.canalBoat, .carRoofs, .corridor, .brokenBridge]
        }
    }

    /// True when the piece's surface is open water. Water is a fail surface: missing it
    /// ends the run, so its art must never read as somewhere safe to land.
    public static func isWater(_ piece: CitySetPiece) -> Bool {
        switch piece {
        case .boat, .pontoon, .canalBoat: return true
        default: return false
        }
    }

    /// The three set pieces drawn first because they change how the runner moves.
    public static let priority: [(city: GameCity, piece: CitySetPiece)] = [
        (.sanFrancisco, .downhill),
        (.shanghai, .boat),
        (.tokyo, .corridor),
    ]
}

// MARK: - Generator

/// Deterministic pixel dressing for city set pieces, drawn at runtime.
///
/// Nothing here is wired into the level yet. A later change asks for an image with
/// `image(city:piece:seed:)` (the run seed, or a per-chunk seed) and places the sprite
/// behind the runner. Every image is scale 1, Y-down UIKit pixels, nearest-neighbour.
///
/// Layout contract for placement:
/// - Roof pieces (`wideRoofs`, `shortRoofs`, `lowRoofs`, `carRoofs`, `brokenBridge`,
///   `billboard`, `stairs`): the walkable surface is the top row, `y == 0`.
/// - Water pieces (`boat`, `pontoon`, `canalBoat`): the deck surface is `deckRow`;
///   everything from `waterlineRow` down is fail water.
/// - `downhill`: the surface falls from the top-left to the bottom-right.
/// - `corridor`, `interior`: enclosed spaces; the floor is the bottom rows.
/// - `upperViaduct`, `upperLevel`, `twoLevel`: an upper deck above a lower street.
/// - `collapse`: a roof breaking downward, drawn mid-fall.
public enum CitySetPieceArt {
    public static let roofCanvas = CGSize(width: 160, height: 64)
    public static let waterCanvas = CGSize(width: 160, height: 80)
    public static let downhillCanvas = CGSize(width: 160, height: 96)
    public static let enclosedCanvas = CGSize(width: 192, height: 72)
    public static let levelCanvas = CGSize(width: 160, height: 88)
    public static let collapseCanvas = CGSize(width: 128, height: 80)

    /// Deck row (Y-down) of the water pieces. Matches the top of the boat or pontoon.
    public static let deckRow = 40
    /// First row of fail water on the water pieces.
    public static let waterlineRow = 50

    public static func canvas(for piece: CitySetPiece) -> CGSize {
        switch piece {
        case .boat, .pontoon, .canalBoat: return waterCanvas
        case .downhill: return downhillCanvas
        case .corridor, .interior: return enclosedCanvas
        case .upperViaduct, .upperLevel, .twoLevel: return levelCanvas
        case .collapse: return collapseCanvas
        default: return roofCanvas
        }
    }

    /// Dressing for `piece` in `city`. Same inputs always produce the same pixels.
    public static func image(city: GameCity, piece: CitySetPiece, seed: UInt64) -> UIImage {
        let size = canvas(for: piece)
        let canvas = PixelCanvas(width: Int(size.width), height: Int(size.height))
        var rng = CityArtRNG(seed: seed ^ salt(city: city, piece: piece))
        let palette = CityArtPalette.palette(for: city)
        draw(piece, city: city, palette: palette, canvas: canvas, rng: &rng)
        // The canvas is always valid; fall back to an empty image only if CoreGraphics refuses it.
        return canvas.image() ?? UIImage()
    }

    /// Number of pixels with any opacity. Zero means the drawing failed.
    public static func opaquePixelCount(_ image: UIImage) -> Int {
        CityArtPixels.opaqueCount(image)
    }

    private static func salt(city: GameCity, piece: CitySetPiece) -> UInt64 {
        let c = UInt64(GameCity.allCases.firstIndex(of: city) ?? 0) &+ 1
        let p = UInt64(CitySetPiece.allCases.firstIndex(of: piece) ?? 0) &+ 1
        return c &* 0x9E37_79B9_7F4A_7C15 &+ p &* 0xBF58_476D_1CE4_E5B9
    }

    // MARK: Dispatch

    private static func draw(_ piece: CitySetPiece, city: GameCity, palette p: CityArtPalette, canvas c: PixelCanvas, rng: inout CityArtRNG) {
        switch piece {
        case .wideRoofs: drawWideRoofs(city: city, p: p, c: c, rng: &rng)
        case .shortRoofs: drawShortRoofs(city: city, p: p, c: c, rng: &rng)
        case .lowRoofs: drawLowRoofs(p: p, c: c, rng: &rng)
        case .carRoofs: drawCarRoofs(city: city, p: p, c: c, rng: &rng)
        case .upperViaduct: drawUpperViaduct(p: p, c: c, rng: &rng)
        case .upperLevel: drawUpperLevel(p: p, c: c, rng: &rng)
        case .twoLevel: drawTwoLevel(p: p, c: c, rng: &rng)
        case .brokenBridge: drawBrokenBridge(city: city, p: p, c: c, rng: &rng)
        case .billboard: drawBillboard(p: p, c: c, rng: &rng)
        case .downhill: drawDownhill(p: p, c: c, rng: &rng)
        case .stairs: drawStairs(city: city, p: p, c: c, rng: &rng)
        case .corridor: drawCorridor(city: city, p: p, c: c, rng: &rng)
        case .interior: drawInterior(city: city, p: p, c: c, rng: &rng)
        case .collapse: drawCollapse(p: p, c: c, rng: &rng)
        case .boat: drawWaterPiece(kind: .ferry, city: city, p: p, c: c, rng: &rng)
        case .pontoon: drawWaterPiece(kind: .pontoon, city: city, p: p, c: c, rng: &rng)
        case .canalBoat: drawWaterPiece(kind: .canalBoat, city: city, p: p, c: c, rng: &rng)
        }
    }

    // MARK: Shared roof body

    /// Solid building mass under a walkable lip. The lip is bright so the surface reads at speed.
    private static func roofBody(_ c: PixelCanvas, p: CityArtPalette, top: Int = 0, facade: RGBA? = nil) {
        c.fillRect(0, top, c.width, c.height - top, facade ?? p.wall)
        c.hLine(0, top, c.width, p.light)
        c.hLine(0, top + 1, c.width, p.trim)
        c.hLine(0, c.height - 1, c.width, p.ink)
    }

    /// Window grid with a seeded scatter of lit panes.
    private static func windowGrid(_ c: PixelCanvas, p: CityArtPalette, x0: Int, x1: Int, y0: Int, stepX: Int, stepY: Int, rng: inout CityArtRNG) {
        var y = y0
        while y + 5 < c.height - 2 {
            var x = x0
            while x + 4 < x1 {
                let lit = rng.chance(0.45)
                c.fillRect(x, y, 4, 5, lit ? p.light : p.dark)
                if lit { c.set(x + 1, y + 1, p.glow) }
                x += stepX
            }
            y += stepY
        }
    }

    // MARK: Wide roofs

    private static func drawWideRoofs(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        roofBody(c, p: p)
        windowGrid(c, p: p, x0: 8, x1: c.width - 8, y0: 12, stepX: 12, stepY: 14, rng: &rng)
        switch city {
        case .newYork:
            // Water tower on stilts and a brick parapet: the classic wide Manhattan roof.
            let tx = 18 + rng.int(0..<12)
            drawWaterTower(c, x: tx, p: p)
            for x in stride(from: 0, to: c.width, by: 10) { c.fillRect(x, 2, 6, 3, p.trim) }
        case .losAngeles:
            // Flat stucco deck with a low parapet and rooftop palms in planters.
            c.fillRect(0, 2, c.width, 4, p.trim)
            for x in stride(from: 20, to: c.width, by: 56) { drawPalmTop(c, x: x + rng.int(-4..<5), baseY: 2, p: p) }
        case .london:
            // Chimney pots in rows along a slate roof.
            for x in stride(from: 12, to: c.width - 8, by: 36) {
                let cx = x + rng.int(-3..<4)
                c.fillRect(cx, 0, 14, 2, p.dark)
                for i in 0..<3 { c.fillRect(cx + 1 + i * 4, -6, 3, 6, p.trim) }
            }
        case .shanghai:
            // Bund cornice: balustrade posts and a stone rail.
            c.hLine(0, 3, c.width, p.trim)
            for x in stride(from: 3, to: c.width, by: 8) { c.vLine(x, 2, 5, p.trim) }
        default:
            c.hLine(0, 3, c.width, p.trim)
        }
        // Seeded roof clutter that never covers the lip.
        for _ in 0..<3 {
            let x = rng.int(60..<c.width - 20)
            c.fillRect(x, 4, 10, 6, p.dark)
            c.hLine(x, 4, 10, p.trim)
        }
    }

    private static func drawWaterTower(_ c: PixelCanvas, x: Int, p: CityArtPalette) {
        // The tank hangs just under the lip so it stays on canvas, reading as a tower at the roof edge.
        c.fillRect(x, 4, 18, 16, p.dark)
        for y in stride(from: 7, to: 19, by: 3) { c.hLine(x, y, 18, p.trim) }
        c.fillRect(x + 5, 2, 8, 3, p.trim)
        c.vLine(x + 2, 20, 6, p.ink)
        c.vLine(x + 15, 20, 6, p.ink)
    }

    private static func drawPalmTop(_ c: PixelCanvas, x: Int, baseY: Int, p: CityArtPalette) {
        c.vLine(x, baseY + 2, 6, p.trim)
        for dx in [-8, -4, 4, 8] {
            c.line(x, baseY + 2, x + dx, baseY + 2 + abs(dx) / 2 + 2, p.accent)
        }
        c.line(x, baseY + 2, x, baseY + 8, p.accent)
    }

    // MARK: Short roofs

    private static func drawShortRoofs(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Narrow buildings with visible gaps: the silhouette itself says "short roof, jump soon".
        c.fillRect(0, 0, c.width, c.height, RGBA.rgb(0, 0, 0, 0))
        var x = 0
        var index = 0
        while x < c.width {
            let w = 30 + rng.int(0..<10)
            let gap = 8 + rng.int(0..<4)
            let top = rng.int(0..<6)
            let right = min(c.width, x + w)
            c.fillRect(x, top, right - x, c.height - top, p.wall)
            c.hLine(x, top, right - x, p.light)
            c.hLine(x, top + 1, right - x, p.trim)
            c.vLine(right - 1, top, c.height - top, p.ink)
            switch city {
            case .sanFrancisco:
                // Painted-lady gable and bay window.
                c.fillTriangleUp(x: x + 2, y: top, width: right - x - 4, height: 8, color: p.accent)
                c.fillRect(x + 6, top + 16, right - x - 12, 14, p.dark)
                c.strokeRect(x + 6, top + 16, right - x - 12, 14, p.trim)
                c.vLine(x + (right - x) / 2, top + 16, 14, p.trim)
            case .losAngeles:
                // Stucco bungalow with a shallow tile roof band.
                c.fillRect(x, top + 2, right - x, 4, p.accent)
                c.fillRect(x + 5, top + 14, 10, 10, p.dark)
                c.fillRect(x + (right - x) - 14, top + 14, 9, 10, p.dark)
            case .tokyo:
                // Tight machiya front: dark timber slats and a short noren band.
                for sx in stride(from: x + 3, to: right - 3, by: 4) { c.vLine(sx, top + 10, c.height - top - 12, p.dark) }
                c.fillRect(x + 4, top + 4, right - x - 8, 5, p.accent)
            case .barcelona:
                // Terracotta tile band and a wrought-iron balcony.
                for sx in stride(from: x + 1, to: right - 2, by: 3) { c.set(sx, top + 3, p.accent) }
                c.hLine(x + 4, top + 26, right - x - 8, p.ink)
                for sx in stride(from: x + 5, to: right - 5, by: 3) { c.vLine(sx, top + 18, 8, p.ink) }
                c.fillRect(x + 6, top + 12, right - x - 12, 6, p.dark)
            case .beijing:
                // Grey-tile eave with upturned corners over a hutong wall.
                c.hLine(x, top + 4, right - x, p.dark)
                c.set(x, top + 3, p.dark)
                c.set(right - 1, top + 3, p.dark)
                c.fillRect(x + 8, top + 14, right - x - 16, 12, p.dark)
                c.strokeRect(x + 8, top + 14, right - x - 16, 12, p.trim)
            default:
                c.fillRect(x + 6, top + 12, right - x - 12, 10, p.dark)
            }
            x = right + gap
            index += 1
        }
    }

    // MARK: Low roofs (Beijing)

    private static func drawLowRoofs(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Hutong: long low grey walls, one continuous eave line, small doorways.
        c.fillRect(0, 0, c.width, c.height, p.wallDark)
        c.fillRect(0, 6, c.width, c.height - 6, p.wall)
        // Grey tile courses.
        for y in stride(from: 0, to: 6, by: 2) {
            for x in stride(from: (y / 2) % 2 * 3, to: c.width, by: 6) { c.hLine(x, y, 4, p.trim) }
        }
        c.hLine(0, 6, c.width, p.ink)
        c.hLine(0, 7, c.width, p.light)
        var x = 6
        while x < c.width - 20 {
            let doorW = 12 + rng.int(0..<4)
            // Red gate with stone drum blocks.
            c.fillRect(x, 22, doorW, c.height - 22, p.accent)
            c.strokeRect(x, 22, doorW, c.height - 22, p.ink)
            c.fillRect(x - 2, c.height - 6, 3, 6, p.trim)
            c.fillRect(x + doorW - 1, c.height - 6, 3, 6, p.trim)
            if rng.chance(0.5) {
                c.fillRect(x + doorW + 5, 16, 10, 10, p.dark)
                c.strokeRect(x + doorW + 5, 16, 10, 10, p.trim)
            }
            x += doorW + 22 + rng.int(0..<8)
        }
        c.hLine(0, c.height - 1, c.width, p.ink)
    }

    // MARK: Car roofs

    private static func drawCarRoofs(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A jam seen from the side: cars nose to tail on asphalt. Every cabin roof sits on the
        // same row so the run surface reads as one line, with glass, sills and wheels below it.
        c.fillRect(0, 0, c.width, c.height, p.dark)
        // Road: asphalt with a kerb, lane dashes and a gutter shadow.
        c.fillRect(0, 48, c.width, c.height - 48, p.wallDark)
        c.hLine(0, 48, c.width, p.trim)
        c.hLine(0, 49, c.width, p.ink)
        for x in stride(from: 4, to: c.width, by: 16) { c.hLine(x, 58, 8, p.trim) }
        for y in stride(from: 52, to: c.height, by: 3) {
            for x in stride(from: (y / 3) % 2 * 2, to: c.width, by: 5) { c.set(x, y, p.dark) }
        }
        let paints: [RGBA] = [p.accent, p.wall, RGBA.hex(0xD8D4CC), RGBA.hex(0x2E3440), RGBA.hex(0xC8A030)]
        var x = 0
        var index = 0
        while x < c.width {
            let w: Int
            let body: RGBA
            let tuk: Bool
            switch city {
            case .losAngeles:
                w = 46
                body = paints[rng.int(0..<paints.count)]
                tuk = false
            case .beijing:
                // Taxi: one livery with a bright roof sign.
                w = 42
                body = p.accent
                tuk = false
            default:
                // Bangkok: tuk-tuk with a canopy, alternating with sedans.
                tuk = index % 2 == 0
                w = tuk ? 32 : 42
                body = tuk ? p.accent : paints[rng.int(1..<paints.count)]
            }
            let right = min(c.width, x + w)
            let width = right - x
            guard width > 20 else { break }
            drawCarSide(c, x: x, width: width, body: body, tuk: tuk, taxi: city == .beijing, p: p)
            x = right + 1
            index += 1
        }
    }

    /// One car in side view. The roof panel is rows 0-4 across the whole width, so neighbouring
    /// roofs join into a single running line; the cabin glass sits directly under it.
    private static func drawCarSide(_ c: PixelCanvas, x: Int, width w: Int, body: RGBA, tuk: Bool, taxi: Bool, p: CityArtPalette) {
        let lit = lighten(body, 0.32)
        let shade = darken(body, 0.32)
        let deep = darken(body, 0.55)
        let glass = RGBA.hex(0x6E8EA6), glassLit = RGBA.hex(0xB4D2E4), glassDark = RGBA.hex(0x3E5A70)
        // Ground shadow.
        c.hLine(x + 2, 50, w - 4, RGBA.rgb(0, 0, 0, 110))
        // Roof panel: the landing surface.
        c.fillRect(x, 0, w, 5, body)
        c.hLine(x, 0, w, lit)
        c.hLine(x, 4, w, shade)
        c.vLine(x, 0, 5, p.ink)
        c.vLine(x + w - 1, 0, 5, p.ink)
        if tuk {
            // Tuk-tuk: open cabin with a canvas hood on posts, bench seat, one front wheel.
            c.fillRect(x + 1, 5, w - 2, 12, p.dark)
            c.fillRect(x + 2, 5, 2, 12, shade)
            c.fillRect(x + w - 4, 5, 2, 12, shade)
            c.fillRect(x + 6, 12, w - 12, 4, RGBA.hex(0x3A2A22))
            c.fillRect(x + 1, 17, w - 2, 14, body)
            c.hLine(x + 1, 17, w - 2, lit)
            c.fillRect(x + 1, 31, w - 2, 4, shade)
            for cx in [x + 8, x + w - 9] { drawWheel(c, cx: cx, cy: 43, p: p) }
            c.fillRect(x + w - 3, 20, 2, 3, RGBA.hex(0xF4E8B0))
        } else {
            // Sedan: glass band with A, B and C pillars, doors, sill, arches.
            c.fillRect(x + 1, 5, w - 2, 11, glass)
            c.hLine(x + 1, 5, w - 2, glassLit)
            c.hLine(x + 1, 15, w - 2, glassDark)
            c.fillRect(x + 1, 5, 4, 11, body)
            c.fillRect(x + w - 5, 5, 4, 11, body)
            c.fillRect(x + w / 2 - 1, 5, 3, 11, shade)
            // Reflection streak in the glass.
            c.line(x + 8, 14, x + 13, 6, glassLit)
            c.fillRect(x + 1, 16, w - 2, 14, body)
            c.hLine(x + 1, 16, w - 2, lit)
            c.vLine(x + w / 2, 17, 12, shade)
            c.fillRect(x + w / 2 - 7, 19, 4, 1, deep)
            c.fillRect(x + w / 2 + 4, 19, 4, 1, deep)
            c.fillRect(x + 1, 30, w - 2, 5, shade)
            c.hLine(x + 1, 30, w - 2, deep)
            // Arches cut into the sill.
            for cx in [x + 10, x + w - 11] {
                c.fillRect(cx - 6, 33, 13, 3, p.dark)
                drawWheel(c, cx: cx, cy: 43, p: p)
            }
            // Lamps and bumpers.
            c.fillRect(x + 1, 19, 3, 4, RGBA.hex(0xF4E8B0))
            c.fillRect(x + w - 4, 19, 3, 4, RGBA.hex(0xC8302A))
            c.fillRect(x, 26, 2, 4, deep)
            c.fillRect(x + w - 2, 26, 2, 4, deep)
            if taxi {
                c.fillRect(x + w / 2 - 6, 0, 12, 3, p.glow)
                c.hLine(x + w / 2 - 6, 0, 12, p.light)
            }
        }
        // Outline the body sides.
        c.vLine(x, 5, 30, p.ink)
        c.vLine(x + w - 1, 5, 30, p.ink)
    }

    private static func drawWheel(_ c: PixelCanvas, cx: Int, cy: Int, p: CityArtPalette) {
        c.fillCircle(cx, cy, 6, p.ink)
        c.fillCircle(cx, cy, 3, RGBA.hex(0x9AA0A8))
        c.set(cx, cy, RGBA.hex(0x4A4E56))
        c.set(cx - 1, cy - 1, RGBA.hex(0xD0D4DA))
    }

    static func lighten(_ color: RGBA, _ t: Double) -> RGBA {
        func ch(_ v: UInt8) -> Int { Int(Double(v) + (255 - Double(v)) * t) }
        return RGBA.rgb(ch(color.r), ch(color.g), ch(color.b), Int(color.a))
    }

    static func darken(_ color: RGBA, _ t: Double) -> RGBA {
        func ch(_ v: UInt8) -> Int { Int(Double(v) * (1 - t)) }
        return RGBA.rgb(ch(color.r), ch(color.g), ch(color.b), Int(color.a))
    }

    // MARK: Upper viaduct (New York)

    private static func drawUpperViaduct(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Elevated rail: riveted steel deck on top, street and shopfronts below.
        c.fillRect(0, 0, c.width, 12, p.wallDark)
        c.hLine(0, 0, c.width, p.light)
        c.hLine(0, 1, c.width, p.trim)
        // Cross-braced girders under the deck.
        for x in stride(from: 0, to: c.width, by: 16) {
            c.line(x, 3, x + 16, 10, p.trim)
            c.line(x + 16, 3, x, 10, p.trim)
            c.set(x + 2, 6, p.light)
        }
        c.hLine(0, 11, c.width, p.ink)
        // Columns.
        for x in stride(from: 18, to: c.width, by: 48) {
            c.fillRect(x, 12, 8, c.height - 12, p.wallDark)
            c.vLine(x + 1, 12, c.height - 12, p.trim)
            for y in stride(from: 18, to: c.height - 6, by: 10) { c.hLine(x, y, 8, p.trim) }
        }
        // Street level.
        c.fillRect(0, 60, c.width, c.height - 60, p.wall)
        c.hLine(0, 60, c.width, p.trim)
        for x in stride(from: 4, to: c.width, by: 22) {
            c.fillRect(x, 66, 14, 12, rng.chance(0.5) ? p.light : p.dark)
        }
        // A train on the deck, drawn as a bright band so the upper route is obvious.
        let trainX = rng.int(0..<40)
        c.fillRect(trainX, 2, 70, 6, p.accent)
        for x in stride(from: trainX + 4, to: trainX + 66, by: 10) { c.fillRect(x, 3, 6, 3, p.light) }
    }

    // MARK: Upper level (Tokyo)

    private static func drawUpperLevel(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Pedestrian deck over a neon street. The deck lip glows so the high line reads.
        c.fillRect(0, 0, c.width, 10, p.wallDark)
        c.hLine(0, 0, c.width, p.light)
        c.hLine(0, 1, c.width, p.accent)
        c.hLine(0, 9, c.width, p.ink)
        // Railings.
        for x in stride(from: 2, to: c.width, by: 6) { c.vLine(x, 2, 6, p.trim) }
        c.hLine(0, 2, c.width, p.trim)
        // Support pillars.
        for x in stride(from: 24, to: c.width, by: 56) {
            c.fillRect(x, 10, 6, c.height - 10, p.wall)
            c.vLine(x, 10, c.height - 10, p.trim)
        }
        // Street below with vertical neon signs.
        c.fillRect(0, 70, c.width, c.height - 70, p.wall)
        c.hLine(0, 70, c.width, p.trim)
        for x in stride(from: 6, to: c.width - 8, by: 18) {
            let h = 24 + rng.int(0..<14)
            let color = rng.chance(0.5) ? p.accent : p.glow
            c.fillRect(x, 70 - h, 7, h, p.dark)
            for y in stride(from: 72 - h, to: 68, by: 5) { c.fillRect(x + 2, y, 3, 3, color) }
        }
        // Escalator hint from street to deck.
        let ex = 90 + rng.int(0..<20)
        c.line(ex, 70, ex + 30, 10, p.trim)
        c.line(ex + 4, 70, ex + 34, 10, p.trim)
    }

    // MARK: Two-level (Shanghai)

    private static func drawTwoLevel(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Shikumen lane below, a glass skybridge deck above.
        c.fillRect(0, 0, c.width, c.height, p.wallDark)
        // Upper deck.
        c.fillRect(0, 0, c.width, 8, p.wall)
        c.hLine(0, 0, c.width, p.light)
        c.hLine(0, 1, c.width, p.glow)
        // Glass balustrade.
        for x in stride(from: 0, to: c.width, by: 10) {
            c.fillRect(x, 8, 9, 8, RGBA.rgb(Int(p.light.r), Int(p.light.g), Int(p.light.b), 90))
            c.vLine(x, 8, 8, p.trim)
        }
        c.hLine(0, 8, c.width, p.trim)
        // Stone-gate houses on the lane.
        c.fillRect(0, 40, c.width, c.height - 40, p.wall)
        c.hLine(0, 40, c.width, p.light)
        c.hLine(0, 41, c.width, p.trim)
        var x = 4
        while x < c.width - 24 {
            let w = 26 + rng.int(0..<6)
            // Arched stone gate.
            c.fillRect(x + 6, 52, 12, c.height - 52, p.dark)
            c.fillCircle(x + 12, 52, 6, p.dark)
            c.strokeArcTop(cx: x + 12, cy: 52, radius: 7, color: p.trim)
            c.fillRect(x + w - 8, 58, 5, 6, rng.chance(0.5) ? p.light : p.dark)
            x += w + 6
        }
        // Columns tying the deck down to the lane.
        for cx in stride(from: 30, to: c.width, by: 64) {
            c.fillRect(cx, 16, 4, 24, p.trim)
        }
    }

    // MARK: Broken bridge

    private static func drawBrokenBridge(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Two deck stubs over a dark drop. Each stub is a concrete slab with a lit deck, a fascia
        // band, a girder shadow line, and a jagged fracture with bent rebar at the gap.
        let gapStart = 62 + rng.int(0..<8)
        let gapEnd = gapStart + 30 + rng.int(0..<6)
        let drop = RGBA.rgb(10, 12, 18)
        c.fillRect(0, 0, c.width, c.height, drop)
        let lit = lighten(p.wall, 0.3), shade = darken(p.wall, 0.35), deep = darken(p.wall, 0.6)
        // Fracture profile per row: how far the slab survives toward the gap.
        func bite(_ y: Int) -> Int { 3 + Int(5.0 * abs(sin(Double(y) * 0.5))) + rng.int(0..<3) }
        for y in 0..<c.height {
            let leftEnd = gapStart - bite(y)
            let rightStart = gapEnd + bite(y)
            c.hLine(0, y, leftEnd, p.wall)
            c.hLine(rightStart, y, c.width - rightStart, p.wall)
            // Fracture face: shaded concrete, dark edge, aggregate flecks.
            c.hLine(leftEnd - 2, y, 2, shade)
            c.set(leftEnd, y, p.ink)
            c.hLine(rightStart, y, 2, shade)
            c.set(rightStart - 1, y, p.ink)
            if rng.chance(0.35) { c.set(leftEnd - 3, y, lit) }
            if rng.chance(0.35) { c.set(rightStart + 2, y, lit) }
        }
        // Deck surface and fascia on both stubs.
        for (x0, x1) in [(0, gapStart - 4), (gapEnd + 4, c.width)] {
            c.hLine(x0, 0, x1 - x0, p.light)
            c.hLine(x0, 1, x1 - x0, p.trim)
            c.hLine(x0, 2, x1 - x0, lit)
            c.hLine(x0, 8, x1 - x0, shade)
            c.hLine(x0, 9, x1 - x0, deep)
            // Girder shadow under the fascia, and panel joints.
            c.hLine(x0, 22, x1 - x0, shade)
            for x in stride(from: x0 + 10, to: x1 - 4, by: 20) { c.vLine(x, 10, 12, shade) }
        }
        // Bent rebar poking from both fractures.
        for y in stride(from: 12, to: 44, by: 10) {
            let lx = gapStart - 8
            c.hLine(lx, y, 5, RGBA.hex(0x8A4A2A))
            c.set(lx + 5, y + 1, RGBA.hex(0x8A4A2A))
            c.set(lx + 6, y + 2, RGBA.hex(0x8A4A2A))
            let rx = gapEnd + 3
            c.hLine(rx, y + 4, 5, RGBA.hex(0x8A4A2A))
            c.set(rx - 1, y + 5, RGBA.hex(0x8A4A2A))
            c.set(rx - 2, y + 6, RGBA.hex(0x8A4A2A))
        }
        // Cracks running back from each break into the slab.
        c.line(gapStart - 12, 3, gapStart - 17, 14, p.ink)
        c.line(gapStart - 17, 14, gapStart - 14, 24, p.ink)
        c.line(gapEnd + 12, 3, gapEnd + 18, 12, p.ink)
        c.line(gapEnd + 18, 12, gapEnd + 15, 26, p.ink)
        // Fallen debris in the drop.
        for _ in 0..<8 {
            let x = rng.int(gapStart + 2..<gapEnd - 4)
            let y = rng.int(30..<c.height - 3)
            c.fillRect(x, y, 3, 2, shade)
        }

        switch city {
        case .newYork:
            // Suspension cables sweeping down to the deck on both sides, riveted tower leg.
            for x in stride(from: 4, to: gapStart - 14, by: 10) { c.line(x, 0, x + 4, 18, p.accent) }
            for x in stride(from: gapEnd + 14, to: c.width - 4, by: 10) { c.line(x, 0, x - 4, 18, p.accent) }
            c.fillRect(20, 2, 6, 40, p.wallDark)
            c.vLine(21, 2, 40, p.trim)
        case .losAngeles:
            // Freeway: lane dashes and a concrete median.
            for x in stride(from: 6, to: gapStart - 16, by: 14) { c.hLine(x, 30, 7, p.light) }
            for x in stride(from: gapEnd + 16, to: c.width - 8, by: 14) { c.hLine(x, 30, 7, p.light) }
            c.hLine(0, 40, gapStart - 6, p.trim)
            c.hLine(gapEnd + 6, 40, c.width - gapEnd - 6, p.trim)
        case .sanFrancisco:
            // International-orange towers and suspender lines.
            c.fillRect(24, 0, 7, c.height, p.accent)
            c.fillRect(c.width - 32, 0, 7, c.height, p.accent)
            c.vLine(25, 0, c.height, lighten(p.accent, 0.3))
            c.hLine(24, 14, 7, p.dark)
            c.hLine(c.width - 32, 14, 7, p.dark)
        case .barcelona:
            // Stone arch stubs under each side, with voussoir joints.
            c.strokeArcTop(cx: 30, cy: c.height, radius: 26, color: p.trim)
            c.strokeArcTop(cx: 30, cy: c.height, radius: 25, color: shade)
            c.strokeArcTop(cx: c.width - 30, cy: c.height, radius: 26, color: p.trim)
            c.strokeArcTop(cx: c.width - 30, cy: c.height, radius: 25, color: shade)
        case .bangkok:
            // Footbridge with a striped rail below the deck.
            for x in stride(from: 0, to: gapStart - 6, by: 8) { c.fillRect(x, 4, 4, 3, x / 8 % 2 == 0 ? p.accent : p.light) }
            for x in stride(from: gapEnd + 6, to: c.width, by: 8) { c.fillRect(x, 4, 4, 3, x / 8 % 2 == 0 ? p.accent : p.light) }
        default:
            break
        }
    }

    // MARK: Billboard (New York)

    private static func drawBillboard(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Wide roof. The walkable lip stays at y == 0. A big sign frame sits on the facade
        // just under the lip, with abstract blocks and no words.
        roofBody(c, p: p)
        windowGrid(c, p: p, x0: 8, x1: c.width - 8, y0: 40, stepX: 12, stepY: 12, rng: &rng)
        c.fillRect(16, 6, 128, 30, p.ink)
        c.fillRect(19, 9, 122, 24, p.wallDark)
        c.fillRect(23, 13, 32, 16, p.accent)
        c.fillRect(59, 13, 16, 16, p.light)
        c.fillRect(79, 13, 24, 7, p.glow)
        c.fillRect(79, 22, 24, 7, p.trim)
        c.fillRect(107, 13, 30, 16, p.accent)
        for x in stride(from: 22, to: 140, by: 14) {
            c.fillRect(x, 6, 3, 2, rng.chance(0.8) ? p.glow : p.trim)
        }
        // Legs down the facade.
        c.fillRect(36, 36, 4, 16, p.ink)
        c.fillRect(120, 36, 4, 16, p.ink)
    }

    // MARK: Downhill (San Francisco)

    private static func drawDownhill(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // The hill street drops from the top-left to the bottom-right in wide stone steps, the way
        // the steep San Francisco blocks are built. Below the surface is the retaining wall and the
        // house fronts; above it is open sky (transparent). No floating cues: the slope is the art.
        let steps = 8
        let stepW = c.width / steps
        let drop = (c.height - 24) / steps
        let lit = lighten(p.wall, 0.28), shade = darken(p.wall, 0.3), deep = darken(p.wall, 0.55)
        let stone = RGBA.hex(0xC8BCA6), stoneLit = RGBA.hex(0xE6DCC6), stoneShade = RGBA.hex(0x8E8472)
        for s in 0..<steps {
            let x = s * stepW
            let y = 8 + s * drop
            c.fillRect(x, y, stepW, c.height - y, p.wall)
            // Coping course: pale stone with a lit top, a shaded underside and mortar joints.
            c.fillRect(x, y, stepW, 4, stone)
            c.hLine(x, y, stepW, stoneLit)
            c.hLine(x, y + 3, stepW, stoneShade)
            for mx in stride(from: x + 5, to: x + stepW, by: 6) { c.vLine(mx, y + 1, 2, stoneShade) }
            // Riser at the step: lit edge, shaded face, dark seam where it meets the next tread.
            if s > 0 {
                c.vLine(x, y - drop, drop + 4, lit)
                c.vLine(x + 1, y - drop, drop + 4, shade)
                c.vLine(x - 1, y - drop, drop, p.ink)
            }
            // Retaining wall courses under the coping.
            for cy in stride(from: y + 6, to: min(c.height - 1, y + 6 + drop * 2), by: 4) {
                c.hLine(x, cy, stepW, shade)
                for mx in stride(from: x + ((cy / 4) % 2) * 4, to: x + stepW, by: 8) { c.vLine(mx, cy - 3, 3, shade) }
            }
            // Garage door or bay window stepping down with the street.
            if s % 2 == 0 {
                c.fillRect(x + 5, y + 8, 11, 12, p.dark)
                c.strokeRect(x + 5, y + 8, 11, 12, p.trim)
                for gy in stride(from: y + 10, to: y + 19, by: 2) { c.hLine(x + 6, gy, 9, deep) }
            } else {
                let litPane = rng.chance(0.5)
                c.fillRect(x + 6, y + 8, 9, 8, litPane ? p.light : p.dark)
                c.strokeRect(x + 6, y + 8, 9, 8, p.trim)
                c.vLine(x + 10, y + 8, 8, p.trim)
                c.hLine(x + 5, y + 16, 11, stoneShade)
            }
            // Pavement band at the foot of each step.
            c.hLine(x, y + drop - 1, stepW, deep)
        }
        // Cable-car rails set into the street, following the slope, with the slot between them.
        for s in 0..<(steps - 1) {
            let x0 = s * stepW
            let y0 = 5 + s * drop
            c.line(x0, y0, x0 + stepW, y0 + drop, RGBA.hex(0x3A3A42))
            c.line(x0, y0 + 3, x0 + stepW, y0 + drop + 3, RGBA.hex(0x3A3A42))
            c.line(x0, y0 + 1, x0 + stepW, y0 + drop + 1, p.ink)
        }
        c.hLine(0, c.height - 1, c.width, p.ink)
    }

    // MARK: Stairs

    private static func drawStairs(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A stone staircase climbing from the bottom-left to the top-right. Each step has a lit
        // nosing, a shaded tread, a riser with a dark seam at its foot, and the side wall carries
        // the same coursing as the city facades. A rail on posts follows the flight.
        let steps = 10
        let stepW = c.width / steps
        let rise = (c.height - 12) / steps
        let lit = lighten(p.wall, 0.32), shade = darken(p.wall, 0.3), deep = darken(p.wall, 0.55)
        let tread = lighten(p.wall, 0.18)
        for s in 0..<steps {
            let x = s * stepW
            let y = c.height - 8 - s * rise
            c.fillRect(x, y, c.width - x, c.height - y, p.wall)
            // Side wall coursing under the flight.
            for cy in stride(from: y + rise + 2, to: c.height - 1, by: 5) {
                c.hLine(x, cy, c.width - x, shade)
            }
            // Tread: lit nosing, tread surface, shadow line at the back.
            c.hLine(x, y, stepW, p.light)
            c.hLine(x, y + 1, stepW, tread)
            c.hLine(x, y + 2, stepW, lit)
            // Riser face with a seam at its foot and a shaded right edge.
            c.fillRect(x, y + 3, stepW, max(1, rise - 3), shade)
            c.hLine(x, y + rise - 1, stepW, deep)
            c.vLine(x, y, rise, p.ink)
            c.vLine(x + 1, y + 1, rise - 1, lit)
            if city == .barcelona {
                // Mosaic riser tiles: trencadís chips in two colours.
                for tx in stride(from: x + 2, to: x + stepW - 1, by: 3) {
                    c.set(tx, y + 4, (tx / 3 + s) % 2 == 0 ? p.accent : p.glow)
                    if rise > 5 { c.set(tx + 1, y + 5, (tx / 3 + s) % 2 == 0 ? p.glow : p.accent) }
                }
            }
        }
        // Rail: a handrail two pixels thick on posts set into every other tread.
        for s in 0..<(steps - 1) {
            let x0 = s * stepW
            let y0 = c.height - 22 - s * rise
            c.line(x0, y0, x0 + stepW, y0 - rise, p.ink)
            c.line(x0, y0 + 1, x0 + stepW, y0 - rise + 1, darken(p.trim, 0.2))
            if s % 2 == 0 {
                c.vLine(x0 + 3, y0 + 1, 14, p.ink)
                c.vLine(x0 + 4, y0 + 1, 14, darken(p.trim, 0.3))
            }
        }
        if city == .sanFrancisco {
            // Garden beds and a lamp beside the Filbert-style steps.
            for s in stride(from: 1, to: steps, by: 3) {
                let x = s * stepW + 5
                let y = c.height - 8 - s * rise
                c.fillRect(x, y - 5, 8, 5, RGBA.hex(0x6A4A34))
                c.hLine(x, y - 5, 8, RGBA.hex(0x8A6448))
                c.fillRect(x + 1, y - 8, 2, 3, p.accent)
                c.fillRect(x + 4, y - 9, 3, 4, RGBA.hex(0x4F8A4A))
                _ = rng.chance(0.5)
            }
        }
    }

    // MARK: Corridor

    private static func drawCorridor(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A long enclosed hall in one-point perspective: a panelled ceiling with recessed light
        // strips, a tiled back wall with a dado rail, pillars that shrink toward a lit exit on the
        // right, and a floor with slab joints converging on the vanishing point.
        let vx = c.width - 22
        let vy = c.height / 2
        let wallLit = lighten(p.wallDark, 0.12), wallShade = darken(p.wallDark, 0.35)
        c.fillRect(0, 0, c.width, c.height, p.wallDark)
        // Back wall gradient bands: lighter near the ceiling lights, darker at the skirting.
        c.fillRect(0, 13, c.width, 6, wallLit)
        c.fillRect(0, c.height - 20, c.width, 7, wallShade)
        // Dado rail along the wall.
        c.hLine(0, vy + 8, c.width, p.trim)
        c.hLine(0, vy + 9, c.width, wallShade)

        // Ceiling: panels with seams converging toward the exit, and a cornice.
        c.fillRect(0, 0, c.width, 12, p.wall)
        for x in stride(from: 0, to: c.width, by: 12) {
            c.vLine(x, 0, 11, darken(p.wall, 0.25))
            c.hLine(x + 1, 1, 10, lighten(p.wall, 0.12))
        }
        c.hLine(0, 12, c.width, p.ink)
        c.hLine(0, 11, c.width, p.trim)
        c.hLine(0, 10, c.width, lighten(p.wall, 0.2))
        // Floor: slabs with joints that converge on the vanishing point, and a lit near edge.
        c.fillRect(0, c.height - 12, c.width, 12, p.wall)
        c.hLine(0, c.height - 12, c.width, p.light)
        c.hLine(0, c.height - 11, c.width, p.trim)
        c.hLine(0, c.height - 1, c.width, p.ink)
        for x in stride(from: 0, to: c.width, by: 14) {
            let lean = (vx - x) / 24
            c.line(x, c.height - 1, x + lean, c.height - 11, darken(p.wall, 0.3))
        }
        c.hLine(0, c.height - 6, c.width, darken(p.wall, 0.18))

        // Perspective lines from the corners toward the vanishing point.
        c.line(0, 13, vx, vy - 7, p.trim)
        c.line(0, c.height - 13, vx, vy + 7, p.trim)
        // Exit: a lit doorway with a frame and a spill of light on the floor.
        c.fillRect(vx - 6, vy - 12, 12, 24, p.ink)
        c.fillRect(vx - 4, vy - 10, 8, 22, p.glow)
        c.fillRect(vx - 2, vy - 8, 4, 20, lighten(p.glow, 0.4))
        for i in 0..<6 { c.hLine(vx - 8 - i, c.height - 12 + i, 16 + i * 2, RGBA.rgb(Int(p.glow.r), Int(p.glow.g), Int(p.glow.b), 60 - i * 8)) }

        var x = 6
        var spacing = 30
        var shrink = 0
        while x < vx - 18 {
            let top = 13 + shrink
            let bottom = c.height - 13 - shrink
            let pw = max(2, 3 - shrink / 4)
            // Pillar with a lit face, shaded side and a base.
            c.fillRect(x, top, pw, bottom - top, p.trim)
            c.vLine(x, top, bottom - top, lighten(p.trim, 0.3))
            c.vLine(x + pw - 1, top, bottom - top, darken(p.trim, 0.4))
            c.fillRect(x - 1, bottom - 3, pw + 2, 3, darken(p.trim, 0.3))
            // Ceiling light: a recessed strip with a soft halo on the ceiling panel.
            let lit = rng.chance(0.85)
            let lw = max(4, 12 - shrink)
            c.fillRect(x + 6, 4 + shrink / 2, lw, 3, lit ? p.glow : p.dark)
            if lit {
                c.hLine(x + 5, 3 + shrink / 2, lw + 2, RGBA.rgb(Int(p.glow.r), Int(p.glow.g), Int(p.glow.b), 70))
                c.hLine(x + 7, 7 + shrink / 2, lw - 2, RGBA.rgb(Int(p.glow.r), Int(p.glow.g), Int(p.glow.b), 40))
            }
            c.strokeRect(x + 5, 3 + shrink / 2, lw + 2, 5, darken(p.wall, 0.3))
            switch city {
            case .tokyo:
                // Fare-gate paddles and a lit sign band, no lettering.
                c.fillRect(x + 8, bottom - 10, 8, 10, p.accent)
                c.hLine(x + 8, bottom - 10, 8, lighten(p.accent, 0.3))
                c.fillRect(x + 10, bottom - 8, 4, 3, p.glow)
                c.fillRect(x + 4, top + 3, 14, 4, p.dark)
                c.hLine(x + 5, top + 4, 12, p.accent)
            case .london:
                // Roundel-like ring on the wall and cream tile.
                for ty in stride(from: top + 2, to: bottom - 2, by: 5) {
                    for tx in stride(from: x + pw + 1, to: min(vx - 8, x + spacing), by: 6) {
                        c.strokeRect(tx, ty, 6, 5, wallShade)
                    }
                }
                c.strokeCircle(x + 12, (top + bottom) / 2, max(3, 7 - shrink / 2), p.accent)
                c.strokeCircle(x + 12, (top + bottom) / 2, max(2, 6 - shrink / 2), p.accent)
                c.hLine(x + 6, (top + bottom) / 2, 12, p.light)
            case .beijing:
                // Low door frames: a lintel the runner slides under, with red lacquer posts.
                c.fillRect(x + 4, top + 8, 18, 3, p.accent)
                c.hLine(x + 4, top + 8, 18, lighten(p.accent, 0.3))
                c.vLine(x + 4, top + 8, bottom - top - 8, p.accent)
                c.vLine(x + 21, top + 8, bottom - top - 8, p.accent)
                c.fillRect(x + 3, bottom - 2, 3, 2, p.trim)
                c.fillRect(x + 20, bottom - 2, 3, 2, p.trim)
            case .shanghai:
                // Glass curtain wall mullions with a sky reflection.
                let glass = RGBA.rgb(Int(p.light.r), Int(p.light.g), Int(p.light.b), 140)
                c.vLine(x + 10, top, bottom - top, glass)
                c.hLine(x, (top + bottom) / 2, spacing, glass)
                c.line(x + 12, bottom - 4, x + 18, top + 4, RGBA.rgb(255, 255, 255, 50))
            case .bangkok:
                // Market awning stripes overhead with a scalloped hem.
                for sx in stride(from: x + 2, to: x + spacing - 2, by: 6) {
                    c.fillRect(sx, top, 3, 4, sx / 6 % 2 == 0 ? p.accent : p.light)
                    c.set(sx + 1, top + 4, sx / 6 % 2 == 0 ? p.accent : p.light)
                }
            default:
                c.fillRect(x + 6, top + 4, 10, 8, p.dark)
                c.strokeRect(x + 6, top + 4, 10, 8, p.trim)
            }
            x += spacing
            spacing = max(12, spacing - 4)
            shrink += 2
        }
    }

    // MARK: Interior

    private static func drawInterior(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Inside a building: back wall, floor, and city furniture. No vanishing point, so it reads
        // as a room rather than a tunnel.
        c.fillRect(0, 0, c.width, c.height, p.wall)
        c.fillRect(0, 0, c.width, 6, p.wallDark)
        c.hLine(0, 6, c.width, p.trim)
        c.fillRect(0, c.height - 10, c.width, 10, p.wallDark)
        c.hLine(0, c.height - 10, c.width, p.light)
        c.hLine(0, c.height - 9, c.width, p.trim)
        switch city {
        case .tokyo:
            // Station concourse: ticket machines and a departure board of blank lit rows.
            c.fillRect(20, 14, 60, 20, p.dark)
            for y in stride(from: 17, to: 32, by: 5) {
                c.hLine(24, y, 30 + rng.int(0..<20), p.glow)
            }
            for x in stride(from: 100, to: c.width - 16, by: 26) {
                c.fillRect(x, 30, 18, c.height - 40, p.accent)
                c.fillRect(x + 3, 34, 12, 6, p.light)
                c.fillRect(x + 5, 44, 8, 3, p.dark)
            }
        case .london:
            // Underground platform: tiled wall, bench, roundel ring.
            for y in stride(from: 8, to: c.height - 12, by: 6) {
                for x in stride(from: (y / 6) % 2 * 5, to: c.width, by: 10) { c.strokeRect(x, y, 10, 6, p.trim) }
            }
            c.strokeCircle(40, 30, 12, p.accent)
            c.fillRect(26, 28, 28, 5, p.light)
            c.fillRect(110, 46, 40, 4, p.dark)
            c.vLine(114, 50, c.height - 60, p.dark)
            c.vLine(146, 50, c.height - 60, p.dark)
            // Platform edge warning band.
            for x in stride(from: 0, to: c.width, by: 8) { c.fillRect(x, c.height - 14, 4, 4, p.glow) }
        default:
            for x in stride(from: 10, to: c.width, by: 30) { c.fillRect(x, 20, 18, 20, p.dark) }
        }
    }

    // MARK: Collapse (London)

    private static func drawCollapse(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A roof slab tipping and falling: intact lip on the left, cracked and dropping on the right.
        c.fillRect(0, 0, 56, 14, p.wall)
        c.hLine(0, 0, 56, p.light)
        c.hLine(0, 1, 56, p.trim)
        // Crack.
        c.line(56, 0, 52, 6, p.ink)
        c.line(52, 6, 57, 13, p.ink)
        // Falling slab, rotated by stepping down.
        for i in 0..<8 {
            let x = 58 + i * 8
            let y = 4 + i * 5
            c.fillRect(x, y, 8, 12, p.wall)
            c.hLine(x, y, 8, p.light)
        }
        // Dust and falling bricks.
        for _ in 0..<14 {
            let x = rng.int(50..<c.width)
            let y = rng.int(20..<c.height - 4)
            c.fillRect(x, y, 3, 2, rng.chance(0.5) ? p.trim : p.wallDark)
        }
        for _ in 0..<10 {
            let x = rng.int(40..<c.width)
            let y = rng.int(30..<c.height)
            c.fillCircle(x, y, 2, RGBA.rgb(Int(p.trim.r), Int(p.trim.g), Int(p.trim.b), 110))
        }
        // Wall face under the intact part with a window.
        c.fillRect(0, 14, 56, c.height - 14, p.wallDark)
        c.fillRect(16, 30, 20, 22, p.dark)
        c.strokeRect(16, 30, 20, 22, p.trim)
        c.vLine(26, 30, 22, p.trim)
    }

    // MARK: Water pieces

    private enum WaterKind { case ferry, pontoon, canalBoat }

    private static func drawWaterPiece(kind: WaterKind, city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Deck first, then fail water painted over everything below the waterline.
        switch kind {
        case .ferry: drawFerry(p: p, c: c, rng: &rng)
        case .pontoon: drawPontoon(p: p, c: c, rng: &rng)
        case .canalBoat: drawCanalBoat(p: p, c: c, rng: &rng)
        }
        drawFailWater(city: city, p: p, c: c, rng: &rng)
    }

    /// Hull sides rising from the waterline to the deck, with the deck lip on top.
    private static func drawDeck(_ c: PixelCanvas, x: Int, width: Int, hull: RGBA, p: CityArtPalette) {
        c.fillRect(x, deckRow, width, waterlineRow - deckRow + 4, hull)
        c.hLine(x, deckRow, width, p.light)
        c.hLine(x, deckRow + 1, width, p.trim)
    }

    private static func drawFerry(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Shanghai river ferry in side view: white hull with a green sheer stripe and dark boot
        // topping, a plank deck the runner lands on, a long windowed deck house, a funnel with a
        // band, life rings, and a raked bow at the right. Everything above the deck stays low.
        let x = 6
        let w = c.width - 12
        let hull = RGBA.hex(0xE4E8EA), hullShade = RGBA.hex(0xB8C2C8), stripe = RGBA.hex(0x2E8C62)
        // Hull.
        c.fillRect(x, deckRow, w, waterlineRow - deckRow + 3, hull)
        c.hLine(x, deckRow, w, RGBA.hex(0xF4F6F8))
        c.hLine(x, deckRow + 1, w, stripe)
        c.hLine(x, deckRow + 2, w, stripe)
        c.fillRect(x, waterlineRow - 1, w, 4, RGBA.hex(0x2A2E34))
        c.hLine(x, waterlineRow - 2, w, hullShade)
        // Portholes with a glint.
        for px in stride(from: x + 10, to: x + w - 14, by: 14) {
            c.fillCircle(px, deckRow + 6, 2, RGBA.hex(0x1D3348))
            c.set(px - 1, deckRow + 5, RGBA.hex(0x9CC8E0))
        }
        // Deck planks.
        c.fillRect(x, deckRow - 3, w, 3, RGBA.hex(0xC8B48A))
        c.hLine(x, deckRow - 3, w, RGBA.hex(0xE6D6AE))
        for px in stride(from: x, to: x + w, by: 6) { c.vLine(px, deckRow - 2, 2, RGBA.hex(0xA89068)) }
        // Deck house with a roof, window row and a door.
        let hx = x + 22, hw = w - 58
        c.fillRect(hx, deckRow - 17, hw, 14, RGBA.hex(0xF0F2F0))
        c.hLine(hx, deckRow - 17, hw, RGBA.hex(0xFFFFFF))
        c.fillRect(hx - 2, deckRow - 19, hw + 4, 2, stripe)
        c.hLine(hx, deckRow - 4, hw, hullShade)
        for wx in stride(from: hx + 4, to: hx + hw - 8, by: 10) {
            let lit = rng.chance(0.6)
            c.fillRect(wx, deckRow - 14, 6, 7, lit ? RGBA.hex(0xF8E4A0) : RGBA.hex(0x3E6A8A))
            c.set(wx + 1, deckRow - 13, lit ? RGBA.hex(0xFFF4C8) : RGBA.hex(0x7FA8C8))
            c.strokeRect(wx - 1, deckRow - 15, 8, 9, RGBA.hex(0x8A949C))
        }
        c.fillRect(hx + hw - 8, deckRow - 12, 5, 9, RGBA.hex(0x3A4A5A))
        // Funnel with a band and a wisp of smoke.
        let fx = x + w - 50
        c.fillRect(fx, deckRow - 31, 10, 12, p.accent)
        c.vLine(fx, deckRow - 31, 12, lighten(p.accent, 0.3))
        c.vLine(fx + 9, deckRow - 31, 12, darken(p.accent, 0.35))
        c.fillRect(fx, deckRow - 31, 10, 3, p.ink)
        c.fillRect(fx + 1, deckRow - 25, 8, 2, RGBA.hex(0xF0F2F0))
        for i in 0..<4 { c.set(fx + 6 + i * 2, deckRow - 34 - i, RGBA.rgb(200, 204, 210, 150 - i * 30)) }
        // Life rings on the deck house wall.
        for rx in [hx + 2, hx + hw - 14] {
            c.strokeCircle(rx + 3, deckRow - 8, 3, RGBA.hex(0xE0503A))
            c.set(rx + 3, deckRow - 8, RGBA.hex(0xF0F2F0))
        }
        // Bow: raked stem rising to the right, with the stripe following it.
        for i in 0..<9 {
            c.vLine(x + w + i, deckRow - i / 3, waterlineRow - deckRow + 3 - i / 2, hull)
            c.set(x + w + i, deckRow + 1 - i / 3, stripe)
            c.set(x + w + i, deckRow - i / 3, RGBA.hex(0xF4F6F8))
        }
        c.vLine(x + w + 8, deckRow - 3, waterlineRow - deckRow + 1, hullShade)
        // Stern: square transom with a rub rail.
        c.vLine(x - 1, deckRow - 3, waterlineRow - deckRow + 6, hullShade)
        c.vLine(x, deckRow, waterlineRow - deckRow + 3, p.ink)
        // Mooring posts at both ends of the canvas so the boat reads as docked, not floating free.
        for px in [0, c.width - 4] {
            c.fillRect(px, deckRow - 8, 4, 22, RGBA.hex(0x4A3A2A))
            c.vLine(px, deckRow - 8, 22, RGBA.hex(0x6A5440))
            c.hLine(px, deckRow - 8, 4, RGBA.hex(0x8A7058))
        }
        // Mooring line from the bow to the post.
        c.line(x + w + 6, deckRow - 2, c.width - 2, deckRow - 7, RGBA.hex(0xC8B48A))
    }

    private static func drawPontoon(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Barcelona harbour pontoon: a plank deck with grain and nail heads, a worn rubber fender
        // along the edge, black floats under the waterline, cleats, and low mooring posts.
        let plank = RGBA.hex(0xB08A52), plankDark = RGBA.hex(0x8A6A3E), plankLit = RGBA.hex(0xD2AC70)
        c.fillRect(0, deckRow, c.width, waterlineRow - deckRow + 3, plankDark)
        c.fillRect(0, deckRow, c.width, 4, plank)
        c.hLine(0, deckRow, c.width, plankLit)
        for x in stride(from: 0, to: c.width, by: 8) {
            c.vLine(x, deckRow + 1, 3, plankDark)
            c.set(x + 2, deckRow + 2, RGBA.hex(0x5A4632))
            c.set(x + 6, deckRow + 2, RGBA.hex(0x5A4632))
        }
        // Fender: dark rubber with a highlight, and the shadowed gap under the deck.
        c.fillRect(0, deckRow + 4, c.width, 3, RGBA.hex(0x2A2A30))
        c.hLine(0, deckRow + 4, c.width, RGBA.hex(0x4A4A54))
        c.hLine(0, waterlineRow - 1, c.width, RGBA.hex(0x1C1C22))
        // Floats with a lit top.
        for x in stride(from: 6, to: c.width - 10, by: 28) {
            c.fillRect(x, waterlineRow - 3, 18, 7, p.ink)
            c.hLine(x + 1, waterlineRow - 3, 16, RGBA.hex(0x3C3C46))
            c.fillRect(x + 2, waterlineRow + 4, 14, 1, RGBA.rgb(120, 140, 160, 90))
        }
        // Cleats and low posts, kept close to the deck so the landing line stays flat.
        for x in stride(from: 10, to: c.width - 6, by: 36) {
            let cx = x + rng.int(-2..<3)
            c.fillRect(cx, deckRow - 5, 3, 5, p.ink)
            c.hLine(cx - 2, deckRow - 4, 7, p.ink)
            c.set(cx + 1, deckRow - 5, RGBA.hex(0x6A6A74))
        }
        // Rope line sagging between posts, drawn just above the deck.
        for x in stride(from: 12, to: c.width - 36, by: 36) {
            c.line(x, deckRow - 4, x + 18, deckRow - 2, RGBA.hex(0xD8C8A0))
            c.line(x + 18, deckRow - 2, x + 36, deckRow - 4, RGBA.hex(0xD8C8A0))
        }
    }

    private static func drawCanalBoat(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Bangkok canal longtail: long narrow hull with a gold waterline stripe, raised pointed
        // bow and stern with painted tips, plank deck, and a striped canopy on poles amidships.
        let x = 4
        let w = c.width - 8
        let hull = RGBA.hex(0x8A4E26), hullDark = RGBA.hex(0x5E3418), hullLit = RGBA.hex(0xB8723C)
        c.fillRect(x + 10, deckRow, w - 20, waterlineRow - deckRow + 3, hull)
        c.hLine(x + 10, deckRow, w - 20, hullLit)
        c.fillRect(x + 10, deckRow + 3, w - 20, 3, RGBA.hex(0xC8A070))
        for px in stride(from: x + 10, to: x + w - 10, by: 7) { c.vLine(px, deckRow + 3, 3, RGBA.hex(0x9A7850)) }
        c.fillRect(x + 10, deckRow + 6, w - 20, waterlineRow - deckRow - 3, hullDark)
        c.hLine(x + 10, deckRow + 6, w - 20, hull)
        // Gold stripe at the waterline.
        c.fillRect(x + 10, waterlineRow - 3, w - 20, 2, RGBA.hex(0xE0B040))
        c.hLine(x + 10, waterlineRow - 1, w - 20, p.ink)
        // Raised ends curling up, with painted tips.
        for i in 0..<10 {
            let rise = 6 - i / 2
            c.vLine(x + 9 - i, deckRow - rise, waterlineRow - deckRow + 3 + rise - i / 3, i < 3 ? hullLit : hull)
            c.vLine(x + w - 10 + i, deckRow - rise, waterlineRow - deckRow + 3 + rise - i / 3, i < 3 ? hullLit : hull)
            c.set(x + 9 - i, deckRow - rise, hullLit)
            c.set(x + w - 10 + i, deckRow - rise, hullLit)
        }
        c.fillRect(x, deckRow - 7, 3, 3, p.accent)
        c.fillRect(x + w - 3, deckRow - 7, 3, 3, p.accent)
        // Canopy on poles: striped cloth with a scalloped hem, poles down to the deck.
        let cx = x + 40, cw = w - 90
        for sx in stride(from: cx, to: cx + cw, by: 8) {
            let even = ((sx - cx) / 8) % 2 == 0
            let stripe = even ? p.accent : p.light
            let other = even ? p.light : p.accent
            c.fillRect(sx, deckRow - 22, 4, 4, stripe)
            c.fillRect(sx + 4, deckRow - 22, 4, 4, other)
            c.set(sx + 1, deckRow - 18, stripe)
            c.set(sx + 5, deckRow - 18, other)
        }
        c.hLine(cx, deckRow - 23, cw, darken(p.accent, 0.3))
        c.vLine(cx + 2, deckRow - 18, 18, RGBA.hex(0xD8C8A0))
        c.vLine(cx + cw - 3, deckRow - 18, 18, RGBA.hex(0xD8C8A0))
        // Passengers seated under the canopy: heads and shoulders in varied shirts.
        let shirts: [RGBA] = [RGBA.hex(0x3E6A8A), RGBA.hex(0xC8C0B0), RGBA.hex(0x8A3A4A), RGBA.hex(0x4A7A4A)]
        var seat = 0
        for sx in stride(from: cx + 8, to: cx + cw - 8, by: 12) {
            c.fillRect(sx, deckRow - 8, 4, 8, shirts[seat % shirts.count])
            c.fillRect(sx + 1, deckRow - 11, 3, 3, RGBA.hex(0x2A1E1A))
            c.set(sx + 1, deckRow - 10, RGBA.hex(0xD8A880))
            seat += 1
        }
        // Longtail engine at the stern with its shaft trailing into the water.
        c.fillRect(x + w - 16, deckRow - 4, 6, 5, RGBA.hex(0x3A3A42))
        c.line(x + w - 12, deckRow + 1, x + w - 4, waterlineRow + 4, RGBA.hex(0x6A6A74))
        _ = rng.chance(0.5)
    }

    /// Fail water: dark, choppy, layered by depth, with foam at the surface and soft glints.
    /// No ladders, no still reflection, no light turquoise, no hazard stripes: the surface line
    /// itself and the dark body say "do not land here".
    private static func drawFailWater(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        let top = waterlineRow
        let surface: RGBA
        let shallow: RGBA
        let mid: RGBA
        let deep: RGBA
        let glint: RGBA
        switch city {
        case .bangkok:
            // Canal: murky green-brown.
            surface = RGBA.rgb(96, 122, 96)
            shallow = RGBA.rgb(44, 70, 56)
            mid = RGBA.rgb(30, 50, 40)
            deep = RGBA.rgb(18, 30, 24)
            glint = RGBA.rgb(170, 186, 150)
        case .barcelona:
            // Harbour: dark slate blue.
            surface = RGBA.rgb(84, 132, 156)
            shallow = RGBA.rgb(28, 74, 104)
            mid = RGBA.rgb(18, 52, 80)
            deep = RGBA.rgb(10, 28, 50)
            glint = RGBA.rgb(170, 206, 220)
        default:
            // River: dark blue-grey.
            surface = RGBA.rgb(96, 122, 138)
            shallow = RGBA.rgb(34, 66, 88)
            mid = RGBA.rgb(22, 46, 66)
            deep = RGBA.rgb(12, 26, 40)
            glint = RGBA.rgb(176, 200, 212)
        }
        // Depth bands.
        let rows = c.height - top
        for y in top..<c.height {
            let t = Double(y - top) / Double(max(1, rows - 1))
            let color: RGBA
            if t < 0.25 { color = blend(shallow, mid, t / 0.25) }
            else if t < 0.65 { color = blend(mid, deep, (t - 0.25) / 0.4) }
            else { color = deep }
            c.hLine(0, y, c.width, color)
        }
        // Surface line: a bright, slightly broken edge where the water meets the air.
        c.hLine(0, top, c.width, surface)
        for x in stride(from: 0, to: c.width, by: 3) where rng.chance(0.5) { c.set(x, top, glint) }
        c.hLine(0, top + 1, c.width, shallow)
        // Choppy dashes that get sparser and darker with depth.
        var y = top + 3
        var band = 0
        while y < c.height {
            var x = rng.int(0..<6)
            while x < c.width {
                let len = 4 + rng.int(0..<7)
                let tint = band < 2 ? RGBA.rgb(Int(glint.r), Int(glint.g), Int(glint.b), 150) : RGBA.rgb(Int(surface.r), Int(surface.g), Int(surface.b), 90)
                c.hLine(x, y, len, tint)
                if band < 3 { c.set(x + len, y + 1, RGBA.rgb(Int(surface.r), Int(surface.g), Int(surface.b), 80)) }
                x += len + 3 + band * 2 + rng.int(0..<5)
            }
            y += 3 + band / 2
            band += 1
        }
        // Foam flecks near the surface and a soft dither in the deep band.
        for _ in 0..<12 {
            let x = rng.int(0..<c.width - 3)
            let yy = top + 2 + rng.int(0..<4)
            c.hLine(x, yy, 2 + rng.int(0..<2), RGBA.rgb(Int(glint.r), Int(glint.g), Int(glint.b), 170))
        }
        for yy in stride(from: top + rows / 2, to: c.height, by: 2) {
            for xx in stride(from: (yy / 2) % 2, to: c.width, by: 4) where rng.chance(0.3) {
                c.set(xx, yy, mid)
            }
        }
    }

    static func blend(_ a: RGBA, _ b: RGBA, _ t: Double) -> RGBA {
        func ch(_ x: UInt8, _ y: UInt8) -> Int { Int(Double(x) + (Double(y) - Double(x)) * t) }
        return RGBA.rgb(ch(a.r, b.r), ch(a.g, b.g), ch(a.b, b.b), Int(a.a))
    }
}

// MARK: - Palette

/// City colours for set-piece dressing, kept close to the existing `CitySpecialArt` style.
struct CityArtPalette {
    let wall: RGBA
    let wallDark: RGBA
    let trim: RGBA
    let light: RGBA
    let dark: RGBA
    let accent: RGBA
    let glow: RGBA
    let ink: RGBA

    static func palette(for city: GameCity) -> CityArtPalette {
        switch city {
        case .newYork:
            return CityArtPalette(wall: .hex(0x51464B), wallDark: .hex(0x3A3238), trim: .hex(0xB58C69), light: .hex(0xF4D68D), dark: .hex(0x24232D), accent: .hex(0xD2543E), glow: .hex(0xFFE9A8), ink: .hex(0x14131A))
        case .losAngeles:
            return CityArtPalette(wall: .hex(0xB59A7D), wallDark: .hex(0x7E6A55), trim: .hex(0xEBC78B), light: .hex(0xFBE1A3), dark: .hex(0x4B4050), accent: .hex(0x4F9A6A), glow: .hex(0xFFF1C4), ink: .hex(0x231E28))
        case .sanFrancisco:
            return CityArtPalette(wall: .hex(0x707C8E), wallDark: .hex(0x4C5666), trim: .hex(0xE4C9A1), light: .hex(0xF7D7A0), dark: .hex(0x344057), accent: .hex(0xD25449), glow: .hex(0xFFE6B8), ink: .hex(0x1A2030))
        case .tokyo:
            return CityArtPalette(wall: .hex(0x343A54), wallDark: .hex(0x232840), trim: .hex(0xED517E), light: .hex(0x70E5F0), dark: .hex(0x181D36), accent: .hex(0xED517E), glow: .hex(0x9CF4FA), ink: .hex(0x0C0F20))
        case .london:
            return CityArtPalette(wall: .hex(0x6E514A), wallDark: .hex(0x4A3733), trim: .hex(0xD4B78F), light: .hex(0xF0D5A0), dark: .hex(0x29252C), accent: .hex(0xB94345), glow: .hex(0xFFE2A8), ink: .hex(0x15131A))
        case .barcelona:
            return CityArtPalette(wall: .hex(0xC68463), wallDark: .hex(0x8E5C46), trim: .hex(0xF1C98E), light: .hex(0x70C6BA), dark: .hex(0x61404B), accent: .hex(0xE8B23A), glow: .hex(0xB8F0E6), ink: .hex(0x2A1C22))
        case .beijing:
            return CityArtPalette(wall: .hex(0x8A8A86), wallDark: .hex(0x5C5C5A), trim: .hex(0xC69C67), light: .hex(0xF3CB74), dark: .hex(0x432523), accent: .hex(0xB8352B), glow: .hex(0xFFE0A0), ink: .hex(0x221614))
        case .shanghai:
            return CityArtPalette(wall: .hex(0xC8D2D8), wallDark: .hex(0x385974), trim: .hex(0x8DD5E4), light: .hex(0xC8F0E8), dark: .hex(0x1D3348), accent: .hex(0x2E8C62), glow: .hex(0xE6FFFB), ink: .hex(0x0E1A26))
        case .bangkok:
            return CityArtPalette(wall: .hex(0x75516C), wallDark: .hex(0x4E3648), trim: .hex(0xE7AD6C), light: .hex(0xF8D67B), dark: .hex(0x352C48), accent: .hex(0xE0517A), glow: .hex(0xFFE6A8), ink: .hex(0x1A1424))
        }
    }
}

// MARK: - Helpers

extension RGBA {
    static func hex(_ value: UInt32, alpha: Int = 255) -> RGBA {
        RGBA.rgb(Int((value >> 16) & 0xFF), Int((value >> 8) & 0xFF), Int(value & 0xFF), alpha)
    }
}

/// Extra shapes the set-piece and character drawings need on top of `PixelCanvas`.
extension PixelCanvas {
    /// Upward-pointing isosceles triangle with its base at `y + height`.
    func fillTriangleUp(x: Int, y: Int, width: Int, height: Int, color: RGBA) {
        guard width > 0, height > 0 else { return }
        for row in 0..<height {
            let half = width * (row + 1) / (2 * height)
            let cx = x + width / 2
            hLine(cx - half, y + row, max(1, half * 2), color)
        }
    }

    func strokeCircle(_ cx: Int, _ cy: Int, _ radius: Int, _ color: RGBA) {
        guard radius > 0 else { return }
        var x = radius
        var y = 0
        var err = 1 - radius
        while x >= y {
            for (px, py) in [(x, y), (y, x), (-y, x), (-x, y), (-x, -y), (-y, -x), (y, -x), (x, -y)] {
                set(cx + px, cy + py, color)
            }
            y += 1
            if err < 0 {
                err += 2 * y + 1
            } else {
                x -= 1
                err += 2 * (y - x) + 1
            }
        }
    }

    /// Upper half of a circle outline, for arches.
    func strokeArcTop(cx: Int, cy: Int, radius: Int, color: RGBA) {
        guard radius > 0 else { return }
        for degrees in 180...360 {
            let a = Double(degrees) * .pi / 180
            set(cx + Int((Double(radius) * cos(a)).rounded()), cy + Int((Double(radius) * sin(a)).rounded()), color)
        }
    }
}

extension PixelCanvas {
    /// True when the pixel is inside the canvas and has any opacity. Reads back through a rendered copy.
    func isPainted(_ x: Int, _ y: Int, in pixels: [UInt8]) -> Bool {
        guard x >= 0, y >= 0, x < width, y < height else { return false }
        return pixels[(y * width + x) * 4 + 3] > 0
    }
}

/// Reads pixels back from a generated image for tests and coverage checks.
enum CityArtPixels {
    static func opaqueCount(_ image: UIImage) -> Int {
        guard let cg = image.cgImage else { return 0 }
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return 0 }
        var count = 0
        for i in stride(from: 3, to: data.count, by: 4) where data[i] > 0 { count += 1 }
        return count
    }

    /// Straight (non-premultiplied is not needed; drawings are opaque) RGBA copy of a canvas.
    static func buffer(of canvas: PixelCanvas) -> [UInt8]? {
        guard let image = canvas.image(), let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? data : nil
    }

    static func put(_ pixels: inout [UInt8], width: Int, x: Int, y: Int, color: RGBA) {
        let height = pixels.count / 4 / width
        guard x >= 0, y >= 0, x < width, y < height else { return }
        let i = (y * width + x) * 4
        pixels[i] = color.r; pixels[i + 1] = color.g; pixels[i + 2] = color.b; pixels[i + 3] = color.a
    }

    private static func rgba(_ pixels: [UInt8], width: Int, _ x: Int, _ y: Int) -> (Int, Int, Int, Int) {
        let i = (y * width + x) * 4
        return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]), Int(pixels[i + 3]))
    }

    private static func differs(_ a: (Int, Int, Int, Int), _ b: (Int, Int, Int, Int)) -> Bool {
        abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2) > 48
    }

    /// Darkens the pixel on the right or below side of a material boundary, so overlapping
    /// shapes of similar value still separate. Only opaque pixels are touched.
    static func formLines(_ pixels: inout [UInt8], width: Int, height: Int) {
        let source = pixels
        for y in 0..<height {
            for x in 0..<width {
                let me = rgba(source, width: width, x, y)
                guard me.3 > 200 else { continue }
                var edge = false
                if x > 0 {
                    let left = rgba(source, width: width, x - 1, y)
                    if left.3 > 200 && differs(left, me) && (left.0 + left.1 + left.2) > (me.0 + me.1 + me.2) { edge = true }
                }
                if y > 0 {
                    let up = rgba(source, width: width, x, y - 1)
                    if up.3 > 200 && differs(up, me) && (up.0 + up.1 + up.2) > (me.0 + me.1 + me.2) { edge = true }
                }
                if edge {
                    let i = (y * width + x) * 4
                    pixels[i] = UInt8(me.0 * 72 / 100)
                    pixels[i + 1] = UInt8(me.1 * 72 / 100)
                    pixels[i + 2] = UInt8(me.2 * 72 / 100)
                }
            }
        }
    }

    /// Upper-left light: pixels whose top or left neighbour is transparent get a highlight,
    /// pixels whose bottom or right neighbour is transparent get a shadow.
    static func shade(_ pixels: inout [UInt8], width: Int, height: Int) {
        let source = pixels
        func clear(_ x: Int, _ y: Int) -> Bool {
            guard x >= 0, y >= 0, x < width, y < height else { return true }
            return source[(y * width + x) * 4 + 3] < 128
        }
        for y in 0..<height {
            for x in 0..<width {
                let me = rgba(source, width: width, x, y)
                guard me.3 > 200 else { continue }
                let i = (y * width + x) * 4
                if clear(x, y - 1) || clear(x - 1, y) {
                    pixels[i] = UInt8(min(255, me.0 + (255 - me.0) * 28 / 100))
                    pixels[i + 1] = UInt8(min(255, me.1 + (255 - me.1) * 28 / 100))
                    pixels[i + 2] = UInt8(min(255, me.2 + (255 - me.2) * 28 / 100))
                } else if clear(x, y + 1) || clear(x + 1, y) {
                    pixels[i] = UInt8(me.0 * 70 / 100)
                    pixels[i + 1] = UInt8(me.1 * 70 / 100)
                    pixels[i + 2] = UInt8(me.2 * 70 / 100)
                }
            }
        }
    }

    /// Paints `ink` on every transparent pixel that touches an opaque one (4-neighbourhood).
    static func outline(_ pixels: inout [UInt8], width: Int, height: Int, ink: RGBA) {
        let source = pixels
        func opaque(_ x: Int, _ y: Int) -> Bool {
            guard x >= 0, y >= 0, x < width, y < height else { return false }
            return source[(y * width + x) * 4 + 3] > 0
        }
        for y in 0..<height {
            for x in 0..<width where !opaque(x, y) {
                if opaque(x - 1, y) || opaque(x + 1, y) || opaque(x, y - 1) || opaque(x, y + 1) {
                    put(&pixels, width: width, x: x, y: y, color: ink)
                }
            }
        }
    }

    static func image(_ pixels: [UInt8], width: Int, height: Int) -> UIImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            return nil
        }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }
}

/// SplitMix64 stream for art placement. Separate from the level RNG.
struct CityArtRNG {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(_ range: Range<Int>) -> Int {
        guard !range.isEmpty else { return range.lowerBound }
        return range.lowerBound + Int(next() % UInt64(range.count))
    }

    mutating func chance(_ p: Double) -> Bool {
        Double(next() >> 11) / Double(1 << 53) < p
    }
}
