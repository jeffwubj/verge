import SwiftUI
import UIKit

/// Modern translucent title overlay rendered above the live animated rooftop scene.
public struct MenuOverlayView: View {
    public let hud: HUDState
    public let onStart: () -> Void
    public let onSelectTheme: (GameTheme) -> Void
    public let onSelectCity: (GameCity) -> Void
    public let onSelectArtStyle: (ArtStyle) -> Void
    public let onSelectTrack: (MusicTrack) -> Void
    public let onToggleMute: () -> Void
    /// Nil in previews and tests that do not exercise purchases; locked cities then stay locked.
    public let cityPack: CityPackStore?

    #if DEBUG
    @State private var showDrawer = ProcessInfo.processInfo.arguments.contains("--show-drawer")
    @State private var drawerTab: DrawerTab = ProcessInfo.processInfo.arguments.contains("--shop") ? .shop : .missions
    // `--show-city-pack` opens the paywall at launch so it can be screenshotted.
    @State private var showCityPack = ProcessInfo.processInfo.arguments.contains("--show-city-pack")
    #else
    @State private var showDrawer = false
    @State private var drawerTab: DrawerTab = .missions
    @State private var showCityPack = false
    #endif
    @State private var showOptions = false
    @State private var shopCategory: ShopCategory = .trails
    @State private var pendingPurchase: PendingShopPurchase?
    @State private var topBarWidth: CGFloat = 780

    private enum PendingShopPurchase: Identifiable {
        case trail(TrailSkin)
        case aura(PlayerAura)
        case tint(PlayerTint)

        var id: String {
            switch self {
            case .trail(let s): return "trail-\(s.rawValue)"
            case .aura(let a): return "aura-\(a.rawValue)"
            case .tint(let t): return "tint-\(t.rawValue)"
            }
        }

        var name: String {
            switch self {
            case .trail(let s): return L10n.skinDisplayName(for: s)
            case .aura(let a): return L10n.auraDisplayName(for: a)
            case .tint(let t): return L10n.tintDisplayName(for: t)
            }
        }

        var price: Int {
            switch self {
            case .trail(let s): return s.price
            case .aura(let a): return a.price
            case .tint(let t): return t.price
            }
        }
    }

    private enum DrawerTab: Hashable {
        case missions
        case shop
    }

    private enum ShopCategory: Hashable {
        case trails
        case auras
        case tints
    }

    public init(
        hud: HUDState,
        onStart: @escaping () -> Void,
        onSelectTheme: @escaping (GameTheme) -> Void,
        onSelectCity: @escaping (GameCity) -> Void = { _ in },
        onSelectArtStyle: @escaping (ArtStyle) -> Void = { _ in },
        onSelectTrack: @escaping (MusicTrack) -> Void,
        onToggleMute: @escaping () -> Void,
        cityPack: CityPackStore? = nil
    ) {
        self.hud = hud
        self.onStart = onStart
        self.onSelectTheme = onSelectTheme
        self.onSelectCity = onSelectCity
        self.onSelectArtStyle = onSelectArtStyle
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

            if showOptions {
                optionsOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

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
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showOptions)
        .alert(
            (pendingPurchase.map { hud.missions.walletBalance >= $0.price } ?? true)
                ? L10n.shopConfirmTitle
                : L10n.shopNotEnoughTitle,
            isPresented: Binding(
                get: { pendingPurchase != nil },
                set: { if !$0 { pendingPurchase = nil } }
            ),
            presenting: pendingPurchase
        ) { item in
            if hud.missions.walletBalance >= item.price {
                Button(L10n.shopCancelLabel, role: .cancel) {
                    pendingPurchase = nil
                }
                Button("\(L10n.shopBuyLabel) \(L10n.salaryText(item.price))") {
                    confirmPurchase(item)
                    pendingPurchase = nil
                }
            } else {
                Button("OK", role: .cancel) {
                    pendingPurchase = nil
                }
            }
        } message: { item in
            if hud.missions.walletBalance >= item.price {
                Text(L10n.shopConfirmMessage(name: item.name, price: item.price, balance: hud.missions.walletBalance))
            } else {
                Text(L10n.shopNotEnoughMessage(name: item.name, needMore: item.price - hud.missions.walletBalance))
            }
        }
    }

    private func confirmPurchase(_ item: PendingShopPurchase) {
        let store = hud.missions
        switch item {
        case .trail(let skin):
            if store.purchase(trail: skin) {
                hud.selectedTrailSkin = skin
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        case .aura(let aura):
            if store.purchase(aura: aura) {
                hud.selectedAura = aura
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        case .tint(let tint):
            if store.purchase(tint: tint) {
                hud.selectedTint = tint
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        let showsJobTitle = topBarWidth >= 720
        let showsRecordLabel = topBarWidth >= 660
        return topBarRow(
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

    private func topBarRow(showsJobTitle: Bool, showsRecordLabel: Bool) -> some View {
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
                optionsButton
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
        let claimable = hud.missions.claimableAchievementCount
        return Button {
            if claimable > 0 {
                drawerTab = .missions
            }
            showOptions = false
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
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 1, height: 11)
                Text(L10n.salaryText(hud.missions.walletBalance))
                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color(hex: 0xFFE066))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(capsuleSurface)
            .overlay(capsuleBorder(highlighted: claimable > 0))
            .overlay(alignment: .topTrailing) {
                if claimable > 0 {
                    Text("\(claimable)")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.08, green: 0.09, blue: 0.12))
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Circle().fill(Color(hex: 0xFFE066)))
                        .overlay(Circle().stroke(palette.hudBgColor, lineWidth: 1.5))
                        .offset(x: 4, y: -4)
                }
            }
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

    /// Compact toggle for the secondary menu options drawer (theme, music, and gesture hints).
    private var optionsButton: some View {
        Button {
            selectionHaptic()
            showDrawer = false
            showOptions.toggle()
        } label: {
            Image(systemName: showOptions ? "xmark" : "slider.horizontal.3")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(showOptions ? accentForeground : .white)
                .frame(width: LandscapeLayout.menuIcon, height: LandscapeLayout.menuIcon)
                .background {
                    if showOptions {
                        Circle().fill(palette.accentColor)
                    } else {
                        circleSurface
                    }
                }
                .overlay(Circle().stroke(showOptions ? palette.accentColor : .white.opacity(0.2), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.menuOptionsAction)
        .accessibilityValue(showOptions ? "1" : "0")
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
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .tracking(L10n.usesIdeographicTitle ? 3.2 : 1.1)
                    .foregroundStyle(.white.opacity(0.96))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.32)))
                    .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.38), radius: 6, x: 0, y: 2)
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
            artStylePicker
            cityPicker
            modifierMicroTag
            controlLegend
        }
        .padding(.horizontal, 4)
    }

    private var artStylePicker: some View {
        HStack(spacing: 4) {
            ForEach(ArtStyle.allCases) { style in
                let isSelected = hud.selectedArtStyle == style
                let dotColor = Color(hex: style.accentHex)
                Button {
                    selectionHaptic()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        onSelectArtStyle(style)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 6, height: 6)
                            .overlay(Circle().stroke(.white.opacity(isSelected ? 0.82 : 0.4), lineWidth: 0.5))
                        Text(style.menuLabel)
                            .font(.system(size: 11, weight: isSelected ? .heavy : .semibold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.84))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(isSelected ? dotColor.opacity(0.28) : Color.clear)
                    )
                    .overlay(
                        Capsule()
                            .stroke(isSelected ? dotColor.opacity(0.92) : .clear, lineWidth: 1.0)
                    )
                }
                .buttonStyle(MenuSpringButtonStyle())
            }
        }
        .padding(3)
        .background(capsuleSurface)
        .overlay(capsuleBorder(highlighted: false))
    }

    private var cityPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                cityPickerRow
                    .padding(.horizontal, 16)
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
                        showOptions = false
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
                            .overlay(Circle().stroke(.white.opacity(isSelected ? 0.78 : 0.42), lineWidth: 0.6))

                        Text(L10n.cityLabel(for: city))
                            .lineLimit(1)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? .white : .white.opacity(unlocked ? 0.92 : 0.76))

                        if !unlocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.78))
                        } else if isSelected && !hasArt {
                            Image(systemName: "sparkles")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(accent.opacity(0.9))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(
                        Capsule()
                            .fill(isSelected ? palette.hudBgColor.opacity(0.95) : Color.black.opacity(0.56))
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? accent : Color.white.opacity(unlocked ? 0.26 : 0.20),
                                lineWidth: isSelected ? 1.4 : 0.8
                            )
                    )
                    .shadow(
                        color: isSelected ? accent.opacity(0.36) : .clear,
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
                    .padding(.vertical, 6.5)
                    .background(
                        Capsule()
                            .fill(isSelected ? themePalette.hudBgColor.opacity(0.95) : Color.black.opacity(0.56))
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                isSelected ? themePalette.accentColor : Color.white.opacity(unlocked ? 0.24 : 0.12),
                                lineWidth: isSelected ? 1.4 : 0.8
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
                .init(color: .black, location: 0.015),
                .init(color: .black, location: 0.985),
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
            .foregroundStyle(.white.opacity(0.94))
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.50)))
            .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 0.6))
            .allowsHitTesting(false)
    }

    // MARK: - Secondary Options Drawer (Theme, Music, Controls)

    private var optionsOverlay: some View {
        ZStack {
            Color.black.opacity(0.56)
                .ignoresSafeArea()
                .onTapGesture { showOptions = false }

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.accentColor)
                    Text(L10n.menuOptionsAction)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer(minLength: 4)
                    Button {
                        showOptions = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                    .accessibilityLabel(L10n.cityPackClose)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "cloud.sun.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(palette.accentColor)
                                Text(L10n.menuOptionsThemeLabel)
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.86))
                                Spacer(minLength: 4)
                                Text(L10n.themeEffectLabel(for: hud.selectedTheme))
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.68))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            themePicker
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(palette.accentColor)
                                Text(L10n.menuOptionsMusicLabel)
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.86))
                            }
                            trackSelector(compact: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(14)
            .frame(maxWidth: 640, maxHeight: 336)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.hudBgColor.opacity(0.95)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 26, x: 0, y: 12)
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Missions & Appearance Shop Drawer

    private var drawerOverlay: some View {
        let store = hud.missions
        let level = store.level
        return ZStack {
            Color.black.opacity(0.56)
                .ignoresSafeArea()
                .onTapGesture { showDrawer = false }

            VStack(spacing: 10) {
                // Header: title, level, tabs, wallet balance, close
                HStack(spacing: 10) {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.accentColor)
                        Text(L10n.drawerTitle)
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Text("LV.\(level)")
                            .font(.system(size: 10.5, weight: .black, design: .rounded))
                            .foregroundStyle(accentForeground)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentColor))
                    }

                    // Segmented tab picker
                    HStack(spacing: 3) {
                        drawerTabPill(
                            title: L10n.drawerTabMissions,
                            icon: "checklist",
                            tab: .missions,
                            badgeCount: store.claimableAchievementCount
                        )
                        drawerTabPill(title: L10n.drawerTabShop, icon: "bag.fill", tab: .shop)
                    }
                    .padding(3)
                    .background(Capsule().fill(.white.opacity(0.08)))

                    Spacer(minLength: 4)

                    // Wallet balance badge
                    HStack(spacing: 4) {
                        Image(systemName: "dollarsign.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE066))
                        Text(L10n.salaryText(store.walletBalance))
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: 0xFFE066).opacity(0.16)))
                    .overlay(Capsule().stroke(Color(hex: 0xFFE066).opacity(0.45), lineWidth: 0.9))

                    Button {
                        showDrawer = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                }

                // Content area — scrolls safely on shorter landscape devices
                ScrollView(.vertical, showsIndicators: false) {
                    if drawerTab == .missions {
                        missionsTabContent(store: store, level: level)
                    } else {
                        shopTabContent(store: store)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(14)
            .frame(maxWidth: 660, maxHeight: 358)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.hudBgColor.opacity(0.95)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 26, x: 0, y: 12)
            .padding(.horizontal, 16)
        }
    }

    private func drawerTabPill(title: String, icon: String, tab: DrawerTab, badgeCount: Int = 0) -> some View {
        let active = drawerTab == tab
        return Button {
            selectionHaptic()
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                drawerTab = tab
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                Text(title)
                    .font(.system(size: 11.5, weight: active ? .black : .semibold, design: .rounded))
                    .lineLimit(1)
                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.08, green: 0.09, blue: 0.12))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(hex: 0xFFE066)))
                }
            }
            .foregroundStyle(active ? accentForeground : .white.opacity(0.76))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(active ? palette.accentColor : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func missionsTabContent(store: MissionStore, level: Int) -> some View {
        VStack(spacing: 10) {
            // Level XP & Career Stats Strip
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(L10n.jobTitle(forLevel: level))
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(store.totalXP % MissionStore.xpPerLevel)/\(MissionStore.xpPerLevel) XP")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(palette.accentColor)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.14))
                            Capsule()
                                .fill(LinearGradient(
                                    colors: [palette.accentColor, Color(hex: 0xFFE066)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ))
                                .frame(width: max(4, geo.size.width * store.levelProgressFraction))
                        }
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(.white.opacity(0.16))
                    .frame(width: 1, height: 30)

                HStack(spacing: 14) {
                    statChip(label: L10n.statTotalDistanceLabel, value: "\(store.totalDistanceMeters)m", color: .white)
                    statChip(label: L10n.statMissionsDoneLabel, value: "\(store.totalCompletedMissions)", color: Color(hex: 0x64DFDF))
                    statChip(label: L10n.statTotalEarnedLabel, value: L10n.salaryText(store.totalEarned), color: Color(hex: 0xFFE066))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 0.8))

            // Active 3 missions with cash + XP rewards
            HStack(spacing: 8) {
                ForEach(store.activeMissions.prefix(3)) { mission in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: missionIcon(mission.kind))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(mission.isCompleted ? Color.green : palette.accentColor)
                            Text("\(min(mission.current, mission.target))/\(mission.target)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            if mission.isCompleted {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.green)
                            }
                        }

                        Text(mission.title)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 2)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.14))
                                Capsule()
                                    .fill(mission.isCompleted ? Color.green : palette.accentColor)
                                    .frame(width: geo.size.width * mission.progressFraction)
                            }
                        }
                        .frame(height: 5)

                        HStack(spacing: 6) {
                            Text("+\(mission.xpReward) XP")
                                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(palette.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentColor.opacity(0.16)))
                            Spacer()
                            Text("+\(L10n.salaryText(mission.cashReward))")
                                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Color(hex: 0xFFE066))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(hex: 0xFFE066).opacity(0.16)))
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.white.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(mission.isCompleted ? Color.green.opacity(0.45) : .white.opacity(0.14), lineWidth: 0.9))
                }
            }

            // Expandable Career Achievements strip (one-time big cash + XP payouts)
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.achievementsTitle)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.76))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(CareerAchievement.allCases) { ach in
                            let progress = store.achievementProgress(ach)
                            let done = progress >= ach.target
                            let claimed = store.isAchievementClaimed(ach)
                            let canClaim = done && !claimed
                            Button {
                                guard canClaim else { return }
                                if store.claimAchievement(ach) {
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 4) {
                                        Image(systemName: claimed ? "checkmark.seal.fill" : ach.iconName)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(claimed ? .green : (canClaim ? Color(hex: 0xFFE066) : palette.accentColor))
                                        Text("\(progress)/\(ach.target)")
                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.white.opacity(0.68))
                                        Spacer(minLength: 2)
                                        if canClaim {
                                            Text(L10n.claimRewardLabel)
                                                .font(.system(size: 9, weight: .black, design: .rounded))
                                                .foregroundStyle(Color(red: 0.08, green: 0.09, blue: 0.12))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Color(hex: 0xFFE066)))
                                        }
                                    }
                                    Text(L10n.achievementTitle(ach))
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(claimed ? 0.55 : 0.95))
                                        .lineLimit(1)
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(.white.opacity(0.12))
                                            Capsule()
                                                .fill(claimed ? Color.green : (canClaim ? Color(hex: 0xFFE066) : palette.accentColor))
                                                .frame(width: geo.size.width * min(1, Double(progress) / Double(max(1, ach.target))))
                                        }
                                    }
                                    .frame(height: 3.5)
                                    Text("+\(L10n.salaryText(ach.cashReward)) · +\(ach.xpReward) XP")
                                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(claimed ? .white.opacity(0.4) : Color(hex: 0xFFE066))
                                }
                                .padding(8)
                                .frame(width: 148, alignment: .topLeading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(canClaim ? Color(hex: 0xFFE066).opacity(0.14) : .white.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(canClaim ? Color(hex: 0xFFE066).opacity(0.65) : (claimed ? Color.green.opacity(0.32) : .white.opacity(0.12)), lineWidth: canClaim ? 1.2 : 0.8))
                            }
                            .buttonStyle(MenuSpringButtonStyle())
                            .disabled(!canClaim)
                        }
                    }
                    .padding(.trailing, 10)
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.94),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            }
        }
    }

    private func statChip(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.62))
        }
    }

    private func missionIcon(_ kind: MissionKind) -> String {
        switch kind {
        case .perfectJumpsInRun: return "bolt.fill"
        case .slidesUnderOverhead: return "arrow.down.to.line"
        case .dashSmashes: return "flame.fill"
        case .cumulativeDistance: return "figure.run"
        case .rainCombo: return "cloud.rain.fill"
        case .singleRunDistance: return "flag.fill"
        }
    }

    private func shopTabContent(store: MissionStore) -> some View {
        VStack(spacing: 9) {
            // Category pills
            HStack(spacing: 6) {
                shopCategoryPill(title: L10n.shopCategoryTrails, icon: "sparkles", cat: .trails)
                shopCategoryPill(title: L10n.shopCategoryAuras, icon: "circle.dashed.inset.filled", cat: .auras)
                shopCategoryPill(title: L10n.shopCategoryTints, icon: "paintpalette.fill", cat: .tints)
                Spacer()
                Text(shopActiveSummary)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
            }

            // Responsive 3-column grid of swatch cards
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
            LazyVGrid(columns: columns, spacing: 8) {
                switch shopCategory {
                case .trails:
                    ForEach(TrailSkin.allCases) { skin in
                        let owned = store.isOwned(trail: skin)
                        let equipped = hud.selectedTrailSkin == skin
                        let canAfford = store.walletBalance >= skin.price
                        shopCard(
                            name: L10n.skinDisplayName(for: skin),
                            hexes: skin.previewHexes,
                            category: .trails,
                            tintBlend: 0,
                            price: skin.price,
                            owned: owned,
                            equipped: equipped,
                            canAfford: canAfford
                        ) {
                            if owned {
                                hud.selectedTrailSkin = skin
                                selectionHaptic()
                            } else {
                                if !canAfford {
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                } else {
                                    selectionHaptic()
                                }
                                pendingPurchase = .trail(skin)
                            }
                        }
                    }
                case .auras:
                    ForEach(PlayerAura.allCases) { aura in
                        let owned = store.isOwned(aura: aura)
                        let equipped = hud.selectedAura == aura
                        let canAfford = store.walletBalance >= aura.price
                        shopCard(
                            name: L10n.auraDisplayName(for: aura),
                            hexes: aura.previewHexes,
                            category: .auras,
                            tintBlend: aura == .none ? 0 : 1,
                            price: aura.price,
                            owned: owned,
                            equipped: equipped,
                            canAfford: canAfford
                        ) {
                            if owned {
                                hud.selectedAura = aura
                                selectionHaptic()
                            } else {
                                if !canAfford {
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                } else {
                                    selectionHaptic()
                                }
                                pendingPurchase = .aura(aura)
                            }
                        }
                    }
                case .tints:
                    ForEach(PlayerTint.allCases) { tint in
                        let owned = store.isOwned(tint: tint)
                        let equipped = hud.selectedTint == tint
                        let canAfford = store.walletBalance >= tint.price
                        shopCard(
                            name: L10n.tintDisplayName(for: tint),
                            hexes: [tint.tintHex, 0xC9B28A],
                            category: .tints,
                            tintBlend: tint.blendFactor,
                            price: tint.price,
                            owned: owned,
                            equipped: equipped,
                            canAfford: canAfford
                        ) {
                            if owned {
                                hud.selectedTint = tint
                                selectionHaptic()
                            } else {
                                if !canAfford {
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                } else {
                                    selectionHaptic()
                                }
                                pendingPurchase = .tint(tint)
                            }
                        }
                    }
                }
            }
        }
    }

    private var shopActiveSummary: String {
        switch shopCategory {
        case .trails: return L10n.skinDisplayName(for: hud.selectedTrailSkin)
        case .auras: return L10n.auraDisplayName(for: hud.selectedAura)
        case .tints: return L10n.tintDisplayName(for: hud.selectedTint)
        }
    }

    private func shopCategoryPill(title: String, icon: String, cat: ShopCategory) -> some View {
        let active = shopCategory == cat
        return Button {
            selectionHaptic()
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                shopCategory = cat
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: active ? .black : .semibold, design: .rounded))
            }
            .foregroundStyle(active ? accentForeground : .white.opacity(0.76))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(active ? palette.accentColor : Color.white.opacity(0.08)))
            .overlay(Capsule().stroke(active ? palette.accentColor : Color.white.opacity(0.14), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    private func shopCard(
        name: String,
        hexes: [UInt32],
        category: ShopCategory,
        tintBlend: Double,
        price: Int,
        owned: Bool,
        equipped: Bool,
        canAfford: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                shopItemPreview(category: category, hexes: hexes, tintBlend: tintBlend, equipped: equipped)

                Text(name)
                    .font(.system(size: 11.5, weight: equipped ? .black : .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                // Status / price pill
                if equipped {
                    Text(L10n.shopEquippedLabel)
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(accentForeground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentColor))
                } else if owned {
                    Text(L10n.shopOwnedLabel)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.86))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(.white.opacity(0.14)))
                } else {
                    HStack(spacing: 3) {
                        if !canAfford {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 8))
                        }
                        Text(L10n.salaryText(price))
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(canAfford ? Color(hex: 0xFFE066) : .white.opacity(0.55))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(canAfford ? Color(hex: 0xFFE066).opacity(0.18) : .white.opacity(0.08)))
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(equipped ? palette.accentColor.opacity(0.18) : Color.white.opacity(owned ? 0.09 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(equipped ? palette.accentColor : (canAfford && !owned ? Color(hex: 0xFFE066).opacity(0.45) : .white.opacity(0.14)), lineWidth: equipped ? 1.4 : 0.85)
            )
        }
        .buttonStyle(MenuSpringButtonStyle())
    }

    @ViewBuilder
    private func shopItemPreview(category: ShopCategory, hexes: [UInt32], tintBlend: Double, equipped: Bool) -> some View {
        let colors = hexes.map { Color(hex: $0) }
        let leadColor = colors.first ?? .white
        let tailColor = colors.last ?? leadColor
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.32))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(.white.opacity(equipped ? 0.35 : 0.12), lineWidth: 0.7)
                )

            switch category {
            case .trails:
                HStack(spacing: 4) {
                    Circle().fill(tailColor.opacity(0.35)).frame(width: 4, height: 4)
                    Circle().fill(tailColor.opacity(0.65)).frame(width: 6, height: 6)
                    Capsule()
                        .fill(LinearGradient(colors: colors.reversed(), startPoint: .leading, endPoint: .trailing))
                        .frame(height: 8)
                        .shadow(color: leadColor.opacity(0.65), radius: 5)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(.white)
                        .frame(width: 8, height: 8)
                        .rotationEffect(.degrees(45))
                        .shadow(color: leadColor.opacity(0.8), radius: 4)
                }
                .padding(.horizontal, 12)

            case .auras:
                ZStack {
                    if tintBlend > 0 {
                        Circle()
                            .stroke(
                                AngularGradient(colors: colors + [leadColor], center: .center),
                                lineWidth: 2.2
                            )
                            .frame(width: 30, height: 30)
                            .shadow(color: leadColor.opacity(0.72), radius: 6)
                        Circle()
                            .fill(leadColor.opacity(0.16))
                            .frame(width: 26, height: 26)
                    } else {
                        Circle()
                            .stroke(.white.opacity(0.20), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .frame(width: 26, height: 26)
                    }
                    ShopSpritePreview.image
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                }

            case .tints:
                ZStack {
                    Circle()
                        .fill(leadColor.opacity(tintBlend > 0 ? 0.18 : 0.06))
                        .frame(width: 30, height: 30)
                    ShopSpritePreview.image
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                        .overlay {
                            if tintBlend > 0 {
                                ShopSpritePreview.image
                                    .resizable()
                                    .interpolation(.none)
                                    .scaledToFit()
                                    .colorMultiply(leadColor)
                                    .opacity(min(0.82, tintBlend * 2.1))
                            }
                        }
                }
            }
        }
        .frame(height: 36)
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
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.46)))
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.7))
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
        case .run: return "Synth House"
        case .daringescape: return "Midnight"
        case .machrunner: return "Cyber Moon"
        }
    }

    var compactMenuLabel: String {
        switch self {
        case .run: return "House"
        case .daringescape: return "Drive"
        case .machrunner: return "Moon"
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

private enum ShopSpritePreview {
    /// First 30x30 pixel frame cropped cleanly from `Assets/images/player.png`.
    static let image: Image = {
        guard let url = Bundle.main.url(forResource: "player", withExtension: "png", subdirectory: "images"),
              let sheet = UIImage(contentsOfFile: url.path),
              let cg = sheet.cgImage else {
            return Image(systemName: "figure.run")
        }
        let frameHeight = cg.height
        let cropRect = CGRect(x: 0, y: 0, width: frameHeight, height: frameHeight)
        guard let cropped = cg.cropping(to: cropRect) else {
            return Image(systemName: "figure.run")
        }
        return Image(uiImage: UIImage(cgImage: cropped, scale: 1, orientation: .up))
    }()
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
