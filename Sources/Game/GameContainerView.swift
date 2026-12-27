import SpriteKit
import SwiftUI
import UIKit

/// Root SwiftUI container layering the edge-to-edge SpriteKit scene beneath
/// safe-area-aware translucent HUD, menu, and game-over overlays.
public struct GameContainerView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var holder: SceneHolder?
    @State private var launchTheme = GameTheme.loadSaved()
    @State private var showSplash = Self.shouldShowSplashAtLaunch
    @State private var switchingRequest: SceneSwitchRequest?
    @State private var switchTask: Task<Void, Never>?
    /// Owned by the app; read here so the menu redraws when the pack is bought or refunded.
    private let cityPack: CityPackStore

    private static var shouldShowSplashAtLaunch: Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--skip-splash") || args.contains("--autostart") ||
           args.contains("--show-drawer") || args.contains("--show-city-pack") ||
           args.contains("--shop") {
            return false
        }
        #endif
        return true
    }

    public init(cityPack: CityPackStore? = nil) {
        self.cityPack = cityPack ?? .shared
    }

    public var body: some View {
        ZStack {
            // First paint matches the launch screen illustration before scene and audio I/O.
            // Uses Color.overlay + clipped so scaledToFill never expands the root ZStack past the screen.
            if holder == nil {
                launchBackdrop
                    .ignoresSafeArea()
            }

            if let holder {
                // Edge-to-edge live SpriteKit canvas with zero black bars.
                SpriteKitHostView(scene: holder.scene, skyColor: holder.hud.selectedTheme.palette.skyTop)
                    .ignoresSafeArea()

                // Safe-area-respecting UI overlays (clear of Dynamic Island & home indicator).
                switch holder.hud.phase {
                case .menu:
                    MenuOverlayView(
                        hud: holder.hud,
                        onStart: { holder.scene.startRun() },
                        onSelectTheme: { holder.scene.applyTheme($0) },
                        onSelectCity: { switchCity($0) },
                        onSelectArtStyle: { switchArtStyle($0) },
                        onSelectTrack: { holder.scene.selectTrack($0) },
                        onToggleMute: { holder.scene.toggleMute() },
                        cityPack: cityPack
                    )
                    .transition(.opacity)

                case .playing, .paused:
                    GameHUDView(
                        hud: holder.hud,
                        onPauseToggle: { holder.scene.togglePause() },
                        onResume: { holder.scene.resumeGame() },
                        onRestart: { holder.scene.restartRun() },
                        onReturnToMenu: { holder.scene.returnToMenu() },
                        onToggleMute: { holder.scene.toggleMute() },
                        onSelectTheme: { holder.scene.applyTheme($0) }
                    )
                    .transition(.opacity)

                case .gameOver:
                    GameOverView(
                        hud: holder.hud,
                        onRestart: { holder.scene.restartRun() },
                        onReturnToMenu: { holder.scene.returnToMenu() },
                        onSaveHighlight: { holder.scene.highlights.saveClipToPhotos() }
                    )
                    .transition(.opacity)
                }
            }

            if let switchingRequest {
                SceneSwitchOverlay(request: switchingRequest)
                    .transition(.opacity)
                    .zIndex(8)
            }

            if showSplash {
                SplashOverlayView(backdrop: launchBackdrop) {
                    dismissSplash()
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.2), value: holder?.hud.phase)
        .animation(.easeOut(duration: 0.20), value: switchingRequest)
        .animation(.easeOut(duration: 0.25), value: showSplash)
        .task {
            await bootAfterFirstFrame()
        }
        .onChange(of: holder?.hud.phase, initial: true) { _, phase in
            // Game Center sign-in may only appear on the menu or the result card.
            let inRun = phase == .playing || phase == .paused
            GameCenterManager.shared.setGameplayActive(inRun)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                holder?.scene.pauseIfPlaying()
            }
            if newPhase == .active {
                // Catches a refund or an approved Ask to Buy that arrived while away.
                Task { await cityPack.refreshEntitlements() }
            }
        }
        .onChange(of: cityPack.ownsCityPack) { _, owns in
            // A refund while a paid city is selected sends the player back to New York.
            if !owns, let holder, !holder.hud.selectedCity.isPlayable(ownsCityPack: false) {
                holder.scene.applyCity(.newYork)
            }
        }
    }

    private var launchBackdrop: some View {
        Color(red: 0.322, green: 0.518, blue: 0.655)
            .overlay {
                Image("LaunchBackground")
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
    }

    private func dismissSplash() {
        guard showSplash else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            showSplash = false
        }
    }

    private func switchArtStyle(_ style: ArtStyle) {
        guard let holder else { return }
        guard holder.hud.selectedArtStyle != style || switchingRequest != nil else { return }
        performSceneSwitch(request: .artStyle(style)) {
            holder.scene.applyArtStyle(style)
        }
    }

    private func switchCity(_ city: GameCity) {
        guard let holder else { return }
        guard city.isPlayable(ownsCityPack: cityPack.ownsCityPack) else { return }
        guard holder.hud.selectedCity != city || switchingRequest != nil else { return }
        performSceneSwitch(request: .city(city)) {
            holder.scene.applyCity(city)
        }
    }

    private func performSceneSwitch(request: SceneSwitchRequest, apply: @escaping @MainActor () -> Void) {
        switchTask?.cancel()
        withAnimation(.easeOut(duration: 0.14)) {
            switchingRequest = request
        }

        switchTask = Task { @MainActor in
            // Guarantee SwiftUI paints and begins animating the overlay before synchronous rebuild work.
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(95))
            guard !Task.isCancelled else { return }

            apply()

            // Brief smooth settle so the reveal feels intentional rather than jarring.
            let holdMs = MotionEffectsPolicy.prefersReducedMotion ? 100 : 220
            try? await Task.sleep(for: .milliseconds(holdMs))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.24)) {
                switchingRequest = nil
            }
        }
    }

    /// Lets SwiftUI commit the gradient frame, then builds the scene, then warms audio.
    private func bootAfterFirstFrame() async {
        guard holder == nil else { return }
        let splashStart = ContinuousClock.now
        await Task.yield()
        // Before the scene exists: creating it can start a run (--autostart), and a cleanup
        // queued after that would delete the new recording.
        HighlightDirector.cleanUpAtLaunch()
        // The saved city may be paid, so ownership must be known before the scene reads it.
        await cityPack.refreshEntitlements()
        let hud = HUDState()
        launchTheme = hud.selectedTheme
        let scene = GameScene(hud: hud)
        holder = SceneHolder(hud: hud, scene: scene)
        // After the scene exists so `--autostart` runs are known before GameKit can ask for sign-in.
        GameCenterManager.shared.setGameplayActive(hud.phase == .playing || hud.phase == .paused)
        GameCenterManager.shared.authenticate { viewController in
            GameCenterManager.presentOnTopViewController(viewController)
        }
        await Task.yield()
        scene.warmAudioAfterFirstFrame()
        if showSplash {
            let elapsed = splashStart.duration(to: .now)
            let target = Duration.milliseconds(1150)
            if elapsed < target {
                try? await Task.sleep(for: target - elapsed)
            }
            dismissSplash()
        }
    }
}

/// Minimalist dark-studio splash screen showcasing the Hyper Purity Tech emblem.
/// Tap anywhere to dismiss immediately.
private struct SplashOverlayView<Backdrop: View>: View {
    let backdrop: Backdrop
    let onSkip: () -> Void

    @State private var appeared = false
    @State private var sheenProgress: CGFloat = -1.2

    private var goldTop: Color { Color(red: 1.0, green: 0.96, blue: 0.84) }
    private var goldBottom: Color { Color(red: 0.96, green: 0.78, blue: 0.36) }
    private var studioBg: Color { Color(red: 0.028, green: 0.039, blue: 0.066) }

    var body: some View {
        ZStack {
            // Pure obsidian-navy studio canvas with a whisper-soft radial glow behind the emblem.
            studioBg
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color(red: 0.14, green: 0.20, blue: 0.32).opacity(appeared ? 0.42 : 0.08),
                    Color(red: 0.96, green: 0.78, blue: 0.36).opacity(appeared ? 0.06 : 0.0),
                    Color.clear
                ],
                center: .center,
                startRadius: 10,
                endRadius: 280
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // Centered minimalist studio lockup.
            VStack(spacing: 0) {
                HyperPurityLogoMark(goldTop: goldTop, goldBottom: goldBottom)
                    .frame(width: 68, height: 68)
                    .scaleEffect((appeared || MotionEffectsPolicy.prefersReducedMotion) ? 1.0 : 0.78)
                    .opacity(appeared ? 1.0 : 0.0)
                    .overlay {
                        if !MotionEffectsPolicy.prefersReducedMotion {
                            LinearGradient(
                                colors: [.clear, .white.opacity(0.65), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 24, height: 96)
                            .rotationEffect(.degrees(28))
                            .offset(x: sheenProgress * 64)
                            .mask(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .frame(width: 52, height: 52)
                                    .rotationEffect(.degrees(45))
                            )
                            .allowsHitTesting(false)
                        }
                    }

                Spacer().frame(height: 22)

                Text(L10n.splashBrandName.uppercased())
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .tracking(4.2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, goldTop, goldBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: goldBottom.opacity(0.28), radius: 14, x: 0, y: 0)
                    .opacity(appeared ? 1.0 : 0.0)
                    .offset(y: (appeared || MotionEffectsPolicy.prefersReducedMotion) ? 0 : 8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer().frame(height: 10)

                // Crisp hairline rule expanding symmetrically from center.
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, goldBottom.opacity(0.85)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: appeared ? 56 : 0, height: 1)

                    Circle()
                        .fill(goldTop)
                        .frame(width: 3.5, height: 3.5)
                        .opacity(appeared ? 1.0 : 0.0)

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [goldBottom.opacity(0.85), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: appeared ? 56 : 0, height: 1)
                }

                Spacer().frame(height: 9)

                Text(L10n.splashCreditLabel.uppercased())
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .tracking(L10n.usesIdeographicTitle ? 7.0 : 4.6)
                    .foregroundStyle(Color(red: 0.78, green: 0.82, blue: 0.89).opacity(appeared ? 0.86 : 0.0))
                    .lineLimit(1)
            }
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onSkip()
        }
        .onAppear {
            if MotionEffectsPolicy.prefersReducedMotion {
                appeared = true
                sheenProgress = 2.0
            } else {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.76)) {
                    appeared = true
                }
                withAnimation(.easeInOut(duration: 0.65).delay(0.18)) {
                    sheenProgress = 1.6
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(
            L10n.usesIdeographicTitle
                ? "\(L10n.splashBrandName) \(L10n.splashCreditLabel)"
                : "\(L10n.splashCreditLabel) \(L10n.splashBrandName)"
        )
    }
}

/// Crisp geometric brand emblem for Hyper Purity Tech: a rounded diamond crystal badge
/// with a four-point purity star inside, rendered cleanly as resolution-independent vector art.
private struct HyperPurityLogoMark: View {
    let goldTop: Color
    let goldBottom: Color

    var body: some View {
        ZStack {
            // Soft outer halo behind the emblem for crisp separation over the sky gradient.
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(red: 0.08, green: 0.13, blue: 0.22).opacity(0.68))
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(45))
                .shadow(color: goldBottom.opacity(0.35), radius: 10, x: 0, y: 2)
                .shadow(color: Color.black.opacity(0.55), radius: 5, x: 0, y: 2)

            // Outer faceted gold border.
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [goldTop, goldBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2.2
                )
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(45))

            // Inner delicate chamfer ring for refined jewel-like depth.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(goldTop.opacity(0.45), lineWidth: 0.9)
                .frame(width: 26, height: 26)
                .rotationEffect(.degrees(45))

            // Four-point purity star at center.
            PurityStarShape()
                .fill(
                    LinearGradient(
                        colors: [.white, goldTop, goldBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 17, height: 17)
                .shadow(color: goldTop.opacity(0.6), radius: 3, x: 0, y: 0)
        }
        .accessibilityHidden(true)
    }
}

private struct PurityStarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.5
        let waist = r * 0.22
        var path = Path()
        path.move(to: CGPoint(x: cx, y: cy - r))
        path.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + waist, y: cy - waist))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx + waist, y: cy + waist))
        path.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - waist, y: cy + waist))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx - waist, y: cy - waist))
        path.closeSubpath()
        return path
    }
}

private enum SceneSwitchRequest: Equatable {
    case artStyle(ArtStyle)
    case city(GameCity)

    var accentHex: UInt32 {
        switch self {
        case .artStyle(let style): return style.accentHex
        case .city(let city): return city.profile.skyAccentHex
        }
    }

    var symbolName: String {
        switch self {
        case .artStyle(let style): return style.symbolName
        case .city: return "building.2.fill"
        }
    }

    var message: String {
        switch self {
        case .artStyle(let style):
            return style.switchingLabel
        case .city(let city):
            let name = L10n.cityLabel(for: city)
            return L10n.pick(
                zh: "正在前往 · \(name)",
                ja: "移動中 · \(name)",
                ko: "이동 중 · \(name)",
                en: "Flying to · \(name)",
                fr: "Direction · \(name)",
                es: "Viajando a · \(name)"
            )
        }
    }
}

/// Smooth animated loading overlay displayed while rebuilding textures for a new art style or city.
private struct SceneSwitchOverlay: View {
    let request: SceneSwitchRequest

    @State private var spinning = false
    @State private var pulsing = false

    private var accent: Color {
        let hex = request.accentHex
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .opacity(0.72)
                .ignoresSafeArea()

            Color(red: 0.04, green: 0.07, blue: 0.13)
                .opacity(0.32)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(accent.opacity(0.24), lineWidth: 3)
                        .frame(width: 54, height: 54)

                    Circle()
                        .trim(from: 0.0, to: 0.70)
                        .stroke(
                            AngularGradient(
                                colors: [accent.opacity(0.12), accent],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 3.4, lineCap: .round)
                        )
                        .frame(width: 54, height: 54)
                        .rotationEffect(.degrees(spinning ? 360 : 0))

                    Image(systemName: request.symbolName)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(accent)
                        .scaleEffect(pulsing ? 1.09 : 0.92)
                }

                Text(request.message)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
                    .tracking(0.4)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 21)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.11, blue: 0.18).opacity(0.86))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(accent.opacity(0.48), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.44), radius: 24, x: 0, y: 10)
        }
        .allowsHitTesting(true)
        .onAppear {
            guard !MotionEffectsPolicy.prefersReducedMotion else { return }
            withAnimation(.linear(duration: 0.80).repeatForever(autoreverses: false)) {
                spinning = true
            }
            withAnimation(.easeInOut(duration: 0.52).repeatForever(autoreverses: true)) {
                pulsing = true
            }
        }
    }
}

@MainActor
private final class SceneHolder {
    let hud: HUDState
    let scene: GameScene

    init(hud: HUDState, scene: GameScene) {
        self.hud = hud
        self.scene = scene
    }
}

// MARK: - SKView Wrapper with Multi-Touch, Swipes & Keyboard

private struct SpriteKitHostView: UIViewRepresentable {
    let scene: GameScene
    let skyColor: UIColor

    func makeUIView(context: Context) -> GameSKView {
        let view = GameSKView(frame: .zero)
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        // A stable 60 fps keeps SpriteKit and the SwiftUI HUD within the frame budget
        // on all supported phones; 120 fps made dense city scenes fluctuate visibly.
        view.preferredFramesPerSecond = 60
        view.isMultipleTouchEnabled = true
        view.backgroundColor = skyColor
        view.gameScene = scene
        view.presentScene(scene)
        DispatchQueue.main.async {
            view.becomeFirstResponder()
        }
        return view
    }

    func updateUIView(_ uiView: GameSKView, context: Context) {
        uiView.gameScene = scene
        uiView.backgroundColor = skyColor
        if uiView.scene !== scene {
            uiView.presentScene(scene)
        }
    }
}

/// Custom `SKView` handling dynamic viewport resizing, one-thumb multi-touch gestures,
/// and hardware keyboard input for Simulator & iPad keyboards.
///
/// Touch classification lives in `TouchGestureRecognizer` (pure, unit-tested). This view only
/// feeds it raw events and maps its actions onto the scene's input API:
/// tap = jump (commit delayed `jumpCommitDelay` so a swipe never also jumps), swipe down = slide
/// (finger kept down below the origin holds the slide), swipe right = dash.
private final class GameSKView: SKView {
    weak var gameScene: GameScene?

    private var recognizer = TouchGestureRecognizer()
    private var touchIDs: [UITouch: TouchID] = [:]
    private var nextTouchID: TouchID = 1
    /// Touches whose jump is currently pressed on the scene; jump stays held while any remain.
    private var jumpingTouches: Set<TouchID> = []
    private var slideHoldTouches: Set<TouchID> = []
    /// Swipe-up fingers still down. They steer flight only when the swipe actually launched it.
    private var flightHoldTouches: Set<TouchID> = []
    private var flightLaunchedBySwipe = false
    private var jumpCommitWorkItem: DispatchWorkItem?

    override var canBecomeFirstResponder: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            becomeFirstResponder()
            updateSceneViewport()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateSceneViewport()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateSceneViewport()
    }

    private func updateSceneViewport() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        gameScene?.resize(to: bounds.size, safeAreaInsets: safeAreaInsets)
    }

    // MARK: - Touch Controls

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let gameScene else { return }
        // A new run may start while the recognizer still holds touches from the previous phase.
        if gameScene.hud.phase != .playing {
            resetGestureState()
            return
        }
        for touch in touches {
            let id = nextTouchID
            nextTouchID &+= 1
            touchIDs[touch] = id
            apply(recognizer.touchBegan(id: id, location: touch.location(in: self), time: touch.timestamp))
        }
        scheduleJumpCommit()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let gameScene, gameScene.hud.phase == .playing else { return }
        for touch in touches {
            guard let id = touchIDs[touch] else { continue }
            // Coalesced samples give the recognizer the full 120/240 Hz path for flick speed.
            let coalesced = (event?.coalescedTouches(for: touch) ?? []).map {
                TouchSample(location: $0.location(in: self), time: $0.timestamp)
            }
            apply(recognizer.touchMoved(
                id: id,
                location: touch.location(in: self),
                time: touch.timestamp,
                coalesced: coalesced
            ))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches, cancelled: true)
    }

    private func finishTouches(_ touches: Set<UITouch>, cancelled: Bool) {
        for touch in touches {
            guard let id = touchIDs.removeValue(forKey: touch) else { continue }
            if !cancelled, gameScene?.hud.phase == .playing {
                // Deliver the lift position first so a flick that ended between frames still classifies.
                apply(recognizer.touchMoved(id: id, location: touch.location(in: self), time: touch.timestamp))
            }
            apply(recognizer.touchEnded(id: id, time: touch.timestamp, cancelled: cancelled))
        }
    }

    /// A perfectly still finger produces no move events, so the pending jump is committed from a
    /// short timer scheduled at touch-down (`jumpCommitDelay` after the touch began).
    private func scheduleJumpCommit() {
        jumpCommitWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.jumpCommitWorkItem = nil
            guard self.gameScene?.hud.phase == .playing else { return }
            self.apply(self.recognizer.commitPendingJumps(now: ProcessInfo.processInfo.systemUptime))
            if self.recognizer.hasPendingJumps {
                // A later finger is still inside its commit window.
                self.scheduleJumpCommit()
            }
        }
        jumpCommitWorkItem = item
        // Touch timestamps and `systemUptime` share the same monotonic clock.
        let now = ProcessInfo.processInfo.systemUptime
        let delay = max(0, (recognizer.nextPendingCommitTime ?? now) - now) + 0.002
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func resetGestureState() {
        jumpCommitWorkItem?.cancel()
        jumpCommitWorkItem = nil
        apply(recognizer.cancelAll())
        touchIDs.removeAll()
        jumpingTouches.removeAll()
        slideHoldTouches.removeAll()
        flightHoldTouches.removeAll()
        flightLaunchedBySwipe = false
        gameScene?.setJumpPressed(false)
        gameScene?.setSlidePressed(false)
        gameScene?.setFlightClimbHeld(false)
    }

    private func apply(_ actions: [TouchGestureAction]) {
        guard let gameScene else { return }
        for action in actions {
            switch action {
            case .jumpPressed(let id):
                jumpingTouches.insert(id)
                gameScene.setJumpPressed(true)

            case .jumpReleased(let id):
                jumpingTouches.remove(id)
                if jumpingTouches.isEmpty {
                    gameScene.setJumpPressed(false)
                }

            case .slide:
                gameScene.triggerSwipeSlide()

            case .slideHoldBegan(let id):
                slideHoldTouches.insert(id)
                gameScene.setSlidePressed(true)
                // A swipe-up finger that pulls back down becomes the dive; it stops climbing.
                if flightHoldTouches.remove(id) != nil && flightHoldTouches.isEmpty {
                    gameScene.setFlightClimbHeld(false)
                    flightLaunchedBySwipe = false
                }

            case .slideHoldEnded(let id):
                slideHoldTouches.remove(id)
                if slideHoldTouches.isEmpty {
                    gameScene.setSlidePressed(false)
                }

            case .dash:
                gameScene.triggerDash()

            case .flight:
                flightLaunchedBySwipe = gameScene.triggerFlight()

            case .flightHoldBegan(let id):
                // The swipe finger keeps steering: held climbs, lifted glides then descends.
                guard flightLaunchedBySwipe else { break }
                flightHoldTouches.insert(id)
                gameScene.setFlightClimbHeld(true)

            case .flightHoldEnded(let id):
                flightHoldTouches.remove(id)
                if flightHoldTouches.isEmpty {
                    gameScene.setFlightClimbHeld(false)
                    flightLaunchedBySwipe = false
                }

            case .ambiguousSwipe:
                gameScene.noteAmbiguousSwipe()
            }
        }
    }

    // MARK: - Hardware Keyboard Input

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let gameScene else {
            super.pressesBegan(presses, with: event)
            return
        }

        var handled = false
        for press in presses {
            guard let key = press.key else { continue }
            switch key.keyCode {
            case .keyboardSpacebar, .keyboardUpArrow, .keyboardW:
                if gameScene.hud.phase == .menu {
                    gameScene.startRun()
                } else if gameScene.hud.phase == .gameOver {
                    gameScene.restartRun()
                } else if gameScene.hud.phase == .playing {
                    gameScene.setJumpPressed(true)
                }
                handled = true

            case .keyboardDownArrow, .keyboardS:
                gameScene.setSlidePressed(true)
                handled = true

            case .keyboardLeftShift, .keyboardRightShift, .keyboardD, .keyboardRightArrow:
                gameScene.triggerDash()
                handled = true

            case .keyboardF:
                gameScene.triggerFlight()
                handled = true

            case .keyboardR:
                if gameScene.hud.phase != .menu {
                    gameScene.restartRun()
                    handled = true
                }

            case .keyboardP, .keyboardEscape:
                gameScene.togglePause()
                handled = true

            case .keyboardT:
                gameScene.cycleTheme()
                handled = true

            case .keyboardM:
                gameScene.toggleMute()
                handled = true

            default:
                break
            }
        }

        if !handled {
            super.pressesBegan(presses, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let gameScene else {
            super.pressesEnded(presses, with: event)
            return
        }

        var handled = false
        for press in presses {
            guard let key = press.key else { continue }
            switch key.keyCode {
            case .keyboardSpacebar, .keyboardUpArrow, .keyboardW:
                gameScene.setJumpPressed(false)
                handled = true
            case .keyboardDownArrow, .keyboardS:
                gameScene.setSlidePressed(false)
                handled = true
            default:
                break
            }
        }

        if !handled {
            super.pressesEnded(presses, with: event)
        }
    }
}
