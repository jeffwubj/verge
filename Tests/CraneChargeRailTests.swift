import CoreGraphics
import SpriteKit
import XCTest
@testable import Verge

/// Rules and scene wiring for the optional slide-to-charge crane rail.
@MainActor
final class CraneChargeRailTests: XCTestCase {
    private let deck = CraneRailDeck(id: 7, deckMinX: 1_000, deckMaxX: 1_000 + 448, deckTopY: 120)

    private func sample(
        x: CGFloat,
        y: CGFloat? = nil,
        onFloor: Bool = true,
        sliding: Bool = false,
        dashing: Bool = false,
        flying: Bool = false,
        dead: Bool = false,
        busy: Bool = false
    ) -> CraneRailRunnerSample {
        CraneRailRunnerSample(
            feetX: x,
            feetY: y ?? deck.deckTopY,
            isOnFloor: onFloor,
            isSliding: sliding,
            isDashing: dashing,
            isFlying: flying,
            isDead: dead,
            attentionBusy: busy
        )
    }

    private func armedTracker() -> (CraneChargeRailTracker, CraneRailSpan) {
        var tracker = CraneChargeRailTracker()
        let sync = tracker.sync(decks: [deck], enabled: true)
        XCTAssertEqual(sync.marked, [deck.id])
        let span = tracker.span(of: deck.id)!
        return (tracker, span)
    }

    /// Walks the runner from `startX` to `endX` in `step` point increments.
    @discardableResult
    private func traverse(
        _ tracker: inout CraneChargeRailTracker,
        from startX: CGFloat,
        to endX: CGFloat,
        step: CGFloat = 6,
        sliding: (CGFloat) -> Bool
    ) -> [CraneRailEvent] {
        var events: [CraneRailEvent] = []
        var x = startX
        while x <= endX {
            events += tracker.update(sample: sample(x: x, sliding: sliding(x)))
            x += step
        }
        return events
    }

    // MARK: - Geometry

    func testRailFitsTheShortestDeckAndOneUnheldSlide() {
        let span = CraneChargeRailRules.span(for: deck)!
        XCTAssertGreaterThanOrEqual(span.startX, deck.deckMinX + CraneChargeRailRules.leadInLength)
        XCTAssertLessThanOrEqual(span.endX, deck.deckMaxX - CraneChargeRailRules.exitLength)
        // A single unheld slide at the slowest run pace covers the rail with margin.
        let slowSlideReach = CraneChargeRailRules.slowestRunSpeed * CGFloat(GameConfig.slideDuration)
        XCTAssertLessThan(span.length, slowSlideReach)
        XCTAssertNil(CraneChargeRailRules.span(for: CraneRailDeck(id: 1, deckMinX: 0, deckMaxX: 300, deckTopY: 100)))
    }

    func testFeetMustRestOnTheDeckTop() {
        let onDeck = sample(x: deck.deckMinX + 40)
        XCTAssertTrue(CraneChargeRailRules.feetOnDeck(onDeck, deck: deck))
        // Airborne above the deck, even with feet horizontally over it.
        XCTAssertFalse(CraneChargeRailRules.feetOnDeck(sample(x: deck.deckMinX + 40, y: deck.deckTopY + 30, onFloor: false), deck: deck))
        // Standing on a roof one tile above or below is a different surface.
        XCTAssertFalse(CraneChargeRailRules.feetOnDeck(sample(x: deck.deckMinX + 40, y: deck.deckTopY + 16), deck: deck))
        XCTAssertFalse(CraneChargeRailRules.feetOnDeck(sample(x: deck.deckMinX + 40, y: deck.deckTopY - 16), deck: deck))
        // Past either end of the deck.
        XCTAssertFalse(CraneChargeRailRules.feetOnDeck(sample(x: deck.deckMinX - 20), deck: deck))
        XCTAssertFalse(CraneChargeRailRules.feetOnDeck(sample(x: deck.deckMaxX + 20), deck: deck))
    }

    // MARK: - Passage

    func testGroundedSlideAcrossTheRailChargesOnce() {
        var (tracker, span) = armedTracker()
        let events = traverse(&tracker, from: span.startX - 60, to: span.endX + 30) { x in
            x >= span.startX - 20
        }
        let charges = events.compactMap { event -> Double? in
            if case .charged(_, let energy) = event { return energy }
            return nil
        }
        XCTAssertEqual(charges.count, 1)
        XCTAssertEqual(charges[0], CraneChargeRailRules.chargeEnergy, accuracy: 0.0001)
        XCTAssertEqual(tracker.state(of: deck.id), .charged)
        XCTAssertTrue(events.contains(.chargeBegan(deckID: deck.id)))

        // Sliding back and forth afterwards pays nothing more.
        let again = traverse(&tracker, from: span.endX, to: span.endX + 40) { _ in true }
        XCTAssertTrue(again.isEmpty)
        XCTAssertEqual(tracker.energyGranted, CraneChargeRailRules.chargeEnergy, accuracy: 0.0001)
    }

    func testRunningAcrossNormallyEarnsNothingAndResolvesAsMissed() {
        var (tracker, span) = armedTracker()
        let events = traverse(&tracker, from: span.startX - 60, to: span.endX + 30) { _ in false }
        XCTAssertEqual(events, [.missed(deckID: deck.id)])
        XCTAssertEqual(tracker.state(of: deck.id), .missed)
        XCTAssertEqual(tracker.energyGranted, 0)
    }

    func testSlideReleasedBeforeTheEndBreaks() {
        var (tracker, span) = armedTracker()
        let mid = (span.startX + span.endX) * 0.5
        let events = traverse(&tracker, from: span.startX - 60, to: span.endX + 30) { x in
            x >= span.startX - 20 && x < mid
        }
        XCTAssertTrue(events.contains(.broken(deckID: deck.id)))
        XCTAssertEqual(tracker.state(of: deck.id), .broken)
        XCTAssertEqual(tracker.energyGranted, 0)
    }

    func testSlideStartedLateOnTheRailDoesNotCount() {
        var (tracker, span) = armedTracker()
        let late = span.startX + CraneChargeRailRules.entryGrace + 20
        let events = traverse(&tracker, from: span.startX - 60, to: span.endX + 30) { x in x >= late }
        XCTAssertFalse(events.contains { if case .charged = $0 { return true }; return false })
        XCTAssertEqual(tracker.state(of: deck.id), .missed)
    }

    func testJumpDashFlightAndFastTravelCannotCharge() {
        var (tracker, span) = armedTracker()
        // Airborne slide pose over the rail.
        _ = tracker.update(sample: sample(x: span.startX - 10, onFloor: false, sliding: true))
        var events = tracker.update(sample: sample(x: span.startX + 10, y: deck.deckTopY + 40, onFloor: false, sliding: true))
        XCTAssertEqual(events, [.missed(deckID: deck.id)])

        // Dash across a fresh deck.
        let dashDeck = CraneRailDeck(id: 8, deckMinX: 2_000, deckMaxX: 2_448, deckTopY: 120)
        tracker.reset()
        _ = tracker.sync(decks: [dashDeck], enabled: true)
        let dashSpan = tracker.span(of: dashDeck.id)!
        _ = tracker.update(sample: CraneRailRunnerSample(feetX: dashSpan.startX - 10, feetY: 120, isOnFloor: true, isSliding: false, isDashing: false, isFlying: false, isDead: false))
        // Inside the entry grace the deck simply waits; once past it, a dash is not a slide.
        events = tracker.update(sample: CraneRailRunnerSample(feetX: dashSpan.startX + 10, feetY: 120, isOnFloor: true, isSliding: true, isDashing: true, isFlying: false, isDead: false))
        XCTAssertEqual(tracker.state(of: dashDeck.id), .armed)
        events = tracker.update(sample: CraneRailRunnerSample(feetX: dashSpan.startX + CraneChargeRailRules.entryGrace + 10, feetY: 120, isOnFloor: true, isSliding: true, isDashing: true, isFlying: false, isDead: false))
        XCTAssertEqual(events, [.missed(deckID: dashDeck.id)])
        XCTAssertEqual(tracker.state(of: dashDeck.id), .missed)

        // Flight over a fresh deck.
        let flyDeck = CraneRailDeck(id: 9, deckMinX: 3_000, deckMaxX: 3_448, deckTopY: 120)
        _ = tracker.sync(decks: [flyDeck], enabled: true)
        let flySpan = tracker.span(of: flyDeck.id)!
        _ = tracker.update(sample: CraneRailRunnerSample(feetX: flySpan.startX - 10, feetY: 120, isOnFloor: true, isSliding: true, isDashing: false, isFlying: false, isDead: false))
        _ = tracker.update(sample: CraneRailRunnerSample(feetX: flySpan.startX + 10, feetY: 120, isOnFloor: false, isSliding: false, isDashing: false, isFlying: true, isDead: false))
        XCTAssertEqual(tracker.state(of: flyDeck.id), .missed)
        XCTAssertEqual(tracker.energyGranted, 0)
    }

    func testFastTraversalStillChargesWhenSlidingFromTheStart() {
        var (tracker, span) = armedTracker()
        // 30pt per frame is faster than any real frame at the speed cap still resolves.
        let events = traverse(&tracker, from: span.startX - 90, to: span.endX + 60, step: 30) { x in x >= span.startX - 30 }
        XCTAssertTrue(events.contains { if case .charged = $0 { return true }; return false })
    }

    func testLastTrainAttentionWithdrawsTheChance() {
        var (tracker, span) = armedTracker()
        _ = tracker.update(sample: sample(x: span.startX - 10, sliding: true))
        let events = tracker.update(sample: sample(x: span.startX + 10, sliding: true, busy: true))
        XCTAssertEqual(events, [.missed(deckID: deck.id)])
        XCTAssertEqual(tracker.energyGranted, 0)
    }

    func testDeathMidSlideBreaksWithoutPaying() {
        var (tracker, span) = armedTracker()
        _ = tracker.update(sample: sample(x: span.startX - 10, sliding: true))
        _ = tracker.update(sample: sample(x: span.startX + 10, sliding: true))
        XCTAssertEqual(tracker.state(of: deck.id), .charging)
        let events = tracker.update(sample: sample(x: span.startX + 20, sliding: false, dead: true))
        XCTAssertEqual(events, [.broken(deckID: deck.id)])
        XCTAssertEqual(tracker.energyGranted, 0)
    }

    // MARK: - Reward cap

    func testRunBudgetCapsTotalRailEnergy() {
        var tracker = CraneChargeRailTracker()
        var total = 0.0
        var cappedSeen = false
        let perRail = CraneChargeRailRules.runEnergyBudget / CraneChargeRailRules.chargeEnergy
        for i in 0..<(Int(perRail) + 3) {
            let d = CraneRailDeck(id: 100 + i, deckMinX: CGFloat(i) * 1_000, deckMaxX: CGFloat(i) * 1_000 + 448, deckTopY: 120)
            _ = tracker.sync(decks: [d], enabled: true)
            let span = tracker.span(of: d.id)!
            var x = span.startX - 40
            while x <= span.endX + 10 {
                let s = CraneRailRunnerSample(feetX: x, feetY: 120, isOnFloor: true, isSliding: x >= span.startX - 20, isDashing: false, isFlying: false, isDead: false)
                for event in tracker.update(sample: s) {
                    if case .charged(_, let energy) = event { total += energy }
                }
                x += 6
            }
            if tracker.state(of: d.id) == .capped { cappedSeen = true }
        }
        XCTAssertLessThanOrEqual(total, CraneChargeRailRules.runEnergyBudget + 0.0001)
        XCTAssertEqual(tracker.energyGranted, CraneChargeRailRules.runEnergyBudget, accuracy: 0.0001)
        XCTAssertTrue(cappedSeen, "rails past the budget should resolve as capped, not pay")
    }

    // MARK: - Daily and cleanup

    func testDailyModeMarksNoRails() {
        XCTAssertFalse(CraneChargeRailRules.isEnabled(for: .daily(dateKey: "2026-12-21")))
        XCTAssertTrue(CraneChargeRailRules.isEnabled(for: .endless))
        var tracker = CraneChargeRailTracker()
        let sync = tracker.sync(decks: [deck], enabled: false)
        XCTAssertTrue(sync.marked.isEmpty)
        XCTAssertNil(tracker.state(of: deck.id))
    }

    func testSwitchingToDailyWithdrawsUnresolvedRails() {
        var (tracker, _) = armedTracker()
        let events = tracker.update(sample: sample(x: deck.deckMinX), railsEnabled: false)
        XCTAssertEqual(events, [.withdrawn(deckID: deck.id)])
        XCTAssertEqual(tracker.state(of: deck.id), .withdrawn)
    }

    func testCulledDeckRetiresAndResetClearsBudget() {
        var (tracker, span) = armedTracker()
        _ = traverse(&tracker, from: span.startX - 40, to: span.endX + 10) { x in x >= span.startX - 20 }
        XCTAssertGreaterThan(tracker.energyGranted, 0)
        let sync = tracker.sync(decks: [], enabled: true)
        XCTAssertEqual(sync.retired, [deck.id])
        XCTAssertTrue(tracker.trackedDeckIDs.isEmpty)
        tracker.reset()
        XCTAssertEqual(tracker.energyGranted, 0)
        XCTAssertEqual(tracker.chargedCount, 0)
        XCTAssertNil(tracker.state(of: deck.id))
    }
}
