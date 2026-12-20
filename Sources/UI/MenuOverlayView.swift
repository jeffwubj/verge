import SwiftUI
import UIKit

/// Modern translucent title overlay rendered above the live animated rooftop scene.
public struct MenuOverlayView: View {
    public let hud: HUDState
    public let onStart: () -> Void
    public let onSelectTheme: (GameTheme) -> Void
    public let onSelectTrack: (MusicTrack) -> Void
    public let onToggleMute: () -> Void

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
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            if hud.bestDistance > 0 || hud.bestScore > 0 {
                bestRecordBadge
            } else {
                Spacer()
                    .frame(width: 1, height: 1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                trackSelector
                muteButton
            }
        }
    }

    private var bestRecordBadge: some View {
        HStack(spacing: 10) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.accentColor)

            if hud.bestDistance > 0 {
                HStack(spacing: 3) {
                    Text("\(hud.bestDistance)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("m")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }

            if hud.bestDistance > 0 && hud.bestScore > 0 {
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 1, height: 12)
            }

            if hud.bestScore > 0 {
                HStack(spacing: 3) {
                    Text("最佳")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                    Text("\(hud.bestScore)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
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
        HStack(spacing: 6) {
            ForEach(GameTheme.allCases) { theme in
                let isSelected = hud.selectedTheme == theme
                let themePalette = theme.palette
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                        onSelectTheme(theme)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [themePalette.skyBottomColor, themePalette.accentColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 0.7))

                        Text(theme.pillLabel)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.78))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(isSelected ? themePalette.hudBgColor.opacity(0.92) : Color.black.opacity(0.32))
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? themePalette.accentColor : Color.white.opacity(0.18),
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
            }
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
