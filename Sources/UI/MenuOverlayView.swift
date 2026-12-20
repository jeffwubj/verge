import SwiftUI
import UIKit

/// Modern translucent title overlay rendered above the live animated rooftop scene.
public struct MenuOverlayView: View {
    public let hud: HUDState
    public let onStart: () -> Void
    public let onSelectTheme: (GameTheme) -> Void
    public let onSelectTrack: (MusicTrack) -> Void
    public let onToggleMute: () -> Void

    @State private var showDrawer = false

    public init(
        hud: HUDState,
        onStart: @escaping () -> Void,
        onSelectTheme: @escaping (GameTheme) -> Void,
        onSelectTrack: @escaping (MusicTrack) -> Void,
        onToggleMute: @escaping () -> Void
    ) {
        self.hud = hud
        self.onStart = onStart
        self.onSelectTheme = onSelectTheme
        self.onSelectTrack = onSelectTrack
        self.onToggleMute = onToggleMute
    }

    private var palette: ThemePalette {
        hud.selectedTheme.palette
    }

    private var accentForeground: Color {
        palette.accent.isLight ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white
    }

    public var body: some View {
        ZStack {
            // Subtle edge scrim keeps foreground typography razor-sharp without obscuring the live scene.
            LinearGradient(
                colors: [
                    Color.black.opacity(0.32),
                    Color.black.opacity(0.06),
                    Color.black.opacity(0.42)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 8)
                heroCenter
                Spacer(minLength: 10)
                bottomDock
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            if showDrawer {
                drawerOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showDrawer)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(alignment: .center, spacing: 8) {
            modeToggle

            if (hud.runMode.isDaily ? hud.dailyBestDistance : hud.bestDistance) > 0 ||
               (hud.runMode.isDaily ? hud.dailyBestScore : hud.bestScore) > 0 {
                bestRecordBadge
            }

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                drawerButton
                trackSelector
                muteButton
            }
        }
    }

    private var modeToggle: some View {
        let today = RunMode.todayDateKey()
        return HStack(spacing: 2) {
            modePill(title: "无尽", isActive: !hud.runMode.isDaily) {
                hud.runMode = .endless
            }
            modePill(title: "每日", isActive: hud.runMode.isDaily) {
                hud.runMode = .daily(dateKey: today)
            }
        }
        .padding(3)
        .background(capsuleSurface)
        .overlay(capsuleBorder(highlighted: hud.runMode.isDaily))
    }

    private func modePill(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: isActive ? .black : .semibold, design: .rounded))
                .foregroundStyle(isActive ? accentForeground : .white.opacity(0.76))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isActive ? palette.accentColor : Color.clear)
                )
        }
        .buttonStyle(MenuSpringButtonStyle())
    }

    private var drawerButton: some View {
        Button {
            showDrawer = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.accentColor)
                Text("LV.\(hud.missions.level)")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(capsuleSurface)
            .overlay(capsuleBorder(highlighted: false))
        }
        .buttonStyle(MenuSpringButtonStyle())
    }

    private var bestRecordBadge: some View {
        let dist = hud.runMode.isDaily ? hud.dailyBestDistance : hud.bestDistance
        let sc = hud.runMode.isDaily ? hud.dailyBestScore : hud.bestScore
        return HStack(spacing: 8) {
            Image(systemName: hud.runMode.isDaily ? "calendar" : "trophy.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.accentColor)

            if dist > 0 {
                HStack(spacing: 2) {
                    Text("\(dist)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("m")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }

            if dist > 0 && sc > 0 {
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 1, height: 11)
            }

            if sc > 0 {
                HStack(spacing: 3) {
                    Text(hud.runMode.isDaily ? "今日" : "最佳")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                    Text("\(sc)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(capsuleSurface)
        .overlay(capsuleBorder(highlighted: false))
    }

    private var trackSelector: some View {
        HStack(spacing: 2) {
            Image(systemName: "music.note")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.accentColor.opacity(0.9))
                .padding(.leading, 6)
                .padding(.trailing, 2)

            ForEach(MusicTrack.allCases) { track in
                let isSelected = hud.selectedTrack == track
                Button {
                    onSelectTrack(track)
                } label: {
                    Text(track.menuLabel)
                        .font(.system(size: 10, weight: isSelected ? .bold : .semibold, design: .rounded))
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? accentForeground : .white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background {
                            if isSelected {
                                Capsule().fill(palette.accentColor)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(capsuleSurface)
        .overlay(capsuleBorder(highlighted: false))
    }

    private var muteButton: some View {
        Button {
            onToggleMute()
        } label: {
            Image(systemName: hud.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(hud.isMuted ? .white.opacity(0.55) : .white)
                .frame(width: 32, height: 32)
                .background(circleSurface)
                .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hud.isMuted ? "取消静音" : "静音")
    }

    // MARK: - Hero Center

    private var heroCenter: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    Text("VERGE")
                        .font(.system(size: 52, weight: .black, design: .default))
                        .tracking(8)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.52), radius: 10, x: 0, y: 4)
                }

                Text("屋顶极限逃亡")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.84))
                    .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 1)
            }

            Button(action: onStart) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .black))
                    Text("开始奔跑")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                    Text("PLAY")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.6)
                        .opacity(0.75)
                }
                .foregroundStyle(accentForeground)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [palette.accentColor, palette.accentColor.opacity(0.86)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    Capsule()
                        .stroke(.white.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: palette.accentColor.opacity(0.42), radius: 14, x: 0, y: 6)
                .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(MenuSpringButtonStyle())
        }
    }

    // MARK: - Bottom Dock

    private var bottomDock: some View {
        VStack(spacing: 8) {
            themePicker
            controlLegend
        }
    }

    private var themePicker: some View {
        let level = hud.missions.level
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(GameTheme.allCases) { theme in
                    let isSelected = hud.selectedTheme == theme
                    let unlocked = level >= theme.requiredLevel
                    let themePalette = theme.palette
                    Button {
                        guard unlocked else { return }
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                            onSelectTheme(theme)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [themePalette.skyBottomColor, themePalette.accentColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 9, height: 9)
                                .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 0.7))
                                .opacity(unlocked ? 1.0 : 0.45)

                            Text(theme.pillLabel)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(isSelected ? .white : .white.opacity(unlocked ? 0.78 : 0.42))

                            if !unlocked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? themePalette.hudBgColor.opacity(0.92) : Color.black.opacity(0.32))
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    isSelected ? themePalette.accentColor : Color.white.opacity(unlocked ? 0.18 : 0.10),
                                    lineWidth: isSelected ? 1.4 : 0.8
                                )
                        )
                        .shadow(
                            color: isSelected ? themePalette.accentColor.opacity(0.32) : .clear,
                            radius: 6,
                            x: 0,
                            y: 2
                        )
                    }
                    .buttonStyle(MenuSpringButtonStyle())
                    .disabled(!unlocked)
                }
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Missions & Appearance Drawer

    private var drawerOverlay: some View {
        let store = hud.missions
        let level = store.level
        return ZStack {
            Color.black.opacity(0.48)
                .ignoresSafeArea()
                .onTapGesture { showDrawer = false }

            VStack(spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.accentColor)
                        Text("任务与外观")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Text("LV.\(level)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(accentForeground)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.accentColor))
                    }
                    Spacer()
                    Button {
                        showDrawer = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                }

                // Active 3 missions
                HStack(spacing: 8) {
                    ForEach(store.activeMissions.prefix(3)) { mission in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(mission.title)
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.14))
                                    Capsule()
                                        .fill(mission.isCompleted ? Color.green : palette.accentColor)
                                        .frame(width: geo.size.width * mission.progressFraction)
                                }
                            }
                            .frame(height: 4)
                            HStack {
                                Text("\(min(mission.current, mission.target))/\(mission.target)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.72))
                                Spacer()
                                Text("+\(mission.xpReward) XP")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(palette.accentColor)
                            }
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 0.8))
                    }
                }

                // Trail skins selector
                VStack(alignment: .leading, spacing: 6) {
                    Text("冲刺尾迹皮肤")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.76))

                    HStack(spacing: 6) {
                        ForEach(TrailSkin.allCases) { skin in
                            let unlocked = skin.isUnlocked(forLevel: level)
                            let selected = hud.selectedTrailSkin == skin
                            Button {
                                guard unlocked else { return }
                                hud.selectedTrailSkin = skin
                            } label: {
                                VStack(spacing: 2) {
                                    HStack(spacing: 3) {
                                        Text(skin.displayName)
                                            .font(.system(size: 10.5, weight: selected ? .black : .semibold, design: .rounded))
                                            .foregroundStyle(selected ? accentForeground : .white.opacity(unlocked ? 0.86 : 0.45))
                                        if !unlocked {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8))
                                                .foregroundStyle(.white.opacity(0.45))
                                        }
                                    }
                                    if !unlocked {
                                        Text("LV.\(skin.requiredLevel)")
                                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.42))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? palette.accentColor : Color.white.opacity(unlocked ? 0.08 : 0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(selected ? palette.accentColor : .white.opacity(unlocked ? 0.16 : 0.08), lineWidth: 0.9)
                                )
                            }
                            .buttonStyle(MenuSpringButtonStyle())
                            .disabled(!unlocked)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 540)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.hudBgColor.opacity(0.92)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 24, x: 0, y: 10)
            .padding(.horizontal, 20)
        }
    }

    private var controlLegend: some View {
        HStack(spacing: 8) {
            legendPill(icon: "hand.tap.fill", text: "轻触 跳跃(二段)")
            Text("·")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
            legendPill(icon: "arrow.down.to.line", text: "下滑 翻滚")
            Text("·")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
            legendPill(icon: "bolt.fill", text: "冲刺 / 右滑")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.28)))
        .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 0.7))
        .allowsHitTesting(false)
    }

    private func legendPill(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(palette.accentColor.opacity(0.92))
            Text(text)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(1)
        }
    }

    // MARK: - Surface Styles

    private var capsuleSurface: some View {
        Capsule()
            .fill(.ultraThinMaterial)
            .overlay(Capsule().fill(palette.hudBgColor.opacity(0.72)))
    }

    private var circleSurface: some View {
        Circle()
            .fill(.ultraThinMaterial)
            .overlay(Circle().fill(palette.hudBgColor.opacity(0.72)))
    }

    private func capsuleBorder(highlighted: Bool) -> some View {
        Capsule()
            .stroke(
                highlighted ? palette.accentColor : .white.opacity(0.2),
                lineWidth: highlighted ? 1.2 : 0.8
            )
    }
}

// MARK: - Helpers

private extension GameTheme {
    var pillLabel: String {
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

private extension MusicTrack {
    var menuLabel: String {
        switch self {
        case .run: return "RUN!"
        case .daringescape: return "Daring Escape"
        case .machrunner: return "Mach Runner"
        }
    }
}

private struct MenuSpringButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.7), value: configuration.isPressed)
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
