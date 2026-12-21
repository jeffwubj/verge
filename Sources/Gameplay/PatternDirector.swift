import Foundation

/// The four pacing states used by the lightweight pattern scheduler.
public enum RhythmPhase: Int, CaseIterable, Equatable {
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
