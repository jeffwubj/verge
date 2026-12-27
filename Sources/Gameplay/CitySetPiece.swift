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
    /// Entry roof -> Grand Downhill -> SwimWaterVolume -> Grand Uphill -> Exit roof.
    case grandDownhillToSwim
    /// Entry roof -> Grand Downhill -> valley/gap -> Grand Uphill -> Exit roof.
    case grandDownhillToUphill
    /// Entry roof -> Grand Downhill -> Grand Uphill -> Grand Downhill -> Exit roof.
    case rollerCoasterHills
    /// Alternating medium down/up clay-roof waves.
    case waveSlopes
    /// Approach -> Grand Uphill climb to a high skyline -> Exit roof.
    case grandUphillClimb
    /// NY flagship elevated 3-tier subway theatre.
    case nySubwayTheatre
    /// London arched underground Tube theatre.
    case londonTube
    /// Tokyo high-speed elevated commuter subway theatre.
    case tokyoExpressSubway
    /// Bangkok elevated BTS skytrain theatre.
    case bangkokBTSSubway
    /// Long tropical canal swim with fast current boost.
    case bangkokCanalSwim
    /// High twin infinity pools separated by a jump gap.
    case laInfinityPools

    /// The action the stretch is built around. Selection and tests read this, not the art.
    public var obviousAction: CitySetPieceAction {
        switch self {
        case .longDownhill, .shortSlope: return .jumpAtMarkedTakeoff
        case .waterCrossing: return .jumpOntoBoat
        case .longCorridor, .buildingInterior: return .slideUnderBeam
        case .shortRoofs, .stairDescent, .wideRoofs, .upperDeck, .brokenBridge,
             .billboardTop, .carRoofs, .collapseEscape,
             .grandDownhillToSwim, .grandDownhillToUphill, .rollerCoasterHills,
             .waveSlopes, .grandUphillClimb,
             .nySubwayTheatre, .londonTube, .tokyoExpressSubway, .bangkokBTSSubway,
             .bangkokCanalSwim, .laInfinityPools:
            return .jumpGaps
        }
    }

    /// True for the new continuous-terrain / swim / subway theatre set pieces.
    public var isTerrainTheatre: Bool {
        switch self {
        case .grandDownhillToSwim, .grandDownhillToUphill, .rollerCoasterHills,
             .waveSlopes, .grandUphillClimb,
             .nySubwayTheatre, .londonTube, .tokyoExpressSubway, .bangkokBTSSubway,
             .bangkokCanalSwim, .laInfinityPools:
            return true
        default:
            return false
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
        /// Continuous runnable slope surface (grand downhill, grand uphill, ramp).
        case slopeSurface
        /// Friendly translucent swimmable water volume.
        case swimWater
        /// 3-tier subway/rail theatre section.
        case subway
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
    /// Optional continuous slope geometry attached to `.slopeSurface` steps.
    var slope: SlopeSurface? = nil
    /// Optional swimmable water volume attached to `.swimWater` steps.
    var swimWater: SwimWaterVolume? = nil
    /// Optional subway theme for `.subway` steps.
    var subwayTheme: SubwayTheme? = nil
    /// Optional camera hint attached to terrain steps.
    var cameraHint: TerrainCameraHint? = nil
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
    /// First distance at which a classic rooftop set piece may start.
    static let earliestMeters = 700
    /// Subway theatres & grand slope rollercoasters unlock AFTER the boss (1600m), city character (1800m),
    /// and chasing boss (2100m) have all been introduced.
    static let subwayAndSlopeUnlockMeters = 2_200
    /// Swimmable water theatres unlock right after subway/slopes so players see both before the 3000m boss.
    static let swimUnlockMeters = 2_450
    /// Long-run variety: rare guest terrain wildcards & lap escalation kick in here.
    static let wildcardStartMeters = 3_400
    static let wildcardChance = 0.16
    static let escalationMeters = 3_600

    static func unlockMeters(for kind: CitySetPieceKind) -> Int {
        switch kind {
        case .grandDownhillToSwim, .bangkokCanalSwim, .laInfinityPools:
            return swimUnlockMeters
        case .nySubwayTheatre, .londonTube, .tokyoExpressSubway, .bangkokBTSSubway,
             .grandDownhillToUphill, .rollerCoasterHills, .waveSlopes, .grandUphillClimb:
            return subwayAndSlopeUnlockMeters
        default:
            return earliestMeters
        }
    }

    /// Escalation tier for repeated set pieces in deep runs (0 = first pass, 1 = 3400m+, 2 = 5400m+).
    static func intensityTier(forMeters meters: Int) -> Int {
        if meters >= 5_400 { return 2 }
        if meters >= wildcardStartMeters { return 1 }
        return 0
    }

    /// Rare cross-city surprise terrains past `wildcardStartMeters`, strictly respecting `allowsWater`.
    static func wildcardPool(for city: GameCity) -> [CitySetPieceKind] {
        var pool: [CitySetPieceKind] = [.rollerCoasterHills, .grandDownhillToUphill, .waveSlopes, .shortSlope]
        if allowsWater(city) {
            pool.append(contentsOf: [.grandDownhillToSwim, .waterCrossing])
        }
        let own = Set(catalog(for: city))
        let guests = pool.filter { !own.contains($0) }
        return guests.isEmpty ? pool : guests
    }

    /// Fisher-Yates shuffle bag ensuring every unlocked piece plays once per cycle and never ping-pongs.
    static func refillBag(
        eligible: [CitySetPieceKind],
        excludingRecent recent: [CitySetPieceKind],
        rng: inout SeededRNG
    ) -> [CitySetPieceKind] {
        var bag = eligible
        guard bag.count > 1 else { return bag }
        for i in stride(from: bag.count - 1, through: 1, by: -1) {
            let j = rng.int(in: 0...i)
            bag.swapAt(i, j)
        }
        // Prevent the first item of the new bag from repeating the previous item (or recent 2 if possible).
        if let last = recent.last, bag.first == last {
            if let swapIndex = bag.dropFirst().firstIndex(where: { !recent.suffix(2).contains($0) }) {
                bag.swapAt(0, swapIndex)
            } else {
                bag.swapAt(0, bag.count - 1)
            }
        }
        return bag
    }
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
        case .newYork: return [.nySubwayTheatre, .grandDownhillToSwim, .rollerCoasterHills, .wideRoofs]
        case .losAngeles: return [.laInfinityPools, .rollerCoasterHills, .carRoofs, .brokenBridge]
        case .sanFrancisco: return [.rollerCoasterHills, .longDownhill, .stairDescent, .brokenBridge]
        case .tokyo: return [.tokyoExpressSubway, .grandUphillClimb, .longCorridor, .shortRoofs]
        case .london: return [.londonTube, .grandDownhillToSwim, .collapseEscape, .longCorridor]
        case .barcelona: return [.waveSlopes, .grandDownhillToSwim, .waterCrossing, .stairDescent]
        case .beijing: return [.grandDownhillToUphill, .wideRoofs, .carRoofs, .longCorridor]
        case .shanghai: return [.grandDownhillToSwim, .waterCrossing, .longCorridor, .upperDeck]
        case .bangkok: return [.bangkokCanalSwim, .bangkokBTSSubway, .waterCrossing, .brokenBridge]
        }
    }

    static func allowsWater(_ city: GameCity) -> Bool {
        switch city {
        case .newYork, .london, .bangkok, .shanghai, .barcelona, .sanFrancisco, .losAngeles:
            return true
        case .tokyo, .beijing:
            return false
        }
    }

    /// Picks the next stretch. Before unlock, classic pieces introduce in order;
    /// afterwards a shuffle bag + 2-back history + rare wildcards keep long runs fresh without ping-ponging.
    static func choose(
        city: GameCity,
        meters: Int,
        introduced: [CitySetPieceKind],
        last: CitySetPieceKind?,
        rng: inout SeededRNG
    ) -> CitySetPieceKind? {
        var throwawayBag: [CitySetPieceKind] = []
        let recent = last.map { [$0] } ?? []
        return choose(city: city, meters: meters, introduced: introduced, recent: recent, bag: &throwawayBag, rng: &rng)
    }

    static func choose(
        city: GameCity,
        meters: Int,
        introduced: [CitySetPieceKind],
        recent: [CitySetPieceKind],
        bag: inout [CitySetPieceKind],
        rng: inout SeededRNG
    ) -> CitySetPieceKind? {
        let common = catalog(for: city)
        let eligible = common.filter { meters >= unlockMeters(for: $0) }
        guard !eligible.isEmpty else { return nil }
        // Prioritize newly unlocked, unintroduced terrain theatres right after their unlock meters
        // so players reliably experience subway & swim before the 3000m boss.
        if let unintroduced = eligible.first(where: { !introduced.contains($0) }) {
            return unintroduced
        }
        if meters < introductionEndMeters {
            return eligible[rng.int(in: 0...(eligible.count - 1))]
        }
        // Deep-run guest terrain surprise (respects allowsWater and avoids recent repeats).
        if meters >= wildcardStartMeters {
            let wildRoll = rng.cgFloat(in: 0...1)
            if wildRoll < CGFloat(wildcardChance) {
                let guests = wildcardPool(for: city).filter { !recent.suffix(2).contains($0) }
                if !guests.isEmpty {
                    return guests[rng.int(in: 0...(guests.count - 1))]
                }
            }
        } else {
            let roll = rng.cgFloat(in: 0...1)
            if city == .sanFrancisco, roll < CGFloat(sanFranciscoWaterChance) { return .waterCrossing }
            if city != .sanFrancisco, roll < CGFloat(shortSlopeChance) { return .shortSlope }
        }
        // Shuffle bag: play every unlocked piece in the city once before repeating.
        bag.removeAll { !eligible.contains($0) }
        if bag.isEmpty {
            bag = refillBag(eligible: eligible, excludingRecent: recent, rng: &rng)
        }
        if let idx = bag.firstIndex(where: { $0 != recent.last }) {
            return bag.remove(at: idx)
        }
        return bag.isEmpty ? eligible.first : bag.removeFirst()
    }

    static func roofsBetween(meters: Int) -> Int {
        if meters < introductionEndMeters { return ordinaryRoofsBetweenIntro }
        return meters >= closeSpacingMeters ? ordinaryRoofsBetweenLate : ordinaryRoofsBetween
    }

    /// Organic breathing cooldown between stretches in long runs so pacing alternates sprints & breathers.
    static func roofsBetween(meters: Int, rng: inout SeededRNG) -> Int {
        if meters < introductionEndMeters { return ordinaryRoofsBetweenIntro }
        if meters >= closeSpacingMeters { return rng.int(in: 5...9) }
        return rng.int(in: 6...10)
    }

    /// Sink band for one normal crossing. Early roofs stay shallow; later bands sit lower.
    static func collapseSinkRange(meters: Int) -> ClosedRange<CGFloat> {
        if meters < introductionEndMeters { return 6...11 }
        if meters < closeSpacingMeters { return 12...20 }
        return 20...32
    }

    /// One roof's sink, drawn inside the band for its distance. Same seed, same sink.
    static func collapseSink(meters: Int, rng: inout SeededRNG) -> CGFloat {
        let range = collapseSinkRange(meters: meters)
        return rng.cgFloat(in: range).rounded()
    }

    /// Seconds a contacted roof holds before it sinks. The pause also varies, but a later
    /// band never holds longer than the band before it.
    static func collapseHold(meters: Int, rng: inout SeededRNG) -> TimeInterval {
        if meters < introductionEndMeters { return rng.double(in: 0.14...0.20) }
        if meters < closeSpacingMeters { return rng.double(in: 0.08...0.12) }
        return rng.double(in: 0.03...0.06)
    }

    /// Boat deck bob. The first crossings stay still so the jump is the only read.
    /// The builder holds the deck still when Reduce Motion is on.
    static func boatBobAmplitude(meters: Int) -> CGFloat {
        if meters < introductionEndMeters { return 0 }
        if meters < closeSpacingMeters { return 3 }
        return 5.5
    }

    static func boatBobPeriod(meters: Int) -> CGFloat {
        meters < closeSpacingMeters ? 1.7 : 1.25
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
        case .grandDownhillToSwim: steps = grandDownhillToSwim(entrance: entrance, speed: vx, rng: &rng)
        case .grandDownhillToUphill: steps = grandDownhillToUphill(entrance: entrance, speed: vx, rng: &rng)
        case .rollerCoasterHills: steps = rollerCoasterHills(entrance: entrance, speed: vx, rng: &rng)
        case .waveSlopes: steps = waveSlopes(entrance: entrance, speed: vx, rng: &rng)
        case .grandUphillClimb: steps = grandUphillClimb(entrance: entrance, speed: vx, rng: &rng)
        case .nySubwayTheatre: steps = subwayTheatre(entrance: entrance, speed: vx, theme: .newYorkElevated, lengthRange: 2_200...2_680, finishUphill: false, rng: &rng)
        case .londonTube: steps = subwayTheatre(entrance: entrance, speed: vx, theme: .londonTube, lengthRange: 2_100...2_580, finishUphill: false, rng: &rng)
        case .tokyoExpressSubway: steps = subwayTheatre(entrance: entrance, speed: vx, theme: .tokyoExpress, lengthRange: 2_160...2_640, finishUphill: true, rng: &rng)
        case .bangkokBTSSubway: steps = subwayTheatre(entrance: entrance, speed: vx, theme: .bangkokBTS, lengthRange: 2_100...2_560, finishUphill: false, rng: &rng)
        case .bangkokCanalSwim: steps = bangkokCanalSwim(entrance: entrance, speed: vx, rng: &rng)
        case .laInfinityPools: steps = laInfinityPools(entrance: entrance, speed: vx, rng: &rng)
        }
        guard let steps, let last = steps.last else { return nil }
        let plan = CitySetPiecePlan(kind: kind, steps: steps, startX: entrance.maxX, endX: last.originX + last.width)
        // Short slope is the one deliberately brief stretch.
        let floor = kind == .shortSlope ? minLength * 0.5 : minLength * 0.72
        let cap: CGFloat = kind.isTerrainTheatre ? 4_600 : maxLength * 2.4
        // Held jumps need longer landings, so a stretch may run past the nominal 180 m.
        guard plan.endX - plan.startX >= floor, plan.endX - plan.startX <= cap else { return nil }
        if kind.isTerrainTheatre {
            guard steps.allSatisfy({ $0.topY >= -48 && $0.topY <= 268 }) else { return nil }
            guard let exit = steps.last, exit.topY >= 48 && exit.topY <= 220 else { return nil }
        } else {
            guard steps.allSatisfy({ $0.topY >= 38 && $0.topY <= 228 }) else { return nil }
        }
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
        // A bobbing deck can be at its lowest when the runner leaves, so the exit jump
        // is planned for that extra rise. A still deck keeps the ordinary one-tile climb.
        let bob = boatBobAmplitude(meters: max(0, Int((entrance.maxX / 10).rounded())))
        let exitRise = tile + bob
        let toExit = gap(speed: speed, rise: exitRise, rng: &rng)
        guard toBoat <= safeReach(speed: speed, rise: -tile) + 0.5,
              toExit <= safeReach(speed: speed, rise: exitRise) + 0.5 else { return nil }
        let approachOrigin = entrance.maxX + toApproach
        let boatOrigin = approachOrigin + approachWidth + toBoat
        let exitOrigin = boatOrigin + boatWidth + toExit
        // Surface sits just under the boat. The body runs down to the street so the
        // crossing reads as a canal between buildings, not a strip hanging in the air.
        let waterTop = boatTop - 12
        let waterBottom: CGFloat = -280
        let water = CGRect(x: approachOrigin + approachWidth, y: waterBottom,
                           width: exitOrigin - (approachOrigin + approachWidth),
                           height: waterTop - waterBottom)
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

    // MARK: - New Chained Terrain, Swim & Subway Theatre Templates

    private static func clampedRoofY(_ y: CGFloat) -> CGFloat {
        min(220, max(48, y))
    }

    private static func slopeStep(
        minX: CGFloat, maxX: CGFloat, startY: CGFloat, endY: CGFloat, profile: SlopeProfile
    ) -> CitySetPieceStep {
        let surface = SlopeSurface(minX: minX, maxX: maxX, startY: startY, endY: endY, profile: profile)
        let lo = min(startY, endY)
        let hi = max(startY, endY)
        let hint: TerrainCameraHint = endY < startY
            ? .downhill(minY: lo, maxY: hi)
            : .uphill(minY: lo, maxY: hi)
        var s = step(.slopeSurface, .roof, x: minX, top: max(startY, endY), width: maxX - minX)
        s.slope = surface
        s.cameraHint = hint
        return s
    }

    private static func swimStep(
        id: Int, minX: CGFloat, maxX: CGFloat, surfaceY: CGFloat, bedY: CGFloat,
        currentBoostX: CGFloat = 0, exitRampSpan: CGFloat = 72, exitTopY: CGFloat? = nil
    ) -> CitySetPieceStep {
        let vol = SwimWaterVolume(
            id: id,
            minX: minX,
            maxX: maxX,
            surfaceY: surfaceY,
            bedY: bedY,
            currentBoostX: currentBoostX,
            exitRampSpan: exitRampSpan,
            exitTopY: exitTopY ?? surfaceY
        )
        var s = step(.swimWater, .roof, x: minX, top: surfaceY, width: maxX - minX)
        s.swimWater = vol
        s.cameraHint = .swim(surfaceY: surfaceY, bedY: vol.bedY)
        return s
    }

    /// Entry -> Grand Downhill -> SwimWaterVolume -> Grand Uphill -> Exit.
    private static func grandDownhillToSwim(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let entryTop = clampedRoofY(max(132, entrance.maxY))
        let drop = floor(rng.cgFloat(in: 120...165))
        let valleyY = max(-36, entryTop - drop)
        // Longer downhill lead-in and significantly longer swim stretch so the water feels rich and unhurried.
        let downW = floor(rng.cgFloat(in: 800...960))
        let swimW = floor(rng.cgFloat(in: 960...1_240))
        let climb = floor(rng.cgFloat(in: 110...150))
        let exitTop = clampedRoofY(valleyY + climb)
        let upW = floor(rng.cgFloat(in: 460...560))
        let exitW = floor(rng.cgFloat(in: 240...300))

        let entryGap = max(40, min(80, floor(safeReach(speed: speed, rise: entryTop - entrance.maxY) * 0.42)))
        let x0 = entrance.maxX + entryGap
        // Recessed basin invariant: BOTH entry bank and exit bank sit 10pt ABOVE the water surface
        // so water is visibly contained below the bank rim (never floating higher than dry land!).
        let surfaceY = valleyY
        let bankRimY = surfaceY + 10
        let down = slopeStep(minX: x0, maxX: x0 + downW, startY: entryTop, endY: bankRimY,
                             profile: .grandDownhill(kickerAngleRadians: 0))
        let swimX = down.originX + down.width
        let swim = swimStep(id: Int(swimX.rounded()), minX: swimX, maxX: swimX + swimW,
                            surfaceY: surfaceY, bedY: surfaceY - 64, currentBoostX: 34,
                            exitRampSpan: 88, exitTopY: bankRimY)
        let upX = swim.originX + swim.width
        let up = slopeStep(minX: upX, maxX: upX + upW, startY: bankRimY, endY: exitTop, profile: .grandUphill)
        let exitX = up.originX + up.width
        return [down, swim, up, step(.exit, x: exitX, top: exitTop, width: exitW)]
    }

    /// Entry -> Grand Downhill -> short flat valley -> Grand Uphill -> Exit.
    private static func grandDownhillToUphill(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let entryTop = clampedRoofY(max(132, entrance.maxY))
        let drop = floor(rng.cgFloat(in: 120...160))
        let valleyY = max(-36, entryTop - drop)
        let downW = floor(rng.cgFloat(in: 560...720))
        let valleyW = floor(rng.cgFloat(in: 220...300))
        let climb = floor(rng.cgFloat(in: 110...150))
        let exitTop = clampedRoofY(valleyY + climb)
        let upW = floor(rng.cgFloat(in: 440...580))
        let exitW = floor(rng.cgFloat(in: 240...300))

        let x0 = entrance.maxX + 64
        let down = slopeStep(minX: x0, maxX: x0 + downW, startY: entryTop, endY: valleyY,
                             profile: .grandDownhill(kickerAngleRadians: 0.20))
        let vX = down.originX + down.width
        let valley = step(.landing, x: vX, top: valleyY, width: valleyW)
        let upX = valley.originX + valley.width
        let up = slopeStep(minX: upX, maxX: upX + upW, startY: valleyY, endY: exitTop, profile: .grandUphill)
        let exitX = up.originX + up.width
        return [down, valley, up, step(.exit, x: exitX, top: exitTop, width: exitW)]
    }

    /// Entry -> Grand Downhill -> Grand Uphill -> Grand Downhill -> Exit.
    private static func rollerCoasterHills(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let startY = clampedRoofY(max(140, entrance.maxY))
        let drop1 = floor(rng.cgFloat(in: 130...175))
        let trough1 = max(-40, startY - drop1)
        let climb = floor(rng.cgFloat(in: 120...165))
        let crest = min(244, trough1 + climb)
        let drop2 = floor(rng.cgFloat(in: 90...130))
        let exitTop = clampedRoofY(crest - drop2)

        let w1 = floor(rng.cgFloat(in: 540...660))
        let w2 = floor(rng.cgFloat(in: 440...540))
        let w3 = floor(rng.cgFloat(in: 460...560))
        let exitW = floor(rng.cgFloat(in: 240...300))

        let x0 = entrance.maxX + 64
        let s1 = slopeStep(minX: x0, maxX: x0 + w1, startY: startY, endY: trough1,
                           profile: .grandDownhill(kickerAngleRadians: 0.22))
        let s2 = slopeStep(minX: s1.originX + s1.width, maxX: s1.originX + s1.width + w2,
                           startY: trough1, endY: crest, profile: .grandUphill)
        let s3 = slopeStep(minX: s2.originX + s2.width, maxX: s2.originX + s2.width + w3,
                           startY: crest, endY: exitTop, profile: .grandDownhill(kickerAngleRadians: 0.16))
        let exitX = s3.originX + s3.width
        return [s1, s2, s3, step(.exit, x: exitX, top: exitTop, width: exitW)]
    }

    /// Alternating medium down/up slopes (Barcelona clay roof waves).
    private static func waveSlopes(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let baseY = clampedRoofY(max(116, entrance.maxY))
        let amp = floor(rng.cgFloat(in: 56...76))
        let segW = floor(rng.cgFloat(in: 280...340))
        var steps: [CitySetPieceStep] = []
        var cursor = entrance.maxX + 64
        var y = baseY
        for i in 0..<4 {
            let nextY = (i % 2 == 0) ? max(24, baseY - amp) : min(220, baseY)
            let s = slopeStep(minX: cursor, maxX: cursor + segW, startY: y, endY: nextY, profile: .ramp)
            steps.append(s)
            cursor += segW
            y = nextY
        }
        let exitW = floor(rng.cgFloat(in: 240...300))
        steps.append(step(.exit, x: cursor, top: clampedRoofY(y), width: exitW))
        return steps
    }

    /// Approach -> Grand Uphill climb to a high skyline -> Exit.
    private static func grandUphillClimb(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let approachTop = clampedRoofY(min(entrance.maxY, 96))
        let climb = floor(rng.cgFloat(in: 120...160))
        let exitTop = clampedRoofY(approachTop + climb)
        let approachW = floor(rng.cgFloat(in: 200...260))
        let upW = floor(rng.cgFloat(in: 460...640))
        let exitW = floor(rng.cgFloat(in: 240...300))

        let x0 = entrance.maxX + 64
        let approach = step(.landing, x: x0, top: approachTop, width: approachW)
        let upX = approach.originX + approach.width
        let up = slopeStep(minX: upX, maxX: upX + upW, startY: approachTop, endY: exitTop, profile: .grandUphill)
        let exitX = up.originX + up.width
        return [approach, up, step(.exit, x: exitX, top: exitTop, width: exitW)]
    }

    /// Entry -> ramp down -> 3-tier SubwaySection -> ramp/uphill back up -> Exit.
    private static func subwayTheatre(
        entrance: CGRect,
        speed: CGFloat,
        theme: SubwayTheme,
        lengthRange: ClosedRange<CGFloat>,
        finishUphill: Bool,
        rng: inout SeededRNG
    ) -> [CitySetPieceStep]? {
        let entryTop = clampedRoofY(entrance.maxY)
        let baseY: CGFloat = max(12, entryTop - 56)
        let subwayW = floor(rng.cgFloat(in: lengthRange))
        let exitTop = clampedRoofY(finishUphill ? max(164, entryTop) : entryTop)
        let exitW = floor(rng.cgFloat(in: 280...340))

        var steps: [CitySetPieceStep] = []
        // Connect seamlessly right from the city rooftop edge so there is no awkward floating gap before the station ramp.
        var cursor = entrance.maxX

        if theme != .bangkokBTS {
            let entryRampW: CGFloat = 240
            steps.append(slopeStep(minX: cursor, maxX: cursor + entryRampW, startY: entryTop, endY: baseY, profile: .ramp))
            cursor += entryRampW
        }

        var sub = step(.subway, .roof, x: cursor, top: baseY, width: subwayW)
        sub.subwayTheme = theme
        sub.cameraHint = .subway(baseY: baseY)
        steps.append(sub)
        cursor += subwayW

        if finishUphill {
            let upW = floor(rng.cgFloat(in: 360...440))
            steps.append(slopeStep(minX: cursor, maxX: cursor + upW, startY: baseY, endY: exitTop, profile: .grandUphill))
            cursor += upW
        } else if theme != .bangkokBTS {
            let exitRampW: CGFloat = 240
            steps.append(slopeStep(minX: cursor, maxX: cursor + exitRampW, startY: baseY, endY: exitTop, profile: .ramp))
            cursor += exitRampW
        }

        steps.append(step(.exit, x: cursor, top: exitTop, width: exitW))
        return steps
    }

    /// Entry -> Slope Down -> long tropical SwimWaterVolume with current boost -> Exit.
    private static func bangkokCanalSwim(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let entryTop = clampedRoofY(max(120, entrance.maxY))
        let drop = floor(rng.cgFloat(in: 64...96))
        let waterY = max(24, entryTop - drop)
        let bankRimY = waterY + 10
        let downW = floor(rng.cgFloat(in: 320...400))
        let swimW = floor(rng.cgFloat(in: 1_080...1_400))
        let exitTop = clampedRoofY(bankRimY)
        let exitW = floor(rng.cgFloat(in: 240...300))

        let x0 = entrance.maxX + 64
        let down = slopeStep(minX: x0, maxX: x0 + downW, startY: entryTop, endY: bankRimY, profile: .ramp)
        let swimX = down.originX + down.width
        let swim = swimStep(id: Int(swimX.rounded()), minX: swimX, maxX: swimX + swimW,
                            surfaceY: waterY, bedY: waterY - 62, currentBoostX: 48,
                            exitRampSpan: 92, exitTopY: exitTop)
        let exitX = swim.originX + swim.width
        return [down, swim, step(.exit, x: exitX, top: exitTop, width: exitW)]
    }

    /// Entry -> high SwimWaterVolume pool A -> jump gap -> SwimWaterVolume pool B -> Exit.
    private static func laInfinityPools(entrance: CGRect, speed: CGFloat, rng: inout SeededRNG) -> [CitySetPieceStep]? {
        let poolY = floor(rng.cgFloat(in: 120...165))
        let rimY = poolY + 10
        let poolAW = floor(rng.cgFloat(in: 560...720))
        let poolBW = floor(rng.cgFloat(in: 560...720))
        let midGap = max(64, floor(safeReach(speed: speed, rise: 0) * 0.5))
        let exitW = floor(rng.cgFloat(in: 240...300))

        let x0 = entrance.maxX + 64
        let poolA = swimStep(id: Int(x0.rounded()), minX: x0, maxX: x0 + poolAW,
                             surfaceY: poolY, bedY: poolY - 52, currentBoostX: 16,
                             exitRampSpan: 72, exitTopY: rimY)
        let bX = poolA.originX + poolA.width + midGap
        let poolB = swimStep(id: Int(bX.rounded()), minX: bX, maxX: bX + poolBW,
                             surfaceY: poolY, bedY: poolY - 52, currentBoostX: 16,
                             exitRampSpan: 72, exitTopY: rimY)
        let exitX = poolB.originX + poolB.width
        return [poolA, poolB, step(.exit, x: exitX, top: clampedRoofY(rimY), width: exitW)]
    }
}

/// Original pixel dressing for the set pieces. No bundled images.
enum CitySetPieceVisuals {
    /// The downhill lip is the only place a jump is legal, so it stays identifiable, but as roof
    /// art rather than a painted cue: the coping along the marked stretch is a course of worn,
    /// lighter stone with a chipped corner block, the way a real parapet weathers at its end.
    @MainActor
    static func addDownhillMarks(to root: SKNode, roof: CGRect, theme: ThemePalette) {
        let width = CitySetPiecePlanner.markedTakeoffWidth
        let image = SetPieceRaster.downhillLip(width: Int(width), theme: theme)
        let lip = sprite(image, size: CGSize(width: width, height: CGFloat(image.cgImage?.height ?? 12)))
        lip.anchorPoint = CGPoint(x: 1, y: 1)
        // Two points of the coping rise above the roof line so the end block reads in silhouette.
        lip.position = CGPoint(x: roof.maxX, y: roof.maxY + 2)
        lip.zPosition = 5.5
        lip.name = "setPieceTakeoff"
        root.addChild(lip)
    }

    /// Fail water under the crossing. The picture fills exactly the collision rect: the surface
    /// row is `water.maxY`, and nothing is drawn above it, so the water never reads as a landing.
    /// The surface itself is animated by two offset ripple strips scrolling in opposite directions.
    @MainActor
    static func addWater(
        to root: SKNode,
        water: CGRect,
        boat: CGRect?,
        city: GameCity,
        theme: ThemePalette
    ) {
        let palette = WaterPalette(city: city)
        let w = Int(ceil(water.width)), h = Int(ceil(water.height))
        let body = sprite(SetPieceRaster.water(width: w, height: h, palette: palette), size: water.size)
        body.position = CGPoint(x: water.midX, y: water.midY)
        body.zPosition = 3
        body.name = "setPieceWater"
        root.addChild(body)

        // Two ripple layers drift across the surface; the lower one runs against the current.
        for (i, speed) in [CGFloat(14), CGFloat(-9)].enumerated() {
            let strip = SetPieceRaster.ripples(width: w, palette: palette, phase: i)
            let period = CGFloat(SetPieceRaster.ripplePeriod)
            let holder = SKNode()
            holder.zPosition = 3.1 + CGFloat(i) * 0.05
            root.addChild(holder)
            var x = water.minX - period
            while x < water.maxX + period {
                let tile = sprite(strip, size: CGSize(width: period, height: 6))
                tile.position = CGPoint(x: x + period / 2, y: water.maxY - 3 - CGFloat(i) * 5)
                holder.addChild(tile)
                x += period
            }
            let travel = period * (speed > 0 ? 1 : -1)
            let drift = SKAction.sequence([
                SKAction.moveBy(x: travel, y: 0, duration: TimeInterval(period / abs(speed))),
                SKAction.moveBy(x: -travel, y: 0, duration: 0)
            ])
            if !MotionEffectsPolicy.prefersReducedMotion { holder.run(SKAction.repeatForever(drift)) }
        }
        // The quay walls on both sides: water meets stone with a wet, dark line.
        for x in [water.minX, water.maxX - 3] {
            let wall = SKSpriteNode(color: palette.wetStone, size: CGSize(width: 3, height: water.height))
            wall.position = CGPoint(x: x + 1.5, y: water.midY)
            wall.zPosition = 3.3
            root.addChild(wall)
        }
        _ = theme

        guard let boat else { return }
        // The hull is drawn below the deck line: the deck surface stays exactly on `boat.maxY`.
        // It hangs into the water so the boat reads as floating, with a reflection under it.
        let hullHeight: CGFloat = 30
        let hullImage = SetPieceRaster.boat(width: Int(boat.width), height: Int(hullHeight), city: city)
        let hull = sprite(hullImage, size: CGSize(width: boat.width, height: hullHeight))
        hull.anchorPoint = CGPoint(x: 0.5, y: 1)
        hull.position = CGPoint(x: boat.midX, y: boat.maxY)
        hull.zPosition = 4
        hull.name = "setPieceBoat"
        root.addChild(hull)
        let reflection = sprite(hullImage, size: CGSize(width: boat.width, height: hullHeight * 0.5))
        reflection.anchorPoint = CGPoint(x: 0.5, y: 1)
        reflection.position = CGPoint(x: boat.midX + 2, y: boat.maxY - hullHeight)
        reflection.yScale = -0.5
        reflection.alpha = 0.28
        reflection.zPosition = 3.4
        reflection.name = "setPieceBoatReflection"
        root.addChild(reflection)
        if !MotionEffectsPolicy.prefersReducedMotion {
            let bob = SKAction.repeatForever(SKAction.sequence([
                SKAction.moveBy(x: 0, y: 1, duration: 0.9),
                SKAction.moveBy(x: 0, y: -1, duration: 0.9)
            ]))
            reflection.run(bob)
        }
        // A mooring line from the bow to the exit quay, sagging, drawn behind the hull.
        let rope = CGMutablePath()
        rope.move(to: CGPoint(x: boat.maxX - 6, y: boat.maxY - 6))
        rope.addQuadCurve(to: CGPoint(x: water.maxX, y: boat.maxY - 2),
                          control: CGPoint(x: (boat.maxX + water.maxX) / 2, y: boat.maxY - 14))
        let line = SKShapeNode(path: rope)
        line.strokeColor = UIColor(red: 0.78, green: 0.70, blue: 0.52, alpha: 0.9)
        line.lineWidth = 1
        line.zPosition = 3.6
        root.addChild(line)
    }

    /// Procedural dressing for the stretch. Collision stays on the chunk; this is only the picture.
    ///
    /// Water crossings draw their own hull, water and quays (`addWater`), and car decks draw a
    /// full car (`addCar`), so those two kinds carry no extra backdrop. Every other piece hangs
    /// its pixel art under the roof line and repeats it across the whole roof width, so a long
    /// roof never ends in a bare stretch after a 160 pt stamp.
    @MainActor
    static func addArt(to root: SKNode, kind: CitySetPieceKind, city: GameCity, roof: CGRect, seed: UInt64) {
        guard kind != .waterCrossing, kind != .carRoofs, !kind.isTerrainTheatre else { return }
        let piece = artPiece(kind: kind, city: city)
        let image = CitySetPieceArt.image(city: city, piece: piece, seed: seed)
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        let size = CitySetPieceArt.canvas(for: piece)
        let holder = SKNode()
        holder.name = "setPieceArt"
        holder.zPosition = 2
        root.addChild(holder)
        var x = roof.minX
        while x < roof.maxX - 0.5 {
            let w = min(size.width, roof.maxX - x)
            let sprite: SKSpriteNode
            if w < size.width - 0.5 {
                // Crop the last repeat instead of squashing it.
                let crop = SKTexture(rect: CGRect(x: 0, y: 0, width: w / size.width, height: 1), in: texture)
                crop.filteringMode = .nearest
                sprite = SKSpriteNode(texture: crop, size: CGSize(width: w, height: size.height))
            } else {
                sprite = SKSpriteNode(texture: texture, size: size)
            }
            sprite.anchorPoint = CGPoint(x: 0, y: 1)
            sprite.position = CGPoint(x: x, y: roof.maxY)
            holder.addChild(sprite)
            x += size.width
        }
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
        case .grandDownhillToSwim, .grandDownhillToUphill, .rollerCoasterHills,
             .waveSlopes, .grandUphillClimb:
            return .downhill
        case .nySubwayTheatre, .londonTube, .tokyoExpressSubway, .bangkokBTSSubway:
            return .corridor
        case .bangkokCanalSwim, .laInfinityPools:
            return .boat
        }
    }

    /// A stopped car whose roof is the deck. The car roof sits exactly on the deck line so the
    /// landing stays readable; the cabin glass, sills and wheels hang below it in side view.
    /// A miss drops to the street, so the road is drawn under the wheels.
    @MainActor
    static func addCar(to root: SKNode, deck: CGRect, theme: ThemePalette) {
        let height: CGFloat = 44
        let image = SetPieceRaster.car(width: Int(deck.width), height: Int(height), paint: carPaint(deck: deck), theme: theme)
        let car = sprite(image, size: CGSize(width: deck.width, height: height))
        car.anchorPoint = CGPoint(x: 0.5, y: 1)
        car.position = CGPoint(x: deck.midX, y: deck.maxY)
        car.zPosition = 4
        car.name = "setPieceCar"
        root.addChild(car)
        // Road under the jam: asphalt with a kerb line, running past the car on both sides.
        let roadTop = deck.maxY - height + 6
        let road = SKSpriteNode(color: UIColor(white: 0.16, alpha: 1), size: CGSize(width: deck.width + 48, height: 40))
        road.position = CGPoint(x: deck.midX, y: roadTop - 20)
        road.zPosition = 3.2
        root.addChild(road)
        let kerb = SKSpriteNode(color: UIColor(white: 0.42, alpha: 1), size: CGSize(width: deck.width + 48, height: 2))
        kerb.position = CGPoint(x: deck.midX, y: roadTop - 1)
        kerb.zPosition = 3.3
        root.addChild(kerb)
    }

    /// Deterministic paint choice from the deck position, so a jam shows mixed traffic.
    private static func carPaint(deck: CGRect) -> UIColor {
        let paints: [UIColor] = [
            UIColor(red: 0.62, green: 0.16, blue: 0.14, alpha: 1),
            UIColor(red: 0.20, green: 0.30, blue: 0.48, alpha: 1),
            UIColor(red: 0.82, green: 0.80, blue: 0.74, alpha: 1),
            UIColor(red: 0.22, green: 0.24, blue: 0.26, alpha: 1),
            UIColor(red: 0.84, green: 0.64, blue: 0.18, alpha: 1),
        ]
        return paints[Int(abs(deck.minX).rounded()) / 7 % paints.count]
    }

    /// Broken lips on both sides of the wide gap: the deck slab ends in a jagged fracture with
    /// exposed aggregate, bent rebar poking out, and a chunk missing from the parapet.
    @MainActor
    static func addBrokenLip(to root: SKNode, x: CGFloat, roofY: CGFloat, facingRight: Bool, theme: ThemePalette) {
        let width = 28, height = 40
        let image = SetPieceRaster.brokenLip(width: width, height: height, facingRight: facingRight, theme: theme)
        let lip = sprite(image, size: CGSize(width: CGFloat(width), height: CGFloat(height)))
        lip.anchorPoint = CGPoint(x: facingRight ? 1 : 0, y: 1)
        lip.position = CGPoint(x: x, y: roofY)
        lip.zPosition = 5
        lip.name = "setPieceBrokenLip"
        root.addChild(lip)
    }

    /// The corridor beam is the hazard itself and already carries the same lit housing as every
    /// other overhead beam. Instead of a floating bar, the hall floor under the approach gets a
    /// worn painted band and the ceiling a cable tray, so the warning belongs to the room.
    @MainActor
    static func addCorridorBeamCue(to root: SKNode, beamX: CGFloat, roofY: CGFloat, theme: ThemePalette) {
        let band = SKSpriteNode(color: theme.accent.withAlphaComponent(0.32), size: CGSize(width: 44, height: 2))
        band.position = CGPoint(x: beamX - 70, y: roofY + 1)
        band.zPosition = 2.5
        band.name = "setPieceSlideCue"
        root.addChild(band)
        for i in 0..<3 {
            let tick = SKSpriteNode(color: theme.accent.withAlphaComponent(0.22), size: CGSize(width: 6, height: 2))
            tick.position = CGPoint(x: beamX - 96 + CGFloat(i) * 9, y: roofY + 1)
            tick.zPosition = 2.5
            root.addChild(tick)
        }
    }

    @MainActor
    private static func sprite(_ image: UIImage, size: CGSize) -> SKSpriteNode {
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return SKSpriteNode(texture: texture, size: size)
    }
}

/// City colours for the fail water. Dark and cold: nothing here says "safe to enter".
struct WaterPalette {
    let surface: UIColor
    let shallow: UIColor
    let mid: UIColor
    let deep: UIColor
    let glint: UIColor
    let wetStone: UIColor

    init(city: GameCity) {
        switch city {
        case .barcelona:
            // Harbour: slate blue with a cold green cast.
            surface = UIColor(red: 0.36, green: 0.58, blue: 0.66, alpha: 1)
            shallow = UIColor(red: 0.10, green: 0.34, blue: 0.46, alpha: 1)
            mid = UIColor(red: 0.06, green: 0.24, blue: 0.36, alpha: 1)
            deep = UIColor(red: 0.03, green: 0.14, blue: 0.24, alpha: 1)
            glint = UIColor(red: 0.70, green: 0.86, blue: 0.90, alpha: 1)
        case .bangkok:
            // Canal: murky green-brown.
            surface = UIColor(red: 0.40, green: 0.52, blue: 0.40, alpha: 1)
            shallow = UIColor(red: 0.16, green: 0.30, blue: 0.24, alpha: 1)
            mid = UIColor(red: 0.10, green: 0.22, blue: 0.18, alpha: 1)
            deep = UIColor(red: 0.06, green: 0.13, blue: 0.11, alpha: 1)
            glint = UIColor(red: 0.72, green: 0.78, blue: 0.62, alpha: 1)
        default:
            // River: dark brown-grey.
            surface = UIColor(red: 0.40, green: 0.50, blue: 0.56, alpha: 1)
            shallow = UIColor(red: 0.12, green: 0.28, blue: 0.38, alpha: 1)
            mid = UIColor(red: 0.08, green: 0.20, blue: 0.30, alpha: 1)
            deep = UIColor(red: 0.04, green: 0.11, blue: 0.18, alpha: 1)
            glint = UIColor(red: 0.74, green: 0.84, blue: 0.88, alpha: 1)
        }
        wetStone = UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1)
    }
}

/// Small pixel rasters for the set-piece dressing, drawn at 1 pt per pixel with nearest filtering.
/// Kept apart from `CitySetPieceArt` because these are sized to the live collision rects.
enum SetPieceRaster {
    static let ripplePeriod = 32

    private static func rgba(_ color: UIColor) -> RGBA {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBA.rgb(Int(r * 255), Int(g * 255), Int(b * 255), Int(a * 255))
    }

    private static func render(_ w: Int, _ h: Int, _ draw: (PixelCanvas) -> Void) -> UIImage {
        let canvas = PixelCanvas(width: max(1, w), height: max(1, h))
        draw(canvas)
        return canvas.image() ?? UIImage()
    }

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: 1)
    }

    /// Layered water: bright surface line, then bands that darken with depth, broken wave dashes
    /// that thin out toward the bottom, and sparse dither so the body never reads as a flat fill.
    static func water(width: Int, height: Int, palette p: WaterPalette) -> UIImage {
        render(width, height) { c in
            var rng = CityArtRNG(seed: UInt64(width &* 31 &+ height))
            for y in 0..<c.height {
                let t = CGFloat(y) / CGFloat(max(1, c.height - 1))
                let color: UIColor
                if y == 0 { color = p.surface }
                else if t < 0.22 { color = mix(p.shallow, p.mid, t / 0.22) }
                else if t < 0.6 { color = mix(p.mid, p.deep, (t - 0.22) / 0.38) }
                else { color = p.deep }
                c.hLine(0, y, c.width, rgba(color))
            }
            // Wave dashes: short, offset per row, denser near the surface.
            var y = 3
            var row = 0
            while y < c.height - 1 {
                let density = max(1, 3 + row * 2)
                var x = rng.int(0..<6)
                while x < c.width {
                    let len = 3 + rng.int(0..<5)
                    let tint = row < 2 ? p.glint.withAlphaComponent(0.55) : p.surface.withAlphaComponent(0.35)
                    c.hLine(x, y, len, rgba(tint))
                    if row < 3 { c.set(x + len, y, rgba(p.glint.withAlphaComponent(0.3))) }
                    x += len + density + rng.int(0..<4)
                }
                y += 3 + row / 2
                row += 1
            }
            // Dither in the deep band.
            for yy in stride(from: c.height / 2, to: c.height, by: 2) {
                for xx in stride(from: (yy / 2) % 2, to: c.width, by: 4) where rng.chance(0.35) {
                    c.set(xx, yy, rgba(p.mid.withAlphaComponent(0.5)))
                }
            }
        }
    }

    /// One period of surface ripples, transparent between the crests, for the scrolling layers.
    static func ripples(width: Int, palette p: WaterPalette, phase: Int) -> UIImage {
        render(ripplePeriod, 6) { c in
            let shift = phase * 7
            let crest = rgba(p.glint.withAlphaComponent(phase == 0 ? 0.85 : 0.5))
            let tail = rgba(p.surface.withAlphaComponent(0.6))
            for (start, len) in [(2, 9), (17, 6)] {
                let x = (start + shift) % ripplePeriod
                for i in 0..<len {
                    let px = (x + i) % ripplePeriod
                    c.set(px, 1 + (i > len / 2 ? 1 : 0), crest)
                    c.set(px, 3 + (i > len / 2 ? 1 : 0), tail)
                }
            }
        }
    }

    /// Side view of the crossing boat for `city`. Row 0 is the deck the runner lands on.
    static func boat(width: Int, height: Int, city: GameCity) -> UIImage {
        let p = CityArtPalette.palette(for: city)
        return render(width, height) { c in
            let w = c.width, h = c.height
            let ink = p.ink
            switch city {
            case .barcelona:
                // Harbour pontoon: plank deck, worn fender, black floats just under the waterline.
                let plank = RGBA.hex(0xB08A52), plankDark = RGBA.hex(0x8A6A3E), plankLit = RGBA.hex(0xD2AC70)
                c.fillRect(0, 0, w, 5, plank)
                c.hLine(0, 0, w, plankLit)
                for x in stride(from: 0, to: w, by: 8) { c.vLine(x, 1, 4, plankDark) }
                c.fillRect(0, 5, w, 3, RGBA.hex(0x3A3A40))
                c.hLine(0, 5, w, RGBA.hex(0x5A5A62))
                for x in stride(from: 6, to: w - 12, by: 26) {
                    c.fillRect(x, 8, 16, 5, RGBA.hex(0x1C1C22))
                    c.hLine(x + 1, 8, 14, RGBA.hex(0x3C3C46))
                }
                // Mooring posts at both ends, kept on the deck so the landing line stays flat.
                c.fillRect(2, 0, 3, 5, RGBA.hex(0x4A3A2A))
                c.fillRect(w - 5, 0, 3, 5, RGBA.hex(0x4A3A2A))
                c.hLine(0, h - 1, w, ink)
            case .bangkok:
                // Canal longtail: narrow hull with a raised prow and stern, gold waterline stripe,
                // and a striped canopy folded flat along the stern half of the deck.
                let hull = RGBA.hex(0x8A4E26), hullDark = RGBA.hex(0x5E3418), hullLit = RGBA.hex(0xB8723C)
                c.fillRect(6, 0, w - 12, 5, hull)
                c.hLine(6, 0, w - 12, hullLit)
                for x in stride(from: 6, to: w - 6, by: 9) { c.vLine(x, 1, 4, hullDark) }
                c.fillRect(6, 5, w - 12, 9, hullDark)
                c.hLine(6, 5, w - 12, hull)
                c.hLine(6, 12, w - 12, RGBA.hex(0xE0B040))
                // Raised ends curling up past the deck line.
                for i in 0..<6 {
                    c.vLine(5 - i, 0, 7 + i / 2, hull)
                    c.vLine(w - 6 + i, 0, 7 + i / 2, hull)
                    c.set(5 - i, 0, hullLit)
                    c.set(w - 6 + i, 0, hullLit)
                }
                c.fillRect(0, 0, 2, 3, RGBA.hex(0xE0517A))
                c.fillRect(w - 2, 0, 2, 3, RGBA.hex(0xE0517A))
                // Folded canopy lying on the deck, striped, with its frame poles.
                let cx = w / 2 - 22
                for x in stride(from: cx, to: min(w - 14, cx + 44), by: 6) {
                    c.fillRect(x, 1, 3, 3, ((x - cx) / 6) % 2 == 0 ? RGBA.hex(0xE0517A) : RGBA.hex(0xF8D67B))
                }
                c.vLine(cx - 1, 0, 5, RGBA.hex(0xD8C8A0))
                c.vLine(min(w - 14, cx + 44), 0, 5, RGBA.hex(0xD8C8A0))
                c.outlineHull(ink: ink)
            default:
                // River ferry: white hull with a green sheer stripe, dark boot topping, portholes,
                // rubber fenders, and a low wheelhouse amidships under the deck line.
                let hull = RGBA.hex(0xE4E8EA), hullShade = RGBA.hex(0xB8C2C8), stripe = RGBA.hex(0x2E8C62)
                c.fillRect(0, 0, w, 4, RGBA.hex(0xC8B48A))
                c.hLine(0, 0, w, RGBA.hex(0xE6D6AE))
                for x in stride(from: 0, to: w, by: 10) { c.vLine(x, 1, 3, RGBA.hex(0xA89068)) }
                c.fillRect(0, 4, w, 12, hull)
                c.hLine(0, 4, w, stripe)
                c.hLine(0, 5, w, stripe)
                for x in stride(from: 12, to: w - 12, by: 22) {
                    c.fillCircle(x, 10, 2, RGBA.hex(0x1D3348))
                    c.set(x - 1, 9, RGBA.hex(0x9CC8E0))
                }
                c.fillRect(0, 16, w, 4, RGBA.hex(0x2A2E34))
                c.hLine(0, 16, w, hullShade)
                for x in stride(from: 18, to: w - 10, by: 40) {
                    c.fillRect(x, 6, 4, 8, RGBA.hex(0x20242A))
                }
                // Bow taper at the right end.
                for i in 0..<6 {
                    c.vLine(w - 1 - i, 4 + i, 16 - i, hullShade)
                }
                c.outlineHull(ink: ink)
            }
            // Water lick along the bottom of the hull.
            c.hLine(0, h - 1, w, RGBA.rgb(200, 220, 230, 120))
        }
    }

    /// Side view of a stopped car. Row 0 is the roof the runner lands on.
    static func car(width: Int, height: Int, paint: UIColor, theme: ThemePalette) -> UIImage {
        render(width, height) { c in
            let w = c.width, h = c.height
            let body = rgba(paint)
            let lit = rgba(mix(paint, .white, 0.35))
            let shade = rgba(mix(paint, .black, 0.35))
            let dark = rgba(mix(paint, .black, 0.6))
            let ink = RGBA.hex(0x0E0E12)
            let glass = RGBA.hex(0x6E8EA6), glassLit = RGBA.hex(0xB4D2E4)
            // Roof panel with a lit crown and a drip rail.
            c.fillRect(0, 0, w, 5, body)
            c.hLine(0, 0, w, lit)
            c.hLine(0, 4, w, shade)
            // Cabin glass band with pillars.
            c.fillRect(0, 5, w, 11, glass)
            c.hLine(0, 5, w, glassLit)
            for x in stride(from: 0, to: w, by: max(18, w / 5)) { c.fillRect(x, 5, 3, 11, body) }
            c.fillRect(w / 2 - 1, 5, 3, 11, shade)
            // Belt line, doors with handles and a shut line, sill.
            c.fillRect(0, 16, w, 14, body)
            c.hLine(0, 16, w, lit)
            c.vLine(w / 2, 17, 12, shade)
            c.fillRect(w / 2 - 8, 19, 4, 1, dark)
            c.fillRect(w / 2 + 5, 19, 4, 1, dark)
            c.fillRect(0, 30, w, 4, shade)
            // Wheel arches and wheels sitting on the road.
            for cx in [16, w - 17] {
                c.fillCircle(cx, h - 8, 8, ink)
                c.fillCircle(cx, h - 8, 4, RGBA.hex(0x9AA0A8))
                c.fillCircle(cx, h - 8, 2, RGBA.hex(0x4A4E56))
                c.strokeCircle(cx, h - 8, 9, shade)
            }
            // Lamps at both ends.
            c.fillRect(0, 18, 3, 4, RGBA.hex(0xF4E8B0))
            c.fillRect(w - 3, 18, 3, 4, RGBA.hex(0xC8302A))
            // Outline.
            c.hLine(0, h - 1, w, ink)
            c.vLine(0, 0, h, ink)
            c.vLine(w - 1, 0, h, ink)
            _ = theme
        }
    }

    /// Fractured deck end. The broken face is on the right when `facingRight`, else mirrored.
    static func brokenLip(width: Int, height: Int, facingRight: Bool, theme: ThemePalette) -> UIImage {
        render(width, height) { c in
            let w = c.width, h = c.height
            var rng = CityArtRNG(seed: UInt64(w &* 131 &+ h))
            let concrete = rgba(theme.buildingTint.withAlphaComponent(1))
            let lit = rgba(mix(theme.buildingTint, .white, 0.3))
            let shade = rgba(mix(theme.buildingTint, .black, 0.4))
            let ink = RGBA.hex(0x121216)
            let rebar = RGBA.hex(0x8A4A2A)
            // Draw with the break on the right, then mirror the canvas when the break faces left.
            func px(_ x: Int) -> Int { facingRight ? x : w - 1 - x }
            func row(_ x: Int, _ y: Int, _ len: Int, _ color: RGBA) {
                for i in 0..<len { c.set(px(x + i), y, color) }
            }
            // Solid slab on the intact side, jagged bite on the broken side.
            for y in 0..<h {
                let bite = 4 + Int(6.0 * abs(sin(Double(y) * 0.55))) + rng.int(0..<3)
                let solid = w - bite
                row(0, y, solid, y < 3 ? lit : concrete)
                c.set(px(solid - 1), y, shade)
                c.set(px(solid), y, ink)
                // Aggregate speckle along the fracture.
                if rng.chance(0.4) { c.set(px(solid - 2), y, lit) }
            }
            row(0, 0, w - 6, lit)
            row(0, 1, w - 6, rgba(mix(theme.buildingTint, .white, 0.12)))
            // Bent rebar sticking out of the break.
            for y in [8, 18, 29] {
                let x0 = w - 9
                row(x0, y, 6, rebar)
                c.set(px(x0 + 6), y + 1, rebar)
                c.set(px(x0 + 7), y + 2, rebar)
                c.set(px(x0 + 5), y, RGBA.hex(0xC07A4A))
            }
            // Crack running back into the slab.
            c.line(px(w - 14), 3, px(w - 18), 12, ink)
            c.line(px(w - 18), 12, px(w - 15), 20, ink)
        }
    }

    /// Worn coping along the downhill lip: lighter stone blocks with mortar joints and a chipped end.
    static func downhillLip(width: Int, theme: ThemePalette) -> UIImage {
        render(width, 12) { c in
            let w = c.width
            var rng = CityArtRNG(seed: UInt64(w))
            let stone = RGBA.hex(0xC8BCA6), lit = RGBA.hex(0xE6DCC6), shade = RGBA.hex(0x8E8472)
            let mortar = RGBA.hex(0x5E584C), ink = RGBA.hex(0x1A2030)
            c.fillRect(0, 2, w, 8, stone)
            c.hLine(0, 2, w, lit)
            c.hLine(0, 9, w, shade)
            for x in stride(from: 0, to: w, by: 12) {
                c.vLine(x, 3, 6, mortar)
                if rng.chance(0.5) { c.set(x + 4 + rng.int(0..<5), 5, shade) }
            }
            // Chipped end block at the lip.
            c.fillRect(w - 6, 0, 6, 12, stone)
            c.hLine(w - 6, 0, 6, lit)
            c.vLine(w - 1, 0, 12, ink)
            c.set(w - 6, 0, mortar)
            c.set(w - 5, 1, mortar)
            c.hLine(0, 10, w, ink)
            _ = theme
        }
    }
}

private extension PixelCanvas {
    /// Dark outline on the hull's outer edge so it separates from the water.
    func outlineHull(ink: RGBA) {
        vLine(0, 0, height, ink)
        vLine(width - 1, 0, height, ink)
    }
}
