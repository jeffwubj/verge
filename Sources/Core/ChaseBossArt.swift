import CoreGraphics
import Foundation
import UIKit

/// The poses the chasing boss is drawn in.
public enum ChaseBossPose: Hashable, Sendable {
    case idle
    /// One frame of the four-frame run cycle.
    case run(Int)
    case jump
    case grab
    /// Standing over the caught runner, laughing.
    case laugh
    /// Arms up, out of breath, after giving up.
    case giveUp

    public static let runFrameCount = 4
}

/// Deterministic pixel art for the boss in a suit (西服老板) who chases the runner.
///
/// Drawn in code like the city characters: a `PixelCanvas`, a one-pixel dark outline, and a
/// face stamped after the outline. No image files. The canvas is 48x64 at scale 1 and the
/// figure faces right, toward the runner he is chasing. Feet sit on the bottom row, except
/// in the jump pose where the tucked legs end a few rows up.
public enum ChaseBossArt {
    public static let canvas = CGSize(width: 48, height: 64)
    /// World size of the sprite: two screen points per art pixel.
    public static let spriteSize = CGSize(width: 96, height: 128)

    private static let ink = RGBA.hex(0x14121A)
    private static let suit = RGBA.hex(0x2C3350)
    private static let suitDark = RGBA.hex(0x1E2338)
    private static let shirt = RGBA.hex(0xF2F2EE)
    private static let tie = RGBA.hex(0xC8283C)
    private static let skin = RGBA.hex(0xF0BE96)
    private static let skinShade = RGBA.hex(0xD49A74)
    private static let hair = RGBA.hex(0x2A2228)
    private static let trousers = RGBA.hex(0x232842)
    private static let shoe = RGBA.hex(0x3A2418)
    private static let lens = RGBA.hex(0xFFFFFF)

    /// Same inputs always produce the same pixels.
    public static func image(pose: ChaseBossPose) -> UIImage {
        let c = PixelCanvas(width: Int(canvas.width), height: Int(canvas.height))
        switch pose {
        case .idle:
            drawBody(c, bob: 0, lean: 0)
            drawHead(c, x: 20, y: 6)
            drawLegs(c, frontThigh: (30, 47, 5, 10), frontShin: (30, 56, 5, 7), backThigh: (18, 47, 5, 10), backShin: (18, 56, 5, 7))
            drawArm(c, from: (32, 25), to: (34, 33), hand: (33, 34))
            drawArm(c, from: (18, 25), to: (16, 33), hand: (15, 34), back: true)
        case .run(let frame):
            drawRun(c, frame: ((frame % ChaseBossPose.runFrameCount) + ChaseBossPose.runFrameCount) % ChaseBossPose.runFrameCount)
        case .jump:
            drawBody(c, bob: -4, lean: 2)
            drawHead(c, x: 22, y: 2)
            // Legs tucked up under the body, knees forward.
            drawLegs(c, frontThigh: (28, 43, 9, 5), frontShin: (33, 47, 5, 7), backThigh: (16, 43, 8, 5), backShin: (14, 47, 5, 6))
            drawArm(c, from: (33, 21), to: (40, 13), hand: (40, 10))
            drawArm(c, from: (19, 21), to: (12, 26), hand: (10, 28), back: true)
        case .grab:
            drawBody(c, bob: 0, lean: 4)
            drawHead(c, x: 24, y: 6)
            drawLegs(c, frontThigh: (31, 47, 6, 9), frontShin: (34, 55, 5, 8), backThigh: (17, 47, 6, 9), backShin: (12, 55, 5, 8))
            // Both arms reach forward at chest height, hands open.
            drawArm(c, from: (34, 25), to: (44, 23), hand: (45, 20), tall: true)
            drawArm(c, from: (22, 25), to: (38, 29), hand: (40, 27), back: true, tall: true)
        case .laugh:
            // Victory hoist: head tipped back laughing, BOTH arms raised straight overhead holding the runner!
            drawBody(c, bob: 0, lean: 0)
            drawHead(c, x: 19, y: 5)
            drawLegs(c, frontThigh: (30, 47, 5, 10), frontShin: (30, 56, 5, 7), backThigh: (18, 47, 5, 10), backShin: (18, 56, 5, 7))
            drawArm(c, from: (32, 24), to: (36, 5), hand: (34, 2), tall: true)
            drawArm(c, from: (18, 24), to: (14, 5), hand: (14, 2), back: true, tall: true)
        case .giveUp:
            drawBody(c, bob: 2, lean: 0)
            drawHead(c, x: 20, y: 9)
            drawLegs(c, frontThigh: (30, 49, 5, 9), frontShin: (30, 57, 5, 6), backThigh: (18, 49, 5, 9), backShin: (18, 57, 5, 6))
            drawArm(c, from: (32, 27), to: (38, 20), hand: (38, 16))
            drawArm(c, from: (18, 27), to: (12, 20), hand: (11, 16), back: true)
        }
        guard var pixels = CityArtPixels.buffer(of: c) else { return c.image() ?? UIImage() }
        CityArtPixels.outline(&pixels, width: c.width, height: c.height, ink: ink)
        drawFace(pose: pose, into: &pixels, width: c.width)
        return CityArtPixels.image(pixels, width: c.width, height: c.height) ?? UIImage()
    }

    public static func opaquePixelCount(_ image: UIImage) -> Int {
        CityArtPixels.opaqueCount(image)
    }

    // MARK: - Run cycle

    /// Four frames: contact, passing, the opposite contact, passing again. The body bobs one
    /// pixel on the passing frames so the cycle reads at speed.
    private static func drawRun(_ c: PixelCanvas, frame: Int) {
        let bob = frame % 2 == 1 ? -1 : 0
        drawBody(c, bob: bob, lean: 3)
        drawHead(c, x: 23, y: 6 + bob)
        switch frame {
        case 0:
            // Front leg stretched ahead, back leg trailing with the toe down.
            drawLegs(c, frontThigh: (31, 47, 6, 8), frontShin: (35, 54, 5, 9), backThigh: (17, 47, 6, 8), backShin: (11, 54, 5, 8))
            c.fillRect(9, 61, 5, 2, shoe)
            drawArm(c, from: (33, 25 + bob), to: (40, 30 + bob), hand: (41, 31 + bob))
            drawArm(c, from: (20, 25 + bob), to: (13, 29 + bob), hand: (11, 30 + bob), back: true)
        case 1:
            // Back leg swinging through under the body, front foot planted.
            drawLegs(c, frontThigh: (30, 46, 6, 9), frontShin: (31, 54, 5, 9), backThigh: (19, 46, 6, 8), backShin: (22, 53, 5, 7))
            drawArm(c, from: (33, 24 + bob), to: (37, 30 + bob), hand: (37, 32 + bob))
            drawArm(c, from: (20, 24 + bob), to: (16, 30 + bob), hand: (15, 32 + bob), back: true)
        case 2:
            drawLegs(c, frontThigh: (29, 47, 6, 8), frontShin: (33, 54, 5, 9), backThigh: (16, 47, 6, 8), backShin: (10, 53, 5, 8))
            c.fillRect(8, 60, 5, 2, shoe)
            drawArm(c, from: (33, 25 + bob), to: (27, 31 + bob), hand: (25, 32 + bob))
            drawArm(c, from: (20, 25 + bob), to: (26, 29 + bob), hand: (28, 30 + bob), back: true)
        default:
            drawLegs(c, frontThigh: (28, 46, 6, 8), frontShin: (26, 53, 5, 7), backThigh: (19, 46, 6, 9), backShin: (18, 54, 5, 9))
            drawArm(c, from: (33, 24 + bob), to: (31, 31 + bob), hand: (30, 33 + bob))
            drawArm(c, from: (20, 24 + bob), to: (23, 30 + bob), hand: (24, 32 + bob), back: true)
        }
    }

    // MARK: - Parts

    /// Jacket with a shirt front and tie. `lean` shifts the shoulders forward.
    private static func drawBody(_ c: PixelCanvas, bob: Int, lean: Int) {
        let top = 22 + bob
        // Jacket.
        c.fillRect(15 + lean, top, 20, 16, suit)
        c.fillRect(14 + lean, top + 2, 22, 12, suit)
        // Lapels and shirt.
        c.fillRect(23 + lean, top, 5, 12, shirt)
        c.fillRect(21 + lean, top, 2, 8, suitDark)
        c.fillRect(28 + lean, top, 2, 8, suitDark)
        // Tie with a knot.
        c.fillRect(25 + lean, top + 1, 2, 2, tie)
        c.fillRect(25 + lean, top + 3, 2, 8, tie)
        // Jacket hem and belt line.
        c.fillRect(15 + lean, top + 16, 21, 9, suit)
        c.fillRect(15 + lean, top + 16, 21, 1, suitDark)
        // Jacket tail flapping behind while leaning.
        if lean > 0 { c.fillRect(12 + lean, top + 18, 4, 6, suitDark) }
    }

    private static func drawHead(_ c: PixelCanvas, x: Int, y: Int) {
        // Balding head: bare crown, hair at the back and sides.
        c.fillRect(x, y + 2, 13, 13, skin)
        c.fillRect(x + 1, y, 10, 3, skin)
        c.fillRect(x - 1, y + 3, 3, 10, hair)
        c.fillRect(x, y + 1, 3, 3, hair)
        c.fillRect(x + 10, y + 12, 3, 3, skinShade) // jaw
        // Collar.
        c.fillRect(x + 2, y + 15, 9, 2, shirt)
    }

    private static func drawLegs(_ c: PixelCanvas, frontThigh: (Int, Int, Int, Int), frontShin: (Int, Int, Int, Int),
                                 backThigh: (Int, Int, Int, Int), backShin: (Int, Int, Int, Int)) {
        c.fillRect(backThigh.0, backThigh.1, backThigh.2, backThigh.3, suitDark)
        c.fillRect(backShin.0, backShin.1, backShin.2, backShin.3, suitDark)
        c.fillRect(backShin.0, backShin.1 + backShin.3, backShin.2 + 2, 2, shoe)
        c.fillRect(frontThigh.0, frontThigh.1, frontThigh.2, frontThigh.3, trousers)
        c.fillRect(frontShin.0, frontShin.1, frontShin.2, frontShin.3, trousers)
        c.fillRect(frontShin.0, frontShin.1 + frontShin.3, frontShin.2 + 2, 2, shoe)
    }

    private static func drawArm(_ c: PixelCanvas, from: (Int, Int), to: (Int, Int), hand: (Int, Int), back: Bool = false, tall: Bool = false) {
        c.thickLine(from.0, from.1, to.0, to.1, 4, back ? suitDark : suit)
        c.fillRect(hand.0 - 1, hand.1 - 1, 4, tall ? 5 : 4, back ? skinShade : skin)
    }

    /// Face stamped after the outline: sunglasses and a frown, looking right.
    private static func drawFace(pose: ChaseBossPose, into pixels: inout [UInt8], width: Int) {
        let headX: Int
        let headY: Int
        switch pose {
        case .idle, .giveUp: headX = 20; headY = pose == .giveUp ? 9 : 6
        case .run(let frame): headX = 23; headY = 6 + (frame % 2 == 1 ? -1 : 0)
        case .jump: headX = 22; headY = 2
        case .grab: headX = 24; headY = 6
        case .laugh: headX = 19; headY = 5
        }
        func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
            for py in y..<(y + h) { for px in x..<(x + w) { CityArtPixels.put(&pixels, width: width, x: px, y: py, color: color) } }
        }
        // Sunglasses with a glint, and the brow above them.
        block(headX + 3, headY + 5, 10, 3, ink)
        block(headX + 6, headY + 5, 1, 3, RGBA.hex(0x5A6070))
        block(headX + 10, headY + 6, 2, 1, lens)
        block(headX + 4, headY + 4, 9, 1, hair)
        // Frown, an open shout while grabbing, or a wide laugh.
        if pose == .laugh {
            block(headX + 6, headY + 9, 7, 4, ink)
            block(headX + 7, headY + 9, 5, 1, lens)
        } else if pose == .grab {
            block(headX + 8, headY + 10, 4, 3, ink)
        } else {
            block(headX + 8, headY + 11, 4, 1, ink)
            block(headX + 7, headY + 12, 1, 1, ink)
        }
    }
}
