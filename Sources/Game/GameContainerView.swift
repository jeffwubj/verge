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
                        onSelectCity: { holder.scene.applyCity($0) },
                        onSelectArtStyle: { holder.scene.applyArtStyle($0) },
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

            if showSplash {
                SplashOverlayView(backdrop: launchBackdrop) {
                    dismissSplash()
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.2), value: holder?.hud.phase)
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
            let target = Duration.milliseconds(750)
            if elapsed < target {
                try? await Task.sleep(for: target - elapsed)
            }
            dismissSplash()
        }
    }
}

/// Brief localized studio credit overlay rendered seamlessly over the pixel-art launch artwork.
/// Tap anywhere to dismiss immediately.
private struct SplashOverlayView<Backdrop: View>: View {
    let backdrop: Backdrop
    let onSkip: () -> Void

    @State private var appeared = false

    private var goldTop: Color { Color(red: 1.0, green: 0.96, blue: 0.84) }
    private var goldBottom: Color { Color(red: 1.0, green: 0.84, blue: 0.44) }

    var body: some View {
        ZStack {
            backdrop
                .ignoresSafeArea()

            // Subtle upper sky scrim keeps the studio credit crisp without darkening the runner or skyline.
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.14, blue: 0.22).opacity(0.42),
                    Color(red: 0.08, green: 0.14, blue: 0.22).opacity(0.16),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                brandLockup
                    .padding(.top, 26)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .opacity(appeared ? 1.0 : 0.0)
            .offset(y: (appeared || MotionEffectsPolicy.prefersReducedMotion) ? 0 : 6)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onSkip()
        }
        .onAppear {
            if MotionEffectsPolicy.prefersReducedMotion {
                appeared = true
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    appeared = true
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

    @ViewBuilder
    private var brandLockup: some View {
        VStack(spacing: 5) {
            if L10n.usesIdeographicTitle {
                brandTitle
                creditLine
            } else {
                creditLine
                brandTitle
            }
            pixelDivider
                .padding(.top, 3)
        }
    }

    private var brandTitle: some View {
        Text(L10n.splashBrandName)
            .font(.system(size: 22, weight: .black, design: .rounded))
            .tracking(3.0)
            .foregroundStyle(
                LinearGradient(
                    colors: [goldTop, goldBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: Color(red: 0.06, green: 0.08, blue: 0.14).opacity(0.85), radius: 0, x: 0, y: 2)
            .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 3)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var creditLine: some View {
        Text(L10n.splashCreditLabel)
            .font(.system(size: L10n.usesIdeographicTitle ? 13 : 11, weight: .bold, design: .rounded))
            .tracking(L10n.usesIdeographicTitle ? 5.0 : 3.2)
            .foregroundStyle(Color.white.opacity(0.92))
            .shadow(color: Color.black.opacity(0.65), radius: 3, x: 0, y: 1)
            .lineLimit(1)
    }

    private var pixelDivider: some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(goldBottom.opacity(0.65))
                .frame(width: 28, height: 1.5)
            Rectangle()
                .fill(goldTop)
                .frame(width: 4, height: 4)
            Rectangle()
                .fill(goldBottom.opacity(0.65))
                .frame(width: 28, height: 1.5)
        }
        .shadow(color: Color.black.opacity(0.45), radius: 2, x: 0, y: 1)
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
