#!/usr/bin/env swift
// Generates an original 1024x1024 RGB pixel-art / mosaic App Icon for Verge.
// Drawn on a crisp 64x64 pixel grid (16x16 blocks per pixel) so it looks
// sharp, readable, and unmistakably matches Verge's in-game pixel-art style.

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RGB {
    let r: UInt8
    let g: UInt8
    let b: UInt8

    init(_ hex: UInt32) {
        self.r = UInt8((hex >> 16) & 0xFF)
        self.g = UInt8((hex >> 8) & 0xFF)
        self.b = UInt8(hex & 0xFF)
    }

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    func blended(with other: RGB, t: Double) -> RGB {
        let k = max(0, min(1, t))
        return RGB(
            r: UInt8((Double(r) * (1 - k) + Double(other.r) * k).rounded()),
            g: UInt8((Double(g) * (1 - k) + Double(other.g) * k).rounded()),
            b: UInt8((Double(b) * (1 - k) + Double(other.b) * k).rounded())
        )
    }
}

let gridSize = 64
let outputSize = 1024
let cellSize = outputSize / gridSize // 16px per pixel-art block

var grid = Array(repeating: Array(repeating: RGB(0x09061B), count: gridSize), count: gridSize)

@inline(__always)
func setPixel(_ x: Int, _ y: Int, _ color: RGB) {
    guard x >= 0, x < gridSize, y >= 0, y < gridSize else { return }
    grid[y][x] = color
}

func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: RGB) {
    for py in y..<(y + h) {
        for px in x..<(x + w) {
            setPixel(px, py, color)
        }
    }
}

func drawLine(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, thickness: Int = 1, _ color: RGB) {
    let steps = max(abs(x1 - x0), abs(y1 - y0))
    if steps == 0 {
        fillRect(x0, y0, thickness, thickness, color)
        return
    }
    for i in 0...steps {
        let t = Double(i) / Double(steps)
        let x = Int((Double(x0) + Double(x1 - x0) * t).rounded())
        let y = Int((Double(y0) + Double(y1 - y0) * t).rounded())
        let offset = thickness / 2
        fillRect(x - offset, y - offset, thickness, thickness, color)
    }
}

// MARK: - Palette (matches Verge Cyber/Dusk in-game pixel art)
let skyColors: [RGB] = [
    RGB(0x09061B),
    RGB(0x0D0824),
    RGB(0x130B30),
    RGB(0x1B0E3B),
    RGB(0x251247),
    RGB(0x321754),
    RGB(0x411C5E)
]
let sunPalette: [RGB] = [
    RGB(0xFFF07C),
    RGB(0xFFC25C),
    RGB(0xFF7FA2),
    RGB(0xF53B94),
    RGB(0xC2207C)
]
let cyanBright = RGB(0x00F5FF)
let cyanSoft = RGB(0x63FAFF)
let cyanDim = RGB(0x0A7E99)
let magentaEdge = RGB(0xFF2EA6)
let magentaDim = RGB(0x7A1652)
let farBldg = RGB(0x1E1538)
let midBldg = RGB(0x140E2B)
let foreBldg = RGB(0x0A0714)
let foreTrim = RGB(0x231B3C)
let windowCyan = RGB(0x36D7E8)
let windowPink = RGB(0xF052A8)
let runnerDark = RGB(0x05030B)

// MARK: - 1. Clean stepped pixel sky bands
for y in 0..<gridSize {
    let idx = min(skyColors.count - 1, (y * skyColors.count) / gridSize)
    for x in 0..<gridSize {
        setPixel(x, y, skyColors[idx])
    }
}

// Subtle horizon glow band behind rooftops
for y in 34...47 {
    let t = Double(y - 34) / 13.0
    for x in 0..<gridSize {
        grid[y][x] = grid[y][x].blended(with: RGB(0x5B1B62), t: 0.25 * (1.0 - abs(t - 0.55) * 1.8))
    }
}

// MARK: - 2. Crisp 1px pixel stars
let stars: [(Int, Int, RGB)] = [
    (6, 6, RGB(0xFFFFFF)), (12, 11, cyanSoft), (19, 5, RGB(0xE8DCFF)),
    (27, 4, RGB(0xFFFFFF)), (43, 6, magentaEdge), (51, 9, RGB(0xFFFFFF)),
    (57, 5, cyanSoft), (58, 15, RGB(0xE8DCFF)), (8, 18, RGB(0xB8A6FF)),
    (16, 15, RGB(0xFFFFFF)), (49, 17, cyanSoft), (4, 13, RGB(0xD5C8FF))
]
for (sx, sy, sc) in stars {
    setPixel(sx, sy, sc)
}

// MARK: - 3. Iconic retro synthwave pixel sun (centered behind runner)
let sunCX = 31.5
let sunCY = 27.5
let sunR = 17.0
for y in 9...46 {
    // Classic crisp horizontal scanline gaps in lower half
    if y == 34 || y == 37 || y == 38 || y == 41 || y == 42 || y == 44 {
        continue
    }
    for x in 13...50 {
        let dx = Double(x) - sunCX
        let dy = Double(y) - sunCY
        if dx * dx + dy * dy <= sunR * sunR {
            let norm = max(0, min(1, (Double(y) - (sunCY - sunR)) / (sunR * 2.0)))
            let band = min(sunPalette.count - 1, Int(norm * Double(sunPalette.count)))
            setPixel(x, y, sunPalette[band])
        }
    }
}

// MARK: - 4. Far pixel skyline silhouettes (with pixel antennas)
let farTowers: [(x: Int, y: Int, w: Int, antenna: Int)] = [
    (0, 29, 8, 0),
    (8, 22, 7, 5),
    (15, 31, 6, 0),
    (43, 30, 7, 0),
    (50, 19, 8, 6),
    (58, 27, 6, 0)
]
for t in farTowers {
    fillRect(t.x, t.y, t.w, gridSize - t.y, farBldg)
    if t.antenna > 0 {
        let ax = t.x + t.w / 2
        fillRect(ax, t.y - t.antenna, 1, t.antenna, farBldg)
        setPixel(ax, t.y - t.antenna, magentaEdge)
    }
}

// MARK: - 5. Mid pixel skyline + crisp 2x2 pixel windows
let midTowers: [(x: Int, y: Int, w: Int)] = [
    (0, 35, 11),
    (11, 31, 9),
    (45, 33, 10),
    (55, 37, 9)
]
for t in midTowers {
    fillRect(t.x, t.y, t.w, gridSize - t.y, midBldg)
    for wy in stride(from: t.y + 3, to: 52, by: 4) {
        for wx in stride(from: t.x + 2, to: t.x + t.w - 2, by: 3) {
            let h = (wx * 11 + wy * 7) % 6
            if h == 0 || h == 3 {
                fillRect(wx, wy, 2, 1, windowCyan)
            } else if h == 1 {
                fillRect(wx, wy, 2, 1, windowPink)
            }
        }
    }
}

// Clean vertical cyan abyss column in the rooftop gap
for y in 44..<gridSize {
    let glow = 1.0 - Double(y - 44) / 22.0
    for x in 22...41 {
        let center = 1.0 - abs(Double(x) - 31.5) / 10.0
        let a = max(0, center) * max(0, 0.28 + 0.14 * glow)
        grid[y][x] = grid[y][x].blended(with: cyanDim, t: a)
    }
}

// MARK: - 6. Foreground pixel rooftops (left takeoff & right landing)
// Left building — clean pixel-stepped roof with glowing cyan takeoff edge
for x in 0...22 {
    let roofY = max(44, 51 - (x * 7) / 22)
    fillRect(x, roofY, 1, gridSize - roofY, foreBldg)
    setPixel(x, roofY + 1, foreTrim)
    setPixel(x, roofY, x >= 17 ? RGB(0xFFFFFF) : cyanBright)
    if x >= 16 {
        grid[roofY - 1][x] = grid[roofY - 1][x].blended(with: cyanSoft, t: 0.45)
    }
}
// Crisp cyan vertical trim on right drop edge of left building
fillRect(22, 45, 1, 9, cyanDim)
setPixel(22, 44, RGB(0xFFFFFF))
// Lit pixel windows on left foreground building
fillRect(3, 55, 3, 2, windowCyan)
fillRect(9, 53, 3, 2, windowPink)
fillRect(15, 51, 3, 2, windowCyan)
fillRect(6, 59, 3, 2, windowCyan)
fillRect(12, 57, 3, 2, windowCyan)
fillRect(18, 56, 2, 2, windowPink)

// Right building — glowing magenta landing edge
for x in 41..<gridSize {
    let roofY = 47 + ((x - 41) * 4) / 22
    fillRect(x, roofY, 1, gridSize - roofY, foreBldg)
    setPixel(x, roofY + 1, foreTrim)
    setPixel(x, roofY, x <= 46 ? RGB(0xFFFFFF) : magentaEdge)
    if x <= 47 {
        grid[roofY - 1][x] = grid[roofY - 1][x].blended(with: magentaEdge, t: 0.35)
    }
}
fillRect(41, 48, 1, 8, magentaDim)
setPixel(41, 47, RGB(0xFFFFFF))
fillRect(46, 53, 3, 2, windowPink)
fillRect(52, 55, 3, 2, windowCyan)
fillRect(58, 56, 3, 2, windowPink)
fillRect(48, 58, 3, 2, windowCyan)
fillRect(55, 60, 3, 2, windowCyan)

// MARK: - 7. Pixel motion trails behind the runner
drawLine(17, 42, 28, 34, thickness: 2, cyanDim)
drawLine(20, 42, 29, 35, thickness: 1, cyanBright)
drawLine(15, 39, 25, 31, thickness: 1, magentaDim)
setPixel(22, 43, RGB(0xFFFFFF))
setPixel(24, 41, cyanBright)
setPixel(25, 43, cyanSoft)

// MARK: - 8. Bold, readable pixel-art leaping Verge runner
// Subtle cyan rim behind silhouette so it pops razor-sharp against the sun
let runnerParts: [() -> Void] = [
    // back leg
    { drawLine(29, 32, 20, 41, thickness: 3, runnerDark) },
    // front bent leg
    { drawLine(31, 31, 35, 34, thickness: 3, runnerDark) },
    { drawLine(35, 34, 34, 39, thickness: 3, runnerDark) },
    { fillRect(34, 39, 3, 2, runnerDark) },
    // torso
    { drawLine(29, 31, 35, 24, thickness: 4, runnerDark) },
    // trailing arm
    { drawLine(33, 25, 25, 27, thickness: 2, runnerDark) },
    // reaching front arm (clear gap below helmet so head silhouette stays crisp)
    { drawLine(34, 27, 43, 25, thickness: 2, runnerDark) },
    // head
    { fillRect(35, 17, 6, 6, runnerDark) },
    { fillRect(36, 16, 4, 1, runnerDark) },
    { fillRect(36, 23, 4, 1, runnerDark) }
]

// First pass: cyan backlight scarf streaming left
drawLine(33, 23, 23, 24, thickness: 2, cyanBright)
drawLine(23, 24, 15, 27, thickness: 2, cyanSoft)
drawLine(15, 27, 12, 29, thickness: 1, cyanBright)
setPixel(32, 22, RGB(0xFFFFFF))

// Runner silhouette
for draw in runnerParts {
    draw()
}

// Glowing cyan visor slit on helmet
fillRect(38, 19, 3, 2, cyanBright)
setPixel(40, 19, RGB(0xFFFFFF))

// MARK: - 9. Rasterize 64x64 grid to 1024x1024 RGB bitmap (no alpha channel)
var pixels = [UInt8](repeating: 0, count: outputSize * outputSize * 3)
for gy in 0..<gridSize {
    for gx in 0..<gridSize {
        let c = grid[gy][gx]
        let startY = gy * cellSize
        let startX = gx * cellSize
        for dy in 0..<cellSize {
            let rowOffset = (startY + dy) * outputSize * 3
            for dx in 0..<cellSize {
                let idx = rowOffset + (startX + dx) * 3
                pixels[idx] = c.r
                pixels[idx + 1] = c.g
                pixels[idx + 2] = c.b
            }
        }
    }
}

let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
guard let provider = CGDataProvider(data: Data(pixels) as CFData),
      let cgImage = CGImage(
          width: outputSize,
          height: outputSize,
          bitsPerComponent: 8,
          bitsPerPixel: 24,
          bytesPerRow: outputSize * 3,
          space: colorSpace,
          bitmapInfo: bitmapInfo,
          provider: provider,
          decode: nil,
          shouldInterpolate: false,
          intent: .defaultIntent
      ) else {
    fputs("Failed to create CGImage\n", stderr)
    exit(1)
}

let outPath = "Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let outURL = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Failed to create PNG destination\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else {
    fputs("Failed to finalize PNG\n", stderr)
    exit(1)
}

print("Generated pixel-art icon: \(outPath) (\(outputSize)x\(outputSize), \(gridSize)x\(gridSize) grid, RGB)")
