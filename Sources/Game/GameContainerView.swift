import SpriteKit
import SwiftUI
import UIKit

/// Root SwiftUI container layering the edge-to-edge SpriteKit scene beneath
/// safe-area-aware translucent HUD, menu, and game-over overlays.
public struct GameContainerView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var holder: SceneHolder?
    @State private var launchTheme = GameTheme.loadSaved()

    public init() {}

    public var body: some View {
        ZStack {
            // First paint is only the saved theme gradient, before scene and audio I/O.
            launchGradient
                .ignoresSafeArea()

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
                        onSelectTrack: { holder.scene.selectTrack($0) },
                        onToggleMute: { holder.scene.toggleMute() }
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
                        onCycleTheme: { holder.scene.cycleTheme() },
                        onSelectTheme: { holder.scene.applyTheme($0) },
                        onSlideChanged: { holder.scene.setSlidePressed($0) },
                        onDashTap: { holder.scene.triggerDash() }
                    )
                    .transition(.opacity)

                case .gameOver:
                    GameOverView(
                        hud: holder.hud,
                        onRestart: { holder.scene.restartRun() },
                        onReturnToMenu: { holder.scene.returnToMenu() }
                    )
                    .transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: holder?.hud.phase)
        .task {
            await bootAfterFirstFrame()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                holder?.scene.pauseIfPlaying()
            }
        }
    }

    private var launchGradient: some View {
        let palette = (holder?.hud.selectedTheme ?? launchTheme).palette
        return LinearGradient(
            colors: [palette.skyTopColor, palette.skyBottomColor],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Lets SwiftUI commit the gradient frame, then builds the scene, then warms audio.
    private func bootAfterFirstFrame() async {
        guard holder == nil else { return }
        await Task.yield()
        let hud = HUDState()
        launchTheme = hud.selectedTheme
        let scene = GameScene(hud: hud)
        holder = SceneHolder(hud: hud, scene: scene)
        await Task.yield()
        scene.warmAudioAfterFirstFrame()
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
        view.preferredFramesPerSecond = 120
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

/// Custom `SKView` handling dynamic viewport resizing, multi-touch jump/swipe controls,
/// and hardware keyboard input for Simulator & iPad keyboards.
private final class GameSKView: SKView {
    weak var gameScene: GameScene?

    private var touchOrigins: [UITouch: CGPoint] = [:]
    private var gestureTriggeredTouches: Set<UITouch> = []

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
        for touch in touches {
            touchOrigins[touch] = touch.location(in: self)
        }
        if gameScene.hud.phase == .playing {
            gameScene.setJumpPressed(true)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let gameScene, gameScene.hud.phase == .playing else { return }

        for touch in touches {
            guard !gestureTriggeredTouches.contains(touch),
                  let start = touchOrigins[touch] else { continue }
            let now = touch.location(in: self)
            let dx = now.x - start.x
            let dy = now.y - start.y

            // Swipe down -> Slide / Fast-fall
            if dy > 26 && dy > abs(dx) * 1.15 {
                gestureTriggeredTouches.insert(touch)
                gameScene.setJumpPressed(false)
                gameScene.triggerSwipeSlide()
            }
            // Swipe right -> Surge Dash
            else if dx > 34 && dx > abs(dy) * 1.2 {
                gestureTriggeredTouches.insert(touch)
                gameScene.triggerDash()
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    private func finishTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            touchOrigins.removeValue(forKey: touch)
            gestureTriggeredTouches.remove(touch)
        }
        if touchOrigins.isEmpty {
            gameScene?.setJumpPressed(false)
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
