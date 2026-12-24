import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Tuning

/// Constants for city rooftop pigeon word formations (endless mode only).
///
/// Formations float clearly above plain wide roofs so the letters read at a glance in the
/// side-scrolling camera (`Y-up`, `worldHeight = 320`), then burst into a left-to-right
/// wave of fleeing doves as the runner passes through. They never collide with, slow, or
/// harm the runner.
public enum PigeonWordTuning {
    /// Opening launch office and initial tutorial roofs stay clear of word formations.
    public static let firstEligibleChunkIndex = 3
    /// Minimum roof start distance (meters) before word formations may appear.
    public static let teachingEndMeters = 80
    /// Minimum travel between one formation's roof and the next.
    public static let cooldownDistance: CGFloat = 1_000
    /// Share of eligible roofs that host a word formation.
    public static let offerChance = 0.72

    /// Minimum horizontal width for any host roof, even for short 2–3 letter words.
    public static let minimumRoofWidth: CGFloat = 180
    /// Horizontal breathing room kept on each side of the word over the host roof.
    public static let horizontalMargin: CGFloat = 24
    /// Height of the bottom row of perched doves above `roofY` (clearly above a standing head
    /// and above standard overhead slide beams at `roofY + 35`, while fitting inside `worldHeight = 320`).
    public static let baseHeightAboveRoof: CGFloat = 40
    /// Tall obstacles rising above this height into the word band disqualify the roof.
    public static let maxAllowedObstacleHeight: CGFloat = 36

    /// Sprite size and bitmap grid spacing for each perched dove.
    public static let birdSize: CGFloat = 9
    public static let cellStepX: CGFloat = 7.5
    public static let cellStepY: CGFloat = 7.5
    /// Blank column spacing inserted between consecutive characters.
    public static let letterGapColumns: CGFloat = 1.25
    /// Hard upper bound on sprite nodes per word formation for silky 60/120fps performance.
    public static let maxBirdsPerFormation = 96
    /// Maximum decorative feather puffs emitted across a single scatter wave.
    public static let maxFeathersPerFormation = 12
    /// Maximum live formations (one active plus at most one finishing its exit fade).
    public static let maxLiveFormations = 2

    /// Distance ahead of each dove at which the approaching runner triggers its liftoff.
    public static let scatterLead: CGFloat = 56
    /// Seconds before a scattered dove begins fading out, and the fade duration.
    public static let birdFadeDelay: TimeInterval = 0.55
    public static let birdFadeDuration: TimeInterval = 0.45

    /// Last-train tickets own this stretch; pigeon words stay clear of it.
    public static let lastTrainExclusion = (LastTrainEvent.lowerBound - 80)...(LastTrainEvent.upperBound + 80)
    /// Boss roofs and their approaches stay clear (mirrors `RooftopPigeonTuning`).
    public static let bossRoofMinimumWidth: CGFloat = RooftopPigeonTuning.bossRoofMinimumWidth
    public static let bossClearance: CGFloat = RooftopPigeonTuning.bossClearance

    /// Separates the pigeon word hash stream from every other seeded system.
    public static let seedSalt: UInt64 = 0x574F_5244_5049_4701
}

// MARK: - City Word Catalog

/// Curated short uppercase workplace and city words spelled by perched rooftop pigeons.
public enum PigeonWordCatalog {
    /// Short English abbreviation for each city, always included in that city's pigeon words.
    public static func abbreviation(for city: GameCity) -> String {
        switch city {
        case .newYork: return "NYC"
        case .losAngeles: return "LA"
        case .sanFrancisco: return "SF"
        case .tokyo: return "TYO"
        case .london: return "LDN"
        case .barcelona: return "BCN"
        case .beijing: return "PEK"
        case .shanghai: return "SHA"
        case .bangkok: return "BKK"
        }
    }

    public static func words(for city: GameCity) -> [String] {
        switch city {
        case .newYork:
            return ["NYC", "6PM", "WORK", "HUSTLE", "9TO5", "EXIT", "BYE", "RUN", "NOPE", "YOLO", "ZOOM", "GG"]
        case .losAngeles:
            return ["LA", "6PM", "OFFICE", "CALL", "WRAP", "SUN", "COOL", "FREE", "BYE", "YAY", "FLY", "NICE"]
        case .sanFrancisco:
            return ["SF", "SHIP", "WORK", "MEET", "PING", "OFF", "6PM", "DONE", "QUIT", "EPIC", "GO", "NOPE"]
        case .tokyo:
            return ["TYO", "ZANGYO", "WORK", "EKI", "HOME", "6PM", "BYE", "RUN", "FREE", "REST", "OK", "YAY"]
        case .london:
            return ["LDN", "OFFICE", "MIND", "TEA", "GAP", "6PM", "BYE", "DASH", "SKIP", "LATE", "GG", "COOL"]
        case .barcelona:
            return ["BCN", "SIESTA", "WORK", "SOL", "FREE", "NAP", "BYE", "YAY", "SUN", "GO", "NICE", "TIME"]
        case .beijing:
            return ["PEK", "XIABAN", "WORK", "996", "RUN", "6PM", "BYE", "OFF", "HOME", "FREE", "NOPE", "WOO"]
        case .shanghai:
            return ["SHA", "OFFICE", "KPI", "WAIT", "GO", "6PM", "BYE", "FAST", "ZOOM", "DONE", "GG", "EPIC"]
        case .bangkok:
            return ["BKK", "OFFICE", "WORK", "CHILL", "BYE", "6PM", "FREE", "SUN", "YAY", "REST", "COOL", "FLY"]
        }
    }
}

// MARK: - Built-in Compact Bitmap Font (A-Z, 0-9)

/// One occupied cell inside a bitmap glyph (`row = 0` is the bottom row in Y-up space).
public struct PigeonGlyphPoint: Equatable, Hashable, Sendable {
    public let col: Int
    public let row: Int

    public init(col: Int, row: Int) {
        self.col = col
        self.row = row
    }
}

/// Bitmap definition for one uppercase ASCII character.
public struct PigeonGlyph: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let points: [PigeonGlyphPoint]

    public init(width: Int, height: Int, points: [PigeonGlyphPoint]) {
        self.width = width
        self.height = height
        self.points = points
    }
}

/// Pure-Swift compact uppercase ASCII (`A-Z`, `0-9`) 5-row bitmap font for pixel doves.
///
/// Standard glyphs use 4×5 cells, narrow glyphs (`I`, `T`, `1`) use 3×5, and wide glyphs
/// (`M`, `V`, `W`, `X`, `Y`) use 5×5 so every character stays unmistakably legible at a glance
/// while keeping total dove counts lightweight (~25–68 per city word).
public enum PigeonGlyphFont {
    public static let glyphHeight = 5

    private static let rawRows: [Character: [String]] = [
        "A": [
            ".##.",
            "#..#",
            "####",
            "#..#",
            "#..#"
        ],
        "B": [
            "###.",
            "#..#",
            "###.",
            "#..#",
            "###."
        ],
        "C": [
            ".###",
            "#...",
            "#...",
            "#...",
            ".###"
        ],
        "D": [
            "###.",
            "#..#",
            "#..#",
            "#..#",
            "###."
        ],
        "E": [
            "####",
            "#...",
            "###.",
            "#...",
            "####"
        ],
        "F": [
            "####",
            "#...",
            "###.",
            "#...",
            "#..."
        ],
        "G": [
            ".###",
            "#...",
            "#.##",
            "#..#",
            ".###"
        ],
        "H": [
            "#..#",
            "#..#",
            "####",
            "#..#",
            "#..#"
        ],
        "I": [
            "###",
            ".#.",
            ".#.",
            ".#.",
            "###"
        ],
        "J": [
            "..##",
            "...#",
            "...#",
            "#..#",
            ".##."
        ],
        "K": [
            "#..#",
            "#.#.",
            "##..",
            "#.#.",
            "#..#"
        ],
        "L": [
            "#...",
            "#...",
            "#...",
            "#...",
            "####"
        ],
        "M": [
            "#...#",
            "##.##",
            "#.#.#",
            "#...#",
            "#...#"
        ],
        "N": [
            "#..#",
            "##.#",
            "#.##",
            "#..#",
            "#..#"
        ],
        "O": [
            ".##.",
            "#..#",
            "#..#",
            "#..#",
            ".##."
        ],
        "P": [
            "###.",
            "#..#",
            "###.",
            "#...",
            "#..."
        ],
        "Q": [
            ".##.",
            "#..#",
            "#..#",
            "#.##",
            ".###"
        ],
        "R": [
            "###.",
            "#..#",
            "###.",
            "#.#.",
            "#..#"
        ],
        "S": [
            ".###",
            "#...",
            ".##.",
            "...#",
            "###."
        ],
        "T": [
            "###",
            ".#.",
            ".#.",
            ".#.",
            ".#."
        ],
        "U": [
            "#..#",
            "#..#",
            "#..#",
            "#..#",
            ".##."
        ],
        "V": [
            "#...#",
            "#...#",
            ".#.#.",
            ".#.#.",
            "..#.."
        ],
        "W": [
            "#...#",
            "#...#",
            "#.#.#",
            "#.#.#",
            ".#.#."
        ],
        "X": [
            "#...#",
            ".#.#.",
            "..#..",
            ".#.#.",
            "#...#"
        ],
        "Y": [
            "#...#",
            ".#.#.",
            "..#..",
            "..#..",
            "..#.."
        ],
        "Z": [
            "####",
            "..#.",
            ".#..",
            "#...",
            "####"
        ],
        "0": [
            ".##.",
            "#.##",
            "##.#",
            "#..#",
            ".##."
        ],
        "1": [
            ".#.",
            "##.",
            ".#.",
            ".#.",
            "###"
        ],
        "2": [
            "###.",
            "...#",
            ".##.",
            "#...",
            "####"
        ],
        "3": [
            "###.",
            "...#",
            ".##.",
            "...#",
            "###."
        ],
        "4": [
            "#..#",
            "#..#",
            "####",
            "...#",
            "...#"
        ],
        "5": [
            "####",
            "#...",
            "###.",
            "...#",
            "###."
        ],
        "6": [
            ".##.",
            "#...",
            "###.",
            "#..#",
            ".##."
        ],
        "7": [
            "####",
            "...#",
            "..#.",
            ".#..",
            ".#.."
        ],
        "8": [
            ".##.",
            "#..#",
            ".##.",
            "#..#",
            ".##."
        ],
        "9": [
            ".##.",
            "#..#",
            ".###",
            "...#",
            ".##."
        ]
    ]

    private static let glyphs: [Character: PigeonGlyph] = {
        var result: [Character: PigeonGlyph] = [:]
        result.reserveCapacity(rawRows.count)
        for (char, rows) in rawRows {
            let height = rows.count
            let width = rows.map(\.count).max() ?? 0
            var points: [PigeonGlyphPoint] = []
            for (topIndex, rowString) in rows.enumerated() {
                // Convert top-down bitmap rows into Y-up SpriteKit row indices.
                let yUpRow = height - 1 - topIndex
                for (col, ch) in rowString.enumerated() where ch == "#" {
                    points.append(PigeonGlyphPoint(col: col, row: yUpRow))
                }
            }
            result[char] = PigeonGlyph(width: width, height: height, points: points)
        }
        return result
    }()

    public static var supportedCharacters: [Character] {
        Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    }

    public static func glyph(for character: Character) -> PigeonGlyph? {
        let upper = Character(String(character).uppercased())
        return glyphs[upper]
    }

    /// Computes local Y-up bird centers (`x` from `0`, `y` from `0`) and visual span for `word`.
    /// Points are ordered left-to-right, then bottom-to-top, and capped gracefully at `maxBirds`.
    public static func layoutPoints(
        for word: String,
        cellStepX: CGFloat = PigeonWordTuning.cellStepX,
        cellStepY: CGFloat = PigeonWordTuning.cellStepY,
        letterGapColumns: CGFloat = PigeonWordTuning.letterGapColumns,
        maxBirds: Int = PigeonWordTuning.maxBirdsPerFormation
    ) -> (points: [CGPoint], size: CGSize) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return ([], .zero) }

        var points: [CGPoint] = []
        var cursorColumn: CGFloat = 0
        var hasWrittenGlyph = false
        var maxPointX: CGFloat = 0
        var maxPointY: CGFloat = 0

        for char in trimmed {
            if char == " " {
                if hasWrittenGlyph {
                    cursorColumn += 2.0
                }
                continue
            }
            guard let glyph = glyph(for: char), !glyph.points.isEmpty else { continue }
            if hasWrittenGlyph {
                cursorColumn += letterGapColumns
            }
            for pt in glyph.points {
                let x = (cursorColumn + CGFloat(pt.col)) * cellStepX
                let y = CGFloat(pt.row) * cellStepY
                points.append(CGPoint(x: x, y: y))
                if x > maxPointX { maxPointX = x }
                if y > maxPointY { maxPointY = y }
            }
            cursorColumn += CGFloat(glyph.width)
            hasWrittenGlyph = true
        }

        guard !points.isEmpty else { return ([], .zero) }

        points.sort { lhs, rhs in
            if abs(lhs.x - rhs.x) > 0.001 { return lhs.x < rhs.x }
            return lhs.y < rhs.y
        }

        if maxBirds > 0, points.count > maxBirds {
            points = subsample(points, to: maxBirds)
        }

        return (points, CGSize(width: maxPointX, height: maxPointY))
    }

    /// Evenly subsamples an ordered point list while preserving both endpoints and silhouette balance.
    private static func subsample(_ points: [CGPoint], to limit: Int) -> [CGPoint] {
        guard limit > 1, points.count > limit else { return Array(points.prefix(max(0, limit))) }
        var kept: [CGPoint] = []
        kept.reserveCapacity(limit)
        let lastIndex = Double(points.count - 1)
        let step = lastIndex / Double(limit - 1)
        for i in 0..<limit {
            let idx = min(points.count - 1, Int((Double(i) * step).rounded()))
            kept.append(points[idx])
        }
        return kept
    }
}

// MARK: - Layout & Deterministic Planner

/// Pure SpriteKit-free description of one planned rooftop pigeon word formation.
public struct PigeonWordLayout: Equatable, Sendable {
    public let word: String
    public let chunkIndex: Int
    public let roofY: CGFloat
    public let roofMinX: CGFloat
    public let roofMaxX: CGFloat
    /// World-space perched centers of every dove in the formation, sorted left-to-right.
    public let birdPositions: [CGPoint]
    /// World-space bounding rect of the perched formation (including dove sprite extent).
    public let bounds: CGRect

    public init(
        word: String,
        chunkIndex: Int,
        roofY: CGFloat,
        roofMinX: CGFloat,
        roofMaxX: CGFloat,
        birdPositions: [CGPoint],
        bounds: CGRect
    ) {
        self.word = word
        self.chunkIndex = chunkIndex
        self.roofY = roofY
        self.roofMinX = roofMinX
        self.roofMaxX = roofMaxX
        self.birdPositions = birdPositions
        self.bounds = bounds
    }

    public var center: CGPoint {
        CGPoint(x: bounds.midX, y: bounds.midY)
    }
}

/// Deterministic, SpriteKit-free planner for city rooftop pigeon word formations.
/// Uses its own hash stream (`seed ^ PigeonWordTuning.seedSalt`) and never touches any shared RNG.
public enum PigeonWordPlanner {
    public static func mixedSeed(seed: UInt64, chunkIndex: Int) -> UInt64 {
        var z = (seed ^ PigeonWordTuning.seedSalt) &+ UInt64(bitPattern: Int64(chunkIndex)) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Deterministic per-chunk roll in `0...1`, independent of inspection order.
    public static func offerRoll(seed: UInt64, chunkIndex: Int) -> Double {
        var rng = SeededRNG(seed: mixedSeed(seed: seed, chunkIndex: chunkIndex))
        return rng.double(in: 0...1)
    }

    /// Minimum roof width required to display `word` comfortably with margins on both sides.
    public static func minWidth(for word: String) -> CGFloat {
        let (_, span) = PigeonGlyphFont.layoutPoints(for: word)
        let visualWidth = span.width + PigeonWordTuning.birdSize
        return max(PigeonWordTuning.minimumRoofWidth, visualWidth + PigeonWordTuning.horizontalMargin * 2)
    }

    /// Deterministically selects a city-specific word for `(seed, city, chunkIndex)`.
    public static func word(
        seed: UInt64,
        city: GameCity,
        chunkIndex: Int,
        avoiding previousWord: String? = nil
    ) -> String {
        let catalog = PigeonWordCatalog.words(for: city)
        guard !catalog.isEmpty else { return "WORK" }
        let cityHash = UInt64(city.rawValue.utf8.reduce(UInt64(0x9E37_79B9)) { ($0 &* 131) &+ UInt64($1) })
        var rng = SeededRNG(seed: mixedSeed(seed: seed, chunkIndex: chunkIndex) ^ cityHash)
        var index = rng.int(in: 0...(catalog.count - 1))
        if let previousWord, catalog.count > 1, catalog[index] == previousWord {
            index = (index + 1) % catalog.count
        }
        return catalog[index]
    }

    /// Structural safety: plain flat slab, non-boss, no set pieces, no overhead clutter, wide enough,
    /// and clear of nearby boss roofs. Peaked roofs have `solidRects.count > 1` so `isPlainSlab`
    /// automatically excludes them.
    public static func isEligibleRoof(
        _ roof: PigeonChunkSnapshot,
        word: String,
        neighbours: [PigeonChunkSnapshot]
    ) -> Bool {
        guard roof.type == .roof,
              roof.index >= PigeonWordTuning.firstEligibleChunkIndex,
              roof.isPlainSlab,
              !roof.hasSetPiece,
              !roof.isBossLike,
              roof.width >= minWidth(for: word) else {
            return false
        }
        // Keep clear of overhead obstacles that would overlap the perched letters.
        let maxLowY = roof.roofY + PigeonWordTuning.maxAllowedObstacleHeight
        guard roof.obstacleRects.allSatisfy({ $0.maxY <= maxLowY }) else {
            return false
        }
        // Keep clear of nearby boss roofs.
        for other in neighbours where other.index != roof.index && other.isBossLike {
            let gap = max(other.minX - roof.maxX, roof.minX - other.maxX)
            if gap < PigeonWordTuning.bossClearance {
                return false
            }
        }
        return true
    }

    /// Teaching, last-train, and boss stretches never host word formations.
    public static func isExcludedStretch(_ roof: PigeonChunkSnapshot) -> Bool {
        let startMeters = Int(roof.minX / 10)
        let endMeters = Int(roof.maxX / 10)
        if startMeters < PigeonWordTuning.teachingEndMeters { return true }
        if roof.isBossLike { return true }
        let exclusion = PigeonWordTuning.lastTrainExclusion
        return startMeters <= exclusion.upperBound && endMeters >= exclusion.lowerBound
    }

    /// Lays out `word` centered horizontally and elevated cleanly above `roof`.
    public static func layout(word: String, on roof: PigeonChunkSnapshot) -> PigeonWordLayout? {
        let (localPoints, span) = PigeonGlyphFont.layoutPoints(for: word)
        guard !localPoints.isEmpty else { return nil }
        guard roof.width >= minWidth(for: word) else { return nil }

        let originX = roof.minX + (roof.width - span.width) * 0.5
        let originY = roof.roofY + PigeonWordTuning.baseHeightAboveRoof
        let worldPoints = localPoints.map { CGPoint(x: originX + $0.x, y: originY + $0.y) }
        let halfBird = PigeonWordTuning.birdSize * 0.5
        let bounds = CGRect(
            x: originX - halfBird,
            y: originY - halfBird,
            width: span.width + PigeonWordTuning.birdSize,
            height: span.height + PigeonWordTuning.birdSize
        )
        return PigeonWordLayout(
            word: word,
            chunkIndex: roof.index,
            roofY: roof.roofY,
            roofMinX: roof.minX,
            roofMaxX: roof.maxX,
            birdPositions: worldPoints,
            bounds: bounds
        )
    }

    /// Plans a complete word formation for `roof` if eligible and outside excluded stretches.
    public static func plan(
        seed: UInt64,
        city: GameCity,
        roof: PigeonChunkSnapshot,
        neighbours: [PigeonChunkSnapshot],
        avoiding previousWord: String? = nil
    ) -> PigeonWordLayout? {
        guard !isExcludedStretch(roof) else { return nil }
        let chosen = word(seed: seed, city: city, chunkIndex: roof.index, avoiding: previousWord)
        guard isEligibleRoof(roof, word: chosen, neighbours: neighbours) else { return nil }
        return layout(word: chosen, on: roof)
    }
}

// MARK: - Runtime Events & System

public enum PigeonWordEvent: Equatable, Sendable {
    case formationAppeared(word: String, chunkIndex: Int)
    case formationScatterStarted(word: String, at: CGPoint)
    case formationCleared(word: String)
}

/// Endless-only city rooftop pigeon word formation system.
///
/// Spawns city-themed uppercase words made of perched pixel doves above safe plain roofs.
/// As the runner approaches and passes through the word, each dove individually bursts into
/// flight from left to right in a cascading wave, with subtle feather puffs under the global
/// `MotionEffectsPolicy` budget. Purely visual/delightful: never harms, slows, or blocks.
@MainActor
public final class PigeonWordFormationSystem {
    private struct BirdState {
        let node: SKSpriteNode
        let initialX: CGFloat
        let initialY: CGFloat
        var scattered: Bool = false
        var finished: Bool = false
        var age: TimeInterval = 0
        var velocity: CGVector = .zero
        var liftAccel: CGFloat = 0
        var flutterFreq: CGFloat = 0
        var flutterAmp: CGFloat = 0
        var flutterPhase: CGFloat = 0
        var fadeDelay: TimeInterval = PigeonWordTuning.birdFadeDelay
        var fadeDuration: TimeInterval = PigeonWordTuning.birdFadeDuration
    }

    private struct Formation {
        let layout: PigeonWordLayout
        let root: SKNode
        let backdrop: SKNode
        var birds: [BirdState]
        var rng: SeededRNG
        var hasStartedScattering: Bool = false
        var scatteredCount: Int = 0
        var feathersSpawned: Int = 0
        var backdropFadeTimer: TimeInterval = 0

        var word: String { layout.word }
        var chunkIndex: Int { layout.chunkIndex }
        var progress: Double {
            guard !birds.isEmpty else { return 0 }
            return Double(scatteredCount) / Double(birds.count)
        }
        var isCompletelyFinished: Bool {
            !birds.isEmpty && birds.allSatisfy(\.finished)
        }
    }

    public static let rootNodeName = "pigeonWord.formation"
    public static let birdNodeName = "pigeonWord.bird"
    public static let backdropNodeName = "pigeonWord.backdrop"

    public private(set) var isEnabled: Bool = false
    public private(set) var activeChunkIndex: Int?
    public private(set) var activeWord: String?
    public private(set) var totalFormationsShown: Int = 0
    public private(set) var totalFormationsScattered: Int = 0
    public private(set) var scatterProgress: Double = 0

    private var seed: UInt64 = 0
    private var city: GameCity = .newYork
    private weak var worldLayer: SKNode?
    private var decidedChunks: Set<Int> = []
    private var lastOfferRoofMaxX: CGFloat = -.greatestFiniteMagnitude
    private var lastWordShown: String?
    private var active: Formation?
    private var retiring: [Formation] = []

    public init() {}

    // MARK: Lifecycle

    /// Starts a new run. Daily mode (`endless: false`) keeps the system strictly disabled and inert.
    public func reset(seed: UInt64, city: GameCity, endless: Bool, worldLayer: SKNode) {
        clear()
        self.seed = seed
        self.city = city
        self.worldLayer = worldLayer
        isEnabled = endless
    }

    /// Removes every formation node and forgets all run state. Safe to call at any time.
    public func clear() {
        removeAllNodes()
        active = nil
        retiring.removeAll()
        activeChunkIndex = nil
        activeWord = nil
        scatterProgress = 0
        decidedChunks.removeAll()
        lastOfferRoofMaxX = -.greatestFiniteMagnitude
        lastWordShown = nil
        totalFormationsShown = 0
        totalFormationsScattered = 0
        isEnabled = false
        seed = 0
    }

    /// Death, boss takeover, or leaving play: removes live formations while keeping run totals.
    public func dismiss() {
        removeAllNodes()
        active = nil
        retiring.removeAll()
        activeChunkIndex = nil
        activeWord = nil
        scatterProgress = 0
    }

    private func removeAllNodes() {
        if let active {
            teardown(active.root)
        }
        for formation in retiring {
            teardown(formation.root)
        }
    }

    private func teardown(_ root: SKNode) {
        root.removeAllActions()
        for child in root.children {
            child.removeAllActions()
        }
        root.removeFromParent()
    }

    // MARK: Inspection

    public var hasActiveFormation: Bool { active != nil }
    public var formationRootNode: SKNode? { active?.root }
    public var activeLayout: PigeonWordLayout? { active?.layout }
    public var activeBirdInitialXs: [CGFloat] { active?.birds.map(\.initialX) ?? [] }
    public var activeScatteredFlags: [Bool] { active?.birds.map(\.scattered) ?? [] }

    // MARK: Update

    @discardableResult
    public func update(_ frame: RooftopPigeonFrame, reservedRoofs: Set<Int> = []) -> [PigeonWordEvent] {
        guard isEnabled else { return [] }
        var events: [PigeonWordEvent] = []
        let dt = min(max(frame.dt, 0), 0.05)

        if let oldest = frame.chunks.first?.index, decidedChunks.count > frame.chunks.count {
            decidedChunks = decidedChunks.filter { $0 >= oldest }
        }

        // Advance any previously-scattered formations finishing their exit flight.
        if !retiring.isEmpty {
            var remaining: [Formation] = []
            for var formation in retiring {
                advance(&formation, frame: frame, dt: dt, events: &events)
                let farOffscreen = formation.layout.roofMaxX < frame.cameraLeftX - 240
                if formation.isCompletelyFinished || farOffscreen {
                    teardown(formation.root)
                    events.append(.formationCleared(word: formation.word))
                } else {
                    remaining.append(formation)
                }
            }
            retiring = remaining
        }

        // Handle active formation lifecycle, recycling, and scatter wave.
        if var current = active {
            let chunkExists = frame.chunks.contains { $0.index == current.chunkIndex }
            let roofOffscreen = current.layout.roofMaxX < frame.cameraLeftX - 80

            if !current.hasStartedScattering && (!chunkExists || roofOffscreen) {
                teardown(current.root)
                let clearedWord = current.word
                active = nil
                activeChunkIndex = nil
                activeWord = nil
                scatterProgress = 0
                events.append(.formationCleared(word: clearedWord))
            } else {
                advance(&current, frame: frame, dt: dt, events: &events)
                scatterProgress = current.progress

                let farOffscreen = current.layout.roofMaxX < frame.cameraLeftX - 240
                if current.isCompletelyFinished || (current.hasStartedScattering && farOffscreen) {
                    teardown(current.root)
                    let clearedWord = current.word
                    active = nil
                    activeChunkIndex = nil
                    activeWord = nil
                    scatterProgress = 0
                    events.append(.formationCleared(word: clearedWord))
                } else {
                    active = current
                }
            }
        }

        // Offer a new formation when no primary formation is active, or when the current
        // formation has fully scattered and room remains for a retiring fade-out.
        let canOfferNew = active == nil
            || (active!.progress >= 1.0
                && retiring.count + 1 < PigeonWordTuning.maxLiveFormations
                && frame.playerX > active!.layout.bounds.maxX + 40)
        if canOfferNew, let spawned = offerIfDue(frame, reservedRoofs: reservedRoofs) {
            events.append(.formationAppeared(word: spawned.word, chunkIndex: spawned.chunkIndex))
        }

        return events
    }

    // MARK: Offering

    private func offerIfDue(_ frame: RooftopPigeonFrame, reservedRoofs: Set<Int>) -> PigeonWordLayout? {
        guard !frame.attentionBusy else { return nil }
        guard worldLayer != nil else { return nil }

        for roof in frame.chunks where !decidedChunks.contains(roof.index) {
            // Never spawn on roofs the runner has already reached.
            guard roof.minX > frame.playerX + 24 else {
                decidedChunks.insert(roof.index)
                continue
            }
            decidedChunks.insert(roof.index)

            guard !reservedRoofs.contains(roof.index) else { continue }
            guard frame.nextBossWorldX - roof.maxX >= PigeonWordTuning.bossClearance else { continue }
            guard roof.minX - lastOfferRoofMaxX >= PigeonWordTuning.cooldownDistance else { continue }
            guard PigeonWordPlanner.offerRoll(seed: seed, chunkIndex: roof.index) < PigeonWordTuning.offerChance else { continue }

            guard let layout = PigeonWordPlanner.plan(
                seed: seed,
                city: city,
                roof: roof,
                neighbours: frame.chunks,
                avoiding: lastWordShown
            ) else { continue }

            // Avoid visible pop-in when a finite camera right edge is supplied.
            if frame.cameraRightX.isFinite, layout.bounds.minX < frame.cameraRightX + 12 {
                continue
            }

            if let previous = active {
                retiring.append(previous)
                active = nil
                activeChunkIndex = nil
                activeWord = nil
                scatterProgress = 0
            }

            spawn(layout)
            lastOfferRoofMaxX = roof.maxX
            lastWordShown = layout.word
            return layout
        }
        return nil
    }

    // MARK: Spawning & Visuals

    private func spawn(_ layout: PigeonWordLayout) {
        guard let worldLayer else { return }

        let root = SKNode()
        root.name = Self.rootNodeName
        root.zPosition = GameConfig.playerZ - 1.5

        let backdrop = makeBackdrop(for: layout)
        root.addChild(backdrop)

        let frames = AssetManifest.shared.doveFrames
        let idleTexture = frames.count >= 4 ? frames[3] : frames.first
        idleTexture?.filteringMode = .nearest

        var rng = SeededRNG(seed: PigeonWordPlanner.mixedSeed(seed: seed, chunkIndex: layout.chunkIndex) ^ 0xBADC_0FFE_E001)
        let reducedMotion = MotionEffectsPolicy.prefersReducedMotion
        let birdSize = CGSize(width: PigeonWordTuning.birdSize, height: PigeonWordTuning.birdSize)

        var birds: [BirdState] = []
        birds.reserveCapacity(layout.birdPositions.count)

        for (idx, pos) in layout.birdPositions.enumerated() {
            let sprite: SKSpriteNode
            if let idleTexture {
                sprite = SKSpriteNode(texture: idleTexture, size: birdSize)
            } else {
                sprite = SKSpriteNode(color: .white, size: birdSize)
            }
            sprite.name = Self.birdNodeName
            sprite.position = pos
            sprite.zPosition = 0.5
            // Slight organic variety in facing direction while perched.
            sprite.xScale = rng.bool(chance: 0.7) ? 1 : -1

            if !reducedMotion {
                applyIdleMotion(to: sprite, index: idx, rng: &rng)
            }

            root.addChild(sprite)
            birds.append(BirdState(node: sprite, initialX: pos.x, initialY: pos.y))
        }

        worldLayer.addChild(root)

        let formation = Formation(
            layout: layout,
            root: root,
            backdrop: backdrop,
            birds: birds,
            rng: rng
        )
        active = formation
        activeChunkIndex = layout.chunkIndex
        activeWord = layout.word
        scatterProgress = 0
        totalFormationsShown += 1
    }

    /// Subtle dark roost halo + crisp per-dove silhouette shadow pips so white pixel doves read
    /// sharply on both bright sunny/day skies and dark night skies.
    private func makeBackdrop(for layout: PigeonWordLayout) -> SKNode {
        let container = SKNode()
        container.name = Self.backdropNodeName
        container.zPosition = 0

        let panelRect = layout.bounds.insetBy(dx: -10, dy: -7)
        let panel = SKShapeNode(rect: panelRect, cornerRadius: 8)
        panel.fillColor = UIColor(red: 0.04, green: 0.06, blue: 0.11, alpha: 0.24)
        panel.strokeColor = UIColor.white.withAlphaComponent(0.12)
        panel.lineWidth = 1
        panel.glowWidth = 0
        container.addChild(panel)

        // Single combined shadow path behind every perched bird (1 draw call, crisp contrast).
        let pipPath = CGMutablePath()
        let pipRadius = PigeonWordTuning.birdSize * 0.48
        for pos in layout.birdPositions {
            let rect = CGRect(
                x: pos.x - pipRadius,
                y: pos.y - pipRadius - 0.6,
                width: pipRadius * 2,
                height: pipRadius * 2
            )
            pipPath.addEllipse(in: rect)
        }
        let pips = SKShapeNode(path: pipPath)
        pips.fillColor = UIColor(white: 0.03, alpha: 0.48)
        pips.strokeColor = .clear
        pips.lineWidth = 0
        pips.zPosition = 0.1
        container.addChild(pips)

        return container
    }

    private func applyIdleMotion(to bird: SKSpriteNode, index: Int, rng: inout SeededRNG) {
        let wait = rng.double(in: 0.0...0.65)
        let bobAmp = CGFloat(rng.double(in: 0.7...1.3))
        let bobHalf = rng.double(in: 0.38...0.58)
        let isHopper = (index % 5 == 0)

        let cycle: SKAction
        if isHopper {
            let pause = rng.double(in: 0.9...1.8)
            cycle = .sequence([
                .wait(forDuration: pause),
                .moveBy(x: 0, y: 2.2, duration: 0.09),
                .moveBy(x: 0, y: -2.2, duration: 0.11)
            ])
        } else {
            cycle = .sequence([
                .moveBy(x: 0, y: bobAmp, duration: bobHalf),
                .moveBy(x: 0, y: -bobAmp, duration: bobHalf)
            ])
        }
        bird.run(.sequence([.wait(forDuration: wait), .repeatForever(cycle)]), withKey: "pigeonWord.idle")
    }

    // MARK: Scatter Wave Simulation

    private func advance(
        _ formation: inout Formation,
        frame: RooftopPigeonFrame,
        dt: TimeInterval,
        events: inout [PigeonWordEvent]
    ) {
        let fdt = CGFloat(dt)
        let triggerThreshold = frame.playerX + PigeonWordTuning.scatterLead
        let frames = AssetManifest.shared.doveFrames
        let reducedMotion = MotionEffectsPolicy.prefersReducedMotion

        for i in formation.birds.indices {
            if !formation.birds[i].scattered && formation.birds[i].initialX <= triggerThreshold {
                triggerScatter(
                    index: i,
                    formation: &formation,
                    runnerSpeed: frame.playerSpeed,
                    doveFrames: frames,
                    reducedMotion: reducedMotion,
                    events: &events
                )
            }

            guard formation.birds[i].scattered && !formation.birds[i].finished else { continue }
            formation.birds[i].age += dt

            formation.birds[i].velocity.dy += formation.birds[i].liftAccel * fdt
            let wobbleX: CGFloat = reducedMotion
                ? 0
                : CGFloat(sin(formation.birds[i].age * Double(formation.birds[i].flutterFreq) + Double(formation.birds[i].flutterPhase)))
                    * formation.birds[i].flutterAmp
            let wobbleY: CGFloat = reducedMotion
                ? 0
                : CGFloat(cos(formation.birds[i].age * Double(formation.birds[i].flutterFreq) * 1.15 + Double(formation.birds[i].flutterPhase)))
                    * (formation.birds[i].flutterAmp * 0.5)

            let node = formation.birds[i].node
            node.position.x += (formation.birds[i].velocity.dx + wobbleX) * fdt
            node.position.y += (formation.birds[i].velocity.dy + wobbleY) * fdt

            let fadeStart = formation.birds[i].fadeDelay
            let fadeDuration = formation.birds[i].fadeDuration
            if formation.birds[i].age >= fadeStart {
                let t = min(1.0, (formation.birds[i].age - fadeStart) / max(0.05, fadeDuration))
                node.alpha = CGFloat(1.0 - t)
                if t >= 1.0 {
                    node.isHidden = true
                    node.removeAllActions()
                    formation.birds[i].finished = true
                }
            }
        }

        if formation.hasStartedScattering {
            formation.backdropFadeTimer += dt
            let progressAlpha = max(0.0, 1.0 - formation.progress * 1.5)
            let timeAlpha = max(0.0, 1.0 - formation.backdropFadeTimer / 0.35)
            formation.backdrop.alpha = CGFloat(min(progressAlpha, timeAlpha))
            if formation.backdrop.alpha <= 0.01 {
                formation.backdrop.isHidden = true
            }
        }
    }

    private func triggerScatter(
        index: Int,
        formation: inout Formation,
        runnerSpeed: CGFloat,
        doveFrames: [SKTexture],
        reducedMotion: Bool,
        events: inout [PigeonWordEvent]
    ) {
        formation.birds[index].scattered = true
        formation.scatteredCount += 1

        if !formation.hasStartedScattering {
            formation.hasStartedScattering = true
            totalFormationsScattered += 1
            events.append(.formationScatterStarted(word: formation.word, at: formation.layout.center))
        }

        let node = formation.birds[index].node
        node.removeAction(forKey: "pigeonWord.idle")

        if doveFrames.count >= 3 {
            if reducedMotion {
                node.texture = doveFrames[1]
            } else {
                let start = index % 3
                let cycle = [doveFrames[start], doveFrames[(start + 1) % 3], doveFrames[(start + 2) % 3]]
                node.run(
                    .repeatForever(.animate(with: cycle, timePerFrame: 1.0 / 16.0, resize: false, restore: false)),
                    withKey: "pigeonWord.fly"
                )
            }
        }

        let momentumBoost = max(0, runnerSpeed) * formation.rng.cgFloat(in: 0.18...0.55)
        let driftX = formation.rng.cgFloat(in: -55...140)
        let vx = momentumBoost + driftX
        let vy = formation.rng.cgFloat(in: 85...190)

        formation.birds[index].velocity = CGVector(dx: vx, dy: vy)
        formation.birds[index].liftAccel = formation.rng.cgFloat(in: 45...115)
        formation.birds[index].flutterFreq = formation.rng.cgFloat(in: 7.5...13.0)
        formation.birds[index].flutterAmp = formation.rng.cgFloat(in: 12...26)
        formation.birds[index].flutterPhase = formation.rng.cgFloat(in: 0...(CGFloat.pi * 2))
        formation.birds[index].fadeDelay = formation.rng.double(in: 0.48...0.68)
        formation.birds[index].fadeDuration = formation.rng.double(in: 0.36...0.52)
        node.xScale = vx >= 0 ? 1 : -1

        // Occasional tiny feather puff, strictly honoring Reduce Motion and transient budget.
        if !reducedMotion,
           formation.feathersSpawned < PigeonWordTuning.maxFeathersPerFormation,
           index % 4 == 0,
           let parent = worldLayer,
           MotionEffectsPolicy.remainingBudget(in: parent) > 4 {
            spawnFeatherPuff(at: node.position, into: parent, rng: &formation.rng)
            formation.feathersSpawned += 1
        }
    }

    private func spawnFeatherPuff(at origin: CGPoint, into parent: SKNode, rng: inout SeededRNG) {
        let feather = SKSpriteNode(
            color: UIColor(white: 0.96, alpha: 0.85),
            size: CGSize(width: 3, height: 2)
        )
        feather.position = origin
        feather.zPosition = GameConfig.playerZ - 1
        guard MotionEffectsPolicy.attachTransient(feather, to: parent) else { return }

        let dx = rng.cgFloat(in: -16...24)
        let dy = rng.cgFloat(in: -12...14)
        let rot = MotionEffectsPolicy.allowsParticleSpin ? rng.cgFloat(in: -2.2...2.2) : 0
        let duration = rng.double(in: 0.35...0.55)
        feather.run(.sequence([
            .group([
                .moveBy(x: dx, y: dy, duration: duration),
                .rotate(byAngle: rot, duration: duration),
                .fadeOut(withDuration: duration)
            ]),
            .removeFromParent()
        ]))
    }
}
