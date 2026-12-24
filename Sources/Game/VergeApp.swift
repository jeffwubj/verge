import SwiftUI
import UIKit

@main
struct VergeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Before the first view reads any string, so a debug `--language=` launch is honored.
        L10n.applyLaunchArguments()
        // Listens for purchases, refunds, and approvals for the whole app lifetime.
        Task { await CityPackStore.shared.start() }
    }

    var body: some Scene {
        WindowGroup {
            GameContainerView(cityPack: .shared)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(.dark)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        .landscape
    }
}
