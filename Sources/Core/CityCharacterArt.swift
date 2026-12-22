import CoreGraphics
import Foundation
import UIKit

// MARK: - Characters

/// The two iconic figures each city can field. Silhouettes only; no names are drawn.
public enum CityCharacter: String, CaseIterable, Sendable {
    case ladyLiberty
    case giantApe
    case starSilhouette
    case palmGiant
    case seaLion
    case bridgeGiant
    case tallHero
    case broadRival
    case royalGuard
    case clockTowerGiant
    case mosaicDragon
    case basilicaGiant
    case giantPanda
    case templeOfHeavenGiant
    case qipaoSilhouette
    case pearlTowerGiant
    case elephant
    case templeGiant

    public var city: GameCity {
        switch self {
        case .ladyLiberty, .giantApe: return .newYork
        case .starSilhouette, .palmGiant: return .losAngeles
        case .seaLion, .bridgeGiant: return .sanFrancisco
        case .tallHero, .broadRival: return .tokyo
        case .royalGuard, .clockTowerGiant: return .london
        case .mosaicDragon, .basilicaGiant: return .barcelona
        case .giantPanda, .templeOfHeavenGiant: return .beijing
        case .qipaoSilhouette, .pearlTowerGiant: return .shanghai
        case .elephant, .templeGiant: return .bangkok
        }
    }

    /// The two characters for `city`, in catalog order.
    public static func characters(for city: GameCity) -> [CityCharacter] {
        allCases.filter { $0.city == city }
    }

    /// How this figure's attack reaches the runner. The pose art matches the kind.
    public var attack: CityCharacterAttack {
        switch self {
        case .ladyLiberty, .bridgeGiant, .tallHero, .royalGuard, .templeOfHeavenGiant, .qipaoSilhouette:
            // Something held out level with a standing runner: slide under it.
            return .heldAtStandingHeight
        case .giantApe, .palmGiant, .seaLion, .clockTowerGiant, .mosaicDragon, .giantPanda, .elephant:
            // A limb or body swept low across the roof: jump it.
            return .lowSweepOrBodyBlock
        case .starSilhouette, .broadRival, .basilicaGiant, .pearlTowerGiant, .templeGiant:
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
/// Not wired into gameplay. A later change asks for a texture with
/// `image(character:pose:seed:)` and swaps `telegraph` for `attack` when the encounter
/// moves from its warning window to its strike. Canvas is 96x128 at scale 1; feet sit on
/// the bottom row. Every figure faces left, toward the oncoming runner.
///
/// Readability rules: each figure is drawn as a flat body colour with a one-pixel dark
/// outline, a contrasting eye or accent, and a pose change large enough to read at speed.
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
        // Outline and face are stamped onto the rendered pixels, then wrapped back into an image.
        guard let flat = CityArtPixels.buffer(of: c) else { return c.image() ?? UIImage() }
        var pixels = flat
        CityArtPixels.outline(&pixels, width: c.width, height: c.height, ink: palette.ink)
        drawFace(character, pose: pose, into: &pixels, width: c.width, palette: palette, bob: pen.bob)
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
        case .starSilhouette: drawStar(striking: striking, pen: pen, p: p)
        case .palmGiant: drawPalmGiant(striking: striking, pen: pen, p: p)
        case .seaLion: drawSeaLion(striking: striking, pen: pen, p: p)
        case .bridgeGiant: drawBridgeGiant(striking: striking, pen: pen, p: p)
        case .tallHero: drawTallHero(striking: striking, pen: pen, p: p)
        case .broadRival: drawBroadRival(striking: striking, pen: pen, p: p)
        case .royalGuard: drawRoyalGuard(striking: striking, pen: pen, p: p)
        case .clockTowerGiant: drawClockTower(striking: striking, pen: pen, p: p)
        case .mosaicDragon: drawMosaicDragon(striking: striking, pen: pen, p: p, rng: &rng)
        case .basilicaGiant: drawBasilica(striking: striking, pen: pen, p: p)
        case .giantPanda: drawPanda(striking: striking, pen: pen, p: p)
        case .templeOfHeavenGiant: drawTempleOfHeaven(striking: striking, pen: pen, p: p)
        case .qipaoSilhouette: drawQipao(striking: striking, pen: pen, p: p)
        case .pearlTowerGiant: drawPearlTower(striking: striking, pen: pen, p: p)
        case .elephant: drawElephant(striking: striking, pen: pen, p: p)
        case .templeGiant: drawTempleGiant(striking: striking, pen: pen, p: p)
        }
    }

    // MARK: Faces
    //
    // Faces are stamped after the outline so they stay crisp, at positions that follow each pose.
    // The star silhouette has no face at all.

    private static func drawFace(_ ch: CityCharacter, pose: CityCharacterPose, into pixels: inout [UInt8], width: Int, palette p: CityArtPalette, bob b: Int) {
        let eye = RGBA.hex(0xFFFFFF)
        let pupil = p.ink
        func put(_ x: Int, _ y: Int, _ color: RGBA) {
            CityArtPixels.put(&pixels, width: width, x: x, y: y, color: color)
        }
        /// Two square eyes with pupils toward the runner (left).
        func eyes(_ x1: Int, _ x2: Int, _ y: Int, size: Int = 3) {
            for x in [x1, x2] {
                for dy in 0..<size { for dx in 0..<size { put(x + dx, y + dy, eye) } }
                put(x, y + size / 2, pupil)
            }
        }
        func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
            for py in y..<(y + h) { for px in x..<(x + w) { put(px, py, color) } }
        }
        let striking = pose == .attack
        let dy = b
        switch ch {
        case .ladyLiberty: eyes(40, 47, 31 + dy)
        case .giantApe: eyes(36, 46, 40 + dy)
        case .starSilhouette: break
        case .palmGiant: eyes(46, 53, 60 + dy)
        case .seaLion:
            if striking { eyes(12, 19, 103) } else { eyes(41, 49, 40 + dy) }
            // Nose.
            if striking { block(5, 106, 3, 2, pupil) } else { block(44, 48 + dy, 4, 2, pupil) }
        case .bridgeGiant: eyes(44, 52, 22 + dy)
        case .tallHero: eyes(39, 47, 27 + dy)
        case .broadRival:
            let crouch = striking ? 6 : 0
            eyes(36, 49, 37 + dy + crouch)
        case .royalGuard: eyes(42, 50, 40 + dy)
        case .clockTowerGiant: break // the clock face is drawn with the body
        case .mosaicDragon:
            let headY = striking ? 70 : 40
            eyes(14, 22, headY - 6 + dy)
            block(5, headY + 2 + dy, 2, 2, pupil) // nostril
        case .basilicaGiant: eyes(42, 52, 96 + dy)
        case .giantPanda:
            if striking {
                block(28, 88, 9, 9, pupil); block(58, 88, 9, 9, pupil)
                block(31, 91, 3, 3, eye); block(61, 91, 3, 3, eye)
                block(44, 100, 5, 3, pupil)
            } else {
                block(30, 44 + dy, 9, 9, pupil); block(46, 44 + dy, 9, 9, pupil)
                block(32, 47 + dy, 3, 3, eye); block(48, 47 + dy, 3, 3, eye)
            }
        case .templeOfHeavenGiant: eyes(42, 52, 94 + dy)
        case .qipaoSilhouette: eyes(41, 48, 27 + dy)
        case .pearlTowerGiant: eyes(43, 52, 45 + dy)
        case .elephant: eyes(27, 27, 54 + dy, size: 4)
        case .templeGiant: eyes(40, 52, 96 + dy)
        }
    }

    // MARK: New York

    /// Robed figure with a spiked crown. Telegraph: torch raised high. Attack: torch held out level.
    private static func drawLadyLiberty(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let copper = RGBA.hex(0x5FA38C)
        let copperDark = RGBA.hex(0x3E7563)
        let b = pen.bob
        // Robe.
        for y in 44..<126 {
            let t = y - 44
            let half = 10 + t * 18 / 82
            c.hLine(48 - half, y + b > 127 ? 127 : y, half * 2, copper)
        }
        // Fold shading.
        for x in stride(from: 30, to: 68, by: 8) { c.vLine(x, 70, 56, copperDark) }
        // Head.
        c.fillRect(38, 26 + b, 18, 18, copper)
        // Crown: seven spikes.
        for i in 0..<7 {
            let x = 32 + i * 5
            c.line(47, 30 + b, x, 14 + b, copper)
            c.line(47, 30 + b, x + 1, 14 + b, copper)
            c.fillRect(x - 1, 12 + b, 3, 3, copper)
        }
        // Tablet arm on the right.
        c.fillRect(60, 50 + b, 8, 26, copper)
        c.fillRect(62, 44 + b, 14, 22, RGBA.hex(0xD9C27A))
        // Torch arm.
        if striking {
            // Arm straight out to the left at standing height, torch flame at the tip.
            c.fillRect(8, 58 + b, 32, 6, copper)
            c.fillRect(4, 54 + b, 6, 12, RGBA.hex(0x8A6A3A))
            c.fillTriangleUp(x: 0, y: 42 + b, width: 12, height: 12, color: RGBA.hex(0xF2A33A))
            c.fillTriangleUp(x: 3, y: 46 + b, width: 6, height: 8, color: RGBA.hex(0xFFE08A))
        } else {
            // Arm raised straight up, flame above the crown line.
            c.fillRect(30, 8 + b, 6, 44, copper)
            c.fillRect(28, 4 + b, 10, 6, RGBA.hex(0x8A6A3A))
            c.fillTriangleUp(x: 26, y: 0, width: 14, height: 6, color: RGBA.hex(0xF2A33A))
        }
        // Pedestal feet.
        c.fillRect(24, 122, 48, 6, RGBA.hex(0x8C8478))
    }

    /// Huge shoulders, long arms, small head. Telegraph: both fists raised. Attack: one arm sweeps low.
    private static func drawGiantApe(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let fur = RGBA.hex(0x3A2E2A)
        let chest = RGBA.hex(0x6B564C)
        let b = pen.bob
        // Body.
        c.fillCircle(48, 70 + b, 28, fur)
        c.fillRect(22, 70 + b, 52, 40, fur)
        c.fillCircle(48, 80 + b, 16, chest)
        // Head with brow ridge.
        c.fillCircle(44, 38 + b, 14, fur)
        c.fillRect(30, 34 + b, 28, 5, RGBA.hex(0x2A201C))
        c.fillCircle(42, 46 + b, 8, chest)
        // Legs.
        c.fillRect(26, 104, 14, 24, fur)
        c.fillRect(54, 104, 14, 24, fur)
        if striking {
            // Left arm swept low across the roof toward the runner.
            c.line(26, 64 + b, 4, 112, fur)
            c.line(27, 65 + b, 5, 113, fur)
            for t in 0..<8 { c.line(26 - t * 2, 64 + t * 6 + b, 30 - t * 2, 66 + t * 6 + b, fur) }
            c.fillCircle(6, 116, 7, fur)
            // Right arm braced.
            c.fillRect(72, 66 + b, 12, 40, fur)
            c.fillCircle(78, 108 + b, 7, fur)
        } else {
            // Both fists raised overhead, chest out.
            c.fillRect(8, 20 + b, 12, 50, fur)
            c.fillCircle(14, 16 + b, 9, fur)
            c.fillRect(74, 20 + b, 12, 50, fur)
            c.fillCircle(80, 16 + b, 9, fur)
        }
    }

    // MARK: Los Angeles

    /// Five-point star on a pedestal, no face. Telegraph: star leans back and dims. Attack: a beam held level.
    private static func drawStar(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let gold = striking ? RGBA.hex(0xFFD24A) : RGBA.hex(0xD8A93A)
        let b = pen.bob
        // Pedestal with a blank plaque.
        c.fillRect(30, 104, 36, 8, RGBA.hex(0x8C8478))
        c.fillRect(34, 112, 28, 16, RGBA.hex(0x6E675E))
        c.fillRect(40, 116, 16, 6, RGBA.hex(0xB8B0A4))
        // Legs.
        c.fillRect(38, 86 + b, 7, 20, gold)
        c.fillRect(51, 86 + b, 7, 20, gold)
        // Star body, tilted back in the telegraph.
        let cx = striking ? 46 : 52
        fillStar(c, cx: cx, cy: 52 + b, outer: 34, inner: 14, color: gold)
        if striking {
            // Spotlight thrown down onto a wide patch of roof to the left.
            for i in 0..<28 {
                let half = 2 + i / 4
                c.vLine(cx - 18 - i / 2, 64 + b + i, half, RGBA.rgb(255, 240, 170, 180))
            }
            c.fillRect(0, 118, 34, 6, RGBA.hex(0xFFE08A))
            c.fillRect(4, 116, 26, 2, RGBA.hex(0xFFF6C8))
        } else {
            // Lamp raised, the patch not yet lit.
            c.line(cx + 20, 60 + b, cx + 34, 40 + b, gold)
            c.line(cx + 21, 60 + b, cx + 35, 40 + b, gold)
            c.fillCircle(cx + 35, 38 + b, 5, RGBA.hex(0xFFF4C0))
        }
    }

    private static func fillStar(_ c: PixelCanvas, cx: Int, cy: Int, outer: Int, inner: Int, color: RGBA) {
        var points: [(Int, Int)] = []
        for i in 0..<10 {
            let r = i % 2 == 0 ? outer : inner
            let a = -Double.pi / 2 + Double(i) * .pi / 5
            points.append((cx + Int((Double(r) * cos(a)).rounded()), cy + Int((Double(r) * sin(a)).rounded())))
        }
        c.fillPolygon(points, color)
    }

    /// Tall palm with a face on the trunk. Telegraph: fronds lifted. Attack: fronds sweep low.
    private static func drawPalmGiant(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let trunk = RGBA.hex(0x8A6844)
        let frond = RGBA.hex(0x3F8A4E)
        let b = pen.bob
        // Trunk, slightly curved.
        for y in 40..<128 {
            let x = 48 + (y - 40) / 12
            c.fillRect(x - 5, y, 11, 1, trunk)
            if y % 6 == 0 { c.hLine(x - 5, y, 11, RGBA.hex(0x6A4E30)) }
        }
        // Crown.
        c.fillCircle(48, 40 + b, 8, frond)
        if striking {
            // Fronds swept down and left, low over the roof.
            for (dx, dy) in [(-40, 60), (-44, 70), (-36, 80), (-42, 50)] {
                c.thickLine(48, 40 + b, 48 + dx, 40 + dy, 3, frond)
            }
            c.thickLine(48, 40 + b, 80, 30 + b, 3, frond)
        } else {
            // Fronds lifted high, fanned upward.
            for (dx, dy) in [(-30, -20), (-16, -32), (4, -34), (22, -26), (34, -12), (-38, -4)] {
                c.thickLine(48, 40 + b, 48 + dx, 40 + dy + b, 3, frond)
            }
        }
        // Coconuts.
        c.fillCircle(42, 48 + b, 3, RGBA.hex(0x5A3E22))
        c.fillCircle(54, 48 + b, 3, RGBA.hex(0x5A3E22))
    }

    // MARK: San Francisco

    /// Sea lion on a pier plank. Telegraph: rears up tall. Attack: flops flat as a body block.
    private static func drawSeaLion(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let hide = RGBA.hex(0x6A4A34)
        let belly = RGBA.hex(0x9A7454)
        let b = pen.bob
        // Pier plank.
        c.fillRect(4, 120, 88, 8, RGBA.hex(0x7A6248))
        for x in stride(from: 8, to: 92, by: 12) { c.vLine(x, 120, 8, RGBA.hex(0x5A4632)) }
        if striking {
            // Flat body stretched across the roof, head low at the left.
            c.fillCircle(60, 108, 26, hide)
            c.fillRect(14, 100, 50, 20, hide)
            c.fillCircle(16, 108, 10, hide)
            c.fillRect(20, 110, 40, 8, belly)
            // Tail flippers to the right.
            c.fillTriangleUp(x: 80, y: 104, width: 14, height: 16, color: hide)
            // Front flipper slapping forward.
            c.thickLine(40, 112, 10, 118, 4, hide)
            // Whiskers.
            c.hLine(2, 110, 8, p.light)
        } else {
            // Reared up on front flippers, head high.
            c.fillCircle(56, 96, 24, hide)
            c.fillRect(40, 50 + b, 24, 50, hide)
            c.fillCircle(50, 44 + b, 14, hide)
            c.fillRect(44, 70 + b, 14, 40, belly)
            c.thickLine(44, 100, 30, 118, 5, hide)
            c.thickLine(60, 100, 74, 118, 5, hide)
            c.hLine(40, 52 + b, 8, p.light)
        }
    }

    /// Suspension bridge tower with a face. Telegraph: cables pulled taut and glowing. Attack: a cable snaps down onto the roof.
    private static func drawBridgeGiant(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let orange = RGBA.hex(0xD2543E)
        let b = pen.bob
        // Two legs and cross braces.
        c.fillRect(30, 20 + b, 10, 108, orange)
        c.fillRect(58, 20 + b, 10, 108, orange)
        for y in stride(from: 44, to: 120, by: 18) {
            c.fillRect(30, y + b > 127 ? 127 : y, 38, 4, orange)
            c.line(40, y, 58, y + 16, orange)
            c.line(58, y, 40, y + 16, orange)
        }
        // Top cap with the face.
        c.fillRect(26, 14 + b, 46, 22, orange)
        // Main cables.
        if striking {
            // Cable pulled taut across the roof at standing height. A slide clears it.
            c.fillRect(0, 108, 96, 3, RGBA.hex(0xF2C14E))
            c.fillRect(0, 107, 96, 1, RGBA.hex(0xFFE08A))
        } else {
            // Cables drawn taut and lifted, humming.
            c.line(30, 22 + b, 0, 4 + b, RGBA.hex(0xF2C14E))
            c.line(68, 22 + b, 95, 4 + b, RGBA.hex(0xF2C14E))
            for x in stride(from: 4, to: 30, by: 6) { c.vLine(x, 22 - (30 - x) * 18 / 30 + b, 8, p.glow) }
        }
        // Deck.
        c.fillRect(0, 100, 96, 6, orange)
        c.fillRect(20, 122, 58, 6, RGBA.hex(0x6E675E))
    }

    // MARK: Tokyo (original figures)

    /// Original tall, slim hero: long coat, swept-back hair crest, staff. Not based on any published character.
    /// Telegraph: staff raised behind. Attack: staff thrust out level.
    private static func drawTallHero(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let coat = RGBA.hex(0x2E7C8C)
        let hair = RGBA.hex(0xE8E4F0)
        let b = pen.bob
        // Legs.
        c.fillRect(40, 92, 6, 36, RGBA.hex(0x1E2A3A))
        c.fillRect(50, 92, 6, 36, RGBA.hex(0x1E2A3A))
        // Long coat to the knees, narrow.
        c.fillRect(36, 40 + b, 24, 56, coat)
        c.fillRect(34, 40 + b, 4, 40, RGBA.hex(0x1F5A66))
        // Coat tail flaring back.
        c.fillPolygon([(36, 80 + b), (30, 104), (40, 96)], coat)
        // Head.
        c.fillRect(38, 20 + b, 18, 18, RGBA.hex(0xF0C8A0))
        // Swept-back hair crest.
        c.fillPolygon([(36, 26 + b), (40, 12 + b), (60, 8 + b), (54, 18 + b), (66, 16 + b), (56, 24 + b)], hair)
        // Scarf.
        c.fillRect(38, 38 + b, 20, 4, RGBA.hex(0xE0B040))
        c.fillPolygon([(56, 38 + b), (74, 44 + b), (70, 50 + b), (56, 42 + b)], RGBA.hex(0xE0B040))
        if striking {
            // Staff thrust level toward the runner at standing height.
            c.fillRect(0, 58 + b, 40, 3, RGBA.hex(0xC8A060))
            c.fillRect(32, 54 + b, 6, 10, RGBA.hex(0xF0C8A0))
        } else {
            // Staff raised behind the shoulder.
            c.line(56, 60 + b, 80, 10 + b, RGBA.hex(0xC8A060))
            c.line(57, 60 + b, 81, 10 + b, RGBA.hex(0xC8A060))
            c.fillRect(52, 56 + b, 6, 8, RGBA.hex(0xF0C8A0))
        }
    }

    /// Original broad rival: wide shoulders, heavy brow, wrapped forearms. Telegraph: crouches. Attack: a speech balloon lands on the roof.
    private static func drawBroadRival(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let vest = RGBA.hex(0x8C2E3A)
        let skin = RGBA.hex(0xC89070)
        let b = pen.bob
        let crouch = striking ? 6 : 0
        // Legs planted wide.
        c.fillRect(22, 96 + crouch, 14, 32 - crouch, RGBA.hex(0x2A2430))
        c.fillRect(60, 96 + crouch, 14, 32 - crouch, RGBA.hex(0x2A2430))
        // Wide torso.
        c.fillRect(18, 44 + b + crouch, 60, 54, vest)
        c.fillRect(40, 44 + b + crouch, 16, 54, skin)
        // Head, heavy brow, shaved sides with a top knot.
        c.fillRect(32, 24 + b + crouch, 30, 22, skin)
        c.fillRect(30, 30 + b + crouch, 34, 4, RGBA.hex(0x2A1C18))
        c.fillRect(44, 16 + b + crouch, 8, 10, RGBA.hex(0x2A1C18))
        // Both fists stay up. The attack is the balloon, not a sweep.
        c.fillRect(4, 40 + b, 14, 34, skin)
        c.fillRect(4, 36 + b, 14, 8, RGBA.hex(0xE8E0D0))
        c.fillRect(78, 40 + b, 14, 34, skin)
        c.fillRect(78, 36 + b, 14, 8, RGBA.hex(0xE8E0D0))
        if striking {
            // Huge speech balloon dropped onto the roof to the left.
            c.fillRect(0, 96, 36, 22, RGBA.hex(0xF4F0E4))
            c.fillRect(2, 98, 32, 18, RGBA.hex(0xFFFFFF))
            c.fillPolygon([(28, 116), (34, 126), (22, 116)], RGBA.hex(0xF4F0E4))
            c.fillRect(6, 104, 8, 3, RGBA.hex(0x2A2430))
            c.fillRect(16, 104, 12, 3, RGBA.hex(0x2A2430))
        }
    }

    // MARK: London

    /// Guard in a tall bearskin. Telegraph: rifle shouldered upright. Attack: rifle held level across the runner.
    private static func drawRoyalGuard(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let tunic = RGBA.hex(0xB8282E)
        let b = pen.bob
        // Trousers.
        c.fillRect(38, 86, 8, 42, RGBA.hex(0x1E2230))
        c.fillRect(50, 86, 8, 42, RGBA.hex(0x1E2230))
        c.vLine(48, 86, 42, RGBA.hex(0xB8282E))
        // Tunic with white belt.
        c.fillRect(34, 50 + b, 28, 38, tunic)
        c.fillRect(34, 70 + b, 28, 4, RGBA.hex(0xF0F0F0))
        for y in stride(from: 54, to: 68, by: 4) { c.set(48, y + b, RGBA.hex(0xF0D060)) }
        // Head.
        c.fillRect(40, 34 + b, 16, 16, RGBA.hex(0xE8B890))
        // Bearskin.
        c.fillRect(36, 8 + b, 24, 28, RGBA.hex(0x1A1A1E))
        c.fillRect(38, 4 + b, 20, 6, RGBA.hex(0x1A1A1E))
        c.vLine(48, 36 + b, 10, RGBA.hex(0xD0A040)) // chin strap
        if striking {
            // Rifle level, bayonet toward the runner.
            c.fillRect(4, 60 + b, 40, 3, RGBA.hex(0x3A2A1A))
            c.fillRect(0, 60 + b, 6, 2, RGBA.hex(0xC0C4CC))
            c.fillRect(40, 56 + b, 6, 8, RGBA.hex(0xE8B890))
        } else {
            // Rifle upright at the shoulder.
            c.fillRect(64, 14 + b, 3, 60, RGBA.hex(0x3A2A1A))
            c.fillRect(64, 4 + b, 2, 10, RGBA.hex(0xC0C4CC))
            c.fillRect(60, 50 + b, 6, 8, RGBA.hex(0xE8B890))
        }
    }

    /// Clock tower with a face in the clock. Telegraph: hands spin and the bell glows. Attack: the pendulum sweeps low.
    private static func drawClockTower(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let stone = RGBA.hex(0xC8B48A)
        let b = pen.bob
        // Shaft.
        c.fillRect(32, 40 + b, 34, 88, stone)
        for y in stride(from: 70, to: 124, by: 12) { c.hLine(32, y, 34, RGBA.hex(0xA8946A)) }
        c.fillRect(28, 120, 42, 8, RGBA.hex(0x8C7A5A))
        // Belfry and spire.
        c.fillRect(30, 26 + b, 38, 14, stone)
        c.fillTriangleUp(x: 28, y: 6 + b, width: 42, height: 20, color: RGBA.hex(0x4A6A5A))
        c.vLine(49, 0 + b, 8, RGBA.hex(0xD0B050))
        // Clock.
        c.fillCircle(49, 52 + b, 13, RGBA.hex(0xF4EEDC))
        c.strokeCircle(49, 52 + b, 13, RGBA.hex(0x2A2A30))
        if striking {
            // Hands at the strike.
            c.line(49, 52 + b, 49, 42 + b, RGBA.hex(0x2A2A30))
            c.line(49, 52 + b, 58, 52 + b, RGBA.hex(0x2A2A30))
            // Pendulum swung low across the roof. A jump clears the bob.
            c.line(49, 40 + b, 8, 112, RGBA.hex(0x8C7A5A))
            c.line(50, 40 + b, 9, 112, RGBA.hex(0x8C7A5A))
            c.fillCircle(8, 114, 10, RGBA.hex(0xC8A040))
            c.fillCircle(8, 114, 4, RGBA.hex(0xF0D060))
        } else {
            // Hands whirling (drawn as a blur cross), bell swinging inside the belfry.
            c.line(42, 45 + b, 56, 59 + b, RGBA.hex(0x2A2A30))
            c.line(56, 45 + b, 42, 59 + b, RGBA.hex(0x2A2A30))
            c.fillCircle(49, 33 + b, 4, RGBA.hex(0xF0D060))
        }
    }

    // MARK: Barcelona

    /// Mosaic lizard-dragon on a bench curve. Telegraph: coils and raises its head. Attack: tail sweeps low.
    private static func drawMosaicDragon(striking: Bool, pen: CharacterPen, p: CityArtPalette, rng: inout CityArtRNG) {
        let c = pen.canvas
        let tile = RGBA.hex(0x3FA0A8)
        let b = pen.bob
        // Body: an arc of mosaic.
        for i in 0..<40 {
            let x = 30 + i
            let y = 96 - Int(18.0 * sin(Double(i) / 40.0 * .pi))
            c.fillCircle(x + 10, y + b, 9, tile)
        }
        // Legs.
        c.fillRect(36, 100, 6, 20, tile)
        c.fillRect(66, 100, 6, 20, tile)
        // Head at the left, raised when telegraphing.
        let headY = striking ? 70 : 40
        c.fillCircle(22, headY + b, 12, tile)
        c.fillRect(4, headY - 2 + b, 14, 8, tile)
        c.fillTriangleUp(x: 14, y: headY - 18 + b, width: 8, height: 8, color: RGBA.hex(0xE8B23A))
        c.fillTriangleUp(x: 24, y: headY - 18 + b, width: 8, height: 8, color: RGBA.hex(0xE8B23A))
        // Neck.
        c.thickLine(30, headY + 8 + b, 40, 90 + b, 6, tile)
        if striking {
            // Tail swept low to the left along the roof.
            c.thickLine(70, 96 + b, 40, 116, 5, tile)
            c.thickLine(40, 116, 2, 118, 4, tile)
        } else {
            // Tail curled up high behind.
            c.thickLine(70, 96 + b, 86, 70 + b, 5, tile)
            c.thickLine(86, 70 + b, 76, 50 + b, 4, tile)
        }
        // Mosaic speckles along the body arc, seeded.
        let painted = CityArtPixels.buffer(of: c) ?? []
        for _ in 0..<40 {
            let x = rng.int(30..<80)
            let y = rng.int(76..<104)
            if !painted.isEmpty, c.isPainted(x, y, in: painted) {
                c.set(x, y, rng.chance(0.5) ? RGBA.hex(0xE8B23A) : RGBA.hex(0xE0607A))
            }
        }
    }

    /// Cluster of tapering spires with a face. Telegraph: spires rise and glow. Attack: a spire tips and stamps the roof.
    private static func drawBasilica(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let stone = RGBA.hex(0xD8B890)
        let b = pen.bob
        // Base.
        c.fillRect(24, 80 + b, 50, 48, stone)
        c.fillRect(20, 120, 58, 8, RGBA.hex(0x9A8060))
        // Spires of different heights, the tallest in the middle.
        let heights = [30, 44, 60, 46, 32]
        for (i, h) in heights.enumerated() {
            let x = 24 + i * 10
            let lift = striking ? 0 : 6
            c.fillRect(x, 80 - h - lift + b, 9, h + lift, stone)
            c.fillTriangleUp(x: x - 1, y: 80 - h - lift - 10 + b, width: 11, height: 10, color: RGBA.hex(0xE8B23A))
            c.fillCircle(x + 4, 80 - h - lift - 12 + b, 2, RGBA.hex(0xC8404A))
        }
        if striking {
            // A loose spire tipped over onto the roof to the left.
            c.fillPolygon([(22, 116), (26, 124), (2, 126), (0, 120)], stone)
            c.fillTriangleUp(x: 0, y: 110, width: 8, height: 8, color: RGBA.hex(0xE8B23A))
            c.line(4, 106, 0, 100, p.glow)
            c.line(14, 108, 18, 102, p.glow)
        }
    }

    // MARK: Beijing

    /// Giant panda. Telegraph: stands up tall. Attack: rolls forward as a body block.
    private static func drawPanda(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let white = RGBA.hex(0xF0F0EC)
        let black = RGBA.hex(0x1C1C20)
        let b = pen.bob
        if striking {
            // Rolled into a ball, low and wide.
            c.fillCircle(48, 100, 26, white)
            c.fillCircle(30, 92, 9, black)
            c.fillCircle(66, 92, 9, black)
            c.fillRect(30, 110, 36, 12, black)
            c.fillCircle(22, 104, 6, white)
            // Motion ticks behind.
            c.hLine(78, 96, 10, p.trim)
            c.hLine(82, 104, 8, p.trim)
        } else {
            // Standing tall.
            c.fillCircle(44, 84 + b, 26, white)
            c.fillRect(24, 100, 14, 28, black)
            c.fillRect(54, 100, 14, 28, black)
            c.fillCircle(42, 50 + b, 20, white)
            c.fillCircle(26, 34 + b, 7, black)
            c.fillCircle(58, 34 + b, 7, black)
            c.fillRect(18, 62 + b, 10, 30, black)
            c.fillRect(60, 62 + b, 10, 30, black)
            c.fillCircle(42, 58 + b, 3, black) // nose
        }
    }

    /// Triple-eaved round hall with a face. Telegraph: eaves lift. Attack: the gate beam drops to standing height.
    private static func drawTempleOfHeaven(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let blue = RGBA.hex(0x2A5AA8)
        let red = RGBA.hex(0xA8302A)
        let b = pen.bob
        let lift = striking ? 0 : 5
        // Marble terrace.
        c.fillRect(14, 112, 68, 6, RGBA.hex(0xE8E4DC))
        c.fillRect(20, 118, 56, 10, RGBA.hex(0xD0CCC4))
        // Round red wall with the face.
        c.fillRect(28, 84 + b, 40, 28, red)
        // Three blue eaves, each wider than the one above.
        for (i, w) in [30, 44, 58].enumerated() {
            let y = 30 + i * 18 - lift + b
            c.fillPolygon([(48 - w / 2, y + 8), (48 + w / 2, y + 8), (48 + w / 2 - 4, y), (48 - w / 2 + 4, y)], blue)
            c.hLine(48 - w / 2, y + 8, w, RGBA.hex(0xD0B050))
            c.fillRect(48 - w / 2 + 6, y + 9, w - 12, 8, red)
        }
        // Finial.
        c.fillCircle(48, 20 - lift + b, 4, RGBA.hex(0xD0B050))
        c.vLine(48, 22 - lift + b, 8, RGBA.hex(0xD0B050))
        if striking {
            // Gate beam dropped across the roof at standing height. A slide clears it.
            c.fillRect(0, 108, 96, 5, RGBA.hex(0xA8302A))
            c.fillRect(0, 107, 96, 1, RGBA.hex(0xD0B050))
        }
    }

    // MARK: Shanghai

    /// Slim figure in a high-collar dress with a side slit and a hair bun. Telegraph: fan raised. Attack: fan snapped open level.
    private static func drawQipao(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let silk = RGBA.hex(0xC8304A)
        let b = pen.bob
        // Dress: fitted, flaring slightly, hem to the ankle with a slit.
        for y in 42..<124 {
            let t = y - 42
            let half = 8 + t / 10
            c.hLine(48 - half, y, half * 2, silk)
        }
        c.fillRect(46, 104, 4, 20, RGBA.hex(0xF0C8A0)) // slit
        // Collar.
        c.fillRect(42, 38 + b, 12, 6, silk)
        c.hLine(42, 38 + b, 12, RGBA.hex(0xF0D060))
        // Head and bun.
        c.fillRect(40, 22 + b, 16, 16, RGBA.hex(0xF0C8A0))
        c.fillRect(38, 18 + b, 20, 8, RGBA.hex(0x1A1A20))
        c.fillCircle(56, 20 + b, 5, RGBA.hex(0x1A1A20))
        // Blossom pattern.
        for (x, y) in [(42, 60), (52, 76), (44, 92)] { c.fillRect(x, y, 3, 3, RGBA.hex(0xF0D060)) }
        if striking {
            // Fan snapped open, held level toward the runner.
            for i in 0..<9 {
                let a = Double.pi * (0.55 + Double(i) * 0.1)
                c.line(36, 60 + b, 36 + Int(26 * cos(a)), 60 + b + Int(26 * sin(a)), i % 2 == 0 ? RGBA.hex(0xF0E0B0) : RGBA.hex(0xE0A040))
            }
            c.fillRect(32, 56 + b, 6, 8, RGBA.hex(0xF0C8A0))
        } else {
            // Closed fan raised beside the head.
            c.line(58, 56 + b, 70, 20 + b, RGBA.hex(0xE0A040))
            c.line(59, 56 + b, 71, 20 + b, RGBA.hex(0xE0A040))
            c.fillRect(56, 52 + b, 6, 8, RGBA.hex(0xF0C8A0))
        }
    }

    /// Tower with three spheres and a face in the middle sphere. Telegraph: spheres pulse. Attack: the lowest sphere drops and marks the roof.
    private static func drawPearlTower(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let pearl = RGBA.hex(0xD8507A)
        let b = pen.bob
        let pulse = striking ? 0 : 2
        // Columns.
        c.fillRect(36, 70 + b, 6, 58, RGBA.hex(0xB8B0C0))
        c.fillRect(56, 70 + b, 6, 58, RGBA.hex(0xB8B0C0))
        c.fillRect(30, 122, 38, 6, RGBA.hex(0x8C8494))
        // Spheres.
        c.fillCircle(49, 92 + b, 16 + pulse, pearl)
        c.fillCircle(49, 48 + b, 13 + pulse, pearl)
        c.fillCircle(49, 20 + b, 7 + pulse, pearl)
        c.vLine(49, 0, 14, RGBA.hex(0xB8B0C0))
        if striking {
            // A sphere dropped onto the roof to the left.
            c.fillCircle(12, 116, 10, pearl)
            c.line(6, 104, 2, 98, p.glow)
            c.line(18, 104, 22, 98, p.glow)
        }
    }

    // MARK: Bangkok

    /// Elephant with a decorated head cloth. Telegraph: trunk raised and curled. Attack: trunk sweeps low.
    private static func drawElephant(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let hide = RGBA.hex(0x7A7480)
        let b = pen.bob
        // Body and legs.
        c.fillCircle(58, 76 + b, 26, hide)
        c.fillRect(34, 76 + b, 50, 30, hide)
        c.fillRect(36, 100, 10, 28, hide)
        c.fillRect(50, 100, 10, 28, hide)
        c.fillRect(66, 100, 10, 28, hide)
        c.fillRect(76, 100, 8, 28, hide)
        // Head and ear.
        c.fillCircle(34, 60 + b, 16, hide)
        c.fillCircle(44, 62 + b, 12, RGBA.hex(0x8E8894))
        // Head cloth.
        c.fillRect(24, 44 + b, 22, 6, RGBA.hex(0xD0A040))
        c.fillRect(30, 38 + b, 10, 6, RGBA.hex(0xC8404A))
        // Tusk.
        c.line(24, 70 + b, 14, 76 + b, RGBA.hex(0xF0EAD8))
        c.line(24, 71 + b, 14, 77 + b, RGBA.hex(0xF0EAD8))
        if striking {
            // Trunk swept low and forward along the roof.
            c.thickLine(26, 66 + b, 16, 100, 5, hide)
            c.thickLine(16, 100, 0, 118, 4, hide)
        } else {
            // Trunk raised and curled up: the classic warning.
            c.thickLine(26, 66 + b, 14, 50 + b, 5, hide)
            c.thickLine(14, 50 + b, 18, 30 + b, 4, hide)
            c.thickLine(18, 30 + b, 30, 26 + b, 4, hide)
        }
        // Tail.
        c.line(84, 70 + b, 92, 90 + b, hide)
    }

    /// Temple with a stepped prang spire and a face. Telegraph: spire glows. Attack: the spire tip falls and marks the roof.
    private static func drawTempleGiant(striking: Bool, pen: CharacterPen, p: CityArtPalette) {
        let c = pen.canvas
        let gold = RGBA.hex(0xD8A840)
        let wall = RGBA.hex(0xE8DCC0)
        let b = pen.bob
        // Base with the face.
        c.fillRect(26, 84 + b, 44, 36, wall)
        c.fillRect(20, 120, 56, 8, RGBA.hex(0x9A8A70))
        // Tiered roof.
        c.fillPolygon([(18, 84 + b), (74, 84 + b), (66, 72 + b), (26, 72 + b)], RGBA.hex(0xC8404A))
        c.hLine(18, 84 + b, 56, gold)
        // Stepped prang.
        for i in 0..<6 {
            let w = 26 - i * 3
            let y = 70 - i * 8 - (striking ? 0 : 4) + b
            c.fillRect(46 - w / 2, y, w, 8, gold)
            c.hLine(46 - w / 2, y, w, RGBA.hex(0xF0D070))
        }
        if striking {
            // Spire tip fallen onto the roof to the left.
            c.fillTriangleUp(x: 2, y: 104, width: 16, height: 20, color: gold)
            c.line(6, 100, 2, 94, p.glow)
            c.line(14, 100, 18, 94, p.glow)
        } else {
            c.fillTriangleUp(x: 42, y: 12 + b, width: 8, height: 10, color: gold)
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
