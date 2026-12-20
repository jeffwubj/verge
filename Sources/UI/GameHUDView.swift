import SwiftUI
import UIKit

/// Active gameplay HUD and pause modal overlay.
///
/// All decorative layers and open screen regions disable hit testing so jump taps
/// pass straight through to the underlying SpriteKit scene with zero latency.
public struct GameHUDView: View {
    public let hud: HUDState
    public let onPauseToggle: () -> Void
    public let onResume: () -> Void
    public let onRestart: () -> Void
    public let onReturnToMenu: () -> Void
    public let onToggleMute: () -> Void
    public let onCycleTheme: () -> Void
    public let onSelectTheme: (GameTheme) -> Void

    @State private var calloutVisible = false
    @State private var calloutScale: CGFloat = 0.65
    @State private var calloutOffsetY: CGFloat = 10
    @State private var displayedCalloutText: String = ""
    @State private var displayedCalloutKind: CalloutKind = .perfect
    @State private var calloutHideTask: Task<Void, Never>?

    public init(
        hud: HUDState,
        onPauseToggle: @escaping () -> Void,
        onResume: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onReturnToMenu: @escaping () -> Void,
        onToggleMute: @escaping () -> Void,
        onCycleTheme: @escaping () -> Void,
        onSelectTheme: @escaping (GameTheme) -> Void
    ) {
        self.hud = hud
        self.onPauseToggle = onPauseToggle
        self.onResume = onResume
        self.onRestart = onRestart
        self.onReturnToMenu = onReturnToMenu
        self.onToggleMute = onToggleMute
        self.onCycleTheme = onCycleTheme
        self.onSelectTheme = onSelectTheme
    }

    private var palette: ThemePalette {
        hud.selectedTheme.palette
    }

    private var accentForeground: Color {
        palette.accent.isLight ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white
    }

    public var body: some View {
        ZStack {
            // Active gameplay HUD
            VStack(spacing: 0) {
                topHUDRow
                if let toast = hud.missionToast {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.accentColor)
                        Text(toast)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.hudBgColor.opacity(0.90)))
                    .overlay(Capsule().stroke(palette.accentColor.opacity(0.55), lineWidth: 1))
                    .shadow(color: palette.accentColor.opacity(0.32), radius: 8, x: 0, y: 2)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                    .allowsHitTesting(false)
                // Lower-middle gesture cue (slide / dash lesson, fumble hint). Never hit-testable.
                coachCueOverlay
                    .padding(.bottom, 18)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.missionToast)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .opacity(hud.phase == .paused ? 0.35 : 1.0)
            .allowsHitTesting(hud.phase == .playing)

            // Top-center celebrations: milestone banner, with "+N" popups just beneath it.
            // Drawn above the HUD row; the banner is short-lived and never hit-testable.
            if hud.phase == .playing {
                celebrationOverlay
                    .padding(.top, 50)
                    .frame(maxHeight: .infinity, alignment: .top)
            }

            // Pause modal card
            if hud.phase == .paused {
                pauseOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: hud.phase)
        .onChange(of: hud.calloutID) { _, _ in
            showCalloutToast()
        }
        .onDisappear {
            calloutHideTask?.cancel()
        }
    }

    // MARK: - Celebrations

    private var celebrationOverlay: some View {
        ZStack(alignment: .top) {
            if let banner = hud.milestoneBanner {
                MilestoneBannerView(
                    banner: banner,
                    accent: palette.accentColor,
                    secondary: palette.secondaryAccentColor,
                    onFinished: { hud.clearMilestone(id: $0) }
                )
                .id(banner.id)
                .transition(.opacity)
            }

            if let popup = hud.scorePopup {
                ScorePopupView(
                    popup: popup,
                    accent: palette.accentColor,
                    onFinished: { hud.clearScorePopup(id: $0) }
                )
                // Sits under the banner's next-goal line while a milestone is on screen.
                .padding(.top, hud.milestoneBanner == nil ? 0 : 138)
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hud.milestoneBanner == nil)
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    // MARK: - Gesture Coach Cue

    @ViewBuilder
    private var coachCueOverlay: some View {
        ZStack {
            if let cue = hud.coachCue, hud.phase == .playing {
                HStack(spacing: 10) {
                    switch cue {
                    case .slide:
                        GestureCueDot(kind: .swipeDown, tint: palette.accentColor, size: 40)
                        Text(hud.coachSlideStartHint ? L10n.coachSlideStartCue : L10n.coachSlideCue)
                    case .dash:
                        let percent = Int((hud.stats.energy * 100).rounded())
                        GestureCueDot(kind: .swipeRight, tint: palette.secondaryAccentColor, size: 40)
                        Text(L10n.surgeReadyCue(percent))
                    case .fumble:
                        GestureCueDot(kind: .swipeDown, tint: .white.opacity(0.9), size: 26)
                        GestureCueDot(kind: .swipeRight, tint: .white.opacity(0.9), size: 26)
                        Text(L10n.coachFumbleHint)
                    }
                }
                .font(.system(size: cue == .fumble ? 11 : 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, cue == .fumble ? 6 : 8)
                .background(
                    Capsule()
                        .fill(palette.hudBgColor.opacity(0.86))
                )
                .overlay(
                    Capsule()
                        .stroke((cue == .dash ? palette.secondaryAccentColor : palette.accentColor).opacity(0.7), lineWidth: 1.1)
                )
                .shadow(color: palette.accentColor.opacity(0.35), radius: 12, x: 0, y: 3)
                .id(hud.coachCueID)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if hud.phase == .playing,
                      hud.energyReady,
                      !hud.isDashing,
                      hud.coachCue != .slide {
                let percent = Int((hud.stats.energy * 100).rounded())
                HStack(spacing: 8) {
                    GestureCueDot(kind: .swipeRight, tint: palette.secondaryAccentColor, size: 32)
                    Text(L10n.surgeReadyCue(percent))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(palette.hudBgColor.opacity(0.86))
                )
                .overlay(
                    Capsule()
                        .stroke(palette.secondaryAccentColor.opacity(0.72), lineWidth: 1.1)
                )
                .shadow(color: palette.secondaryAccentColor.opacity(0.32), radius: 10, x: 0, y: 3)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.coachCue)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.energyReady)
        .animation(.spring(response: 0.22, dampingFraction: 0.82), value: hud.isDashing)
        .allowsHitTesting(false)
    }

    // MARK: - Top Row

    private var topHUDRow: some View {
        HStack(alignment: .top, spacing: 10) {
            // Top-left utility buttons
            HStack(spacing: 7) {
                hudIconButton(
                    systemName: hud.phase == .paused ? "play.fill" : "pause.fill",
                    accessibilityLabel: hud.phase == .paused ? L10n.resumeAction : L10n.pauseAction,
                    action: onPauseToggle
                )
                hudIconButton(
                    systemName: hud.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    accessibilityLabel: hud.isMuted ? L10n.unmuteAction : L10n.muteAction,
                    isDimmed: hud.isMuted,
                    action: onToggleMute
                )
                hudIconButton(
                    systemName: "paintpalette.fill",
                    accessibilityLabel: L10n.switchThemeAction,
                    tint: palette.accentColor,
                    action: onCycleTheme
                )
            }

            Spacer(minLength: 4)
                .allowsHitTesting(false)

            // Top-center floating callout toast
            calloutToast
                .layoutPriority(0)
                .allowsHitTesting(false)

            Spacer(minLength: 4)
                .allowsHitTesting(false)

            // Top-right telemetry
            telemetryCluster
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
                .allowsHitTesting(false)
        }
    }

    private func hudIconButton(
        systemName: String,
        accessibilityLabel: String,
        isDimmed: Bool = false,
        tint: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isDimmed ? .white.opacity(0.5) : tint)
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(palette.hudBgColor.opacity(0.84))
                        .overlay(Circle().fill(palette.hudBgColor.opacity(0.72)))
                )
                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 0.8))
        }
        .buttonStyle(HUDPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }

    private var calloutToast: some View {
        ZStack {
            if calloutVisible && !displayedCalloutText.isEmpty {
                let tint = colorForCallout(displayedCalloutKind)
                Text(displayedCalloutText)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(palette.hudBgColor.opacity(0.78))
                    )
                    .overlay(
                        Capsule()
                            .stroke(tint.opacity(0.72), lineWidth: 1.2)
                    )
                    .shadow(color: tint.opacity(0.45), radius: 10, x: 0, y: 2)
                    .scaleEffect(calloutScale)
                    .offset(y: calloutOffsetY)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: 34)
    }

    private var telemetryCluster: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                // Surge energy meter (dash is gesture-only, so the readout lives here).
                surgeMeter

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 1, height: 18)

                // Distance
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(hud.stats.distanceMeters)")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("m")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.accentColor)
                }

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 1, height: 18)

                // Score
                VStack(alignment: .trailing, spacing: 0) {
                    Text(L10n.score.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.6))
                    Text("\(hud.stats.score)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 1, height: 18)

                // Speed
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(hud.stats.speedKMH)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.accentColor)
                    Text("km/h")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.64))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.hudBgColor.opacity(0.76))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white.opacity(0.18), lineWidth: 0.8)
            )

            // Combo badge with shrinking timer bar
            if hud.stats.combo > 1 {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .stroke(.white.opacity(0.22), lineWidth: 2.2)
                            .frame(width: 16, height: 16)
                        Circle()
                            .trim(from: 0, to: CGFloat(hud.comboTimeRemaining))
                            .stroke(palette.accentColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 16, height: 16)
                    }

                    Text("×\(hud.stats.combo)")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.accentColor)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.2))
                            Capsule()
                                .fill(palette.accentColor)
                                .frame(width: geo.size.width * CGFloat(hud.comboTimeRemaining))
                        }
                    }
                    .frame(width: 44, height: 4)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(palette.hudBgColor.opacity(0.82))
                )
                .overlay(
                    Capsule()
                        .stroke(palette.accentColor.opacity(0.55), lineWidth: 0.9)
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: hud.stats.combo > 1)
    }

    /// Non-interactive surge charge gauge: bolt ring, live percent, and a compact capsule
    /// with a 50% dash-threshold tick. Glows and pulses on the beat once energy is ready.
    private var surgeMeter: some View {
        let energy = CGFloat(hud.stats.energy)
        let percent = Int((hud.stats.energy * 100).rounded())
        let ready = hud.energyReady
        let pulse = ready && hud.beatPulse > 0.5

        return HStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(ready ? 0.28 : 0.16), lineWidth: 2.4)

                Circle()
                    .trim(from: 0, to: energy)
                    .stroke(
                        ready
                            ? AngularGradient(
                                colors: [palette.accentColor, palette.secondaryAccentColor, palette.accentColor],
                                center: .center
                            )
                            : AngularGradient(colors: [.white.opacity(0.45), .white.opacity(0.6)], center: .center),
                        style: StrokeStyle(lineWidth: 2.4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.08), value: energy)

                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(ready ? palette.accentColor : .white.opacity(0.42))
            }
            .frame(width: 22, height: 22)
            .scaleEffect(pulse ? 1.12 : 1.0)
            .shadow(color: ready ? palette.accentColor.opacity(pulse ? 0.7 : 0.4) : .clear, radius: pulse ? 7 : 4)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(percent)%")
                    .font(.system(size: 10.5, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(ready ? palette.accentColor : .white.opacity(0.92))
                    .lineLimit(1)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .frame(width: 44, height: 4)
                    Capsule()
                        .fill(ready ? palette.accentColor : .white.opacity(0.62))
                        .frame(width: max(2, 44 * energy), height: 4)
                    Rectangle()
                        .fill(.white.opacity(0.78))
                        .frame(width: 1, height: 6)
                        .offset(x: 21.5)
                }
                .frame(width: 44, height: 6)
            }
            .fixedSize()
        }
        .fixedSize()
        .animation(.easeOut(duration: 0.14), value: hud.beatPulse)
        .animation(.easeOut(duration: 0.2), value: ready)
        .opacity(ready ? 1.0 : 0.90)
        .accessibilityLabel(L10n.surgeMeterLabel)
        .accessibilityValue(L10n.surgeCharging(percent))
    }

    // MARK: - Pause Modal

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    onResume()
                }

            VStack(spacing: 14) {
                VStack(spacing: 3) {
                    Text(L10n.pausedTitle)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L10n.pauseAction.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(palette.accentColor)
                }

                // Quick theme switcher inside pause modal
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(GameTheme.allCases) { theme in
                            let isSelected = hud.selectedTheme == theme
                            let tp = theme.palette
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    onSelectTheme(theme)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(tp.accentColor)
                                        .frame(width: 7, height: 7)
                                    Text(L10n.themeLabel(for: theme))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .font(.system(size: 11, weight: isSelected ? .bold : .semibold, design: .rounded))
                                        .foregroundStyle(isSelected ? .white : .white.opacity(0.72))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? tp.hudBgColor.opacity(0.95) : .white.opacity(0.08))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? tp.accentColor : .white.opacity(0.18), lineWidth: isSelected ? 1.2 : 0.7)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button(action: onResume) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .black))
                            Text(L10n.resume)
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                        }
                        .foregroundStyle(accentForeground)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(palette.accentColor))
                    }
                    .buttonStyle(HUDPressStyle())

                    Button(action: onRestart) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 12, weight: .bold))
                            Text(L10n.restart)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(.white.opacity(0.14)))
                        .overlay(Capsule().stroke(.white.opacity(0.24), lineWidth: 0.9))
                    }
                    .buttonStyle(HUDPressStyle())

                    Button(action: onReturnToMenu) {
                        Text(L10n.returnToMenu)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.84))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(.white.opacity(0.08)))
                            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.8))
                    }
                    .buttonStyle(HUDPressStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(palette.hudBgColor.opacity(0.86))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 10)
        }
    }

    // MARK: - Callout Animation

    private func showCalloutToast() {
        calloutHideTask?.cancel()
        guard let text = hud.calloutText, !text.isEmpty else {
            withAnimation(.easeOut(duration: 0.16)) {
                calloutVisible = false
            }
            return
        }

        displayedCalloutText = text
        displayedCalloutKind = hud.calloutKind
        calloutScale = 0.62
        calloutOffsetY = 12
        calloutVisible = true

        withAnimation(.spring(response: 0.24, dampingFraction: 0.56)) {
            calloutScale = 1.04
            calloutOffsetY = 0
        }

        calloutHideTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.14)) {
                calloutScale = 1.0
            }

            try? await Task.sleep(for: .milliseconds(680))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                calloutVisible = false
                calloutOffsetY = -8
            }
        }
    }

    private func colorForCallout(_ kind: CalloutKind) -> Color {
        switch kind {
        case .perfect, .newRecord:
            return palette.accentColor
        case .surge:
            return palette.secondaryAccentColor
        case .warning:
            return Color(red: 1.0, green: 0.44, blue: 0.34)
        case .slide, .doubleJump:
            return palette.calloutSwiftUIColor
        }
    }
}

// MARK: - Helpers

private struct HUDPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.spring(response: 0.14, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private extension UIColor {
    var isLight: Bool {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.62
    }
}
