import CoreGraphics
import Foundation

/// One crane deck that can carry an optional charge rail, described only by the geometry the
/// rules need. `LevelBuilder` gives a crane chunk one solid slab whose top is `deckTopY`.
public struct CraneRailDeck: Equatable, Sendable {
    /// Stable for the life of a run; `SequenceChunk.index` is unique within a generated level.
    public let id: Int
    public let deckMinX: CGFloat
    public let deckMaxX: CGFloat
    public let deckTopY: CGFloat

    public init(id: Int, deckMinX: CGFloat, deckMaxX: CGFloat, deckTopY: CGFloat) {
        self.id = id
        self.deckMinX = deckMinX
        self.deckMaxX = deckMaxX
        self.deckTopY = deckTopY
    }

    public var width: CGFloat { deckMaxX - deckMinX }
}

/// The marked stretch of a deck top. Charge is earned only by sliding across all of it.
public struct CraneRailSpan: Equatable, Sendable {
    public let startX: CGFloat
    public let endX: CGFloat
    public let deckTopY: CGFloat

    public init(startX: CGFloat, endX: CGFloat, deckTopY: CGFloat) {
        self.startX = startX
        self.endX = endX
        self.deckTopY = deckTopY
    }

    public var length: CGFloat { endX - startX }
}

/// Per-deck outcome. Every state except `armed` and `charging` is final for the run, which is
/// what stops a deck from paying twice.
public enum CraneRailState: Equatable, Sendable {
    /// Marked and not yet reached.
    case armed
    /// The runner entered the rail sliding and is still sliding on it.
    case charging
    /// Slid across the whole rail and was paid.
    case charged
    /// Slid across the whole rail after the run's charge budget was spent.
    case capped
    /// Reached the rail without a grounded slide that began at its start.
    case missed
    /// A slide began on the rail but ended, left the deck, or was interrupted before the end.
    case broken
    /// Withdrawn before the runner reached it (daily mode, or the deck was culled).
    case withdrawn

    public var isResolved: Bool {
        switch self {
        case .armed, .charging: return false
        default: return true
        }
    }
}

/// The runner as the rail rules see it, sampled once per rendered frame after physics.
public struct CraneRailRunnerSample: Equatable, Sendable {
    public var feetX: CGFloat
    public var feetY: CGFloat
    public var isOnFloor: Bool
    public var isSliding: Bool
    public var isDashing: Bool
    public var isFlying: Bool
    public var isDead: Bool
    /// Another set piece (the last-train tickets) currently owns the runner's attention.
    public var attentionBusy: Bool

    public init(
        feetX: CGFloat,
        feetY: CGFloat,
        isOnFloor: Bool,
        isSliding: Bool,
        isDashing: Bool,
        isFlying: Bool,
        isDead: Bool,
        attentionBusy: Bool = false
    ) {
        self.feetX = feetX
        self.feetY = feetY
        self.isOnFloor = isOnFloor
        self.isSliding = isSliding
        self.isDashing = isDashing
        self.isFlying = isFlying
        self.isDead = isDead
        self.attentionBusy = attentionBusy
    }
}

/// What changed on one deck this frame. The scene turns these into visuals, energy and sound.
public enum CraneRailEvent: Equatable, Sendable {
    case chargeBegan(deckID: Int)
    /// The slide covered the rail. `energy` is already clamped to the run budget; 0 means the
    /// budget was spent and the rail resolved as `capped`.
    case charged(deckID: Int, energy: Double)
    case missed(deckID: Int)
    case broken(deckID: Int)
    case withdrawn(deckID: Int)
    /// The deck's chunk was culled or the level was rebuilt; drop its visuals.
    case retired(deckID: Int)
}

/// Pure contact, timing and reward rules for slide-to-charge crane rails.
///
/// Nothing here launches, speeds up or redirects the runner: the rules only decide whether a
/// grounded slide covered a marked rail, and how much bounded energy that earns.
public enum CraneChargeRailRules {
    /// Normalized surge energy for one completed rail. Below a clean beam slide (0.18) and a
    /// perfect edge jump (0.28); four rails make one dash.
    public static let chargeEnergy: Double = 0.125
    /// Most energy rails may add in one run, so a long run cannot farm them into free flight.
    public static let runEnergyBudget: Double = 0.5
    /// Shortest generated crane deck (`tile * 24`, snapped to the 64pt grid).
    public static let minimumDeckWidth: CGFloat = 384

    /// Slowest pace a run travels at: the opening speed scaled by the lowest city/theme factor.
    /// The runner only speeds up from here, so a rail sized for this pace is coverable later.
    public static let slowestRunSpeed: CGFloat =
        GameConfig.initialVelocityX * CGFloat(RunModifiers.speedScaleRange.lowerBound)

    /// Longest rail a single unheld slide covers at the slowest pace, with a small margin so a
    /// slide started a few points early still reaches the end without holding.
    public static var maximumRailLength: CGFloat {
        slowestRunSpeed * CGFloat(GameConfig.slideDuration) * 0.9
    }

    /// Clear deck before the rail: room to land the jump from the previous roof and settle.
    public static let leadInLength: CGFloat = 128
    /// Clear deck after the rail so the charge resolves before the takeoff edge.
    public static let exitLength: CGFloat = 128

    /// Feet this far above or below the deck top still count as standing on it. The next roof
    /// is at least one 16pt tile away, so this never matches a neighbouring surface.
    public static let deckContactTolerance: CGFloat = 6
    /// How far past the rail start a slide may begin and still count as "from the start".
    /// Covers one frame of travel between the slide starting and the next sample. The fastest
    /// frame moves the runner well under this (max speed 1000 at 1/30 s is ~33pt, and the
    /// opening pace is far slower), so the grace never lets a late slide sneak in.
    public static let entryGrace: CGFloat = 40

    /// Daily challenges keep their existing rules; rails are an endless-mode option.
    public static func isEnabled(for mode: RunMode) -> Bool {
        !mode.isDaily
    }

    public static func span(for deck: CraneRailDeck) -> CraneRailSpan? {
        guard deck.width >= minimumDeckWidth else { return nil }
        let available = deck.width - leadInLength - exitLength
        let length = min(maximumRailLength, available)
        guard length >= 48 else { return nil }
        // Centre the rail in the deck so every crane reads the same way.
        let start = deck.deckMinX + (deck.width - length) * 0.5
        return CraneRailSpan(startX: start, endX: start + length, deckTopY: deck.deckTopY)
    }

    /// True only when the runner's feet rest on this deck's top surface. A body passing above
    /// the deck (jump, flight) or standing on a neighbouring roof never qualifies.
    public static func feetOnDeck(_ sample: CraneRailRunnerSample, deck: CraneRailDeck) -> Bool {
        guard sample.isOnFloor else { return false }
        guard abs(sample.feetY - deck.deckTopY) <= deckContactTolerance else { return false }
        return sample.feetX >= deck.deckMinX - deckContactTolerance &&
            sample.feetX <= deck.deckMaxX + deckContactTolerance
    }

    /// A grounded slide on the deck that is not a dash, flight or death frame.
    public static func isChargePose(_ sample: CraneRailRunnerSample, deck: CraneRailDeck) -> Bool {
        sample.isSliding && !sample.isDashing && !sample.isFlying && !sample.isDead &&
            feetOnDeck(sample, deck: deck)
    }
}

/// Tracks every marked crane deck in the current run and pays each one at most once.
public struct CraneChargeRailTracker: Sendable {
    private struct Entry: Sendable {
        var deck: CraneRailDeck
        var span: CraneRailSpan
        var state: CraneRailState
    }

    private var entries: [Int: Entry] = [:]
    private var previous: CraneRailRunnerSample?
    public private(set) var energyGranted: Double = 0
    public private(set) var chargedCount = 0

    public init() {}

    public var remainingBudget: Double {
        max(0, CraneChargeRailRules.runEnergyBudget - energyGranted)
    }

    public func state(of deckID: Int) -> CraneRailState? {
        entries[deckID]?.state
    }

    public func span(of deckID: Int) -> CraneRailSpan? {
        entries[deckID]?.span
    }

    public var trackedDeckIDs: Set<Int> { Set(entries.keys) }

    /// Clears every deck and the run budget. Call on run start, restart and return to menu.
    public mutating func reset() {
        entries.removeAll()
        previous = nil
        energyGranted = 0
        chargedCount = 0
    }

    /// Registers newly generated crane decks and retires decks whose chunks were culled.
    /// Returns decks newly marked this call, and IDs whose visuals can be dropped.
    public mutating func sync(decks: [CraneRailDeck], enabled: Bool) -> (marked: [Int], retired: [Int]) {
        var marked: [Int] = []
        var retired: [Int] = []
        let live = Set(decks.map(\.id))
        for id in entries.keys where !live.contains(id) {
            entries[id] = nil
            retired.append(id)
        }
        if enabled {
            for deck in decks where entries[deck.id] == nil {
                guard let span = CraneChargeRailRules.span(for: deck) else { continue }
                entries[deck.id] = Entry(deck: deck, span: span, state: .armed)
                marked.append(deck.id)
            }
        }
        return (marked.sorted(), retired.sorted())
    }

    /// Withdraws every deck the runner has not resolved yet, e.g. when the mode changes.
    public mutating func withdrawUnresolved() -> [CraneRailEvent] {
        var events: [CraneRailEvent] = []
        for id in entries.keys.sorted() {
            guard var entry = entries[id], !entry.state.isResolved else { continue }
            entry.state = .withdrawn
            entries[id] = entry
            events.append(.withdrawn(deckID: id))
        }
        return events
    }

    /// Advances every marked deck by one frame.
    ///
    /// - Parameters:
    ///   - sample: the runner after this frame's physics.
    ///   - energyGainScale: the run's city/theme energy multiplier.
    ///   - railsEnabled: false in daily mode; unresolved decks are withdrawn.
    public mutating func update(
        sample: CraneRailRunnerSample,
        energyGainScale: Double = 1,
        railsEnabled: Bool = true
    ) -> [CraneRailEvent] {
        defer { previous = sample }
        guard railsEnabled else { return withdrawUnresolved() }

        var events: [CraneRailEvent] = []
        for id in entries.keys.sorted() {
            guard var entry = entries[id], !entry.state.isResolved else { continue }
            let deck = entry.deck
            let span = entry.span

            // Death ends the run. A slide in progress breaks; an untouched deck just waits,
            // since the result card and restart clear everything anyway.
            if sample.isDead {
                if entry.state == .charging {
                    entry.state = .broken
                    entries[id] = entry
                    events.append(.broken(deckID: id))
                }
                continue
            }

            // Flight or a last-train ticket run takes the runner's attention. A deck already
            // being crossed resolves now; an untouched deck waits for the distraction to pass.
            let takenOver = sample.isFlying || sample.attentionBusy
            let chargingPose = CraneChargeRailRules.isChargePose(sample, deck: deck) && !takenOver

            switch entry.state {
            case .armed:
                guard sample.feetX > span.startX else { continue }
                // The slide must have begun at or before the rail start. Either the previous
                // sample was already sliding with feet still before the start, or this is the
                // first frame past the start and the slide began within the entry grace.
                let prev = previous
                let beganBeforeRail = prev.map {
                    $0.feetX <= span.startX + CraneChargeRailRules.entryGrace &&
                        CraneChargeRailRules.isChargePose($0, deck: deck) && !$0.attentionBusy
                } ?? false
                let beganAtEntry = (prev?.feetX ?? -.greatestFiniteMagnitude) <= span.startX &&
                    sample.feetX <= span.startX + CraneChargeRailRules.entryGrace
                if !takenOver && chargingPose && (beganBeforeRail || beganAtEntry) {
                    if sample.feetX >= span.endX {
                        // One long frame covered the whole rail while sliding.
                        events.append(contentsOf: resolveCharge(&entry, energyGainScale: energyGainScale))
                    } else {
                        entry.state = .charging
                        events.append(.chargeBegan(deckID: id))
                    }
                } else if takenOver || sample.feetX >= span.endX ||
                    !CraneChargeRailRules.feetOnDeck(sample, deck: deck) ||
                    (!chargingPose && sample.feetX > span.startX + CraneChargeRailRules.entryGrace) {
                    // Past the start without a qualifying slide from the entry: the chance is
                    // gone for this deck. Running across stays safe; it simply earns nothing.
                    entry.state = .missed
                    events.append(.missed(deckID: id))
                }
            case .charging:
                if !chargingPose {
                    // Slide released, jumped, left the deck, dashed, flew, or attention moved on.
                    entry.state = .broken
                    events.append(.broken(deckID: id))
                } else if sample.feetX >= span.endX {
                    events.append(contentsOf: resolveCharge(&entry, energyGainScale: energyGainScale))
                }
            default:
                break
            }
            entries[id] = entry
        }
        return events
    }

    private mutating func resolveCharge(_ entry: inout Entry, energyGainScale: Double) -> [CraneRailEvent] {
        let wanted = CraneChargeRailRules.chargeEnergy * max(0, energyGainScale)
        let granted = min(wanted, remainingBudget)
        entry.state = granted > 0 ? .charged : .capped
        if granted > 0 {
            energyGranted += granted
            chargedCount += 1
        }
        return [.charged(deckID: entry.deck.id, energy: granted)]
    }
}
