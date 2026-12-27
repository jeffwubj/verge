import CoreGraphics
import Foundation
import UIKit

// MARK: - Characters

/// The two iconic figures each city can field. Silhouettes only; no names are drawn.
public enum CityCharacter: String, CaseIterable, Sendable {
    case ladyLiberty
    case giantApe
    case filmStar
    case coyote
    case seaLion
    case gripman
    case tallHero
    case broadRival
    case royalGuard
    case ravenKeeper
    case mosaicDragon
    case casteller
    case giantPanda
    case hutongLocal
    case qipaoSilhouette
    case dockWorker
    case elephant
    case tukTukDriver

    public var city: GameCity {
        switch self {
        case .ladyLiberty, .giantApe: return .newYork
        case .filmStar, .coyote: return .losAngeles
        case .seaLion, .gripman: return .sanFrancisco
        case .tallHero, .broadRival: return .tokyo
        case .royalGuard, .ravenKeeper: return .london
        case .mosaicDragon, .casteller: return .barcelona
        case .giantPanda, .hutongLocal: return .beijing
        case .qipaoSilhouette, .dockWorker: return .shanghai
        case .elephant, .tukTukDriver: return .bangkok
        }
    }

    /// The two characters for `city`, in catalog order.
    public static func characters(for city: GameCity) -> [CityCharacter] {
        allCases.filter { $0.city == city }
    }

    /// How this figure's attack reaches the runner. The pose art matches the kind.
    public var attack: CityCharacterAttack {
        switch self {
        case .ladyLiberty, .gripman, .tallHero, .royalGuard, .hutongLocal, .qipaoSilhouette, .tukTukDriver:
            // Something held out level with a standing runner: slide under it.
            return .heldAtStandingHeight
        case .giantApe, .coyote, .seaLion, .ravenKeeper, .mosaicDragon, .giantPanda, .elephant:
            // A limb or body swept low across the roof: jump it.
            return .lowSweepOrBodyBlock
        case .filmStar, .broadRival, .casteller, .dockWorker:
            // A mark lands on the roof ahead: leave the marked spot.
            return .markOnRoof
        }
    }
}

/// The three attack shapes the character art is drawn for.
public enum CityCharacterAttack: String, CaseIterable, Sendable {
    case heldAtStandingHeight
    case lowSweepOrBodyBlock
    case markOnRoof
}

/// The two frames every character is drawn in.
public enum CityCharacterPose: String, CaseIterable, Sendable {
    /// Wind-up. Shown during the warning window, before the attack lands.
    case telegraph
    /// The attack itself, extended toward the runner (who approaches from the left).
    case attack
}

// MARK: - Generator

/// Deterministic pixel art for the city characters.
///
/// A later change asks for a texture with `image(character:pose:seed:)` and swaps `telegraph`
/// for `attack` when the encounter moves from its warning window to its strike. Canvas is 96x128
/// at scale 1; feet sit on the bottom row. Every figure faces left, toward the oncoming runner.
///
/// Scale: the runner stands 18 points tall, so a character is a giant. Held attacks land in the
/// band 12 to 28 points above the roof (rows 100 to 115), low sweeps in the bottom 14 points
/// (rows 114 to 127), and marks on the roof itself (rows 118 to 127). Attack poses put the
/// striking part inside the band its hazard occupies, so the picture and the collision agree.
///
/// Readability rules: flat base colours are drawn first, then a volume pass shades each shape
/// from the upper left, a form line separates materials, and a one-pixel ink outline wraps the
/// silhouette. Faces, highlights and small details are stamped last so they stay crisp.
public enum CityCharacterArt {
    public static let canvas = CGSize(width: 96, height: 128)
    /// Row a standing runner's head reaches, measured up from the feet. Held attacks sit here.
    public static let standingHeightRow = 128 - 18

    public static func image(character: CityCharacter, pose: CityCharacterPose, seed: UInt64) -> UIImage {
        let c = PixelCanvas(width: Int(canvas.width), height: Int(canvas.height))
        var rng = CityArtRNG(seed: seed ^ salt(character) ^ (pose == .attack ? 0xA77A_C4 : 0x7E1E_6A))
        let pen = CharacterPen(canvas: c)
        let palette = CityArtPalette.palette(for: character.city)
        // Seeded idle bob, never more than one pixel, so repeats are not pixel-identical across seeds
        // but the silhouette stays put.
        pen.bob = rng.int(0..<2)
        draw(character, pose: pose, pen: pen, palette: palette, rng: &rng)
        // Outline and detail are stamped onto the rendered pixels, then wrapped back into an image.
        guard let flat = CityArtPixels.buffer(of: c) else { return c.image() ?? UIImage() }
        var pixels = flat
        // Volume pass shared by every figure: light from the upper left, so each shape's top and left
        // edges lift and its bottom and right edges fall into shade, with a dithered mid tone.
        CityArtPixels.volume(&pixels, width: c.width, height: c.height)
        // A one-pixel form line where two different materials meet, so limbs read against the body.
        CityArtPixels.formLines(&pixels, width: c.width, height: c.height)
        CityArtPixels.outline(&pixels, width: c.width, height: c.height, ink: palette.ink)
        drawDetail(character, pose: pose, into: &pixels, width: c.width, palette: palette, bob: pen.bob)
        drawActionEffects(character, pose: pose, into: &pixels, width: c.width, palette: palette, bob: pen.bob)
        return CityArtPixels.image(pixels, width: c.width, height: c.height) ?? UIImage()
    }

    public static func opaquePixelCount(_ image: UIImage) -> Int {
        CityArtPixels.opaqueCount(image)
    }

    private static func salt(_ character: CityCharacter) -> UInt64 {
        UInt64(CityCharacter.allCases.firstIndex(of: character) ?? 0) &+ 1 &* 0x94D0_49BB_1331_11EB
    }

    // MARK: Dispatch

    private static func draw(_ ch: CityCharacter, pose: CityCharacterPose, pen: CharacterPen, palette p: CityArtPalette, rng: inout CityArtRNG) {
        let striking = pose == .attack
        switch ch {
        case .ladyLiberty: drawLadyLiberty(striking: striking, pen: pen, p: p)
        case .giantApe: drawGiantApe(striking: striking, pen: pen, p: p)
        case .filmStar: drawFilmStar(striking: striking, pen: pen, p: p)
        case .coyote: drawCoyote(striking: striking, pen: pen, p: p)
        case .seaLion: drawSeaLion(striking: striking, pen: pen, p: p)
        case .gripman: drawGripman(striking: striking, pen: pen, p: p)
        case .tallHero: drawTallHero(striking: striking, pen: pen, p: p)
        case .broadRival: drawBroadRival(striking: striking, pen: pen, p: p)
        case .royalGuard: drawRoyalGuard(striking: striking, pen: pen, p: p)
        case .ravenKeeper: drawRavenKeeper(striking: striking, pen: pen, p: p)
        case .mosaicDragon: drawMosaicDragon(striking: striking, pen: pen, p: p, rng: &rng)
        case .casteller: drawCasteller(striking: striking, pen: pen, p: p)
        case .giantPanda: drawPanda(striking: striking, pen: pen, p: p)
        case .hutongLocal: drawHutongLocal(striking: striking, pen: pen, p: p)
        case .qipaoSilhouette: drawQipao(striking: striking, pen: pen, p: p)
        case .dockWorker: drawDockWorker(striking: striking, pen: pen, p: p)
        case .elephant: drawElephant(striking: striking, pen: pen, p: p)
        case .tukTukDriver: drawTukTukDriver(striking: striking, pen: pen, p: p)
        }
    }

    // MARK: Detail
    //
    // Faces, highlights and fine lines are stamped after the outline so they stay crisp, at
    // positions that follow each pose. The star silhouette has no face.

    struct Stamp {
        var pixels: [UInt8]
        let width: Int

        mutating func put(_ x: Int, _ y: Int, _ color: RGBA) {
            CityArtPixels.put(&pixels, width: width, x: x, y: y, color: color)
        }
        mutating func hLine(_ x: Int, _ y: Int, _ w: Int, _ color: RGBA) {
            for px in x..<(x + w) { put(px, y, color) }
        }
        mutating func vLine(_ x: Int, _ y: Int, _ h: Int, _ color: RGBA) {
            for py in y..<(y + h) { put(x, py, color) }
        }
        mutating func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
            for py in y..<(y + h) { hLine(x, py, w, color) }
        }
        mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ color: RGBA) {
            var x = x0, y = y0
            let dx = abs(x1 - x0), dy = -abs(y1 - y0)
            let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
            var err = dx + dy
            while true {
                put(x, y, color)
                if x == x1 && y == y1 { break }
                let e2 = 2 * err
                if e2 >= dy { err += dy; x += sx }
                if e2 <= dx { err += dx; y += sy }
            }
        }

        /// An eye looking toward the runner (left): white with a dark pupil on its left edge,
        /// and a short brow above. Angry brows drop toward the runner on the attack frame.
        mutating func eye(_ x: Int, _ y: Int, w: Int = 3, h: Int = 3, ink: RGBA, angry: Bool) {
            block(x, y, w, h, .hex(0xFFFFFF))
            block(x, y, 1, h, ink)
            if angry {
                line(x - 1, y - 3, x + w, y - 1, ink)
            } else {
                hLine(x - 1, y - 2, w + 1, ink)
            }
        }

        /// A pair of eyes.
        mutating func eyes(_ x1: Int, _ x2: Int, _ y: Int, w: Int = 3, h: Int = 3, ink: RGBA, angry: Bool) {
            eye(x1, y, w: w, h: h, ink: ink, angry: angry)
            eye(x2, y, w: w, h: h, ink: ink, angry: angry)
        }
    }

    private static func drawDetail(_ ch: CityCharacter, pose: CityCharacterPose, into pixels: inout [UInt8], width: Int, palette p: CityArtPalette, bob b: Int) {
        var s = Stamp(pixels: pixels, width: width)
        let ink = p.ink
        let striking = pose == .attack
        switch ch {
        case .ladyLiberty:
            // Face under the crown band, hair falling beside it, and robe folds that follow the flare.
            s.block(42, 27 + b, 14, 3, .hex(0x3A2A24))
            s.block(40, 30 + b, 3, 12, .hex(0x3A2A24))
            s.block(55, 30 + b, 3, 12, .hex(0x3A2A24))
            s.eyes(43, 50, 31 + b, ink: ink, angry: striking)
            s.hLine(47, 39 + b, 4, .hex(0x6E4A3A))
            for x in [36, 44, 52, 60] {
                s.vLine(x, 78 + b, 44, .hex(0x3E7563))
                s.vLine(x + 1, 80 + b, 42, .hex(0x7FB8A2))
            }
            // Tablet lines.
            for y in stride(from: 50, to: 64, by: 4) { s.hLine(64, y + b, 9, .hex(0x8A7440)) }
            // Pedestal courses.
            s.hLine(22, 124, 52, .hex(0x6E675E))
            for x in stride(from: 28, to: 72, by: 10) { s.vLine(x, 121, 3, .hex(0x6E675E)) }
            if striking {
                // Torch handle bands and the inner flame licking up.
                s.vLine(6, 101, 10, .hex(0x5A4224))
                s.vLine(10, 101, 10, .hex(0x5A4224))
            }
        case .giantApe:
            s.eyes(36, 47, 40 + b, ink: ink, angry: true)
            // Heavy brow shadow, nostrils, and a grim mouth.
            s.hLine(32, 37 + b, 26, .hex(0x2A201C))
            s.put(40, 48 + b, ink); s.put(44, 48 + b, ink)
            s.hLine(38, 52 + b, 9, ink)
            // Chest fur tufts.
            for (x, y) in [(40, 72), (52, 76), (45, 82), (50, 86)] { s.put(x, y + b, .hex(0x8A7064)) }
            if striking {
                s.hLine(2, 118, 6, .hex(0x2A201C)) // knuckles on the roof
            } else {
                for x in [10, 14, 76, 80] { s.vLine(x, 9 + b, 4, .hex(0x2A201C)) }
            }
        case .filmStar:
            // Sunglasses hide the eyes: a glint on each lens, lips, and a beauty mark.
            s.put(42, 28 + b, .hex(0xFFFFFF)); s.put(49, 28 + b, .hex(0xFFFFFF))
            s.hLine(44, 34 + b, 4, .hex(0xB8304A))
            s.put(50, 33 + b, ink)
            // Hat band and brim edge, hair under the brim.
            s.hLine(36, 20 + b, 24, .hex(0x2A2030))
            s.block(55, 24 + b, 4, 8, .hex(0xE8C060))
            // Gown folds and a slit.
            for x in [40, 47, 54] { s.vLine(x, 84, 36, .hex(0x8A1C3A)) }
            s.vLine(46, 104, 18, .hex(0xF0C8A0))
            // Necklace.
            for x in stride(from: 42, to: 54, by: 2) { s.put(x, 42 + b + abs(x - 48) / 3, .hex(0xFFF4C0)) }
            if striking {
                // Flash rays from the bulb.
                s.line(10, 34, 4, 30, .hex(0xFFFBE0))
                s.line(10, 38, 2, 38, .hex(0xFFFBE0))
                s.line(14, 30, 12, 24, .hex(0xFFFBE0))
            }
        case .coyote:
            if striking {
                s.eye(14, 103, w: 3, h: 3, ink: ink, angry: true)
                s.block(3, 108, 3, 2, ink) // nose
                s.hLine(4, 112, 8, ink) // jaw
                for x in stride(from: 28, to: 70, by: 6) { s.vLine(x, 100, 3, .hex(0x6E5E48)) }
            } else {
                s.eye(37, 58 + b, w: 3, h: 3, ink: ink, angry: true)
                s.block(27, 62 + b, 3, 2, ink) // nose
                s.hLine(28, 66 + b, 7, ink)
                // Inner ears.
                s.vLine(37, 40 + b, 6, .hex(0xC8A890))
                s.vLine(47, 38 + b, 6, .hex(0xC8A890))
                for x in stride(from: 46, to: 68, by: 5) { s.vLine(x, 80 + b, 4, .hex(0x6E5E48)) }
                s.vLine(72, 92, 20, .hex(0x5A4A38)) // tail core
            }
        case .seaLion:
            if striking {
                s.eyes(11, 18, 99, w: 3, h: 3, ink: ink, angry: true)
                s.block(5, 104, 3, 2, ink) // nose
                for y in [102, 106] { s.hLine(0, y, 6, .hex(0xE8E0D0)) } // whiskers
                // Wet sheen along the back.
                s.hLine(30, 92, 30, .hex(0xB08A66))
                s.hLine(36, 94, 20, .hex(0x8E6A48))
            } else {
                s.eyes(43, 52, 36 + b, ink: ink, angry: false)
                s.block(45, 42 + b, 4, 2, ink) // nose
                s.hLine(38, 44 + b, 6, .hex(0xE8E0D0))
                s.hLine(52, 44 + b, 6, .hex(0xE8E0D0))
                s.vLine(48, 62 + b, 30, .hex(0xB08A66))
            }
        case .gripman:
            s.eyes(41, 48, 27 + b, ink: ink, angry: striking)
            s.vLine(45, 30 + b, 3, .hex(0xB88060))
            s.hLine(43, 35 + b, 5, .hex(0x8A5A40))
            // Cap brim shadow and buttons down the waistcoat.
            s.hLine(38, 24 + b, 20, .hex(0x1E2A3A))
            for y in stride(from: 50, to: 74, by: 6) { s.put(47, y + b, .hex(0xE0B040)) }
            s.hLine(36, 78 + b, 24, .hex(0x3A2A1A)) // belt
            // Trouser creases and boots.
            s.vLine(41, 84, 36, .hex(0x2A3040)); s.vLine(53, 84, 36, .hex(0x2A3040))
            s.block(35, 122, 11, 6, ink); s.block(50, 122, 11, 6, ink)
            if striking {
                for x in stride(from: 6, to: 36, by: 6) { s.vLine(x, 104, 6, .hex(0x6A6E78)) }
            } else {
                for y in stride(from: 14, to: 40, by: 6) { s.hLine(58, y + b, 5, .hex(0x6A6E78)) }
            }
        case .tallHero:
            s.eyes(39, 47, 26 + b, ink: ink, angry: striking)
            s.hLine(44, 33 + b, 3, .hex(0xB88060))
            // Hair strands and the coat's lit edge and buttons.
            s.line(42, 14 + b, 52, 10 + b, .hex(0xFFFFFF))
            s.line(50, 18 + b, 62, 14 + b, .hex(0xB8B4C8))
            s.vLine(37, 42 + b, 50, .hex(0x4FA6B4))
            s.vLine(47, 44 + b, 48, .hex(0x1F5A66))
            for y in stride(from: 46, to: 70, by: 6) { s.put(44, y + b, p.glow) }
            // Boot cuffs.
            s.hLine(39, 118, 8, .hex(0x3A4A60))
            s.hLine(49, 118, 8, .hex(0x3A4A60))
            if striking { s.vLine(2, 103, 6, .hex(0xFFF4C0)) } // staff tip glint
        case .broadRival:
            let crouch = striking ? 8 : 0
            s.eyes(36, 50, 36 + b + crouch, ink: ink, angry: true)
            s.hLine(33, 33 + b + crouch, 28, .hex(0x2A1C18)) // brow
            s.hLine(42, 43 + b + crouch, 10, ink) // scowl
            // Open vest edges and belt.
            s.line(40, 44 + b + crouch, 36, 96 + b + crouch, .hex(0x5A1C26))
            s.line(56, 44 + b + crouch, 60, 96 + b + crouch, .hex(0x5A1C26))
            s.hLine(20, 88 + b + crouch, 56, .hex(0x2A2430))
            s.block(45, 87 + b + crouch, 6, 4, .hex(0xE0B040))
            // Wrap lines on both forearms.
            for y in [38, 41] { s.hLine(6, y + b + crouch, 14, .hex(0xB0A898)); s.hLine(76, y + b + crouch, 14, .hex(0xB0A898)) }
            if striking {
                // Jagged shout marks inside the balloon.
                s.line(8, 110, 12, 106, .hex(0x2A2430))
                s.line(12, 106, 16, 110, .hex(0x2A2430))
                s.line(20, 110, 24, 106, .hex(0x2A2430))
                s.line(24, 106, 28, 110, .hex(0x2A2430))
            }
        case .royalGuard:
            // Bearskin shadow over the eyes, then the eyes themselves.
            s.eyes(42, 50, 37 + b, ink: ink, angry: striking)
            s.vLine(47, 40 + b, 5, .hex(0xB88060))
            s.hLine(44, 45 + b, 7, .hex(0x8A5A40))
            // Bearskin fur texture: short dark and lit strokes.
            for y in stride(from: 8, to: 32, by: 3) {
                s.vLine(38 + (y % 2), y + b, 2, .hex(0x2E2E36))
                s.vLine(52 - (y % 2), y + b, 2, .hex(0x0E0E12))
            }
            // Tunic buttons, cross belt, cuffs.
            for y in stride(from: 54, to: 68, by: 4) { s.block(47, y + b, 2, 2, .hex(0xF0D060)) }
            s.line(36, 52 + b, 58, 70 + b, .hex(0xF0F0F0))
            s.hLine(34, 84 + b, 28, .hex(0x7A161C))
            // Trouser stripe already in base; boots.
            s.block(36, 122, 12, 6, ink)
            s.block(50, 122, 12, 6, ink)
            if striking {
                s.hLine(12, 106, 20, .hex(0x6A4A2A)) // rifle stock grain
            } else {
                s.vLine(64, 20 + b, 50, .hex(0x6A4A2A))
            }
        case .ravenKeeper:
            s.eyes(42, 50, 29 + b, ink: ink, angry: striking)
            // Beard and moustache.
            s.block(41, 35 + b, 14, 5, .hex(0x6A5A4A))
            s.hLine(43, 34 + b, 10, .hex(0x5A4A3A))
            // Bonnet brim and tunic lacing.
            s.hLine(36, 20 + b, 24, .hex(0x6A1420))
            for y in stride(from: 50, to: 70, by: 5) { s.put(48, y + b, .hex(0xE0B040)) }
            s.hLine(34, 78 + b, 28, .hex(0x2A2430)) // belt
            // Hose and shoes.
            s.vLine(42, 84, 36, .hex(0x5A1420)); s.vLine(54, 84, 36, .hex(0x5A1420))
            s.block(36, 122, 11, 6, ink); s.block(50, 122, 11, 6, ink)
            if striking {
                // Raven eye and beak, wing feather lines.
                s.put(14, 108, .hex(0xFFFFFF))
                for (x, y) in [(30, 102), (36, 104), (42, 106)] { s.line(x, y, x + 4, y + 3, .hex(0x4A4A56)) }
            } else {
                s.put(18, 37 + b, .hex(0xFFFFFF))
                s.line(26, 46 + b, 32, 54 + b, .hex(0x4A4A56))
            }
        case .mosaicDragon:
            let headY = striking ? 76 : 42
            s.eyes(14, 22, headY - 6 + b, ink: ink, angry: striking)
            s.block(5, headY + 1 + b, 2, 2, ink) // nostril
            s.hLine(4, headY + 6 + b, 12, ink) // grin
            for x in stride(from: 6, to: 16, by: 3) { s.put(x, headY + 5 + b, .hex(0xFFFFFF)) } // teeth
            // Broken-tile mosaic: a grout grid over the body with alternating tile colours.
            let tiles: [RGBA] = [.hex(0xE8B23A), .hex(0xE0607A), .hex(0xF4F0E4), .hex(0x2E7C8C)]
            for gy in stride(from: 72, to: 100, by: 4) {
                for gx in stride(from: 30, to: 78, by: 4) {
                    let i = (gx / 4 * 7 + gy / 4 * 3 + Int(b)) % tiles.count
                    if (gx / 4 + gy / 4) % 2 == 0 { s.block(gx + 1, gy + 1 + b, 3, 3, tiles[i]) }
                }
            }
            // Spine ridge.
            for x in stride(from: 36, to: 76, by: 6) {
                let y = 96 - Int(18.0 * sin(Double(x - 30) / 40.0 * .pi))
                s.block(x, y - 11 + b, 3, 3, .hex(0xE8B23A))
            }
        case .casteller:
            // Faces on each tier.
            for (x, y) in [(30, 86), (58, 86), (45, 57), (45, 28)] {
                s.put(x, y + b / 2, ink); s.put(x + 4, y + b / 2, ink)
            }
            // Black sashes and the child's headband.
            for (x, y, w) in [(24, 112, 20), (52, 112, 20), (36, 80, 24)] { s.hLine(x, y, w, .hex(0x1A1A20)) }
            s.hLine(43, 33 + b, 10, .hex(0xF0F0F0))
            s.vLine(33, 116, 12, .hex(0xC8C4B8)); s.vLine(61, 116, 12, .hex(0xC8C4B8))
            if striking {
                s.line(6, 120, 14, 124, .hex(0x3A3A44))
                s.line(20, 119, 28, 123, .hex(0x3A3A44))
            }
        case .giantPanda:
            if striking {
                // Eye patches, eyes, nose and mouth on the rolled head.
                s.block(30, 92, 8, 8, .hex(0x1C1C20)); s.block(52, 92, 8, 8, .hex(0x1C1C20))
                s.block(32, 94, 3, 3, .hex(0xFFFFFF)); s.block(54, 94, 3, 3, .hex(0xFFFFFF))
                s.put(32, 95, ink); s.put(54, 95, ink)
                s.block(42, 102, 6, 3, ink)
                s.hLine(43, 106, 4, ink)
            } else {
                s.block(28, 42 + b, 9, 10, .hex(0x1C1C20)); s.block(47, 42 + b, 9, 10, .hex(0x1C1C20))
                s.block(31, 45 + b, 3, 4, .hex(0xFFFFFF)); s.block(49, 45 + b, 3, 4, .hex(0xFFFFFF))
                s.put(31, 46 + b, ink); s.put(49, 46 + b, ink)
                s.block(39, 55 + b, 6, 3, ink)
                s.vLine(42, 58 + b, 3, ink)
                s.hLine(38, 61 + b, 9, ink)
                // Chest band edge and paw pads.
                s.hLine(22, 72 + b, 40, .hex(0x3A3A40))
                for x in [26, 60] { s.block(x, 124, 6, 2, .hex(0x5A5A60)) }
            }
        case .hutongLocal:
            s.eyes(41, 49, 27 + b, ink: ink, angry: striking)
            s.vLine(45, 30 + b, 3, .hex(0xB88060))
            s.hLine(43, 35 + b, 5, .hex(0x8A5A40))
            // Cap brim, jacket quilting and frog buttons.
            s.hLine(37, 23 + b, 22, .hex(0x2A3040))
            for y in stride(from: 46, to: 78, by: 6) { s.hLine(35, y + b, 26, .hex(0x2E4468)) }
            for y in [50, 60, 70] { s.hLine(45, y + b, 6, .hex(0x1E2A40)) }
            s.vLine(42, 84, 36, .hex(0x2A2A30)); s.vLine(54, 84, 36, .hex(0x2A2A30))
            s.block(35, 122, 11, 6, .hex(0x1A1A20)); s.block(50, 122, 11, 6, .hex(0x1A1A20))
            if striking {
                for y in [110, 113] { s.hLine(2, y, 12, .hex(0x8A6A3A)); s.hLine(82, y, 12, .hex(0x8A6A3A)) }
            } else {
                for y in [62, 66] { s.hLine(15, y + b, 12, .hex(0x8A6A3A)); s.hLine(69, y + b, 12, .hex(0x8A6A3A)) }
            }
        case .qipaoSilhouette:
            s.eyes(41, 49, 27 + b, ink: ink, angry: striking)
            s.put(52, 33 + b, .hex(0xC8304A)) // lip
            s.hLine(39, 20 + b, 18, .hex(0x3A3A44)) // hair shine
            // Blossom petals and the gold piping down the dress.
            for (x, y) in [(41, 60), (52, 78), (44, 96)] {
                s.put(x, y - 1, .hex(0xF0D060)); s.put(x - 1, y, .hex(0xF0D060)); s.put(x + 1, y, .hex(0xF0D060)); s.put(x, y + 1, .hex(0xF0D060))
                s.put(x, y, .hex(0xFFF4C0))
            }
            s.line(50, 44 + b, 54, 100, .hex(0xF0D060))
            s.line(51, 44 + b, 55, 100, .hex(0x8A1C30))
            if striking {
                // Fan ribs radiating from the pivot.
                for i in stride(from: 0, to: 9, by: 2) {
                    let a = Double.pi * (0.55 + Double(i) * 0.1)
                    s.line(36, 106, 36 + Int(22 * cos(a)), 106 + Int(22 * sin(a)), .hex(0x8A5A20))
                }
            }
        case .dockWorker:
            s.eyes(42, 50, 28 + b, ink: ink, angry: striking)
            s.hLine(44, 36 + b, 5, .hex(0x8A5A40))
            // Cap brim, jacket lapels and pockets.
            s.hLine(38, 24 + b, 20, .hex(0x1A2A40))
            s.line(40, 42 + b, 48, 50 + b, .hex(0x6A90B0)); s.line(56, 42 + b, 48, 50 + b, .hex(0x6A90B0))
            s.strokeRectish(38, 58 + b, 8, 7, .hex(0x1E3450)); s.strokeRectish(50, 58 + b, 8, 7, .hex(0x1E3450))
            s.hLine(35, 78 + b, 26, .hex(0x3A2A1A))
            s.block(35, 122, 11, 6, ink); s.block(50, 122, 11, 6, ink)
            if striking {
                s.hLine(4, 112, 22, .hex(0x6A4A26)); s.hLine(4, 118, 22, .hex(0x6A4A26))
                s.vLine(14, 106, 18, .hex(0x6A4A26))
            } else {
                s.hLine(58, 24 + b, 22, .hex(0x6A4A26)); s.hLine(58, 32 + b, 22, .hex(0x6A4A26))
            }
        case .elephant:
            s.eye(28, 54 + b, w: 4, h: 4, ink: ink, angry: striking)
            // Ear folds and the jewelled head cloth.
            s.line(40, 52 + b, 36, 70 + b, .hex(0x5E5A66))
            s.line(50, 56 + b, 46, 72 + b, .hex(0x5E5A66))
            for x in stride(from: 24, to: 46, by: 4) { s.put(x, 47 + b, .hex(0xF0D060)) }
            s.put(35, 41 + b, .hex(0xFFE08A))
            // Toenails on each foot.
            for x in [36, 50, 66, 76] { s.hLine(x + 1, 124, 2, .hex(0xD8D0C0)); s.hLine(x + 5, 124, 2, .hex(0xD8D0C0)) }
            // Wrinkles on the body.
            s.line(60, 60 + b, 76, 66 + b, .hex(0x5E5A66))
            s.line(62, 90 + b, 80, 86 + b, .hex(0x5E5A66))
            if striking {
                // Trunk rings.
                for (x, y) in [(22, 80), (18, 92), (12, 104), (6, 114)] { s.vLine(x, y + b / 2, 3, .hex(0x5E5A66)) }
            } else {
                for (x, y) in [(18, 58), (14, 44), (22, 32)] { s.hLine(x, y + b, 3, .hex(0x5E5A66)) }
            }
        case .tukTukDriver:
            s.eyes(41, 49, 27 + b, ink: ink, angry: striking)
            s.hLine(43, 35 + b, 5, .hex(0x8A5A40))
            // Cap brim, shirt collar and buttons.
            s.hLine(38, 23 + b, 20, .hex(0x1A4A6A))
            s.line(41, 42 + b, 48, 48 + b, .hex(0xF8E0A0)); s.line(55, 42 + b, 48, 48 + b, .hex(0xF8E0A0))
            for y in stride(from: 52, to: 74, by: 6) { s.put(48, y + b, .hex(0xF8E0A0)) }
            s.hLine(36, 78 + b, 24, .hex(0x2A2430))
            s.block(35, 122, 11, 6, ink); s.block(50, 122, 11, 6, ink)
            if striking {
                for x in stride(from: 4, to: 44, by: 4) { s.put(x, 111, .hex(0x8A2040)) }
                s.block(0, 103, 3, 8, .hex(0x6A6E78))
            } else {
                for y in stride(from: 12, to: 40, by: 5) { s.hLine(60, y + b, 4, .hex(0x8A2040)) }
            }
        }
        pixels = s.pixels
    }

    // MARK: New York

    /// Robed figure with a spiked crown. Telegraph: torch raised high. Attack: arm reaches down and
    /// holds the torch out at a standing runner's height, so a slide passes under it.
    private static func drawLadyLiberty(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let copper = RGBA.hex(0x5FA38C)
        let b = pen.bob
        // Robe, flaring from the shoulders to the hem.
        for y in 48..<122 {
            let t = y - 48
            let half = 11 + t * 17 / 74
            let sway = striking ? (y - 48) / 18 : 0
            c.hLine(48 - half - sway, y, half * 2, copper)
        }
        // Sandalled feet.
        c.fillRect(36, 120, 10, 5, RGBA.hex(0xC8A080))
        c.fillRect(52, 120, 10, 5, RGBA.hex(0xC8A080))
        // Pedestal.
        c.fillRect(22, 121, 52, 7, RGBA.hex(0x8C8478))
        // Head and neck.
        c.fillRect(44, 42 + b, 8, 6, copper)
        c.fillRect(40, 26 + b, 18, 17, RGBA.hex(0x7FB8A2))
        // Crown band and seven spikes with lit tips.
        c.fillRect(38, 24 + b, 22, 3, copper)
        for i in 0..<7 {
            let x = 33 + i * 5
            c.line(48, 28 + b, x, 14 + b, copper)
            c.line(49, 28 + b, x + 1, 14 + b, copper)
            c.fillRect(x - 1, 11 + b, 3, 4, RGBA.hex(0x8FC8B0))
        }
        // Tablet arm on the right, tablet held against the hip.
        c.fillRect(62, 52 + b, 8, 28, copper)
        c.fillRect(61, 46 + b, 15, 24, RGBA.hex(0xD9C27A))
        c.fillRect(62, 47 + b, 13, 2, RGBA.hex(0xF0E0A0))
        if striking {
            // Shoulder, upper arm down the side, forearm reaching left at runner height, torch in hand.
            c.fillCircle(38, 54 + b, 6, copper)
            c.fillRect(32, 54 + b, 8, 40, copper)
            c.fillRect(10, 102, 26, 7, copper)
            c.fillRect(4, 100, 7, 11, RGBA.hex(0x8A6A3A))
            c.fillTriangleUp(x: 2, y: 88, width: 12, height: 12, color: RGBA.hex(0xF2A33A))
            c.fillTriangleUp(x: 5, y: 92, width: 6, height: 8, color: RGBA.hex(0xFFE08A))
        } else {
            // Arm raised straight up, flame above the crown.
            c.fillCircle(38, 54 + b, 6, copper)
            c.fillRect(32, 12 + b, 7, 44, copper)
            c.fillRect(29, 8 + b, 13, 6, RGBA.hex(0x8A6A3A))
            c.fillTriangleUp(x: 27, y: 0, width: 16, height: 9, color: RGBA.hex(0xF2A33A))
            c.fillTriangleUp(x: 31, y: 2, width: 8, height: 6, color: RGBA.hex(0xFFE08A))
        }
    }

    /// Huge shoulders, long arms, small head. Telegraph: both fists raised. Attack: one arm sweeps
    /// low and the fist lands on the roof, so the runner jumps it.
    private static func drawGiantApe(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let fur = RGBA.hex(0x3E312C)
        let chest = RGBA.hex(0x7A6258)
        let face = RGBA.hex(0x8A7064)
        let b = pen.bob
        // Legs, short and heavy, with feet.
        c.fillRect(24, 100, 16, 26, fur)
        c.fillRect(54, 100, 16, 26, fur)
        c.fillRect(20, 120, 22, 8, fur)
        c.fillRect(52, 120, 22, 8, fur)
        // Body: barrel chest, shoulder hump.
        c.fillCircle(46, 72 + b, 27, fur)
        c.fillRect(20, 72 + b, 54, 34, fur)
        c.fillCircle(44, 82 + b, 15, chest)
        // Head sunk between the shoulders, brow ridge, muzzle.
        c.fillCircle(44, 40 + b, 14, fur)
        c.fillRect(32, 34 + b, 26, 6, RGBA.hex(0x2A201C))
        c.fillCircle(42, 47 + b, 8, face)
        // Ears.
        c.fillCircle(30, 42 + b, 3, face)
        c.fillCircle(58, 42 + b, 3, face)
        if striking {
            // Left arm swept down and out, fist on the roof to the left.
            c.fillCircle(24, 62 + b, 9, fur)
            c.thickLine(24, 64 + b, 12, 96, 9, fur)
            c.thickLine(12, 96, 8, 114, 8, fur)
            c.fillCircle(8, 116, 9, fur)
            // Right arm braced on the ground behind.
            c.fillCircle(70, 64 + b, 9, fur)
            c.thickLine(72, 68 + b, 80, 112, 9, fur)
            c.fillCircle(80, 116, 9, fur)
        } else {
            // Both fists raised overhead, arms bent.
            c.fillCircle(22, 58 + b, 9, fur)
            c.thickLine(20, 56 + b, 14, 24 + b, 10, fur)
            c.fillCircle(14, 16 + b, 10, fur)
            c.fillCircle(70, 58 + b, 9, fur)
            c.thickLine(72, 56 + b, 80, 24 + b, 10, fur)
            c.fillCircle(80, 16 + b, 10, fur)
        }
    }

    // MARK: Los Angeles

    // MARK: Los Angeles

    /// Film premiere star: sunglasses, wide-brim hat, long gown, camera flash. No real person's face.
    /// Telegraph: camera raised overhead. Attack: the flash fires and lights a patch of roof to the left.
    private static func drawFilmStar(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let gown = RGBA.hex(0xC8305A)
        let skin = RGBA.hex(0xF0C8A0)
        let hair = RGBA.hex(0xE8C060)
        let b = pen.bob
        // Gown: fitted bodice, skirt flaring to the hem.
        c.fillRect(40, 42 + b, 16, 30, gown)
        for y in 72..<124 {
            let t = y - 72
            let half = 9 + t / 3
            c.hLine(48 - half, y, half * 2, gown)
        }
        c.hLine(30, 123, 36, RGBA.hex(0x8A1C3A))
        // Heels.
        c.fillRect(42, 122, 6, 4, RGBA.hex(0x1A1A20))
        c.fillRect(50, 122, 6, 4, RGBA.hex(0x1A1A20))
        // Neck, head, hair, sunglasses.
        c.fillRect(45, 38 + b, 6, 5, skin)
        c.fillRect(40, 22 + b, 16, 16, skin)
        c.fillRect(38, 22 + b, 3, 16, hair)
        c.fillRect(55, 22 + b, 3, 12, hair)
        c.fillRect(39, 26 + b, 17, 4, RGBA.hex(0x1A1A20))
        // Wide-brim hat with a crown.
        c.fillRect(30, 18 + b, 36, 3, RGBA.hex(0x3A2A3A))
        c.fillRect(38, 10 + b, 20, 8, RGBA.hex(0x3A2A3A))
        c.hLine(38, 16 + b, 20, RGBA.hex(0xC8305A))
        if striking {
            // Arm swung down and forward, camera pointed at the roof, flash bursting.
            c.thickLine(42, 46 + b, 28, 58 + b, 5, skin)
            c.fillRect(16, 52 + b, 12, 9, RGBA.hex(0x2A2A30))
            c.fillRect(12, 54 + b, 4, 5, RGBA.hex(0x6A6E78))
            c.fillRect(18, 46 + b, 6, 6, RGBA.hex(0xFFFBE0))
            // Short flash burst, then a lit patch on the roof clear of the gown.
            for i in 0..<10 {
                let half = 2 + i / 2
                c.hLine(max(0, 16 - half), 58 + i, half * 2, RGBA.rgb(255, 250, 220, 150))
            }
            c.fillRect(0, 120, 34, 6, RGBA.hex(0xFFF4C0))
            c.fillRect(4, 118, 26, 2, RGBA.hex(0xFFFBE0))
        } else {
            // Camera raised overhead, flash not yet fired.
            c.thickLine(54, 46 + b, 64, 26 + b, 5, skin)
            c.fillRect(58, 14 + b, 12, 9, RGBA.hex(0x2A2A30))
            c.fillRect(70, 16 + b, 4, 5, RGBA.hex(0x6A6E78))
            c.fillRect(60, 10 + b, 6, 4, RGBA.hex(0xC8CCD4))
        }
    }

    /// Lean coyote with pointed ears and a bushy tail. Telegraph: crouched, ears pinned, haunches
    /// coiled. Attack: stretched out in a low pounce across the roof, so the runner jumps it.
    private static func drawCoyote(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let fur = RGBA.hex(0x9A8668)
        let belly = RGBA.hex(0xD8CCB0)
        let dark = RGBA.hex(0x5A4A38)
        let b = pen.bob
        if striking {
            // Body stretched low, legs reaching, head thrust forward.
            c.fillRect(22, 104, 52, 14, fur)
            c.fillRect(26, 112, 44, 5, belly)
            c.fillCircle(70, 108, 9, fur)
            // Head low at the left, muzzle, ears laid back.
            c.fillCircle(18, 108, 8, fur)
            c.fillRect(2, 106, 12, 6, fur)
            c.fillPolygon([(16, 101), (22, 96), (24, 103)], fur)
            c.fillPolygon([(22, 101), (30, 98), (28, 104)], fur)
            // Legs: front reaching left, hind pushing.
            c.thickLine(30, 112, 8, 122, 4, fur)
            c.thickLine(40, 112, 22, 124, 4, fur)
            c.thickLine(62, 112, 80, 124, 5, fur)
            c.thickLine(68, 110, 88, 120, 5, fur)
            for x in [6, 20, 78, 86] { c.fillRect(x, 124, 6, 3, dark) }
            // Tail streaming back.
            c.thickLine(78, 104, 92, 98, 6, fur)
            c.fillCircle(93, 97, 4, dark)
            // Dust kicked up behind.
            c.hLine(84, 114, 8, RGBA.rgb(214, 196, 160, 160))
            c.hLine(88, 120, 6, RGBA.rgb(214, 196, 160, 120))
        } else {
            // Standing side-on, alert, ears up, tail low.
            c.fillRect(40, 80 + b, 34, 20, fur)
            c.fillRect(42, 92 + b, 30, 6, belly)
            c.fillCircle(42, 86 + b, 11, fur)
            c.fillCircle(70, 88 + b, 10, fur)
            // Legs.
            for x in [42, 50, 62, 70] { c.fillRect(x, 96, 5, 30, fur); c.fillRect(x - 1, 124, 7, 4, dark) }
            // Neck and head facing left, muzzle, pointed ears.
            c.fillPolygon([(34, 76 + b), (44, 70 + b), (46, 90 + b), (36, 92 + b)], fur)
            c.fillCircle(38, 62 + b, 9, fur)
            c.fillRect(24, 60 + b, 12, 6, fur)
            c.fillRect(24, 62 + b, 12, 3, belly)
            c.fillPolygon([(33, 56 + b), (36, 36 + b), (42, 55 + b)], fur)
            c.fillPolygon([(43, 55 + b), (48, 34 + b), (51, 57 + b)], fur)
            // Tail hanging low with a dark tip.
            c.thickLine(78, 86 + b, 84, 112, 6, fur)
            c.fillCircle(84, 114, 5, dark)
        }
    }

        // MARK: San Francisco

    /// Sea lion on a pier plank. Telegraph: rears up tall. Attack: flops flat as a body block.
    private static func drawSeaLion(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let hide = RGBA.hex(0x6E4E36)
        let belly = RGBA.hex(0xA8805E)
        let b = pen.bob
        // Pier plank with nail heads.
        c.fillRect(2, 121, 92, 7, RGBA.hex(0x7A6248))
        for x in stride(from: 8, to: 92, by: 14) { c.vLine(x, 121, 7, RGBA.hex(0x5A4632)) }
        if striking {
            // Flat body stretched across the roof, head low at the left.
            c.fillCircle(62, 108, 22, hide)
            c.fillRect(16, 96, 48, 24, hide)
            c.fillCircle(16, 106, 11, hide)
            c.fillRect(6, 104, 10, 8, hide) // snout
            c.fillRect(22, 108, 40, 11, belly)
            // Tail flippers to the right.
            c.fillPolygon([(80, 112), (94, 104), (92, 114), (94, 120), (80, 119)], hide)
            // Front flipper slapping forward.
            c.thickLine(40, 112, 14, 118, 5, hide)
        } else {
            // Reared up on front flippers, head high.
            c.fillCircle(56, 98, 24, hide)
            c.fillRect(40, 48 + b, 24, 52, hide)
            c.fillCircle(49, 40 + b, 13, hide)
            c.fillRect(38, 40 + b, 8, 6, hide) // snout
            c.fillRect(44, 64 + b, 14, 46, belly)
            c.thickLine(44, 100, 30, 118, 6, hide)
            c.thickLine(60, 100, 74, 118, 6, hide)
            // Tail tucked behind.
            c.fillPolygon([(74, 110), (90, 116), (88, 120), (72, 119)], hide)
        }
    }

    /// Cable car gripman: flat cap, waistcoat over a white shirt, sleeves rolled. Telegraph: both
    /// hands on the tall grip lever, pulled back. Attack: the lever swings out level at a standing
    /// runner's height, so a slide passes under it.
    private static func drawGripman(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let shirt = RGBA.hex(0xE8E4DC)
        let vest = RGBA.hex(0x2E4A6A)
        let skin = RGBA.hex(0xE0B090)
        let steel = RGBA.hex(0x8A8E98)
        let b = pen.bob
        // Legs and boots.
        c.fillRect(37, 82, 10, 40, RGBA.hex(0x1E2430))
        c.fillRect(50, 82, 10, 40, RGBA.hex(0x1E2430))
        // Shirt, rolled sleeves, waistcoat.
        c.fillRect(35, 42 + b, 26, 40, shirt)
        c.fillRect(35, 42 + b, 9, 38, vest)
        c.fillRect(52, 42 + b, 9, 38, vest)
        c.fillRect(30, 44 + b, 6, 16, shirt)
        c.fillRect(60, 44 + b, 6, 16, shirt)
        // Neck, head, flat cap with a brim.
        c.fillRect(44, 38 + b, 8, 5, skin)
        c.fillRect(40, 24 + b, 16, 14, skin)
        c.fillRect(38, 18 + b, 20, 6, RGBA.hex(0x2A3040))
        c.fillRect(36, 22 + b, 12, 2, RGBA.hex(0x2A3040))
        if striking {
            // Lever swung down and out, held level at standing height, handle grip at the far end.
            c.thickLine(48, 56 + b, 40, 104, 5, skin)
            c.fillRect(0, 103, 44, 7, steel)
            c.fillRect(0, 103, 44, 2, RGBA.hex(0xC8CCD4))
            c.fillRect(36, 100, 8, 12, RGBA.hex(0x3A2A1A))
            c.fillRect(40, 100, 6, 8, skin)
        } else {
            // Lever upright in front of him, both hands stacked on it.
            c.fillRect(58, 8 + b, 5, 70, steel)
            c.vLine(58, 8 + b, 70, RGBA.hex(0xC8CCD4))
            c.fillRect(55, 4 + b, 11, 6, RGBA.hex(0x3A2A1A))
            c.thickLine(60, 46 + b, 60, 40 + b, 5, skin)
            c.fillRect(55, 36 + b, 11, 6, skin)
            c.fillRect(55, 48 + b, 11, 6, skin)
        }
    }

        // MARK: Tokyo (original figures)

    /// Original tall, slim hero: long coat, swept-back hair crest, staff. Not based on any published character.
    /// Telegraph: staff raised behind. Attack: staff thrust out level at a standing runner's height.
    private static func drawTallHero(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let coat = RGBA.hex(0x2E7C8C)
        let hair = RGBA.hex(0xE8E4F0)
        let skin = RGBA.hex(0xF0C8A0)
        let b = pen.bob
        // Legs and boots.
        c.fillRect(39, 92, 7, 30, RGBA.hex(0x1E2A3A))
        c.fillRect(49, 92, 7, 30, RGBA.hex(0x1E2A3A))
        c.fillRect(37, 120, 10, 8, RGBA.hex(0x141C28))
        c.fillRect(48, 120, 10, 8, RGBA.hex(0x141C28))
        // Long coat to the knees, narrow, with a tail flaring back.
        c.fillRect(35, 40 + b, 26, 54, coat)
        c.fillPolygon([(35, 78 + b), (26, 106), (38, 96)], coat)
        // Head and neck.
        c.fillRect(44, 36 + b, 6, 5, skin)
        c.fillRect(38, 20 + b, 18, 17, skin)
        // Swept-back hair crest with a fringe.
        c.fillPolygon([(36, 26 + b), (40, 12 + b), (60, 6 + b), (54, 17 + b), (68, 14 + b), (56, 24 + b)], hair)
        c.fillRect(37, 20 + b, 20, 4, hair)
        // Scarf with a tail streaming back.
        c.fillRect(37, 38 + b, 22, 4, RGBA.hex(0xE0B040))
        c.fillPolygon([(57, 38 + b), (78, 42 + b), (74, 50 + b), (57, 43 + b)], RGBA.hex(0xE0B040))
        if striking {
            // Arm reaches down, staff thrust level toward the runner at standing height.
            c.fillCircle(40, 46 + b, 5, coat)
            c.thickLine(40, 48 + b, 34, 104, 6, coat)
            c.fillRect(0, 104, 40, 4, RGBA.hex(0xC8A060))
            c.fillRect(0, 104, 4, 4, p.glow)
            c.fillRect(30, 100, 7, 10, skin)
        } else {
            // Staff raised behind the shoulder.
            c.line(57, 60 + b, 82, 8 + b, RGBA.hex(0xC8A060))
            c.line(58, 60 + b, 83, 8 + b, RGBA.hex(0xC8A060))
            c.fillRect(80, 6 + b, 4, 4, p.glow)
            c.thickLine(56, 46 + b, 58, 60 + b, 6, coat)
            c.fillRect(53, 56 + b, 7, 8, skin)
        }
    }

    /// Original broad rival: wide shoulders, heavy brow, wrapped forearms. Telegraph: crouches.
    /// Attack: a speech balloon lands on the roof, marking a spot to leave.
    private static func drawBroadRival(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let vest = RGBA.hex(0x8C2E3A)
        let skin = RGBA.hex(0xC89070)
        let b = pen.bob
        let crouch = striking ? 8 : 0
        // Legs planted wide, boots.
        c.fillRect(20, 96 + crouch, 16, 26 - crouch, RGBA.hex(0x2A2430))
        c.fillRect(60, 96 + crouch, 16, 26 - crouch, RGBA.hex(0x2A2430))
        c.fillRect(16, 120, 22, 8, RGBA.hex(0x1A1620))
        c.fillRect(58, 120, 22, 8, RGBA.hex(0x1A1620))
        // Wide torso with the open vest showing the chest.
        c.fillRect(16, 44 + b + crouch, 64, 54, vest)
        c.fillRect(38, 44 + b + crouch, 20, 44, skin)
        // Neck, head, heavy brow, shaved sides with a top knot.
        c.fillRect(42, 40 + b + crouch, 10, 5, skin)
        c.fillRect(32, 24 + b + crouch, 30, 20, skin)
        c.fillRect(42, 14 + b + crouch, 10, 11, RGBA.hex(0x2A1C18))
        c.fillRect(40, 12 + b + crouch, 14, 4, RGBA.hex(0x2A1C18))
        // Both fists stay up. The attack is the balloon, not a sweep.
        c.fillRect(4, 40 + b + crouch, 14, 36, skin)
        c.fillRect(4, 34 + b + crouch, 14, 10, RGBA.hex(0xE8E0D0))
        c.fillRect(78, 40 + b + crouch, 14, 36, skin)
        c.fillRect(78, 34 + b + crouch, 14, 10, RGBA.hex(0xE8E0D0))
        if striking {
            // Huge speech balloon dropped onto the roof to the left, tail pointing down.
            c.fillRect(0, 100, 40, 20, RGBA.hex(0xF4F0E4))
            c.fillRect(3, 102, 34, 16, RGBA.hex(0xFFFFFF))
            c.fillPolygon([(26, 118), (34, 127), (18, 118)], RGBA.hex(0xF4F0E4))
            // Shout lines around it.
            c.line(42, 98, 48, 94, RGBA.hex(0xF4F0E4))
            c.line(44, 110, 50, 110, RGBA.hex(0xF4F0E4))
        }
    }

    // MARK: London

    /// Guard in a tall bearskin. Telegraph: rifle shouldered upright. Attack: rifle lowered and held
    /// level at a standing runner's height, bayonet toward the runner.
    private static func drawRoyalGuard(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let tunic = RGBA.hex(0xB8282E)
        let skin = RGBA.hex(0xE8B890)
        let b = pen.bob
        // Trousers with a red stripe.
        c.fillRect(38, 86, 9, 38, RGBA.hex(0x1E2230))
        c.fillRect(50, 86, 9, 38, RGBA.hex(0x1E2230))
        c.vLine(47, 86, 38, tunic)
        c.vLine(48, 86, 38, tunic)
        // Tunic with white belt and skirt.
        c.fillRect(33, 50 + b, 30, 38, tunic)
        c.fillRect(33, 70 + b, 30, 4, RGBA.hex(0xF0F0F0))
        c.fillRect(31, 50 + b, 4, 12, RGBA.hex(0xD8A030)) // epaulette
        c.fillRect(61, 50 + b, 4, 12, RGBA.hex(0xD8A030))
        // Neck and head.
        c.fillRect(44, 46 + b, 8, 5, skin)
        c.fillRect(40, 34 + b, 16, 14, skin)
        // Bearskin: tall, slightly tapered, with a chin strap.
        c.fillRect(35, 8 + b, 26, 28, RGBA.hex(0x1A1A1E))
        c.fillRect(37, 4 + b, 22, 6, RGBA.hex(0x1A1A1E))
        c.vLine(48, 36 + b, 10, RGBA.hex(0xD0A040))
        if striking {
            // Arm down, rifle level at standing height, bayonet toward the runner.
            c.thickLine(36, 54 + b, 34, 104, 6, tunic)
            c.fillRect(6, 104, 42, 4, RGBA.hex(0x4A3422))
            c.fillRect(30, 102, 8, 8, RGBA.hex(0x3A2A1A)) // stock
            c.fillRect(0, 104, 7, 2, RGBA.hex(0xC0C4CC))
            c.fillRect(40, 100, 7, 10, skin)
        } else {
            // Rifle upright at the shoulder.
            c.fillRect(64, 14 + b, 4, 62, RGBA.hex(0x4A3422))
            c.fillRect(65, 4 + b, 2, 10, RGBA.hex(0xC0C4CC))
            c.thickLine(60, 54 + b, 64, 54 + b, 6, tunic)
            c.fillRect(60, 50 + b, 7, 8, skin)
        }
    }

    /// Tower raven keeper: a Yeoman Warder in a dark red tunic with gold trim and a Tudor bonnet,
    /// a black raven with him. Telegraph: raven perched on the raised forearm, wings half open.
    /// Attack: the raven flies low across the roof, so the runner jumps it.
    private static func drawRavenKeeper(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let tunic = RGBA.hex(0x8A2030)
        let gold = RGBA.hex(0xD8A840)
        let skin = RGBA.hex(0xE0B090)
        let raven = RGBA.hex(0x1E1E26)
        let b = pen.bob
        // Hose and shoes.
        c.fillRect(38, 82, 9, 40, RGBA.hex(0x6A1A26))
        c.fillRect(50, 82, 9, 40, RGBA.hex(0x6A1A26))
        // Tunic with gold hem and puffed sleeves.
        c.fillRect(33, 44 + b, 30, 40, tunic)
        c.fillRect(33, 78 + b, 30, 4, gold)
        c.fillCircle(32, 50 + b, 6, tunic)
        c.fillCircle(64, 50 + b, 6, tunic)
        c.fillRect(44, 44 + b, 8, 10, gold)
        // Neck, head, beard, Tudor bonnet.
        c.fillRect(44, 40 + b, 8, 5, skin)
        c.fillRect(40, 24 + b, 16, 14, skin)
        c.fillRect(35, 16 + b, 26, 6, RGBA.hex(0x7A1826))
        c.fillRect(38, 10 + b, 20, 7, RGBA.hex(0x7A1826))
        c.hLine(35, 21 + b, 26, gold)
        c.fillRect(45, 6 + b, 3, 5, gold) // feather
        if striking {
            // Arm thrown forward, raven in flight low over the roof, wings spread.
            c.thickLine(34, 52 + b, 24, 70 + b, 5, tunic)
            c.fillRect(20, 108, 16, 8, raven)
            c.fillCircle(16, 110, 5, raven)
            c.fillPolygon([(10, 110), (2, 112), (11, 114)], RGBA.hex(0x3A3A44))
            c.fillPolygon([(34, 110), (46, 106), (40, 114)], raven)
            c.fillPolygon([(24, 108), (36, 98), (32, 112), (46, 100), (40, 114), (28, 116)], RGBA.hex(0x34343E))
            c.fillPolygon([(22, 114), (34, 122), (26, 124), (16, 116)], RGBA.hex(0x34343E))
        } else {
            // Forearm raised, raven perched facing the runner, wings half open, beak and tail clear.
            c.thickLine(32, 52 + b, 26, 62 + b, 5, tunic)
            c.fillRect(20, 58 + b, 14, 5, tunic)
            c.fillRect(22, 40 + b, 14, 18, raven)
            c.fillCircle(20, 38 + b, 6, raven)
            c.fillPolygon([(14, 38 + b), (6, 40 + b), (15, 43 + b)], RGBA.hex(0x3A3A44))
            c.fillPolygon([(24, 46 + b), (12, 36 + b), (18, 54 + b)], RGBA.hex(0x34343E))
            c.fillPolygon([(34, 44 + b), (46, 32 + b), (40, 52 + b)], RGBA.hex(0x34343E))
            c.fillPolygon([(34, 56 + b), (44, 68 + b), (30, 60 + b)], raven)
        }
    }

        // MARK: Barcelona

    /// Mosaic lizard-dragon on a bench curve. Telegraph: coils and raises its head. Attack: the tail
    /// sweeps low along the roof, so the runner jumps it.
    private static func drawMosaicDragon(striking: Bool, pen: CharacterPen, p: CityArtPalette, rng: inout CityArtRNG) {
        let c = pen.canvas
        let tile = RGBA.hex(0x3FA0A8)
        let b = pen.bob
        // Bench base.
        c.fillRect(26, 112, 60, 16, RGBA.hex(0xC8B8A0))
        c.fillRect(24, 124, 64, 4, RGBA.hex(0x9A8A74))
        // Body: an arc of mosaic, thicker in the middle.
        for i in 0..<46 {
            let x = 30 + i
            let y = 100 - Int(20.0 * sin(Double(i) / 46.0 * .pi))
            c.fillCircle(x, y + b, 10, tile)
        }
        // Legs with clawed feet on the bench.
        c.fillRect(36, 100, 7, 14, tile)
        c.fillRect(64, 100, 7, 14, tile)
        c.fillRect(34, 112, 11, 3, tile)
        c.fillRect(62, 112, 11, 3, tile)
        // Head at the left, raised when telegraphing.
        let headY = striking ? 76 : 42
        c.fillCircle(22, headY + b, 12, tile)
        c.fillRect(2, headY - 2 + b, 16, 9, tile)
        c.fillTriangleUp(x: 13, y: headY - 18 + b, width: 8, height: 8, color: RGBA.hex(0xE8B23A))
        c.fillTriangleUp(x: 23, y: headY - 18 + b, width: 8, height: 8, color: RGBA.hex(0xE8B23A))
        // Neck.
        c.thickLine(30, headY + 8 + b, 40, 94 + b, 7, tile)
        if striking {
            // Tail swept low to the left along the roof.
            c.thickLine(72, 100 + b, 44, 116, 6, tile)
            c.thickLine(44, 116, 2, 120, 5, tile)
        } else {
            // Tail curled up high behind.
            c.thickLine(72, 100 + b, 88, 72 + b, 6, tile)
            c.thickLine(88, 72 + b, 78, 50 + b, 5, tile)
            c.thickLine(78, 50 + b, 68, 44 + b, 4, tile)
        }
        _ = rng
    }

    /// Human tower: two castellars at the base, one on their shoulders, the small child at the top,
    /// all in red shirts, white trousers and black sashes. Telegraph: child raises the sash.
    /// Attack: the sash drops onto a marked patch of roof to the left.
    private static func drawCasteller(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let shirt = RGBA.hex(0xC8303A)
        let trousers = RGBA.hex(0xF0EEE6)
        let skin = RGBA.hex(0xE0B090)
        let b = pen.bob
        // Base pair: legs, shirts, heads, arms linked.
        for x in [26, 54] {
            c.fillRect(x, 114, 7, 14, trousers)
            c.fillRect(x + 9, 114, 7, 14, trousers)
            c.fillRect(x - 2, 92, 20, 24, shirt)
            c.fillRect(x + 3, 82, 10, 10, skin)
            c.fillRect(x + 2, 80, 12, 3, RGBA.hex(0x2A1C18))
        }
        c.fillRect(22, 96, 52, 5, shirt)
        // Second tier standing on the base shoulders.
        c.fillRect(40, 84, 6, 10, trousers)
        c.fillRect(50, 84, 6, 10, trousers)
        c.fillRect(36, 62 + b, 24, 22, shirt)
        c.fillRect(42, 52 + b, 12, 10, skin)
        c.fillRect(41, 50 + b, 14, 3, RGBA.hex(0x2A1C18))
        c.fillRect(30, 66 + b, 8, 5, shirt)
        c.fillRect(58, 66 + b, 8, 5, shirt)
        // Child at the top, headband, one arm up.
        c.fillRect(43, 46 + b, 4, 6, trousers)
        c.fillRect(49, 46 + b, 4, 6, trousers)
        c.fillRect(40, 34 + b, 16, 13, shirt)
        c.fillRect(43, 24 + b, 10, 10, skin)
        c.fillRect(42, 22 + b, 12, 3, RGBA.hex(0x2A1C18))
        if striking {
            // Arm down, sash dropped onto the roof to the left, folded in a heap.
            c.thickLine(40, 38 + b, 32, 50 + b, 4, skin)
            c.fillRect(2, 118, 34, 8, RGBA.hex(0x1E1E26))
            c.fillRect(6, 116, 26, 3, RGBA.hex(0x3A3A44))
            c.line(8, 108, 4, 102, p.glow)
            c.line(28, 108, 32, 102, p.glow)
        } else {
            // Sash held up over the child's head, ready to drop.
            c.thickLine(54, 36 + b, 60, 22 + b, 4, skin)
            c.fillRect(50, 12 + b, 22, 5, RGBA.hex(0x1E1E26))
            c.fillRect(52, 10 + b, 18, 2, RGBA.hex(0x3A3A44))
        }
    }

        // MARK: Beijing

    /// Giant panda. Telegraph: stands up tall. Attack: rolls forward into a low ball, so the runner jumps it.
    private static func drawPanda(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let white = RGBA.hex(0xF0F0EC)
        let black = RGBA.hex(0x1C1C20)
        let b = pen.bob
        if striking {
            // Rolled into a ball, low and wide, head at the front.
            c.fillCircle(48, 102, 25, white)
            c.fillCircle(24, 98, 14, white) // head
            c.fillCircle(14, 84, 5, black)
            c.fillCircle(34, 82, 5, black)
            // Black limbs wrapped around the roll.
            c.fillCircle(60, 84, 8, black)
            c.fillCircle(70, 108, 8, black)
            c.fillCircle(40, 124, 7, black)
            // Motion ticks behind.
            c.hLine(78, 94, 12, p.trim)
            c.hLine(82, 104, 10, p.trim)
            c.hLine(80, 114, 8, p.trim)
        } else {
            // Standing tall on hind legs.
            c.fillRect(22, 100, 16, 28, black)
            c.fillRect(50, 100, 16, 28, black)
            c.fillCircle(42, 82 + b, 26, white)
            c.fillRect(20, 66 + b, 44, 14, black) // shoulder band
            c.fillCircle(42, 48 + b, 20, white)
            c.fillCircle(25, 32 + b, 7, black)
            c.fillCircle(59, 32 + b, 7, black)
            // Arms raised.
            c.thickLine(22, 70 + b, 14, 50 + b, 9, black)
            c.thickLine(62, 70 + b, 72, 50 + b, 9, black)
        }
    }

    /// Hutong local: padded cotton jacket, flat cap, cloth shoes, a bamboo shoulder pole with two
    /// baskets. Telegraph: pole on the shoulder, baskets hanging. Attack: the pole swings off the
    /// shoulder and is held level at a standing runner's height, so a slide passes under it.
    private static func drawHutongLocal(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let jacket = RGBA.hex(0x3A5480)
        let skin = RGBA.hex(0xE0B090)
        let bamboo = RGBA.hex(0xC8A860)
        let basket = RGBA.hex(0xB08A4A)
        let b = pen.bob
        // Trousers.
        c.fillRect(38, 82, 9, 40, RGBA.hex(0x2A2A30))
        c.fillRect(50, 82, 9, 40, RGBA.hex(0x2A2A30))
        // Padded jacket, quilted, collar up.
        c.fillRect(34, 42 + b, 28, 40, jacket)
        c.fillRect(42, 40 + b, 12, 5, RGBA.hex(0x2A3E60))
        // Neck, head, flat cap.
        c.fillRect(44, 37 + b, 8, 5, skin)
        c.fillRect(40, 24 + b, 16, 13, skin)
        c.fillRect(37, 18 + b, 22, 6, RGBA.hex(0x3A3A44))
        c.fillRect(35, 22 + b, 10, 2, RGBA.hex(0x3A3A44))
        if striking {
            // Pole swung down and held level, baskets hanging from both ends.
            c.fillRect(0, 102, 96, 4, bamboo)
            c.hLine(0, 102, 96, RGBA.hex(0xE8D090))
            c.vLine(6, 106, 3, RGBA.hex(0x8A6A3A))
            c.vLine(89, 106, 3, RGBA.hex(0x8A6A3A))
            c.fillRect(1, 108, 14, 7, basket)
            c.fillRect(81, 108, 14, 7, basket)
            c.thickLine(46, 48 + b, 44, 102, 5, jacket)
            c.fillRect(41, 98, 7, 8, skin)
        } else {
            // Pole across the shoulder, baskets hanging at both sides.
            c.line(12, 50 + b, 84, 38 + b, bamboo)
            c.line(12, 51 + b, 84, 39 + b, bamboo)
            c.line(12, 52 + b, 84, 40 + b, RGBA.hex(0xE8D090))
            c.vLine(18, 52 + b, 8, RGBA.hex(0x8A6A3A))
            c.vLine(78, 42 + b, 8, RGBA.hex(0x8A6A3A))
            c.fillRect(12, 58 + b, 14, 12, basket)
            c.fillRect(70, 48 + b, 14, 12, basket)
            c.thickLine(56, 44 + b, 60, 52 + b, 5, jacket)
            c.fillRect(58, 48 + b, 6, 7, skin)
        }
    }

        // MARK: Shanghai

    /// Slim figure in a high-collar dress with a side slit and a hair bun. Telegraph: fan raised.
    /// Attack: the fan snaps open and is held out at a standing runner's height.
    private static func drawQipao(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let silk = RGBA.hex(0xC8304A)
        let skin = RGBA.hex(0xF0C8A0)
        let b = pen.bob
        // Dress: fitted at the waist, flaring slightly, hem to the ankle with a slit.
        for y in 44..<122 {
            let t = y - 44
            let half = t < 20 ? 9 : 8 + (t - 20) / 8
            c.hLine(48 - half, y, half * 2, silk)
        }
        c.fillRect(46, 104, 4, 18, skin) // slit
        // Shoes.
        c.fillRect(40, 121, 8, 4, RGBA.hex(0x1A1A20))
        c.fillRect(50, 121, 8, 4, RGBA.hex(0x1A1A20))
        // Collar.
        c.fillRect(42, 38 + b, 12, 7, silk)
        c.hLine(42, 38 + b, 12, RGBA.hex(0xF0D060))
        // Neck, head, hair with a bun.
        c.fillRect(45, 36 + b, 6, 3, skin)
        c.fillRect(40, 22 + b, 16, 15, skin)
        c.fillRect(38, 18 + b, 20, 8, RGBA.hex(0x1A1A20))
        c.fillRect(38, 24 + b, 3, 10, RGBA.hex(0x1A1A20))
        c.fillCircle(57, 20 + b, 5, RGBA.hex(0x1A1A20))
        c.fillRect(58, 16 + b, 2, 3, RGBA.hex(0xF0D060)) // hairpin
        if striking {
            // Arm down, fan snapped open and held level toward the runner.
            c.thickLine(42, 46 + b, 36, 104, 5, silk)
            for i in 0..<9 {
                let a = Double.pi * (0.55 + Double(i) * 0.1)
                let color = i % 2 == 0 ? RGBA.hex(0xF0E0B0) : RGBA.hex(0xE0A040)
                c.thickLine(36, 106, 36 + Int(24 * cos(a)), 106 + Int(24 * sin(a)), 2, color)
            }
            c.fillRect(33, 102, 6, 8, skin)
        } else {
            // Closed fan raised beside the head.
            c.thickLine(56, 46 + b, 60, 58 + b, 5, silk)
            c.line(58, 56 + b, 72, 18 + b, RGBA.hex(0xE0A040))
            c.line(59, 56 + b, 73, 18 + b, RGBA.hex(0xE0A040))
            c.line(60, 56 + b, 74, 18 + b, RGBA.hex(0xF0E0B0))
            c.fillRect(56, 52 + b, 6, 8, skin)
        }
    }

    /// Huangpu dock worker: blue work jacket, flat cap, gloves, a cargo crate. Telegraph: crate
    /// hoisted on the shoulder. Attack: the crate is dropped onto a marked patch of roof to the left.
    private static func drawDockWorker(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let jacket = RGBA.hex(0x2E5A8A)
        let skin = RGBA.hex(0xE0B090)
        let glove = RGBA.hex(0xD8C8A0)
        let crate = RGBA.hex(0x9A7040)
        let b = pen.bob
        // Trousers and boots.
        c.fillRect(37, 82, 10, 40, RGBA.hex(0x2A3040))
        c.fillRect(50, 82, 10, 40, RGBA.hex(0x2A3040))
        // Jacket with a collar.
        c.fillRect(34, 42 + b, 28, 40, jacket)
        c.fillRect(42, 40 + b, 12, 4, RGBA.hex(0x6A90B0))
        // Neck, head, flat cap with brim.
        c.fillRect(44, 37 + b, 8, 5, skin)
        c.fillRect(40, 25 + b, 16, 12, skin)
        c.fillRect(37, 19 + b, 22, 6, RGBA.hex(0x1E2A40))
        c.fillRect(35, 23 + b, 12, 2, RGBA.hex(0x1E2A40))
        if striking {
            // Both arms swung down, crate dropped onto the roof, impact sparks.
            c.thickLine(36, 46 + b, 24, 70 + b, 5, jacket)
            c.thickLine(24, 70 + b, 20, 84 + b, 5, jacket)
            c.fillRect(2, 104, 26, 22, crate)
            c.fillRect(2, 104, 26, 3, RGBA.hex(0xC0986A))
            c.line(6, 98, 2, 92, p.glow)
            c.line(24, 98, 28, 92, p.glow)
            c.line(15, 96, 15, 90, p.glow)
        } else {
            // Crate on the shoulder, gloved hands steadying it.
            c.fillRect(56, 18 + b, 26, 20, crate)
            c.fillRect(56, 18 + b, 26, 3, RGBA.hex(0xC0986A))
            c.thickLine(60, 46 + b, 62, 38 + b, 5, jacket)
            c.fillRect(58, 34 + b, 7, 6, glove)
            c.thickLine(36, 46 + b, 30, 60 + b, 5, jacket)
            c.fillRect(27, 58 + b, 6, 6, glove)
        }
    }

        // MARK: Bangkok

    /// Elephant with a decorated head cloth. Telegraph: trunk raised and curled. Attack: trunk
    /// sweeps low along the roof, so the runner jumps it.
    private static func drawElephant(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let hide = RGBA.hex(0x7E7886)
        let b = pen.bob
        // Body and four legs with feet.
        c.fillCircle(60, 74 + b, 26, hide)
        c.fillRect(36, 74 + b, 50, 30, hide)
        for x in [36, 50, 66, 76] {
            c.fillRect(x, 98, x == 76 ? 9 : 11, 28, hide)
            c.fillRect(x - 1, 122, (x == 76 ? 9 : 11) + 2, 6, hide)
        }
        // Head and ear.
        c.fillCircle(32, 58 + b, 16, hide)
        c.fillCircle(44, 62 + b, 13, RGBA.hex(0x948E9C))
        // Head cloth with a cap.
        c.fillRect(20, 44 + b, 26, 7, RGBA.hex(0xD0A040))
        c.fillRect(28, 36 + b, 12, 8, RGBA.hex(0xC8404A))
        c.fillCircle(34, 34 + b, 3, RGBA.hex(0xF0D060))
        // Tusk.
        c.thickLine(24, 70 + b, 12, 78 + b, 2, RGBA.hex(0xF0EAD8))
        if striking {
            // Trunk swept low and forward along the roof.
            c.thickLine(26, 66 + b, 20, 96, 7, hide)
            c.thickLine(20, 96, 8, 118, 6, hide)
            c.fillCircle(6, 120, 4, hide)
        } else {
            // Trunk raised and curled up: the classic warning.
            c.thickLine(26, 66 + b, 14, 50 + b, 7, hide)
            c.thickLine(14, 50 + b, 16, 30 + b, 6, hide)
            c.thickLine(16, 30 + b, 30, 24 + b, 5, hide)
            c.fillCircle(31, 28 + b, 3, hide)
        }
        // Tail.
        c.line(86, 66 + b, 92, 88 + b, hide)
        c.line(87, 66 + b, 93, 88 + b, hide)
        c.fillCircle(92, 90 + b, 2, RGBA.hex(0x4E4A56))
    }

    /// Tuk-tuk driver: bright shirt, cap, holding the striped canopy frame of the tuk-tuk.
    /// Telegraph: frame held upright beside him. Attack: the frame is swung out level at a standing
    /// runner's height, canopy hanging, so a slide passes under it.
    private static func drawTukTukDriver(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let shirt = RGBA.hex(0xE8A030)
        let skin = RGBA.hex(0xC8906A)
        let frame = RGBA.hex(0x8A8E98)
        let stripeA = RGBA.hex(0xE0517A)
        let stripeB = RGBA.hex(0xF8D67B)
        let b = pen.bob
        // Trousers and sandals.
        c.fillRect(38, 82, 9, 40, RGBA.hex(0x2A3048))
        c.fillRect(50, 82, 9, 40, RGBA.hex(0x2A3048))
        // Short-sleeved shirt.
        c.fillRect(35, 42 + b, 26, 38, shirt)
        c.fillRect(29, 44 + b, 7, 12, shirt)
        c.fillRect(60, 44 + b, 7, 12, shirt)
        // Neck, head, cap.
        c.fillRect(44, 37 + b, 8, 5, skin)
        c.fillRect(40, 24 + b, 16, 13, skin)
        c.fillRect(37, 18 + b, 22, 6, RGBA.hex(0x2E6A9A))
        c.fillRect(34, 22 + b, 12, 2, RGBA.hex(0x2E6A9A))
        if striking {
            // Arm down, frame swung out level with the striped canopy hanging under it.
            c.thickLine(38, 46 + b, 34, 100, 5, skin)
            c.fillRect(0, 102, 48, 3, frame)
            for x in stride(from: 0, to: 46, by: 6) {
                c.fillRect(x, 105, 3, 7, ((x / 6) % 2 == 0) ? stripeA : stripeB)
                c.fillRect(x + 3, 105, 3, 7, ((x / 6) % 2 == 0) ? stripeB : stripeA)
            }
            c.fillRect(31, 98, 7, 8, skin)
        } else {
            // Frame held upright, canopy rolled.
            c.fillRect(60, 6 + b, 3, 60, frame)
            for y in stride(from: 8, to: 44, by: 6) {
                c.fillRect(63, y + b, 6, 3, ((y / 6) % 2 == 0) ? stripeA : stripeB)
            }
            c.thickLine(60, 46 + b, 61, 40 + b, 5, shirt)
            c.fillRect(57, 36 + b, 8, 7, skin)
        }
    }

}

// MARK: - Pen

/// Drawing target for a character plus its seeded bob.
final class CharacterPen {
    let canvas: PixelCanvas
    /// Seeded one-pixel vertical bob.
    var bob = 0

    init(canvas: PixelCanvas) {
        self.canvas = canvas
    }
}

extension PixelCanvas {
    /// Scanline fill of a simple polygon.
    func fillPolygon(_ points: [(Int, Int)], _ color: RGBA) {
        guard points.count >= 3 else { return }
        let minY = max(0, points.map(\.1).min() ?? 0)
        let maxY = min(height - 1, points.map(\.1).max() ?? 0)
        guard minY <= maxY else { return }
        for y in minY...maxY {
            var xs: [Int] = []
            for i in 0..<points.count {
                let (x0, y0) = points[i]
                let (x1, y1) = points[(i + 1) % points.count]
                if (y0 <= y && y1 > y) || (y1 <= y && y0 > y) {
                    let x = x0 + (y - y0) * (x1 - x0) / (y1 - y0)
                    xs.append(x)
                }
            }
            xs.sort()
            var i = 0
            while i + 1 < xs.count {
                hLine(xs[i], y, xs[i + 1] - xs[i] + 1, color)
                i += 2
            }
        }
    }

    /// Line with a square brush of `thickness`.
    func thickLine(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ thickness: Int, _ color: RGBA) {
        let r = max(0, thickness / 2)
        var x = x0, y = y0
        let dx = abs(x1 - x0), dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            fillRect(x - r, y - r, r * 2 + 1, r * 2 + 1, color)
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }
}

extension CityCharacterArt {
    /// Crisp anticipation glints on `.telegraph` and dynamic motion smears / impact bursts on `.attack`
    /// tailored to each character's attack shape so every city's figure reads unmistakably at full speed.
    private static func drawActionEffects(
        _ ch: CityCharacter,
        pose: CityCharacterPose,
        into pixels: inout [UInt8],
        width: Int,
        palette p: CityArtPalette,
        bob b: Int
    ) {
        var s = Stamp(pixels: pixels, width: width)
        let white = RGBA.hex(0xFFFFFF)
        let gold = RGBA.hex(0xFFE87C)
        let accent = p.accent

        switch pose {
        case .telegraph:
            // Crisp four-point anticipation glint near the striker's eye / weapon wind-up.
            let (gx, gy): (Int, Int)
            switch ch.attack {
            case .heldAtStandingHeight: (gx, gy) = (26, 44 + b)
            case .lowSweepOrBodyBlock: (gx, gy) = (24, 62 + b)
            case .markOnRoof: (gx, gy) = (26, 48 + b)
            }
            s.hLine(gx - 5, gy, 11, gold)
            s.vLine(gx, gy - 5, 11, gold)
            s.hLine(gx - 3, gy, 7, white)
            s.vLine(gx, gy - 3, 7, white)
            s.put(gx - 2, gy - 2, accent)
            s.put(gx + 2, gy + 2, accent)
            // Secondary subtle eye/edge sparkle.
            s.hLine(gx + 10, gy - 12, 5, white)
            s.vLine(gx + 12, gy - 14, 5, white)

        case .attack:
            switch ch.attack {
            case .heldAtStandingHeight:
                // Sharp horizontal slash smear + speed dashes across the standing-height band (rows 100..115).
                s.hLine(2, 102, 34, white)
                s.hLine(0, 103, 40, gold)
                s.hLine(4, 104, 30, accent)
                s.hLine(6, 112, 26, accent)
                s.hLine(10, 113, 20, white)
                // Crisp tip flash star on the left striking edge.
                s.hLine(2, 108, 9, white)
                s.vLine(6, 104, 9, white)
                s.put(4, 106, gold); s.put(8, 110, gold)
                // Trailing motion ticks behind the weapon swing.
                for y in [101, 107, 114] {
                    s.hLine(36, y, 10, white)
                    s.hLine(48, y, 5, accent)
                }

            case .lowSweepOrBodyBlock:
                // Ground shockwave smear + flying gravel sparks across rows 114..127.
                s.hLine(0, 118, 38, gold)
                s.hLine(2, 119, 34, white)
                s.hLine(0, 124, 44, accent)
                s.hLine(4, 125, 36, white)
                // Curved dust/impact spray kicking up on the left.
                for (dx, dy) in [(3, 114), (7, 111), (11, 115), (16, 112), (22, 116)] {
                    s.block(dx, dy, 2, 2, white)
                    s.put(dx + 1, dy + 2, gold)
                }
                s.line(0, 126, 8, 116, white)
                s.line(6, 126, 15, 117, accent)

            case .markOnRoof:
                // Radiant downward stomp/flash burst beams targeting the marked roof patch.
                s.line(18, 86, 6, 122, gold)
                s.line(22, 86, 14, 122, white)
                s.line(26, 86, 26, 122, accent)
                s.hLine(2, 120, 32, gold)
                s.hLine(0, 122, 36, white)
                s.hLine(4, 124, 28, accent)
                for (sx, sy) in [(4, 115), (12, 112), (20, 114), (28, 113)] {
                    s.block(sx, sy, 2, 2, white)
                    s.put(sx, sy - 2, gold)
                }
            }
        }
        pixels = s.pixels
    }
}

extension CityCharacterArt.Stamp {
    /// Circle outline stamped after the silhouette pass.
    mutating func strokeish(_ cx: Int, _ cy: Int, _ radius: Int, _ color: RGBA) {
        for degrees in stride(from: 0, to: 360, by: 12) {
            let a = Double(degrees) * .pi / 180
            put(cx + Int((Double(radius) * cos(a)).rounded()), cy + Int((Double(radius) * sin(a)).rounded()), color)
        }
    }

    /// Rectangle outline stamped after the silhouette pass.
    mutating func strokeRectish(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
        hLine(x, y, w, color)
        hLine(x, y + h - 1, w, color)
        vLine(x, y, h, color)
        vLine(x + w - 1, y, h, color)
    }
}

extension CityArtPixels {
    /// Shades every opaque region as a rounded volume lit from the upper left: a highlight just
    /// inside the top and left edges, a mid tone, a dithered transition, and shade along the
    /// bottom and right edges. Pixels are grouped by exact colour, so each flat shape the artist
    /// drew gets its own ramp and small details keep their colour.
    static func volume(_ pixels: inout [UInt8], width: Int, height: Int) {
        let source = pixels
        func key(_ x: Int, _ y: Int) -> UInt32? {
            guard x >= 0, y >= 0, x < width, y < height else { return nil }
            let i = (y * width + x) * 4
            guard source[i + 3] > 200 else { return nil }
            return UInt32(source[i]) << 24 | UInt32(source[i + 1]) << 16 | UInt32(source[i + 2]) << 8 | UInt32(source[i + 3])
        }
        /// Distance from this pixel to the nearest pixel of another colour or transparency, walking
        /// in one direction, capped.
        func distance(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int, _ me: UInt32) -> Int {
            var d = 1
            while d <= 4 {
                if key(x + dx * d, y + dy * d) != me { return d }
                d += 1
            }
            return 5
        }
        for y in 0..<height {
            for x in 0..<width {
                guard let me = key(x, y) else { continue }
                let up = min(distance(x, y, 0, -1, me), distance(x, y, -1, 0, me))
                let down = min(distance(x, y, 0, 1, me), distance(x, y, 1, 0, me))
                let i = (y * width + x) * 4
                let r = Int(source[i]), g = Int(source[i + 1]), b = Int(source[i + 2])
                // Translucent pixels (beams, glows) keep their flat colour.
                guard source[i + 3] == 255 else { continue }
                var lit = 0, dark = 0
                if up == 1 && down > 2 {
                    lit = 34
                } else if up == 2 && down > 3 {
                    lit = 16
                } else if down == 1 && up > 2 {
                    dark = 36
                } else if down == 2 && up > 3 {
                    dark = (x + y) % 2 == 0 ? 22 : 8
                } else if down == 1 && up <= 2 {
                    dark = 18
                }
                if lit > 0 {
                    pixels[i] = UInt8(min(255, r + (255 - r) * lit / 100))
                    pixels[i + 1] = UInt8(min(255, g + (255 - g) * lit / 100))
                    pixels[i + 2] = UInt8(min(255, b + (255 - b) * lit / 100))
                } else if dark > 0 {
                    pixels[i] = UInt8(r * (100 - dark) / 100)
                    pixels[i + 1] = UInt8(g * (100 - dark) / 100)
                    pixels[i + 2] = UInt8(b * (100 - dark) / 100)
                }
            }
        }
    }
}
