#!/usr/bin/env swift
// Generates the 1024x1024 RGB pixel-art App Icon for "准点下班 / OFF THE CLOCK".
// Drawn on a crisp 64x64 pixel grid (16x16 blocks per pixel) matching the game's
// in-world palette: warm 6:00 PM dusk sky, 9:55 PM glowing overtime clock tower,
// and our camel-trench-coat salaryman bursting away with briefcase and flying papers.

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
let cellSize = outputSize / gridSize

var grid = Array(repeating: Array(repeating: RGB(0x221633), count: gridSize), count: gridSize)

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

func fillCircle(_ cx: Double, _ cy: Double, _ r: Double, _ color: RGB) {
    let minX = Int(floor(cx - r))
    let maxX = Int(ceil(cx + r))
    let minY = Int(floor(cy - r))
    let maxY = Int(ceil(cy + r))
    for y in minY...maxY {
        for x in minX...maxX {
            let dx = (Double(x) + 0.5) - cx
            let dy = (Double(y) + 0.5) - cy
            if dx * dx + dy * dy <= r * r {
                setPixel(x, y, color)
            }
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
        let off = thickness / 2
        fillRect(x - off, y - off, thickness, thickness, color)
    }
}

// MARK: - Palette (6:00 PM Escape Dusk + Camel Trench Coat Hero)
let skyStops: [RGB] = [
    RGB(0x1E1530),
    RGB(0x311F44),
    RGB(0x522949),
    RGB(0x8E3D45),
    RGB(0xC96244),
    RGB(0xE8944C),
    RGB(0xF6C36B)
]
let sunCore = RGB(0xFFF3B0)
let sunMid = RGB(0xFFD26E)

let farTower = RGB(0x3E263D)
let clockTowerDark = RGB(0x1A1525)
let clockTowerMid = RGB(0x282138)
let clockTowerRim = RGB(0x493B5A)
let roofDark = RGB(0x120F1B)
let roofRim = RGB(0xF6C86F)
let exitGreen = RGB(0x4BE08D)
let exitGreenDim = RGB(0x1C7549)
let beaconRed = RGB(0xFF4757)
let winWarm = RGB(0xFFD57D)

let coatMain = RGB(0xC9B28A)
let coatHi = RGB(0xE7D5B3)
let coatShade = RGB(0x917C59)
let coatDark = RGB(0x635239)
let suitDark = RGB(0x1F2430)
let shirtWhite = RGB(0xF0F4F8)
let tieRed = RGB(0xB83236)
let skinMain = RGB(0xEBC4A8)
let skinHi = RGB(0xF8DEC8)
let hairDark = RGB(0x282422)
let glassesGlow = RGB(0xFFFFFF)
let shoeDark = RGB(0x141212)
let briefDark = RGB(0x4A2E1A)
let briefMain = RGB(0x7B5030)
let briefHi = RGB(0xA67246)
let goldBuckle = RGB(0xE6BD5A)
let paperWhite = RGB(0xFAFBFD)
let paperShade = RGB(0xCCD4DF)

// 1. Dusk Gradient Sky (subtle Bayer bands)
let bayer: [[Int]] = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5]
]
for y in 0..<gridSize {
    let t = Double(y) / Double(gridSize - 1) * Double(skyStops.count - 1)
    let i0 = min(skyStops.count - 2, Int(floor(t)))
    let frac = t - Double(i0)
    for x in 0..<gridSize {
        let d = (Double(bayer[y & 3][x & 3]) / 16.0 - 0.5) * 0.25
        setPixel(x, y, skyStops[i0].blended(with: skyStops[i0 + 1], t: frac + d))
    }
}

// 2. Low Golden Setting Sun (6:00 PM Freedom!) shining cleanly behind the jumper!
fillCircle(39.0, 29.0, 15.0, sunMid)
fillCircle(39.0, 29.0, 11.2, sunCore)

// 3. Distant City Skyline
let skyBlocks: [(Int, Int, Int)] = [
    (0, 38, 9), (9, 34, 8), (22, 40, 10), (32, 36, 9), (41, 41, 10), (51, 35, 13)
]
for (bx, by, bw) in skyBlocks {
    fillRect(bx, by, bw, gridSize - by, farTower)
}

// 4. Giant 9:55 PM Overtime Clock Tower on the Left
fillRect(2, 18, 20, 46, clockTowerDark)
fillRect(4, 10, 16, 10, clockTowerMid)
drawLine(12, 4, 12, 10, thickness: 2, clockTowerRim)
setPixel(12, 3, beaconRed)
setPixel(13, 3, beaconRed)
fillRect(2, 18, 20, 2, clockTowerRim)
fillRect(20, 18, 2, 46, RGB(0x100C18))

// Bright luminous clock face (reads clearly even at 60px!)
fillCircle(12.0, 29.0, 7.6, clockTowerRim)
fillCircle(12.0, 29.0, 6.2, paperWhite)
drawLine(12, 29, 7, 27, thickness: 1, shoeDark)  // ~9:55 hour hand
drawLine(12, 29, 10, 24, thickness: 1, shoeDark) // minute hand at 55
setPixel(12, 29, tieRed)

// Warm lit office windows on the tower
for wy in stride(from: 40, to: 58, by: 5) {
    for wx in [5, 10, 15] {
        fillRect(wx, wy, 3, 3, (wx + wy) % 2 == 0 ? winWarm : RGB(0x3B304D))
    }
}

// 5. Lower Launch Roof Edge + Glowing Green EXIT Door Accent
fillRect(0, 52, 28, 12, roofDark)
fillRect(0, 52, 28, 2, roofRim)
// Exit sign glowing cleanly on the rooftop doorway behind him
fillRect(7, 46, 8, 4, exitGreenDim)
fillRect(8, 47, 6, 2, exitGreen)

// Far right target rooftop lip
fillRect(50, 55, 14, 9, roofDark)
fillRect(50, 55, 14, 2, roofRim)

// 6. Fluttering White Memo Papers bursting behind the salaryman!
let papers: [(Int, Int, Int, Int)] = [
    (22, 19, 5, 3),
    (27, 11, 4, 3),
    (21, 29, 4, 2),
    (32, 14, 3, 2)
]
for (px, py, pw, ph) in papers {
    fillRect(px, py, pw, ph, paperWhite)
    fillRect(px, py + ph - 1, pw, 1, paperShade)
}

// 7. Hero: Middle-aged Salaryman leaping boldly right in Camel Trench Coat!
// Speed streaks
drawLine(22, 26, 30, 26, thickness: 1, paperWhite)
drawLine(24, 36, 30, 36, thickness: 1, sunMid)

// Flowing camel trench-coat skirt swept dramatically backward
drawLine(34, 34, 22, 38, thickness: 4, coatShade)
drawLine(35, 32, 24, 35, thickness: 4, coatMain)
drawLine(34, 31, 25, 33, thickness: 1, coatHi)

// Back bent leg (charcoal slacks + shoe)
drawLine(38, 36, 33, 42, thickness: 3, RGB(0x141720))
drawLine(33, 42, 28, 46, thickness: 3, RGB(0x141720))
fillRect(25, 45, 5, 3, shoeDark)

// Forward driving leg (leaping across gap!)
drawLine(40, 36, 46, 39, thickness: 4, suitDark)
drawLine(46, 39, 49, 45, thickness: 3, suitDark)
fillRect(48, 44, 6, 3, shoeDark)
fillRect(51, 44, 3, 1, RGB(0x6D635B))

// Trench coat torso + belt + shirt V + flapping short red tie
fillRect(35, 22, 9, 14, coatMain)
fillRect(35, 22, 2, 14, coatHi)
fillRect(42, 22, 2, 14, coatShade)
fillRect(35, 31, 9, 2, coatDark)
fillRect(40, 31, 2, 2, goldBuckle)
// Shirt V & flying red tie sweeping slightly back
fillRect(40, 22, 2, 4, shirtWhite)
fillRect(40, 23, 2, 3, tieRed)
fillRect(38, 25, 2, 2, tieRed)

// Back arm swinging back
drawLine(36, 23, 30, 29, thickness: 3, coatShade)
fillCircle(29.5, 29.5, 1.5, skinMain)

// Front arm reaching up & forward with swinging Brown Leather Briefcase!
drawLine(42, 23, 49, 27, thickness: 3, coatMain)
drawLine(42, 22, 48, 26, thickness: 1, coatHi)
fillCircle(49.5, 27.5, 1.8, skinMain)

// Swinging classic brown briefcase (clean bottom silhouette)
fillRect(48, 29, 4, 2, briefDark) // handle
fillRect(44, 31, 12, 9, briefDark)
fillRect(45, 32, 10, 7, briefMain)
fillRect(45, 32, 10, 1, briefHi)
fillRect(47, 34, 2, 2, goldBuckle)
fillRect(51, 34, 2, 2, goldBuckle)

// Middle-aged salaryman head + solid neck bridge: warm skin, receding hairline, crisp spectacles, happy grin!
fillRect(38, 20, 4, 3, skinMain)       // neck connecting head solidly to coat collar
fillCircle(41.5, 16.5, 4.2, skinMain)
fillRect(38, 12, 6, 3, hairDark)      // back/side hair
fillRect(37, 14, 2, 4, hairDark)
fillRect(42, 12, 3, 2, skinHi)        // receding forehead shine
fillRect(45, 16, 2, 2, skinHi)        // nose
fillRect(42, 15, 3, 2, glassesGlow)   // glinting glasses
fillRect(40, 15, 2, 1, shoeDark)      // glasses arm
fillRect(43, 18, 2, 1, paperWhite)    // happy grin teeth
fillRect(42, 19, 3, 1, shoeDark)      // grin outline

// Crisp 1px silhouette polish separating coat edge & pants cleanly from bright sun
setPixel(34, 22, coatDark)
setPixel(34, 23, coatDark)
setPixel(44, 22, coatDark)
setPixel(44, 23, coatDark)

// Subtle corner darkening frame (keeps iOS rounded mask clean and vivid)
for y in 0..<gridSize {
    for x in 0..<gridSize {
        let nx = (Double(x) + 0.5) / Double(gridSize) - 0.5
        let ny = (Double(y) + 0.5) / Double(gridSize) - 0.5
        let r = sqrt(nx * nx + ny * ny)
        if r > 0.44 {
            let k = min(0.28, (r - 0.44) * 0.9)
            grid[y][x] = grid[y][x].blended(with: RGB(0x0D0A14), t: k)
        }
    }
}

// Rasterize 64x64 grid to 1024x1024 RGB PNG
var pixels = [UInt8](repeating: 0, count: outputSize * outputSize * 3)
for gy in 0..<gridSize {
    for gx in 0..<gridSize {
        let c = grid[gy][gx]
        for dy in 0..<cellSize {
            let py = gy * cellSize + dy
            let rowStart = py * outputSize * 3
            for dx in 0..<cellSize {
                let idx = rowStart + (gx * cellSize + dx) * 3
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

print("Generated Off The Clock pixel-art icon: \(outPath) (\(outputSize)x\(outputSize), \(gridSize)x\(gridSize) grid, RGB)")
