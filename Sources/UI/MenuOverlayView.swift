import SwiftUI
import UIKit

/// Modern translucent title overlay rendered above the live animated rooftop scene.
public struct MenuOverlayView: View {
    public let hud: HUDState
    public let onStart: () -> Void
    public let onSelectTheme: (GameTheme) -> Void
    public let onSelectCity: (GameCity) -> Void
    public let onSelectTrack: (MusicTrack) -> Void
    public let onToggleMute: () -> Void
    /// Nil in previews and tests that do not exercise purchases; locked cities then stay locked.
    public let cityPack: CityPackStore?

    @State private var showDrawer = false
    #if DEBUG
    // `--show-city-pack` opens the paywall at launch so it can be screenshotted.
    @State private var showCityPack = ProcessInfo.processInfo.arguments.contains("--show-city-pack")
    #else
    @State private var showCityPack = false
    #endif
    @State private var topBarWidth: CGFloat = 780

    public init(
        hud: HUDState,
        onStart: @escaping () -> Void,
        onSelectTheme: @escaping (GameTheme) -> Void,
        onSelectCity: @escaping (GameCity) -> Void = { _ in },
        onSelectTrack: @escaping (MusicTrack) -> Void,
        onToggleMute: @escaping () -> Void,
        cityPack: CityPackStore? = nil
    ) {
        self.hud = hud
        self.onStart = onStart
        self.onSelectTheme = onSelectTheme
        self.onSelectCity = onSelectCity
        self.onSelectTrack = onSelectTrack
        self.onToggleMute = onToggleMute
        self.cityPack = cityPack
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
                Spacer(minLength: 6)
                heroCenter
                Spacer(minLength: 8)
                bottomDock
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)

            if showDrawer {
                drawerOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if showCityPack, let cityPack {
                CityPackPaywallView(
                    store: cityPack,
                    palette: palette,
                    onUnlocked: { showCityPack = false },
                    onClose: { showCityPack = false }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showCityPack)
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showDrawer)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        let compactTracks = topBarWidth < 900
        let showsJobTitle = topBarWidth >= 780
        let showsRecordLabel = topBarWidth >= 700
        return topBarRow(
            compactTracks: compactTracks,
            showsJobTitle: showsJobTitle,
            showsRecordLabel: showsRecordLabel
        )
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { topBarWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, width in
                        topBarWidth = width
                    }
            }
        )
    }

    private func topBarRow(compactTracks: Bool, showsJobTitle: Bool, showsRecordLabel: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            modeToggle
                .fixedSize(horizontal: true, vertical: false)

            if (hud.runMode.isDaily ? hud.dailyBestDistance : hud.bestDistance) > 0 ||
               (hud.runMode.isDaily ? hud.dailyBestScore : hud.bestScore) > 0 {
                bestRecordBadge(showsLabel: showsRecordLabel)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                drawerButton(showsJobTitle: showsJobTitle)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                trackSelector(compact: compactTracks)
                    .fixedSize(horizontal: true, vertical: false)
                // Same round icon size as the toggles beside it, so the tight landscape bar
                // only gives up one more icon width.
                leaderboardButton
                highlightToggleButton
                muteButton
            }
            .layoutPriority(1)
        }
    }

    private var modeToggle: some View {
        let today = RunMode.todayDateKey()
        return HStack(spacing: 2) {
            modePill(title: L10n.modeEndless, isActive: !hud.runMode.isDaily) {
                hud.runMode = .endless
            }
            modePill(title: L10n.modeDaily, isActive: hud.runMode.isDaily) {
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
                .font(.system(size: 12, weight: isActive ? .black : .semibold, design: .rounded))
                .foregroundStyle(isActive ? accentForeground : .white.opacity(0.80))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(isActive ? palette.accentColor : Color.clear)
                )
        }
        .buttonStyle(MenuSpringButtonStyle())
    }

    private func drawerButton(showsJobTitle: Bool) -> some View {
        Button {
            showDrawer = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.accentColor)
                Text("LV.\(hud.missions.level)")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                if showsJobTitle {
                    Text(L10n.jobTitle(forLevel: hud.missions.level))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(capsuleSurface)
            .overlay(capsuleBorder(highlighted: false))
        }
        .buttonStyle(MenuSpringButtonStyle())
    }

    private func bestRecordBadge(showsLabel: Bool) -> some View {
        let dist = hud.runMode.isDaily ? hud.dailyBestDistance : hud.bestDistance
        let sc = hud.runMode.isDaily ? hud.dailyBestScore : hud.bestScore
        return HStack(spacing: 8) {
            Image(systemName: hud.runMode.isDaily ? "calendar" : "trophy.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.accentColor)

            if dist > 0 {
                HStack(spacing: 2) {
                    Text("\(dist)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("m")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }

            if dist > 0 && sc > 0 {
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 1, height: 12)
            }

            if sc > 0 {
                HStack(spacing: 3) {
                    if showsLabel {
                        Text(hud.runMode.isDaily ? L10n.dailyBestLabel : L10n.bestLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.74))
                    }
                    Text(L10n.salaryText(sc))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(capsuleSurface)
        .overlay(capsuleBorder(highlighted: false))
    }

    private func trackSelector(compact: Bool) -> some View {
        HStack(spacing: 2) {
            if !compact {
                Image(systemName: "music.note")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.accentColor.opacity(0.9))
                    .padding(.leading, 6)
                    .padding(.trailing, 2)
            }

            ForEach(MusicTrack.allCases) { track in
                let isSelected = hud.selectedTrack == track
                Button {
                    onSelectTrack(track)
                } label: {
                    Text(compact ? track.compactMenuLabel : track.menuLabel)
                        .font(.system(size: 11, weight: isSelected ? .bold : .semibold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isSelected ? accentForeground : .white.opacity(0.86))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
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

    /// Opens the leaderboard for the selected mode, or asks Game Center to sign in when signed out.
    private var leaderboardButton: some View {
        Button {
            GameCenterManager.shared.showLeaderboard(for: hud.runMode)
        } label: {
            // Not a trophy: the best-record badge beside it already uses one.
            Image(systemName: "list.number")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: LandscapeLayout.menuIcon, height: LandscapeLayout.menuIcon)
                .background(circleSurface)
                .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.leaderboardAction)
    }

    /// Turns optional highlight clip recording on or off; persisted in UserDefaults.
    private var highlightToggleButton: some View {
        let enabled = hud.highlightRecordingEnabled
        return Button {
            hud.highlightRecordingEnabled.toggle()
        } label: {
            Image(systemName: enabled ? "video.fill" : "video.slash.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? .white : .white.opacity(0.55))
                .frame(width: LandscapeLayout.menuIcon, height: LandscapeLayout.menuIcon)
                .background(circleSurface)
                .overlay(Circle().stroke(enabled ? palette.accentColor.opacity(0.55) : .white.opacity(0.2), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.highlightToggle)
        .accessibilityValue(enabled ? "1" : "0")
    }

    private var muteButton: some View {
        Button {
            onToggleMute()
        } label: {
            Image(systemName: hud.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(hud.isMuted ? .white.opacity(0.55) : .white)
                .frame(width: LandscapeLayout.menuIcon, height: LandscapeLayout.menuIcon)
                .background(circleSurface)
                .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hud.isMuted ? L10n.unmuteAction : L10n.muteAction)
    }

    // MARK: - Hero Center

    private var heroCenter: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                MenuTitleView(accent: palette.accentColor)

                Text(L10n.subtitle)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .tracking(L10n.usesIdeographicTitle ? 3.6 : 1.2)
                    .foregroundStyle(.white.opacity(0.92))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 1)
            }

            Button(action: onStart) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .black))
                    Text(L10n.playButton)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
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
        VStack(spacing: 5) {
            cityPicker
            themePicker
            modifierMicroTag
            controlLegend
        }
        .padding(.horizontal, 4)
    }

    private var cityPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                cityPickerRow
                    .padding(.horizontal, 12)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .mask(scrollEdgeFade)
            .onAppear {
                proxy.scrollTo(hud.selectedCity, anchor: .center)
            }
            .onChange(of: hud.selectedCity) { _, city in
                withAnimation(.easeOut(duration: 0.22)) {
                    proxy.scrollTo(city, anchor: .center)
                }
            }
        }
    }

    private var cityPickerRow: some View {
        HStack(spacing: 6) {
            ForEach(GameCity.allCases) { city in
                let isSelected = hud.selectedCity == city
                let unlocked = city.isPlayable(ownsCityPack: cityPack?.ownsCityPack ?? false)
                let accent = Color(hex: city.profile.skyAccentHex)
                let hasArt = city.hasCustomArtPack
                Button {
                    guard unlocked else {
                        // A locked city opens the pack instead of doing nothing.
                        selectionHaptic()
                        showCityPack = true
                        return
                    }
                    selectionHaptic()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        onSelectCity(city)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accent)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().stroke(.white.opacity(isSelected ? 0.72 : 0.36), lineWidth: 0.6))

                        Text(L10n.cityLabel(for: city))
                            .lineLimit(1)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? .white : .white.opacity(unlocked ? (hasArt ? 0.84 : 0.72) : 0.45))

                        if !unlocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.6))
                        } else if isSelected && !hasArt {
                            Image(systemName: "sparkles")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(accent.opacity(0.9))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(isSelected ? palette.hudBgColor.opacity(0.94) : Color.black.opacity(0.30))
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? accent : Color.white.opacity(hasArt ? 0.18 : 0.11),
                                lineWidth: isSelected ? 1.3 : 0.75
                            )
                    )
                    .shadow(
                        color: isSelected ? accent.opacity(0.32) : .clear,
                        radius: 5,
                        x: 0,
                        y: 2
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(MenuSpringButtonStyle())
                .accessibilityLabel(unlocked ? L10n.cityLabel(for: city) : "\(L10n.cityLabel(for: city)), \(L10n.cityLocked)")
                .id(city)
            }
        }
    }

    private var themePicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                themePickerRow
                    .padding(.horizontal, 12)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .mask(scrollEdgeFade)
            .onAppear {
                proxy.scrollTo(hud.selectedTheme, anchor: .center)
            }
            .onChange(of: hud.selectedTheme) { _, theme in
                withAnimation(.easeOut(duration: 0.22)) {
                    proxy.scrollTo(theme, anchor: .center)
                }
            }
        }
    }

    private var themePickerRow: some View {
        HStack(spacing: 6) {
            ForEach(GameTheme.allCases) { theme in
                let isSelected = hud.selectedTheme == theme
                let unlocked = theme.isUnlockedForPlay
                let themePalette = theme.palette
                Button {
                    guard unlocked else { return }
                    selectionHaptic()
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
                            .frame(width: 8.5, height: 8.5)
                            .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 0.7))
                            .opacity(unlocked ? 1.0 : 0.45)

                        Text(L10n.themeLabel(for: theme))
                            .lineLimit(1)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? .white : .white.opacity(unlocked ? 0.80 : 0.42))

                        if !unlocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(isSelected ? themePalette.hudBgColor.opacity(0.92) : Color.black.opacity(0.32))
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? themePalette.accentColor : Color.white.opacity(unlocked ? 0.18 : 0.10),
                                lineWidth: isSelected ? 1.35 : 0.75
                            )
                    )
                    .shadow(
                        color: isSelected ? themePalette.accentColor.opacity(0.32) : .clear,
                        radius: 6,
                        x: 0,
                        y: 2
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(MenuSpringButtonStyle())
                .disabled(!unlocked)
                .id(theme)
            }
        }
    }

    private func selectionHaptic() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }

    private var scrollEdgeFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.02),
                .init(color: .black, location: 0.98),
                .init(color: .clear, location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var modifierMicroTag: some View {
        let base = "\(L10n.themeEffectLabel(for: hud.selectedTheme)) · \(L10n.cityTagline(for: hud.selectedCity))"
        let text = hud.selectedCity.hasCustomArtPack
            ? base
            : "\(base) · \(L10n.artComingSoonTag)"
        return Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.88))
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.28)))
            .overlay(Capsule().stroke(.white.opacity(0.10), lineWidth: 0.6))
            .allowsHitTesting(false)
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
                        Text(L10n.drawerTitle)
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Text("LV.\(level)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(accentForeground)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.accentColor))
                        Text(L10n.jobTitle(forLevel: level))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    Spacer()
                    Button {
                        showDrawer = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                }

                // Active 3 missions
                HStack(spacing: 8) {
                    ForEach(store.activeMissions.prefix(3)) { mission in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(mission.title)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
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
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.72))
                                Spacer()
                                Text("+\(mission.xpReward) XP")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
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
                    Text(L10n.trailSkinTitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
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
                                        Text(L10n.skinDisplayName(for: skin))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                            .font(.system(size: 11.5, weight: selected ? .black : .semibold, design: .rounded))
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
            .frame(maxWidth: 560)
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

    /// Animated one-thumb gesture legend: tap, swipe down, swipe right, swipe up.
    /// Four chips use the compact-friendly spacing in `GestureLegendRow` so landscape iPhones stay unclipped.
    private var controlLegend: some View {
        ViewThatFits(in: .horizontal) {
            GestureLegendRow(tint: palette.accentColor, compact: false)
                .fixedSize(horizontal: true, vertical: false)
            GestureLegendRow(tint: palette.accentColor, compact: true)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.38)))
        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.7))
        .allowsHitTesting(false)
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

private extension MusicTrack {
    var menuLabel: String {
        switch self {
        case .run: return "160 Loop"
        case .daringescape: return "The Rush"
        case .machrunner: return "Liquid Flame"
        }
    }

    var compactMenuLabel: String {
        switch self {
        case .run: return "Loop"
        case .daringescape: return "Rush"
        case .machrunner: return "Flame"
        }
    }
}

/// Big title with a slow sunset gradient, a soft glow, and a light streak that sweeps
/// across the letters every few seconds. Sized per script: CJK glyphs read larger.
private struct MenuTitleView: View {
    let accent: Color

    @State private var entered = false

    private var size: CGFloat { L10n.usesIdeographicTitle ? 66 : 48 }
    private var tracking: CGFloat { L10n.usesIdeographicTitle ? 8 : 1.2 }

    private var titleFont: Font {
        .system(size: size, weight: .black, design: L10n.usesIdeographicTitle ? .default : .rounded)
    }

    private var titleText: some View {
        Text(L10n.appTitle)
            .font(titleFont)
            .tracking(tracking)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            // Sweep takes 1.1s, then rests until the next 3.6s cycle.
            let cycle = t.truncatingRemainder(dividingBy: 3.6)
            let sweep = CGFloat(min(max(cycle / 1.1, 0), 1))
            let glow = 0.55 + 0.25 * sin(t * 1.8)

            ZStack {
                // Extruded shadow gives the letters weight against the sky.
                titleText
                    .foregroundStyle(Color.black.opacity(0.38))
                    .offset(x: 0, y: 4)
                    .blur(radius: 1.2)

                titleText
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 1.0, green: 0.95, blue: 0.86), accent],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: accent.opacity(glow), radius: 18, x: 0, y: 0)
                    .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 3)

                // Light streak clipped to the glyphs.
                GeometryReader { geo in
                    let band = geo.size.width * 0.28
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.0), .white.opacity(0.95), .white.opacity(0.0), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: band)
                    .offset(x: -band + (geo.size.width + band * 2) * sweep)
                    .blendMode(.screen)
                    .opacity(cycle < 1.1 ? 1 : 0)
                }
                .mask(titleText)
                .allowsHitTesting(false)
            }
            .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .frame(height: size * 1.25)
        .scaleEffect(entered ? 1.0 : 0.82)
        .opacity(entered ? 1.0 : 0.0)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) {
                entered = true
            }
        }
        .accessibilityAddTraits(.isHeader)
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
