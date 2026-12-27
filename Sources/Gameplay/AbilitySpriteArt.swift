import CoreGraphics
import SpriteKit
import UIKit

/// Crisp, deterministic pixel-art sprite textures (`filteringMode = .nearest`) for every
/// city ability's body-anchored gear. Matches the salaryman's `#16121E` 1px dark outline
/// and multi-tone shading ramp so props feel natively drawn onto the character rather than
/// bolted-on smooth vectors.
@MainActor
public enum AbilitySpriteArt {
    public enum UmbrellaPose: String {
        case open
        case rising
        case glide
    }

    public enum SpringPose: String {
        case normal
        case compressed
        case extended
    }

    public enum WingPose: String {
        case neutral
        case up
        case down
    }

    private static var cache: [String: SKTexture] = [:]

    // Shared 1px dark ink outline matching `scripts/generate_powerups.py`
    private static let pal: [Character: RGBA] = [
        "K": .hex(0x16121E), // dark ink outline
        "W": .hex(0xFFFFFF), // pure specular white
        "w": .hex(0xDCE4F0), // cool highlight
        "S": .hex(0xCED6E6), // polished steel
        "s": .hex(0x76829A), // shaded steel
        "D": .hex(0x283044), // dark slate / canopy shadow

        // London navy & crimson brolly
        "N": .hex(0x2D4270), // navy mid
        "n": .hex(0x5272B0), // navy lit panel
        "Q": .hex(0xFF7B78), // crimson highlight
        "R": .hex(0xE03A44), // vibrant crimson
        "r": .hex(0x961D2C), // deep crimson shade

        // Gold / brass
        "Z": .hex(0xFFF6BE), // specular gold
        "Y": .hex(0xFFD648), // bright gold
        "y": .hex(0xD49420), // shaded gold

        // Executive chestnut leather briefcase
        "F": .hex(0xB8733E), // warm leather highlight
        "L": .hex(0x8C522B), // polished leather mid
        "B": .hex(0x5E351A), // deep leather
        "b": .hex(0x3D210F), // leather shadow

        // Barcelona mosaic teal-gold wings
        "I": .hex(0xD6F7FF), // ice gleam
        "T": .hex(0x34D4DE), // bright mosaic teal
        "t": .hex(0x178299), // deep mosaic teal

        // Slow-mo cinema cyan
        "C": .hex(0x8CE4FF),
        "c": .hex(0x3AA6D8),

        // Bangkok rush flame
        "O": .hex(0xFFA036),
        "A": .hex(0xEB6B1A),
    ]

    // MARK: - Public Cached Texture Accessors

    public static func umbrella(pose: UmbrellaPose) -> SKTexture {
        cached("umbrella.\(pose.rawValue)") {
            switch pose {
            case .open:   return buildUmbrellaOpen()
            case .rising: return buildUmbrellaRising()
            case .glide:  return buildUmbrellaGlide()
            }
        }
    }

    public static func briefcase() -> SKTexture {
        cached("briefcase") { buildBriefcase() }
    }

    public static func springShoe(pose: SpringPose) -> SKTexture {
        cached("spring.\(pose.rawValue)") {
            switch pose {
            case .normal:     return buildSpringNormal()
            case .compressed: return buildSpringCompressed()
            case .extended:   return buildSpringExtended()
            }
        }
    }

    public static func wing(pose: WingPose) -> SKTexture {
        cached("wing.\(pose.rawValue)") {
            switch pose {
            case .neutral: return buildWingNeutral()
            case .up:      return buildWingUp()
            case .down:    return buildWingDown()
            }
        }
    }

    public static func magnet() -> SKTexture {
        cached("magnet") { buildMagnet() }
    }

    public static func pocketWatch() -> SKTexture {
        cached("watch") { buildPocketWatch() }
    }

    public static func growCrest() -> SKTexture {
        cached("growCrest") { buildGrowCrest() }
    }

    // MARK: - Helpers

    private static func cached(_ key: String, build: () -> UIImage) -> SKTexture {
        if let existing = cache[key] { return existing }
        let tex = SKTexture(image: build())
        tex.filteringMode = .nearest
        cache[key] = tex
        return tex
    }

    /// Stamps a pixel grid and wraps every opaque pixel with a crisp 1px `#16121E` outline.
    private static func render(rows: [String], eightWayOutline: Bool = false) -> UIImage {
        let h = rows.count
        let w = rows.first?.count ?? 1
        let outW = w + 2
        let outH = h + 2
        var grid = Array(repeating: Array(repeating: Character("."), count: outW), count: outH)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                grid[y + 1][x + 1] = ch
            }
        }
        var out = grid
        let offsets: [(Int, Int)] = eightWayOutline
            ? [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
            : [(0, -1), (-1, 0), (1, 0), (0, 1)]
        for y in 0..<outH {
            for x in 0..<outW where grid[y][x] == "." {
                for (dx, dy) in offsets {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0, nx < outW, ny >= 0, ny < outH, grid[ny][nx] != "." && grid[ny][nx] != "K" {
                        out[y][x] = "K"
                        break
                    }
                }
            }
        }
        let canvas = PixelCanvas(width: outW, height: outH)
        for y in 0..<outH {
            for x in 0..<outW {
                let ch = out[y][x]
                if let color = pal[ch] {
                    canvas.set(x, y, color)
                }
            }
        }
        return canvas.image() ?? UIImage()
    }

    // MARK: - Umbrella (London)

    // Wide domed brolly: crisp navy/lit-slate gores, crimson scalloped trim, brass ferrule & J-hook shaft.
    private static func buildUmbrellaOpen() -> UIImage {
        render(rows: [
            "..............Z...............",
            "..............Y...............",
            "..........nnNNNNNNDD..........",
            ".......nnWWnnNNNNNNnDDD.......",
            ".....nnWnnNNNNnNNNNNNnDDD.....",
            "...nnWnnNNnNNNnnNNNNnNNNNDD...",
            "..nnwnnNNNNnNNnnNNNNNNnNNNDD..",
            ".nWWnnNNNNnNNNnnNNNNnNNNNNNDD.",
            ".nwnNNNNNNnNNNnnNNNNNNnNNNNDD.",
            "RRRRnNNNNnNNNNnnNNNNnNNNNNrrrr",
            "RQQR..RRRnNNNNnnNNNNrrr...rrrr",
            ".rr....r..nnnn..nnnn.r.....rr.",
            "..............SW..............",
            "..............Ss..............",
            "..............Ss..............",
            "..............Ss..............",
            "..............Ss..............",
            "..............Ss..............",
            "..............Ss..............",
            "..............Ss..............",
            "...........Z..Yy..............",
            "...........ZYYy...............",
            "............yy................",
        ])
    }

    private static func buildUmbrellaRising() -> UIImage {
        render(rows: [
            "...........Z...........",
            "...........Y...........",
            "........nnNNNNDD.......",
            "......nnWWnnNNNDD......",
            ".....nWnnNNnnNNnDD.....",
            "....nWnnNNNnnNNNnDD....",
            "...nnwnNNNNnnNNNNnDD...",
            "..nWWnNNNNNnnNNNNNnDD..",
            "..nwnNNNNNNnnNNNNNNDD..",
            ".RRRRnNNNNNnnNNNNNrrrr.",
            ".RQQR..RRRn..nrrr..rrr.",
            "..rr....r......r...rr..",
            "...........SW..........",
            "...........Ss..........",
            "...........Ss..........",
            "...........Ss..........",
            "...........Ss..........",
            "...........Ss..........",
            "...........Ss..........",
            "...........Ss..........",
            "........Z..Yy..........",
            "........ZYYy...........",
            ".........yy............",
        ])
    }

    // Wide parachute-billowed glide canopy with flared crimson scallops!
    private static func buildUmbrellaGlide() -> UIImage {
        render(rows: [
            "................Z.................",
            "................Y.................",
            "...........nnNNNNNNNNDD...........",
            ".......nnWWnnNNNNNNNNnDDDD........",
            ".....nnWnnNNNNnNNNNNNNNnDDDD......",
            "...nnWnnNNnNNNnnNNNNnNNNNNDDDD....",
            "..nnwnnNNNNnNNnnNNNNNNnNNNNNDDD...",
            ".nWWnnNNNNnNNNnnNNNNnNNNNNNNNDDD..",
            "RRRRnNNNNNnNNNnnNNNNNNnNNNNNNrrrr.",
            "RQQR..RRRRnNNNnnNNNNnNNNNrrr..rrrr",
            ".rr....rr..nnn..nnnn.rrr..r....rr.",
            "................SW................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            "................Ss................",
            ".............Z..Yy................",
            ".............ZYYy.................",
            "..............yy..................",
        ])
    }

    // MARK: - Armored Executive Briefcase (Beijing)

    private static func buildBriefcase() -> UIImage {
        render(rows: [
            ".....LLLLLL.....",
            "....Lb....bl....",
            ".ZZLLFFFFFFLLZZ.",
            ".yLLFFFFFFFFLLy.",
            ".LFFLLLLLLLLFFL.",
            ".LFZLLLLLLLLZFL.",
            ".BbyBBBBBBBBybB.",
            ".LLLLLLLLLLLLLL.",
            ".LBBBBBBBBBBBBL.",
            ".LBBBBBBBBBBBBL.",
            ".ZLLbbbbbbbbLLZ.",
            ".yLLLLLLLLLLLLy.",
        ])
    }

    // MARK: - Spring Shoes (San Francisco)

    private static func buildSpringNormal() -> UIImage {
        render(rows: [
            ".QQRRRRRR...",
            ".QWWRWWRRR..",
            ".rrrrrrrrr..",
            ".WWWWWWWWW..",
            ".wwwwwwwww..",
            "..sSWWWSs...",
            "...Ss..sS...",
            "...sSWWSs...",
            "..Ss....sS..",
            "..sSWWWWSs..",
            ".ZYYYYYYYYy.",
            "..yyyyyyyy..",
        ])
    }

    private static func buildSpringCompressed() -> UIImage {
        render(rows: [
            ".QQRRRRRR...",
            ".QWWRWWRRR..",
            ".rrrrrrrrr..",
            ".WWWWWWWWW..",
            ".wwwwwwwww..",
            "..sSWWWSs...",
            "..Ss..sSs...",
            ".ZYYYYYYYYy.",
            "..yyyyyyyy..",
        ])
    }

    private static func buildSpringExtended() -> UIImage {
        render(rows: [
            ".QQRRRRRR...",
            ".QWWRWWRRR..",
            ".rrrrrrrrr..",
            ".WWWWWWWWW..",
            ".wwwwwwwww..",
            "..sSWWWSs...",
            "...Ss..sS...",
            "...sSWWSs...",
            "..Ss....sS..",
            "...sSWWSs...",
            "..Ss....sS..",
            "...sSWWSs...",
            "..sSWWWWSs..",
            ".ZYYYYYYYYy.",
            "..yyyyyyyy..",
        ])
    }

    // MARK: - Winged Jump Feathers (Barcelona — Triple Jump)
    // Root/shoulder sits on the right (runner faces right); 4 distinct white primary feathers
    // fan up-left with crisp notches, accented by a gold shoulder and subtle teal inner covert.

    private static func buildWingNeutral() -> UIImage {
        render(rows: [
            ".WW....................",
            "WWwWW..................",
            ".WWWWWW................",
            "...wWWWWWW.............",
            "WW...wWWWWWW...........",
            "WWwWW.wWWWWWW..........",
            ".wWWWWwWWWWWWwZZ.......",
            "...wWWWWWWWWWZYYy......",
            "..WW.wWWWWWWwZYYy......",
            "..wWWWWWWWWWtZYyy......",
            "...wWWWWWWWtTYYy.......",
            ".....wWWwTTtTyy........",
            ".......tttTTyy.........",
            ".........ttyy..........",
        ])
    }

    private static func buildWingUp() -> UIImage {
        render(rows: [
            "..WW...................",
            ".WWwWW.................",
            ".WWWWWW................",
            "..wWWWWW...............",
            "WW.wWWWWW..............",
            "WWw.WWWWWW.............",
            ".WWWWWWWWWw............",
            "..wWWWWWWWWw...........",
            ".WWwWWWWWWWWwZZ........",
            "..wWWWWWWWWWZYYy.......",
            "...wWWWWWWWwZYYy.......",
            "....wWWWWWwtZYyy.......",
            ".....wWWWTTtYYy........",
            "......tttTTtTyy........",
            "........tttTyy.........",
        ])
    }

    private static func buildWingDown() -> UIImage {
        render(rows: [
            "......WW...............",
            "....WWwWWW.............",
            "..WWWWWWWWWW...........",
            ".wWWWWWWWWWWWw.........",
            "WW.wWWWWWWWWWWwZZ......",
            ".wWWWWWWWWWWWWZYYy.....",
            "..wWWWWWWWWWWwZYYy.....",
            ".WW.wWWWWWWWWtZYyy.....",
            "..wWWWWWWWWWtTYYy......",
            "...wWWWWWWWtTTyy.......",
            ".....wWWwTTtTyy........",
            ".......tttTTyy.........",
        ])
    }

    // MARK: - Horseshoe Magnet (Shanghai)

    private static func buildMagnet() -> UIImage {
        render(rows: [
            "....RRQQQSSS",
            "..RRRRRRRWWW",
            ".RRQQRRrrsss",
            ".RQRRr......",
            ".RRRRr......",
            ".RRrr.......",
            ".RRRRr......",
            ".RQRRr......",
            ".RRQQRRrrSSS",
            "..RRRRRRRWWW",
            "....rrRRRsss",
        ])
    }

    // MARK: - Pocket Watch / Film Shutter (Los Angeles)

    private static func buildPocketWatch() -> UIImage {
        render(rows: [
            ".....ZZ.....",
            "....ZYYy....",
            "...yCCCCy...",
            "..yCCWWCCy..",
            ".ZCCWCCWCCy.",
            ".YCWWCCWCCy.",
            ".YCCWCCCCCy.",
            ".yCCCWCCCCy.",
            "..yCCWWCCy..",
            "...yCCCCy...",
            "....yyyy....",
        ])
    }

    // MARK: - Heroic Power Crest (New York)

    private static func buildGrowCrest() -> UIImage {
        render(rows: [
            "....Z...Z....",
            ".Z..Y...Y..Z.",
            ".YY.YY.YY.YY.",
            ".YZZYZZZYZZY.",
            ".yyyyyyyyyyy.",
        ])
    }
}
