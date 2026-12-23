import CoreGraphics
import Foundation

/// The three ways an endless tower can give way. All three crack and sink when the runner
/// comes near; they differ in how long the roof holds and how far it falls.
public enum CollapseStyle: String, CaseIterable, Equatable, Sendable {
    /// Long hold and a limited sink. Early runs teach the jump away.
    case slow
    /// Sinks soon after the approach, so the runner has to leave early.
    case fast
    /// Late runs. Once the runner is off, almost the whole tower drops out of sight.
    case deep
}

/// Endless collapse rules: distance bands, styles, per-roof draws and the guaranteed spacing.
/// Daily runs never read any of this; their collapse keeps the classic contact fall.
enum TowerCollapseRules {
    /// No endless tower gives way before this distance. The opening is the teaching stretch.
    static let earliestMeters = 700
    /// The first collapsing tower must stand before this distance.
    static let firstByMeters = 1_100
    /// Planning point for the first tower, leaving room for a boss, traffic or a crossing in between.
    static let firstDueMeters = 700
    /// Middle band starts here. Flying over or brushing past a tower starts its sink from here on
    /// in the product's distance table; the builder honours fly-overs and grazes at every distance
    /// because the acceptance list asks for all three triggers everywhere.
    static let middleMeters = 1_600
    /// Late band. Towers drop almost completely once the runner has left.
    static let lateMeters = 3_200
    /// Long runs. Pairs of towers appear and some towers have sunk before the runner lands.
    static let longRunMeters = 4_400
    /// After the first tower, the next one is planned this soon and never later than the maximum.
    static let spacingDueMeters = 500
    static let spacingMaxMeters = 760
    /// Before the middle band an extra tower stays at least this far from the last one.
    static let earlyExtraGapMeters = 640

    /// Points the approach starts before a tower's near edge. Under the look-ahead a landscape
    /// phone shows, so a tower only reacts once it is on screen.
    static let approachLead: CGFloat = 420
    /// How far past the far edge a near miss still wakes the tower.
    static let grazeTrail: CGFloat = 48

    // MARK: Bands

    /// Sink a normal crossing sees by the time the runner leaves the lip. The next roof is laid out from it.
    static func crossingSinkRange(meters: Int) -> ClosedRange<CGFloat> {
        if meters < middleMeters { return 24...36 }
        if meters < lateMeters { return 40...70 }
        if meters < longRunMeters { return 64...96 }
        return 80...116
    }

    /// Seconds the cracked roof holds before the big sink, by style.
    static func holdRange(meters: Int, style: CollapseStyle) -> ClosedRange<Double> {
        switch (band(meters), style) {
        case (0, .slow): return 0.34...0.46
        case (0, _): return 0.22...0.30
        case (1, .slow): return 0.24...0.32
        case (1, _): return 0.13...0.20
        case (_, .slow): return 0.12...0.18
        case (_, .fast): return 0.04...0.08
        default: return 0.06...0.11
        }
    }

    /// Seconds the roof takes to reach its crossing sink once the hold is over.
    static func rampRange(style: CollapseStyle) -> ClosedRange<Double> {
        switch style {
        case .slow: return 0.50...0.66
        case .fast: return 0.26...0.36
        case .deep: return 0.34...0.46
        }
    }

    /// Share of the crossing sink the roof reaches during the hold. The roof is visibly giving way
    /// before the big drop, so the cracks and the movement read as one event.
    static let holdSettle: CGFloat = 0.12

    /// Downward speed once the runner is off the roof, or once a late roof has passed its crossing sink.
    static func leaveSpeedRange(meters: Int, style: CollapseStyle) -> ClosedRange<CGFloat> {
        let base: ClosedRange<CGFloat>
        if meters < middleMeters { base = 26...40 }
        else if meters < lateMeters { base = 150...220 }
        else { base = 380...520 }
        switch style {
        case .slow: return (base.lowerBound * 0.85)...(base.upperBound * 0.85)
        case .fast: return base
        case .deep: return (base.lowerBound * 1.2)...(base.upperBound * 1.2)
        }
    }

    /// Speed a late roof keeps while the runner is still standing on it, past the crossing sink.
    static let lateStandSpeed: CGFloat = 170

    /// How far the roof finally drops below its built height.
    /// Early roofs keep sinking slowly but stay in place; middle roofs drop well under the skyline;
    /// late roofs fall past the street and out of the bottom of the screen.
    static func finalDepth(meters: Int, topY: CGFloat, style: CollapseStyle, rng: inout SeededRNG) -> CGFloat {
        if meters < middleMeters { return rng.cgFloat(in: 72...104).rounded() }
        if meters < lateMeters { return rng.cgFloat(in: 170...230).rounded() }
        let extra: ClosedRange<CGFloat> = style == .deep ? 120...200 : 60...140
        // Roof top ends below the bottom edge of the lowest camera framing.
        return (topY + 150 + rng.cgFloat(in: extra)).rounded()
    }

    /// Chance a tower has already sunk part-way by the time the runner arrives. Long runs only.
    static func preSunkChance(meters: Int) -> Double {
        meters >= longRunMeters ? 0.35 : 0
    }

    static func styleWeights(meters: Int) -> [(CollapseStyle, Double)] {
        if meters < middleMeters { return [(.slow, 0.78), (.fast, 0.22)] }
        if meters < lateMeters { return [(.slow, 0.36), (.fast, 0.49), (.deep, 0.15)] }
        if meters < longRunMeters { return [(.slow, 0.14), (.fast, 0.38), (.deep, 0.48)] }
        return [(.slow, 0.08), (.fast, 0.34), (.deep, 0.58)]
    }

    static func band(_ meters: Int) -> Int {
        if meters < middleMeters { return 0 }
        if meters < lateMeters { return 1 }
        return 2
    }

    // MARK: Draws

    /// Independent stream for one tower. Never touches the layout generator.
    static func stream(seed: UInt64, chunkIndex: Int) -> SeededRNG {
        SeededRNG(seed: seed ^ 0xC011_A95E ^ (UInt64(chunkIndex) &* 0x9E37_79B9))
    }

    /// The endless collapse for one tower. `referenceSpeed` is the speed the chunk was laid out for.
    static func makeState(
        meters: Int,
        width: CGFloat,
        topY: CGFloat,
        referenceSpeed: CGFloat,
        previous: CollapseState?,
        rng: inout SeededRNG
    ) -> CollapseState {
        var style = pickStyle(meters: meters, rng: &rng)
        if let previous, previous.style == style, rng.bool(chance: 0.6) {
            // Two towers in a row should not give way the same way when the band offers a choice.
            let others = styleWeights(meters: meters).map(\.0).filter { $0 != style }
            if !others.isEmpty { style = others[rng.int(in: 0...(others.count - 1))] }
        }
        let sinkRange = crossingSinkRange(meters: meters)
        var sink = rng.cgFloat(in: sinkRange).rounded()
        if let previous, abs(previous.plannedSink - sink) < 3 {
            sink = sink + 5 <= sinkRange.upperBound ? sink + 5 : sink - 5
        }
        var hold = rng.double(in: holdRange(meters: meters, style: style))
        if let previous, abs(previous.contactDelay - hold) < 0.015 {
            let range = holdRange(meters: meters, style: style)
            hold = hold + 0.03 <= range.upperBound ? hold + 0.03 : hold - 0.03
        }
        let ramp = rng.double(in: rampRange(style: style))
        let leave = rng.cgFloat(in: leaveSpeedRange(meters: meters, style: style)).rounded()
        let depth = max(finalDepth(meters: meters, topY: topY, style: style, rng: &rng), sink + 24)
        var state = CollapseState(
            fallVelocityY: 0,
            accelerationY: 0,
            maxFallSpeed: -900,
            contactDelay: hold,
            plannedSink: sink
        )
        state.proximityTriggered = true
        state.style = style
        state.rampDuration = ramp
        state.leaveSpeed = leave
        state.finalDepth = depth
        state.crossingSink = sink
        state.referenceSpeed = max(GameConfig.initialVelocityX, referenceSpeed)
        state.standSpeed = meters >= lateMeters ? lateStandSpeed : 0
        if rng.bool(chance: preSunkChance(meters: meters)) {
            // Start the approach early enough that the roof has dropped before the runner lands.
            state.approachLead = preSunkLead(state, width: width)
        }
        // The next roof is laid out from the lip height a normal run leaves from. When the roof is
        // crossed before the ramp ends, that is less than the full crossing sink.
        state.plannedSink = max(4, plannedExitSink(state, width: width).rounded())
        return state
    }

    /// Approach lead that puts the roof `share` of the way through its ramp as the runner reaches the near edge.
    private static func preSunkLead(_ state: CollapseState, width: CGFloat) -> CGFloat {
        let untilSunk = state.contactDelay + state.rampDuration * 0.5
        let lead = CGFloat(untilSunk) * state.referenceSpeed
        // Never start before the tower is on screen.
        return min(approachLead + 120, max(approachLead, lead))
    }

    private static func pickStyle(meters: Int, rng: inout SeededRNG) -> CollapseStyle {
        let weights = styleWeights(meters: meters)
        let total = weights.reduce(0) { $0 + $1.1 }
        var roll = rng.double(in: 0...1) * total
        for (style, weight) in weights {
            if roll < weight { return style }
            roll -= weight
        }
        return weights.last?.0 ?? .slow
    }

    // MARK: Motion

    /// Sink reached `time` seconds after the trigger while the runner is still on the roof.
    static func sink(_ state: CollapseState, at time: Double) -> CGFloat {
        let hold = state.contactDelay
        let settled = state.crossingSink * holdSettle
        if time <= 0 { return 0 }
        if time < hold { return settled * CGFloat(time / max(0.001, hold)) }
        let ramp = max(0.05, state.rampDuration)
        let t = time - hold
        if t < ramp {
            let u = CGFloat(t / ramp)
            // Smooth start and finish so the drop reads as the building giving way, not a jump cut.
            let eased = u * u * (3 - 2 * u)
            return settled + (state.crossingSink - settled) * eased
        }
        return min(state.finalDepth, state.crossingSink + state.standSpeed * CGFloat(t - ramp))
    }

    /// Seconds from the trigger until a runner at `referenceSpeed` reaches the far lip.
    static func normalExitTime(_ state: CollapseState, width: CGFloat) -> Double {
        Double((state.approachLead + width) / max(1, state.referenceSpeed))
    }

    /// The next roof is laid out from this sink: what a normal crossing has reached at the lip.
    static func plannedExitSink(_ state: CollapseState, width: CGFloat) -> CGFloat {
        min(state.plannedSink, sink(state, at: normalExitTime(state, width: width)))
    }

    /// Advances one endless tower by `dt`.
    /// `runnerOnRoof`: the runner is standing on it, so an early roof holds at its crossing sink.
    /// `runnerPast`: the runner has cleared the far edge, so the tower commits to its final depth.
    /// A roof the runner is flying over or brushing past settles at its crossing sink until they are gone.
    static func advance(_ state: inout CollapseState, dt: TimeInterval, runnerOnRoof: Bool, runnerPast: Bool) {
        state.elapsed += dt
        if runnerPast { state.runnerLeft = true }
        if runnerOnRoof { state.runnerVisited = true }
        var depth = max(-state.offsetY, sink(state, at: state.elapsed))
        let rampDone = state.elapsed >= state.contactDelay + state.rampDuration
        if state.runnerLeft {
            // Once the runner is gone the tower drops at its leave speed, whatever stage it was in.
            let gone = max(0, state.elapsed - state.contactDelay)
            let dropped = state.crossingSink * holdSettle + state.leaveSpeed * CGFloat(gone)
            depth = max(depth, min(state.finalDepth, dropped))
        } else if rampDone, depth >= state.crossingSink - 0.01 {
            if runnerOnRoof {
                // Early and middle roofs stop at the crossing sink while someone stands on them.
                depth = max(depth, min(state.finalDepth, -state.offsetY + state.standSpeed * CGFloat(dt)))
            } else if state.standSpeed > 0 {
                // A late roof keeps dropping even with nobody on it.
                depth = max(depth, min(state.finalDepth, -state.offsetY + state.standSpeed * CGFloat(dt)))
            }
        }
        depth = min(max(depth, -state.offsetY), state.finalDepth)
        state.fallVelocityY = dt > 0 ? -(depth + state.offsetY) / CGFloat(dt) : 0
        state.offsetY = -depth
    }

    /// True once the roof has reached its final depth and the runner is gone.
    static func isSpent(_ state: CollapseState) -> Bool {
        state.runnerLeft && -state.offsetY >= state.finalDepth - 0.5
    }

    /// How far the cracks have opened, 0 before the trigger and 1 once the roof is sinking hard.
    static func crackOpening(_ state: CollapseState) -> CGFloat {
        guard state.triggered else { return 0 }
        let span = max(0.05, state.contactDelay + state.rampDuration * 0.5)
        return min(1, 0.35 + 0.65 * CGFloat(state.elapsed / span))
    }

    /// The runner is close enough to wake this tower: on it, over it, or brushing past either edge.
    /// Vertically the band covers a jump arc above the roof and a fall down its side, but not a body
    /// that has already dropped into the street.
    static func runnerIsNear(_ state: CollapseState, roof: CGRect, runner: CGPoint) -> Bool {
        guard runner.x >= roof.minX - state.approachLead, runner.x <= roof.maxX + grazeTrail else { return false }
        return runner.y >= roof.maxY - 190 && runner.y <= roof.maxY + 300
    }
}
