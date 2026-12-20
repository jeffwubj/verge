import SwiftUI

/// "+N" popup that drops in under the top-center HUD, holds, then floats up and fades.
/// Each merged award bumps the number with a quick punch. Never hit-testable.
struct ScorePopupView: View {
    let popup: ScorePopup
    let accent: Color
    let onFinished: (Int) -> Void

    @State private var entered = false
    @State private var leaving = false
    @State private var punch = false
    @State private var hideTask: Task<Void, Never>?

    private static let holdSeconds: UInt64 = 850

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(L10n.salaryGainText(popup.amount))
                .font(.system(size: 24, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(popup.amount)))
            if popup.multiplier > 1 {
                Text("×\(popup.multiplier)")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
        .background(Capsule().fill(.black.opacity(0.28)))
        .shadow(color: accent.opacity(0.75), radius: 10)
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .scaleEffect(punch ? 1.16 : (entered ? 1.0 : 0.6))
        .opacity(leaving ? 0 : (entered ? 1 : 0))
        .offset(y: leaving ? -16 : (entered ? 0 : -12))
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.58)) {
                entered = true
            }
            scheduleHide()
        }
        .onChange(of: popup.amount) { _, _ in
            withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) {
                punch = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeOut(duration: 0.12)) {
                    punch = false
                }
            }
            scheduleHide()
        }
        .onDisappear {
            hideTask?.cancel()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        let id = popup.id
        #if DEBUG
        // Screenshot runs pin the popup so it can be captured.
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--show-score-popup=") }) {
            return
        }
        #endif
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.holdSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.28)) {
                leaving = true
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            onFinished(id)
        }
    }
}

/// Big milestone celebration at the top of the playfield: expanding shockwave rings,
/// a ray burst, a caption, the milestone number, and an optional record / next-goal line.
/// Major milestones (5,000 m, 10,000 points) render larger with a second ring. Never hit-testable.
struct MilestoneBannerView: View {
    let banner: MilestoneBanner
    let accent: Color
    let secondary: Color
    let onFinished: (Int) -> Void

    @State private var start = Date()
    @State private var entered = false
    @State private var leaving = false

    private var milestone: Milestone { banner.milestone }
    private var major: Bool { milestone.isMajor }
    private var holdMilliseconds: UInt64 { major ? 2_600 : 2_000 }

    var body: some View {
        ZStack {
            burst
            VStack(spacing: major ? 2 : 1) {
                HStack(spacing: 6) {
                    Text(caption)
                        .font(.system(size: major ? 12 : 10.5, weight: .black, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(accent)
                    if banner.isNewRecord {
                        Text(L10n.milestoneNewRecord)
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(.black.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(accent))
                    }
                }

                Text(title)
                    .font(.system(size: major ? 46 : 36, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, .white, accent],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: accent.opacity(0.85), radius: major ? 18 : 12)
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 2)

                if milestone.kind == .distance, let flavor = L10n.milestoneFlavor(for: milestone.value) {
                    Text(flavor)
                        .font(.system(size: major ? 12 : 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.86))
                        .padding(.top, 1)
                }

                if let next = banner.nextDistanceMark {
                    Text(L10n.milestoneNextGoal(next))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.black.opacity(0.32)))
                }
            }
            .scaleEffect(entered ? 1.0 : 0.55)
            .opacity(leaving ? 0 : (entered ? 1 : 0))
            .offset(y: leaving ? -18 : 0)
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .onAppear {
            start = Date()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.55)) {
                entered = true
            }
            let id = banner.id
            #if DEBUG
            // Screenshot runs pin the banner so it can be captured.
            if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--show-milestone=") }) {
                return
            }
            #endif
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(holdMilliseconds))
                withAnimation(.easeIn(duration: 0.32)) {
                    leaving = true
                }
                try? await Task.sleep(for: .milliseconds(340))
                onFinished(id)
            }
        }
    }

    private var caption: String {
        milestone.kind == .distance ? L10n.milestoneDistanceCaption : L10n.milestoneScoreCaption
    }

    private var title: String {
        milestone.kind == .distance
            ? L10n.milestoneDistanceTitle(milestone.value)
            : L10n.milestoneScoreTitle(milestone.value)
    }

    /// Shockwave rings and rays driven by a timeline; the drawing stops once the burst ends.
    private var burst: some View {
        let rayCount = major ? 16 : 12
        let reach: CGFloat = major ? 150 : 115
        return TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let t = min(1.0, max(0.0, context.date.timeIntervalSince(start) / 0.9))
            let eased = 1 - pow(1 - t, 3)
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)

                // Rays shoot outward and fade.
                let rayStart = reach * 0.22 + CGFloat(eased) * reach * 0.35
                let rayEnd = rayStart + reach * 0.28 * CGFloat(1 - t * 0.5)
                var rays = Path()
                for i in 0..<rayCount {
                    let angle = CGFloat(i) / CGFloat(rayCount) * .pi * 2 + 0.13
                    let dx = cos(angle)
                    let dy = sin(angle) * 0.62
                    rays.move(to: CGPoint(x: center.x + dx * rayStart, y: center.y + dy * rayStart))
                    rays.addLine(to: CGPoint(x: center.x + dx * rayEnd, y: center.y + dy * rayEnd))
                }
                ctx.stroke(
                    rays,
                    with: .color(accent.opacity(0.85 * (1 - t))),
                    style: StrokeStyle(lineWidth: major ? 3 : 2.2, lineCap: .round)
                )

                // Shockwave rings.
                let ringCount = major ? 2 : 1
                for ring in 0..<ringCount {
                    let delay = Double(ring) * 0.18
                    let rt = min(1.0, max(0.0, (context.date.timeIntervalSince(start) - delay) / 0.75))
                    guard rt > 0 else { continue }
                    let re = 1 - pow(1 - rt, 3)
                    let rx = reach * (0.25 + CGFloat(re) * 0.95)
                    let rect = CGRect(x: center.x - rx, y: center.y - rx * 0.55, width: rx * 2, height: rx * 1.1)
                    ctx.stroke(
                        Path(ellipseIn: rect),
                        with: .color((ring == 0 ? accent : secondary).opacity(0.9 * (1 - rt))),
                        lineWidth: CGFloat(3.5 * (1 - rt) + 0.6)
                    )
                }
            }
        }
        .frame(height: major ? 170 : 135)
    }
}
