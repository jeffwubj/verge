import SpriteKit
import UIKit
import XCTest
@testable import Verge

final class ViewportCameraTests: XCTestCase {
    private let phone17 = CGSize(width: 874, height: 402)
    private let phoneSE = CGSize(width: 667, height: 375)
    private let padLandscape = CGSize(width: 1210, height: 834)
    private let islandInsets = UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 59)

    func testLogicalSizeMatchesLandscapeAspectWithoutCroppingFloor() {
        for view in [phone17, phoneSE, padLandscape, CGSize(width: 956, height: 440)] {
            let logical = ViewportCamera.logicalSize(forViewSize: view)
            XCTAssertEqual(logical.height, GameConfig.worldHeight, accuracy: 0.001)
            XCTAssertEqual(logical.width / logical.height, view.width / view.height, accuracy: 0.0001)
        }

        let pad = ViewportCamera.logicalSize(forViewSize: padLandscape)
        XCTAssertLessThan(pad.width, GameConfig.baseWorldWidth)
    }

    func testLeadingSafeInsetScalesWithMatchingCanvas() {
        let logical = ViewportCamera.logicalSize(forViewSize: phone17)
        let inset = ViewportCamera.leadingSafeInset(
            viewSize: phone17,
            safeAreaInsets: islandInsets,
            logicalWidth: logical.width
        )
        XCTAssertEqual(inset, 59 / phone17.width * logical.width, accuracy: 0.001)
        XCTAssertGreaterThan(inset, 20)
        XCTAssertLessThan(inset, logical.width * 0.22)
    }

    func testRunnerStaysAtLeadingMarginAcrossAspects() {
        for view in [phone17, phoneSE, padLandscape] {
            let logical = ViewportCamera.logicalSize(forViewSize: view)
            let inset = ViewportCamera.leadingSafeInset(
                viewSize: view,
                safeAreaInsets: view == phone17 ? islandInsets : .zero,
                logicalWidth: logical.width
            )
            let playerX: CGFloat = 180
            let cameraX = ViewportCamera.targetCameraX(
                playerX: playerX,
                viewportWidth: logical.width,
                safeLeftInset: inset
            )
            let runnerFromLeft = playerX - (cameraX - logical.width * 0.5)
            XCTAssertEqual(runnerFromLeft, inset + ViewportCamera.runnerLeadingMargin, accuracy: 0.001)
        }
    }

    func testFlightAndHighSpeedCameraYStayInsidePlayfield() {
        let grounded = ViewportCamera.targetCameraY(playerY: 109, isOnFloor: true, velocityX: 150)
        XCTAssertEqual(grounded, 121, accuracy: 0.001)

        let fast = ViewportCamera.targetCameraY(playerY: 109, isOnFloor: true, velocityX: 860)
        XCTAssertLessThan(fast, grounded)
        XCTAssertGreaterThanOrEqual(fast, 56)

        let flying = ViewportCamera.targetCameraY(
            playerY: GameConfig.flightMaxY,
            isOnFloor: false,
            velocityX: 700
        )
        XCTAssertLessThanOrEqual(flying, 262)
        let visibleTop = flying + GameConfig.worldHeight * 0.5
        XCTAssertGreaterThan(visibleTop, GameConfig.flightMaxY + GameConfig.playerHeight * 0.5)
    }

    func testZoomWidensAtSpeedAndInFlightWithoutChangingAuthoredCaps() {
        XCTAssertEqual(
            ViewportCamera.targetZoom(velocityX: 160, isFlying: false, dashZoomPunch: 0),
            1.0,
            accuracy: 0.0001
        )
        let fast = ViewportCamera.targetZoom(velocityX: GameConfig.maxVelocityX, isFlying: false, dashZoomPunch: 0)
        XCTAssertEqual(fast, 1.06, accuracy: 0.0001)
        let flight = ViewportCamera.targetZoom(velocityX: GameConfig.maxVelocityX, isFlying: true, dashZoomPunch: 0)
        XCTAssertEqual(flight, 1.15, accuracy: 0.0001)
        let punched = ViewportCamera.targetZoom(velocityX: 200, isFlying: false, dashZoomPunch: -0.042)
        XCTAssertLessThan(punched, 1.02)
    }

    func testSpotlightHoleTracksRunnerAndStillCoversWideViewports() {
        for view in [phone17, phoneSE, padLandscape] {
            let logical = ViewportCamera.logicalSize(forViewSize: view)
            let inset = ViewportCamera.leadingSafeInset(
                viewSize: view,
                safeAreaInsets: view == phone17 ? islandInsets : .zero,
                logicalWidth: logical.width
            )
            let focus = CGPoint(
                x: -logical.width * 0.5 + inset + ViewportCamera.runnerLeadingMargin,
                y: -12
            )
            let layout = ViewportCamera.spotlightLayout(viewportSize: logical, focusInCamera: focus)
            let hole = ViewportCamera.spotlightHoleLocalOffset(overlaySize: layout.size)
            XCTAssertEqual(layout.position.x + hole.x, focus.x, accuracy: 0.01)
            XCTAssertEqual(layout.position.y + hole.y, focus.y, accuracy: 0.01)
            XCTAssertTrue(
                ViewportCamera.overlayCoversViewport(
                    overlaySize: layout.size,
                    overlayPosition: layout.position,
                    viewportSize: logical
                ),
                "Spotlight overlay left a uncovered edge on \(view)"
            )
        }
    }

    func testCenteredLegacySpotlightMissesRunnerOnUltrawidePhones() {
        let logical = ViewportCamera.logicalSize(forViewSize: phone17)
        let inset = ViewportCamera.leadingSafeInset(
            viewSize: phone17,
            safeAreaInsets: islandInsets,
            logicalWidth: logical.width
        )
        let playerCamX = -logical.width * 0.5 + inset + ViewportCamera.runnerLeadingMargin
        let overlayWidth = logical.width * 1.15
        let holeX = (ViewportCamera.spotlightHoleNormalized.x - 0.5) * overlayWidth
        XCTAssertGreaterThan(abs(holeX - playerCamX), 40)
    }
}

@MainActor
final class GameScenePauseTests: XCTestCase {
    func testPauseFreezesSceneActionsAndResumeRestartsClock() {
        let hud = HUDState(phase: .menu, selectedTheme: .day, selectedCity: .tokyo)
        let scene = GameScene(hud: hud)
        scene.resize(to: CGSize(width: 874, height: 402), safeAreaInsets: .zero)
        scene.startRun()
        XCTAssertEqual(hud.phase, .playing)
        XCTAssertFalse(scene.isPaused)

        let marker = SKSpriteNode(color: .white, size: CGSize(width: 2, height: 2))
        scene.addChild(marker)
        marker.run(.repeatForever(.moveBy(x: 8, y: 0, duration: 0.05)), withKey: "pause-probe")

        scene.pauseIfPlaying()
        XCTAssertEqual(hud.phase, .paused)
        XCTAssertTrue(scene.isPaused)
        XCTAssertNotNil(marker.action(forKey: "pause-probe"))

        scene.resumeGame()
        XCTAssertEqual(hud.phase, .playing)
        XCTAssertFalse(scene.isPaused)

        scene.pauseIfPlaying()
        scene.restartRun()
        XCTAssertEqual(hud.phase, .playing)
        XCTAssertFalse(scene.isPaused)
    }
}
