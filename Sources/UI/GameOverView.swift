import SwiftUI
import UIKit

/// Translucent end-of-run summary card with contextual epitaph and zero-latency retry.
public struct GameOverView: View {
    public let hud: HUDState
    public let onRestart: () -> Void
    public let onReturnToMenu: () -> Void

    @State private var appeared = false

    public init(
        hud: HUDState,
        onRestart: @escaping () -> Void,
        onReturnToMenu: @escaping () -> Void
    ) {
        self.hud = hud
        self.onRestart = onRestart
        self.onReturnToMenu = onReturnToMenu
    }

    private var palette: ThemePalette {
        hud.selectedTheme.palette
    }

    private var accentForeground: Color {
        palette.accent.isLight ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white
    }

    private var stats: RunStats {
        hud.stats
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(0.48)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                headerBlock
                outfitRankRecap
                statGrid
                if hud.showSlideTipOnGameOver {
                    slideTipLine
                }
                controlsRecap
                missionsStrip
                actionRow
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .frame(maxWidth: 560)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(palette.hudBgColor.opacity(0.88))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        stats.isNewRecord ? palette.accentColor.opacity(0.65) : .white.opacity(0.22),
                        lineWidth: stats.isNewRecord ? 1.4 : 1.0
                    )
            )
            .shadow(
                color: stats.isNewRecord ? palette.accentColor.opacity(0.24) : .black.opacity(0.48),
                radius: 26,
                x: 0,
                y: 12
            )
            .scaleEffect(appeared ? 1.0 : 0.92)
            .opacity(appeared ? 1.0 : 0.0)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                appeared = true
            }
        }
    }

    // MARK: - Header & Epitaph

    private var headerBlock: some View {
        VStack(spacing: 6) {
            if stats.isNewRecord || hud.runMode.isDaily {
                HStack(spacing: 6) {
                    if hud.runMode.isDaily {
                        Text(L10n.dailyBadge)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.18)))
                            .overlay(Capsule().stroke(.white.opacity(0.28), lineWidth: 0.8))
                    }
                    if stats.isNewRecord {
                        HStack(spacing: 5) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 10, weight: .black))
                            Text(hud.runMode.isDaily ? L10n.dailyBest : L10n.newRecord)
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .tracking(1.6)
                        }
                        .foregroundStyle(accentForeground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(palette.accentColor)
                                .shadow(color: palette.accentColor.opacity(0.55), radius: 8, x: 0, y: 2)
                        )
                    }
                }
            }

            if !stats.epitaph.isEmpty {
                Text(stats.epitaph)
                    .font(.system(size: 19, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
            } else {
                Text(L10n.runEnded)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            if !stats.epitaphSub.isEmpty {
                Text(stats.epitaphSub)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    // MARK: - 3×2 Stat Grid

    private var statGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        return LazyVGrid(columns: columns, spacing: 8) {
            statTile(label: L10n.distance, value: "\(stats.distanceMeters)", unit: "m", highlight: true)
            statTile(label: L10n.score, value: "\(stats.score)", unit: nil, highlight: true)
            statTile(label: L10n.maxCombo, value: "×\(max(1, stats.maxCombo))", unit: nil, highlight: false)
            statTile(label: L10n.perfectJumps, value: "\(stats.perfectJumps)", unit: nil, highlight: false)
            statTile(label: L10n.slides, value: "\(stats.slides)", unit: nil, highlight: false)
            statTile(label: L10n.dashes, value: "\(stats.dashes)", unit: nil, highlight: false)
        }
    }

    private var outfitRankRecap: some View {
        let sharp = stats.outfitStage <= 1
        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: sharp ? "sparkles" : "person.fill")
                    .font(.system(size: 10, weight: .black))
                Text(L10n.outfitRank(forStage: stats.outfitStage))
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(sharp ? accentForeground : .white.opacity(0.88))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(sharp ? palette.accentColor : .white.opacity(0.10))
            )
            .overlay(
                Capsule()
                    .stroke(sharp ? palette.accentColor.opacity(0.7) : .white.opacity(0.18), lineWidth: 0.9)
            )
            .shadow(color: sharp ? palette.accentColor.opacity(0.35) : .clear, radius: 6, x: 0, y: 2)

            if sharp {
                Text(L10n.dignityBonus)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.accentColor)
                    .lineLimit(1)
            }

            if stats.flights > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 9, weight: .black))
                    Text("\(L10n.statFlights) \(stats.flights)")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.25))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(red: 1.0, green: 0.85, blue: 0.25).opacity(0.16)))
                .overlay(Capsule().stroke(Color(red: 1.0, green: 0.85, blue: 0.25).opacity(0.55), lineWidth: 0.8))
            }
        }
        .allowsHitTesting(false)
    }

    private func statTile(label: String, value: String, unit: String?, highlight: Bool) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: highlight ? 19 : 16, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(highlight ? palette.accentColor : .white)
                if let unit {
                    Text(unit)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(highlight ? 0.10 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    highlight ? palette.accentColor.opacity(0.32) : .white.opacity(0.12),
                    lineWidth: 0.8
                )
        )
    }

    // MARK: - Gesture Tip & Controls Recap

    private var slideTipLine: some View {
        HStack(spacing: 6) {
            GestureCueDot(kind: .swipeDown, tint: palette.accentColor, size: 18)
            Text(L10n.gameOverSlideTip)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(palette.accentColor.opacity(0.18)))
        .overlay(Capsule().stroke(palette.accentColor.opacity(0.5), lineWidth: 0.9))
        .allowsHitTesting(false)
    }

    private var controlsRecap: some View {
        HStack(spacing: 10) {
            Text(L10n.controlsRecapTitle)
                .font(.system(size: 8.5, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.55))
            GestureLegendRow(tint: palette.accentColor, compact: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.05)))
        .allowsHitTesting(false)
    }

    // MARK: - Missions Strip

    private var missionsStrip: some View {
        let store = hud.missions
        return VStack(spacing: 5) {
            HStack {
                Text("LV.\(store.level)")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(palette.accentColor)
                Text(L10n.jobTitle(forLevel: store.level))
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule()
                            .fill(palette.accentColor)
                            .frame(width: max(4, geo.size.width * store.levelProgressFraction))
                    }
                }
                .frame(height: 5)
                Text("\(store.totalXP % 100)/100 XP")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.68))
            }

            HStack(spacing: 6) {
                ForEach(store.activeMissions.prefix(3)) { mission in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mission.shortTitle)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.14))
                                Capsule()
                                    .fill(mission.isCompleted ? Color.green : palette.accentColor)
                                    .frame(width: geo.size.width * mission.progressFraction)
                            }
                        }
                        .frame(height: 3.5)
                        Text("\(min(mission.current, mission.target))/\(mission.target)")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.06)))
                }
            }
        }
    }

    // MARK: - Actions

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button(action: onRestart) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14, weight: .black))
                    Text(L10n.playAgain)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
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
                .overlay(Capsule().stroke(.white.opacity(0.32), lineWidth: 0.9))
                .shadow(color: palette.accentColor.opacity(0.38), radius: 10, x: 0, y: 4)
            }
            .buttonStyle(GameOverPressStyle())

            Button(action: onReturnToMenu) {
                HStack(spacing: 6) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text(L10n.backToTitle)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(.white.opacity(0.12)))
                .overlay(Capsule().stroke(.white.opacity(0.24), lineWidth: 0.9))
            }
            .buttonStyle(GameOverPressStyle())
        }
    }
}

private struct GameOverPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.14, dampingFraction: 0.72), value: configuration.isPressed)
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
