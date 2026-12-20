import SwiftUI
import UIKit

@main
struct VergeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Before the first view reads any string, so a debug `--language=` launch is honored.
        L10n.applyLaunchArguments()
    }

    var body: some Scene {
        WindowGroup {
            GameContainerView()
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
