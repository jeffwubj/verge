import CoreGraphics
import XCTest
@testable import Verge

final class SubwaySetPieceTests: XCTestCase {

    // MARK: - 1. Deterministic Build

    func testDeterministicBuildAcrossAllThemes() {
        for theme in SubwayTheme.allCases {
            let a = SubwaySection.build(
                theme: theme,
                startX: 1000,
                length: 1320,
                baseY: 120,
                referenceSpeed: 320,
                seed: 0xDEAD_BEEF_1234_5678
            )
            let b = SubwaySection.build(
                theme: theme,
                startX: 1000,
                length: 1320,
                baseY: 120,
                referenceSpeed: 320,
                seed: 0xDEAD_BEEF_1234_5678
            )
            XCTAssertEqual(a, b, "Identical seeds must produce identical \(theme.rawValue) sections")
            XCTAssertEqual(a.minX, 1000)
            XCTAssertEqual(a.maxX, 2320)
            XCTAssertTrue((3...4).contains(a.cars.count))
            XCTAssertGreaterThanOrEqual(a.steamGrates.count, 1)
            XCTAssertTrue((2...3).contains(a.catwalkRects.count))
            XCTAssertNotNil(a.oncomingExpress)
            XCTAssertEqual(a.expressState, .idle)
            XCTAssertFalse(a.signal.active)
            XCTAssertEqual(a.signal.warningProgress, 0)
            XCTAssertTrue(theme.stationNames.contains(a.stationName))
        }
    }

    func testLengthClampedToSupportedRange() {
        let tooShort = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 0,
            length: 400,
            baseY: 0,
            referenceSpeed: 300,
            seed: 42
        )
        XCTAssertEqual(tooShort.maxX - tooShort.minX, SubwaySection.minLength)

        let tooLong = SubwaySection.build(
            theme: .tokyoExpress,
            startX: 0,
            length: 3000,
            baseY: 0,
            referenceSpeed: 300,
            seed: 42
        )
        XCTAssertEqual(tooLong.maxX - tooLong.minX, SubwaySection.maxLength)
    }

    // MARK: - 2. One-Way Decks (Never Includes Oncoming Express)

    func testOneWayDecksIncludeCarsAndCatwalksAndExcludeExpress() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 0,
            length: 1200,
            baseY: 100,
            referenceSpeed: 300,
            seed: 7
        )
        guard let firstCar = section.cars.first,
              let firstCatwalk = section.catwalkRects.first else {
            return XCTFail("Expected cars and catwalks")
        }

        let nearCar = section.oneWayDecks(nearX: firstCar.minX + 10)
        XCTAssertTrue(nearCar.contains(firstCar.deckRect))

        let nearCatwalk = section.oneWayDecks(nearX: firstCatwalk.midX)
        XCTAssertTrue(nearCatwalk.contains(firstCatwalk))

        // Move express directly over runner query X and verify it never appears as a deck.
        section.oncomingExpress?.minX = firstCar.minX
        if let expressDeck = section.oncomingExpress?.deckRect {
            let decksAtExpress = section.oneWayDecks(nearX: expressDeck.midX)
            XCTAssertFalse(
                decksAtExpress.contains(expressDeck),
                "Oncoming express must never be returned as a one-way floor or wall"
            )
        } else {
            XCTFail("Expected oncoming express")
        }
    }

    // MARK: - 3. Express Warning Telegraph (1.15s)

    func testExpressWaitsForWarningPhaseBeforeMoving() {
        var section = SubwaySection.build(
            theme: .londonTube,
            startX: 0,
            length: 1200,
            baseY: 0,
            referenceSpeed: 300,
            seed: 99
        )
        guard let initialExpressX = section.oncomingExpress?.minX else {
            return XCTFail("Expected oncoming express")
        }

        // Trigger zone is [120, 420]
        let runner = CGRect(x: 200, y: 0, width: 20, height: 34)
        let triggerEvents = section.advance(
            dt: 0.05,
            runnerHitbox: runner,
            runnerVelocityX: 300,
            runnerOnFloor: true
        )
        XCTAssertTrue(triggerEvents.contains(.expressWarningStarted(leadTime: SubwaySection.expressWarningDuration)))
        XCTAssertTrue(section.signal.active)
        XCTAssertEqual(section.expressState, .warning(remaining: SubwaySection.expressWarningDuration))
        XCTAssertEqual(section.oncomingExpress?.minX, initialExpressX)

        // Advance halfway through warning: express still stationary, progress near 0.5.
        _ = section.advance(dt: 0.575, runnerHitbox: runner, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertTrue(section.signal.active)
        XCTAssertEqual(section.signal.warningProgress, 0.5, accuracy: 0.02)
        XCTAssertEqual(section.oncomingExpress?.minX, initialExpressX)

        // Finish warning: transitions to .running, signal progress reaches 1.0, express still hasn't jumped ahead.
        _ = section.advance(dt: 0.575, runnerHitbox: runner, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertEqual(section.expressState, .running)
        XCTAssertEqual(section.signal.warningProgress, 1.0, accuracy: 0.001)
        XCTAssertEqual(section.oncomingExpress?.minX, initialExpressX)

        // Next frame moves express leftward at >= max(240, referenceSpeed * 0.85)
        _ = section.advance(dt: 0.1, runnerHitbox: runner, runnerVelocityX: 300, runnerOnFloor: true)
        let movedX = section.oncomingExpress?.minX ?? initialExpressX
        XCTAssertLessThan(movedX, initialExpressX - 24)
    }

    // MARK: - 4. Safe Clearance & Near-Miss on L1/L2

    func testRunnerOnUpperTierClearsExpressWithNearMiss() {
        var section = SubwaySection.build(
            theme: .bangkokBTS,
            startX: 0,
            length: 1200,
            baseY: 50,
            referenceSpeed: 300,
            seed: 123
        )
        let baseY = section.baseY
        let triggerRunner = CGRect(x: 200, y: baseY + section.trainHeight, width: 20, height: 34)
        _ = section.advance(dt: 0.016, runnerHitbox: triggerRunner, runnerVelocityX: 300, runnerOnFloor: true)
        _ = section.advance(dt: SubwaySection.expressWarningDuration, runnerHitbox: triggerRunner, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertEqual(section.expressState, .running)

        // Place express just ahead of runner and stand on L1 roof (clearance == 0 <= 42 -> nearMiss: true).
        section.oncomingExpress?.minX = triggerRunner.minX + 10
        var events: [SubwayEvent] = []
        for _ in 0..<25 {
            events.append(contentsOf: section.advance(dt: 0.05, runnerHitbox: triggerRunner, runnerVelocityX: 0, runnerOnFloor: true))
        }
        XCTAssertEqual(section.expressState, .passed)
        XCTAssertTrue(events.contains(.expressPassed(nearMiss: true)))
        XCTAssertFalse(events.contains { if case .expressHitBounce = $0 { return true }; return false })
    }

    func testRunnerHighOnCatwalkClearsExpressWithoutNearMiss() {
        var section = SubwaySection.build(
            theme: .tokyoExpress,
            startX: 0,
            length: 1200,
            baseY: 50,
            referenceSpeed: 300,
            seed: 456
        )
        // L2 catwalk at baseY + 78 -> runner feet 50pt above express top (baseY + 38), > 42pt threshold.
        let highRunner = CGRect(x: 200, y: section.catwalkY + 10, width: 20, height: 34)
        _ = section.advance(dt: 0.016, runnerHitbox: highRunner, runnerVelocityX: 300, runnerOnFloor: true)
        _ = section.advance(dt: SubwaySection.expressWarningDuration, runnerHitbox: highRunner, runnerVelocityX: 300, runnerOnFloor: true)
        section.oncomingExpress?.minX = highRunner.minX + 10

        var events: [SubwayEvent] = []
        for _ in 0..<25 {
            events.append(contentsOf: section.advance(dt: 0.05, runnerHitbox: highRunner, runnerVelocityX: 0, runnerOnFloor: true))
        }
        XCTAssertEqual(section.expressState, .passed)
        XCTAssertTrue(events.contains(.expressPassed(nearMiss: false)))
    }

    // MARK: - 5. Forgiving Bounce Hit (Single Resolution)

    func testOncomingExpressHitEmitsForgivingBounceOnce() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 0,
            length: 1200,
            baseY: 40,
            referenceSpeed: 300,
            seed: 321
        )
        let l0Runner = CGRect(x: 220, y: section.baseY, width: 20, height: 34)
        _ = section.advance(dt: 0.016, runnerHitbox: l0Runner, runnerVelocityX: 300, runnerOnFloor: true)
        _ = section.advance(dt: SubwaySection.expressWarningDuration, runnerHitbox: l0Runner, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertEqual(section.expressState, .running)

        // Position express directly overlapping the runner on L0.
        section.oncomingExpress?.minX = l0Runner.minX + 5
        let firstEvents = section.advance(dt: 0.016, runnerHitbox: l0Runner, runnerVelocityX: 300, runnerOnFloor: true)
        let expectedLiftY = section.baseY + section.trainHeight + 16
        XCTAssertEqual(section.expressState, .hitResolved)
        XCTAssertTrue(firstEvents.contains(.expressHitBounce(suggestedLiftY: expectedLiftY)))
        XCTAssertFalse(section.signal.active)

        // Subsequent overlapping frames must NOT repeat the hit event.
        let secondEvents = section.advance(dt: 0.016, runnerHitbox: l0Runner, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertFalse(secondEvents.contains { if case .expressHitBounce = $0 { return true }; return false })
    }

    // MARK: - 6. Steam Grate Boost & Rail Clack

    func testSteamGrateBoostEmittedOnL0Overlap() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 0,
            length: 1200,
            baseY: 20,
            referenceSpeed: 300,
            seed: 77
        )
        guard let grate = section.steamGrates.first else {
            return XCTFail("Expected at least one steam grate")
        }

        let runnerOnGrate = CGRect(x: grate.minX + 4, y: section.baseY, width: 18, height: 34)
        let events = section.advance(dt: 0.016, runnerHitbox: runnerOnGrate, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertTrue(events.contains(.steamGrateBoost(velocityY: grate.boostVelocityY)))

        // Cooldown prevents spamming every frame on the same grate.
        let immediateRetry = section.advance(dt: 0.016, runnerHitbox: runnerOnGrate, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertFalse(immediateRetry.contains(.steamGrateBoost(velocityY: grate.boostVelocityY)))

        // After cooldown expires, grate can boost again.
        let afterCooldown = section.advance(dt: SubwaySection.grateCooldownDuration, runnerHitbox: runnerOnGrate, runnerVelocityX: 300, runnerOnFloor: true)
        XCTAssertTrue(afterCooldown.contains(.steamGrateBoost(velocityY: grate.boostVelocityY)))
    }

    func testRailClackCadenceWhileGroundedOnCar() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 0,
            length: 1200,
            baseY: 0,
            referenceSpeed: 300,
            seed: 55
        )
        guard let car = section.cars.first else {
            return XCTFail("Expected at least one car")
        }

        var clackCount = 0
        let steps = 10
        let dt = 0.1
        for step in 0..<steps {
            let currentCar = section.cars[0]
            let runner = CGRect(x: currentCar.minX + 20, y: currentCar.deckY, width: 18, height: 34)
            let events = section.advance(dt: dt, runnerHitbox: runner, runnerVelocityX: 300, runnerOnFloor: true)
            if events.contains(.railClack) {
                clackCount += 1
            }
            if step == 0 {
                XCTAssertGreaterThan(currentCar.minX, car.minX - 1)
            }
        }
        // In 1.0s with 0.48s interval, expect exactly 2 clacks.
        XCTAssertEqual(clackCount, 2)
    }

    func testLongSubwayHasTwoExpressWavesAndScaledTiers() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 1000,
            length: 2400,
            baseY: 60,
            referenceSpeed: 500,
            seed: 42
        )
        XCTAssertGreaterThanOrEqual(section.cars.count, 5)
        XCTAssertGreaterThanOrEqual(section.steamGrates.count, 3)
        XCTAssertEqual(section.catwalkRects.count, 4)

        var warningCount = 0
        var runnerX: CGFloat = 1150
        for _ in 0..<300 {
            let box = CGRect(x: runnerX - 8, y: 140, width: 16, height: 18) // safe on L2 catwalk
            let events = section.advance(dt: 1.0 / 60.0, runnerHitbox: box, runnerVelocityX: 500, runnerOnFloor: false)
            for event in events {
                if case .expressWarningStarted = event { warningCount += 1 }
            }
            runnerX += 500.0 / 60.0
            if runnerX > section.maxX { break }
        }
        XCTAssertEqual(warningCount, 2, "Long subway theatres should telegraph 2 oncoming express waves")
    }

    func testLongSubwayPlacesThirdRailsClearOfGratesAndShocksOnL0() {
        var section = SubwaySection.build(
            theme: .newYorkElevated,
            startX: 1000,
            length: 2400,
            baseY: 60,
            referenceSpeed: 500,
            seed: 42
        )
        XCTAssertFalse(section.thirdRails.isEmpty, "Long NY subway theatres must include live third-rail hazards")
        for rail in section.thirdRails {
            for grate in section.steamGrates {
                let separated = rail.minX > grate.maxX + 60 || rail.maxX < grate.minX - 60
                XCTAssertTrue(separated, "Third rail must never overlap or crowd a steam grate")
            }
        }

        guard let firstRail = section.thirdRails.first else { return XCTFail("Expected third rail") }
        let groundedBox = CGRect(x: firstRail.minX + 10, y: section.baseY, width: 16, height: 32)
        let groundedEvents = section.advance(dt: 1.0 / 60.0, runnerHitbox: groundedBox, runnerVelocityX: 0, runnerOnFloor: true)
        XCTAssertTrue(groundedEvents.contains(.thirdRailShock), "Touching live third rail on L0 must emit .thirdRailShock")

        let jumpedBox = CGRect(x: firstRail.minX + 10, y: section.baseY + 24, width: 16, height: 32)
        let jumpedEvents = section.advance(dt: 1.0 / 60.0, runnerHitbox: jumpedBox, runnerVelocityX: 0, runnerOnFloor: false)
        XCTAssertFalse(jumpedEvents.contains(.thirdRailShock), "Jumping over a live third rail must stay safe")
    }
}
