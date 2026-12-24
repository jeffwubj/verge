import Foundation
import GameKit
import Observation
#if DEBUG
import os
#endif
import UIKit

/// The two Game Center leaderboards. Both rank run distance in whole meters, higher is better.
///
/// The raw values are the leaderboard IDs that must exist in App Store Connect. The daily board
/// is a recurring leaderboard; its reset time must be 00:00 UTC so it rolls over with
/// `RunMode.todayDateKey`, which also keys the daily map by the UTC date.
enum GameCenterLeaderboard: String, CaseIterable, Sendable {
    /// Classic, all-time.
    case endlessDistance = "net.hyperpurity.offtheclock.endless.distance"
    /// Recurring, resets daily at 00:00 UTC.
    case dailyDistance = "net.hyperpurity.offtheclock.daily.distance"

    /// The board a run in `mode` is ranked on.
    static func board(for mode: RunMode) -> GameCenterLeaderboard {
        mode.isDaily ? .dailyDistance : .endlessDistance
    }
}

/// Pure rules for whether and where a finished run is submitted. Kept free of GameKit so the
/// decision is unit tested without a Game Center login.
enum GameCenterSubmission {
    /// The board to submit to, or `nil` when the run must not be submitted: signed out, or a
    /// distance that is not a positive number of meters.
    static func leaderboard(distance: Int, mode: RunMode, isAuthenticated: Bool) -> GameCenterLeaderboard? {
        guard isAuthenticated, distance > 0 else { return nil }
        return GameCenterLeaderboard.board(for: mode)
    }
}

/// The GameKit calls the manager makes, behind a seam so tests can stand in a fake.
@MainActor
protocol GameCenterService: AnyObject {
    var isAuthenticated: Bool { get }
    /// Installs the authentication handler. GameKit calls it with a view controller when the
    /// player has to sign in, and again with `nil` once authentication settles.
    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void)
    func submitScore(_ score: Int, leaderboardID: String) async throws
    /// Opens one leaderboard. `present` is only used on iOS 17, where the game still
    /// has to show the leaderboard view controller itself.
    func showLeaderboard(id: String, present: @escaping @MainActor (UIViewController) -> Void)
    /// True while Game Center is showing the leaderboard the last `showLeaderboard` call asked for.
    var isShowingLeaderboard: Bool { get }
}

/// Live GameKit implementation. Failures are reported to the caller, never thrown into the game.
@MainActor
final class LiveGameCenterService: GameCenterService {
    var isAuthenticated: Bool {
        GKLocalPlayer.local.isAuthenticated
    }

    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void) {
        GKLocalPlayer.local.authenticateHandler = { viewController, error in
            // GameKit documents the handler as running on the main thread; hop anyway if not.
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    handler(viewController, error)
                }
            } else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        handler(viewController, error)
                    }
                }
            }
        }
    }

    func submitScore(_ score: Int, leaderboardID: String) async throws {
        try await GKLeaderboard.submitScore(
            score,
            context: 0,
            player: GKLocalPlayer.local,
            leaderboardIDs: [leaderboardID]
        )
    }

    var isShowingLeaderboard: Bool {
        if #available(iOS 18.0, *) {
            return GKAccessPoint.shared.isPresentingGameCenter
        }
        return GameCenterManager.topViewController() is GKGameCenterViewController
    }

    func showLeaderboard(id: String, present: @escaping @MainActor (UIViewController) -> Void) {
        if #available(iOS 18.0, *) {
            // iOS 26 replaced GKGameCenterViewController with the access-point dashboard.
            // trigger opens the dashboard as if the player tapped the access point, and the
            // access point has to be active for that tap to do anything. The banner is shown
            // only while the dashboard is up, then hidden again so it does not cover the HUD.
            let accessPoint = GKAccessPoint.shared
            if let window = GameCenterManager.topViewController()?.view.window {
                accessPoint.parentWindow = window
            }
            accessPoint.isActive = true
            accessPoint.trigger(
                leaderboardID: id,
                playerScope: .global,
                timeScope: .allTime
            ) {
                Task { @MainActor in
                    GKAccessPoint.shared.isActive = false
                }
            }
            // The completion handler has been reported not to fire on some iOS 26 builds.
            // Hide the banner once the dashboard is gone even if that handler stays silent.
            Task { @MainActor in
                var sawDashboard = false
                for _ in 0..<40 {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if GKAccessPoint.shared.isPresentingGameCenter {
                        sawDashboard = true
                    } else if sawDashboard {
                        break
                    }
                }
                GKAccessPoint.shared.isActive = false
            }
        } else {
            present(Self.makeLeaderboardController(id: id))
        }
    }

    /// iOS 17 only. Newer systems open the leaderboard through `GKAccessPoint`.
    @available(iOS, deprecated: 26.0, message: "Used only on iOS 17, where GKAccessPoint cannot open one leaderboard.")
    private static func makeLeaderboardController(id: String) -> GKGameCenterViewController {
        GKGameCenterViewController(leaderboardID: id, playerScope: .global, timeScope: .allTime)
    }
}

/// Optional Game Center sign-in and leaderboard submission for the distance boards.
///
/// The game is fully playable signed out or offline: every GameKit failure is swallowed, local
/// `UserDefaults` records stay the source of truth, and nothing here blocks or delays gameplay.
/// The Game Center sign-in screen is only shown while the game is on the menu or the result
/// card; a request that arrives mid-run waits until the run ends.
@MainActor
@Observable
final class GameCenterManager {
    static let shared = GameCenterManager()

    /// Shows a Game Center screen (sign-in or leaderboard) to the player.
    typealias Presenter = @MainActor (UIViewController) -> Void
    /// Shows a short explanation when a leaderboard tap cannot open Game Center.
    typealias NoticePresenter = @MainActor (_ title: String, _ message: String) -> Void

    private(set) var isAuthenticated = false

    @ObservationIgnored private let service: GameCenterService
    @ObservationIgnored private var present: Presenter = GameCenterManager.presentOnTopViewController
    @ObservationIgnored private let presentNotice: NoticePresenter
    /// False while a run is in progress (playing or paused).
    @ObservationIgnored private var canPresentSignIn = true
    /// Sign-in screen GameKit asked for during a run, shown once the run ends.
    @ObservationIgnored private var deferredSignIn: UIViewController?
    @ObservationIgnored private var isAuthenticating = false
    /// True after the player taps the leaderboard while signed out, until that tap is explained.
    @ObservationIgnored private var explainsFailedSignIn = false
    /// True once this tap has already put a sign-in screen or an explanation on screen.
    @ObservationIgnored private var signInTapHandled = false
    /// Keeps the leaderboard screen's delegate alive; the view controller holds it weakly.
    @ObservationIgnored private let leaderboardDelegate = LeaderboardDismissDelegate()
    #if DEBUG
    @ObservationIgnored private static let log = Logger(subsystem: "net.hyperpurity.offtheclock", category: "gamecenter")
    #endif

    /// `nil` uses live GameKit. A default argument cannot build the main-actor service, so the
    /// fallback lives in the body.
    init(service: GameCenterService? = nil, presentNotice: NoticePresenter? = nil) {
        self.service = service ?? LiveGameCenterService()
        self.presentNotice = presentNotice ?? GameCenterManager.presentNoticeOnTopViewController
    }

    // MARK: - Authentication

    /// Starts Game Center authentication. Safe to call more than once; `present` shows whatever
    /// sign-in screen GameKit asks for, whenever it asks, as long as no run is in progress.
    /// Declining, being offline, or an unsigned build simply leaves the game signed out.
    func authenticate(present: @escaping Presenter) {
        self.present = present
        authenticate()
    }

    private func authenticate() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        service.setAuthenticateHandler { [weak self] viewController, error in
            self?.handleAuthentication(viewController: viewController, error: error)
        }
    }

    private func handleAuthentication(viewController: UIViewController?, error: Error?) {
        if let viewController {
            if canPresentSignIn {
                present(viewController)
                signInTapHandled = true
                explainsFailedSignIn = false
            } else {
                deferredSignIn = viewController
            }
        }
        #if DEBUG
        if let error {
            Self.log.debug("Game Center authentication: \(error.localizedDescription, privacy: .public)")
        }
        #endif
        refreshAuthentication()
        // A signed-out tap used to end here with no screen and no message. GameKit calls back
        // with no view controller when it will not show sign-in, including after the player has
        // already dismissed it. Tell the player instead of leaving the tap silent.
        if explainsFailedSignIn, viewController == nil, !isAuthenticated {
            explainsFailedSignIn = false
            signInTapHandled = true
            presentNotice(L10n.leaderboardSignInTitle, L10n.leaderboardSignInMessage)
        }
    }

    private func refreshAuthentication() {
        let authenticated = service.isAuthenticated
        if isAuthenticated != authenticated {
            isAuthenticated = authenticated
        }
        if authenticated {
            deferredSignIn = nil
        }
    }

    /// Called by the app whenever the game phase changes. Sign-in is only shown on the menu or
    /// the result card so it never covers an active run.
    func setGameplayActive(_ active: Bool) {
        canPresentSignIn = !active
        guard canPresentSignIn, let pending = deferredSignIn else { return }
        deferredSignIn = nil
        guard !service.isAuthenticated else { return }
        present(pending)
    }

    // MARK: - Submission

    /// Submits a finished run's distance to the board for its mode. Does nothing when signed out
    /// or when the distance is not positive, and ignores submission errors.
    func submit(distance: Int, mode: RunMode) {
        refreshAuthentication()
        guard let board = GameCenterSubmission.leaderboard(
            distance: distance, mode: mode, isAuthenticated: isAuthenticated
        ) else { return }
        let service = self.service
        Task {
            do {
                try await service.submitScore(distance, leaderboardID: board.rawValue)
            } catch {
                #if DEBUG
                Self.log.debug("Game Center submit to \(board.rawValue, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                #endif
            }
        }
    }

    // MARK: - Leaderboard UI

    /// Opens the leaderboard for `mode`. When signed out, asks Game Center to sign in instead.
    /// If Game Center shows neither the sign-in screen nor the leaderboard, the player gets a
    /// short explanation rather than a tap that appears to do nothing.
    func showLeaderboard(for mode: RunMode) {
        refreshAuthentication()
        guard isAuthenticated else {
            explainsFailedSignIn = true
            signInTapHandled = false
            requestSignIn()
            explainSignInIfStillMissing()
            return
        }
        service.showLeaderboard(id: GameCenterLeaderboard.board(for: mode).rawValue) { [leaderboardDelegate] controller in
            if let leaderboard = controller as? GKGameCenterViewController {
                leaderboard.gameCenterDelegate = leaderboardDelegate
            }
            self.present(controller)
        }
        explainIfLeaderboardDidNotOpen()
    }

    /// Re-runs authentication so GameKit can offer the sign-in screen to a signed-out player.
    private func requestSignIn() {
        guard canPresentSignIn else {
            explainsFailedSignIn = false
            signInTapHandled = true
            presentNotice(L10n.leaderboardSignInTitle, L10n.leaderboardSignInMessage)
            return
        }
        if let pending = deferredSignIn {
            deferredSignIn = nil
            present(pending)
            signInTapHandled = true
            explainsFailedSignIn = false
            return
        }
        isAuthenticating = false
        authenticate()
    }

    /// GameKit does not always call the authentication handler again. If the tap is still
    /// unanswered, explain that Game Center is signed out.
    private func explainSignInIfStillMissing() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            refreshAuthentication()
            guard explainsFailedSignIn, !signInTapHandled, !isAuthenticated else { return }
            explainsFailedSignIn = false
            signInTapHandled = true
            presentNotice(L10n.leaderboardSignInTitle, L10n.leaderboardSignInMessage)
        }
    }

    /// The access-point dashboard can fail without an error. If it never appears, say so.
    private func explainIfLeaderboardDidNotOpen() {
        let service = self.service
        Task { @MainActor in
            for _ in 0..<8 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if service.isShowingLeaderboard { return }
            }
            guard !service.isShowingLeaderboard else { return }
            presentNotice(L10n.leaderboardUnavailableTitle, L10n.leaderboardUnavailableMessage)
        }
    }

    // MARK: - Presentation host

    /// Default presenter: modally on the front-most view controller of the active window scene.
    /// Does nothing when there is no window yet rather than crashing.
    static func presentOnTopViewController(_ viewController: UIViewController) {
        guard let host = presentationHost() else { return }
        host.present(viewController, animated: true)
    }

    /// Default explanation when a leaderboard tap cannot open Game Center.
    static func presentNoticeOnTopViewController(title: String, message: String) {
        guard let host = presentationHost() else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L10n.cityPackClose, style: .cancel))
        host.present(alert, animated: true)
    }

    /// The controller that can present, including when the current top controller is dismissing.
    private static func presentationHost() -> UIViewController? {
        guard var host = topViewController() else { return nil }
        while host.presentedViewController != nil || host.isBeingDismissed {
            guard let parent = host.presentingViewController else { break }
            host = parent
        }
        return host
    }

    /// The front-most view controller of the active window scene, if any.
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              var top = window.rootViewController else { return nil }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// Dismisses the leaderboard screen when the player taps Done. The protocol is deprecated in the
/// iOS 26 SDK together with `GKGameCenterViewController`, which the game still uses (see
/// `GameCenterManager.showLeaderboard(for:)`).
@MainActor
private final class LeaderboardDismissDelegate: NSObject {
    // The conformance lives in an extension below to keep the declaration itself clean.
}

extension LeaderboardDismissDelegate: GKGameCenterControllerDelegate {
    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        MainActor.assumeIsolated {
            gameCenterViewController.dismiss(animated: true)
        }
    }
}
