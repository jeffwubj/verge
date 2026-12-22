import CoreGraphics
import Foundation

/// The four pacing states used by the lightweight pattern scheduler.
public enum RhythmPhase: Int, CaseIterable, Equatable, Sendable {
    case buildUp
    case peak
    case fade
    case relax
}

public enum PatternActionType: Equatable {
    case run, jump, slide, jumpThenSlide, slideThenRun
}

public enum PatternFamily: String, CaseIterable, Equatable, Hashable {
    case wideRoof, shortJump, singleBeam, stepDown, doubleCross
    case jumpSlide, slideOpen, doubleBeam, vehicleRhythm, billboard
    case crane, leg
}

public struct RhythmPattern: Equatable {
    public let name: String
    public let actionType: PatternActionType
    public let intensity: Int
    public let family: PatternFamily
    /// The safe pattern to use when this pattern is rejected by geometry checks.
    public let fallbackRoof: PatternFamily

    public init(name: String, actionType: PatternActionType, intensity: Int,
                family: PatternFamily, fallbackRoof: PatternFamily = .wideRoof) {
        self.name = name
        self.actionType = actionType
        self.intensity = intensity
        self.family = family
        self.fallbackRoof = fallbackRoof
    }

    public static let roof = RhythmPattern(name: "wide-roof", actionType: .run,
                                           intensity: 0, family: .wideRoof)
    public var requiredAction: PatternActionType { actionType }
    public var fallbackPattern: RhythmPattern { .roof }
}

/// A seeded bag: every item is used once before the bag is refilled and shuffled.
public struct PatternShuffleBag {
    private var values: [RhythmPattern]
    private var bag: [RhythmPattern] = []
    private var state: UInt64

    public init(patterns: [RhythmPattern] = PatternDirector.defaultPatterns, seed: UInt64 = 0) {
        values = patterns
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> RhythmPattern {
        if bag.isEmpty { bag = values; shuffle() }
        return bag.removeFirst()
    }

    public var remainingCount: Int { bag.count }

    private mutating func random() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    private mutating func shuffle() {
        guard bag.count > 1 else { return }
        for i in stride(from: bag.count - 1, through: 1, by: -1) {
            let j = Int(random() % UInt64(i + 1))
            bag.swapAt(i, j)
        }
    }
}

/// Pure pacing state and pattern selection. It has no SpriteKit or player dependencies.
///
/// This is the legacy scheduler. Endless runs use `EndlessPatternDirector`; the legacy
/// path is kept unchanged so daily challenges reproduce the Build 16 layout.
public struct PatternDirector {
    public typealias Phase = RhythmPhase
    public static let defaultPatterns: [RhythmPattern] = [
        .roof,
        RhythmPattern(name: "short-jump", actionType: .jump, intensity: 1, family: .shortJump),
        RhythmPattern(name: "single-beam", actionType: .slide, intensity: 1, family: .singleBeam),
        RhythmPattern(name: "step-down", actionType: .jump, intensity: 1, family: .stepDown),
        RhythmPattern(name: "double-cross", actionType: .jump, intensity: 2, family: .doubleCross),
        RhythmPattern(name: "jump-slide", actionType: .jumpThenSlide, intensity: 2, family: .jumpSlide),
        RhythmPattern(name: "slide-open", actionType: .slideThenRun, intensity: 1, family: .slideOpen),
        RhythmPattern(name: "double-beam", actionType: .slide, intensity: 2, family: .doubleBeam),
        RhythmPattern(name: "vehicle-rhythm", actionType: .jump, intensity: 2, family: .vehicleRhythm),
        RhythmPattern(name: "billboard", actionType: .jump, intensity: 1, family: .billboard),
        RhythmPattern(name: "crane", actionType: .run, intensity: 1, family: .crane),
        RhythmPattern(name: "reject-stamp", actionType: .jump, intensity: 2, family: .leg)
    ]

    public private(set) var phase: RhythmPhase = .buildUp
    public private(set) var lastPattern: RhythmPattern?
    private var bag: PatternShuffleBag
    private var phaseTick = 0
    private var relaxTicks = 0

    public init(seed: UInt64 = 0, patterns: [RhythmPattern] = PatternDirector.defaultPatterns) {
        bag = PatternShuffleBag(patterns: patterns, seed: seed)
    }

    /// Advances the phase clock. Four calls complete one pacing cycle.
    public mutating func advance() { advance(by: 1) }
    public mutating func advance(by ticks: Int) {
        guard ticks > 0 else { return }
        for _ in 0..<ticks {
            if relaxTicks > 0 { relaxTicks -= 1; phase = .relax; continue }
            phaseTick = (phaseTick + 1) % 4
            phase = RhythmPhase(rawValue: phaseTick) ?? .buildUp
        }
    }

    /// A stumble immediately cools the next two selections.
    public mutating func signalStumble() { relaxTicks = max(relaxTicks, 2); phase = .relax }
    public mutating func recordStumble() { signalStumble() }

    public mutating func nextPattern() -> RhythmPattern {
        if relaxTicks > 0 { relaxTicks -= 1; phase = .relax }
        var candidate = bag.next()
        if let last = lastPattern, candidate.family == last.family {
            var tries = 0
            while candidate.family == last.family && tries < 10 { candidate = bag.next(); tries += 1 }
        }
        if phase == .relax && candidate.intensity > 1 { candidate = .roof }
        lastPattern = candidate
        return candidate
    }
}

// MARK: - Endless Route Scheduling

/// Which generator produced a run. Daily challenges keep the legacy Build 16 layout;
/// endless runs use the city and pacing director.
public enum LevelGenerationMode: String, Equatable, Sendable {
    case legacy
    case endless
}

/// One required runner action inside a chunk.
public enum RouteAction: String, Equatable, Hashable, Sendable {
    /// Clear a low obstacle or traffic step.
    case jump = "J"
    /// Pass under an overhead beam.
    case slide = "S"
}

/// Every endless pattern the director can schedule on an ordinary chunk.
///
/// Unlike the legacy bag, each case maps to one concrete geometry and obstacle layout in
/// `LevelBuilder`, so two different cases always produce two different routes.
public enum EndlessPattern: String, CaseIterable, Equatable, Hashable, Sendable {
    /// Wide roof, no forced action.
    case openRun
    /// Long, flat runway for recovery.
    case longRecovery
    /// Wide roof with a raised step-up platform that has clear run on both sides.
    case stepUpReward
    /// Wide roof with one low obstacle.
    case singleHop
    /// Wide roof with two low obstacles.
    case doubleHop
    /// Wide roof with three low obstacles.
    case tripleHop
    /// Slide, then hop a low obstacle.
    case slideHop
    /// Hop a low obstacle, then slide.
    case hopSlide
    /// Wide roof with one overhead beam.
    case singleBeam
    /// Wide roof with two overhead beams.
    case doubleBeam
    /// Three low obstacles in quick succession.
    case hutongHops
    /// Short roof with one low obstacle: land, then jump.
    case shortRoofHop
    /// Short roof with one overhead beam.
    case shortRoofBeam
    /// Short, clean landing roof.
    case shortRoofClean
    /// Traffic-jam overpass; the vehicles are the jumps.
    case trafficJam
    /// Low hallway with one beam and one low obstacle.
    case lowHallway
    /// Big step down onto a wide, clear landing roof.
    case stepDownLanding
    /// Staircase of drop landings (realized across chunks by the builder).
    case stairDrop
    /// Three-beat second-lap weave: hop, slide, then hop again on one long roof.
    case longRunWeave
    /// Rain-front route: slide, hop, then slide through three separated obstacle marks.
    case rainFront
    /// Snow drift route: hop, slide, then hop through three separated obstacle marks.
    case snowDrift
    /// Neon route: alternate slide and jump through four separated obstacle marks.
    case neonRelay
    /// Rare second-lap route: four alternating actions on one continuous roof.
    case rareRelay
    /// Rare city route: hop, slide, then a two-hop finish.
    case rareHopRelay
    /// Ash/ember updraft route: two hops, a beam, then a final hop.
    case emberChain
    /// Alternate rainy route: hop once, then pass two beams.
    case rainBack
    /// Alternate snow route: two hops into a final beam.
    case snowTail
    /// Alternate neon route: jump, slide, jump, then slide.
    case neonMirror
    /// Alternate ash route: hop, slide, then finish with two hops.
    case emberBack

    /// Actions the runner must perform, in order.
    public var actions: [RouteAction] {
        switch self {
        case .openRun, .longRecovery, .stepUpReward, .shortRoofClean, .stepDownLanding: return []
        case .singleHop, .shortRoofHop: return [.jump]
        case .doubleHop: return [.jump, .jump]
        case .tripleHop, .hutongHops: return [.jump, .jump, .jump]
        case .slideHop: return [.slide, .jump]
        case .hopSlide: return [.jump, .slide]
        case .singleBeam, .shortRoofBeam: return [.slide]
        case .doubleBeam: return [.slide, .slide]
        case .trafficJam: return [.jump]
        // A stair step is one readable drop; the jump happens at the gap like any roof.
        case .stairDrop: return []
        case .lowHallway: return [.slide, .jump]
        case .longRunWeave, .snowDrift: return [.jump, .slide, .jump]
        case .rainFront: return [.slide, .jump, .slide]
        case .neonRelay, .rareRelay: return [.slide, .jump, .slide, .jump]
        case .rareHopRelay: return [.jump, .slide, .jump, .jump]
        case .emberChain: return [.jump, .jump, .slide, .jump]
        case .rainBack: return [.jump, .slide, .slide]
        case .snowTail: return [.jump, .jump, .slide]
        case .neonMirror: return [.jump, .slide, .jump, .slide]
        case .emberBack: return [.slide, .jump, .jump, .slide]
        }
    }

    /// 0 = no forced action, 1 = single action, 2 = combination or rhythm.
    public var intensity: Int {
        switch self {
        case .openRun, .longRecovery, .shortRoofClean, .stepDownLanding: return 0
        case .stepUpReward, .singleHop, .singleBeam, .shortRoofHop, .shortRoofBeam, .trafficJam: return 1
        case .doubleHop, .tripleHop, .slideHop, .hopSlide, .doubleBeam, .hutongHops, .lowHallway, .stairDrop: return 2
        case .longRunWeave, .rainFront, .snowDrift: return 3
        case .neonRelay, .rareRelay, .rareHopRelay, .emberChain, .neonMirror, .emberBack: return 4
        case .rainBack, .snowTail: return 3
        }
    }

    /// Short roofs must keep a small width; every other pattern wants a wide roof.
    public var isShortRoof: Bool {
        switch self {
        case .shortRoofHop, .shortRoofBeam, .shortRoofClean: return true
        default: return false
        }
    }

    /// Token used by the recent-action cooldown. Derived from the actions, not the name,
    /// so two patterns that ask for the same moves still cool each other down.
    public var actionToken: String {
        let acts = actions.map(\.rawValue).joined()
        let shape: String
        switch self {
        case .trafficJam: shape = "jam"
        case .stairDrop: shape = "stair"
        case .stepDownLanding: shape = "drop"
        case .stepUpReward: shape = "up"
        case .shortRoofHop, .shortRoofBeam, .shortRoofClean: shape = "short"
        case .lowHallway: shape = "hall"
        default: shape = "roof"
        }
        return "\(shape):\(acts.isEmpty ? "R" : acts)"
    }
}

/// Why a scheduled pattern could not be built as planned.
public enum RouteFallbackReason: String, Equatable, Sendable {
    case tooNarrow
    case tooFast
    case hallwayTooLow
    case trafficUnavailable
    case stairUnavailable
    case candidatesExhausted
}

/// One scheduled chunk. The builder realizes `pattern`; `stepsRemaining` is a hint for
/// multi-chunk patterns such as `stairDrop`.
public struct EndlessRoutePlan: Equatable, Sendable {
    public let pattern: EndlessPattern
    public let phase: RhythmPhase
    public let districtIndex: Int
    public let isOpening: Bool
    /// True for the second chunk of a telegraphed two-beat pair.
    public let isTwoBeatFollowUp: Bool
    public let stepsRemaining: Int
}

/// Per-city pattern weights and the two-beat vocabulary.
public struct CityPacingProfile: Equatable, Sendable {
    public let city: GameCity
    public let weights: [EndlessPattern: Double]
    /// Ordered action pairs used for telegraphed two-beat peaks.
    public let twoBeats: [(EndlessPattern, EndlessPattern)]
    /// Mean chunks between special set pieces (the legacy cadence is 4.5).
    public let specialCadence: Double
    /// Chance that a roof chunk in a traffic-heavy district becomes a traffic jam.
    public let trafficAffinity: Double

    public static func == (lhs: CityPacingProfile, rhs: CityPacingProfile) -> Bool {
        lhs.city == rhs.city && lhs.weights == rhs.weights && lhs.specialCadence == rhs.specialCadence
            && lhs.trafficAffinity == rhs.trafficAffinity
            && lhs.twoBeats.map { [$0.0, $0.1] } == rhs.twoBeats.map { [$0.0, $0.1] }
    }

    public static func profile(for city: GameCity) -> CityPacingProfile {
        profiles[city]!
    }

    /// Base weights shared by every city; city identity comes from the multipliers below.
    private static let baseWeights: [EndlessPattern: Double] = [
        .openRun: 1.0, .longRecovery: 0.6, .stepUpReward: 0.8, .singleHop: 1.0, .doubleHop: 0.9,
        .tripleHop: 0.6, .slideHop: 0.7, .hopSlide: 0.7, .singleBeam: 1.0, .doubleBeam: 0.6,
        .hutongHops: 0.4, .shortRoofHop: 0.6, .shortRoofBeam: 0.4, .shortRoofClean: 0.5,
        .lowHallway: 0.7, .stepDownLanding: 0.7, .stairDrop: 0.4
    ]

    public static let profiles: [GameCity: CityPacingProfile] = {
        func make(
            _ city: GameCity,
            _ boosts: [EndlessPattern: Double],
            twoBeats: [(EndlessPattern, EndlessPattern)],
            cadence: Double = 4.5,
            traffic: Double
        ) -> CityPacingProfile {
            var w = baseWeights
            for (pattern, mult) in boosts { w[pattern] = max(w[pattern] ?? 0.5, 0.8) * mult }
            return CityPacingProfile(city: city, weights: w, twoBeats: twoBeats, specialCadence: cadence, trafficAffinity: traffic)
        }
        // Traffic affinity follows each city's existing district art (traffic overpass districts).
        var table: [GameCity: CityPacingProfile] = [:]
        let list: [CityPacingProfile] = [
            // Wide-roof crossings and raised reward lines.
            make(.newYork, [
                .openRun: 1.6, .stepUpReward: 2.2, .doubleHop: 1.3, .stepDownLanding: 1.4, .stairDrop: 0.5
            ], twoBeats: [(.singleHop, .stepUpReward), (.doubleHop, .singleBeam), (.stepUpReward, .doubleHop)], traffic: 0.18),
            // Low sets, car traffic and breakable rhythm.
            make(.losAngeles, [
                .singleHop: 1.5, .doubleHop: 1.4, .hopSlide: 1.3, .stairDrop: 0.4
            ], twoBeats: [(.singleHop, .singleHop), (.trafficJam, .singleBeam), (.doubleHop, .hopSlide)], traffic: 0.28),
            // Stair drops and reading the next landing.
            make(.sanFrancisco, [
                .stairDrop: 3.4, .stepDownLanding: 2.0, .stepUpReward: 1.3, .shortRoofClean: 1.2
            ], twoBeats: [(.stepDownLanding, .singleHop), (.stairDrop, .shortRoofClean), (.singleBeam, .stepDownLanding)], traffic: 0.08),
            // Short hops and single/double beam tempo.
            make(.tokyo, [
                .singleBeam: 1.8, .doubleBeam: 2.0, .shortRoofHop: 1.4, .lowHallway: 1.3, .tripleHop: 0.6
            ], twoBeats: [(.singleBeam, .singleBeam), (.shortRoofHop, .singleBeam), (.doubleBeam, .shortRoofClean)], traffic: 0.10),
            // Long runs alternating with low spaces.
            make(.london, [
                .longRecovery: 2.4, .openRun: 1.5, .lowHallway: 1.6, .singleBeam: 1.2, .shortRoofHop: 0.6
            ], twoBeats: [(.longRecovery, .lowHallway), (.singleBeam, .longRecovery), (.lowHallway, .doubleHop)], cadence: 4.8, traffic: 0.08),
            // Short roofs: land, then jump.
            make(.barcelona, [
                .shortRoofHop: 2.6, .shortRoofClean: 2.0, .shortRoofBeam: 1.8, .singleHop: 1.2, .longRecovery: 0.5
            ], twoBeats: [(.shortRoofHop, .shortRoofHop), (.shortRoofClean, .shortRoofBeam), (.shortRoofHop, .singleHop)], traffic: 0.10),
            // Hutong low obstacles, stay low, then run out.
            make(.beijing, [
                .hutongHops: 3.0, .singleHop: 1.3, .doubleHop: 1.3, .slideHop: 1.2
            ], twoBeats: [(.hutongHops, .openRun), (.singleHop, .slideHop), (.trafficJam, .hutongHops)], traffic: 0.34),
            // Low shikumen slides opening onto wide roofs.
            make(.shanghai, [
                .lowHallway: 2.4, .slideHop: 1.6, .hopSlide: 1.5, .openRun: 1.5, .stepUpReward: 1.3
            ], twoBeats: [(.lowHallway, .openRun), (.slideHop, .stepUpReward), (.singleBeam, .openRun)], traffic: 0.12),
            // Traffic and beams alternating, market awnings.
            make(.bangkok, [
                .singleBeam: 1.5, .doubleBeam: 1.4, .hopSlide: 1.3, .slideHop: 1.3
            ], twoBeats: [(.trafficJam, .singleBeam), (.singleBeam, .trafficJam), (.slideHop, .doubleBeam)], traffic: 0.36)
        ]
        for profile in list { table[profile.city] = profile }
        return table
    }()

    /// Multiplier applied on top of the city weights for the current district's families.
    public static func districtMultiplier(for pattern: EndlessPattern, family: CityPatternFamily) -> Double {
        let matches: Bool
        switch family {
        case .roofCrossing: matches = [.openRun, .stepUpReward, .doubleHop, .stepDownLanding].contains(pattern)
        case .vehicleRhythm: matches = [.trafficJam, .doubleHop, .tripleHop].contains(pattern)
        case .slideEmphasis: matches = [.singleBeam, .doubleBeam, .slideHop, .hopSlide].contains(pattern)
        case .hallwayTransition: matches = [.lowHallway, .slideHop].contains(pattern)
        case .heightChanges: matches = [.stairDrop, .stepDownLanding, .stepUpReward].contains(pattern)
        case .shortRoofCadence: matches = pattern.isShortRoof
        case .longRecoveryRun: matches = [.longRecovery, .openRun].contains(pattern)
        case .beamRhythm: matches = [.singleBeam, .doubleBeam].contains(pattern)
        case .lowObstacleBeat: matches = [.singleHop, .doubleHop, .hutongHops, .tripleHop].contains(pattern)
        case .scenicRewardArc: matches = [.stepUpReward, .openRun, .longRecovery].contains(pattern)
        }
        return matches ? 1.9 : 1.0
    }
}

/// Small deterministic generator owned by the director so gameplay draws never share a
/// stream with particles or reward cosmetics.
struct DirectorRNG {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x2545F4914F6CDD1D : seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0) }
    mutating func int(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.upperBound - range.lowerBound + 1))
    }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
}

/// Endless-mode city and pacing director.
///
/// Schedules ordinary chunks after the fixed teaching intro. It owns pacing only: the builder
/// still validates geometry and reports what was actually built, and the director cools down
/// recently built action strings across bag boundaries. It never touches spawned terrain.
public struct EndlessPatternDirector {
    public static let openingChunkCount = 4
    /// How many recent built action tokens stay cooled down.
    public static let cooldownLength = 4
    public static let maxSelectionAttempts = 6

    public let city: GameCity
    public let profile: CityPacingProfile
    public private(set) var phase: RhythmPhase = .buildUp
    public private(set) var districtIndex = 0
    public private(set) var plannedCount = 0
    public private(set) var recentTokens: [String] = []
    /// Actions actually built, including geometry fallbacks and special encounters.
    private var builtActions: [String] = []
    private var actionPairs: [String: Int] = [:]
    private var actionTriples: [String: Int] = [:]
    public private(set) var pendingReliefChunks = 0
    public private(set) var fallbackCount = 0

    private var rng: DirectorRNG
    private var phaseRemaining: Int
    private var twoBeatFollowUp: EndlessPattern?
    private var stairStepsRemaining = 0
    private var lastBoxMeters = 0
    private var lastRecoveryMeters = 0
    private var lastTrafficDistrict: Int?
    private var chunksSinceSpecial = 0
    private var chunksUntilSpecial: Int
    private var lastSpecial: SequenceType?
    private var lastWasStair = false

    public init(seed: UInt64, city: GameCity) {
        self.city = city
        self.profile = CityPacingProfile.profile(for: city)
        var mixed = DirectorRNG(seed: seed ^ 0xA24BAED4963EE407)
        self.rng = DirectorRNG(seed: mixed.next())
        self.phaseRemaining = 2
        self.chunksUntilSpecial = 3
        self.chunksUntilSpecial = rng.int(in: 3...5)
        // Keep the opening chunks in build-up so the first peak arrives after the teaching window.
        self.phaseRemaining = rng.int(in: 4...5)
    }

    // MARK: Special cadence

    /// Decides whether the next chunk is a special set piece, keeping the legacy cadence
    /// (every 3...6 chunks) while spacing high-pressure pieces apart.
    public mutating func nextSpecial(
        weights: CitySequenceWeights
    ) -> SequenceType? {
        chunksSinceSpecial += 1
        // Stumble relief only covers ordinary chunks; the legacy special cadence is preserved.
        guard pendingReliefChunks == 0, twoBeatFollowUp == nil, stairStepsRemaining == 0,
              chunksSinceSpecial >= chunksUntilSpecial else { return nil }
        let pool: [(SequenceType, Double)] = [
            (.hallway, max(0, weights.hallway)),
            (.collapse, max(0, weights.collapse)),
            (.bomb, max(0, weights.bomb)),
            (.crane, max(0, weights.crane)),
            (.billboard, max(0, weights.billboard)),
            (.leg, max(0, weights.leg))
        ].filter { $0.0 != lastSpecial || $0.1 == 0 }
        let total = pool.reduce(0) { $0 + $1.1 }
        chunksUntilSpecial = max(3, Int((profile.specialCadence + Double(rng.int(in: -1...2))).rounded()))
        chunksSinceSpecial = 0
        guard total > 0 else { return nil }
        var roll = rng.unit() * total
        for (type, w) in pool {
            if roll < w { lastSpecial = type; return type }
            roll -= w
        }
        lastSpecial = pool.last?.0
        return pool.last?.0
    }

    /// A special was rejected by geometry; retry after one safe chunk, as the legacy path does.
    public mutating func deferSpecial() {
        chunksUntilSpecial = 1
        chunksSinceSpecial = 0
    }

    // MARK: Ordinary chunks

    // Use the absolute district so the guarantee renews on each lap. The builder
    // confirms the actual landing district only once vehicles have been placed.
    func needsTraffic(at meters: Int) -> Bool {
        CityDistrictCatalog.district(for: city, distanceMeters: meters).primaryStyle == .trafficOverpass
            && lastTrafficDistrict != CityDistrictCatalog.districtIndex(for: meters)
    }

    mutating func recordTraffic(at meters: Int) {
        lastTrafficDistrict = CityDistrictCatalog.districtIndex(for: meters)
    }

    /// Plans the next ordinary chunk for the district at `distanceMeters`.
    public mutating func planNext(distanceMeters: Int) -> EndlessRoutePlan {
        districtIndex = max(0, distanceMeters / CityDistrictCatalog.metersPerDistrict) % 4
        let isOpening = plannedCount < Self.openingChunkCount
        plannedCount += 1

        if stairStepsRemaining > 0 {
            stairStepsRemaining -= 1
            lastWasStair = true
            return EndlessRoutePlan(pattern: .stairDrop, phase: phase, districtIndex: districtIndex, isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: stairStepsRemaining)
        }
        lastWasStair = false

        if pendingReliefChunks > 0 {
            pendingReliefChunks -= 1
            phase = .relax
            twoBeatFollowUp = nil
            let relief: EndlessPattern = rng.chance(0.5) ? .longRecovery : .openRun
            return EndlessRoutePlan(pattern: relief, phase: .relax, districtIndex: districtIndex, isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
        }

        if let follow = twoBeatFollowUp {
            twoBeatFollowUp = nil
            return EndlessRoutePlan(pattern: follow, phase: .peak, districtIndex: districtIndex, isOpening: isOpening, isTwoBeatFollowUp: true, stepsRemaining: 0)
        }

        // Reserve the first free landing, including Bangkok just after the gallery.
        // Leave the phase, box debt and any pending special intact for the next roof.
        if needsTraffic(at: distanceMeters) {
            return EndlessRoutePlan(pattern: .trafficJam, phase: .buildUp, districtIndex: districtIndex,
                                    isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
        }

        let boxDue = distanceMeters - lastBoxMeters >= 70
        let boxCritical = distanceMeters - lastBoxMeters >= 150
        // Keep the opening chunks calm in build-up; peaks belong after the teaching window.
        if isOpening {
            phase = .buildUp
            phaseRemaining = max(phaseRemaining, 2)
        } else {
            // Keep the first quiet landing, but skip a second rest when a box is overdue.
            if boxDue && phase == .relax { phaseRemaining = 1 }
            advancePhaseIfNeeded()
        }
        // Never allow a random rest phase to stretch an existing box drought past 150m.
        // Stumble relief is handled earlier via pendingReliefChunks and is unaffected.
        if boxCritical && phase == .relax {
            phase = .buildUp
            phaseRemaining = 1
        }

        // Reserve a readable hop before selecting another ordinary roof. Never retrofit
        // a reward roof, interrupt a pair, or put an obstacle on a relief landing.
        if phase != .relax, boxDue {
            if phase == .peak && !isOpening {
                // Allow a signature staircase city to keep its identity on a peak while
                // braking is due but not yet critical (150m).
                if !boxCritical, profile.weights[.stairDrop, default: 0] >= 2.0, !lastWasStair {
                    let steps = rng.int(in: 2...3)
                    stairStepsRemaining = steps
                    lastWasStair = true
                    return EndlessRoutePlan(pattern: .stairDrop, phase: phase, districtIndex: districtIndex,
                                            isOpening: false, isTwoBeatFollowUp: false, stepsRemaining: steps)
                }
                let peakChoices: [EndlessPattern] = [.doubleHop, .hopSlide, .slideHop, .hutongHops, .tripleHop]
                let hop = select(from: peakChoices, maxIntensity: 2, avoidCooldown: true)
                    ?? select(from: peakChoices, maxIntensity: 2, avoidCooldown: false) ?? .doubleHop
                return EndlessRoutePlan(pattern: hop, phase: phase, districtIndex: districtIndex,
                                        isOpening: false, isTwoBeatFollowUp: false, stepsRemaining: 0)
            }
            // Introduce mixed low/overhead beats in the second district instead of
            // repeating the opening single hop every time a slowdown is due.
            let mixedBeat = phase == .peak || (districtIndex == 1 && phase == .buildUp)
            let choices: [EndlessPattern] = isOpening
                ? [.singleHop, .shortRoofHop]
                : mixedBeat
                    ? [.singleHop, .shortRoofHop, .doubleHop, .hopSlide, .slideHop, .hutongHops, .tripleHop, .lowHallway]
                    : [.singleHop, .shortRoofHop, .doubleHop, .hopSlide, .slideHop, .hutongHops, .lowHallway]
            let hop = select(from: choices, maxIntensity: isOpening ? 1 : 2, avoidCooldown: true)
                ?? select(from: choices, maxIntensity: isOpening ? 1 : 2, avoidCooldown: false) ?? .singleHop
            return EndlessRoutePlan(pattern: hop, phase: phase, districtIndex: districtIndex,
                                    isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
        }

        // Keep a few wide, clean landings for optional arcs after slowdown debt is paid.
        if city != .barcelona, !isOpening, (180...800).contains(distanceMeters), distanceMeters - lastRecoveryMeters >= 180 {
            lastRecoveryMeters = distanceMeters
            return EndlessRoutePlan(pattern: .longRecovery, phase: .relax, districtIndex: districtIndex,
                                    isOpening: false, isTwoBeatFollowUp: false, stepsRemaining: 0)
        }

        var chosen: EndlessPattern
        switch phase {
        case .relax:
            // Relax chunks carry no forced action, so vary the landing shape instead of repeating a flat roof.
            chosen = select(from: [.openRun, .longRecovery, .shortRoofClean, .stepDownLanding], maxIntensity: 0, avoidCooldown: true)
                ?? select(from: [.openRun, .longRecovery, .shortRoofClean, .stepDownLanding], maxIntensity: 0, avoidCooldown: false)
                ?? .shortRoofClean
        case .fade:
            chosen = select(from: EndlessPattern.allCases, maxIntensity: 1, avoidCooldown: true) ?? .openRun
        case .buildUp:
            // The opening stays on single actions so the first buildings after teaching read clearly.
            chosen = select(from: EndlessPattern.allCases, maxIntensity: isOpening ? 1 : 1, avoidCooldown: true)
                ?? select(from: EndlessPattern.allCases, maxIntensity: 1, avoidCooldown: false) ?? .singleHop
        case .peak:
            if !isOpening, rng.chance(0.6), let pair = pickTwoBeat() {
                chosen = pair.0
                twoBeatFollowUp = pair.1
            } else {
                // Keep signature multi-chunk staircases eligible during peaks in cities built around them.
                let signatureStairs = profile.weights[.stairDrop, default: 0] >= 2.0
                let combos = EndlessPattern.allCases.filter { $0.actions.count >= 2 || (signatureStairs && $0 == .stairDrop) }
                chosen = (isOpening ? nil : select(from: combos, maxIntensity: 2, avoidCooldown: true, peakOnly: true)
                    ?? select(from: combos, maxIntensity: 2, avoidCooldown: false, peakOnly: true))
                    ?? select(from: EndlessPattern.allCases, maxIntensity: 2, avoidCooldown: true, peakOnly: !isOpening)
                    ?? select(from: EndlessPattern.allCases, maxIntensity: 2, avoidCooldown: false, peakOnly: !isOpening)
                    ?? .doubleHop
            }
        }

        if chosen == .stairDrop {
            // The first stair step is this chunk; the rest follow back to back.
            let steps = rng.int(in: 2...3)
            stairStepsRemaining = steps
            lastWasStair = true
            return EndlessRoutePlan(pattern: .stairDrop, phase: phase, districtIndex: districtIndex, isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: steps)
        }
        return EndlessRoutePlan(pattern: chosen, phase: phase, districtIndex: districtIndex, isOpening: isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
    }

    /// Called by the builder when a multi-chunk pattern could not continue.
    public mutating func cancelStair() { stairStepsRemaining = 0 }

    /// True when the director is mid-way through a multi-chunk sequence that must finish first.
    var hasPendingSequence: Bool {
        pendingReliefChunks > 0 || twoBeatFollowUp != nil || stairStepsRemaining > 0
    }

    /// Distance in meters since the last recorded optional slowdown box.
    func boxGap(at meters: Int) -> Int {
        meters - lastBoxMeters
    }

    /// Updates only the slowdown-box clock when a set piece offers an optional brake,
    /// without polluting ordinary route cooldowns or pair/triple history.
    mutating func recordSetPieceBox(at meters: Int) {
        lastBoxMeters = max(lastBoxMeters, meters)
    }

    /// Records what the builder actually produced so cooldowns follow the real route.
    public mutating func recordBuilt(token: String, fellBack: Bool, lastBoxMeters: Int? = nil) {
        if let lastBoxMeters { self.lastBoxMeters = lastBoxMeters }
        if fellBack { fallbackCount += 1 }
        recentTokens.append(token)
        if recentTokens.count > Self.cooldownLength { recentTokens.removeFirst(recentTokens.count - Self.cooldownLength) }
        let action = token.split(separator: ":").last.map(String.init) ?? token
        if let previous = builtActions.last {
            let pair = previous + "|" + action
            actionPairs[pair, default: 0] += 1
        }
        if builtActions.count >= 2 {
            let triple = builtActions[builtActions.count - 2] + "|" + builtActions[builtActions.count - 1] + "|" + action
            actionTriples[triple, default: 0] += 1
        }
        builtActions.append(action)
        if builtActions.count > 4 { builtActions.removeFirst() }
    }

    /// Geometry rejected the plan. Returns the next bounded fallback, or nil when the caller
    /// must build the guaranteed wide clean roof.
    public mutating func fallbackPlan(after plan: EndlessRoutePlan, reason: RouteFallbackReason, attempt: Int) -> EndlessRoutePlan? {
        twoBeatFollowUp = nil
        if plan.pattern == .stairDrop { stairStepsRemaining = 0 }
        guard attempt < 2 else { return nil }
        let fallback: EndlessPattern
        switch reason {
        case .tooNarrow:
            fallback = plan.pattern.actions.contains(.slide) ? .shortRoofBeam : .shortRoofClean
        case .trafficUnavailable:
            fallback = .doubleHop
        case .stairUnavailable:
            // Too low for a staircase: climb back up with an action instead of another flat roof.
            fallback = plan.phase == .relax ? .stepUpReward : .singleHop
        case .hallwayTooLow:
            fallback = .singleHop
        case .tooFast, .candidatesExhausted:
            fallback = .openRun
        }
        return EndlessRoutePlan(pattern: fallback, phase: plan.phase, districtIndex: plan.districtIndex, isOpening: plan.isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
    }

    /// The guaranteed safe fallback. A wide clean roof, unless the previous chunk was already
    /// a clean roof, in which case a raised platform keeps the landing readable but not identical.
    public func safeRoofPlan(like plan: EndlessRoutePlan) -> EndlessRoutePlan {
        let cleanBefore = recentTokens.last.map { $0.hasSuffix(":R") } ?? false
        return EndlessRoutePlan(pattern: cleanBefore ? .stepUpReward : .openRun, phase: plan.phase, districtIndex: plan.districtIndex, isOpening: plan.isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
    }

    /// Stumble relief applies only to chunks not yet generated.
    public mutating func signalStumble() {
        stairStepsRemaining = 0
        pendingReliefChunks = max(pendingReliefChunks, 3)
        twoBeatFollowUp = nil
        phase = .relax
        phaseRemaining = 2
    }

    /// District traffic affinity used for optional jams after the reserved landing.
    public func trafficChance(districtTrafficChance: Double) -> Double {
        min(0.65, max(districtTrafficChance, 0) * 0.6 + profile.trafficAffinity * (districtTrafficChance > 0.2 ? 1.0 : 0.35))
    }

    // MARK: Private

    private mutating func advancePhaseIfNeeded() {
        phaseRemaining -= 1
        guard phaseRemaining <= 0 else { return }
        switch phase {
        case .buildUp:
            phase = .peak
            phaseRemaining = 1
        case .peak:
            phase = .fade
            phaseRemaining = rng.int(in: 1...2)
        case .fade:
            phase = .relax
            phaseRemaining = rng.int(in: 1...2)
        case .relax:
            phase = .buildUp
            phaseRemaining = rng.int(in: 2...3)
        }
    }

    private mutating func pickTwoBeat() -> (EndlessPattern, EndlessPattern)? {
        let pairs = profile.twoBeats.filter { pair in
            !recentTokens.contains(pair.0.actionToken) && !recentTokens.suffix(2).contains(pair.1.actionToken)
        }
        let pool = pairs.isEmpty ? profile.twoBeats : pairs
        guard !pool.isEmpty else { return nil }
        let weights = pool.map { pair -> Double in
            let first = actionWeight(for: pair.0)
            let firstAction = pair.0.actions.isEmpty ? "R" : pair.0.actions.map(\.rawValue).joined()
            let secondAction = pair.1.actions.isEmpty ? "R" : pair.1.actions.map(\.rawValue).joined()
            let repeatCost = firstAction == secondAction ? 2.0 : 0.0
            return first / (1 + repeatCost + Double(actionPairs[firstAction + "|" + secondAction, default: 0]) * 1.5)
        }
        return pool[weightedIndex(weights)]
    }

    private mutating func select(
        from candidates: [EndlessPattern],
        maxIntensity: Int,
        avoidCooldown: Bool,
        peakOnly: Bool = false
    ) -> EndlessPattern? {
        let district = city.gameplayProfile.district(at: districtIndex)
        let eligible = candidates.filter { pattern in
            guard pattern.intensity <= maxIntensity else { return false }
            if peakOnly && pattern.intensity < 2 { return false }
            if pattern == .stairDrop && lastWasStair { return false }
            if avoidCooldown && recentTokens.contains(pattern.actionToken) { return false }
            return weight(for: pattern, district: district) > 0
        }
        guard !eligible.isEmpty else { return nil }
        let weights = eligible.map { weight(for: $0, district: district) * actionWeight(for: $0) }
        return eligible[weightedIndex(weights)]
    }

    private func actionWeight(for pattern: EndlessPattern) -> Double {
        let action = pattern.actions.map(\.rawValue).joined()
        let actual = action.isEmpty ? "R" : action
        var penalty = 0.0
        if builtActions.last == actual { penalty += 20 }
        if builtActions.suffix(4).contains(actual) { penalty += 1.5 }
        if let previous = builtActions.last {
            penalty += 1.8 * Double(actionPairs[previous + "|" + actual, default: 0])
        }
        if builtActions.count >= 2 {
            let triple = builtActions[builtActions.count - 2] + "|" + builtActions[builtActions.count - 1] + "|" + actual
            penalty += 3.0 * Double(actionTriples[triple, default: 0])
        }
        return 1 / (1 + penalty)
    }

    private mutating func weightedIndex(_ weights: [Double]) -> Int {
        let total = weights.reduce(0, +)
        guard total > 0 else { return 0 }
        var roll = rng.unit() * total
        for (index, weight) in weights.enumerated() {
            roll -= weight
            if roll < 0 { return index }
        }
        return weights.count - 1
    }

    private func weight(for pattern: EndlessPattern, district: CityGameplayDistrict) -> Double {
        if pattern == .trafficJam {
            let area = CityDistrictCatalog.districts(for: city)[districtIndex]
            let chance = trafficChance(districtTrafficChance: area.trafficChance)
            return chance * (area.primaryStyle == .trafficOverpass ? 8 : 2)
        }
        var w = profile.weights[pattern] ?? 0
        guard w > 0 else { return 0 }
        w *= CityPacingProfile.districtMultiplier(for: pattern, family: district.primaryPatternFamily)
        w *= 1.0 + (CityPacingProfile.districtMultiplier(for: pattern, family: district.secondaryPatternFamily) - 1.0) * 0.5
        // The long clear roof is the safe window for optional jump arcs after a peak.
        if phase == .relax && pattern == .longRecovery { w *= 4 }
        if plannedCount <= Self.openingChunkCount {
            // Opening: prefer the city's signature family so the first buildings already read as this city.
            w *= CityPacingProfile.districtMultiplier(for: pattern, family: city.gameplayProfile.primaryPatternFamily)
        }
        return w
    }
}
