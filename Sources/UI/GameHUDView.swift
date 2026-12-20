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
    public let onSlideChanged: (Bool) -> Void
    public let onDashTap: () -> Void

    @State private var isSlidePressed = false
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
        onSelectTheme: @escaping (GameTheme) -> Void,
        onSlideChanged: @escaping (Bool) -> Void,
        onDashTap: @escaping () -> Void
    ) {
        self.hud = hud
        self.onPauseToggle = onPauseToggle
        self.onResume = onResume
        self.onRestart = onRestart
        self.onReturnToMenu = onReturnToMenu
        self.onToggleMute = onToggleMute
        self.onCycleTheme = onCycleTheme
        self.onSelectTheme = onSelectTheme
        self.onSlideChanged = onSlideChanged
        self.onDashTap = onDashTap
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
                bottomControlsRow
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.missionToast)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .opacity(hud.phase == .paused ? 0.35 : 1.0)
            .allowsHitTesting(hud.phase == .playing)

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
        .onChange(of: hud.phase) { _, newPhase in
            if newPhase != .playing && isSlidePressed {
                isSlidePressed = false
                onSlideChanged(false)
            }
        }
        .onDisappear {
            calloutHideTask?.cancel()
            if isSlidePressed {
                isSlidePressed = false
                onSlideChanged(false)
            }
        }
    }

    // MARK: - Top Row

    private var topHUDRow: some View {
        HStack(alignment: .top, spacing: 10) {
            // Top-left utility buttons
            HStack(spacing: 7) {
                hudIconButton(
                    systemName: hud.phase == .paused ? "play.fill" : "pause.fill",
                    accessibilityLabel: hud.phase == .paused ? "继续" : "暂停",
                    action: onPauseToggle
                )
                hudIconButton(
                    systemName: hud.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    accessibilityLabel: hud.isMuted ? "取消静音" : "静音",
                    isDimmed: hud.isMuted,
                    action: onToggleMute
                )
                hudIconButton(
                    systemName: "paintpalette.fill",
                    accessibilityLabel: "切换主题",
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
            HStack(spacing: 10) {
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
                    Text("SCORE")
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

    // MARK: - Bottom Thumb Controls

    private var bottomControlsRow: some View {
        HStack(alignment: .bottom) {
            slideButton
            Spacer(minLength: 40)
                .allowsHitTesting(false)
            dashButton
        }
    }

    private var slideButton: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.down.to.line.compact")
                .font(.system(size: 14, weight: .black))
            Text("SLIDE")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1.1)
        }
        .foregroundStyle(isSlidePressed ? accentForeground : .white.opacity(0.92))
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Capsule()
                .fill(isSlidePressed ? palette.accentColor : palette.hudBgColor.opacity(0.62))
        )
        .overlay(
            Capsule()
                .stroke(
                    isSlidePressed ? .white.opacity(0.8) : .white.opacity(0.26),
                    lineWidth: isSlidePressed ? 1.4 : 0.9
                )
        )
        .scaleEffect(isSlidePressed ? 0.94 : 1.0)
        .shadow(color: isSlidePressed ? palette.accentColor.opacity(0.42) : .black.opacity(0.25), radius: 8, x: 0, y: 3)
        .animation(.spring(response: 0.14, dampingFraction: 0.75), value: isSlidePressed)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isSlidePressed {
                        isSlidePressed = true
                        onSlideChanged(true)
                    }
                }
                .onEnded { _ in
                    if isSlidePressed {
                        isSlidePressed = false
                        onSlideChanged(false)
                    }
                }
        )
        .accessibilityLabel("滑铲")
    }

    private var dashButton: some View {
        let energy = CGFloat(hud.stats.energy)
        let ready = hud.energyReady

        return Button(action: onDashTap) {
            ZStack {
                Circle()
                    .fill(palette.hudBgColor.opacity(0.86))
                    .overlay(Circle().fill(ready ? palette.accentColor.opacity(0.14) : Color.clear))

                // Track ring
                Circle()
                    .stroke(.white.opacity(0.18), lineWidth: 3.5)
                    .padding(3)

                // Live energy ring
                Circle()
                    .trim(from: 0, to: energy)
                    .stroke(
                        AngularGradient(
                            colors: ready
                                ? [palette.accentColor, palette.secondaryAccentColor, palette.accentColor]
                                : [.white.opacity(0.55), .white.opacity(0.8)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .padding(3)
                    .animation(.linear(duration: 0.08), value: energy)

                VStack(spacing: 1) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(ready ? palette.accentColor : .white.opacity(0.55))
                    Text("DASH")
                        .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(ready ? .white : .white.opacity(0.52))
                }
            }
            .frame(width: 58, height: 58)
            .scaleEffect(1.0 + (hud.beatPulse > 0.5 ? (ready ? 0.08 : 0.03) : 0.0))
            .animation(.easeOut(duration: 0.14), value: hud.beatPulse)
            .shadow(
                color: ready ? palette.accentColor.opacity(0.45) : .black.opacity(0.25),
                radius: ready ? 10 : 5,
                x: 0,
                y: 2
            )
            .overlay(
                Circle()
                    .stroke(ready ? palette.accentColor.opacity(0.75) : .clear, lineWidth: 1.2)
            )
        }
        .buttonStyle(HUDPressStyle())
        .accessibilityLabel("冲刺")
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
                    Text("已暂停")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text("PAUSED")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(palette.accentColor)
                }

                // Quick theme switcher inside pause modal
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
                                Text(theme.hudShortLabel)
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

                HStack(spacing: 10) {
                    Button(action: onResume) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .black))
                            Text("继续游戏")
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
                            Text("重新开始")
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
                        Text("返回标题")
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

private extension GameTheme {
    var hudShortLabel: String {
        switch self {
        case .classic: return "灰雾"
        case .dusk: return "黄昏"
        case .cyber: return "赛博"
        case .rain: return "暴雨"
        case .aurora: return "极光"
        case .crimson: return "赤红"
        case .abyss: return "深海"
        }
    }
}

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
