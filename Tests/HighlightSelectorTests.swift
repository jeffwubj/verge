import XCTest
@testable import Verge

final class HighlightSelectorTests: XCTestCase {
    private func select(_ events: [HighlightEvent], duration: TimeInterval, death: TimeInterval?) -> HighlightSelection {
        HighlightSelector.select(events: events, runDuration: duration, deathTime: death)
    }

    private func combos(_ events: [HighlightEvent], death: TimeInterval? = nil) -> [HighlightCombo] {
        HighlightSelector.detectCombos(events: events, deathTime: death)
    }

    /// Asserts no combo has its moves split by either edge of the clip (lead-in may be partial
    /// only when the recording itself starts there).
    private func assertNoComboSplit(_ selection: HighlightSelection, events: [HighlightEvent], death: TimeInterval?,
                                    file: StaticString = #filePath, line: UInt = #line) {
        for combo in combos(events, death: death) {
            let overlaps = combo.end > selection.start && combo.start < selection.end
            if overlaps {
                XCTAssertLessThanOrEqual(combo.start, selection.end, "\(combo.kind) cut at end", file: file, line: line)
                XCTAssertGreaterThanOrEqual(combo.start, selection.start - 0.001, "\(combo.kind) starts before the clip", file: file, line: line)
                XCTAssertLessThanOrEqual(combo.end, selection.end + 0.001, "\(combo.kind) ends after the clip", file: file, line: line)
            }
        }
    }

    // MARK: - Detection

    func testDetectsEveryComboKind() {
        let events: [HighlightEvent] = [
            .init(time: 1.0, kind: .slideStarted),
            .init(time: 1.6, kind: .jump(isDouble: false, isPerfect: false)),
            .init(time: 2.3, kind: .landed(hard: false)),
            .init(time: 5.0, kind: .jump(isDouble: true, isPerfect: false)),
            .init(time: 5.7, kind: .slideStarted),
            .init(time: 6.4, kind: .landed(hard: false)),
            .init(time: 9.0, kind: .dashStarted),
            .init(time: 9.3, kind: .smashedObstacle),
            .init(time: 12.0, kind: .flightStarted),
            .init(time: 14.5, kind: .flightEnded),
            .init(time: 14.6, kind: .landed(hard: false)),
            .init(time: 18.0, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 18.5, kind: .landed(hard: false)),
            .init(time: 19.6, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 20.1, kind: .landed(hard: false)),
            .init(time: 23.0, kind: .stumbled),
            .init(time: 23.5, kind: .jump(isDouble: false, isPerfect: false)),
            .init(time: 24.1, kind: .landed(hard: false)),
            .init(time: 27.0, kind: .shieldSaved),
            .init(time: 27.6, kind: .landed(hard: false)),
            .init(time: 30.0, kind: .outfitShed(stage: 2)),
            .init(time: 30.8, kind: .dashStarted)
        ]
        let kinds = Set(combos(events).map(\.kind))
        for expected: HighlightComboKind in [.slideJump, .aerialDive, .dashSmash, .flight, .perfectChain, .recovery, .shieldSave, .shedMove] {
            XCTAssertTrue(kinds.contains(expected), "missing \(expected)")
        }
    }

    func testComboBeatsIsolatedMoves() {
        // Isolated skilled moves early, one dash-smash combo late but not at the death.
        var events: [HighlightEvent] = []
        for t in stride(from: 3.0, through: 21.0, by: 3.0) {
            events.append(.init(time: t, kind: .jump(isDouble: false, isPerfect: true)))
            events.append(.init(time: t + 0.6, kind: .landed(hard: false)))
        }
        // Far enough from the death that an 18 s ending window cannot also show it.
        events += [
            .init(time: 30.0, kind: .dashStarted),
            .init(time: 30.3, kind: .smashedObstacle),
            .init(time: 30.7, kind: .smashedObstacle),
            .init(time: 60.0, kind: .died(cause: .wall))
        ]
        let selection = select(events, duration: 61.8, death: 60.0)
        XCTAssertFalse(selection.endsOnDeath)
        XCTAssertLessThanOrEqual(selection.start, 30.0)
        XCTAssertGreaterThanOrEqual(selection.end, 30.7)
        // Lead-in before the dash.
        XCTAssertLessThanOrEqual(selection.start, 30.0 - 1.5)
        XCTAssertLessThan(selection.end, 42.0, "the combo clip should end on its own beat, not run to the death")
    }

    func testPerfectJumpChainScoresAboveSinglePerfectJumps() {
        let chain: [HighlightEvent] = [
            .init(time: 10.0, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 11.8, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 13.5, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 14.1, kind: .landed(hard: false))
        ]
        let detected = combos(chain).filter { $0.kind == .perfectChain }
        XCTAssertEqual(detected.count, 1)
        XCTAssertEqual(detected.first?.start ?? 0, 10.0, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(detected.first?.end ?? 0, 13.5)
        XCTAssertGreaterThan(detected.first?.score ?? 0, 6)

        // Perfect jumps far apart are not a chain.
        let spread: [HighlightEvent] = [
            .init(time: 10.0, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 16.0, kind: .jump(isDouble: false, isPerfect: true))
        ]
        XCTAssertTrue(combos(spread).filter { $0.kind == .perfectChain }.isEmpty)

        // The chain wins over an isolated perfect jump elsewhere in the run.
        var events = chain
        events.append(.init(time: 30.0, kind: .jump(isDouble: false, isPerfect: true)))
        events.append(.init(time: 45.0, kind: .died(cause: .fall)))
        let selection = select(events, duration: 46.2, death: 45.0)
        XCTAssertLessThanOrEqual(selection.start, 10.0)
        XCTAssertGreaterThanOrEqual(selection.end, 13.5)
    }

    func testDashSmashChainScoresWithSmashCount() {
        let one = combos([
            .init(time: 5, kind: .dashStarted),
            .init(time: 5.4, kind: .smashedObstacle)
        ]).first { $0.kind == .dashSmash }
        let three = combos([
            .init(time: 5, kind: .dashStarted),
            .init(time: 5.3, kind: .smashedObstacle),
            .init(time: 5.6, kind: .smashedObstacle),
            .init(time: 5.9, kind: .smashedObstacle)
        ]).first { $0.kind == .dashSmash }
        XCTAssertNotNil(one)
        XCTAssertNotNil(three)
        XCTAssertGreaterThan(three?.score ?? 0, one?.score ?? 0)

        // A dash with no smash is not a combo.
        XCTAssertTrue(combos([.init(time: 5, kind: .dashStarted)]).isEmpty)
        // Smashes long after the dash do not count.
        XCTAssertTrue(combos([
            .init(time: 5, kind: .dashStarted),
            .init(time: 8, kind: .smashedObstacle)
        ]).isEmpty)
    }

    func testFlightComboSpansTakeoffToLanding() {
        let events: [HighlightEvent] = [
            .init(time: 20.0, kind: .flightStarted),
            .init(time: 21.4, kind: .flightWallBump),
            .init(time: 24.0, kind: .flightEnded),
            .init(time: 24.1, kind: .landed(hard: true))
        ]
        let flight = combos(events).first { $0.kind == .flight }
        XCTAssertEqual(flight?.start ?? 0, 20.0, accuracy: 0.001)
        XCTAssertEqual(flight?.end ?? 0, 24.0, accuracy: 0.001)

        let selection = select(events + [.init(time: 40, kind: .died(cause: .wall))], duration: 41.8, death: 40)
        XCTAssertLessThanOrEqual(selection.start, 20.0 - 1.5)
        XCTAssertGreaterThanOrEqual(selection.end, 24.0)
    }

    func testDeathEndingPreferredWhenScoresAreClose() {
        // A small combo mid-run; the death itself plus a near miss scores about the same.
        let events: [HighlightEvent] = [
            .init(time: 10.0, kind: .slideStarted),
            .init(time: 10.5, kind: .jump(isDouble: false, isPerfect: false)),
            .init(time: 11.2, kind: .landed(hard: false)),
            .init(time: 38.5, kind: .stumbled),
            .init(time: 40.0, kind: .died(cause: .wall))
        ]
        let selection = select(events, duration: 41.8, death: 40.0)
        XCTAssertTrue(selection.endsOnDeath)
        XCTAssertEqual(selection.end, 41.8, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(selection.duration, 12)
        XCTAssertLessThanOrEqual(selection.duration, 18.001)
    }

    func testEarlyComboChosenWhenClearlyBetter() {
        let events: [HighlightEvent] = [
            .init(time: 8.0, kind: .flightStarted),
            .init(time: 9.0, kind: .flightWallBump),
            .init(time: 12.0, kind: .flightEnded),
            .init(time: 12.1, kind: .landed(hard: false)),
            .init(time: 12.4, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 13.6, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 14.8, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 15.3, kind: .landed(hard: false)),
            .init(time: 60.0, kind: .died(cause: .fall))
        ]
        let selection = select(events, duration: 61.6, death: 60.0)
        XCTAssertFalse(selection.endsOnDeath)
        XCTAssertLessThanOrEqual(selection.start, 8.0 - 1.5)
        XCTAssertGreaterThanOrEqual(selection.end, 14.8)
        XCTAssertLessThan(selection.end, 25)
    }

    func testComboNotSplitAtWindowEdges() {
        // Death window: a flight straddles where a plain ending window would start.
        // duration 53.6, so an 18 s window starts at 35.6, inside the flight (34.0-37.5).
        let deathEvents: [HighlightEvent] = [
            .init(time: 34.0, kind: .flightStarted),
            .init(time: 35.2, kind: .flightWallBump),
            .init(time: 37.5, kind: .flightEnded),
            .init(time: 37.6, kind: .landed(hard: false)),
            .init(time: 45.0, kind: .stumbled),
            .init(time: 45.5, kind: .shieldSaved),
            .init(time: 52.0, kind: .died(cause: .bomb))
        ]
        let deathSelection = select(deathEvents, duration: 53.6, death: 52.0)
        XCTAssertTrue(deathSelection.endsOnDeath)
        assertNoComboSplit(deathSelection, events: deathEvents, death: 52.0)
        XCTAssertLessThanOrEqual(deathSelection.start, 34.0 - 1.5, "the flight's lead-in must be inside the clip")

        // Mid-run window: a combo just after the best combo must not be cut by the tail.
        let midEvents: [HighlightEvent] = [
            .init(time: 10.0, kind: .flightStarted),
            .init(time: 14.0, kind: .flightEnded),
            .init(time: 14.1, kind: .landed(hard: false)),
            .init(time: 21.0, kind: .slideStarted),
            .init(time: 21.6, kind: .jump(isDouble: true, isPerfect: false)),
            .init(time: 22.5, kind: .landed(hard: false)),
            .init(time: 50.0, kind: .died(cause: .wall))
        ]
        let midSelection = select(midEvents, duration: 51.8, death: 50.0)
        XCTAssertFalse(midSelection.endsOnDeath)
        assertNoComboSplit(midSelection, events: midEvents, death: 50.0)
        // Lead-in before the flight.
        // Lead-in before whichever combo opens the clip.
        let opener = combos(midEvents, death: 50.0).filter { $0.start >= midSelection.start }.map(\.start).min() ?? 0
        XCTAssertLessThanOrEqual(midSelection.start, opener - 1.5)
    }

    func testShortRunFallbackUsesWholeRun() {
        let events: [HighlightEvent] = [
            .init(time: 2.0, kind: .jump(isDouble: false, isPerfect: false)),
            .init(time: 5.0, kind: .died(cause: .wall))
        ]
        let selection = select(events, duration: 6.8, death: 5.0)
        XCTAssertEqual(selection.start, 0)
        XCTAssertEqual(selection.end, 6.8, accuracy: 0.001)
        XCTAssertTrue(selection.endsOnDeath)
    }

    func testNoEventFallbackUsesLastSecondsUpToResultCard() {
        let short = select([], duration: 15, death: 13.5)
        XCTAssertEqual(short.start, 0)
        XCTAssertEqual(short.end, 15)

        let long = select([], duration: 40, death: 38.4)
        XCTAssertEqual(long.end, 40, accuracy: 0.001)
        XCTAssertEqual(long.duration, 15, accuracy: 0.001)

        let plainJumps = select([
            .init(time: 4, kind: .jump(isDouble: false, isPerfect: false)),
            .init(time: 30, kind: .died(cause: .fall))
        ], duration: 31.6, death: 30)
        XCTAssertEqual(plainJumps.end, 31.6, accuracy: 0.001)
        XCTAssertTrue(plainJumps.endsOnDeath)
    }

    func testSelectionIsClampedToRecordedRange() {
        // Recording stopped at the 10 minute cap; the run kept going and died later.
        let events: [HighlightEvent] = [
            .init(time: 590, kind: .dashStarted),
            .init(time: 590.4, kind: .smashedObstacle),
            .init(time: 650, kind: .died(cause: .wall))
        ]
        let selection = HighlightSelector.select(
            events: events, runDuration: 600, deathTime: 650, recordedRange: 0...600
        )
        XCTAssertGreaterThanOrEqual(selection.start, 0)
        XCTAssertLessThanOrEqual(selection.end, 600)
        XCTAssertGreaterThan(selection.duration, 0)

        // A partial recording that starts late still yields a range inside it.
        let partial = HighlightSelector.select(
            events: [.init(time: 3, kind: .died(cause: .fall))],
            runDuration: 20, deathTime: 3, recordedRange: 2...20
        )
        XCTAssertGreaterThanOrEqual(partial.start, 2)
        XCTAssertLessThanOrEqual(partial.end, 20)
    }

    func testMilestoneAndRecordMomentsAreDetected() {
        let events: [HighlightEvent] = [
            .init(time: 30, kind: .milestone(meters: 500)),
            .init(time: 62, kind: .milestone(meters: 1000)),
            .init(time: 63, kind: .newRecord),
            .init(time: 70, kind: .districtChanged)
        ]
        let moments = HighlightSelector.detectMoments(events: events, combos: [], deathTime: nil)
        XCTAssertEqual(moments.map(\.kind), [.milestone, .milestone, .newRecord, .district])
        XCTAssertGreaterThan(moments[1].score, moments[0].score)

        // Nothing else in a long run: the record moment anchors the clip.
        let selection = select(events + [.init(time: 95, kind: .died(cause: .wall))], duration: 96.8, death: 95)
        XCTAssertLessThanOrEqual(selection.start, 63)
        XCTAssertGreaterThanOrEqual(selection.end, 63)
    }

    func testUnsortedEventsGiveSameResult() {
        let events: [HighlightEvent] = [
            .init(time: 40.0, kind: .died(cause: .wall)),
            .init(time: 10.5, kind: .jump(isDouble: false, isPerfect: true)),
            .init(time: 10.0, kind: .slideStarted),
            .init(time: 11.2, kind: .landed(hard: false))
        ]
        XCTAssertEqual(select(events, duration: 41.8, death: 40), select(events.reversed(), duration: 41.8, death: 40))
    }
}
