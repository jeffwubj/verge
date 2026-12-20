import CoreGraphics
import UIKit

/// Original Verge pixel art, drawn at runtime when a bundled PNG is absent.
///
/// Every image uses the same pixel size and sheet layout the game already slices,
/// so callers keep their frame counts. Colors stay neutral so the four theme tints
/// still separate the buildings. Nothing here is traced from external sprites.
enum ProceduralArtGenerator {
    static func image(named name: String) -> UIImage? {
        let key = name.lowercased().hasSuffix(".png") ? String(name.dropLast(4)) : name
        guard let spec = spec(for: key) else { return nil }
        let canvas = PixelCanvas(width: spec.width, height: spec.height)
        spec.draw(canvas)
        return canvas.image()
    }

    // MARK: - Catalog

    private struct Spec {
        let width: Int
        let height: Int
        let draw: (PixelCanvas) -> Void
    }

    private static func spec(for name: String) -> Spec? {
        switch name {
        case "player":
            return Spec(width: 1140, height: 30, draw: drawPlayerSheet)
        case "obstacles":
            return Spec(width: 72, height: 18, draw: drawObstacles)
        case "obstacles2":
            return Spec(width: 36, height: 18, draw: drawObstaclesAlt)
        case "dove":
            return Spec(width: 40, height: 10, draw: drawDoveSheet)
        case "doors":
            return Spec(width: 60, height: 24, draw: drawDoorSheet)
        case "glass":
            return Spec(width: 384, height: 8, draw: drawGlassSheet)
        case "smoke":
            return Spec(width: 128, height: 32, draw: drawSmokeSheet)
        case "bomb":
            return Spec(width: 40, height: 80, draw: drawBombSheet)
        case "walker":
            return Spec(width: 1440, height: 80, draw: drawWalkerSheet)
        case "demo_gibs":
            return Spec(width: 120, height: 20, draw: drawGibSheet)
        case "background-trimmed":
            return Spec(width: 480, height: 48, draw: { drawSkyline($0, seed: 11, tall: false) })
        case "midground1-trimmed":
            return Spec(width: 480, height: 97, draw: { drawSkyline($0, seed: 23, tall: true) })
        case "midground2-trimmed":
            return Spec(width: 480, height: 97, draw: { drawSkyline($0, seed: 41, tall: true) })
        case "mothership", "mothership-filled":
            return Spec(width: 240, height: 40, draw: drawMothership)
        case "dark_tower", "dark_tower-filled":
            return Spec(width: 128, height: 128, draw: drawDarkTower)
        case "jet":
            return Spec(width: 256, height: 128, draw: drawJet)
        case "giant_leg_bottom":
            return Spec(width: 128, height: 512, draw: { drawGiantLeg($0, foot: true) })
        case "giant_leg_top":
            return Spec(width: 128, height: 512, draw: { drawGiantLeg($0, foot: false) })
        case "hall1":
            return Spec(width: 48, height: 16, draw: { drawHallTrim($0, upper: false) })
        case "hall2":
            return Spec(width: 48, height: 16, draw: { drawHallTrim($0, upper: true) })
        case "escape-trimmed-filled":
            return Spec(width: 16, height: 32, draw: drawFireEscape)
        case "ac-trimmed":
            return Spec(width: 19, height: 20, draw: drawAC)
        case "pipe1-left":
            return Spec(width: 13, height: 20, draw: { drawPipeElbow($0, left: true) })
        case "pipe1-right":
            return Spec(width: 12, height: 20, draw: { drawPipeElbow($0, left: false) })
        case "pipe2-left":
            return Spec(width: 15, height: 35, draw: { drawArchPipe($0, side: -1) })
        case "pipe2-middle":
            return Spec(width: 10, height: 11, draw: drawArchCrown)
        case "pipe2-right":
            return Spec(width: 12, height: 35, draw: { drawArchPipe($0, side: 1) })
        case "antenna-left":
            return Spec(width: 18, height: 160, draw: { drawMast($0, style: 0) })
        case "antenna-right":
            return Spec(width: 22, height: 19, draw: drawAntennaFoot)
        case "antenna2-trimmed":
            return Spec(width: 17, height: 160, draw: { drawMast($0, style: 1) })
        case "antenna3-trimmed":
            return Spec(width: 19, height: 160, draw: { drawMast($0, style: 2) })
        case "antenna4-trimmed":
            return Spec(width: 31, height: 120, draw: { drawMast($0, style: 3) })
        case "antenna5-trimmed":
            return Spec(width: 16, height: 120, draw: { drawMast($0, style: 4) })
        case "antenna6-trimmed":
            return Spec(width: 29, height: 156, draw: { drawMast($0, style: 5) })
        case "dishes-trimmed":
            return Spec(width: 39, height: 160, draw: drawDishes)
        case "skylight":
            return Spec(width: 80, height: 20, draw: drawSkylight)
        case "access":
            return Spec(width: 60, height: 30, draw: drawRoofAccess)
        case "reservoir-trimmed":
            return Spec(width: 76, height: 120, draw: drawReservoir)
        case "fence-trimmed":
            return Spec(width: 32, height: 19, draw: drawFence)
        case "crane1":
            return Spec(width: 96, height: 32, draw: drawCraneBeam)
        case "crane2-filled":
            return Spec(width: 32, height: 32, draw: drawCranePost)
        case "crane3":
            return Spec(width: 64, height: 48, draw: drawCraneWeight)
        case "crane4":
            return Spec(width: 48, height: 48, draw: drawCraneCabin)
        case "crane5":
            return Spec(width: 32, height: 64, draw: drawCraneHook)
        case "billboard_post2":
            return Spec(width: 32, height: 16, draw: drawBillboardCollar)
        case "billboard_bottom-left":
            return Spec(width: 31, height: 32, draw: { drawBillboardCorner($0, top: false, left: true) })
        case "billboard_bottom-middle":
            return Spec(width: 32, height: 32, draw: { drawBillboardRail($0, top: false) })
        case "billboard_bottom-right":
            return Spec(width: 31, height: 32, draw: { drawBillboardCorner($0, top: false, left: false) })
        case "billboard_middle-left":
            return Spec(width: 32, height: 32, draw: { drawBillboardSide($0, left: true) })
        case "billboard_middle-right":
            return Spec(width: 32, height: 32, draw: { drawBillboardSide($0, left: false) })
        case "billboard_top-left":
            return Spec(width: 31, height: 32, draw: { drawBillboardCorner($0, top: true, left: true) })
        case "billboard_top-middle":
            return Spec(width: 32, height: 32, draw: { drawBillboardRail($0, top: true) })
        case "billboard_top-right":
            return Spec(width: 31, height: 32, draw: { drawBillboardCorner($0, top: true, left: false) })
        case "billboard_dmg1-filled":
            return Spec(width: 64, height: 64, draw: { drawBillboardDamage($0, style: 0) })
        case "billboard_dmg2-filled":
            return Spec(width: 64, height: 64, draw: { drawBillboardDamage($0, style: 1) })
        case "billboard_dmg3-filled":
            return Spec(width: 64, height: 64, draw: { drawBillboardDamage($0, style: 2) })
        case "billboard_catwalk-left":
            return Spec(width: 16, height: 16, draw: { drawCatwalkEnd($0, left: true) })
        case "billboard_catwalk-middle":
            return Spec(width: 16, height: 13, draw: drawCatwalkMiddle)
        case "billboard_catwalk-right":
            return Spec(width: 16, height: 16, draw: { drawCatwalkEnd($0, left: false) })
        default:
            return numberedSpec(name)
        }
    }

    private static func numberedSpec(_ name: String) -> Spec? {
        if let parsed = parseIndexed(name, prefix: "wall", range: 1...4) {
            return wallSpec(index: parsed.index, part: parsed.part, cracked: parsed.cracked)
        }
        if let parsed = parseIndexed(name, prefix: "roof", range: 1...6) {
            return roofSpec(index: parsed.index, part: parsed.part, cracked: parsed.cracked)
        }
        if let parsed = parseIndexed(name, prefix: "floor", range: 1...2), !parsed.cracked {
            return Spec(width: 16, height: 16, draw: { drawFloor($0, index: parsed.index, part: parsed.part) })
        }
        if let parsed = parseIndexed(name, prefix: "window", range: 1...4), parsed.part == nil, !parsed.cracked {
            return Spec(width: 64, height: 16, draw: { drawWindowStrip($0, index: parsed.index) })
        }
        return nil
    }

    private struct IndexedName {
        let index: Int
        let part: String?
        let cracked: Bool
    }

    private static func parseIndexed(_ name: String, prefix: String, range: ClosedRange<Int>) -> IndexedName? {
        guard name.hasPrefix(prefix) else { return nil }
        var rest = String(name.dropFirst(prefix.count))
        guard let first = rest.first, let index = Int(String(first)), range.contains(index) else { return nil }
        rest.removeFirst()
        var cracked = false
        if rest.hasSuffix("-cracked") {
            cracked = true
            rest = String(rest.dropLast("-cracked".count))
        }
        if rest.isEmpty {
            return IndexedName(index: index, part: nil, cracked: cracked)
        }
        guard rest.hasPrefix("-") else { return nil }
        let part = String(rest.dropFirst())
        guard ["left", "middle", "right"].contains(part) else { return nil }
        return IndexedName(index: index, part: part, cracked: cracked)
    }

    private static func wallSpec(index: Int, part: String?, cracked: Bool) -> Spec? {
        guard let part else { return nil }
        if cracked {
            return Spec(width: 128, height: 16, draw: { canvas in
                for frame in 0..<8 {
                    drawWallTile(canvas, originX: frame * 16, index: index, part: part, crack: frame + 1)
                }
            })
        }
        return Spec(width: 16, height: 16, draw: { drawWallTile($0, originX: 0, index: index, part: part, crack: 0) })
    }

    private static func roofSpec(index: Int, part: String?, cracked: Bool) -> Spec? {
        guard let part else { return nil }
        if cracked {
            return Spec(width: 128, height: 16, draw: { canvas in
                for frame in 0..<8 {
                    drawRoofTile(canvas, originX: frame * 16, index: index, part: part, crack: frame + 1)
                }
            })
        }
        return Spec(width: 16, height: 16, draw: { drawRoofTile($0, originX: 0, index: index, part: part, crack: 0) })
    }
}

// MARK: - Pixel canvas

/// Top-left origin RGBA buffer. Images are scale 1 so SpriteKit slicing stays on pixel bounds.
final class PixelCanvas {
    let width: Int
    let height: Int
    private var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    func set(_ x: Int, _ y: Int, _ color: RGBA) {
        guard x >= 0, y >= 0, x < width, y < height, color.a > 0 else { return }
        let i = (y * width + x) * 4
        if color.a == 255 {
            pixels[i] = color.r
            pixels[i + 1] = color.g
            pixels[i + 2] = color.b
            pixels[i + 3] = 255
            return
        }
        let srcA = Int(color.a)
        let dstA = Int(pixels[i + 3])
        let outA = srcA + dstA * (255 - srcA) / 255
        guard outA > 0 else { return }
        func blend(_ src: UInt8, _ dst: UInt8) -> UInt8 {
            let value = (Int(src) * srcA + Int(dst) * dstA * (255 - srcA) / 255) / outA
            return UInt8(clamping: value)
        }
        pixels[i] = blend(color.r, pixels[i])
        pixels[i + 1] = blend(color.g, pixels[i + 1])
        pixels[i + 2] = blend(color.b, pixels[i + 2])
        pixels[i + 3] = UInt8(clamping: outA)
    }

    func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
        guard w > 0, h > 0 else { return }
        for py in y..<(y + h) {
            for px in x..<(x + w) {
                set(px, py, color)
            }
        }
    }

    func hLine(_ x: Int, _ y: Int, _ w: Int, _ color: RGBA) {
        fillRect(x, y, w, 1, color)
    }

    func vLine(_ x: Int, _ y: Int, _ h: Int, _ color: RGBA) {
        fillRect(x, y, 1, h, color)
    }

    func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ color: RGBA) {
        var x = x0
        var y = y0
        let dx = abs(x1 - x0)
        let dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1
        let sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            set(x, y, color)
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy {
                err += dy
                x += sx
            }
            if e2 <= dx {
                err += dx
                y += sy
            }
        }
    }

    func fillCircle(_ cx: Int, _ cy: Int, _ radius: Int, _ color: RGBA) {
        guard radius >= 0 else { return }
        let r2 = radius * radius
        for y in (cy - radius)...(cy + radius) {
            for x in (cx - radius)...(cx + radius) {
                let dx = x - cx
                let dy = y - cy
                if dx * dx + dy * dy <= r2 {
                    set(x, y, color)
                }
            }
        }
    }

    func strokeRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGBA) {
        hLine(x, y, w, color)
        hLine(x, y + h - 1, w, color)
        vLine(x, y, h, color)
        vLine(x + w - 1, y, h, color)
    }

    func image() -> UIImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }
}

struct RGBA {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8

    static func rgb(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> RGBA {
        RGBA(r: UInt8(clamping: r), g: UInt8(clamping: g), b: UInt8(clamping: b), a: UInt8(clamping: a))
    }
}

// MARK: - Palette

private enum Ink {
    static let void = RGBA.rgb(18, 20, 26)
    static let body = RGBA.rgb(28, 30, 38)
    static let rim = RGBA.rgb(232, 236, 242)
    static let steel = RGBA.rgb(78, 84, 96)
    static let steelDark = RGBA.rgb(46, 50, 60)
    static let steelLight = RGBA.rgb(176, 182, 194)
    static let concrete = RGBA.rgb(132, 136, 146)
    static let concreteDark = RGBA.rgb(92, 96, 108)
    static let concreteLight = RGBA.rgb(188, 192, 202)
    static let mortar = RGBA.rgb(108, 112, 122)
    static let glass = RGBA.rgb(168, 196, 208, 220)
    static let glassDark = RGBA.rgb(74, 102, 118)
    static let pane = RGBA.rgb(214, 226, 232)
    static let rust = RGBA.rgb(122, 78, 58)
    static let ember = RGBA.rgb(214, 96, 48)
    static let warning = RGBA.rgb(214, 176, 64)
    static let smoke = RGBA.rgb(168, 172, 180, 180)
    static let smokeCore = RGBA.rgb(120, 124, 132, 200)
}

// MARK: - Runner

private extension ProceduralArtGenerator {
    static func drawPlayerSheet(_ canvas: PixelCanvas) {
        for frame in 0..<38 {
            drawRunner(canvas, originX: frame * 30, frame: frame)
        }
    }

    /// Side-view runner facing right. Feet sit on the bottom row of the 30×30 cell.
    static func drawRunner(_ canvas: PixelCanvas, originX: Int, frame: Int) {
        let pose = runnerPose(frame)
        let ox = originX
        func plot(_ x: Int, _ y: Int, _ color: RGBA) {
            canvas.set(ox + x, y, color)
        }
        func limb(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ color: RGBA) {
            canvas.line(ox + x0, y0, ox + x1, y1, color)
            canvas.line(ox + x0 + 1, y0, ox + x1 + 1, y1, color)
        }

        // Far limbs first so the near silhouette reads.
        limb(pose.hipX, pose.hipY, pose.backKneeX, pose.backKneeY, Ink.steelDark)
        limb(pose.backKneeX, pose.backKneeY, pose.backFootX, pose.backFootY, Ink.steelDark)
        limb(pose.shoulderX, pose.shoulderY, pose.backHandX, pose.backHandY, Ink.steelDark)

        limb(pose.hipX, pose.hipY, pose.frontKneeX, pose.frontKneeY, Ink.body)
        limb(pose.frontKneeX, pose.frontKneeY, pose.frontFootX, pose.frontFootY, Ink.body)
        canvas.fillRect(ox + pose.frontFootX - 1, pose.frontFootY, 4, 2, Ink.body)
        canvas.fillRect(ox + pose.backFootX - 1, pose.backFootY, 3, 2, Ink.steelDark)

        // Torso.
        canvas.line(ox + pose.hipX, pose.hipY, ox + pose.shoulderX, pose.shoulderY, Ink.body)
        canvas.line(ox + pose.hipX + 1, pose.hipY, ox + pose.shoulderX + 1, pose.shoulderY, Ink.body)
        canvas.line(ox + pose.hipX + 2, pose.hipY, ox + pose.shoulderX + 2, pose.shoulderY, Ink.body)
        canvas.fillCircle(ox + pose.shoulderX + 1, pose.shoulderY, 2, Ink.body)

        // Head with a pale rim so the figure stays readable on tinted roofs.
        canvas.fillCircle(ox + pose.headX, pose.headY, 3, Ink.rim)
        canvas.fillCircle(ox + pose.headX, pose.headY, 2, Ink.body)
        plot(pose.headX + 2, pose.headY, Ink.rim)

        limb(pose.shoulderX + 1, pose.shoulderY, pose.frontHandX, pose.frontHandY, Ink.body)
        plot(pose.frontHandX, pose.frontHandY, Ink.rim)

        // Short coat tail, offset by pose lean.
        canvas.line(ox + pose.hipX, pose.hipY, ox + pose.hipX - 3, pose.hipY + 3, Ink.steel)
    }

    struct RunnerPose {
        var headX: Int
        var headY: Int
        var shoulderX: Int
        var shoulderY: Int
        var hipX: Int
        var hipY: Int
        var frontKneeX: Int
        var frontKneeY: Int
        var frontFootX: Int
        var frontFootY: Int
        var backKneeX: Int
        var backKneeY: Int
        var backFootX: Int
        var backFootY: Int
        var frontHandX: Int
        var frontHandY: Int
        var backHandX: Int
        var backHandY: Int
    }

    static func runnerPose(_ frame: Int) -> RunnerPose {
        if frame <= 15 {
            let phase = Double(frame) / 16.0 * Double.pi * 2
            let swing = Int((sin(phase) * 5).rounded())
            let bob = abs(Int((sin(phase * 2) * 1).rounded()))
            return RunnerPose(
                headX: 16, headY: 5 + bob,
                shoulderX: 15, shoulderY: 10 + bob,
                hipX: 14, hipY: 17 + bob,
                frontKneeX: 15 + swing, frontKneeY: 22,
                frontFootX: 16 + swing, frontFootY: 28,
                backKneeX: 13 - swing, backKneeY: 23,
                backFootX: 12 - swing, backFootY: 28,
                frontHandX: 18 - swing, frontHandY: 16 + bob,
                backHandX: 11 + swing, backHandY: 16 + bob
            )
        }
        if frame <= 19 {
            let t = frame - 16
            return RunnerPose(
                headX: 15, headY: 4,
                shoulderX: 14, shoulderY: 9,
                hipX: 14, hipY: 16 - t,
                frontKneeX: 18, frontKneeY: 20 - t,
                frontFootX: 17, frontFootY: 26 - t,
                backKneeX: 10, backKneeY: 21 - t,
                backFootX: 8, backFootY: 26 - t / 2,
                frontHandX: 19, frontHandY: 8,
                backHandX: 10, backHandY: 12
            )
        }
        if frame <= 26 {
            let t = frame - 20
            let reach = min(3, t)
            return RunnerPose(
                headX: 16, headY: 5,
                shoulderX: 15, shoulderY: 10,
                hipX: 14, hipY: 17,
                frontKneeX: 18, frontKneeY: 22,
                frontFootX: 20, frontFootY: 27,
                backKneeX: 10, backKneeY: 22,
                backFootX: 7, backFootY: 26,
                frontHandX: 20, frontHandY: 14 + reach,
                backHandX: 8, backHandY: 13 + reach
            )
        }
        if frame == 28 {
            // Slide crouch used by PlayerNode.slideFrameIndex.
            return RunnerPose(
                headX: 20, headY: 16,
                shoulderX: 16, shoulderY: 18,
                hipX: 12, hipY: 22,
                frontKneeX: 20, frontKneeY: 24,
                frontFootX: 24, frontFootY: 28,
                backKneeX: 8, backKneeY: 25,
                backFootX: 4, backFootY: 28,
                frontHandX: 22, frontHandY: 22,
                backHandX: 10, backHandY: 24
            )
        }
        let t = frame - 27
        let lean = min(6, t)
        return RunnerPose(
            headX: 16 + lean, headY: 6 + min(4, t),
            shoulderX: 15 + lean, shoulderY: 11 + min(3, t),
            hipX: 13 + lean / 2, hipY: 18,
            frontKneeX: 18 + lean, frontKneeY: 23,
            frontFootX: 20 + lean, frontFootY: 28,
            backKneeX: 10, backKneeY: 23,
            backFootX: 6, backFootY: 28,
            frontHandX: 22, frontHandY: 14 + min(4, t),
            backHandX: 8, backHandY: 12
        )
    }
}

// MARK: - Sheets

private extension ProceduralArtGenerator {
    static func drawObstacles(_ canvas: PixelCanvas) {
        drawCrate(canvas, originX: 0)
        drawVent(canvas, originX: 18)
        drawDrum(canvas, originX: 36)
        drawBarrier(canvas, originX: 54)
    }

    static func drawObstaclesAlt(_ canvas: PixelCanvas) {
        drawPlanter(canvas, originX: 0)
        drawCoil(canvas, originX: 18)
    }

    static func drawCrate(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 2, 6, 14, 12, Ink.rust)
        canvas.strokeRect(originX + 2, 6, 14, 12, Ink.void)
        canvas.hLine(originX + 3, 10, 12, Ink.warning)
        canvas.vLine(originX + 8, 7, 10, Ink.steelDark)
    }

    static func drawVent(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 1, 8, 16, 10, Ink.steel)
        canvas.strokeRect(originX + 1, 8, 16, 10, Ink.void)
        for i in 0..<3 {
            canvas.hLine(originX + 3, 10 + i * 2, 12, Ink.steelLight)
        }
    }

    static func drawDrum(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 4, 5, 10, 13, Ink.steelDark)
        canvas.strokeRect(originX + 4, 5, 10, 13, Ink.void)
        canvas.hLine(originX + 5, 8, 8, Ink.warning)
        canvas.hLine(originX + 5, 13, 8, Ink.steelLight)
    }

    static func drawBarrier(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 1, 10, 16, 4, Ink.steel)
        canvas.fillRect(originX + 2, 7, 3, 11, Ink.steelDark)
        canvas.fillRect(originX + 13, 7, 3, 11, Ink.steelDark)
        canvas.hLine(originX + 3, 11, 12, Ink.warning)
    }

    static func drawPlanter(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 3, 10, 12, 8, Ink.concreteDark)
        canvas.strokeRect(originX + 3, 10, 12, 8, Ink.void)
        canvas.fillRect(originX + 5, 6, 3, 5, Ink.steel)
        canvas.fillRect(originX + 10, 5, 3, 6, Ink.steelLight)
    }

    static func drawCoil(_ canvas: PixelCanvas, originX: Int) {
        canvas.strokeRect(originX + 3, 6, 12, 12, Ink.steelLight)
        canvas.strokeRect(originX + 5, 8, 8, 8, Ink.steel)
        canvas.fillRect(originX + 8, 11, 2, 2, Ink.warning)
    }

    static func drawDoveSheet(_ canvas: PixelCanvas) {
        drawDove(canvas, originX: 0, wing: -2)
        drawDove(canvas, originX: 10, wing: 0)
        drawDove(canvas, originX: 20, wing: 2)
        drawDoveIdle(canvas, originX: 30)
    }

    static func drawDove(_ canvas: PixelCanvas, originX: Int, wing: Int) {
        canvas.fillRect(originX + 3, 5, 5, 2, Ink.rim)
        canvas.set(originX + 8, 5, Ink.body)
        canvas.line(originX + 4, 5, originX + 2, 5 + wing, Ink.steelLight)
        canvas.line(originX + 6, 5, originX + 7, 4 - wing, Ink.rim)
    }

    static func drawDoveIdle(_ canvas: PixelCanvas, originX: Int) {
        canvas.fillRect(originX + 2, 6, 6, 3, Ink.rim)
        canvas.set(originX + 8, 6, Ink.body)
        canvas.set(originX + 4, 9, Ink.steelDark)
        canvas.set(originX + 6, 9, Ink.steelDark)
        canvas.line(originX + 3, 6, originX + 1, 4, Ink.steelLight)
    }

    static func drawDoorSheet(_ canvas: PixelCanvas) {
        for frame in 0..<4 {
            let x = frame * 15
            canvas.fillRect(x + 1, 1, 13, 23, Ink.steelDark)
            canvas.strokeRect(x + 1, 1, 13, 23, Ink.void)
            canvas.fillRect(x + 3, 3, 9, 8, frame == 2 ? Ink.glassDark : Ink.steel)
            if frame == 1 {
                canvas.vLine(x + 7, 3, 18, Ink.steelLight)
            }
            if frame == 3 {
                canvas.hLine(x + 3, 14, 9, Ink.warning)
            }
            canvas.set(x + 11, 13, Ink.warning)
        }
    }

    static func drawGlassSheet(_ canvas: PixelCanvas) {
        for frame in 0..<48 {
            let x = frame * 8
            let kind = frame % 6
            switch kind {
            case 0:
                canvas.line(x + 1, 6, x + 6, 1, Ink.pane)
                canvas.set(x + 3, 3, Ink.glass)
            case 1:
                canvas.fillRect(x + 2, 2, 3, 4, Ink.glass)
                canvas.set(x + 5, 5, Ink.pane)
            case 2:
                canvas.line(x + 1, 1, x + 6, 6, Ink.pane)
                canvas.line(x + 2, 6, x + 5, 2, Ink.glass)
            case 3:
                canvas.fillRect(x + 1, 3, 6, 2, Ink.glass)
            case 4:
                canvas.line(x + 4, 1, x + 2, 6, Ink.pane)
                canvas.set(x + 5, 4, Ink.glass)
            default:
                canvas.set(x + 2, 2, Ink.pane)
                canvas.set(x + 4, 3, Ink.glass)
                canvas.set(x + 3, 5, Ink.pane)
                canvas.set(x + 6, 6, Ink.glass)
            }
        }
    }

    static func drawSmokeSheet(_ canvas: PixelCanvas) {
        for frame in 0..<4 {
            let x = frame * 32
            let grow = 4 + frame * 2
            canvas.fillCircle(x + 16, 20 - frame, grow, Ink.smokeCore)
            canvas.fillCircle(x + 12, 16 - frame, grow - 1, Ink.smoke)
            canvas.fillCircle(x + 20, 15 - frame, max(2, grow - 2), Ink.smoke)
            canvas.fillCircle(x + 16, 12 - frame, max(2, grow - 2), RGBA.rgb(196, 200, 208, 140))
        }
    }

    static func drawBombSheet(_ canvas: PixelCanvas) {
        drawBomb(canvas, originY: 0, spent: false)
        drawBomb(canvas, originY: 40, spent: true)
    }

    static func drawBomb(_ canvas: PixelCanvas, originY: Int, spent: Bool) {
        let body = spent ? Ink.steelDark : Ink.steel
        canvas.fillRect(14, originY + 10, 12, 22, body)
        canvas.fillCircle(20, originY + 10, 6, body)
        canvas.fillRect(17, originY + 4, 6, 4, Ink.steelDark)
        canvas.line(12, originY + 28, 16, originY + 32, Ink.rust)
        canvas.line(28, originY + 28, 24, originY + 32, Ink.rust)
        if spent {
            canvas.line(16, originY + 16, 24, originY + 26, Ink.ember)
            canvas.line(24, originY + 16, 16, originY + 26, Ink.ember)
        } else {
            canvas.hLine(15, originY + 18, 10, Ink.warning)
            canvas.set(20, originY + 14, Ink.ember)
        }
    }

    static func drawWalkerSheet(_ canvas: PixelCanvas) {
        for frame in 0..<12 {
            drawWalker(canvas, originX: frame * 120, frame: frame)
        }
    }

    static func drawWalker(_ canvas: PixelCanvas, originX: Int, frame: Int) {
        let firing = frame >= 6
        let step = firing ? 0 : (frame % 6)
        let swing = [0, 3, 5, 3, 0, -3][step]
        let ox = originX
        // Legs.
        canvas.line(ox + 52, 48, ox + 46 - swing, 78, Ink.steelDark)
        canvas.line(ox + 53, 48, ox + 47 - swing, 78, Ink.steel)
        canvas.line(ox + 68, 48, ox + 74 + swing, 78, Ink.steelDark)
        canvas.line(ox + 69, 48, ox + 75 + swing, 78, Ink.steel)
        canvas.fillRect(ox + 42 - swing, 76, 10, 3, Ink.void)
        canvas.fillRect(ox + 70 + swing, 76, 10, 3, Ink.void)
        // Hull.
        canvas.fillRect(ox + 40, 28, 40, 22, Ink.steel)
        canvas.strokeRect(ox + 40, 28, 40, 22, Ink.void)
        canvas.fillRect(ox + 48, 18, 24, 12, Ink.steelDark)
        canvas.fillRect(ox + 54, 21, 8, 5, Ink.glass)
        canvas.hLine(ox + 42, 36, 36, Ink.steelLight)
        // Cannon.
        if firing {
            canvas.fillRect(ox + 78, 32, 28, 4, Ink.steelDark)
            let flash = frame % 2 == 0
            if flash {
                canvas.fillRect(ox + 106, 30, 6, 8, Ink.ember)
                canvas.set(ox + 112, 33, Ink.warning)
            }
        } else {
            canvas.fillRect(ox + 78, 34, 18, 3, Ink.steelDark)
        }
    }

    static func drawGibSheet(_ canvas: PixelCanvas) {
        for frame in 0..<6 {
            let x = frame * 20
            switch frame {
            case 0:
                canvas.fillRect(x + 4, 6, 12, 10, Ink.concreteDark)
                canvas.strokeRect(x + 4, 6, 12, 10, Ink.void)
            case 1:
                canvas.line(x + 3, 16, x + 16, 4, Ink.steel)
                canvas.line(x + 4, 16, x + 17, 5, Ink.steelLight)
            case 2:
                canvas.fillRect(x + 6, 4, 8, 14, Ink.rust)
            case 3:
                canvas.fillCircle(x + 10, 11, 6, Ink.concrete)
                canvas.set(x + 8, 9, Ink.concreteLight)
            case 4:
                canvas.strokeRect(x + 5, 5, 10, 10, Ink.steelDark)
                canvas.line(x + 5, 5, x + 15, 15, Ink.steel)
            default:
                canvas.fillRect(x + 3, 8, 14, 6, Ink.steelDark)
                canvas.hLine(x + 4, 9, 12, Ink.warning)
            }
        }
    }
}

// MARK: - Architecture

private extension ProceduralArtGenerator {
    static func drawWallTile(_ canvas: PixelCanvas, originX: Int, index: Int, part: String, crack: Int) {
        let base: RGBA
        switch index {
        case 1: base = Ink.concrete
        case 2: base = Ink.mortar
        case 3: base = Ink.steel
        default: base = Ink.concreteDark
        }
        canvas.fillRect(originX, 0, 16, 16, base)
        switch index {
        case 1:
            canvas.hLine(originX, 7, 16, Ink.concreteDark)
            canvas.vLine(originX + 8, 0, 7, Ink.concreteDark)
            canvas.vLine(originX + 4, 8, 8, Ink.concreteDark)
        case 2:
            for row in 0..<4 {
                let y = row * 4
                canvas.hLine(originX, y, 16, Ink.concreteDark)
                let shift = row % 2 == 0 ? 0 : 4
                canvas.vLine(originX + shift, y, 4, Ink.concreteDark)
                canvas.vLine(originX + shift + 8, y, 4, Ink.concreteDark)
            }
        case 3:
            canvas.vLine(originX + 5, 0, 16, Ink.steelDark)
            canvas.vLine(originX + 10, 0, 16, Ink.steelDark)
            canvas.hLine(originX, 0, 16, Ink.steelLight)
            canvas.set(originX + 2, 4, Ink.steelLight)
            canvas.set(originX + 13, 12, Ink.steelLight)
        default:
            for x in stride(from: 1, to: 16, by: 3) {
                canvas.vLine(originX + x, 0, 16, Ink.concrete)
            }
        }
        if part == "left" {
            canvas.vLine(originX, 0, 16, Ink.concreteLight)
            canvas.vLine(originX + 1, 0, 16, Ink.steelDark)
        } else if part == "right" {
            canvas.vLine(originX + 15, 0, 16, Ink.void)
            canvas.vLine(originX + 14, 0, 16, Ink.steelDark)
        }
        if crack > 0 {
            canvas.line(originX + 2, 1, originX + 6 + crack % 4, 14, Ink.void)
            canvas.line(originX + 9, 2 + crack % 3, originX + 13, 12, Ink.steelDark)
        }
    }

    static func drawRoofTile(_ canvas: PixelCanvas, originX: Int, index: Int, part: String, crack: Int) {
        canvas.fillRect(originX, 0, 16, 16, Ink.concreteDark)
        // Walkable lip along the top of the tile (image top = roof surface).
        canvas.hLine(originX, 0, 16, Ink.concreteLight)
        canvas.hLine(originX, 1, 16, Ink.steelLight)
        switch index {
        case 1:
            canvas.hLine(originX, 4, 16, Ink.concrete)
        case 2:
            for x in stride(from: 0, to: 16, by: 4) {
                canvas.vLine(originX + x, 3, 10, Ink.steel)
            }
        case 3:
            canvas.fillRect(originX + 2, 5, 12, 6, Ink.steelDark)
        case 4:
            canvas.hLine(originX, 6, 16, Ink.rust)
            canvas.hLine(originX, 9, 16, Ink.concrete)
        case 5:
            for x in stride(from: 1, to: 16, by: 3) {
                canvas.set(originX + x, 8, Ink.concreteLight)
            }
        default:
            canvas.strokeRect(originX + 3, 5, 10, 7, Ink.steel)
        }
        canvas.hLine(originX, 15, 16, Ink.void)
        if part == "left" {
            canvas.vLine(originX, 0, 16, Ink.rim)
        } else if part == "right" {
            canvas.vLine(originX + 15, 0, 16, Ink.void)
        }
        if crack > 0 {
            canvas.line(originX + 1, 3, originX + 8, 14, Ink.void)
            canvas.line(originX + 10, 2, originX + 14, 9 + crack % 4, Ink.steelDark)
        }
    }

    static func drawFloor(_ canvas: PixelCanvas, index: Int, part: String?) {
        canvas.fillRect(0, 0, 16, 16, index == 1 ? Ink.concrete : Ink.steel)
        canvas.hLine(0, 0, 16, Ink.concreteLight)
        canvas.hLine(0, 2, 16, Ink.steelDark)
        if index == 2 {
            canvas.hLine(0, 8, 16, Ink.warning)
        }
        if part == "left" {
            canvas.vLine(0, 0, 16, Ink.rim)
        } else if part == "right" {
            canvas.vLine(15, 0, 16, Ink.void)
        }
    }

    static func drawWindowStrip(_ canvas: PixelCanvas, index: Int) {
        canvas.fillRect(0, 0, 64, 16, Ink.concreteDark)
        for cell in 0..<4 {
            let x = cell * 16
            switch index {
            case 1:
                canvas.fillRect(x + 3, 3, 10, 10, Ink.glassDark)
                canvas.strokeRect(x + 3, 3, 10, 10, Ink.steelLight)
                canvas.set(x + 5, 5, Ink.pane)
            case 2:
                canvas.fillRect(x + 6, 2, 4, 12, Ink.glass)
                canvas.vLine(x + 6, 2, 12, Ink.steelLight)
            case 3:
                canvas.fillRect(x + 4, 5, 8, 8, Ink.glassDark)
                canvas.fillCircle(x + 8, 5, 4, Ink.glassDark)
                canvas.set(x + 6, 6, Ink.pane)
            default:
                canvas.fillRect(x + 2, 4, 12, 8, Ink.steel)
                for row in 0..<3 {
                    canvas.hLine(x + 3, 5 + row * 2, 10, Ink.steelLight)
                }
            }
        }
    }

    static func drawHallTrim(_ canvas: PixelCanvas, upper: Bool) {
        canvas.fillRect(0, 0, 48, 16, upper ? Ink.steelDark : Ink.concreteDark)
        canvas.hLine(0, 0, 48, Ink.steelLight)
        if upper {
            for x in stride(from: 4, to: 48, by: 12) {
                canvas.fillRect(x, 4, 6, 8, Ink.glassDark)
            }
        } else {
            canvas.hLine(0, 14, 48, Ink.void)
            for x in stride(from: 0, to: 48, by: 8) {
                canvas.vLine(x, 3, 10, Ink.steel)
            }
        }
    }

    static func drawFireEscape(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 0, 16, 32, RGBA.rgb(0, 0, 0, 0))
        canvas.vLine(2, 0, 32, Ink.steelLight)
        canvas.vLine(13, 0, 32, Ink.steelLight)
        for y in stride(from: 2, to: 32, by: 6) {
            canvas.hLine(2, y, 12, Ink.steel)
        }
    }
}

// MARK: - Rooftop props

private extension ProceduralArtGenerator {
    static func drawAC(_ canvas: PixelCanvas) {
        canvas.fillRect(1, 4, 17, 16, Ink.steel)
        canvas.strokeRect(1, 4, 17, 16, Ink.void)
        canvas.fillCircle(9, 12, 5, Ink.steelDark)
        canvas.strokeRect(4, 7, 11, 10, Ink.steelLight)
        canvas.fillRect(3, 1, 13, 3, Ink.steelDark)
    }

    static func drawPipeElbow(_ canvas: PixelCanvas, left: Bool) {
        let w = canvas.width
        canvas.fillRect(left ? 2 : 0, 8, w - 2, 5, Ink.steel)
        canvas.fillRect(left ? 2 : w - 6, 8, 5, 12, Ink.steelDark)
        canvas.hLine(left ? 2 : 0, 8, w - 2, Ink.steelLight)
    }

    static func drawArchPipe(_ canvas: PixelCanvas, side: Int) {
        let w = canvas.width
        let x = side < 0 ? 4 : 2
        canvas.fillRect(x, 8, 5, 27, Ink.steel)
        canvas.vLine(x, 8, 27, Ink.steelLight)
        canvas.fillRect(side < 0 ? x : 0, 8, side < 0 ? w - x : w - 2, 5, Ink.steelDark)
    }

    static func drawArchCrown(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 4, 10, 5, Ink.steel)
        canvas.hLine(0, 4, 10, Ink.steelLight)
        canvas.fillRect(2, 2, 6, 2, Ink.steelDark)
    }

    static func drawMast(_ canvas: PixelCanvas, style: Int) {
        let w = canvas.width
        let h = canvas.height
        let cx = w / 2
        canvas.vLine(cx, 8, h - 8, Ink.steelLight)
        canvas.vLine(cx + 1, 8, h - 8, Ink.steel)
        canvas.fillRect(cx - 3, h - 4, 7, 4, Ink.steelDark)
        switch style {
        case 0:
            canvas.line(cx, 20, 1, h - 8, Ink.steel)
            canvas.hLine(2, 28, w - 4, Ink.steelLight)
        case 1:
            for y in stride(from: 16, to: h - 12, by: 18) {
                canvas.hLine(cx - 4, y, 9, Ink.steel)
            }
        case 2:
            canvas.fillCircle(cx, 10, 3, Ink.warning)
            canvas.line(cx, 24, 2, 40, Ink.steelLight)
            canvas.line(cx, 24, w - 3, 40, Ink.steelLight)
        case 3:
            canvas.strokeRect(cx - 8, 14, 16, 10, Ink.steelLight)
            canvas.hLine(2, 40, w - 4, Ink.steel)
        case 4:
            canvas.fillRect(cx - 1, 2, 3, 8, Ink.rim)
            canvas.set(cx, 1, Ink.ember)
        default:
            canvas.line(2, h - 10, cx, 12, Ink.steel)
            canvas.line(w - 3, h - 10, cx, 12, Ink.steel)
            canvas.hLine(4, 36, w - 8, Ink.steelLight)
            canvas.fillCircle(cx, 10, 2, Ink.warning)
        }
    }

    static func drawAntennaFoot(_ canvas: PixelCanvas) {
        canvas.fillRect(2, 12, 18, 6, Ink.steelDark)
        canvas.fillRect(8, 4, 6, 10, Ink.steel)
        canvas.hLine(4, 14, 14, Ink.steelLight)
    }

    static func drawDishes(_ canvas: PixelCanvas) {
        canvas.vLine(18, 40, 120, Ink.steel)
        canvas.fillRect(14, 152, 10, 8, Ink.steelDark)
        canvas.fillCircle(20, 28, 14, Ink.steelLight)
        canvas.fillCircle(22, 30, 10, Ink.steelDark)
        canvas.line(20, 28, 30, 22, Ink.rim)
        canvas.fillCircle(12, 70, 8, Ink.steel)
        canvas.fillCircle(13, 71, 5, Ink.steelDark)
    }

    static func drawSkylight(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 8, 80, 12, Ink.steelDark)
        canvas.fillRect(2, 4, 76, 10, Ink.glassDark)
        canvas.strokeRect(2, 4, 76, 10, Ink.steelLight)
        for x in stride(from: 14, to: 76, by: 16) {
            canvas.vLine(x, 4, 10, Ink.steel)
        }
        canvas.hLine(4, 6, 20, Ink.pane)
    }

    static func drawRoofAccess(_ canvas: PixelCanvas) {
        canvas.fillRect(4, 8, 52, 22, Ink.concreteDark)
        canvas.strokeRect(4, 8, 52, 22, Ink.void)
        canvas.fillRect(22, 12, 16, 18, Ink.steelDark)
        canvas.strokeRect(22, 12, 16, 18, Ink.steelLight)
        canvas.set(35, 21, Ink.warning)
        canvas.fillRect(8, 2, 44, 6, Ink.steel)
    }

    static func drawReservoir(_ canvas: PixelCanvas) {
        canvas.fillRect(18, 28, 40, 62, Ink.steel)
        canvas.strokeRect(18, 28, 40, 62, Ink.void)
        canvas.fillRect(22, 18, 32, 12, Ink.steelDark)
        canvas.hLine(20, 40, 36, Ink.steelLight)
        canvas.hLine(20, 70, 36, Ink.steelDark)
        canvas.fillRect(24, 90, 6, 28, Ink.steelDark)
        canvas.fillRect(46, 90, 6, 28, Ink.steelDark)
        canvas.hLine(22, 104, 32, Ink.steel)
        canvas.vLine(38, 8, 12, Ink.steelLight)
    }

    static func drawFence(_ canvas: PixelCanvas) {
        canvas.hLine(0, 1, 32, Ink.steelLight)
        canvas.hLine(0, 17, 32, Ink.steel)
        for x in stride(from: 0, to: 32, by: 4) {
            canvas.vLine(x, 1, 17, Ink.steelLight)
            canvas.line(x, 2, min(31, x + 4), 16, Ink.steel)
        }
    }
}

// MARK: - Crane and billboard

private extension ProceduralArtGenerator {
    static func drawCraneBeam(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 0, 96, 32, Ink.steelDark)
        canvas.hLine(0, 1, 96, Ink.warning)
        canvas.hLine(0, 30, 96, Ink.steel)
        for x in stride(from: 0, to: 96, by: 12) {
            canvas.line(x, 2, x + 12, 29, Ink.steelLight)
            canvas.line(x + 12, 2, x, 29, Ink.steel)
            canvas.vLine(x, 0, 32, Ink.steel)
        }
    }

    static func drawCranePost(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 0, 32, 32, Ink.steelDark)
        canvas.vLine(4, 0, 32, Ink.steelLight)
        canvas.vLine(27, 0, 32, Ink.steelLight)
        canvas.line(4, 0, 27, 31, Ink.steel)
        canvas.line(27, 0, 4, 31, Ink.steel)
        canvas.hLine(4, 0, 24, Ink.steelLight)
        canvas.hLine(4, 31, 24, Ink.steelLight)
    }

    static func drawCraneWeight(_ canvas: PixelCanvas) {
        canvas.fillRect(6, 8, 52, 34, Ink.concreteDark)
        canvas.strokeRect(6, 8, 52, 34, Ink.void)
        canvas.hLine(8, 16, 48, Ink.warning)
        canvas.fillRect(26, 2, 12, 8, Ink.steel)
        canvas.vLine(32, 0, 8, Ink.steelLight)
    }

    static func drawCraneCabin(_ canvas: PixelCanvas) {
        canvas.fillRect(6, 10, 32, 28, Ink.steel)
        canvas.strokeRect(6, 10, 32, 28, Ink.void)
        canvas.fillRect(10, 14, 16, 12, Ink.glass)
        canvas.strokeRect(10, 14, 16, 12, Ink.rim)
        canvas.fillRect(28, 22, 12, 4, Ink.steelDark)
        canvas.fillRect(4, 38, 40, 6, Ink.steelDark)
    }

    static func drawCraneHook(_ canvas: PixelCanvas) {
        canvas.vLine(15, 0, 36, Ink.steelLight)
        canvas.vLine(16, 0, 36, Ink.steel)
        canvas.fillRect(8, 34, 16, 8, Ink.steelDark)
        canvas.strokeRect(8, 34, 16, 8, Ink.steelLight)
        canvas.line(16, 42, 16, 54, Ink.steelLight)
        canvas.line(16, 54, 22, 50, Ink.warning)
    }

    static func drawBillboardCollar(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 4, 32, 8, Ink.steelDark)
        canvas.hLine(0, 4, 32, Ink.steelLight)
        canvas.fillRect(12, 0, 8, 16, Ink.steel)
    }

    static func drawBillboardCorner(_ canvas: PixelCanvas, top: Bool, left: Bool) {
        canvas.fillRect(0, 0, 31, 32, Ink.steelDark)
        let y = top ? 0 : 24
        canvas.fillRect(0, y, 31, 8, Ink.steel)
        canvas.hLine(0, top ? 0 : 31, 31, Ink.steelLight)
        canvas.vLine(left ? 0 : 30, 0, 32, Ink.rim)
        canvas.fillRect(left ? 4 : 18, 10, 8, 12, Ink.concrete)
    }

    static func drawBillboardRail(_ canvas: PixelCanvas, top: Bool) {
        canvas.fillRect(0, 0, 32, 32, Ink.steelDark)
        let y = top ? 0 : 22
        canvas.fillRect(0, y, 32, 10, Ink.steel)
        canvas.hLine(0, top ? 1 : 30, 32, Ink.steelLight)
        for x in stride(from: 2, to: 32, by: 8) {
            canvas.set(x, top ? 6 : 26, Ink.warning)
        }
    }

    static func drawBillboardSide(_ canvas: PixelCanvas, left: Bool) {
        canvas.fillRect(0, 0, 32, 32, Ink.concreteDark)
        canvas.vLine(left ? 2 : 29, 0, 32, Ink.steelLight)
        canvas.vLine(left ? 6 : 25, 0, 32, Ink.steel)
        for y in stride(from: 4, to: 32, by: 8) {
            canvas.hLine(left ? 2 : 20, y, 10, Ink.steelDark)
        }
    }

    static func drawBillboardDamage(_ canvas: PixelCanvas, style: Int) {
        switch style {
        case 0:
            canvas.line(8, 6, 40, 48, Ink.steelDark)
            canvas.line(12, 4, 28, 30, Ink.void)
            canvas.fillRect(30, 28, 10, 6, Ink.concrete)
        case 1:
            canvas.fillCircle(32, 32, 10, RGBA.rgb(40, 42, 50, 160))
            canvas.line(20, 22, 46, 44, Ink.void)
        default:
            canvas.strokeRect(14, 16, 28, 20, Ink.rust)
            canvas.line(14, 16, 42, 36, Ink.steelDark)
        }
    }

    static func drawCatwalkEnd(_ canvas: PixelCanvas, left: Bool) {
        canvas.fillRect(0, 4, 16, 8, Ink.steel)
        canvas.hLine(0, 4, 16, Ink.steelLight)
        canvas.vLine(left ? 1 : 14, 2, 14, Ink.steelDark)
        canvas.fillRect(left ? 0 : 12, 12, 4, 4, Ink.steelDark)
    }

    static func drawCatwalkMiddle(_ canvas: PixelCanvas) {
        canvas.fillRect(0, 2, 16, 8, Ink.steel)
        canvas.hLine(0, 2, 16, Ink.steelLight)
        canvas.hLine(0, 9, 16, Ink.steelDark)
        canvas.vLine(0, 2, 8, Ink.steelDark)
    }
}

// MARK: - Atmosphere and set pieces

private extension ProceduralArtGenerator {
    static func drawSkyline(_ canvas: PixelCanvas, seed: Int, tall: Bool) {
        let w = canvas.width
        let h = canvas.height
        var x = 0
        var cursor = seed
        while x < w {
            cursor = cursor &* 1103515245 &+ 12345
            let bw = 10 + (cursor >> 16) % (tall ? 28 : 18)
            cursor = cursor &* 1103515245 &+ 12345
            let maxH = tall ? h - 8 : h - 6
            let bh = 8 + (cursor >> 16) % max(1, maxH - 8)
            let top = h - bh
            let shade = tall ? Ink.steel : Ink.steelDark
            canvas.fillRect(x, top, min(bw, w - x), bh, shade)
            if tall {
                var wy = top + 3
                while wy < h - 3 {
                    var wx = x + 2
                    while wx < min(w, x + bw - 2) {
                        if (wx + wy + seed) % 3 != 0 {
                            canvas.set(wx, wy, Ink.glassDark)
                        }
                        wx += 3
                    }
                    wy += 4
                }
            }
            if bh > (tall ? 40 : 22) {
                canvas.vLine(min(w - 1, x + bw / 2), max(0, top - 6), 6, Ink.steelLight)
            }
            x += bw + 1
        }
        // Ground the strip and close the right edge against the left so tiles meet.
        canvas.hLine(0, h - 1, w, tall ? Ink.steelDark : Ink.void)
        canvas.vLine(w - 1, h - 10, 10, tall ? Ink.steel : Ink.steelDark)
    }

    static func drawMothership(_ canvas: PixelCanvas) {
        canvas.fillRect(28, 18, 184, 10, Ink.steelDark)
        canvas.fillRect(70, 10, 100, 10, Ink.steel)
        canvas.fillRect(100, 4, 40, 8, Ink.steelDark)
        canvas.hLine(40, 20, 160, Ink.steelLight)
        for x in stride(from: 48, to: 196, by: 16) {
            canvas.set(x, 24, Ink.glass)
        }
        canvas.line(28, 22, 8, 30, Ink.steel)
        canvas.line(212, 22, 232, 30, Ink.steel)
    }

    static func drawDarkTower(_ canvas: PixelCanvas) {
        canvas.fillRect(48, 16, 32, 112, Ink.void)
        canvas.fillRect(40, 28, 48, 16, Ink.steelDark)
        canvas.fillRect(54, 4, 20, 14, Ink.steelDark)
        canvas.vLine(64, 0, 8, Ink.steelLight)
        for y in stride(from: 36, to: 120, by: 10) {
            canvas.fillRect(54, y, 4, 4, Ink.glassDark)
            canvas.fillRect(70, y, 4, 4, Ink.glassDark)
        }
        canvas.fillRect(36, 112, 56, 16, Ink.void)
    }

    static func drawJet(_ canvas: PixelCanvas) {
        // Nose points left; the flyby moves toward -x.
        canvas.fillRect(48, 58, 150, 12, Ink.steel)
        canvas.line(48, 58, 24, 64, Ink.steelLight)
        canvas.line(48, 70, 24, 64, Ink.steelLight)
        canvas.fillRect(90, 40, 36, 18, Ink.steelDark)
        canvas.fillRect(150, 46, 28, 14, Ink.steel)
        canvas.line(70, 64, 110, 96, Ink.steelDark)
        canvas.line(70, 64, 110, 32, Ink.steelDark)
        canvas.fillRect(188, 54, 16, 8, Ink.ember)
        canvas.fillRect(96, 60, 10, 4, Ink.glass)
    }

    static func drawGiantLeg(_ canvas: PixelCanvas, foot: Bool) {
        canvas.fillRect(40, 0, 48, 512, Ink.steelDark)
        canvas.fillRect(48, 0, 32, 512, Ink.steel)
        canvas.vLine(52, 0, 512, Ink.steelLight)
        for y in stride(from: 12, to: 500, by: 28) {
            canvas.hLine(42, y, 44, Ink.void)
            canvas.fillRect(36, y + 6, 8, 10, Ink.steel)
            canvas.fillRect(84, y + 6, 8, 10, Ink.steel)
        }
        if foot {
            canvas.fillRect(16, 470, 96, 28, Ink.void)
            canvas.fillRect(22, 462, 84, 16, Ink.steelDark)
            canvas.hLine(18, 498, 92, Ink.steelLight)
            canvas.fillRect(28, 448, 18, 16, Ink.steel)
            canvas.fillRect(82, 448, 18, 16, Ink.steel)
        } else {
            canvas.fillRect(32, 0, 64, 24, Ink.steelDark)
            canvas.hLine(32, 0, 64, Ink.warning)
        }
    }
}
