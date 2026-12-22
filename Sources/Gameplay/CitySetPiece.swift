import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Large endless-only set pieces. Each one is a whole stretch with an ordinary roof
/// at both ends, and it asks the runner for one obvious action.
public enum CitySetPieceKind: String, CaseIterable, Equatable, Sendable {
    /// San Francisco: roofs step down, the runner slides, and jumps only at a marked lip.
    case longDownhill
    /// Other cities: an occasional short slope with the same slide rule.
    case shortSlope
    /// Shanghai, Barcelona, Bangkok, and rarely San Francisco: jump onto the boat.
    case waterCrossing
    /// One indoor corridor with a single beam to slide under.
    case longCorridor
    /// A shorter indoor room with the same single beam.
    case buildingInterior
    /// A run of narrow roofs. Every gap is a jump.
    case shortRoofs
    /// Roofs step down one tile at a time. Every step is a jump.
    case stairDescent
    /// Long roofs with ordinary gaps and nothing else to read.
    case wideRoofs
    /// A raised deck: jump up onto it, run, jump back down.
    case upperDeck
    /// A broken span with one wide gap to clear.
    case brokenBridge
    /// A rooftop billboard the runner lands on and leaves.
    case billboardTop
    /// Stopped cars on a jammed road. Jump from roof to roof.
    case carRoofs
    /// One roof is already falling. Jump off it before it drops away.
    case collapseEscape

    /// The action the stretch is built around. Selection and tests read this, not the art.
    public var obviousAction: CitySetPieceAction {
        switch self {
        case .longDownhill, .shortSlope: return .jumpAtMarkedTakeoff
        case .waterCrossing: return .jumpOntoBoat
        case .longCorridor, .buildingInterior: return .slideUnderBeam
        case .shortRoofs, .stairDescent, .wideRoofs, .upperDeck, .brokenBridge,
             .billboardTop, .carRoofs, .collapseEscape:
            return .jumpGaps
        }
    }

    /// Slopes slide on their own and only allow a jump at the marked lip.
    var forcesSlide: Bool { self == .longDownhill || self == .shortSlope }
}

public enum CitySetPieceAction: String, Equatable, Sendable {
    case jumpAtMarkedTakeoff
    case jumpOntoBoat
    case slideUnderBeam
    case jumpGaps
}

/// One chunk inside a planned stretch. Geometry is decided before anything is spawned.
struct CitySetPieceStep: Equatable {
    enum Role: Equatable {
        /// Ordinary roof inside the stretch. Slide lock and water do not apply.
        case landing
        case slope
        /// A thin deck: a boat or a car roof. A miss drops past it.
        case deck
        case corridor
        /// A roof that is already falling when the runner lands.
        case collapse
        /// Ordinary roof the runner leaves onto.
        case exit
    }

    var role: Role
    var type: SequenceType
    var originX: CGFloat
    var topY: CGFloat
    var width: CGFloat
    var hallHeight: CGFloat
    /// Water the runner dies in. Empty except on a water crossing.
    var water: CGRect?
    /// Beam origin, corridor only.
    var beamX: CGFloat?
    /// Billboard panel height, billboard top only.
    var panelHeight: CGFloat = 0
}

/// A fully planned stretch. The builder realizes `steps` in order and does not reroll them.
struct CitySetPiecePlan: Equatable {
    var kind: CitySetPieceKind
    var steps: [CitySetPieceStep]
    /// Inclusive world-x span from the entrance lip through the exit roof.
    var startX: CGFloat
    var endX: CGFloat

    var lengthMeters: CGFloat { (endX - startX) / 10 }
}

/// Chooses and lays out city set pieces. Daily generation never calls this.
enum CitySetPiecePlanner {
    /// First distance at which a set piece may start. The opening stays ordinary roofs.
    static let earliestMeters = 700
    /// Until this distance each common piece is introduced once, in catalog order.
    static let introductionEndMeters = 1_600
    /// After this distance stretches may follow each other more closely.
    static let closeSpacingMeters = 3_200
    /// Ordinary roofs required after a stretch before another may start.
    /// Wide enough that splits, stamps, and the ordinary relief roofs still appear.
    static let ordinaryRoofsBetweenIntro = 2
    static let ordinaryRoofsBetween = 8
    static let ordinaryRoofsBetweenLate = 7
    static let minLength: CGFloat = 800
    static let maxLength: CGFloat = 1_800
    /// Marked takeoff is wider than the ordinary perfect-edge window.
    static let markedTakeoffWidth: CGFloat = 78
    /// Chance that a San Francisco stretch past the introduction is the water variant.
    static let sanFranciscoWaterChance = 0.15
    /// Chance that another city's stretch past the introduction is a short slope.
    static let shortSlopeChance = 0.10

    /// The city's common pieces, in the order they are introduced.
    static func catalog(for city: GameCity) -> [CitySetPieceKind] {
        switch city {
        case .newYork: return [.wideRoofs, .upperDeck, .brokenBridge, .billboardTop]
        case .losAngeles: return [.carRoofs, .wideRoofs, .brokenBridge, .shortRoofs]
        case .sanFrancisco: return [.longDownhill, .stairDescent, .shortRoofs, .brokenBridge]
        case .tokyo: return [.longCorridor, .shortRoofs, .upperDeck, .buildingInterior]
        case .london: return [.longCorridor, .collapseEscape, .wideRoofs, .buildingInterior]
        case .barcelona: return [.shortRoofs, .waterCrossing, .stairDescent, .brokenBridge]
        case .beijing: return [.wideRoofs, .carRoofs, .shortRoofs, .longCorridor]
        case .shanghai: return [.waterCrossing, .longCorridor, .wideRoofs, .upperDeck]
        case .bangkok: return [.waterCrossing, .carRoofs, .longCorridor, .brokenBridge]
        }
    }

    static func allowsWater(_ city: GameCity) -> Bool {
        city == .shanghai || city == .barcelona || city == .bangkok || city == .sanFrancisco
    }

    /// Picks the next stretch. Before 1600 m the catalog is introduced in order;
    /// afterwards pieces vary, with San Francisco water and other cities' short slopes rare.
    static func choose(
        city: GameCity,
        meters: Int,
        introduced: [CitySetPieceKind],
        last: CitySetPieceKind?,
        rng: inout SeededRNG
    ) -> CitySetPieceKind? {
        let common = catalog(for: city)
        guard !common.isEmpty else { return nil }
        if let unintroduced = common.first(where: { !introduced.contains($0) }) {
            return unintroduced
        }
        if meters < introductionEndMeters {
            return common[rng.int(in: 0...(common.count - 1))]
        }
        let roll = rng.cgFloat(in: 0...1)
        if city == .sanFrancisco, roll < CGFloat(sanFranciscoWaterChance) { return .waterCrossing }
        if city != .sanFrancisco, roll < CGFloat(shortSlopeChance) { return .shortSlope }
        var pool = common.filter { $0 != last }
        if pool.isEmpty { pool = common }
        return pool[rng.int(in: 0...(pool.count - 1))]
    }

    static func roofsBetween(meters: Int) -> Int {
        if meters < introductionEndMeters { return ordinaryRoofsBetweenIntro }
        return meters >= closeSpacingMeters ? ordinaryRoofsBetweenLate : ordinaryRoofsBetween
    }

    /// Conservative single-jump reach at the speed the chunk is generated with.
    /// Matches the builder's gap rule so a set piece is not judged more finely at high speed.
    static func safeReach(speed: CGFloat, rise: CGFloat) -> CGFloat {
        let g = GameConfig.gravity
        let vEff = GameConfig.maxJumpSpeed * 1.12
        let disc = max(0, vEff * vEff - 2 * g * rise)
        let air = (vEff + sqrt(disc)) / g
        return max(68, speed * air * 0.66)
    }

    static func gap(speed: CGFloat, rise: CGFloat, rng: inout SeededRNG) -> CGFloat {
        let maxSafe = safeReach(speed: speed, rise: rise)
        let minGap = max(64, min(maxSafe * 0.45, maxSafe - 24))
        let raw = rng.cgFloat(in: minGap...max(minGap, maxSafe))
        return floor(raw / GameConfig.tileSize) * GameConfig.tileSize
    }

    /// A gap close to the reach limit, for the one wide jump of a broken bridge.
    static func wideGap(speed: CGFloat, rise: CGFloat) -> CGFloat {
        let reach = safeReach(speed: speed, rise: rise)
        return max(64, floor((reach - 8) / GameConfig.tileSize) * GameConfig.tileSize)
    }

    /// How far a held jump carries at this speed. The safe-gap rule is deliberately
    /// shorter; a landing roof still has to be long enough that the held jump comes down on it.
    static func heldJumpReach(speed: CGFloat, drop: CGFloat) -> CGFloat {
        let hold = min(0.35, max(0.12, speed / 2_500))
        let air = 0.70 + hold + max(0, drop) / 480
        return speed * air
    }

    /// Roof width that catches a held jump launched from the previous lip.
    /// Only downhill slopes carry the wider marked takeoff zone.
    static func landingWidth(
        speed: CGFloat,
        gap: CGFloat,
        drop: CGFloat,
        minimum: CGFloat,
        takeoffAllowance: CGFloat = 28
    ) -> CGFloat {
        let needed = heldJumpReach(speed: speed, drop: drop) - gap + takeoffAllowance
        return max(minimum, ceil(needed / GameConfig.tileSize) * GameConfig.tileSize)
    }

    /// Plans a stretch that starts after `entrance`. Returns nil when the stretch
    /// cannot fit the floor, the ceiling, or the jump reach.
    static func plan(
        kind: CitySetPieceKind,
        entrance: CGRect,
        speed: CGFloat,
        city: GameCity = .newYork,
        rng: inout SeededRNG
    ) -> CitySetPiecePlan? {
        let vx = max(GameConfig.initialVelocityX, min(speed, GameConfig.maxVelocityX))
        let steps: [CitySetPieceStep]?
        switch kind {
        case .longDownhill: steps = slope(entrance: entrance, speed: vx, count: 5, rng: &rng)
        case .shortSlope: steps = slope(entrance: entrance, speed: vx, count: 3, rng: &rng)
        case .waterCrossing: steps = water(entrance: entrance, speed: vx, rng: &rng)
        case .longCorridor: steps = corridor(entrance: entrance, speed: vx, width: 980...1_180, rng: &rng)
        case .buildingInterior: steps = corridor(entrance: entrance, speed: vx, width: 620...760, rng: &rng)
        case .shortRoofs: steps = shortRoofs(entrance: entrance, speed: vx, rng: &rng)
        case .stairDescent: steps = stairs(entrance: entrance, speed: vx, rng: &rng)
        // Beijing's wide roofs sit low, close to the hutong line.
        case .wideRoofs: steps = wideRoofs(entrance: entrance, speed: vx, low: city == .beijing, rng: &rng)
        case .upperDeck: steps = upperDeck(entrance: entrance, speed: vx, rng: &rng)
        case .brokenBridge: steps = brokenBridge(entrance: entrance, speed: vx, rng: &rng)
        case .billboardTop: steps = billboard(entrance: entrance, speed: vx, rng: &rng)
        case .carRoofs: steps = carRoofs(entrance: entrance, speed: vx, rng: &rng)
        case .collapseEscape: steps = collapse(entrance: entrance, speed: vx, rng: &rng)
        }
        guard let steps, let last = steps.last else { return nil }
        let plan = CitySetPiecePlan(kind: kind, steps: steps, startX: entrance.maxX, endX: last.originX + last.width)
        // Short slope is the one deliberately brief stretch.
        let floor = kind == .shortSlope ? minLength * 0.5 : minLength * 0.72
        // Held jumps need longer landings, so a stretch may run past the nominal 180 m.
        guard plan.endX - plan.startX >= floor, plan.endX - plan.startX <= maxLength * 2.4 else { return nil }
        guard steps.allSatisfy({ $0.topY >= 38 && $0.topY <= 228 }) else { return nil }
        return plan
    }

    // MARK: - Templates

    private static func step(
        _ role: CitySetPieceStep.Role, _ type: SequenceType = .roof,
        x: CGFloat, top: CGFloat, width: CGFloat
    ) -> CitySetPieceStep {
        CitySetPieceStep(role: role, type: type, originX: x, topY: top, width: width,
                         hallHeight: 0, water: nil, beamX: nil)
    }

    private static func exitStep(after cursor: CGFloat, top: CGFloat, speed: CGFloat, rng: inout SeededRNG) -> CitySetPieceStep? {
        let span = gap(speed: speed, rise: 0, rng: &rng)
        guard span <= safeReach(speed: speed, rise: 0) + 0.5 else { return nil }
        return step(.exit, x: cursor + span, top: top, width: floor(rng.cgFloat(in: 240...300)))
    }

    /// Roofs, each a short drop below the last, then a lower ordinary exit.
    private static func slope(entrance: CGRect, speed: CGFloat, count: Int, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let drop: CGFloat
        if entrance.maxY - CGFloat(count + 1) * tile * 2 >= 48 {
            drop = tile * 2
        } else if entrance.maxY - CGFloat(count + 1) * tile >= 48 {
            drop = tile
        } else {
            return nil
        }
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX
        var top = entrance.maxY
        for _ in 0...count {
            let span = gap(speed: speed, rise: -drop, rng: &rng)
            guard span <= safeReach(speed: speed, rise: -drop) + 0.5 else { return nil }
            top -= drop
            let isExit = steps.count == count
            let base = isExit ? floor(rng.cgFloat(in: 240...300)) : floor(rng.cgFloat(in: 168...208))
            let width = landingWidth(speed: speed, gap: span, drop: drop, minimum: base, takeoffAllowance: markedTakeoffWidth)
            steps.append(step(isExit ? .exit : .slope, x: cursor + span, top: top, width: width))
            cursor += span + width
        }
        return steps
    }

    /// Approach roof, a boat the runner must land on, then an ordinary exit roof.
    private static func water(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let approachWidth = floor(rng.cgFloat(in: 220...280))
        let boatGapGuess = gap(speed: speed, rise: -tile, rng: &rng)
        let boatWidth = landingWidth(speed: speed, gap: boatGapGuess, drop: tile, minimum: floor(rng.cgFloat(in: 200...260)))
        let exitWidth = floor(rng.cgFloat(in: 240...300))
        let approachTop = entrance.maxY
        let boatTop = approachTop - tile
        guard boatTop >= 48 else { return nil }
        let toApproach = gap(speed: speed, rise: 0, rng: &rng)
        let toBoat = boatGapGuess
        let toExit = gap(speed: speed, rise: tile, rng: &rng)
        guard toBoat <= safeReach(speed: speed, rise: -tile) + 0.5,
              toExit <= safeReach(speed: speed, rise: tile) + 0.5 else { return nil }
        let approachOrigin = entrance.maxX + toApproach
        let boatOrigin = approachOrigin + approachWidth + toBoat
        let exitOrigin = boatOrigin + boatWidth + toExit
        let waterTop = boatTop - 12
        let water = CGRect(x: approachOrigin + approachWidth, y: waterTop - 36,
                           width: exitOrigin - (approachOrigin + approachWidth), height: 36)
        guard water.minX >= approachOrigin + approachWidth - 0.5, water.maxX <= exitOrigin + 0.5 else { return nil }
        var boat = step(.deck, x: boatOrigin, top: boatTop, width: boatWidth)
        boat.water = water
        var exit = step(.exit, x: exitOrigin, top: approachTop, width: exitWidth)
        exit.water = water
        return [step(.landing, x: approachOrigin, top: approachTop, width: approachWidth), boat, exit]
    }

    /// One indoor floor with a single overhead beam, entered and left across ordinary gaps.
    private static func corridor(
        entrance: CGRect, speed: CGFloat, width widthRange: ClosedRange<CGFloat>, rng: inout SeededRNG
    ) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let hallHeight = (speed > 480 ? 6 : 5) * tile
        var top = min(max(entrance.maxY, 48), 228 - hallHeight)
        top = min(top, entrance.maxY)
        let rise = top - entrance.maxY
        guard abs(rise) <= 4 * tile else { return nil }
        let entryGap = min(gap(speed: speed, rise: rise, rng: &rng), max(4 * tile, speed * 0.30))
        guard entryGap <= safeReach(speed: speed, rise: rise) + tile else { return nil }
        let width = floor(rng.cgFloat(in: widthRange))
        let origin = entrance.maxX + entryGap
        let exitTop = top + tile
        guard exitTop <= 228 else { return nil }
        let exitGap = gap(speed: speed, rise: tile, rng: &rng)
        guard exitGap <= safeReach(speed: speed, rise: tile) + 0.5 else { return nil }
        var hall = step(.corridor, .hallway, x: origin, top: top, width: width)
        hall.hallHeight = hallHeight
        hall.beamX = origin + width * 0.5
        return [hall, step(.exit, x: origin + width + exitGap, top: exitTop, width: floor(rng.cgFloat(in: 240...300)))]
    }

    /// Narrow roofs at the entrance height. Every gap is a plain jump.
    private static func shortRoofs(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX
        let top = entrance.maxY
        for _ in 0..<4 {
            let span = gap(speed: speed, rise: 0, rng: &rng)
            // Compact enough to read as short roofs while keeping safe landing/exit room.
            let base = floor(rng.cgFloat(in: 240...296))
            let width = landingWidth(speed: speed, gap: span, drop: 0, minimum: base)
            steps.append(step(.landing, x: cursor + span, top: top, width: width))
            cursor += span + width
        }
        guard let exit = exitStep(after: cursor, top: top, speed: speed, rng: &rng) else { return nil }
        return steps + [exit]
    }

    /// Roofs stepping down one tile. Unlike the downhill, the runner jumps each step.
    private static func stairs(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let fitting = Int((entrance.maxY - 48) / tile)
        let count = min(6, fitting)
        guard count >= 2 else { return nil }
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX
        var top = entrance.maxY
        for _ in 0..<count {
            let span = gap(speed: speed, rise: -tile, rng: &rng)
            top -= tile
            let base = floor(rng.cgFloat(in: 256...320))
            let width = landingWidth(speed: speed, gap: span, drop: tile, minimum: base)
            steps.append(step(.landing, x: cursor + span, top: top, width: width))
            cursor += span + width
        }
        guard let exit = exitStep(after: cursor, top: top, speed: speed, rng: &rng) else { return nil }
        return steps + [exit]
    }

    /// Three long roofs. Low cities keep them close to the street line.
    private static func wideRoofs(entrance: CGRect, speed: CGFloat, low: Bool, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX
        var previousTop = entrance.maxY
        for _ in 0..<3 {
            let top = low ? min(entrance.maxY, 128) : entrance.maxY
            let rise = top - previousTop
            let span = gap(speed: speed, rise: rise, rng: &rng)
            guard span <= safeReach(speed: speed, rise: rise) + 0.5 else { return nil }
            let width = floor(rng.cgFloat(in: 340...420))
            steps.append(step(.landing, x: cursor + span, top: top, width: width))
            cursor += span + width
            previousTop = top
        }
        guard let exit = exitStep(after: cursor, top: previousTop, speed: speed, rng: &rng) else { return nil }
        return steps + [exit]
    }

    /// Jump up onto a raised deck, then back down to an ordinary roof.
    private static func upperDeck(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        // A high entrance cannot climb two tiles under the ceiling. Drop the approach
        // so the raised deck still fits, then return to the entrance height.
        let approachTop = min(entrance.maxY, 228 - 2 * tile)
        let deckTop = approachTop + 2 * tile
        guard deckTop <= 228, approachTop >= 48 else { return nil }
        let approachWidth = floor(rng.cgFloat(in: 220...280))
        let approachRise = approachTop - entrance.maxY
        let toApproach = gap(speed: speed, rise: approachRise, rng: &rng)
        guard toApproach <= safeReach(speed: speed, rise: approachRise) + 0.5 else { return nil }
        let approachOrigin = entrance.maxX + toApproach
        let up = gap(speed: speed, rise: 2 * tile, rng: &rng)
        guard up <= safeReach(speed: speed, rise: 2 * tile) + 0.5 else { return nil }
        let deckWidth = floor(rng.cgFloat(in: 420...520))
        let deckOrigin = approachOrigin + approachWidth + up
        // Leave onto the approach height. Climbing back to a high entrance would put the
        // exit level with the deck, and the drop-sized gap would no longer be reachable.
        let down = gap(speed: speed, rise: -2 * tile, rng: &rng)
        guard down <= safeReach(speed: speed, rise: -2 * tile) + 0.5 else { return nil }
        let exitWidth = floor(rng.cgFloat(in: 240...300))
        return [
            step(.landing, x: approachOrigin, top: approachTop, width: approachWidth),
            step(.landing, x: deckOrigin, top: deckTop, width: deckWidth),
            step(.exit, x: deckOrigin + deckWidth + down, top: approachTop, width: exitWidth)
        ]
    }

    /// Two bridge ends with one wide gap between them.
    private static func brokenBridge(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let top = entrance.maxY
        let approachWidth = floor(rng.cgFloat(in: 300...360))
        let span = wideGap(speed: speed, rise: 0)
        guard span >= 64 else { return nil }
        // Side gaps stay clearly shorter so the broken span is the one wide jump.
        let sideGap = min(gap(speed: speed, rise: 0, rng: &rng), floor(span * 0.55 / GameConfig.tileSize) * GameConfig.tileSize)
        let approachOrigin = entrance.maxX + max(64, sideGap)
        let farBase = floor(rng.cgFloat(in: 300...360))
        let farWidth = landingWidth(speed: speed, gap: span, drop: 0, minimum: farBase)
        let farOrigin = approachOrigin + approachWidth + span
        let exitGap = max(64, sideGap)
        let exitWidth = floor(rng.cgFloat(in: 240...300))
        let exit = step(.exit, x: farOrigin + farWidth + exitGap, top: top, width: exitWidth)
        return [
            step(.landing, x: approachOrigin, top: top, width: approachWidth),
            step(.landing, x: farOrigin, top: top, width: farWidth),
            exit
        ]
    }

    /// A billboard panel the runner lands on, level with the entrance roof.
    private static func billboard(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let top = entrance.maxY
        let panel = 4 * tile
        guard top >= 48 else { return nil }
        let approachWidth = floor(rng.cgFloat(in: 220...280))
        let approachOrigin = entrance.maxX + gap(speed: speed, rise: 0, rng: &rng)
        let toPanel = gap(speed: speed, rise: 0, rng: &rng)
        let panelWidth = 12 * tile
        let panelOrigin = approachOrigin + approachWidth + toPanel
        let offPanel = gap(speed: speed, rise: 0, rng: &rng)
        let exitWidth = floor(rng.cgFloat(in: 240...300))
        // A plain roof slab keeps the planned width; the billboard snap would resize it.
        var board = step(.landing, x: panelOrigin, top: top, width: panelWidth)
        board.panelHeight = panel
        return [
            step(.landing, x: approachOrigin, top: top, width: approachWidth),
            board,
            step(.exit, x: panelOrigin + panelWidth + offPanel, top: top, width: exitWidth)
        ]
    }

    /// Car roofs one tile below the road. Each car is a thin deck; a miss drops to the street.
    private static func carRoofs(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let tile = GameConfig.tileSize
        let carTop = max(48, entrance.maxY - tile)
        guard carTop < entrance.maxY else { return nil }
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX
        var previousTop = entrance.maxY
        for _ in 0..<4 {
            let rise = carTop - previousTop
            let span = gap(speed: speed, rise: rise, rng: &rng)
            guard span <= safeReach(speed: speed, rise: rise) + 0.5 else { return nil }
            let base = floor(rng.cgFloat(in: 160...200))
            let width = landingWidth(speed: speed, gap: span, drop: entrance.maxY - carTop, minimum: base)
            steps.append(step(.deck, x: cursor + span, top: carTop, width: width))
            cursor += span + width
            previousTop = carTop
        }
        let up = gap(speed: speed, rise: tile, rng: &rng)
        guard up <= safeReach(speed: speed, rise: tile) + 0.5 else { return nil }
        steps.append(step(.exit, x: cursor + up, top: entrance.maxY, width: floor(rng.cgFloat(in: 240...300))))
        return steps
    }

    /// One roof that starts falling as soon as the runner lands on it.
    private static func collapse(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let top = entrance.maxY
        let approachWidth = floor(rng.cgFloat(in: 220...280))
        let approachOrigin = entrance.maxX + gap(speed: speed, rise: 0, rng: &rng)
        // Short gaps on both sides so the runner clears the roof before it sinks.
        let reach = safeReach(speed: speed, rise: 0)
        let short = max(64, floor(reach * 0.5 / GameConfig.tileSize) * GameConfig.tileSize)
        let fallingWidth = floor(rng.cgFloat(in: 260...320))
        let fallingOrigin = approachOrigin + approachWidth + short
        let exitWidth = floor(rng.cgFloat(in: 240...300))
        return [
            step(.landing, x: approachOrigin, top: top, width: approachWidth),
            step(.collapse, .collapse, x: fallingOrigin, top: top, width: fallingWidth),
            step(.exit, x: fallingOrigin + fallingWidth + short, top: top, width: exitWidth)
        ]
    }
}

/// Original pixel dressing for the set pieces. No bundled images.
enum CitySetPieceVisuals {
    @MainActor
    static func addDownhillMarks(to root: SKNode, roof: CGRect, theme: ThemePalette) {
        // Wide painted lip. The ordinary edge marker stays; this band is the only jump cue.
        let band = SKSpriteNode(
            color: theme.accent.withAlphaComponent(0.92),
            size: CGSize(width: CitySetPiecePlanner.markedTakeoffWidth, height: 6)
        )
        band.anchorPoint = CGPoint(x: 1, y: 1)
        band.position = CGPoint(x: roof.maxX, y: roof.maxY)
        band.zPosition = 6
        band.name = "setPieceTakeoff"
        root.addChild(band)
        for i in 0..<3 {
            let chevron = SKSpriteNode(
                color: UIColor(white: 0.95, alpha: 0.9),
                size: CGSize(width: 10, height: 3)
            )
            chevron.position = CGPoint(x: roof.maxX - 18 - CGFloat(i) * 16, y: roof.maxY + 8)
            chevron.zRotation = -0.5
            chevron.zPosition = 6
            root.addChild(chevron)
        }
    }

    @MainActor
    static func addWater(
        to root: SKNode,
        water: CGRect,
        boat: CGRect?,
        city: GameCity,
        theme: ThemePalette
    ) {
        let deep: UIColor
        let shallow: UIColor
        switch city {
        case .barcelona:
            deep = UIColor(red: 0.05, green: 0.38, blue: 0.48, alpha: 1)
            shallow = UIColor(red: 0.18, green: 0.62, blue: 0.68, alpha: 1)
        case .bangkok:
            deep = UIColor(red: 0.08, green: 0.28, blue: 0.26, alpha: 1)
            shallow = UIColor(red: 0.20, green: 0.48, blue: 0.40, alpha: 1)
        default:
            deep = UIColor(red: 0.04, green: 0.22, blue: 0.38, alpha: 1)
            shallow = UIColor(red: 0.12, green: 0.46, blue: 0.62, alpha: 1)
        }
        let body = SKSpriteNode(color: deep, size: water.size)
        body.position = CGPoint(x: water.midX, y: water.midY)
        body.zPosition = 3
        body.name = "setPieceWater"
        root.addChild(body)
        let line = SKSpriteNode(color: shallow, size: CGSize(width: water.width, height: 4))
        line.position = CGPoint(x: water.midX, y: water.maxY - 2)
        line.zPosition = 3.1
        root.addChild(line)
        _ = theme

        guard let boat else { return }
        let hullColor: UIColor
        switch city {
        case .barcelona: hullColor = UIColor(red: 0.86, green: 0.74, blue: 0.42, alpha: 1)
        case .bangkok: hullColor = UIColor(red: 0.72, green: 0.42, blue: 0.22, alpha: 1)
        default: hullColor = UIColor(red: 0.55, green: 0.32, blue: 0.18, alpha: 1)
        }
        let hull = SKSpriteNode(color: hullColor, size: CGSize(width: boat.width, height: 18))
        hull.position = CGPoint(x: boat.midX, y: boat.maxY - 9)
        hull.zPosition = 4
        hull.name = "setPieceBoat"
        root.addChild(hull)
        let deck = SKSpriteNode(
            color: UIColor(red: 0.82, green: 0.66, blue: 0.40, alpha: 1),
            size: CGSize(width: boat.width - 16, height: 4)
        )
        deck.position = CGPoint(x: boat.midX, y: boat.maxY - 2)
        deck.zPosition = 4.1
        root.addChild(deck)
        // A short cabin so the pontoon reads as a boat, kept below the runner's silhouette.
        let cabin = SKSpriteNode(
            color: UIColor(red: 0.90, green: 0.90, blue: 0.86, alpha: 1),
            size: CGSize(width: 28, height: 14)
        )
        cabin.position = CGPoint(x: boat.midX - boat.width * 0.22, y: boat.maxY + 7)
        cabin.zPosition = 3.5
        root.addChild(cabin)
    }

    /// Procedural dressing for the stretch. Collision stays on the chunk; this is only the picture.
    @MainActor
    static func addArt(to root: SKNode, kind: CitySetPieceKind, city: GameCity, roof: CGRect, seed: UInt64) {
        let piece = artPiece(kind: kind, city: city)
        let image = CitySetPieceArt.image(city: city, piece: piece, seed: seed)
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        let size = CitySetPieceArt.canvas(for: piece)
        let sprite = SKSpriteNode(texture: texture, size: size)
        sprite.anchorPoint = CGPoint(x: 0, y: 1)
        sprite.position = CGPoint(x: roof.minX, y: roof.maxY)
        sprite.zPosition = 2
        sprite.name = "setPieceArt"
        root.addChild(sprite)
    }

    static func artPiece(kind: CitySetPieceKind, city: GameCity) -> CitySetPiece {
        switch kind {
        case .longDownhill, .shortSlope: return .downhill
        case .waterCrossing:
            switch city {
            case .barcelona: return .pontoon
            case .bangkok: return .canalBoat
            default: return .boat
            }
        case .longCorridor: return .corridor
        case .buildingInterior: return .interior
        case .shortRoofs: return .shortRoofs
        case .stairDescent: return .stairs
        case .wideRoofs: return city == .beijing ? .lowRoofs : .wideRoofs
        case .upperDeck:
            switch city {
            case .newYork: return .upperViaduct
            case .shanghai: return .twoLevel
            default: return .upperLevel
            }
        case .brokenBridge: return .brokenBridge
        case .billboardTop: return .billboard
        case .carRoofs: return .carRoofs
        case .collapseEscape: return .collapse
        }
    }

    /// A stopped car whose roof is the deck. Drawn below the deck line so the landing stays readable.
    @MainActor
    static func addCar(to root: SKNode, deck: CGRect, theme: ThemePalette) {
        let body = SKSpriteNode(
            color: UIColor(red: 0.30, green: 0.32, blue: 0.38, alpha: 1),
            size: CGSize(width: deck.width, height: deck.height)
        )
        body.position = CGPoint(x: deck.midX, y: deck.midY)
        body.zPosition = 4
        body.name = "setPieceCar"
        root.addChild(body)
        let cabin = SKSpriteNode(
            color: UIColor(red: 0.55, green: 0.70, blue: 0.78, alpha: 1),
            size: CGSize(width: deck.width * 0.45, height: 8)
        )
        cabin.position = CGPoint(x: deck.midX, y: deck.maxY - 6)
        cabin.zPosition = 4.1
        root.addChild(cabin)
        _ = theme
    }

    /// Broken lips on both sides of the wide gap.
    @MainActor
    static func addBrokenLip(to root: SKNode, x: CGFloat, roofY: CGFloat, facingRight: Bool, theme: ThemePalette) {
        for i in 0..<3 {
            let shard = SKSpriteNode(color: theme.buildingTint, size: CGSize(width: 8, height: CGFloat(6 + i * 4)))
            let dx = CGFloat(i) * 8 * (facingRight ? -1 : 1)
            shard.position = CGPoint(x: x + dx, y: roofY - shard.size.height / 2)
            shard.zPosition = 5
            shard.name = "setPieceBrokenLip"
            root.addChild(shard)
        }
    }

    @MainActor
    static func addCorridorBeamCue(to root: SKNode, beamX: CGFloat, roofY: CGFloat, theme: ThemePalette) {
        let cue = SKSpriteNode(color: theme.accent.withAlphaComponent(0.85), size: CGSize(width: 36, height: 4))
        cue.position = CGPoint(x: beamX - 70, y: roofY + 6)
        cue.zPosition = 6
        cue.name = "setPieceSlideCue"
        root.addChild(cue)
    }
}
