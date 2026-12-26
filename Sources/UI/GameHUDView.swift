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
    public let onSelectTheme: (GameTheme) -> Void

    @State private var calloutVisible = false
    @State private var calloutScale: CGFloat = 0.65
    @State private var calloutOffsetY: CGFloat = 10
    @State private var displayedCalloutText: String = ""
    @State private var displayedCalloutKind: CalloutKind = .perfect
    @State private var calloutHideTask: Task<Void, Never>?
    @State private var surgeBlockedScale: CGFloat = 1
    @State private var surgeBlockedOffset: CGFloat = 0
    @State private var showSurgeNeedFullHint = false
    @State private var surgeNeedFullHintTask: Task<Void, Never>?

    public init(
        hud: HUDState,
        onPauseToggle: @escaping () -> Void,
        onResume: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onReturnToMenu: @escaping () -> Void,
        onToggleMute: @escaping () -> Void,
        onSelectTheme: @escaping (GameTheme) -> Void
    ) {
        self.hud = hud
        self.onPauseToggle = onPauseToggle
        self.onResume = onResume
        self.onRestart = onRestart
        self.onReturnToMenu = onReturnToMenu
        self.onToggleMute = onToggleMute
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
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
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
                // Gesture cue (slide / dash lesson, fumble hint) sits just above the surge gauge.
                // Neither is hit-testable, so taps still reach the scene.
                coachCueOverlay
                    .padding(.bottom, 5)
                bottomSurgeBar
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.missionToast)
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .opacity(hud.phase == .paused ? 0.35 : 1.0)
            .allowsHitTesting(hud.phase == .playing)

            // Top-center celebrations: milestone banner, with "+N" popups just beneath it,
            // plus the transient district transition pill when no milestone banner occupies the slot.
            // Drawn above the HUD row; none of these layers are hit-testable.
            if hud.phase == .playing {
                // Right edge, just under the telemetry card: the runner holds the left of the
                // screen, and a jump carries them straight through the old top-left slot.
                abilityOverlay
                    .padding(.top, 84)
                    .padding(.trailing, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .allowsHitTesting(false)

                celebrationOverlay
                    .padding(.top, 54)
                    .frame(maxHeight: .infinity, alignment: .top)

                if let district = hud.districtBanner, !district.isEmpty, hud.milestoneBanner == nil,
                   hud.scorePopup == nil, hud.missionToast == nil, hud.coachCue == nil, !hud.abilityJustAcquired {
                    districtBannerPill(title: district)
                        .id(hud.districtBannerID)
                        .padding(.top, 54)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(MotionEffectsPolicy.prefersReducedMotion ? .identity : .opacity)
                        .allowsHitTesting(false)
                }
            }

            // Pause modal card
            if hud.phase == .paused {
                pauseOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: hud.phase)
        .animation(MotionEffectsPolicy.prefersReducedMotion ? nil : .easeOut(duration: 0.15), value: hud.districtBanner)
        .animation(MotionEffectsPolicy.prefersReducedMotion ? nil : .easeOut(duration: 0.15), value: hud.districtBannerID)
        .onChange(of: hud.calloutID) { _, _ in
            showCalloutToast()
        }
        .onChange(of: hud.flightBlockedPulseID) { _, newID in
            guard newID > 0, hud.stats.energy < GameConfig.flightMinEnergy else { return }
            flashBlockedFlightMeter()
        }
        .onDisappear {
            calloutHideTask?.cancel()
            surgeNeedFullHintTask?.cancel()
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

    private func districtBannerPill(title: String) -> some View {
        let cityAccent = Color(hex: hud.selectedCity.profile.skyAccentHex)
        return HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(cityAccent)
            Text(title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(.white.opacity(0.96))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(palette.hudBgColor.opacity(0.92))
                .overlay(Capsule().fill(palette.hudBgColor.opacity(0.76)))
        )
        .overlay(
            Capsule()
                .stroke(cityAccent.opacity(0.62), lineWidth: 1.0)
        )
        .shadow(color: cityAccent.opacity(0.28), radius: 8, x: 0, y: 2)
        .shadow(color: .black.opacity(0.28), radius: 4, x: 0, y: 1)
        .allowsHitTesting(false)
    }

    // MARK: - Gesture Coach Cue

    /// Keep auto-shown gesture/status instruction capsules for brand-new players;
    /// experienced players still see explicit coach lessons and critical flight warnings.
    private var showVerboseHints: Bool {
        CoachStore.isEarlyRun
    }

    @ViewBuilder
    private var coachCueOverlay: some View {
        ZStack {
            if hud.phase == .playing {
                if hud.isFlying {
                    if hud.isFlightWarning || showVerboseHints {
                        flyingCuePill
                    }
                } else if hud.coachCue == .slide {
                    slideCuePill
                } else if hud.coachCue == .flight || (hud.flightReady && showVerboseHints) {
                    flightReadyCuePill
                } else if (hud.coachCue == .dash || (hud.energyReady && showVerboseHints)), !hud.isDashing {
                    dashReadyCuePill
                } else if hud.coachCue == .fumble {
                    fumbleCuePill
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.coachCue)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.energyReady)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hud.flightReady)
        .animation(.spring(response: 0.22, dampingFraction: 0.82), value: hud.isDashing)
        .animation(.spring(response: 0.22, dampingFraction: 0.82), value: hud.isFlying)
        .animation(.easeOut(duration: 0.16), value: hud.isFlightWarning)
        .allowsHitTesting(false)
    }

    private var flyingCuePill: some View {
        let warning = hud.isFlightWarning
        let tint = warning
            ? Color(red: 1.0, green: 0.38, blue: 0.28)
            : Color(red: 1.0, green: 0.85, blue: 0.25)
        return HStack(spacing: 6) {
            Image(systemName: warning ? "exclamationmark.triangle.fill" : "paperplane.fill")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(tint)
            Text(warning ? L10n.flightEndingHint : L10n.flightActiveHint)
                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(warning ? 1.0 : 0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(palette.hudBgColor.opacity(warning ? 0.82 : 0.68))
                .overlay(Capsule().fill(tint.opacity(warning ? 0.16 : 0.10)))
        )
        .overlay(
            Capsule()
                .stroke(tint.opacity(warning ? 0.88 : 0.55), lineWidth: warning ? 1.2 : 0.9)
        )
        .shadow(color: tint.opacity(warning ? 0.42 : 0.22), radius: warning ? 8 : 6, x: 0, y: 2)
        .scaleEffect(warning && hud.beatPulse > 0.5 ? 1.04 : 1.0)
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }

    private var slideCuePill: some View {
        HStack(spacing: 8) {
            GestureCueDot(kind: .swipeDown, tint: palette.accentColor, size: 30)
            Text(hud.coachSlideStartHint ? L10n.coachSlideStartCue : L10n.coachSlideCue)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
        }
        .font(.system(size: 12.5, weight: .heavy, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.84)))
        .overlay(Capsule().stroke(palette.accentColor.opacity(0.65), lineWidth: 1.0))
        .shadow(color: palette.accentColor.opacity(0.25), radius: 8, x: 0, y: 2)
        .id(hud.coachCueID)
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    private var flightReadyCuePill: some View {
        let gold = Color(red: 1.0, green: 0.85, blue: 0.25)
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let breath = 1.0 + 0.025 * sin(t * 3.2)
            HStack(spacing: 7) {
                GestureCueDot(kind: .swipeUp, tint: gold, size: 30)
                Text(L10n.coachFlightCue)
                    .font(.system(size: 12.5, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(palette.hudBgColor.opacity(0.80))
                    .overlay(Capsule().fill(gold.opacity(0.14)))
            )
            .overlay(
                Capsule()
                    .stroke(gold.opacity(0.80), lineWidth: 1.2)
            )
            .shadow(color: gold.opacity(0.36), radius: 9, x: 0, y: 2)
            .scaleEffect(breath)
        }
        .id(hud.coachCueID)
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    private var dashReadyCuePill: some View {
        let percent = Int((hud.stats.energy * 100).rounded())
        return HStack(spacing: 6) {
            GestureCueDot(kind: .swipeRight, tint: palette.secondaryAccentColor, size: 28)
            Text(L10n.surgeReadyCue(percent))
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.82)))
        .overlay(Capsule().stroke(palette.secondaryAccentColor.opacity(0.68), lineWidth: 1.0))
        .shadow(color: palette.secondaryAccentColor.opacity(0.24), radius: 7, x: 0, y: 2)
        .id(hud.coachCue == .dash ? hud.coachCueID : 0)
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }

    private var fumbleCuePill: some View {
        HStack(spacing: 6) {
            GestureCueDot(kind: .swipeDown, tint: .white.opacity(0.9), size: 22)
            GestureCueDot(kind: .swipeRight, tint: .white.opacity(0.9), size: 22)
            GestureCueDot(kind: .swipeUp, tint: Color(red: 1.0, green: 0.85, blue: 0.25), size: 22)
            Text(L10n.coachFumbleHint)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .multilineTextAlignment(.leading)
        }
        .font(.system(size: 11.5, weight: .heavy, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.84)))
        .overlay(Capsule().stroke(palette.accentColor.opacity(0.65), lineWidth: 1.0))
        .shadow(color: palette.accentColor.opacity(0.24), radius: 8, x: 0, y: 2)
        .id(hud.coachCueID)
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }

    // MARK: - Top Row

    private var topHUDRow: some View {
        HStack(alignment: .top, spacing: 10) {
            // Top-left utility buttons + compact non-interactive status pills
            HStack(alignment: .center, spacing: 7) {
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
                statusMicroPills
                    .allowsHitTesting(false)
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

    private var statusMicroPills: some View {
        HStack(spacing: 5) {
            cityCodeBadge

            if hud.shieldActive {
                shieldStatusBadge
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }

            if hud.windDirection != 0 {
                windStatusBadge
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: hud.shieldActive)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: hud.windDirection)
    }

    private var cityCodeBadge: some View {
        let accent = Color(hex: hud.selectedCity.profile.skyAccentHex)
        return HStack(spacing: 4) {
            Circle()
                .fill(accent)
                .frame(width: 6, height: 6)
            Text(hud.selectedCity.profile.shortCode)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.76)))
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.cityLabel(for: hud.selectedCity))
    }

    private var shieldStatusBadge: some View {
        let shieldCyan = Color(hex: 0x3DF2C8)
        return Image(systemName: "shield.fill")
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(shieldCyan)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(palette.hudBgColor.opacity(0.84))
                    .overlay(Capsule().fill(shieldCyan.opacity(0.18)))
            )
            .overlay(Capsule().stroke(shieldCyan.opacity(0.82), lineWidth: 1.0))
            .shadow(color: shieldCyan.opacity(0.55), radius: 6, x: 0, y: 0)
            .accessibilityLabel(L10n.shieldSavedCallout)
    }

    private var abilityOverlay: some View {
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let entrance: AnyTransition = reduced ? .opacity : .offset(y: -8).combined(with: .opacity)
        return GeometryReader { geometry in
            let width = min(282, geometry.size.width * 0.40)
            ZStack(alignment: .topTrailing) {
                if let ability = hud.activeAbility {
                    if hud.abilityJustAcquired {
                        abilityPickupBanner(ability, width: width)
                            .transition(entrance)
                    } else {
                        abilityStatus(ability)
                            .transition(.opacity)
                    }
                } else if hud.abilityGuardJustBlocked {
                    abilityStatus(.briefcaseGuard, blocked: true)
                        .transition(entrance)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .animation(.easeOut(duration: 0.18), value: hud.activeAbility)
            .animation(.easeInOut(duration: 0.18), value: hud.abilityJustAcquired)
            .animation(.easeOut(duration: 0.18), value: hud.abilityGuardJustBlocked)
        }
    }

    private var abilityTint: Color {
        hud.abilityEnding ? .orange : Color(uiColor: PickupStyle.ability.ring)
    }

    /// See-through enough that a runner, roof edge or gap behind the panel stays readable,
    /// while the dark fill and text shadows keep the lettering legible over pale facades.
    private static let abilityPanelFill: [Color] = [
        Color(red: 0.18, green: 0.08, blue: 0.28).opacity(0.50),
        Color(red: 0.055, green: 0.035, blue: 0.11).opacity(0.50)
    ]
    private static let abilityTextShadow = Color.black.opacity(0.85)

    /// Long enough to read during a run; the quieter status takes over once the pickup is understood.
    private func abilityPickupBanner(_ ability: RunAbility, width: CGFloat) -> some View {
        let tint = abilityTint
        let shape = RoundedRectangle(cornerRadius: 13)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Image(systemName: abilitySymbol(ability))
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(Color(red: 0.12, green: 0.06, blue: 0.19))
                    .frame(width: 46, height: 46)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.abilityAcquired)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.9)
                        .foregroundStyle(tint)
                        .shadow(color: Self.abilityTextShadow, radius: 1.5)
                    Text(L10n.abilityName(ability))
                        .font(.system(size: 23, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: Self.abilityTextShadow, radius: 1.5, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                Spacer(minLength: 2)
                abilityTime(tint, size: 14)
            }
            HStack(spacing: 8) {
                Text(L10n.abilityHint(ability))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: Self.abilityTextShadow, radius: 1.5, y: 1)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if ability == .tripleJump {
                    Spacer(minLength: 0)
                    abilityJumpPips(tint, size: 15)
                }
            }
        }
        .padding(11)
        .padding(.leading, 3)
        .frame(width: width, alignment: .leading)
        .background {
            shape.fill(LinearGradient(
                colors: Self.abilityPanelFill,
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        }
        .overlay(alignment: .leading) {
            Capsule().fill(tint).frame(width: 4)
                .padding(.vertical, 10)
        }
        .overlay { shape.strokeBorder(tint.opacity(0.9), lineWidth: 1.5) }
        .shadow(color: tint.opacity(0.24), radius: 9, y: 2)
        .accessibilityElement(children: .combine)
    }

    private func abilityStatus(_ ability: RunAbility, blocked: Bool = false) -> some View {
        let tint = blocked ? Color(red: 0.60, green: 0.98, blue: 0.83) : abilityTint
        return HStack(spacing: 7) {
            Image(systemName: blocked ? "checkmark.shield.fill" : abilitySymbol(ability))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(blocked ? L10n.abilityGuardSaved : L10n.abilityName(ability))
                .font(.system(size: blocked ? 17 : 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: Self.abilityTextShadow, radius: 1.5, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if !blocked {
                abilityTime(tint, size: 12)
                if ability == .tripleJump {
                    abilityJumpPips(tint, size: 13)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, blocked ? 9 : 6)
        .background(Color(red: 0.075, green: 0.047, blue: 0.125).opacity(0.55), in: Capsule())
        .overlay { Capsule().strokeBorder(tint.opacity(0.75), lineWidth: 1) }
        .shadow(color: .black.opacity(0.36), radius: 4, y: 2)
        .accessibilityElement(children: .combine)
    }

    private func abilityTime(_ tint: Color, size: CGFloat) -> some View {
        Text(Duration.seconds(Int64(hud.abilitySecondsLeft)).formatted(.units(allowed: [.seconds], width: .narrow)))
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .shadow(color: Self.abilityTextShadow, radius: 1.5)
            .fixedSize()
    }

    private func abilityJumpPips(_ tint: Color, size: CGFloat) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<RunAbility.tripleJump.airJumps, id: \.self) { jump in
                let available = jump < hud.abilityAirJumpsLeft
                Image(systemName: available ? "chevron.up.circle.fill" : "chevron.up.circle")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(available ? tint : .white.opacity(0.42))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.abilityAirJumpsLeft(hud.abilityAirJumpsLeft))
    }

    private func abilitySymbol(_ ability: RunAbility) -> String {
        switch ability {
        case .grow: return "arrow.up.left.and.arrow.down.right"
        case .shrink: return "arrow.down.right.and.arrow.up.left"
        case .slowMotion: return "clock.fill"
        case .springShoes: return "shoe.fill"
        case .umbrellaGlide: return "umbrella.fill"
        case .tripleJump: return "figure.jumprope"
        case .briefcaseGuard: return "briefcase.fill"
        case .magnet: return "dollarsign.arrow.circlepath"
        case .rush: return "bolt.fill"
        }
    }

    private var windStatusBadge: some View {
        let isTailwind = hud.windDirection > 0
        let windTint = isTailwind ? Color(hex: 0x7EC8FF) : Color(hex: 0xFF9F43)
        return HStack(spacing: 3) {
            Image(systemName: "wind")
            Image(systemName: isTailwind ? "arrow.right" : "arrow.left")
        }
        .font(.system(size: 11, weight: .black))
        .foregroundStyle(windTint)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.84)))
        .overlay(Capsule().stroke(windTint.opacity(0.72), lineWidth: 0.9))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isTailwind ? L10n.windTailwindLabel : L10n.windHeadwindLabel)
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
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isDimmed ? .white.opacity(0.5) : tint)
                .frame(width: LandscapeLayout.hudButton, height: LandscapeLayout.hudButton)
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
                    .tracking(1.0)
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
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
        .frame(minHeight: 40)
        .frame(maxWidth: 240)
    }

    private var telemetryCluster: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                // Distance
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(hud.stats.distanceMeters)")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .hudSingleLine()
                    Text("m")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.accentColor)
                        .hudSingleLine()
                }
                .hudSingleLine()

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 1, height: 28)

                // Salary (the score, paid out in dollars)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(L10n.salaryLabel.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(L10n.salaryText(hud.stats.score))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .hudSingleLine()
                        .contentTransition(.numericText(value: Double(hud.stats.score)))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.hudBgColor.opacity(0.92))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.hudBgColor.opacity(0.76))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white.opacity(0.18), lineWidth: 0.8)
            )

            outfitIntegrityStrip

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

    private static let flightGold = Color(red: 1.0, green: 0.878, blue: 0.400)
    private static let flightAmber = Color(red: 1.0, green: 0.584, blue: 0.0)
    private static let outfitSymbols = ["briefcase.fill", "shoeprints.fill", "tshirt.fill", "person.fill"]

    /// Compact 4-item outfit integrity strip under the telemetry card.
    private var outfitIntegrityStrip: some View {
        HStack(spacing: 4) {
            Text(L10n.outfitIntegrityLabel)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            ForEach(0..<4, id: \.self) { index in
                let kept = index >= hud.outfitStage
                ZStack {
                    Circle()
                        .fill(kept ? palette.accentColor.opacity(0.22) : .white.opacity(0.06))
                    Image(systemName: Self.outfitSymbols[index])
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(kept ? palette.accentColor : .white.opacity(0.22))
                    if !kept {
                        Capsule()
                            .fill(.white.opacity(0.55))
                            .frame(width: 13, height: 1.2)
                            .rotationEffect(.degrees(-42))
                    }
                }
                .frame(width: 18, height: 18)
                .overlay(
                    Circle()
                        .stroke(kept ? palette.accentColor.opacity(0.55) : .white.opacity(0.12), lineWidth: 0.7)
                )
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.hudBgColor.opacity(0.78)))
        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.7))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.outfitIntegrityLabel)
        .accessibilityValue(L10n.outfitRank(forStage: hud.outfitStage))
    }

    private static let surgeCool = Color(red: 0.44, green: 0.78, blue: 0.96)
    private static let surgeBarWidth: CGFloat = 150

    /// Always-on surge gauge pinned to the bottom center, where the thumb can glance at it.
    /// Under half charge it stays a calm cool blue; past 50% it warms to the dash color,
    /// and at full charge it turns gold for the swipe-up flight.
    private var bottomSurgeBar: some View {
        surgeMeter
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(palette.hudBgColor.opacity(0.92))
                    .overlay(Capsule().fill(palette.hudBgColor.opacity(0.72)))
            )
            .overlay(
                Capsule()
                    .stroke(
                        hud.flightReady
                            ? Self.flightGold.opacity(0.7)
                            : (hud.energyReady ? palette.secondaryAccentColor.opacity(0.55) : .white.opacity(0.16)),
                        lineWidth: 0.9
                    )
            )
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
    }

    /// Non-interactive surge charge gauge. Three readable tiers: charging, dash-ready, flight-ready.
    /// Fixed-size layout with no GeometryReader so the percent text never clips.
    private var surgeMeter: some View {
        let shouldAnimate = hud.flightReady || hud.energyReady
        return Group {
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    surgeMeterContent(now: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                surgeMeterContent(now: 0)
            }
        }
        .scaleEffect(surgeBlockedScale)
        .offset(x: surgeBlockedOffset)
        // The gauge sits at the bottom edge, so the "full to fly" hint pops up above it.
        .overlay(alignment: .top) {
            if showSurgeNeedFullHint {
                Text(L10n.surgeNeedFullHint)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(Self.flightGold)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.hudBgColor.opacity(0.92)))
                    .overlay(Capsule().stroke(Self.flightGold.opacity(0.8), lineWidth: 0.8))
                    .fixedSize()
                    .offset(y: -24)
                    .transition(.opacity.combined(with: .scale(scale: 0.86)))
            }
        }
        .accessibilityLabel(L10n.surgeMeterLabel)
        .accessibilityValue(L10n.surgeCharging(Int((hud.stats.energy * 100).rounded())))
    }

    private func surgeMeterContent(now: TimeInterval) -> some View {
        let energy = CGFloat(hud.stats.energy)
        let percent = Int((hud.stats.energy * 100).rounded())
        let dashReady = hud.energyReady && !hud.flightReady
        let flightReady = hud.flightReady
        let beatPulse = hud.beatPulse > 0.5
        let flightPulse = flightReady ? (0.5 + 0.5 * sin(now * 5.4)) : 0
        let barWidth = Self.surgeBarWidth
        let shimmerX = dashReady || flightReady
            ? CGFloat((now.truncatingRemainder(dividingBy: 1.15) / 1.15) * Double(barWidth + 20) - 12)
            : 0
        let ringScale: CGFloat = {
            if flightReady { return 1.0 + CGFloat(0.06 + 0.05 * flightPulse) }
            if dashReady && beatPulse { return 1.12 }
            return 1.0
        }()
        let percentColor: Color = {
            if flightReady { return Self.flightGold }
            if dashReady { return palette.secondaryAccentColor }
            return Self.surgeCool
        }()

        return HStack(spacing: 7) {
            ZStack {
                if flightReady {
                    // Full charge is a paper plane lifting off. No ring, and no flame.
                    SurgeLift(now: now, pulse: flightPulse)
                        .frame(width: 34, height: 34)
                } else {
                    if dashReady {
                        Circle()
                            .fill(palette.secondaryAccentColor.opacity(beatPulse ? 0.28 : 0.14))
                            .frame(width: 40, height: 40)
                            .opacity(0.9)
                    }

                    Circle()
                        .stroke(.white.opacity(dashReady ? 0.28 : 0.16), lineWidth: 3.2)

                    Circle()
                        .trim(from: 0, to: energy)
                        .stroke(
                            dashReady
                                ? AngularGradient(
                                    colors: [palette.accentColor, palette.secondaryAccentColor, palette.accentColor],
                                    center: .center
                                )
                                : AngularGradient(colors: [Self.surgeCool.opacity(0.7), Self.surgeCool], center: .center),
                            style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.08), value: energy)

                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(dashReady ? palette.secondaryAccentColor : Self.surgeCool.opacity(0.8))
                }
            }
            .frame(width: 34, height: 34)
            .scaleEffect(ringScale)
            .shadow(
                color: flightReady
                    ? Self.flightGold.opacity(0.45 + 0.35 * flightPulse)
                    : (dashReady ? palette.secondaryAccentColor.opacity(beatPulse ? 0.72 : 0.4) : .clear),
                radius: flightReady ? 9 : (dashReady ? (beatPulse ? 8 : 5) : 0)
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text("\(percent)%")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(percentColor)
                        .lineLimit(1)

                    if flightReady {
                        Text(L10n.surgeFlightBadge)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(Color(red: 0.18, green: 0.10, blue: 0.02))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Self.flightGold))
                    } else if dashReady {
                        Text(L10n.surgeDashBadge)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(palette.secondaryAccent.isLight ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.secondaryAccentColor.opacity(0.92)))
                    }
                }

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .frame(width: barWidth, height: 7)
                    Capsule()
                        .fill(
                            flightReady
                                ? LinearGradient(colors: [Self.flightGold, Self.flightAmber], startPoint: .leading, endPoint: .trailing)
                                : (dashReady
                                    ? LinearGradient(colors: [palette.secondaryAccentColor, palette.accentColor], startPoint: .leading, endPoint: .trailing)
                                    : LinearGradient(colors: [Self.surgeCool.opacity(0.75), Self.surgeCool], startPoint: .leading, endPoint: .trailing))
                        )
                        .frame(width: max(3, barWidth * energy), height: 7)
                        .animation(.easeOut(duration: 0.18), value: dashReady)
                    if dashReady || flightReady {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .white.opacity(flightReady ? 0.7 : 0.45), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 16, height: 7)
                            .offset(x: shimmerX)
                            .mask(
                                Capsule()
                                    .frame(width: max(3, barWidth * energy), height: 7)
                                    .frame(width: barWidth, alignment: .leading)
                            )
                    }
                    Rectangle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 1.2, height: 9)
                        .offset(x: barWidth * 0.5 - 0.6)
                    if flightReady {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(Self.flightGold)
                            .rotationEffect(.degrees(-18))
                            .offset(x: barWidth - 8, y: -1 - CGFloat(flightPulse) * 2)
                    }
                }
                .frame(width: barWidth, height: 9)
            }
            .fixedSize()
        }
        .fixedSize()
        .opacity(dashReady || flightReady ? 1.0 : 0.92)
    }

    /// Full-charge cue: a gold paper plane that lifts, matching the swipe-up flight.
    private struct SurgeLift: View {
        let now: TimeInterval
        let pulse: Double

        var body: some View {
            let lift = CGFloat(sin(now * 3.2)) * 1.6
            ZStack {
                Capsule()
                    .fill(GameHUDView.flightGold.opacity(0.22 + 0.12 * pulse))
                    .frame(width: 28, height: 28)
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(GameHUDView.flightGold)
                    .rotationEffect(.degrees(-16))
                    .offset(y: -lift)
            }
        }
    }

    private func flashBlockedFlightMeter() {
        surgeNeedFullHintTask?.cancel()
        withAnimation(.spring(response: 0.16, dampingFraction: 0.42)) {
            surgeBlockedScale = 1.16
            surgeBlockedOffset = 3.5
            showSurgeNeedFullHint = true
        }
        surgeNeedFullHintTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) {
                surgeBlockedOffset = -3.5
            }
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.62)) {
                surgeBlockedScale = 1.0
                surgeBlockedOffset = 0
            }
            try? await Task.sleep(for: .milliseconds(920))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                showSurgeNeedFullHint = false
            }
        }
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
                VStack(spacing: 4) {
                    HStack(spacing: 10) {
                        Text(L10n.pausedTitle)
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Button(action: onToggleMute) {
                            Image(systemName: hud.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(hud.isMuted ? .white.opacity(0.55) : .white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(.white.opacity(0.14)))
                                .overlay(Circle().stroke(.white.opacity(0.22), lineWidth: 0.8))
                        }
                        .buttonStyle(HUDPressStyle())
                        .accessibilityLabel(hud.isMuted ? L10n.unmuteAction : L10n.muteAction)
                    }
                    Text("\(L10n.cityLabel(for: hud.selectedCity)) · \(L10n.themeLabel(for: hud.selectedTheme)) · \(hud.stats.distanceMeters)m")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.accentColor)
                }

                // Quick theme switcher inside pause modal (centered cleanly)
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
                                        .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                                        .foregroundStyle(isSelected ? .white : .white.opacity(0.84))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? tp.hudBgColor.opacity(0.95) : .white.opacity(0.10))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? tp.accentColor : .white.opacity(0.20), lineWidth: isSelected ? 1.2 : 0.7)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

                ViewThatFits(in: .horizontal) {
                    pauseActionRow
                    pauseActionColumn
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: 560)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(palette.hudBgColor.opacity(0.92))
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

    private var pauseActionRow: some View {
        HStack(spacing: 10) {
            pauseResumeButton
            pauseRestartButton
            pauseMenuButton
        }
    }

    private var pauseActionColumn: some View {
        VStack(spacing: 8) {
            pauseResumeButton
            HStack(spacing: 10) {
                pauseRestartButton
                pauseMenuButton
            }
        }
    }

    private var pauseResumeButton: some View {
        Button(action: onResume) {
            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .black))
                Text(L10n.resume)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(accentForeground)
            .padding(.horizontal, 20)
            .padding(.vertical, 11)
            .background(Capsule().fill(palette.accentColor))
        }
        .buttonStyle(HUDPressStyle())
    }

    private var pauseRestartButton: some View {
        Button(action: onRestart) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .bold))
                Text(L10n.restart)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Capsule().fill(.white.opacity(0.14)))
            .overlay(Capsule().stroke(.white.opacity(0.24), lineWidth: 0.9))
        }
        .buttonStyle(HUDPressStyle())
    }

    private var pauseMenuButton: some View {
        Button(action: onReturnToMenu) {
            Text(L10n.returnToMenu)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Capsule().fill(.white.opacity(0.08)))
                .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.8))
        }
        .buttonStyle(HUDPressStyle())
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
        case .flight:
            return Color(red: 1.0, green: 0.85, blue: 0.25)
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

private extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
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
