import SwiftUI

/// The four one-thumb gestures the game understands.
public enum GestureCueKind: CaseIterable {
    case tap
    case swipeDown
    case swipeRight
    case swipeUp

    var title: String {
        switch self {
        case .tap: return L10n.gestureJumpTitle
        case .swipeDown: return L10n.gestureSlideTitle
        case .swipeRight: return L10n.gestureDashTitle
        case .swipeUp: return L10n.gestureFlightTitle
        }
    }

    var detail: String {
        switch self {
        case .tap: return L10n.gestureJumpDetail
        case .swipeDown: return L10n.gestureSlideDetail
        case .swipeRight: return L10n.gestureDashDetail
        case .swipeUp: return L10n.gestureFlightDetail
        }
    }

    /// Shorter detail for tight rows such as the game-over recap.
    var shortDetail: String {
        switch self {
        case .tap: return L10n.gestureJumpDetailShort
        case .swipeDown: return L10n.gestureSlideDetailShort
        case .swipeRight: return L10n.gestureDashDetailShort
        case .swipeUp: return L10n.gestureFlightDetailShort
        }
    }
}

/// Looping animated touch dot that demonstrates a gesture: a pulsing dot for a tap,
/// or a dot travelling down / right / up with a short fading trail for a swipe.
///
/// Purely decorative; callers keep it hit-test disabled so it never swallows a jump tap.
public struct GestureCueDot: View {
    public let kind: GestureCueKind
    public var tint: Color = .white
    public var size: CGFloat = 34

    public init(kind: GestureCueKind, tint: Color = .white, size: CGFloat = 34) {
        self.kind = kind
        self.tint = tint
        self.size = size
    }

    /// One full demonstration loop, in seconds.
    private let period: Double = 1.5

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = (t.truncatingRemainder(dividingBy: period)) / period
            canvas(phase: phase)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func canvas(phase: Double) -> some View {
        let dot = size * 0.30
        let travel = size * 0.52
        ZStack {
            switch kind {
            case .tap:
                // Ring expands and fades while the dot pulses, twice per loop.
                let p = (phase * 2).truncatingRemainder(dividingBy: 1)
                Circle()
                    .stroke(tint.opacity(0.75 * (1 - p)), lineWidth: 1.4)
                    .frame(width: dot * (1 + CGFloat(p) * 1.4), height: dot * (1 + CGFloat(p) * 1.4))
                Circle()
                    .fill(tint)
                    .frame(width: dot, height: dot)
                    .scaleEffect(p < 0.18 ? 0.82 : 1.0)

            case .swipeDown, .swipeRight, .swipeUp:
                // Dot eases along the path during the first 60% of the loop, then rests.
                let progress = CGFloat(min(1, phase / 0.6))
                let eased = 1 - pow(1 - progress, 2)
                let fade = phase > 0.8 ? (1 - phase) / 0.2 : 1
                let dx: CGFloat = kind == .swipeRight ? 1 : 0
                let dy: CGFloat = kind == .swipeDown ? 1 : (kind == .swipeUp ? -1 : 0)
                let start = -travel * 0.5

                // Trail: three ghost dots lagging behind the head.
                ForEach(0..<3, id: \.self) { i in
                    let lag = max(0, eased - CGFloat(i + 1) * 0.16)
                    Circle()
                        .fill(tint.opacity(0.32 - Double(i) * 0.09))
                        .frame(width: dot * 0.7, height: dot * 0.7)
                        .offset(x: dx * (start + travel * lag), y: dy * (start + travel * lag))
                        .opacity(fade)
                }
                Circle()
                    .fill(tint)
                    .frame(width: dot, height: dot)
                    .shadow(color: tint.opacity(0.6), radius: 4)
                    .offset(x: dx * (start + travel * eased), y: dy * (start + travel * eased))
                    .opacity(fade)

                // Small arrow head at the end of the path.
                Image(systemName: kind == .swipeDown ? "chevron.down" : (kind == .swipeUp ? "chevron.up" : "chevron.right"))
                    .font(.system(size: size * 0.22, weight: .black))
                    .foregroundStyle(tint.opacity(0.7))
                    .offset(x: dx * travel * 0.5, y: dy * travel * 0.5)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Compact "gesture + label" chip used on the title screen and the game-over recap.
public struct GestureLegendChip: View {
    public let kind: GestureCueKind
    public var tint: Color = .white
    public var compact: Bool = false

    public init(kind: GestureCueKind, tint: Color = .white, compact: Bool = false) {
        self.kind = kind
        self.tint = tint
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: compact ? 5 : 6) {
            GestureCueDot(kind: kind, tint: tint, size: compact ? 20 : 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title)
                    .font(.system(size: compact ? 11 : 12, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                Text(compact ? kind.shortDetail : kind.detail)
                    .font(.system(size: compact ? 10 : 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Row of the four gesture chips.
public struct GestureLegendRow: View {
    public var tint: Color = .white
    public var compact: Bool = false

    public init(tint: Color = .white, compact: Bool = false) {
        self.tint = tint
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: compact ? 8 : 11) {
            ForEach(Array(GestureCueKind.allCases.enumerated()), id: \.offset) { index, kind in
                if index > 0 {
                    Text("·")
                        .font(.system(size: compact ? 10 : 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.4))
                }
                GestureLegendChip(kind: kind, tint: tint, compact: compact)
            }
        }
        .allowsHitTesting(false)
    }
}
