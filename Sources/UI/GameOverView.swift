import AVFoundation
import Combine
import LinkPresentation
import SwiftUI
import UIKit

/// End-of-run payslip: the headline is how far you escaped and the salary you earned,
/// everything else is small print, and the run can be shared to X or any other app.
public struct GameOverView: View {
    public let hud: HUDState
    public let onRestart: () -> Void
    public let onReturnToMenu: () -> Void
    /// Saves the highlight clip to Photos when provided.
    public let onSaveHighlight: (() -> Void)?

    @State private var appeared = false
    @State private var systemShare: SystemShareItem?
    @State private var replayController = HighlightReplayController()
    @State private var preparedReplay: PreparedReplay?

    private struct PreparedReplay {
        let url: URL
        let firstFrame: UIImage
    }

    public init(
        hud: HUDState,
        onRestart: @escaping () -> Void,
        onReturnToMenu: @escaping () -> Void,
        onSaveHighlight: (() -> Void)? = nil
    ) {
        self.hud = hud
        self.onRestart = onRestart
        self.onReturnToMenu = onReturnToMenu
        self.onSaveHighlight = onSaveHighlight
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

    private static let billGreen = Color(red: 0.52, green: 0.90, blue: 0.58)
    private static let xBlack = Color(red: 0.04, green: 0.04, blue: 0.05)

    private var shareText: String {
        L10n.shareMessage(
            meters: stats.distanceMeters,
            salary: stats.score,
            outfitStage: stats.outfitStage,
            isDaily: hud.runMode.isDaily
        )
    }

    /// Best salary for this mode. Records are saved before the card appears, so a record run
    /// already reads as the best.
    private var bestSalary: Int {
        max(hud.runMode.isDaily ? hud.dailyBestScore : hud.bestScore, stats.isNewRecord ? stats.score : 0)
    }

    private var exportedReplayURL: URL? {
        hud.highlightCard == .ready ? hud.highlightClipURL : nil
    }

    private var availableReplay: PreparedReplay? {
        guard let preparedReplay, preparedReplay.url == exportedReplayURL else { return nil }
        return preparedReplay
    }

    public var body: some View {
        let replay = availableReplay
        let clipURL = exportedReplayURL

        ZStack(alignment: .trailing) {
            // Left side stays completely open so the ending scene & runner pose remain visible.
            Color.clear
                .ignoresSafeArea()

            HStack(spacing: 0) {
                Spacer(minLength: 0)

                // Full-height right-edge payslip rail.
                VStack(spacing: 8) {
                    statusRow

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 10) {
                            if let replay {
                                replayStage(replay)
                                    .frame(height: 124)
                            }
                            railResultBlock
                            if !stats.epitaph.isEmpty {
                                causeLine
                            }
                            if hud.showSlideTipOnGameOver {
                                slideTipLine
                            }
                            railMissionCard
                        }
                    }

                    Spacer(minLength: 4)

                    railActionBlock
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(width: 318)
                .frame(maxHeight: .infinity)
                .background(
                    Rectangle()
                        .fill(Color.black.opacity(0.68))
                        .background(.ultraThinMaterial.opacity(0.55))
                        .ignoresSafeArea(edges: [.top, .bottom, .trailing])
                )
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(stats.isNewRecord ? palette.accentColor.opacity(0.75) : .white.opacity(0.22))
                        .frame(width: stats.isNewRecord ? 1.5 : 1.0)
                        .ignoresSafeArea(edges: [.top, .bottom])
                }
                .shadow(color: .black.opacity(0.45), radius: 18, x: -6, y: 0)
                .offset(x: appeared ? 0 : 48)
                .opacity(appeared ? 1.0 : 0.0)
            }
        }
        .task(id: clipURL) {
            guard let clipURL else { return }
            let asset = AVURLAsset(url: clipURL)
            guard (try? await asset.load(.isPlayable)) == true, !Task.isCancelled else { return }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1280, height: 1280)
            // Keep the payslip on screen until AVFoundation can decode a frame.
            guard let frame = try? await generator.image(at: .zero).image,
                  !Task.isCancelled, exportedReplayURL == clipURL else { return }
            preparedReplay = PreparedReplay(url: clipURL, firstFrame: UIImage(cgImage: frame))
        }
        .sheet(item: $systemShare, onDismiss: { replayController.play() }) { item in
            ActivityShareSheet(items: item.activityItems)
                .presentationDetents([.medium, .large])
        }
        .onAppear {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                appeared = true
            }
        }
    }

    // MARK: - Status (record / daily / outfit)

    private var statusRow: some View {
        let sharp = stats.outfitStage <= 1
        return HStack(spacing: 6) {
            if hud.runMode.isDaily {
                Text(L10n.dailyBadge)
                    .font(.system(size: 10.5, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(.white.opacity(0.18)))
                    .overlay(Capsule().stroke(.white.opacity(0.28), lineWidth: 0.8))
            }
            if stats.isNewRecord {
                HStack(spacing: 4) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 9.5, weight: .black))
                    Text(hud.runMode.isDaily ? L10n.dailyBest : L10n.newRecord)
                        .font(.system(size: 10.5, weight: .black, design: .rounded))
                        .tracking(1.2)
                }
                .foregroundStyle(accentForeground)
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(palette.accentColor)
                        .shadow(color: palette.accentColor.opacity(0.55), radius: 8, x: 0, y: 2)
                )
            } else {
                Text("\(hud.selectedCity.profile.shortCode) · \(L10n.themeLabel(for: hud.selectedTheme))")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.76))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(.white.opacity(0.10)))
                    .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.7))
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Image(systemName: sharp ? "sparkles" : "person.fill")
                    .font(.system(size: 9, weight: .black))
                Text(L10n.outfitRank(forStage: stats.outfitStage))
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(sharp ? accentForeground : .white.opacity(0.86))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(sharp ? palette.accentColor : .white.opacity(0.10)))
            .overlay(Capsule().stroke(sharp ? palette.accentColor.opacity(0.7) : .white.opacity(0.18), lineWidth: 0.9))
        }
        .frame(minHeight: 22)
    }

    // MARK: - Headline: distance escaped + salary earned

    private var resultRow: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 1) {
                Text(L10n.escapeHeadline)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(L10n.usesIdeographicTitle ? 2.0 : 0.6)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(L10n.groupedNumber(stats.distanceMeters))
                        .font(.system(size: 50, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(stats.distanceMeters)))
                    Text(L10n.metersUnit)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(palette.accentColor)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)

            // Salary stub, styled like the tear-off half of a payslip.
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "banknote.fill")
                        .font(.system(size: 9, weight: .black))
                    Text(L10n.payEarnedLabel)
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(0.8)
                }
                .foregroundStyle(Self.billGreen.opacity(0.9))

                Text(L10n.salaryText(stats.score))
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Self.billGreen)
                    .shadow(color: Self.billGreen.opacity(0.35), radius: 8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(stats.score)))

                Text(L10n.payRemark(forSalary: stats.score))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)

                if bestSalary > 0 {
                    Text(L10n.bestSalaryLine(bestSalary, isRecord: stats.isNewRecord, isDaily: hud.runMode.isDaily))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(stats.isNewRecord ? palette.accentColor : .white.opacity(0.55))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(maxWidth: 250, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Self.billGreen.opacity(0.09))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Self.billGreen.opacity(0.45))
            )
        }
    }

    private var causeLine: some View {
        HStack(spacing: 6) {
            Text(stats.epitaph)
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
            if !stats.epitaphSub.isEmpty {
                Text("·")
                    .foregroundStyle(.white.opacity(0.4))
                Text(stats.epitaphSub)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .lineLimit(2)
        .minimumScaleFactor(0.78)
        .multilineTextAlignment(.center)
    }

    // MARK: - Small print

    private var minorStatsStrip: some View {
        HStack(spacing: 6) {
            minorStat(icon: "flame.fill", label: L10n.maxComboShort, value: "×\(max(1, stats.maxCombo))")
            minorStat(icon: "scope", label: L10n.perfectJumpsShort, value: "\(stats.perfectJumps)")
            minorStat(icon: "arrow.down", label: L10n.slides, value: "\(stats.slides)")
            minorStat(icon: "bolt.fill", label: L10n.dashes, value: "\(stats.dashes)")
            if stats.flights > 0 {
                minorStat(icon: "paperplane.fill", label: L10n.statFlights, value: "\(stats.flights)", tint: Color(red: 1.0, green: 0.85, blue: 0.25))
            }
        }
    }

    private func minorStat(icon: String, label: String, value: String, tint: Color = .white) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(tint.opacity(0.75))
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.system(size: 12.5, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint.opacity(0.95))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }

    private var slideTipLine: some View {
        HStack(spacing: 6) {
            GestureCueDot(kind: .swipeDown, tint: palette.accentColor, size: 18)
            Text(L10n.gameOverSlideTip)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.accentColor.opacity(0.18)))
        .overlay(Capsule().stroke(palette.accentColor.opacity(0.5), lineWidth: 0.9))
        .allowsHitTesting(false)
    }

    /// Level progress and the three active missions on one quiet line.
    private var footerRow: some View {
        let store = hud.missions
        return ViewThatFits(in: .horizontal) {
            footerLine(store: store, showsJobTitle: true)
                .fixedSize(horizontal: true, vertical: false)
            footerLine(store: store, showsJobTitle: false)
                .fixedSize(horizontal: true, vertical: false)
            footerStacked(store: store)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.05)))
    }

    private func footerLine(store: MissionStore, showsJobTitle: Bool) -> some View {
        HStack(spacing: 8) {
            footerLevel(store: store, showsJobTitle: showsJobTitle)
            ForEach(store.activeMissions.prefix(3)) { mission in
                footerMission(mission)
            }
        }
    }

    private func footerStacked(store: MissionStore) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            footerLevel(store: store, showsJobTitle: true)
            HStack(spacing: 8) {
                ForEach(store.activeMissions.prefix(3)) { mission in
                    footerMission(mission)
                }
            }
        }
    }

    private func footerLevel(store: MissionStore, showsJobTitle: Bool) -> some View {
        HStack(spacing: 6) {
            Text("LV.\(store.level)")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(palette.accentColor)
                .fixedSize()
            if showsJobTitle {
                Text(L10n.jobTitle(forLevel: store.level))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }

    private func footerMission(_ mission: MissionProgress) -> some View {
        HStack(spacing: 4) {
            Image(systemName: mission.isCompleted ? "checkmark.circle.fill" : "circle.dashed")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(mission.isCompleted ? Color.green : .white.opacity(0.5))
            Text(mission.shortTitle)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("\(min(mission.current, mission.target))/\(mission.target)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))
                .fixedSize()
        }
    }

    // MARK: - Highlight replay (centre stage)

    private func replayStage(_ replay: PreparedReplay) -> some View {
        HighlightReplayView(url: replay.url, controller: replayController) {
            if preparedReplay?.url == replay.url {
                preparedReplay = nil
            }
        }
        .background {
            Color.black.overlay {
                Image(uiImage: replay.firstFrame)
                    .resizable()
                    .scaledToFit()
                    .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topLeading) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles.tv")
                    .font(.system(size: 9, weight: .black))
                Text(L10n.highlightTitle)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                Text(L10n.highlightDuration(hud.highlightClipDuration))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .opacity(0.75)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.black.opacity(0.55)))
            .padding(8)
        }
        .overlay(alignment: .bottom) {
            Text(highlightSaveMessage ?? L10n.highlightDeleteHint)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(hud.highlightSaveState == .saved ? Color.green : .white.opacity(0.84))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.5)))
                .padding(.bottom, 6)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.accentColor.opacity(0.55), lineWidth: 1)
        )
        .frame(minHeight: 120)
    }

    /// Vertical result summary designed for the full-height right-edge rail.
    private var railResultBlock: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.escapeHeadline)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(L10n.groupedNumber(stats.distanceMeters))
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(L10n.metersUnit)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(palette.accentColor)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(L10n.payEarnedLabel)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(Self.billGreen.opacity(0.88))
                        .lineLimit(1)
                    Text(L10n.salaryText(stats.score))
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Self.billGreen)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if bestSalary > 0 {
                        Text(L10n.bestSalaryLine(bestSalary, isRecord: stats.isNewRecord, isDaily: hud.runMode.isDaily))
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(stats.isNewRecord ? palette.accentColor : .white.opacity(0.58))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Self.billGreen.opacity(0.11)))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(Self.billGreen.opacity(0.45))
                )
            }

            HStack(spacing: 5) {
                compactStat(icon: "flame.fill", value: "×\(max(1, stats.maxCombo))", label: L10n.maxCombo)
                compactStat(icon: "scope", value: "\(stats.perfectJumps)", label: L10n.perfectJumps)
                compactStat(icon: "arrow.down", value: "\(stats.slides)", label: L10n.slides)
                compactStat(icon: "bolt.fill", value: "\(stats.dashes)", label: L10n.dashes)
                if stats.flights > 0 {
                    compactStat(icon: "paperplane.fill", value: "\(stats.flights)", label: L10n.statFlights, tint: Color(red: 1.0, green: 0.85, blue: 0.25))
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var railMissionCard: some View {
        let store = hud.missions
        let claimable = store.claimableAchievementCount
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("LV.\(store.level)")
                    .font(.system(size: 10.5, weight: .black, design: .rounded))
                    .foregroundStyle(accentForeground)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentColor))
                Text(L10n.jobTitle(forLevel: store.level))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer(minLength: 2)
                if claimable > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 9))
                        Text("\(claimable)")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Color(red: 0.08, green: 0.09, blue: 0.12))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color(hex: 0xFFE066)))
                } else {
                    Text("\(store.totalXP % MissionStore.xpPerLevel)/\(MissionStore.xpPerLevel) XP")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.62))
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(LinearGradient(colors: [palette.accentColor, Color(hex: 0xFFE066)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, geo.size.width * store.levelProgressFraction))
                }
            }
            .frame(height: 4)

            VStack(spacing: 4) {
                ForEach(store.activeMissions.prefix(3)) { mission in
                    HStack(spacing: 6) {
                        Image(systemName: mission.isCompleted ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(mission.isCompleted ? Color.green : .white.opacity(0.48))
                        Text(mission.shortTitle)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Text("\(min(mission.current, mission.target))/\(mission.target)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(mission.isCompleted ? Color.green : .white.opacity(0.65))
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 0.8))
    }

    private var railActionBlock: some View {
        VStack(spacing: 7) {
            Button(action: onRestart) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13.5, weight: .black))
                    Text(L10n.playAgain)
                        .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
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

            HStack(spacing: 7) {
                // Directly opens X composer (no intermediate share sheet tap!).
                Button(action: shareToX) {
                    HStack(spacing: 5) {
                        Text("𝕏")
                            .font(.system(size: 13.5, weight: .black))
                        Text(L10n.shareToX)
                            .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Self.xBlack))
                    .overlay(Capsule().stroke(.white.opacity(0.42), lineWidth: 0.9))
                }
                .buttonStyle(GameOverPressStyle())

                if availableReplay != nil, let onSaveHighlight {
                    Button(action: onSaveHighlight) {
                        Image(systemName: hud.highlightSaveState == .saved ? "checkmark" : "square.and.arrow.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(hud.highlightSaveState == .saved ? Color.green : .white.opacity(0.9))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(0.12)))
                            .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
                    }
                    .buttonStyle(GameOverPressStyle())
                    .disabled(hud.highlightSaveState == .saving || hud.highlightSaveState == .saved)
                    .accessibilityLabel(hud.highlightSaveState == .saved ? L10n.highlightSaved : L10n.highlightSave)
                }

                Button(action: openSystemShare) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(.white.opacity(0.12)))
                        .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
                }
                .buttonStyle(GameOverPressStyle())
                .accessibilityLabel(L10n.shareOther)

                Button {
                    GameCenterManager.shared.showLeaderboard(for: hud.runMode)
                } label: {
                    Image(systemName: "list.number")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(.white.opacity(0.12)))
                        .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
                }
                .buttonStyle(GameOverPressStyle())
                .accessibilityLabel(L10n.leaderboardAction)

                Button(action: onReturnToMenu) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(.white.opacity(0.12)))
                        .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
                }
                .buttonStyle(GameOverPressStyle())
                .accessibilityLabel(L10n.backToTitle)
            }
        }
    }

    /// Distance, salary and the small stats on one line under the replay.
    private var compactResultRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(L10n.escapeHeadline)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(L10n.groupedNumber(stats.distanceMeters))
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(L10n.metersUnit)
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(palette.accentColor)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(L10n.payEarnedLabel)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(Self.billGreen.opacity(0.85))
                    .lineLimit(1)
                Text(L10n.salaryText(stats.score))
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Self.billGreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if bestSalary > 0 {
                    Text(L10n.bestSalaryLine(bestSalary, isRecord: stats.isNewRecord, isDaily: hud.runMode.isDaily))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(stats.isNewRecord ? palette.accentColor : .white.opacity(0.55))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Self.billGreen.opacity(0.09)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Self.billGreen.opacity(0.45))
            )

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                compactStat(icon: "flame.fill", value: "×\(max(1, stats.maxCombo))", label: L10n.maxCombo)
                compactStat(icon: "scope", value: "\(stats.perfectJumps)", label: L10n.perfectJumps)
                compactStat(icon: "arrow.down", value: "\(stats.slides)", label: L10n.slides)
                compactStat(icon: "bolt.fill", value: "\(stats.dashes)", label: L10n.dashes)
                if stats.flights > 0 {
                    compactStat(icon: "paperplane.fill", value: "\(stats.flights)", label: L10n.statFlights, tint: Color(red: 1.0, green: 0.85, blue: 0.25))
                }
            }
        }
    }

    private func compactStat(icon: String, value: String, label: String, tint: Color = .white) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .black))
                .foregroundStyle(tint.opacity(0.7))
            Text(value)
                .font(.system(size: 11.5, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint.opacity(0.95))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.07)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value)")
    }

    private var highlightSaveMessage: String? {
        switch hud.highlightSaveState {
        case .idle, .saving: return nil
        case .saved: return L10n.highlightSaved
        case .denied: return L10n.highlightSaveDenied
        case .failed: return L10n.highlightSaveFailed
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

            // One tap opens the share sheet with X first when the X app is installed.
            Button(action: shareToX) {
                HStack(spacing: 6) {
                    Text("𝕏")
                        .font(.system(size: 15, weight: .black))
                    Text(L10n.shareToX)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Capsule().fill(Self.xBlack))
                .overlay(Capsule().stroke(.white.opacity(0.42), lineWidth: 0.9))
            }
            .buttonStyle(GameOverPressStyle())

            if availableReplay != nil, let onSaveHighlight {
                Button(action: onSaveHighlight) {
                    Image(systemName: hud.highlightSaveState == .saved ? "checkmark" : "square.and.arrow.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(hud.highlightSaveState == .saved ? Color.green : .white.opacity(0.9))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(.white.opacity(0.12)))
                        .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
                }
                .buttonStyle(GameOverPressStyle())
                .disabled(hud.highlightSaveState == .saving || hud.highlightSaveState == .saved)
                .accessibilityLabel(hud.highlightSaveState == .saved ? L10n.highlightSaved : L10n.highlightSave)
            }

            Button(action: openSystemShare) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
            }
            .buttonStyle(GameOverPressStyle())
            .accessibilityLabel(L10n.shareOther)

            // Opens the leaderboard for the mode just played; signed-out players are offered sign-in.
            Button {
                GameCenterManager.shared.showLeaderboard(for: hud.runMode)
            } label: {
                Image(systemName: "list.number")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
            }
            .buttonStyle(GameOverPressStyle())
            .accessibilityLabel(L10n.leaderboardAction)

            Button(action: onReturnToMenu) {
                Image(systemName: "house.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .overlay(Circle().stroke(.white.opacity(0.24), lineWidth: 0.9))
            }
            .buttonStyle(GameOverPressStyle())
            .accessibilityLabel(L10n.backToTitle)
        }
    }

    /// Opens the X app composer directly when installed, otherwise opens X's web composer.
    /// (The dedicated system share icon beside it still shares the video clip & score card.)
    private func shareToX() {
        replayController.pause()
        let encoded = shareText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let appURL = URL(string: "twitter://post?message=\(encoded)")
        let webURL = URL(string: "https://twitter.com/intent/tweet?text=\(encoded)")
        if let appURL, UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL, options: [:], completionHandler: nil)
        } else if let webURL {
            UIApplication.shared.open(webURL, options: [:], completionHandler: nil)
        } else {
            openSystemShare()
        }
    }

    /// Shares the highlight clip (when ready), a score card of this result, and the caption.
    /// Each app then takes what it can post: the clip where video is allowed, otherwise the card.
    private func openSystemShare() {
        replayController.pause()
        let card = renderScoreCard()
        systemShare = SystemShareItem(
            text: shareText,
            title: "\(L10n.appTitle) · \(L10n.groupedNumber(stats.distanceMeters)) \(L10n.metersUnit)",
            image: card,
            videoURL: availableReplay.flatMap { shareableClipURL(from: $0.url) }
        )
    }

    /// Copies the clip to a readable file name. The share sheet shows that name, and a copy
    /// outside the highlight folder stays put if the result card is left while the sheet is up.
    private func shareableClipURL(from source: URL) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("highlight-share", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent("OffTheClock-\(stats.distanceMeters)m.mp4")
        try? FileManager.default.removeItem(at: destination)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            return destination
        } catch {
            return FileManager.default.fileExists(atPath: source.path) ? source : nil
        }
    }

    /// A clean score card for sharing: a frame from the clip (or the frozen run) behind the
    /// distance and salary, without buttons or replay controls.
    private func renderScoreCard() -> UIImage? {
        let backdrop = shareBackdrop() ?? hud.highlightThumbnail ?? snapshotResultScreen()

        let card = ShareScoreCard(
            backdrop: backdrop,
            palette: palette,
            distance: L10n.groupedNumber(stats.distanceMeters),
            metersUnit: L10n.metersUnit,
            headline: L10n.escapeHeadline,
            payLabel: L10n.payEarnedLabel,
            salary: L10n.salaryText(stats.score),
            isNewRecord: stats.isNewRecord,
            recordLabel: hud.runMode.isDaily ? L10n.dailyBest : L10n.newRecord,
            title: L10n.appTitle
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage ?? backdrop
    }

    /// A sharp frame from the clip for the score card. The on-screen thumbnail is only 480 px.
    private func shareBackdrop() -> UIImage? {
        guard let replay = availableReplay else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: replay.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1280, height: 1280)
        let time = CMTime(seconds: 0.4, preferredTimescale: 600)
        guard let frame = try? generator.copyCGImage(at: time, actualTime: nil) else { return nil }
        return UIImage(cgImage: frame)
    }

    /// Captures the payslip as it is on screen, including the frozen run behind the card.
    private func snapshotResultScreen() -> UIImage? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        return renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }
}

/// Lets the result card pause the replay while a share sheet is up and resume it afterwards.
@MainActor
final class HighlightReplayController {
    private weak var player: AVQueuePlayer?
    private var isPaused = false

    func attach(_ player: AVQueuePlayer?) {
        self.player = player
        if !isPaused { player?.play() }
    }

    func play() {
        isPaused = false
        player?.play()
    }

    func pause() {
        isPaused = true
        player?.pause()
    }
}

/// Looping, aspect-fit playback of the highlight clip. The clip carries the run's game audio;
/// the view pauses on disappear so nothing keeps playing behind the menu.
private struct HighlightReplayView: UIViewRepresentable {
    let url: URL
    let controller: HighlightReplayController
    let onFailure: () -> Void

    func makeUIView(context: Context) -> HighlightReplayUIView {
        HighlightReplayUIView()
    }

    func updateUIView(_ view: HighlightReplayUIView, context: Context) {
        if view.loadedURL != url {
            view.load(url: url, onFailure: onFailure)
            controller.attach(view.player)
        }
    }

    static func dismantleUIView(_ view: HighlightReplayUIView, coordinator: ()) {
        view.stop()
    }
}

final class HighlightReplayUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private(set) var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var failureObservers = Set<AnyCancellable>()
    private(set) var loadedURL: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func load(url: URL, onFailure: @escaping () -> Void) {
        stop()
        let queue = AVQueuePlayer()
        let looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
        self.looper = looper
        playerLayer.player = queue
        player = queue
        loadedURL = url

        let itemFailed = queue.publisher(for: \.currentItem)
            .map { item -> AnyPublisher<Bool, Never> in
                guard let item else { return Just(false).eraseToAnyPublisher() }
                return item.publisher(for: \.status).map { $0 == .failed }.eraseToAnyPublisher()
            }
            .switchToLatest()

        Publishers.Merge3(
            queue.publisher(for: \.status).map { $0 == .failed },
            looper.publisher(for: \.status).map { $0 == .failed },
            itemFailed
        )
        .filter { $0 }
        .receive(on: DispatchQueue.main)
        .sink { _ in onFailure() }
        .store(in: &failureObservers)

        NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak looper] notification in
                guard let item = notification.object as? AVPlayerItem,
                      looper?.loopingPlayerItems.contains(item) == true else { return }
                onFailure()
            }
            .store(in: &failureObservers)
    }

    func stop() {
        failureObservers.removeAll()
        player?.pause()
        looper?.disableLooping()
        player?.removeAllItems()
        playerLayer.player = nil
        player = nil
        looper = nil
        loadedURL = nil
    }
}

private struct SystemShareItem: Identifiable {
    let id = UUID()
    let text: String
    let title: String
    let image: UIImage?
    var videoURL: URL? = nil

    var activityItems: [Any] {
        let preview = image
        var items: [Any] = []
        // Video first. Apps that post a single attachment keep the clip and drop the still.
        if let videoURL {
            items.append(ShareActivityItem(payload: .video(videoURL), preview: preview, title: title, subject: title, hasVideo: true, showsPreview: image == nil))
        }
        if let image {
            items.append(ShareActivityItem(payload: .image(image), preview: preview, title: title, subject: title, hasVideo: videoURL != nil, showsPreview: true))
        }
        items.append(ShareActivityItem(payload: .text(text), preview: preview, title: title, subject: title, hasVideo: videoURL != nil, showsPreview: image == nil && videoURL == nil))
        return items
    }
}

/// One share payload. The system asks each destination separately, so a post that can carry
/// only one picture or clip still gets the caption, and apps that accept several get everything.
private final class ShareActivityItem: NSObject, UIActivityItemSource {
    enum Payload {
        case video(URL)
        case image(UIImage)
        case text(String)
    }

    let payload: Payload
    let preview: UIImage?
    let title: String
    let subject: String
    let hasVideo: Bool
    let showsPreview: Bool

    init(payload: Payload, preview: UIImage?, title: String, subject: String, hasVideo: Bool, showsPreview: Bool) {
        self.payload = payload
        self.preview = preview
        self.title = title
        self.subject = subject
        self.hasVideo = hasVideo
        self.showsPreview = showsPreview
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        rawValue
    }

    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        switch payload {
        case .video:
            // Saving or sending the clip is useful; copying it as a file is not.
            if activityType == .copyToPasteboard || activityType == .assignToContact { return nil }
            return rawValue
        case .image:
            // These destinations post one attachment. With a clip present, the clip is the post.
            if hasVideo && Self.postsSingleAttachment(activityType) { return nil }
            if activityType == .copyToPasteboard && hasVideo { return nil }
            return rawValue
        case .text:
            if activityType == .saveToCameraRoll || activityType == .assignToContact { return nil }
            return rawValue
        }
    }

    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        subject
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        guard showsPreview else { return nil }
        let metadata = LPLinkMetadata()
        metadata.title = title
        if let preview {
            metadata.imageProvider = NSItemProvider(object: preview)
            metadata.iconProvider = NSItemProvider(object: preview)
        }
        return metadata
    }

    private var rawValue: Any {
        switch payload {
        case .video(let url): return url
        case .image(let image): return image
        case .text(let text): return text
        }
    }

    /// Social apps whose composer takes one video or one image, plus the caption.
    private static func postsSingleAttachment(_ activityType: UIActivity.ActivityType?) -> Bool {
        guard let raw = activityType?.rawValue.lowercased() else { return false }
        let markers = [
            "twitter", "tweetie", "atebits", "instagram", "burbn", "facebook",
            "wechat", "tencent.xin", "weixin", "whatsapp", "telegram",
            "musically", "tiktok", "snapchat", "messenger"
        ]
        return markers.contains { raw.contains($0) }
    }
}

/// Landscape score card rendered for sharing: backdrop, headline distance, salary, record badge.
private struct ShareScoreCard: View {
    let backdrop: UIImage?
    let palette: ThemePalette
    let distance: String
    let metersUnit: String
    let headline: String
    let payLabel: String
    let salary: String
    let isNewRecord: Bool
    let recordLabel: String
    let title: String

    private static let billGreen = Color(red: 0.52, green: 0.90, blue: 0.58)

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if let backdrop {
                    Image(uiImage: backdrop)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    palette.skyTopColor
                }
            }
            .frame(width: 640, height: 360)
            .clipped()

            LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title)
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    if isNewRecord {
                        HStack(spacing: 4) {
                            Image(systemName: "crown.fill").font(.system(size: 10, weight: .black))
                            Text(recordLabel).font(.system(size: 11, weight: .black, design: .rounded))
                        }
                        .foregroundStyle(palette.accent.isLight ? Color.black : Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accentColor))
                    }
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(headline)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(distance)
                                .font(.system(size: 54, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text(metersUnit)
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundStyle(palette.accentColor)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(payLabel)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(Self.billGreen.opacity(0.9))
                        Text(salary)
                            .font(.system(size: 36, weight: .black, design: .rounded))
                            .foregroundStyle(Self.billGreen)
                    }
                }
            }
            .padding(22)
            .frame(width: 640, height: 360)
        }
        .frame(width: 640, height: 360)
    }
}

/// System share sheet, so the result can also go to Messages, WeChat, or anywhere else.
private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct GameOverPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.14, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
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
