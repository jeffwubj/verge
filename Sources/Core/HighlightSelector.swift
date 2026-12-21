import Foundation

// MARK: - Highlight Event Log

/// Why the run ended, mirrored from `DeathReason` without importing gameplay code
/// into the pure selector.
public enum HighlightDeathCause: String, Equatable, Sendable {
    case wall
    case fall
    case bomb
}

/// One gameplay moment worth remembering for the post-run highlight clip.
/// All times are seconds on the paused-adjusted recording clock, so they line up
/// with the recorded video.
public enum HighlightEventKind: Equatable, Sendable {
    case jump(isDouble: Bool, isPerfect: Bool)
    case landed(hard: Bool)
    case stumbled
    case slideStarted
    case slideEnded
    case dashStarted
    case smashedObstacle
    case flightStarted
    case flightEnded
    case flightWallBump
    case outfitShed(stage: Int)
    case shieldSaved
    case districtChanged
    /// A distance mark the milestone banner celebrated (500, 1000, … metres).
    case milestone(meters: Int)
    /// The run passed the player's previous best distance.
    case newRecord
    case died(cause: HighlightDeathCause)
}

/// A timestamped highlight event.
public struct HighlightEvent: Equatable, Sendable {
    public var time: TimeInterval
    public var kind: HighlightEventKind

    public init(time: TimeInterval, kind: HighlightEventKind) {
        self.time = time
        self.kind = kind
    }
}

// MARK: - Detected Combos & Moments

/// What kind of combination of moves a combo describes. Used for scoring and debugging.
public enum HighlightComboKind: String, Equatable, Sendable {
    case slideJump
    case aerialDive
    case dashSmash
    case flight
    case perfectChain
    case recovery
    case shieldSave
    case shedMove
}

/// A sequence of skilled moves close together in time.
public struct HighlightCombo: Equatable, Sendable {
    public var kind: HighlightComboKind
    /// Time of the first move.
    public var start: TimeInterval
    /// Time of the landing or recovery that closes the combo.
    public var end: TimeInterval
    public var score: Double
}

/// What kind of single highlight moment was detected.
public enum HighlightMomentKind: String, Equatable, Sendable {
    case death
    case newRecord
    case milestone
    case district
    case outfitShed
}

/// A single point-in-time highlight (death, record, milestone, district change, outfit shed).
public struct HighlightMoment: Equatable, Sendable {
    public var kind: HighlightMomentKind
    public var time: TimeInterval
    public var score: Double
}

/// The clip to export: a time range on the paused-adjusted recording clock.
public struct HighlightSelection: Equatable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval
    /// The chosen window ends on the death and shows the result card.
    public var endsOnDeath: Bool
    /// Total score of the combos and moments fully inside the window.
    public var score: Double

    public var duration: TimeInterval { max(0, end - start) }

    public init(start: TimeInterval, end: TimeInterval, endsOnDeath: Bool, score: Double) {
        self.start = start
        self.end = end
        self.endsOnDeath = endsOnDeath
        self.score = score
    }
}

// MARK: - Selector

/// Picks the 12–18 second highlight of a run from its event log.
///
/// Pure and deterministic: no AVFoundation, no clocks. The rules, in order:
/// 1. Detect combos (slide→jump, double jump→dive, dash smashes, flight, perfect-jump
///    chains, stumble recoveries, shield saves, moves right after an outfit shed).
/// 2. Detect moments (death, new record, distance milestones, district changes, outfit sheds).
/// 3. Score every candidate window by the combos and moments fully inside it. Prefer the
///    window that ends on the death and shows the result card when its score is close to
///    the best window; otherwise take the best combo and end it on a natural beat.
/// 3b. Never cut a combo: extend the start to the lead-in and the end to the recovery.
/// 4. Runs without notable events fall back to the whole run or the last seconds.
/// 5. Clamp to the recorded range.
public enum HighlightSelector {
    /// Tunable windows and weights. Defaults were chosen so a varied combo always
    /// outscores isolated skilled moves spread across the same span.
    public struct Configuration: Equatable, Sendable {
        public var minClipDuration: TimeInterval = 12
        public var maxClipDuration: TimeInterval = 18
        /// Seconds shown before the first move of a combo.
        public var leadIn: TimeInterval = 1.8
        /// Longest a flight combo may stretch the clip beyond `maxClipDuration`.
        public var maxExtendedDuration: TimeInterval = 24
        /// The death window wins when its score is at least this fraction of the best window's.
        public var deathPreferenceRatio: Double = 0.85
        /// Moves closer than this can belong to one combo.
        public var comboGap: TimeInterval = 1.3
        public var perfectChainWindow: TimeInterval = 2.6
        public var dashSmashWindow: TimeInterval = 1.4
        public var diveWindow: TimeInterval = 1.4
        public var recoveryWindow: TimeInterval = 1.2
        public var shedMoveWindow: TimeInterval = 1.6
        /// Longest a flight is assumed to last when no landing was logged.
        public var maxFlightDuration: TimeInterval = 9
        /// A stumble, shield save or wall bump this close before death counts as a near miss.
        public var nearMissWindow: TimeInterval = 2.5
        /// Tail kept after a mid-run combo's recovery so the clip ends on a natural beat.
        public var endingTail: TimeInterval = 0.9
        /// Milestones below this distance score too little to anchor a clip on their own.
        public var notableMilestoneMeters: Int = 1000
        public var milestoneScorePerStep: Double = 1.0
        public var maxMilestoneScore: Double = 4.0

        public init() {}
    }

    /// One scored item with the span that must stay whole inside a clip.
    struct Item {
        /// Earliest time the clip may start and still show the lead-in.
        var leadStart: TimeInterval
        /// Time the item needs the clip to run until.
        var tailEnd: TimeInterval
        var score: Double
    }

    // MARK: Public API

    /// Chooses the clip for a finished run.
    /// - Parameters:
    ///   - events: the run's highlight events, any order.
    ///   - runDuration: seconds of recorded video (paused time already removed).
    ///   - deathTime: when the runner died, on the same clock; `nil` when unknown.
    ///   - resultCardTime: when the result card appeared; `nil` defaults to just after the death.
    ///   - recordedRange: the playable range of the recording; `nil` means `0...runDuration`.
    public static func select(
        events: [HighlightEvent],
        runDuration: TimeInterval,
        deathTime: TimeInterval?,
        resultCardTime: TimeInterval? = nil,
        recordedRange: ClosedRange<TimeInterval>? = nil,
        configuration: Configuration = Configuration()
    ) -> HighlightSelection {
        let config = configuration
        let sorted = events.sorted { $0.time < $1.time }
        let rangeStart = max(0, recordedRange?.lowerBound ?? 0)
        var rangeEnd = recordedRange?.upperBound ?? runDuration
        rangeEnd = max(rangeStart, min(rangeEnd, max(runDuration, rangeStart)))
        let recordedLength = rangeEnd - rangeStart

        let resolvedDeath = deathTime ?? sorted.last(where: { if case .died = $0.kind { return true } else { return false } })?.time
        let death = resolvedDeath.map { min(max($0, rangeStart), rangeEnd) }
        let cardTime = resultCardTime.map { min(max($0, rangeStart), rangeEnd) }
            ?? death.map { min(rangeEnd, $0 + 0.6) }

        // Short runs: the whole recording is the clip.
        if recordedLength <= config.minClipDuration {
            return HighlightSelection(start: rangeStart, end: rangeEnd, endsOnDeath: death != nil, score: 0)
        }

        let combos = detectCombos(events: sorted, deathTime: death, configuration: config)
        let moments = detectMoments(events: sorted, combos: combos, deathTime: death, configuration: config)

        // Nothing notable: show the ending, or the whole short-ish run.
        let notableCombo = combos.contains { $0.score >= 3 }
        let notableMoment = moments.contains { $0.kind != .death && $0.kind != .outfitShed || $0.kind == .outfitShed }
        if !notableCombo && !notableMoment && death == nil {
            let start = max(rangeStart, rangeEnd - config.maxClipDuration)
            return HighlightSelection(start: start, end: rangeEnd, endsOnDeath: false, score: 0)
        }
        if !notableCombo && moments.allSatisfy({ $0.kind == .death }) {
            // Only the death: the whole run when it fits, otherwise the last seconds up to the card.
            if recordedLength <= config.maxClipDuration {
                return HighlightSelection(start: rangeStart, end: rangeEnd, endsOnDeath: death != nil, score: 0)
            }
            let start = max(rangeStart, rangeEnd - 15)
            return HighlightSelection(start: start, end: rangeEnd, endsOnDeath: death != nil, score: 0)
        }

        let items = scoredItems(combos: combos, moments: moments, config: config)

        // Candidate windows anchored on every combo and moment, plus the death ending.
        var candidates: [HighlightSelection] = []
        for combo in combos {
            candidates.append(midRunWindow(anchorStart: combo.start, anchorEnd: combo.end, items: items, combos: combos,
                                           rangeStart: rangeStart, rangeEnd: rangeEnd, config: config))
        }
        for moment in moments where moment.kind != .death {
            candidates.append(midRunWindow(anchorStart: moment.time, anchorEnd: moment.time, items: items, combos: combos,
                                           rangeStart: rangeStart, rangeEnd: rangeEnd, config: config))
        }
        let best = candidates.max { lhs, rhs in
            lhs.score != rhs.score ? lhs.score < rhs.score : lhs.end < rhs.end
        }

        if let death {
            let deathWindow = deathEndingWindow(death: death, cardTime: cardTime ?? death, items: items, combos: combos,
                                                rangeStart: rangeStart, rangeEnd: rangeEnd, config: config)
            guard let best else { return deathWindow }
            // Strongly prefer the ending: viewers want to see how the run finished.
            if deathWindow.score + 0.0001 >= best.score * config.deathPreferenceRatio {
                return deathWindow
            }
            return best
        }

        if let best { return best }
        let start = max(rangeStart, rangeEnd - 15)
        return HighlightSelection(start: start, end: rangeEnd, endsOnDeath: false, score: 0)
    }

    /// Combos found in the event log, in time order.
    public static func detectCombos(
        events: [HighlightEvent],
        deathTime: TimeInterval?,
        configuration: Configuration = Configuration()
    ) -> [HighlightCombo] {
        let config = configuration
        let events = events.sorted { $0.time < $1.time }
        var combos: [HighlightCombo] = []

        func isJump(_ kind: HighlightEventKind) -> Bool {
            if case .jump = kind { return true }
            return false
        }
        /// First landing or death at or after `time`; falls back to a short tail.
        func recoveryEnd(after time: TimeInterval, limit: TimeInterval) -> TimeInterval {
            for event in events where event.time >= time && event.time <= time + limit {
                if case .landed = event.kind { return event.time }
                if case .died = event.kind { return event.time }
            }
            return min(time + limit, deathTime ?? .infinity)
        }

        for (index, event) in events.enumerated() {
            let later = events[(index + 1)...]

            switch event.kind {
            case .slideStarted:
                // Slide then jump: the classic duck-under-then-leap off a roof edge.
                if let jump = later.first(where: { isJump($0.kind) && $0.time - event.time <= config.comboGap }) {
                    let slideEnd = later.first { if case .slideEnded = $0.kind { return true } else { return false } }?.time
                    // The jump must come out of the slide, not seconds of running later.
                    if slideEnd == nil || jump.time <= (slideEnd ?? 0) + 0.6 {
                        var score = 4.0
                        var variety = 1
                        if case .jump(let isDouble, let isPerfect) = jump.kind {
                            if isPerfect { score += 2 }
                            if isDouble { score += 1.5; variety += 1 }
                        }
                        let end = recoveryEnd(after: jump.time, limit: 1.6)
                        if events.contains(where: { $0.time > jump.time && $0.time <= end && isJump($0.kind) }) {
                            score += 1.5
                            variety += 1
                        }
                        combos.append(HighlightCombo(kind: .slideJump, start: event.time, end: end, score: score + Double(variety - 1)))
                    }
                }

            case .jump(let isDouble, let isPerfect):
                // Perfect jump chain: count consecutive perfect jumps, each within the window of the previous.
                if isPerfect {
                    let earlierPerfect = events[..<index].last { candidate in
                        if case .jump(_, let perfect) = candidate.kind { return perfect }
                        return false
                    }
                    let startsChain = earlierPerfect.map { event.time - $0.time > config.perfectChainWindow } ?? true
                    if startsChain {
                        var count = 1
                        var lastTime = event.time
                        for candidate in later {
                            guard case .jump(_, let perfect) = candidate.kind, perfect else { continue }
                            if candidate.time - lastTime <= config.perfectChainWindow {
                                count += 1
                                lastTime = candidate.time
                            } else {
                                break
                            }
                        }
                        if count >= 2 {
                            let end = recoveryEnd(after: lastTime, limit: 1.6)
                            combos.append(HighlightCombo(kind: .perfectChain, start: event.time, end: end,
                                                         score: 3.0 + 2.0 * Double(count) + (count >= 3 ? 1.0 : 0)))
                        }
                    }
                }
                // Double jump then dive/slide.
                if isDouble,
                   let dive = later.first(where: { $0.kind == .slideStarted && $0.time - event.time <= config.diveWindow }) {
                    let end = recoveryEnd(after: dive.time, limit: 1.6)
                    combos.append(HighlightCombo(kind: .aerialDive, start: event.time, end: end, score: 5.0))
                }

            case .dashStarted:
                let smashes = later.filter { $0.kind == .smashedObstacle && $0.time - event.time <= config.dashSmashWindow }
                if !smashes.isEmpty {
                    let last = smashes.last!.time
                    let score = 4.0 + 1.5 * Double(smashes.count) + (smashes.count >= 2 ? 1.0 : 0)
                    combos.append(HighlightCombo(kind: .dashSmash, start: event.time, end: last + 0.4, score: score))
                }

            case .flightStarted:
                let landing = later.first { candidate in
                    guard candidate.time - event.time <= config.maxFlightDuration else { return false }
                    switch candidate.kind {
                    case .flightEnded, .landed, .died: return true
                    default: return false
                    }
                }
                let end = landing?.time ?? min(event.time + config.maxFlightDuration, deathTime ?? event.time + config.maxFlightDuration)
                let bumps = later.filter { $0.kind == .flightWallBump && $0.time <= end }.count
                let dive = later.contains { $0.kind == .slideStarted && $0.time >= end && $0.time - end <= 0.8 }
                var score = 6.0 + 0.8 * Double(min(bumps, 3))
                if dive { score += 1.0 }
                combos.append(HighlightCombo(kind: .flight, start: event.time, end: end, score: score))

            case .stumbled:
                // Stumble followed by a recovery move before the stumble animation ends.
                if let move = later.first(where: { candidate in
                    guard candidate.time - event.time <= config.recoveryWindow else { return false }
                    switch candidate.kind {
                    case .jump, .slideStarted, .dashStarted, .flightStarted: return true
                    default: return false
                    }
                }) {
                    var score = 4.0
                    if case .jump(_, let perfect) = move.kind, perfect { score += 2 }
                    if move.kind == .dashStarted || move.kind == .flightStarted { score += 1 }
                    // Died right after stumbling: not a recovery.
                    let diedFirst = later.contains { candidate in
                        if case .died = candidate.kind { return candidate.time <= move.time }
                        return false
                    }
                    if !diedFirst {
                        let end = recoveryEnd(after: move.time, limit: 1.4)
                        combos.append(HighlightCombo(kind: .recovery, start: event.time, end: end, score: score))
                    }
                }

            case .shieldSaved:
                let end = recoveryEnd(after: event.time, limit: 1.2)
                combos.append(HighlightCombo(kind: .shieldSave, start: max(0, event.time - 0.6), end: end, score: 7.0))

            case .outfitShed:
                // A skilled move right after shedding reads as "lighter and faster".
                if let move = later.first(where: { candidate in
                    guard candidate.time - event.time <= config.shedMoveWindow else { return false }
                    switch candidate.kind {
                    case .jump(let isDouble, let perfect): return perfect || isDouble
                    case .slideStarted, .dashStarted, .flightStarted, .smashedObstacle: return true
                    default: return false
                    }
                }) {
                    let end = recoveryEnd(after: move.time, limit: 1.4)
                    combos.append(HighlightCombo(kind: .shedMove, start: event.time, end: end, score: 4.0))
                }

            default:
                break
            }
        }
        return combos.sorted { $0.start < $1.start }
    }

    /// Moments found in the event log, in time order.
    public static func detectMoments(
        events: [HighlightEvent],
        combos: [HighlightCombo],
        deathTime: TimeInterval?,
        configuration: Configuration = Configuration()
    ) -> [HighlightMoment] {
        let config = configuration
        let events = events.sorted { $0.time < $1.time }
        var moments: [HighlightMoment] = []
        for event in events {
            switch event.kind {
            case .milestone(let meters):
                let steps = Double(max(1, meters / 500))
                moments.append(HighlightMoment(kind: .milestone, time: event.time,
                                               score: min(config.maxMilestoneScore, steps * config.milestoneScorePerStep)))
            case .newRecord:
                moments.append(HighlightMoment(kind: .newRecord, time: event.time, score: 5.0))
            case .districtChanged:
                moments.append(HighlightMoment(kind: .district, time: event.time, score: 2.5))
            case .outfitShed:
                moments.append(HighlightMoment(kind: .outfitShed, time: event.time, score: 1.5))
            default:
                break
            }
        }
        if let deathTime {
            var score = 3.0
            let nearMiss = events.contains { event in
                guard event.time <= deathTime, deathTime - event.time <= config.nearMissWindow else { return false }
                switch event.kind {
                case .stumbled, .shieldSaved, .flightWallBump: return true
                case .landed(let hard): return hard
                default: return false
                }
            }
            if nearMiss { score += 2.0 }
            if combos.contains(where: { deathTime - $0.end <= 3.0 && $0.end <= deathTime + 0.01 }) { score += 2.5 }
            moments.append(HighlightMoment(kind: .death, time: deathTime, score: score))
        }
        return moments.sorted { $0.time < $1.time }
    }

    // MARK: Window Building

    private static func scoredItems(combos: [HighlightCombo], moments: [HighlightMoment], config: Configuration) -> [Item] {
        var items = combos.map { Item(leadStart: $0.start - config.leadIn, tailEnd: $0.end, score: $0.score) }
        for moment in moments where moment.kind != .death {
            // Moments need a little context before and the banner after.
            items.append(Item(leadStart: moment.time - 1.0, tailEnd: moment.time + 1.2, score: moment.score))
        }
        if let death = moments.first(where: { $0.kind == .death }) {
            items.append(Item(leadStart: death.time - 1.0, tailEnd: death.time, score: death.score))
        }
        return items
    }

    /// Score of the items a window shows whole. A combo counts when its moves are inside
    /// even if part of the lead-in is missing.
    private static func score(window start: TimeInterval, _ end: TimeInterval, items: [Item], config: Configuration) -> Double {
        items.reduce(0) { total, item in
            let itemStart = item.leadStart + config.leadIn - 0.35
            let inside = itemStart >= start - 0.001 && item.tailEnd <= end + 0.001
            return inside ? total + item.score : total
        }
    }

    /// Extends a window so no combo is cut: starts move back to the lead-in, ends move
    /// forward to the recovery. Returns nil when that cannot fit within the limits.
    private static func repair(
        start: TimeInterval,
        end: TimeInterval,
        combos: [HighlightCombo],
        rangeStart: TimeInterval,
        rangeEnd: TimeInterval,
        maxDuration: TimeInterval,
        pinEnd: Bool,
        config: Configuration
    ) -> (start: TimeInterval, end: TimeInterval)? {
        var s = start
        var e = end
        for _ in 0..<8 {
            var changed = false
            for combo in combos {
                let overlaps = combo.end > s + 0.001 && combo.start < e - 0.001
                guard overlaps else { continue }
                let leadStart = max(rangeStart, combo.start - config.leadIn)
                if combo.start < s + config.leadIn - 0.001 && leadStart < s - 0.001 {
                    if pinEnd {
                        s = leadStart
                    } else {
                        // Keep the end: shift the whole window back.
                        let shift = s - leadStart
                        s -= shift
                        e = max(s, e - shift)
                    }
                    changed = true
                }
                if combo.end > e + 0.001 {
                    if pinEnd { return nil }
                    e = min(rangeEnd, combo.end + config.endingTail)
                    changed = true
                }
            }
            if e - s > maxDuration + 0.001 {
                if pinEnd {
                    s = e - maxDuration
                    changed = true
                } else {
                    return nil
                }
            }
            if !changed { break }
        }
        s = max(rangeStart, s)
        e = min(rangeEnd, e)
        // A final pass: after clamping, is any combo still cut?
        for combo in combos {
            let overlaps = combo.end > s + 0.001 && combo.start < e - 0.001
            if overlaps && (combo.start < s - 0.001 || combo.end > e + 0.001) {
                return nil
            }
        }
        return (s, e)
    }

    /// Window around a mid-run anchor that ends on a natural beat after the anchor.
    private static func midRunWindow(
        anchorStart: TimeInterval,
        anchorEnd: TimeInterval,
        items: [Item],
        combos: [HighlightCombo],
        rangeStart: TimeInterval,
        rangeEnd: TimeInterval,
        config: Configuration
    ) -> HighlightSelection {
        let span = anchorEnd - anchorStart
        let wanted = span + config.leadIn + config.endingTail
        // Try the tightest clip first and grow toward the maximum while that adds highlights.
        var durations: [TimeInterval] = []
        var d = max(config.minClipDuration, wanted)
        while d < config.maxClipDuration {
            durations.append(d)
            d += 1.5
        }
        durations.append(max(config.maxClipDuration, min(config.maxExtendedDuration, wanted)))
        if wanted > config.maxClipDuration { durations = [min(config.maxExtendedDuration, wanted)] }

        var best: HighlightSelection?
        for duration in durations {
            // Anchor near the end of the clip, on its natural beat, then slide earlier if that shows more.
            let baseStart = anchorEnd + config.endingTail - duration
            for shift in stride(from: 0.0, through: 4.5, by: 0.5) {
                var s = baseStart - shift
                var e = s + duration
                if e > rangeEnd { s -= e - rangeEnd; e = rangeEnd }
                if s < rangeStart { e += rangeStart - s; s = rangeStart }
                e = min(rangeEnd, e)
                guard let fixed = repair(start: s, end: e, combos: combos, rangeStart: rangeStart, rangeEnd: rangeEnd,
                                         maxDuration: max(duration, config.maxClipDuration), pinEnd: false, config: config) else { continue }
                // The anchor itself must stay whole inside the window.
                guard anchorStart >= fixed.start - 0.001, anchorEnd <= fixed.end + 0.001 else { continue }
                let value = score(window: fixed.start, fixed.end, items: items, config: config)
                let candidate = HighlightSelection(start: fixed.start, end: fixed.end, endsOnDeath: false, score: value)
                if let current = best {
                    // More score wins; on a tie the shorter clip keeps the pacing tight.
                    if value > current.score + 0.0001 || (abs(value - current.score) <= 0.0001 && candidate.duration < current.duration - 0.001) {
                        best = candidate
                    }
                } else {
                    best = candidate
                }
            }
        }
        if let best { return best }
        // Nothing fit cleanly (anchor at the very edge): clamp and accept.
        let s = max(rangeStart, min(anchorStart - config.leadIn, rangeEnd - config.minClipDuration))
        let e = min(rangeEnd, max(anchorEnd + config.endingTail, s + config.minClipDuration))
        return HighlightSelection(start: s, end: e, endsOnDeath: false, score: score(window: s, e, items: items, config: config))
    }

    /// Window ending at the end of the recording (result card visible), extended so the
    /// combo that led into the death is shown whole.
    private static func deathEndingWindow(
        death: TimeInterval,
        cardTime: TimeInterval,
        items: [Item],
        combos: [HighlightCombo],
        rangeStart: TimeInterval,
        rangeEnd: TimeInterval,
        config: Configuration
    ) -> HighlightSelection {
        let end = rangeEnd
        var bestSelection: HighlightSelection?
        for duration in [config.maxClipDuration, 16.5, 15.0, 13.5, config.minClipDuration] {
            let start = max(rangeStart, end - duration)
            guard let fixed = repair(start: start, end: end, combos: combos, rangeStart: rangeStart, rangeEnd: rangeEnd,
                                     maxDuration: config.maxExtendedDuration, pinEnd: true, config: config) else { continue }
            guard fixed.end - fixed.start >= min(config.minClipDuration, end - rangeStart) - 0.001 else { continue }
            let value = score(window: fixed.start, fixed.end, items: items, config: config)
            let selection = HighlightSelection(start: fixed.start, end: fixed.end, endsOnDeath: true, score: value)
            if let current = bestSelection {
                // Prefer more score; on a tie prefer the shorter, tighter clip.
                if value > current.score + 0.0001 {
                    bestSelection = selection
                }
            } else {
                bestSelection = selection
            }
        }
        if let bestSelection { return bestSelection }
        let start = max(rangeStart, end - config.maxClipDuration)
        return HighlightSelection(start: start, end: end, endsOnDeath: true, score: score(window: start, end, items: items, config: config))
    }
}
