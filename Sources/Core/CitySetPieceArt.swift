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
        // Cars nose to tail; their roofs are the run surface, so the roof line stays flat and bright.
        c.fillRect(0, 0, c.width, c.height, p.dark)
        // Road below.
        c.fillRect(0, 50, c.width, c.height - 50, p.wallDark)
        for x in stride(from: 4, to: c.width, by: 16) { c.hLine(x, 57, 8, p.trim) }
        var x = 0
        while x < c.width {
            let w: Int
            let body: RGBA
            let roofInset: Int
            switch city {
            case .losAngeles:
                w = 44
                body = rng.chance(0.5) ? p.accent : p.wall
                roofInset = 12
            case .beijing:
                // Taxi: body with a bright roof sign.
                w = 40
                body = p.accent
                roofInset = 10
            default:
                // Bangkok: tuk-tuk with a canopy, alternating with sedans.
                w = rng.chance(0.5) ? 30 : 40
                body = w == 30 ? p.accent : p.wall
                roofInset = w == 30 ? 3 : 10
            }
            let right = min(c.width, x + w)
            let width = right - x
            guard width > roofInset * 2 + 2 else { break }
            // Lower body.
            c.fillRect(x + 1, 14, width - 2, 32, body)
            // Cabin roof, the surface the runner lands on.
            c.fillRect(x + roofInset, 0, width - roofInset * 2, 14, body)
            c.hLine(x + roofInset, 0, width - roofInset * 2, p.light)
            c.hLine(x + roofInset, 1, width - roofInset * 2, p.glow)
            // Windshield and rear glass.
            if roofInset > 4 {
                c.fillRect(x + 3, 6, roofInset - 4, 8, p.light)
                c.fillRect(x + width - roofInset + 1, 6, roofInset - 4, 8, p.light)
            }
            if city == .beijing {
                c.fillRect(x + width / 2 - 5, 0, 10, 3, p.glow)
            }
            if city == .bangkok && w == 30 {
                c.hLine(x + 2, 4, width - 4, p.trim)
            }
            // Wheels.
            c.fillCircle(x + 8, 46, 5, p.ink)
            c.fillCircle(x + width - 9, 46, 5, p.ink)
            c.fillCircle(x + 8, 46, 2, p.trim)
            c.fillCircle(x + width - 9, 46, 2, p.trim)
            x = right + 2
        }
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
        // Two deck stubs with a gap. The broken ends are jagged and the gap is dark: do not run straight.
        let gapStart = 62 + rng.int(0..<8)
        let gapEnd = gapStart + 30 + rng.int(0..<6)
        c.fillRect(0, 0, gapStart, c.height, p.wall)
        c.fillRect(gapEnd, 0, c.width - gapEnd, c.height, p.wall)
        c.fillRect(gapStart, 0, gapEnd - gapStart, c.height, RGBA.rgb(10, 12, 18))
        // Jagged breaks.
        for i in 0..<6 {
            let y = i * 10
            let bite = rng.int(0..<5)
            c.fillRect(gapStart - bite, y, bite, 10, RGBA.rgb(10, 12, 18))
            let bite2 = rng.int(0..<5)
            c.fillRect(gapEnd, y + 4, bite2, 10, RGBA.rgb(10, 12, 18))
        }
        c.hLine(0, 0, gapStart, p.light)
        c.hLine(gapEnd, 0, c.width - gapEnd, p.light)
        c.hLine(0, 1, gapStart, p.trim)
        c.hLine(gapEnd, 1, c.width - gapEnd, p.trim)
        // Exposed rebar and a hanging cable at the break.
        for y in stride(from: 6, to: 30, by: 7) {
            c.hLine(gapStart - 2, y, 6, p.trim)
            c.hLine(gapEnd - 4, y + 3, 6, p.trim)
        }
        c.line(gapStart, 2, gapStart + 10, 26, p.ink)
        c.line(gapEnd, 2, gapEnd - 8, 30, p.ink)

        switch city {
        case .newYork:
            // Suspension cables sweeping down to the deck on both sides.
            for x in stride(from: 4, to: gapStart - 4, by: 10) { c.line(x, 0, x + 4, 18, p.accent) }
            for x in stride(from: gapEnd + 4, to: c.width - 4, by: 10) { c.line(x, 0, x - 4, 18, p.accent) }
            c.fillRect(20, 2, 6, 40, p.wallDark)
        case .losAngeles:
            // Freeway: lane dashes and a concrete median.
            for x in stride(from: 6, to: gapStart - 10, by: 14) { c.hLine(x, 20, 7, p.light) }
            for x in stride(from: gapEnd + 6, to: c.width - 8, by: 14) { c.hLine(x, 20, 7, p.light) }
            c.hLine(0, 34, gapStart, p.trim)
            c.hLine(gapEnd, 34, c.width - gapEnd, p.trim)
        case .sanFrancisco:
            // International-orange towers and suspender lines.
            c.fillRect(24, 0, 7, c.height, p.accent)
            c.fillRect(c.width - 32, 0, 7, c.height, p.accent)
            c.hLine(24, 14, 7, p.dark)
            c.hLine(c.width - 32, 14, 7, p.dark)
        case .barcelona:
            // Stone arch stubs under each side.
            c.strokeArcTop(cx: 30, cy: c.height, radius: 26, color: p.trim)
            c.strokeArcTop(cx: c.width - 30, cy: c.height, radius: 26, color: p.trim)
        case .bangkok:
            // Footbridge with a striped rail.
            for x in stride(from: 0, to: gapStart, by: 8) { c.fillRect(x, 4, 4, 4, x / 8 % 2 == 0 ? p.accent : p.light) }
            for x in stride(from: gapEnd, to: c.width, by: 8) { c.fillRect(x, 4, 4, 4, x / 8 % 2 == 0 ? p.accent : p.light) }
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
        // The surface drops from the top-left to the bottom-right in wide steps, like a hill street.
        // Below the surface is the street mass; above it is open sky (transparent).
        let steps = 8
        let stepW = c.width / steps
        let drop = (c.height - 24) / steps
        for s in 0..<steps {
            let x = s * stepW
            let y = 8 + s * drop
            c.fillRect(x, y, stepW, c.height - y, p.wall)
            // Bright lip and a curb stripe so the slope direction is readable.
            c.hLine(x, y, stepW, p.light)
            c.hLine(x, y + 1, stepW, p.trim)
            c.vLine(x, y, drop, p.ink)
            // Garage doors and bay windows stepping down with the street.
            let lit = rng.chance(0.5)
            c.fillRect(x + 6, y + 6, 10, 8, lit ? p.light : p.dark)
            c.strokeRect(x + 6, y + 6, 10, 8, p.trim)
            if s % 2 == 0 {
                c.fillRect(x + 4, y + 18, stepW - 8, 3, p.accent)
            }
        }
        // Cable-car rails running down the hill, drawn just above the surface line.
        for s in 0..<(steps - 1) {
            let x0 = s * stepW
            let y0 = 6 + s * drop
            c.line(x0, y0, x0 + stepW, y0 + drop, p.ink)
            c.line(x0, y0 + 2, x0 + stepW, y0 + drop + 2, p.ink)
        }
        // Downhill chevrons floating above the slope: a direction cue, not text.
        for i in 0..<3 {
            let cx = 30 + i * 46
            let cy = 2 + i * drop + 6
            c.line(cx, cy, cx + 5, cy + 4, p.glow)
            c.line(cx + 5, cy + 4, cx, cy + 8, p.glow)
            c.line(cx + 4, cy, cx + 9, cy + 4, p.glow)
            c.line(cx + 9, cy + 4, cx + 4, cy + 8, p.glow)
        }
        c.hLine(0, c.height - 1, c.width, p.ink)
    }

    // MARK: Stairs

    private static func drawStairs(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A staircase climbing from the bottom-left to the top-right. Each tread is a bright lip.
        let steps = 10
        let stepW = c.width / steps
        let rise = (c.height - 12) / steps
        for s in 0..<steps {
            let x = s * stepW
            let y = c.height - 8 - s * rise
            c.fillRect(x, y, c.width - x, c.height - y, p.wall)
            c.hLine(x, y, stepW, p.light)
            c.hLine(x, y + 1, stepW, p.trim)
            c.vLine(x, y, rise, p.ink)
            if city == .barcelona {
                // Mosaic riser tiles.
                for tx in stride(from: x + 1, to: x + stepW - 1, by: 3) {
                    c.set(tx, y + 3, (tx / 3 + s) % 2 == 0 ? p.accent : p.glow)
                }
            }
        }
        // Handrail following the stair.
        for s in 0..<(steps - 1) {
            let x0 = s * stepW
            let y0 = c.height - 22 - s * rise
            c.line(x0, y0, x0 + stepW, y0 - rise, p.ink)
            c.vLine(x0 + 2, y0, 12, p.ink)
        }
        if city == .sanFrancisco {
            // Garden beds beside the Filbert-style steps.
            for s in stride(from: 1, to: steps, by: 3) {
                let x = s * stepW + 4
                let y = c.height - 8 - s * rise
                c.fillRect(x, y - 4, 6, 4, p.accent)
                _ = rng.chance(0.5)
            }
        }
    }

    // MARK: Corridor

    private static func drawCorridor(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // A long enclosed hall: ceiling band, repeating lights and pillars that shrink toward a
        // vanishing point on the right, and a floor. The repetition tells the runner it is long.
        c.fillRect(0, 0, c.width, c.height, p.wallDark)
        // Ceiling.
        c.fillRect(0, 0, c.width, 12, p.wall)
        c.hLine(0, 12, c.width, p.ink)
        c.hLine(0, 11, c.width, p.trim)
        // Floor.
        c.fillRect(0, c.height - 12, c.width, 12, p.wall)
        c.hLine(0, c.height - 12, c.width, p.light)
        c.hLine(0, c.height - 11, c.width, p.trim)

        // Perspective lines from the corners toward the vanishing point.
        let vx = c.width - 18
        let vy = c.height / 2
        c.line(0, 13, vx, vy - 6, p.trim)
        c.line(0, c.height - 13, vx, vy + 6, p.trim)
        // Exit glow at the far end.
        c.fillRect(vx - 4, vy - 8, 10, 16, p.glow)

        var x = 6
        var spacing = 30
        var shrink = 0
        while x < vx - 16 {
            let top = 13 + shrink
            let bottom = c.height - 13 - shrink
            // Pillars on both walls.
            c.vLine(x, top, bottom - top, p.trim)
            c.vLine(x + 1, top, bottom - top, p.wall)
            // Ceiling light.
            c.fillRect(x + 6, 4 + shrink / 2, max(4, 12 - shrink), 3, rng.chance(0.85) ? p.glow : p.dark)
            switch city {
            case .tokyo:
                // Fare-gate paddles and a lit sign band, no lettering.
                c.fillRect(x + 8, bottom - 10, 8, 10, p.accent)
                c.fillRect(x + 10, bottom - 8, 4, 3, p.glow)
                c.fillRect(x + 4, top + 3, 14, 4, p.accent)
            case .london:
                // Roundel-like ring on the wall and cream tile.
                c.strokeCircle(x + 12, (top + bottom) / 2, max(3, 7 - shrink / 2), p.accent)
                c.hLine(x + 6, (top + bottom) / 2, 12, p.light)
            case .beijing:
                // Low door frames: a lintel the runner slides under.
                c.fillRect(x + 4, top + 8, 18, 3, p.accent)
                c.vLine(x + 4, top + 8, bottom - top - 8, p.accent)
                c.vLine(x + 21, top + 8, bottom - top - 8, p.accent)
            case .shanghai:
                // Glass curtain wall mullions.
                c.vLine(x + 10, top, bottom - top, RGBA.rgb(Int(p.light.r), Int(p.light.g), Int(p.light.b), 140))
                c.hLine(x, (top + bottom) / 2, spacing, RGBA.rgb(Int(p.light.r), Int(p.light.g), Int(p.light.b), 140))
            case .bangkok:
                // Market awning stripes overhead.
                for sx in stride(from: x + 2, to: x + spacing - 2, by: 6) {
                    c.fillRect(sx, top, 3, 4, sx / 6 % 2 == 0 ? p.accent : p.light)
                }
            default:
                c.fillRect(x + 6, top + 4, 10, 8, p.dark)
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
        // Shanghai ferry: white hull, green deck house, a funnel, and a bow at the right.
        let x = 6
        let w = c.width - 12
        drawDeck(c, x: x, width: w, hull: p.wall, p: p)
        c.fillRect(x, waterlineRow - 2, w, 4, p.accent)
        // Deck house.
        c.fillRect(x + 24, deckRow - 18, w - 60, 18, p.light)
        c.hLine(x + 24, deckRow - 18, w - 60, p.trim)
        for wx in stride(from: x + 30, to: x + w - 44, by: 12) {
            c.fillRect(wx, deckRow - 14, 7, 8, rng.chance(0.6) ? p.glow : p.dark)
        }
        // Funnel.
        c.fillRect(x + w - 52, deckRow - 30, 10, 12, p.accent)
        c.fillRect(x + w - 52, deckRow - 30, 10, 3, p.ink)
        // Bow.
        for i in 0..<8 { c.fillRect(x + w, deckRow + i, 8 - i, 1, p.wall) }
        // Mooring posts at both ends of the canvas so the boat reads as docked, not floating free.
        c.fillRect(0, deckRow - 6, 4, 20, p.dark)
        c.fillRect(c.width - 4, deckRow - 6, 4, 20, p.dark)
    }

    private static func drawPontoon(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Barcelona harbour pontoon: plank deck on black floats, cleats, and a rope rail.
        drawDeck(c, x: 0, width: c.width, hull: p.trim, p: p)
        for x in stride(from: 0, to: c.width, by: 8) { c.vLine(x, deckRow + 2, waterlineRow - deckRow, p.wallDark) }
        // Floats.
        for x in stride(from: 6, to: c.width - 10, by: 28) {
            c.fillRect(x, waterlineRow - 4, 18, 8, p.ink)
        }
        // Cleats and posts.
        for x in stride(from: 10, to: c.width - 6, by: 36) {
            let cx = x + rng.int(-2..<3)
            c.fillRect(cx, deckRow - 8, 3, 8, p.ink)
            c.hLine(cx - 2, deckRow - 6, 7, p.ink)
        }
        // Rope rail.
        c.hLine(0, deckRow - 6, c.width, p.light)
    }

    private static func drawCanalBoat(p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        // Bangkok canal boat: long narrow hull, raised pointed bow and stern, striped canopy.
        let x = 4
        let w = c.width - 8
        drawDeck(c, x: x + 10, width: w - 20, hull: p.wallDark, p: p)
        // Raised ends.
        for i in 0..<10 {
            c.fillRect(x + i, deckRow - 6 + i / 2, 1, waterlineRow - deckRow + 6 - i / 2, p.wallDark)
            c.fillRect(x + w - 1 - i, deckRow - 6 + i / 2, 1, waterlineRow - deckRow + 6 - i / 2, p.wallDark)
        }
        c.hLine(x, deckRow - 6, 4, p.accent)
        c.hLine(x + w - 4, deckRow - 6, 4, p.accent)
        // Hull stripe.
        c.fillRect(x + 10, waterlineRow - 3, w - 20, 3, p.accent)
        // Canopy on poles.
        c.fillRect(x + 40, deckRow - 22, w - 90, 4, p.accent)
        for sx in stride(from: x + 40, to: x + w - 50, by: 8) {
            c.fillRect(sx, deckRow - 22, 4, 4, p.light)
        }
        c.vLine(x + 44, deckRow - 18, 18, p.trim)
        c.vLine(x + w - 54, deckRow - 18, 18, p.trim)
        _ = rng.chance(0.5)
        // Passengers as small dark heads under the canopy.
        for sx in stride(from: x + 50, to: x + w - 60, by: 12) {
            c.fillRect(sx, deckRow - 8, 4, 8, p.ink)
        }
    }

    /// Fail water: dark, choppy, with foam and a hard bright danger line at the surface.
    /// No ladders, no still reflection, no light turquoise: nothing that says "safe to enter".
    private static func drawFailWater(city: GameCity, p: CityArtPalette, c: PixelCanvas, rng: inout CityArtRNG) {
        let top = waterlineRow
        let deep: RGBA
        let mid: RGBA
        switch city {
        case .bangkok:
            // Canal: murky green-brown.
            deep = RGBA.rgb(22, 34, 28)
            mid = RGBA.rgb(44, 62, 46)
        case .barcelona:
            // Harbour: dark slate blue.
            deep = RGBA.rgb(12, 24, 44)
            mid = RGBA.rgb(26, 48, 78)
        default:
            // River: dark brown-grey.
            deep = RGBA.rgb(24, 28, 34)
            mid = RGBA.rgb(46, 54, 62)
        }
        c.fillRect(0, top, c.width, c.height - top, deep)
        // Choppy bands that get darker with depth.
        var y = top + 3
        var band = 0
        while y < c.height {
            var x = rng.int(0..<6)
            while x < c.width {
                let len = 5 + rng.int(0..<8)
                c.hLine(x, y, len, band % 2 == 0 ? mid : deep)
                if band < 2 && rng.chance(0.35) { c.hLine(x, y - 1, len / 2, RGBA.rgb(150, 160, 170)) }
                x += len + 3 + rng.int(0..<5)
            }
            y += 4
            band += 1
        }
        // Whitecaps: short broken crests.
        for _ in 0..<10 {
            let x = rng.int(0..<c.width - 8)
            let yy = top + 5 + rng.int(0..<max(1, c.height - top - 10))
            c.line(x, yy, x + 3, yy - 2, RGBA.rgb(190, 196, 204))
            c.line(x + 3, yy - 2, x + 7, yy, RGBA.rgb(190, 196, 204))
        }
        // Danger line: bright hazard stripe right at the surface, broken by foam.
        for x in stride(from: 0, to: c.width, by: 6) {
            c.hLine(x, top, 3, RGBA.rgb(236, 92, 64))
            c.hLine(x + 3, top, 3, RGBA.rgb(250, 214, 96))
        }
        c.hLine(0, top + 1, c.width, RGBA.rgb(8, 10, 14))
        // Downward chevrons under the surface: the water pulls down.
        for x in stride(from: 12, to: c.width - 8, by: 34) {
            let cy = c.height - 12 + rng.int(-2..<3)
            c.line(x, cy, x + 4, cy + 4, RGBA.rgb(236, 92, 64))
            c.line(x + 4, cy + 4, x + 8, cy, RGBA.rgb(236, 92, 64))
        }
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
