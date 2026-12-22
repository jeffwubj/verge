import CoreGraphics
import Foundation

/// Opaque identifier for one finger on the glass. The view maps `UITouch` instances to these.
public typealias TouchID = Int

/// One point of a touch's history. `time` is seconds on any monotonic clock (UIKit event timestamps).
public struct TouchSample: Equatable, Sendable {
    public var location: CGPoint
    public var time: TimeInterval

    public init(location: CGPoint, time: TimeInterval) {
        self.location = location
        self.time = time
    }
}

/// Explicit output of the recognizer. The view translates these into `GameScene` input calls;
/// the recognizer itself knows nothing about UIKit or gameplay.
public enum TouchGestureAction: Equatable, Sendable {
    /// The touch survived the commit delay without becoming a swipe: press jump.
    case jumpPressed(TouchID)
    /// A touch that had pressed jump lifted, or turned into a swipe: release jump.
    case jumpReleased(TouchID)
    /// Swipe down recognised. Fire the slide impulse.
    case slide(TouchID)
    /// After a swipe slide the finger stayed down below the origin: hold slide
    /// (extends the slide on the ground, keeps fast-fall in the air).
    case slideHoldBegan(TouchID)
    /// The slide-hold finger lifted or moved back above the swipe origin.
    case slideHoldEnded(TouchID)
    /// Swipe right recognised. Trigger the surge dash.
    case dash(TouchID)
    /// Swipe up recognised. Trigger flight.
    case flight(TouchID)
    /// The swipe-up finger stayed down. While flying, hold climbs; the scene ignores it otherwise.
    case flightHoldBegan(TouchID)
    /// The swipe-up finger lifted, or reversed into a downward swipe.
    case flightHoldEnded(TouchID)
    /// The finger travelled far enough to be a swipe but matched neither direction.
    /// No gameplay effect; the HUD uses it for a one-time directional hint.
    case ambiguousSwipe(TouchID)
}

/// Pure, deterministic classifier that turns raw touch streams into jump / slide / dash / flight actions.
///
/// Coordinates are UIKit points (y grows downward); thresholds are in points. Feed it every
/// touch event and, because a perfectly still finger produces no move events, call
/// `commitPendingJumps(now:)` once `jumpCommitDelay` after each `touchBegan` (or every frame).
///
/// Jump latency: a tap queues its jump `jumpCommitDelay` (90 ms) after touch-down, or earlier
/// if the finger lifts sooner. A swipe that classifies inside that window never queues a jump,
/// which is what stops swipe-down from also jumping, swipe-up from jumping into flight, and
/// swipe-right from jumping after the dash.
public struct TouchGestureRecognizer {
    // MARK: - Tuning

    /// Seconds a touch may travel before its jump is committed.
    public static let jumpCommitDelay: TimeInterval = 0.09
    /// Net downward travel from the origin required for a slide.
    public static let slideMinDown: CGFloat = 22
    /// Downward travel must exceed horizontal travel by this factor.
    public static let slideVerticalDominance: CGFloat = 1.3
    /// Window over which a fast downward flick is measured.
    public static let slideFlickWindow: TimeInterval = 0.08
    /// Minimum downward travel inside the flick window.
    public static let slideFlickMinDown: CGFloat = 14
    /// Minimum downward speed (pt/s) inside the flick window.
    public static let slideFlickMinSpeed: CGFloat = 320
    /// Net rightward travel from the origin required for a dash.
    public static let dashMinRight: CGFloat = 30
    /// Rightward travel must exceed vertical travel by this factor (origin vector and recent motion).
    public static let dashHorizontalDominance: CGFloat = 1.6
    /// Recent-motion window used for the dash direction test, so a downward swipe whose tail
    /// curls sideways is judged by where it started, not by the curl.
    public static let dashRecentWindow: TimeInterval = 0.12
    /// Net upward travel from the origin required for flight. UIKit Y grows downward, so
    /// upward travel is `origin.y - last.y`.
    public static let flightMinUp: CGFloat = 26
    /// Upward travel must exceed horizontal travel by this factor.
    public static let flightVerticalDominance: CGFloat = 1.4
    /// Window over which a fast upward flick is measured.
    public static let flightFlickWindow: TimeInterval = 0.08
    /// Minimum upward travel inside the flick window.
    public static let flightFlickMinUp: CGFloat = 16
    /// Minimum upward speed (pt/s) inside the flick window.
    public static let flightFlickMinSpeed: CGFloat = 340
    /// Travel (either axis) past which an unclassified swipe is reported as ambiguous.
    public static let ambiguousMinTravel: CGFloat = 22
    /// Upward travel that marks a pending touch as a possible flight swipe, so a slow swipe-up
    /// does not commit a jump before it reaches the flight threshold.
    public static let flightIntentMinUp: CGFloat = 8
    /// While the swipe-up finger stays down, this much downward travel from its highest point
    /// counts as a swipe down (dive out of flight).
    public static let flightHoldDiveDown: CGFloat = 22
    /// How much further back than a window samples are kept.
    private static let historySlack: TimeInterval = 0.06

    // MARK: - Per-touch state

    private enum Phase {
        /// Touch is down, jump not yet committed, no swipe yet.
        case pending
        /// Jump committed for this touch.
        case jumping
        /// Swipe slide fired; finger still down and below the origin.
        case slideHolding
        /// Swipe up fired; finger still down and steering flight.
        case flightHolding
        /// Swipe fired and nothing more will come from this touch.
        case spent
    }

    private struct TouchState {
        var origin: CGPoint
        var startTime: TimeInterval
        var last: CGPoint
        var phase: Phase
        /// Recent samples, oldest first, trimmed to the longest window plus slack.
        var samples: [TouchSample]
        var reportedAmbiguous = false
        /// Highest (smallest UIKit y) point reached while holding after a swipe up.
        var flightHoldPeakY: CGFloat = 0
        var flightHoldPeakX: CGFloat = 0
    }

    private var touches: [TouchID: TouchState] = [:] // keyed by TouchID

    public init() {}

    /// Touch ids currently holding a committed jump.
    public var jumpingTouchCount: Int {
        touches.values.filter { $0.phase == .jumping }.count
    }

    /// True while any finger is holding a slide.
    public var isSlideHeld: Bool {
        touches.values.contains { $0.phase == .slideHolding }
    }

    /// True while at least one touch is still inside its jump-commit window.
    public var hasPendingJumps: Bool {
        touches.values.contains { $0.phase == .pending }
    }

    /// Timestamp at which the earliest pending touch becomes eligible to commit its jump.
    public var nextPendingCommitTime: TimeInterval? {
        touches.values
            .filter { $0.phase == .pending }
            .map { $0.startTime + Self.jumpCommitDelay }
            .min()
    }

    public var activeTouchCount: Int { touches.count }

    // MARK: - Event feed

    /// Registers a new touch. Never emits a jump immediately; the jump commits after
    /// `jumpCommitDelay` unless the touch classifies as a swipe first.
    public mutating func touchBegan(id: TouchID, location: CGPoint, time: TimeInterval) -> [TouchGestureAction] {
        touches[id] = TouchState(
            origin: location,
            startTime: time,
            last: location,
            phase: .pending,
            samples: [TouchSample(location: location, time: time)]
        )
        return []
    }

    /// Feeds a move. `coalesced` are the intermediate samples UIKit batched into this event
    /// (oldest first, including the final location); pass an empty array if unavailable.
    public mutating func touchMoved(
        id: TouchID,
        location: CGPoint,
        time: TimeInterval,
        coalesced: [TouchSample] = []
    ) -> [TouchGestureAction] {
        guard var state = touches[id] else { return [] }
        var actions: [TouchGestureAction] = []

        let incoming = coalesced.isEmpty ? [TouchSample(location: location, time: time)] : coalesced
        for sample in incoming {
            state.samples.append(sample)
        }
        state.last = location
        trimHistory(&state, now: time)

        switch state.phase {
        case .pending, .jumping:
            if let swipe = classifySwipe(state) {
                if state.phase == .jumping {
                    // A slow swipe that started after the jump committed: release the jump first.
                    actions.append(.jumpReleased(id))
                }
                switch swipe {
                case .slide:
                    actions.append(.slide(id))
                    actions.append(.slideHoldBegan(id))
                    state.phase = .slideHolding
                case .dash:
                    actions.append(.dash(id))
                    state.phase = .spent
                case .flight:
                    actions.append(.flight(id))
                    // Held so the same finger climbs while it stays down. It never queues a jump.
                    actions.append(.flightHoldBegan(id))
                    state.phase = .flightHolding
                    state.flightHoldPeakY = location.y
                    state.flightHoldPeakX = location.x
                }
            } else if state.phase == .pending && time - state.startTime >= Self.jumpCommitDelay && !isRisingTowardFlight(state) {
                // Still not a swipe after the commit window: this is a jump (possibly a held one).
                // A finger travelling upward waits: it may still become a flight swipe.
                actions.append(.jumpPressed(id))
                state.phase = .jumping
            }

        case .flightHolding:
            if location.y < state.flightHoldPeakY {
                state.flightHoldPeakY = location.y
                state.flightHoldPeakX = location.x
            }
            // Pulling back down from the top of the swipe dives, the same as a fresh swipe down.
            let down = location.y - state.flightHoldPeakY
            if down >= Self.flightHoldDiveDown && down >= abs(location.x - state.flightHoldPeakX) * Self.slideVerticalDominance {
                actions.append(.flightHoldEnded(id))
                actions.append(.slide(id))
                actions.append(.slideHoldBegan(id))
                state.phase = .slideHolding
            }

        case .slideHolding:
            // Moving back above the swipe origin ends the hold; nothing else fires.
            if location.y <= state.origin.y {
                actions.append(.slideHoldEnded(id))
                state.phase = .spent
            }

        case .spent:
            break
        }

        touches[id] = state
        return actions
    }

    /// Ends a touch. A tap shorter than the commit delay commits its jump here and releases it
    /// immediately, so quick taps still jump (and a quick second tap still double-jumps).
    public mutating func touchEnded(id: TouchID, time: TimeInterval, cancelled: Bool) -> [TouchGestureAction] {
        guard var state = touches.removeValue(forKey: id) else { return [] }
        var actions: [TouchGestureAction] = []

        switch state.phase {
        case .pending:
            if cancelled {
                break
            }
            // The finger may have lifted before its last movement was delivered as a move.
            if let swipe = classifySwipe(state) {
                switch swipe {
                case .slide: actions.append(.slide(id))
                case .dash: actions.append(.dash(id))
                case .flight: actions.append(.flight(id))
                }
            } else {
                actions.append(.jumpPressed(id))
                actions.append(.jumpReleased(id))
                appendAmbiguousIfNeeded(&state, id: id, into: &actions)
            }

        case .flightHolding:
            actions.append(.flightHoldEnded(id))

        case .jumping:
            actions.append(.jumpReleased(id))
            if !cancelled {
                appendAmbiguousIfNeeded(&state, id: id, into: &actions)
            }

        case .slideHolding:
            actions.append(.slideHoldEnded(id))

        case .spent:
            break
        }
        return actions
    }

    /// Commits the jump for every pending touch older than `jumpCommitDelay`. Call this when no
    /// move events arrive (a still finger), e.g. from a timer scheduled at touch-down or per frame.
    public mutating func commitPendingJumps(now: TimeInterval) -> [TouchGestureAction] {
        var actions: [TouchGestureAction] = []
        for (id, var state) in touches where state.phase == .pending {
            guard now - state.startTime >= Self.jumpCommitDelay else { continue }
            // Classify against the latest position in case a move was dropped.
            if let swipe = classifySwipe(state) {
                switch swipe {
                case .slide:
                    actions.append(.slide(id))
                    actions.append(.slideHoldBegan(id))
                    state.phase = .slideHolding
                case .dash:
                    actions.append(.dash(id))
                    state.phase = .spent
                case .flight:
                    actions.append(.flight(id))
                    actions.append(.flightHoldBegan(id))
                    state.phase = .flightHolding
                    state.flightHoldPeakY = state.last.y
                    state.flightHoldPeakX = state.last.x
                }
            } else if !isRisingTowardFlight(state) {
                actions.append(.jumpPressed(id))
                state.phase = .jumping
            }
            touches[id] = state
        }
        return actions
    }

    /// True while a pending touch is moving up and may still classify as a flight swipe.
    private func isRisingTowardFlight(_ state: TouchState) -> Bool {
        let up = state.origin.y - state.last.y
        let dx = state.last.x - state.origin.x
        return up >= Self.flightIntentMinUp && up >= abs(dx)
    }

    /// Drops every touch and returns the release actions needed to leave gameplay input clean
    /// (used when the run pauses, ends, or the view loses its touches).
    public mutating func cancelAll() -> [TouchGestureAction] {
        var actions: [TouchGestureAction] = []
        for (id, state) in touches {
            switch state.phase {
            case .jumping: actions.append(.jumpReleased(id))
            case .slideHolding: actions.append(.slideHoldEnded(id))
            case .flightHolding: actions.append(.flightHoldEnded(id))
            case .pending, .spent: break
            }
        }
        touches.removeAll()
        return actions
    }

    // MARK: - Classification

    private enum Swipe {
        case slide
        case dash
        case flight
    }

    private func classifySwipe(_ state: TouchState) -> Swipe? {
        let dx = state.last.x - state.origin.x
        let dy = state.last.y - state.origin.y
        // UIKit Y grows downward, so upward travel is negative dy.
        let up = state.origin.y - state.last.y

        // Slide: net downward travel dominates.
        if dy >= Self.slideMinDown && dy >= abs(dx) * Self.slideVerticalDominance {
            return .slide
        }

        // Slide: fast downward flick over the most recent samples, even if net travel is short.
        if let flick = motion(in: state, window: Self.slideFlickWindow),
           flick.dy >= Self.slideFlickMinDown,
           flick.dy >= abs(flick.dx) * Self.slideVerticalDominance,
           flick.duration > 0,
           flick.dy / CGFloat(flick.duration) >= Self.slideFlickMinSpeed {
            return .slide
        }

        // Flight: net upward travel dominates.
        if up >= Self.flightMinUp && up >= abs(dx) * Self.flightVerticalDominance {
            return .flight
        }

        // Flight: fast upward flick over the most recent samples, even if net travel is short.
        if let flick = motion(in: state, window: Self.flightFlickWindow) {
            let flickUp = -flick.dy
            if flickUp >= Self.flightFlickMinUp,
               flickUp >= abs(flick.dx) * Self.flightVerticalDominance,
               flick.duration > 0,
               flickUp / CGFloat(flick.duration) >= Self.flightFlickMinSpeed {
                return .flight
            }
        }

        // Dash: net rightward travel dominates, and the recent motion is rightward too.
        if dx >= Self.dashMinRight && dx >= abs(dy) * Self.dashHorizontalDominance {
            let recent = motion(in: state, window: Self.dashRecentWindow)
            if let recent, recent.dx > 0, recent.dx >= abs(recent.dy) * Self.dashHorizontalDominance {
                return .dash
            }
            // Too few samples to judge recent motion (e.g. a single jump straight to the end point).
            if recent == nil {
                return .dash
            }
        }
        return nil
    }

    private struct Motion {
        var dx: CGFloat
        var dy: CGFloat
        var duration: TimeInterval
    }

    /// Displacement from the oldest sample inside `window` to the newest sample.
    /// Returns nil when fewer than two samples fall inside the window.
    private func motion(in state: TouchState, window: TimeInterval) -> Motion? {
        guard let newest = state.samples.last else { return nil }
        let cutoff = newest.time - window
        guard let oldest = state.samples.first(where: { $0.time >= cutoff }),
              oldest.time < newest.time else { return nil }
        return Motion(
            dx: newest.location.x - oldest.location.x,
            dy: newest.location.y - oldest.location.y,
            duration: newest.time - oldest.time
        )
    }

    private func trimHistory(_ state: inout TouchState, now: TimeInterval) {
        let keep = max(Self.slideFlickWindow, Self.flightFlickWindow, Self.dashRecentWindow) + Self.historySlack
        let cutoff = now - keep
        // Keep one sample older than the cutoff so a window is never left without a start point.
        if let firstInside = state.samples.firstIndex(where: { $0.time >= cutoff }), firstInside > 1 {
            state.samples.removeFirst(firstInside - 1)
        }
    }

    private func appendAmbiguousIfNeeded(
        _ state: inout TouchState,
        id: TouchID,
        into actions: inout [TouchGestureAction]
    ) {
        guard !state.reportedAmbiguous else { return }
        let dx = state.last.x - state.origin.x
        let dy = state.last.y - state.origin.y
        if max(abs(dx), abs(dy)) >= Self.ambiguousMinTravel {
            state.reportedAmbiguous = true
            actions.append(.ambiguousSwipe(id))
        }
    }
}
