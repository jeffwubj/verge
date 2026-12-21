import SwiftUI

/// Shared sizing for landscape phone overlays: readable type, 40 pt taps, and
/// compact fallbacks when Dynamic Island insets or long translations eat width.
enum LandscapeLayout {
    static let minTap: CGFloat = 40
    static let hudButton: CGFloat = 40
    static let menuIcon: CGFloat = 36
    static let readableCaption: CGFloat = 10
    static let readableMicro: CGFloat = 10.5
}

extension View {
    /// Keeps HUD numerals on one line so a two-digit distance cannot wrap inside the telemetry card.
    func hudSingleLine(minScale: CGFloat = 0.72) -> some View {
        self
            .lineLimit(1)
            .minimumScaleFactor(minScale)
            .fixedSize(horizontal: true, vertical: false)
    }
}
