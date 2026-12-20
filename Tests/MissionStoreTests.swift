import XCTest
@testable import Verge

@MainActor
final class MissionStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "net.hyperpurity.offtheclock.tests.missions.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        if let suiteName {
            defaults?.removePersistentDomain(forName: suiteName)
        }
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testInitialThreeUniqueActiveMissions() {
        let store = MissionStore(defaults: defaults)

        XCTAssertEqual(store.activeMissions.count, MissionStore.activeMissionCount)
        XCTAssertEqual(Set(store.activeMissions.map(\.kind)).count, MissionStore.activeMissionCount)
        XCTAssertEqual(Set(store.activeMissions.map(\.id)).count, MissionStore.activeMissionCount)
        XCTAssertTrue(store.activeMissions.allSatisfy { $0.current == 0 && !$0.isCompleted })
        XCTAssertEqual(store.totalXP, 0)
        XCTAssertEqual(store.level, 1)
        XCTAssertEqual(store.totalCompletedMissions, 0)
        XCTAssertEqual(store.totalDistanceMeters, 0)
    }

    func testRecordPerfectJumpCompletesMissionAwardsXPAndEnqueuesToast() throws {
        let store = MissionStore(defaults: defaults)
        let mission = try XCTUnwrap(store.activeMissions.first { $0.kind == .perfectJumpsInRun })

        store.recordPerfectJump(count: mission.target - 1)
        XCTAssertEqual(store.totalXP, 0)
        XCTAssertNil(store.popNextToast())

        store.recordPerfectJump(count: 1)
        let updated = try XCTUnwrap(store.activeMissions.first { $0.id == mission.id })
        XCTAssertTrue(updated.isCompleted)
        XCTAssertEqual(store.totalXP, mission.xpReward)
        XCTAssertEqual(store.totalCompletedMissions, 1)

        let toast = try XCTUnwrap(store.popNextToast())
        XCTAssertTrue(toast.contains(mission.shortTitle))
        XCTAssertTrue(toast.contains("\(mission.xpReward) XP"))
        XCTAssertNil(store.popNextToast())

        // Subsequent calls must not double-award the already completed mission.
        store.recordPerfectJump(count: 5)
        XCTAssertEqual(store.totalXP, mission.xpReward)
        XCTAssertEqual(store.totalCompletedMissions, 1)
    }

    func testRecordDashSmashAdvancesDashSmashesMission() throws {
        let store = MissionStore(defaults: defaults)

        // Complete the first active mission (.perfectJumpsInRun) and finish run to rotate .dashSmashes in.
        store.recordPerfectJump(count: MissionKind.perfectJumpsInRun.defaultTarget)
        store.finishRun(
            distanceMeters: 50,
            maxCombo: 2,
            perfectJumps: MissionKind.perfectJumpsInRun.defaultTarget,
            slides: 0,
            dashes: 0,
            theme: .classic
        )

        let smashMission = try XCTUnwrap(store.activeMissions.first { $0.kind == .dashSmashes })
        XCTAssertEqual(smashMission.current, 0)

        store.recordDashSmash(count: 1)
        let afterOne = try XCTUnwrap(store.activeMissions.first { $0.id == smashMission.id })
        XCTAssertEqual(afterOne.current, 1)
        XCTAssertFalse(afterOne.isCompleted)

        let remaining = max(1, smashMission.target - 1)
        store.recordDashSmash(count: remaining)
        let afterComplete = try XCTUnwrap(store.activeMissions.first { $0.id == smashMission.id })
        XCTAssertTrue(afterComplete.isCompleted)
        XCTAssertEqual(afterComplete.current, smashMission.target)
    }

    func testRecordRunUpdateUpdatesRainComboOnlyInRainTheme() throws {
        let store = MissionStore(defaults: defaults)

        // Rotate both .dashSmashes and .rainCombo into active slots.
        store.recordPerfectJump(count: MissionKind.perfectJumpsInRun.defaultTarget)
        store.recordOverheadSlide(count: MissionKind.slidesUnderOverhead.defaultTarget)
        store.finishRun(
            distanceMeters: 20,
            maxCombo: 0,
            perfectJumps: MissionKind.perfectJumpsInRun.defaultTarget,
            slides: MissionKind.slidesUnderOverhead.defaultTarget,
            dashes: 0,
            theme: .classic
        )

        let rainMission = try XCTUnwrap(store.activeMissions.first { $0.kind == .rainCombo })
        XCTAssertEqual(rainMission.current, 0)

        for nonRainTheme in [GameTheme.classic, .dusk, .cyber, .aurora, .crimson, .abyss] {
            store.recordRunUpdate(distanceMeters: 30, combo: 4, theme: nonRainTheme)
            let unchanged = try XCTUnwrap(store.activeMissions.first { $0.id == rainMission.id })
            XCTAssertEqual(unchanged.current, 0, "Expected \(nonRainTheme) not to advance rainCombo")
        }

        store.recordRunUpdate(distanceMeters: 40, combo: 3, theme: .rain)
        let progressed = try XCTUnwrap(store.activeMissions.first { $0.id == rainMission.id })
        XCTAssertEqual(progressed.current, 3)

        store.recordRunUpdate(distanceMeters: 50, combo: rainMission.target, theme: .rain)
        let completed = try XCTUnwrap(store.activeMissions.first { $0.id == rainMission.id })
        XCTAssertTrue(completed.isCompleted)
    }

    func testFinishRunAccumulatesTotalDistanceAndRotatesCompletedSlots() throws {
        let store = MissionStore(defaults: defaults)
        let initialPerfect = try XCTUnwrap(store.activeMissions.first { $0.kind == .perfectJumpsInRun })
        let initialSlide = try XCTUnwrap(store.activeMissions.first { $0.kind == .slidesUnderOverhead })

        // Complete perfectJumpsInRun, partially advance slidesUnderOverhead.
        store.recordPerfectJump(count: initialPerfect.target)
        store.recordOverheadSlide(count: 2)

        store.finishRun(
            distanceMeters: 180,
            maxCombo: 3,
            perfectJumps: initialPerfect.target,
            slides: 2,
            dashes: 1,
            theme: .classic
        )

        XCTAssertEqual(store.totalDistanceMeters, 180)
        XCTAssertEqual(store.activeMissions.count, MissionStore.activeMissionCount)
        XCTAssertFalse(store.activeMissions.contains { $0.id == initialPerfect.id })
        XCTAssertEqual(Set(store.activeMissions.map(\.kind)).count, MissionStore.activeMissionCount)

        // Uncompleted per-run mission resets to 0 after run finishes.
        let reloadedSlide = try XCTUnwrap(store.activeMissions.first { $0.id == initialSlide.id })
        XCTAssertEqual(reloadedSlide.current, 0)

        store.finishRun(
            distanceMeters: 220,
            maxCombo: 1,
            perfectJumps: 0,
            slides: 0,
            dashes: 0,
            theme: .dusk
        )
        XCTAssertEqual(store.totalDistanceMeters, 400)
    }

    func testPersistenceReloadAcrossTwoInstances() throws {
        let first = MissionStore(defaults: defaults)
        first.recordPerfectJump(count: MissionKind.perfectJumpsInRun.defaultTarget)
        first.recordRunUpdate(distanceMeters: 120, combo: 2, theme: .classic)
        first.finishRun(
            distanceMeters: 120,
            maxCombo: 2,
            perfectJumps: MissionKind.perfectJumpsInRun.defaultTarget,
            slides: 0,
            dashes: 0,
            theme: .classic
        )

        let second = MissionStore(defaults: defaults)
        XCTAssertEqual(second.activeMissions, first.activeMissions)
        XCTAssertEqual(second.totalXP, first.totalXP)
        XCTAssertEqual(second.totalCompletedMissions, first.totalCompletedMissions)
        XCTAssertEqual(second.totalDistanceMeters, first.totalDistanceMeters)
        XCTAssertEqual(second.level, first.level)
    }

    func testResetAllClearsProgressAndReseeds() {
        let store = MissionStore(defaults: defaults)
        store.recordPerfectJump(count: MissionKind.perfectJumpsInRun.defaultTarget)
        store.finishRun(
            distanceMeters: 300,
            maxCombo: 4,
            perfectJumps: MissionKind.perfectJumpsInRun.defaultTarget,
            slides: 0,
            dashes: 0,
            theme: .classic
        )

        XCTAssertGreaterThan(store.totalXP, 0)
        XCTAssertGreaterThan(store.totalCompletedMissions, 0)
        XCTAssertGreaterThan(store.totalDistanceMeters, 0)

        store.resetAll()

        XCTAssertEqual(store.totalXP, 0)
        XCTAssertEqual(store.level, 1)
        XCTAssertEqual(store.totalCompletedMissions, 0)
        XCTAssertEqual(store.totalDistanceMeters, 0)
        XCTAssertNil(store.popNextToast())
        XCTAssertEqual(store.activeMissions.count, MissionStore.activeMissionCount)
        XCTAssertEqual(Set(store.activeMissions.map(\.kind)).count, MissionStore.activeMissionCount)
        XCTAssertTrue(store.activeMissions.allSatisfy { $0.current == 0 && !$0.isCompleted })

        let reloaded = MissionStore(defaults: defaults)
        XCTAssertEqual(reloaded.totalXP, 0)
        XCTAssertEqual(reloaded.totalCompletedMissions, 0)
        XCTAssertEqual(reloaded.totalDistanceMeters, 0)
        XCTAssertEqual(reloaded.activeMissions, store.activeMissions)
    }
}
