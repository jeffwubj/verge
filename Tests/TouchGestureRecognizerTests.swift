import CoreGraphics
import XCTest
@testable import Verge

final class TouchGestureRecognizerTests: XCTestCase {
    private let frame: TimeInterval = 1.0 / 120.0

    /// Drives a touch along a straight line, one sample per 120 Hz frame, returning every action.
    private func swipe(
        _ r: inout TouchGestureRecognizer,
        id: TouchID,
        from start: CGPoint,
        to end: CGPoint,
        startTime: TimeInterval,
        duration: TimeInterval
    ) -> [TouchGestureAction] {
        var actions: [TouchGestureAction] = []
        let steps = max(1, Int((duration / frame).rounded()))
        for step in 1...steps {
            let t = startTime + duration * Double(step) / Double(steps)
            let f = CGFloat(step) / CGFloat(steps)
            let p = CGPoint(x: start.x + (end.x - start.x) * f, y: start.y + (end.y - start.y) * f)
            actions += r.touchMoved(id: id, location: p, time: t)
            actions += r.commitPendingJumps(now: t)
        }
        return actions
    }

    private func containsJump(_ actions: [TouchGestureAction]) -> Bool {
        actions.contains {
            if case .jumpPressed = $0 { return true }
            return false
        }
    }

    // MARK: - Jump

    func testStillTapQueuesJumpAfterCommitDelay() {
        var r = TouchGestureRecognizer()
        XCTAssertEqual(r.touchBegan(id: 1, location: CGPoint(x: 100, y: 200), time: 0), [])
        XCTAssertEqual(r.commitPendingJumps(now: 0.05), [], "jump must not commit before the delay")
        XCTAssertEqual(r.commitPendingJumps(now: 0.095), [.jumpPressed(1)])
        XCTAssertEqual(r.commitPendingJumps(now: 0.2), [], "commit fires once")
        XCTAssertEqual(r.touchEnded(id: 1, time: 0.25, cancelled: false), [.jumpReleased(1)])
        XCTAssertEqual(r.activeTouchCount, 0)
    }

    func testQuickTapShorterThanDelayStillJumpsOnLift() {
        var r = TouchGestureRecognizer()
        _ = r.touchBegan(id: 1, location: CGPoint(x: 100, y: 200), time: 0)
        XCTAssertEqual(r.touchEnded(id: 1, time: 0.05, cancelled: false), [.jumpPressed(1), .jumpReleased(1)])
    }

    func testSmallDiagonalWobbleUnderThresholdStaysJump() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // 12 pt down and 10 pt right over 60 ms: under every swipe threshold.
        let actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 110, y: 212), startTime: 0, duration: 0.06)
        XCTAssertFalse(actions.contains(.slide(1)))
        XCTAssertFalse(actions.contains(.dash(1)))
        XCTAssertTrue(containsJump(actions) || r.commitPendingJumps(now: 0.1) == [.jumpPressed(1)])
        let end = r.touchEnded(id: 1, time: 0.15, cancelled: false)
        XCTAssertEqual(end, [.jumpReleased(1)], "sub-threshold wobble is not ambiguous")
    }

    // MARK: - Slide

    func testQuickSwipeDownSlidesAndNeverJumps() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        let actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 104, y: 200), startTime: 0, duration: 0.06)
        XCTAssertTrue(actions.contains(.slide(1)))
        XCTAssertTrue(actions.contains(.slideHoldBegan(1)))
        XCTAssertFalse(containsJump(actions))
        let later = r.commitPendingJumps(now: 0.2)
        XCTAssertEqual(later, [], "a swiped touch never commits a jump")
        XCTAssertFalse(containsJump(r.touchEnded(id: 1, time: 0.25, cancelled: false)))
    }

    func testSlowSwipeDownAfterDelayReleasesJumpThenSlides() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // Finger rests, jump commits, then drifts down slowly starting at 120 ms.
        XCTAssertEqual(r.commitPendingJumps(now: 0.10), [.jumpPressed(1)])
        let actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 98, y: 190), startTime: 0.12, duration: 0.25)
        guard let releaseIdx = actions.firstIndex(of: .jumpReleased(1)),
              let slideIdx = actions.firstIndex(of: .slide(1)) else {
            return XCTFail("expected jump release and slide, got \(actions)")
        }
        XCTAssertLessThan(releaseIdx, slideIdx, "jump must be released before the slide fires")
        XCTAssertFalse(containsJump(actions))
    }

    func testFastShortFlickDownCountsAsSlide() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // 16 pt in 30 ms = ~530 pt/s: under the 22 pt net threshold but a clear flick.
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 101, y: 166), startTime: 0, duration: 0.03)
        actions += r.touchEnded(id: 1, time: 0.04, cancelled: false)
        XCTAssertTrue(actions.contains(.slide(1)), "got \(actions)")
        XCTAssertFalse(containsJump(actions))
    }

    func testSlideHoldBeginsWhenFingerStaysDownAndEndsOnLift() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        let actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 100, y: 190), startTime: 0, duration: 0.05)
        XCTAssertTrue(actions.contains(.slideHoldBegan(1)))
        XCTAssertTrue(r.isSlideHeld)
        // Finger rests below the origin: nothing new.
        XCTAssertEqual(r.touchMoved(id: 1, location: CGPoint(x: 101, y: 192), time: 0.3), [])
        XCTAssertEqual(r.touchEnded(id: 1, time: 0.5, cancelled: false), [.slideHoldEnded(1)])
        XCTAssertFalse(r.isSlideHeld)
    }

    func testSlideHoldEndsWhenFingerMovesBackAboveOrigin() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        _ = swipe(&r, id: 1, from: origin, to: CGPoint(x: 100, y: 190), startTime: 0, duration: 0.05)
        XCTAssertEqual(r.touchMoved(id: 1, location: CGPoint(x: 100, y: 170), time: 0.2), [])
        XCTAssertEqual(r.touchMoved(id: 1, location: CGPoint(x: 100, y: 148), time: 0.3), [.slideHoldEnded(1)])
        // Further motion produces nothing.
        XCTAssertEqual(r.touchMoved(id: 1, location: CGPoint(x: 100, y: 200), time: 0.4), [])
        XCTAssertEqual(r.touchEnded(id: 1, time: 0.5, cancelled: false), [])
    }

    // MARK: - Dash

    func testRightSwipeDashesAndNeverJumps() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 150, y: 204), startTime: 0, duration: 0.07)
        actions += r.commitPendingJumps(now: 0.15)
        actions += r.touchEnded(id: 1, time: 0.2, cancelled: false)
        XCTAssertTrue(actions.contains(.dash(1)), "got \(actions)")
        XCTAssertFalse(containsJump(actions))
        XCTAssertFalse(actions.contains(.slide(1)))
    }

    func testDownwardSwipeWithRightCurlingTailSlidesNotDashes() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // Thumb goes down 40 pt, then the natural arc curls 45 pt to the right.
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 102, y: 190), startTime: 0, duration: 0.06)
        actions += swipe(&r, id: 1, from: CGPoint(x: 102, y: 190), to: CGPoint(x: 147, y: 200), startTime: 0.06, duration: 0.08)
        actions += r.touchEnded(id: 1, time: 0.2, cancelled: false)
        XCTAssertTrue(actions.contains(.slide(1)), "got \(actions)")
        XCTAssertFalse(actions.contains(.dash(1)), "tail curl must not dash: \(actions)")
        XCTAssertFalse(containsJump(actions))
    }

    func testSlowDiagonalDragIsNeitherAndReportsAmbiguousOnLift() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 150)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // Slow drag 40 pt right and 36 pt down over 0.4 s (~136 pt/s): too diagonal for a dash
        // (40 < 36 * 1.6), too diagonal for a slide (36 < 40 * 1.3), too slow for a flick.
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 140, y: 186), startTime: 0, duration: 0.4)
        actions += r.touchEnded(id: 1, time: 0.5, cancelled: false)
        XCTAssertFalse(actions.contains(.dash(1)), "got \(actions)")
        XCTAssertFalse(actions.contains(.slide(1)), "got \(actions)")
        XCTAssertTrue(actions.contains(.ambiguousSwipe(1)), "got \(actions)")
        // The drag rested past the commit delay, so it also behaved as a held jump.
        XCTAssertTrue(containsJump(actions))
        XCTAssertTrue(actions.contains(.jumpReleased(1)))
    }

    // MARK: - Multi-touch

    func testTwoSimultaneousTouchesAreTrackedIndependently() {
        var r = TouchGestureRecognizer()
        // Finger 1 taps and holds (jump).
        _ = r.touchBegan(id: 1, location: CGPoint(x: 80, y: 200), time: 0)
        XCTAssertEqual(r.commitPendingJumps(now: 0.1), [.jumpPressed(1)])

        // Finger 2 lands while finger 1 is down and swipes down: slides without disturbing finger 1.
        _ = r.touchBegan(id: 2, location: CGPoint(x: 300, y: 150), time: 0.12)
        let slideActions = swipe(&r, id: 2, from: CGPoint(x: 300, y: 150), to: CGPoint(x: 302, y: 195), startTime: 0.12, duration: 0.05)
        XCTAssertTrue(slideActions.contains(.slide(2)))
        XCTAssertFalse(slideActions.contains(.jumpReleased(1)))
        XCTAssertEqual(r.jumpingTouchCount, 1)
        XCTAssertTrue(r.isSlideHeld)

        // Finger 2 lifts: hold ends, finger 1 keeps jumping.
        XCTAssertEqual(r.touchEnded(id: 2, time: 0.3, cancelled: false), [.slideHoldEnded(2)])
        XCTAssertEqual(r.jumpingTouchCount, 1)

        // Finger 3 taps for a double jump while finger 1 is still down.
        _ = r.touchBegan(id: 3, location: CGPoint(x: 320, y: 210), time: 0.32)
        XCTAssertEqual(r.touchEnded(id: 3, time: 0.36, cancelled: false), [.jumpPressed(3), .jumpReleased(3)])
        XCTAssertEqual(r.touchEnded(id: 1, time: 0.5, cancelled: false), [.jumpReleased(1)])
        XCTAssertEqual(r.activeTouchCount, 0)
    }

    // MARK: - Flight

    func testQuickSwipeUpFliesAndNeverJumps() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 104, y: 150), startTime: 0, duration: 0.06)
        actions += r.commitPendingJumps(now: 0.15)
        actions += r.touchEnded(id: 1, time: 0.2, cancelled: false)
        XCTAssertTrue(actions.contains(.flight(1)), "got \(actions)")
        XCTAssertFalse(containsJump(actions), "swipe-up must never queue a jump: \(actions)")
        XCTAssertFalse(actions.contains(.slide(1)))
        XCTAssertFalse(actions.contains(.dash(1)))
    }

    func testFastShortFlickUpCountsAsFlight() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // 18 pt up in 30 ms = 600 pt/s: under the 26 pt net threshold but a clear upward flick.
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 101, y: 182), startTime: 0, duration: 0.03)
        actions += r.touchEnded(id: 1, time: 0.04, cancelled: false)
        XCTAssertTrue(actions.contains(.flight(1)), "got \(actions)")
        XCTAssertFalse(containsJump(actions), "got \(actions)")
        XCTAssertFalse(actions.contains(.slide(1)))
        XCTAssertFalse(actions.contains(.dash(1)))
    }

    func testSwipeUpFingerThatStaysDownHoldsTheClimbUntilLift() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        var actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 102, y: 160), startTime: 0, duration: 0.06)
        actions += r.commitPendingJumps(now: 0.4)
        XCTAssertTrue(actions.contains(.flight(1)), "got \(actions)")
        XCTAssertTrue(actions.contains(.flightHoldBegan(1)), "the held swipe finger steers the climb: \(actions)")
        XCTAssertFalse(containsJump(actions))
        let lift = r.touchEnded(id: 1, time: 0.6, cancelled: false)
        XCTAssertEqual(lift, [.flightHoldEnded(1)])
    }

    func testSlowSwipeUpFliesWithoutJumpingFirst() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        // 160 pt/s: still short of the flight threshold when the 90 ms jump commit arrives.
        let actions = swipe(&r, id: 1, from: origin, to: CGPoint(x: 100, y: 152), startTime: 0, duration: 0.3)
        XCTAssertTrue(actions.contains(.flight(1)), "got \(actions)")
        XCTAssertFalse(containsJump(actions), "a slow swipe up must not jump before it flies: \(actions)")
    }

    func testSwipeUpFingerPullingBackDownDivesOutOfFlight() {
        var r = TouchGestureRecognizer()
        let origin = CGPoint(x: 100, y: 200)
        _ = r.touchBegan(id: 1, location: origin, time: 0)
        _ = swipe(&r, id: 1, from: origin, to: CGPoint(x: 100, y: 160), startTime: 0, duration: 0.06)
        let down = swipe(&r, id: 1, from: CGPoint(x: 100, y: 160), to: CGPoint(x: 100, y: 190), startTime: 0.3, duration: 0.06)
        XCTAssertEqual(down.prefix(3).map { "\($0)" }, ["\(TouchGestureAction.flightHoldEnded(1))", "\(TouchGestureAction.slide(1))", "\(TouchGestureAction.slideHoldBegan(1))"], "got \(down)")
    }

    func testSwipeDownAndSwipeRightStillClassifyAccuratelyBesideFlight() {
        var down = TouchGestureRecognizer()
        let downOrigin = CGPoint(x: 100, y: 150)
        _ = down.touchBegan(id: 1, location: downOrigin, time: 0)
        let downActions = swipe(&down, id: 1, from: downOrigin, to: CGPoint(x: 103, y: 198), startTime: 0, duration: 0.06)
        XCTAssertTrue(downActions.contains(.slide(1)), "got \(downActions)")
        XCTAssertFalse(downActions.contains(.flight(1)))
        XCTAssertFalse(containsJump(downActions))

        var right = TouchGestureRecognizer()
        let rightOrigin = CGPoint(x: 100, y: 200)
        _ = right.touchBegan(id: 2, location: rightOrigin, time: 0)
        var rightActions = swipe(&right, id: 2, from: rightOrigin, to: CGPoint(x: 152, y: 203), startTime: 0, duration: 0.07)
        rightActions += right.touchEnded(id: 2, time: 0.12, cancelled: false)
        XCTAssertTrue(rightActions.contains(.dash(2)), "got \(rightActions)")
        XCTAssertFalse(rightActions.contains(.flight(2)))
        XCTAssertFalse(containsJump(rightActions))
        XCTAssertFalse(rightActions.contains(.slide(2)))
    }

    func testCancelAllReleasesHeldInputs() {
        var r = TouchGestureRecognizer()
        _ = r.touchBegan(id: 1, location: CGPoint(x: 80, y: 200), time: 0)
        _ = r.commitPendingJumps(now: 0.1)
        _ = r.touchBegan(id: 2, location: CGPoint(x: 300, y: 150), time: 0.1)
        _ = swipe(&r, id: 2, from: CGPoint(x: 300, y: 150), to: CGPoint(x: 300, y: 195), startTime: 0.1, duration: 0.05)
        let released = Set(r.cancelAll().map { "\($0)" })
        XCTAssertEqual(released, Set(["\(TouchGestureAction.jumpReleased(1))", "\(TouchGestureAction.slideHoldEnded(2))"]))
        XCTAssertEqual(r.activeTouchCount, 0)
    }
}
