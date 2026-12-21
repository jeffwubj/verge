import CoreGraphics
import Foundation

/// The small, optional ticket run that can occur once during an endless run.
/// This type has no SpriteKit dependencies so its timing and scoring rules are testable.
public enum LastTrainEventState: Equatable, Sendable {
    case idle
    case warning
    case collecting
    case completed
    case skipped
    case cancelled
}

public enum LastTrainEventAction: Equatable, Sendable {
    case none
    case started
    case completed(success: Bool, bonus: Int)
    case skipped
    case cancelled
}

public struct LastTrainEvent: Sendable {
    public static let lowerBound = 900
    public static let upperBound = 1_100
    public static let ticketCount = 3
    public static let requiredTickets = 2
    public static let bonus = 150
    public static let warningDuration: TimeInterval = 1.15
    public static let collectionDuration: TimeInterval = 4.8

    public private(set) var state: LastTrainEventState = .idle
    public private(set) var collectedTickets = 0
    static let spacing: CGFloat = 52
    private(set) var ticketsPlaced = false
    private var timer: TimeInterval = 0

    public init() {}

    public var hasEnded: Bool {
        switch state { case .completed, .skipped, .cancelled: return true; default: return false }
    }

    /// True only while the event can be offered. A run may call this every frame.
    public static func isEligible(distanceMeters: Int, openingCueActive: Bool = false,
                                  flying: Bool = false, districtBannerActive: Bool = false,
                                  directorPeak: Bool = false) -> Bool {
        distanceMeters >= lowerBound && distanceMeters <= upperBound &&
            !openingCueActive && !flying && !districtBannerActive && !directorPeak
    }

    @discardableResult
    public mutating func update(distanceMeters: Int, dt: TimeInterval, canStart: Bool) -> LastTrainEventAction {
        guard !hasEnded else { return .none }
        if state == .idle {
            if distanceMeters > Self.upperBound { state = .skipped; return .skipped }
            guard canStart, Self.isEligible(distanceMeters: distanceMeters) else { return .none }
            state = .warning
            timer = Self.warningDuration
            return .started
        }
        timer -= max(0, dt)
        if state == .warning && timer <= 0 {
            state = .collecting
            timer = Self.collectionDuration
        } else if state == .collecting && timer <= 0 {
            state = .completed
            return .completed(success: collectedTickets >= Self.requiredTickets,
                              bonus: collectedTickets >= Self.requiredTickets ? Self.bonus : 0)
        }
        return .none
    }

    /// Reserve one complete row, even if the player later misses every ticket.
    mutating func reserveRow(roof: CGRect, exclusions: [CGRect], rightEdge: CGFloat,
                             playerX: CGFloat, speed: CGFloat) -> CGPoint? {
        guard state == .collecting, !ticketsPlaced, speed > 0 else { return nil }
        let span = CGFloat(Self.ticketCount - 1) * Self.spacing
        var x = max(rightEdge + 36, roof.minX + 72)
        for rect in exclusions.sorted(by: { $0.minX < $1.minX }) where rect.maxX + 56 > x && rect.minX - 56 < x + span {
            x = rect.maxX + 56
        }
        guard x + span <= min(roof.maxX - 72, playerX + speed * CGFloat(timer - 0.15)) else { return nil }
        ticketsPlaced = true
        return CGPoint(x: x, y: roof.maxY + 9)
    }

    @discardableResult
    public mutating func collectTicket(_ index: Int) -> Bool {
        guard state == .collecting, index >= 0, index < Self.ticketCount else { return false }
        // A ticket node is removed by the integration layer; the count is the source of truth.
        guard collectedTickets < Self.ticketCount else { return false }
        collectedTickets += 1
        return true
    }

    public mutating func skip() {
        guard !hasEnded else { return }
        state = .skipped
    }

    public mutating func cancel() {
        guard !hasEnded else { return }
        state = .cancelled
    }

    public mutating func reset() {
        state = .idle
        ticketsPlaced = false
        collectedTickets = 0
        timer = 0
    }
}
