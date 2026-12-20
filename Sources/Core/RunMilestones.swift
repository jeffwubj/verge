import Foundation

/// A distance or score threshold crossed during a run.
public struct Milestone: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case distance
        case score
    }

    public var kind: Kind
    /// Metres for `.distance`, points for `.score`.
    public var value: Int
    /// Every 5,000 m and every 10,000 points: bigger banner, longer hold, stronger feedback.
    public var isMajor: Bool

    public init(kind: Kind, value: Int, isMajor: Bool) {
        self.kind = kind
        self.value = value
        self.isMajor = isMajor
    }
}

/// Pure threshold tracker for one run.
///
/// Distance celebrates every 500 m, score every 2,500 points. When a single update jumps
/// several thresholds (a big combo bonus), only the highest one is returned.
public struct RunMilestones: Sendable {
    public static let distanceStep = 500
    public static let scoreStep = 2_500
    public static let majorDistanceStep = 5_000
    public static let majorScoreStep = 10_000

    private var lastDistanceMark = 0
    private var lastScoreMark = 0

    public init() {}

    public mutating func reset() {
        lastDistanceMark = 0
        lastScoreMark = 0
    }

    /// Feed the latest distance; returns a milestone when a new 500 m mark was passed.
    public mutating func updateDistance(_ meters: Int) -> Milestone? {
        let mark = meters / Self.distanceStep
        guard mark > lastDistanceMark else { return nil }
        lastDistanceMark = mark
        let value = mark * Self.distanceStep
        return Milestone(kind: .distance, value: value, isMajor: value % Self.majorDistanceStep == 0)
    }

    /// Feed the latest score; returns a milestone when a new 2,500 point mark was passed.
    public mutating func updateScore(_ score: Int) -> Milestone? {
        let mark = score / Self.scoreStep
        guard mark > lastScoreMark else { return nil }
        lastScoreMark = mark
        let value = mark * Self.scoreStep
        return Milestone(kind: .score, value: value, isMajor: value % Self.majorScoreStep == 0)
    }

    /// Next distance mark ahead of `meters`, for "next goal" hints.
    public static func nextDistanceMark(after meters: Int) -> Int {
        (meters / distanceStep + 1) * distanceStep
    }
}
