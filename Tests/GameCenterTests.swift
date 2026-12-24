import GameKit
import UIKit
import XCTest
@testable import Verge

@MainActor
final class GameCenterTests: XCTestCase {
    private let daily = RunMode.daily(dateKey: "2026-12-24")

    // MARK: - Pure submission decision

    func testLeaderboardIDsMatchAppStoreConnect() {
        XCTAssertEqual(GameCenterLeaderboard.endlessDistance.rawValue, "net.hyperpurity.offtheclock.endless.distance")
        XCTAssertEqual(GameCenterLeaderboard.dailyDistance.rawValue, "net.hyperpurity.offtheclock.daily.distance")
        XCTAssertEqual(GameCenterLeaderboard.allCases.count, 2, "The game ships exactly two leaderboards")
    }

    func testEndlessRunGoesToEndlessBoardAndDailyRunToDailyBoard() {
        XCTAssertEqual(GameCenterSubmission.leaderboard(distance: 1284, mode: .endless, isAuthenticated: true), .endlessDistance)
        XCTAssertEqual(GameCenterSubmission.leaderboard(distance: 1284, mode: daily, isAuthenticated: true), .dailyDistance)
        XCTAssertEqual(GameCenterLeaderboard.board(for: .endless), .endlessDistance)
        XCTAssertEqual(GameCenterLeaderboard.board(for: daily), .dailyDistance)
    }

    func testSignedOutRunsAreNeverSubmitted() {
        XCTAssertNil(GameCenterSubmission.leaderboard(distance: 1284, mode: .endless, isAuthenticated: false))
        XCTAssertNil(GameCenterSubmission.leaderboard(distance: 1284, mode: daily, isAuthenticated: false))
    }

    func testNonPositiveDistanceIsNeverSubmitted() {
        for mode in [RunMode.endless, daily] {
            XCTAssertNil(GameCenterSubmission.leaderboard(distance: 0, mode: mode, isAuthenticated: true), "\(mode)")
            XCTAssertNil(GameCenterSubmission.leaderboard(distance: -5, mode: mode, isAuthenticated: true), "\(mode)")
            XCTAssertNotNil(GameCenterSubmission.leaderboard(distance: 1, mode: mode, isAuthenticated: true), "\(mode)")
        }
    }

    // MARK: - Manager through the GameKit seam

    func testManagerSubmitsOnlySignedInPositiveRunsToTheModeBoard() async {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)

        manager.submit(distance: 900, mode: .endless)
        XCTAssertTrue(service.submissions.isEmpty, "Signed out: nothing is sent")

        service.authenticated = true
        manager.submit(distance: 0, mode: .endless)
        manager.submit(distance: 731, mode: .endless)
        manager.submit(distance: 412, mode: daily)
        await service.waitForSubmissions(count: 2)

        XCTAssertEqual(service.submissions.map(\.score), [731, 412])
        XCTAssertEqual(service.submissions.map(\.leaderboardID), [
            GameCenterLeaderboard.endlessDistance.rawValue,
            GameCenterLeaderboard.dailyDistance.rawValue
        ])
    }

    func testManagerSwallowsSubmissionFailures() async {
        let service = FakeGameCenterService()
        service.authenticated = true
        service.submitError = URLError(.notConnectedToInternet)
        let manager = GameCenterManager(service: service)

        manager.submit(distance: 500, mode: .endless)
        await service.waitForSubmissions(count: 1)
        XCTAssertTrue(manager.isAuthenticated, "A failed submit leaves the game signed in and playable")
    }

    func testAuthenticationFailureLeavesGameSignedOut() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)

        manager.authenticate { _ in }
        manager.authenticate { _ in }
        XCTAssertEqual(service.handlerInstallCount, 1, "Authenticating twice installs one handler")

        service.fire(viewController: nil, error: URLError(.notConnectedToInternet))
        XCTAssertFalse(manager.isAuthenticated)
    }

    func testAuthenticationTracksGameCenterState() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)
        manager.authenticate { _ in }

        service.authenticated = true
        service.fire(viewController: nil, error: nil)
        XCTAssertTrue(manager.isAuthenticated)

        service.authenticated = false
        service.fire(viewController: nil, error: nil)
        XCTAssertFalse(manager.isAuthenticated, "Signing out of Game Center is picked up")
    }

    func testSignInScreenWaitsUntilTheRunEnds() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)
        var presented: [UIViewController] = []

        manager.authenticate { presented.append($0) }
        manager.setGameplayActive(true)
        let signIn = UIViewController()
        service.fire(viewController: signIn, error: nil)
        XCTAssertTrue(presented.isEmpty, "Sign-in must not cover an active run")

        manager.setGameplayActive(true)
        XCTAssertTrue(presented.isEmpty, "Pausing is still mid-run")

        manager.setGameplayActive(false)
        XCTAssertEqual(presented.count, 1, "Held sign-in shows once the run ends")
        XCTAssertTrue(presented.first === signIn)

        manager.setGameplayActive(false)
        XCTAssertEqual(presented.count, 1, "A held sign-in is shown only once")
    }

    func testSignInScreenShowsRightAwayOutsideARun() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)
        var presented: [UIViewController] = []

        manager.authenticate { presented.append($0) }
        manager.setGameplayActive(false)
        let signIn = UIViewController()
        service.fire(viewController: signIn, error: nil)
        XCTAssertTrue(presented.first === signIn)
    }

    func testHeldSignInIsDroppedWhenThePlayerSignedInMeanwhile() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)
        var presented: [UIViewController] = []

        manager.authenticate { presented.append($0) }
        manager.setGameplayActive(true)
        service.fire(viewController: UIViewController(), error: nil)
        service.authenticated = true
        service.fire(viewController: nil, error: nil)
        manager.setGameplayActive(false)

        XCTAssertTrue(presented.isEmpty)
        XCTAssertTrue(manager.isAuthenticated)
    }

    func testLeaderboardButtonSignedOutAsksForSignInWithoutCrashing() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service)
        var presented: [UIViewController] = []
        manager.authenticate { presented.append($0) }

        manager.showLeaderboard(for: .endless)
        XCTAssertEqual(service.handlerInstallCount, 2, "Signed out: ask Game Center to sign in again")

        let signIn = UIViewController()
        service.fire(viewController: signIn, error: nil)
        XCTAssertTrue(presented.first === signIn)
        XCTAssertTrue(service.submissions.isEmpty)
    }

    func testLeaderboardButtonSignedInOpensTheBoardForTheMode() {
        let service = FakeGameCenterService()
        service.authenticated = true
        let manager = GameCenterManager(service: service)
        var presented: [UIViewController] = []
        manager.authenticate { presented.append($0) }

        manager.showLeaderboard(for: daily)
        XCTAssertEqual(service.shownLeaderboardIDs, [GameCenterLeaderboard.dailyDistance.rawValue])
        XCTAssertEqual(service.handlerInstallCount, 1, "Signed in: no new sign-in request")
        XCTAssertTrue(presented.isEmpty, "The fake records the request; it does not present a screen")
    }

    func testLeaderboardButtonSignedOutDoesNotOpenABoard() {
        let service = FakeGameCenterService()
        let manager = GameCenterManager(service: service) { _, _ in }
        manager.authenticate { _ in }

        manager.showLeaderboard(for: .endless)
        XCTAssertTrue(service.shownLeaderboardIDs.isEmpty)
    }

    func testLeaderboardButtonExplainsWhenGameCenterOffersNoSignIn() {
        let service = FakeGameCenterService()
        var notices: [String] = []
        let manager = GameCenterManager(service: service) { title, _ in notices.append(title) }
        manager.authenticate { _ in }

        manager.showLeaderboard(for: .endless)
        service.fire(viewController: nil, error: URLError(.userAuthenticationRequired))

        XCTAssertEqual(notices, [L10n.leaderboardSignInTitle])
        XCTAssertTrue(service.shownLeaderboardIDs.isEmpty)
    }

    func testLeaderboardButtonDoesNotExplainWhenSignInScreenAppears() {
        let service = FakeGameCenterService()
        var notices: [String] = []
        var presented: [UIViewController] = []
        let manager = GameCenterManager(service: service) { title, _ in notices.append(title) }
        manager.authenticate { presented.append($0) }

        manager.showLeaderboard(for: .endless)
        let signIn = UIViewController()
        service.fire(viewController: signIn, error: nil)

        XCTAssertTrue(presented.first === signIn)
        XCTAssertTrue(notices.isEmpty)
    }

    func testLeaderboardButtonExplainsWhenTheDashboardNeverAppears() async {
        let service = FakeGameCenterService()
        service.authenticated = true
        service.showsLeaderboard = false
        var notices: [String] = []
        let manager = GameCenterManager(service: service) { title, _ in notices.append(title) }
        manager.authenticate { _ in }

        manager.showLeaderboard(for: .endless)
        await service.waitForNotice()

        XCTAssertEqual(service.shownLeaderboardIDs, [GameCenterLeaderboard.endlessDistance.rawValue])
        XCTAssertEqual(notices, [L10n.leaderboardUnavailableTitle])
    }

    func testLeaderboardStringsAreLocalizedInAllSixLanguages() {
        let saved = L10n.preferredLanguage
        defer { L10n.preferredLanguage = saved }
        var seen = Set<String>()
        for language in AppLanguage.allCases where language != .system {
            L10n.preferredLanguage = language
            XCTAssertFalse(L10n.leaderboardAction.isEmpty, "\(language)")
            XCTAssertFalse(L10n.leaderboardSignInTitle.isEmpty, "\(language)")
            XCTAssertFalse(L10n.leaderboardSignInMessage.isEmpty, "\(language)")
            XCTAssertFalse(L10n.leaderboardUnavailableTitle.isEmpty, "\(language)")
            XCTAssertFalse(L10n.leaderboardUnavailableMessage.isEmpty, "\(language)")
            seen.insert(L10n.leaderboardAction)
        }
        XCTAssertEqual(seen.count, 6, "Each language has its own leaderboard label")
    }
}

/// Stand-in for GameKit that records what the manager asks of it.
@MainActor
private final class FakeGameCenterService: GameCenterService {
    struct Submission: Equatable {
        let score: Int
        let leaderboardID: String
    }

    var authenticated = false
    var submitError: Error?
    /// When false, the manager should notice that the dashboard never appeared.
    var showsLeaderboard = true
    private(set) var submissions: [Submission] = []
    private(set) var handlerInstallCount = 0
    private(set) var shownLeaderboardIDs: [String] = []
    private var handler: (@MainActor (UIViewController?, Error?) -> Void)?

    var isAuthenticated: Bool { authenticated }
    var isShowingLeaderboard: Bool { showsLeaderboard && !shownLeaderboardIDs.isEmpty }

    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void) {
        handlerInstallCount += 1
        self.handler = handler
    }

    func submitScore(_ score: Int, leaderboardID: String) async throws {
        submissions.append(Submission(score: score, leaderboardID: leaderboardID))
        if let submitError { throw submitError }
    }

    func showLeaderboard(id: String, present: @escaping @MainActor (UIViewController) -> Void) {
        shownLeaderboardIDs.append(id)
    }

    func fire(viewController: UIViewController?, error: Error?) {
        handler?(viewController, error)
    }

    /// The manager submits from a detached task; yield until it lands or time runs out.
    func waitForSubmissions(count: Int) async {
        for _ in 0..<200 where submissions.count < count {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// The missing-dashboard explanation waits about two seconds before it is shown.
    func waitForNotice() async {
        try? await Task.sleep(nanoseconds: 3_500_000_000)
    }
}
