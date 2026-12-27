import CoreGraphics
import UIKit

/// Pure viewport, camera-framing, and night-spotlight layout math.
///
/// Scene height stays locked to `GameConfig.worldHeight`. Width follows the
/// live landscape aspect so SpriteKit's aspect-fill mapping never crops a
/// mismatched logical canvas. Camera children (spotlight, flash) live in
/// camera space; spotlight placement keeps the authored hole on the runner.
enum ViewportCamera {
    static let runnerLeadingMargin: CGFloat = 64
    /// Authored hole in `GameScene.makeSpotlightTexture` (UIKit Y-down UV).
    static let spotlightHoleNormalized = CGPoint(x: 0.36, y: 0.50)
    /// Peak quake is `0.09 * 110`; pad a little past that for overlay coverage.
    static let shakeCoveragePadding: CGFloat = 12
    static let minimumOverlayScale: CGFloat = 1.15

    static func logicalSize(forViewSize viewSize: CGSize) -> CGSize {
        let height = GameConfig.worldHeight
        guard viewSize.width > 1, viewSize.height > 1 else {
            return CGSize(width: GameConfig.baseWorldWidth, height: height)
        }
        let aspect = viewSize.width / viewSize.height
        return CGSize(width: height * aspect, height: height)
    }

    /// Converts the leading safe-area inset from view points into world units.
    /// Uses the live aspect, so a matching logical canvas keeps the runner clear
    /// of the Dynamic Island without a hard 54-unit clamp.
    static func leadingSafeInset(
        viewSize: CGSize,
        safeAreaInsets: UIEdgeInsets,
        logicalWidth: CGFloat
    ) -> CGFloat {
        guard viewSize.width > 1, logicalWidth > 1 else { return 0 }
        let inset = max(0, safeAreaInsets.left) / viewSize.width * logicalWidth
        return min(inset, logicalWidth * 0.22)
    }

    static func targetCameraX(
        playerX: CGFloat,
        viewportWidth: CGFloat,
        safeLeftInset: CGFloat
    ) -> CGFloat {
        let leftMargin = safeLeftInset + runnerLeadingMargin
        let runnerOffsetFromCenter = -viewportWidth * 0.5 + leftMargin
        return playerX - runnerOffsetFromCenter
    }

    /// Share of a tower's sink the camera follows. The rest stays on screen as the drop, so the
    /// neighbouring roofs rise relative to the runner while the tower gives way under them.
    static let collapseFollow: CGFloat = 0.3
    /// Most the runner may drift below the normal framing before the camera follows the rest.
    static let collapseMaxLag: CGFloat = 64

    static func targetCameraY(
        playerY: CGFloat,
        isOnFloor: Bool,
        velocityX: CGFloat,
        collapseSink: CGFloat? = nil
    ) -> CGFloat {
        let speedLook = min(14, max(0, (velocityX - 160) * 0.02))
        var desired = playerY + (isOnFloor ? 12 : 6) - speedLook
        if let sink = collapseSink, sink > 0 {
            let lag = min(collapseMaxLag, sink * (1 - collapseFollow))
            desired += lag
        }
        return min(262, max(56, desired))
    }

    static func targetCameraY(
        playerY: CGFloat,
        isOnFloor: Bool,
        velocityX: CGFloat,
        collapseSink: CGFloat? = nil,
        terrainHint: TerrainCameraHint
    ) -> CGFloat {
        switch terrainHint {
        case .none:
            return targetCameraY(
                playerY: playerY,
                isOnFloor: isOnFloor,
                velocityX: velocityX,
                collapseSink: collapseSink
            )
        case .downhill(let minY, let maxY):
            let speedLook = min(14, max(0, (velocityX - 160) * 0.02))
            var desired = playerY + (isOnFloor ? 12 : 6) - speedLook - 24
            if let sink = collapseSink, sink > 0 {
                desired += min(collapseMaxLag, sink * (1 - collapseFollow))
            }
            let lower = min(-24, minY + 12)
            let upper = max(276, maxY)
            return min(upper, max(lower, desired))
        case .uphill(let minY, let maxY):
            let speedLook = min(14, max(0, (velocityX - 160) * 0.02))
            var desired = playerY + (isOnFloor ? 12 : 6) - speedLook + 18
            if let sink = collapseSink, sink > 0 {
                desired += min(collapseMaxLag, sink * (1 - collapseFollow))
            }
            let lower = min(-24, minY)
            let upper = max(286, maxY + 24)
            return min(upper, max(lower, desired))
        case .swim(let surfaceY, _):
            let desired = surfaceY + 18
            return min(262, max(-36, desired))
        case .subway(let baseY):
            let desired = baseY + 42
            return min(272, max(-36, desired))
        }
    }

    static func targetZoom(
        velocityX: CGFloat,
        isFlying: Bool,
        dashZoomPunch: CGFloat
    ) -> CGFloat {
        let speedNorm = max(0, min(1, (velocityX - 160) / (GameConfig.maxVelocityX - 160)))
        let flightZoom: CGFloat = isFlying ? 0.09 : 0
        return 1.0 + speedNorm * 0.06 + flightZoom + dashZoomPunch
    }

    static func targetZoom(
        velocityX: CGFloat,
        isFlying: Bool,
        dashZoomPunch: CGFloat,
        terrainHint: TerrainCameraHint
    ) -> CGFloat {
        let base = targetZoom(velocityX: velocityX, isFlying: isFlying, dashZoomPunch: dashZoomPunch)
        switch terrainHint {
        case .none:
            return base
        case .downhill:
            return base + 0.10
        case .uphill:
            return base + 0.06
        case .swim:
            return base + 0.05
        case .subway:
            return base + 0.08
        }
    }

    /// Subtle terrain-driven camera roll clamped to `[-0.035, +0.031]` rad (`~ -2.0°...+1.8°`).
    static func targetTiltRadians(
        slopeAngle: CGFloat,
        terrainHint: TerrainCameraHint,
        reduceMotion: Bool
    ) -> CGFloat {
        guard !reduceMotion else { return 0 }
        let raw: CGFloat
        switch terrainHint {
        case .downhill, .uphill:
            raw = slopeAngle * 0.14
        case .none, .swim, .subway:
            raw = slopeAngle * 0.08
        }
        return min(0.031, max(-0.035, raw))
    }

    /// Camera-space point that a world position occupies after camera translation.
    /// SpriteKit camera children stay in this space; zoom is applied by the camera node.
    static func pointInCameraSpace(world: CGPoint, cameraPosition: CGPoint) -> CGPoint {
        CGPoint(x: world.x - cameraPosition.x, y: world.y - cameraPosition.y)
    }

    static func spotlightHoleLocalOffset(overlaySize: CGSize) -> CGPoint {
        CGPoint(
            x: (spotlightHoleNormalized.x - 0.5) * overlaySize.width,
            y: (0.5 - spotlightHoleNormalized.y) * overlaySize.height
        )
    }

    /// Sizes and places the night overlay so the authored hole sits on `focusInCamera`
    /// and the sprite still covers the viewport after shake.
    static func spotlightLayout(
        viewportSize: CGSize,
        focusInCamera: CGPoint,
        shakePadding: CGFloat = shakeCoveragePadding
    ) -> (size: CGSize, position: CGPoint) {
        let coverHalfW = viewportSize.width * 0.5 + shakePadding
        let coverHalfH = viewportSize.height * 0.5 + shakePadding
        let holeX = max(0.05, min(0.95, spotlightHoleNormalized.x))
        let holeYFromBottom = max(0.05, min(0.95, 1 - spotlightHoleNormalized.y))

        let widthForRight = (coverHalfW - focusInCamera.x) / max(0.05, 1 - holeX)
        let widthForLeft = (coverHalfW + focusInCamera.x) / holeX
        let heightForTop = (coverHalfH - focusInCamera.y) / max(0.05, 1 - holeYFromBottom)
        let heightForBottom = (coverHalfH + focusInCamera.y) / holeYFromBottom

        let width = max(
            viewportSize.width * minimumOverlayScale,
            widthForRight,
            widthForLeft
        )
        let height = max(
            viewportSize.height * minimumOverlayScale,
            heightForTop,
            heightForBottom
        )
        let size = CGSize(width: width, height: height)
        let hole = spotlightHoleLocalOffset(overlaySize: size)
        let position = CGPoint(
            x: focusInCamera.x - hole.x,
            y: focusInCamera.y - hole.y
        )
        return (size, position)
    }

    static func overlayCoversViewport(
        overlaySize: CGSize,
        overlayPosition: CGPoint,
        viewportSize: CGSize,
        shakePadding: CGFloat = shakeCoveragePadding
    ) -> Bool {
        let halfW = viewportSize.width * 0.5 + shakePadding
        let halfH = viewportSize.height * 0.5 + shakePadding
        let left = overlayPosition.x - overlaySize.width * 0.5
        let right = overlayPosition.x + overlaySize.width * 0.5
        let bottom = overlayPosition.y - overlaySize.height * 0.5
        let top = overlayPosition.y + overlaySize.height * 0.5
        return left <= -halfW + 0.01
            && right >= halfW - 0.01
            && bottom <= -halfH + 0.01
            && top >= halfH - 0.01
    }

    /// Flash / full-screen camera overlays must cover the view even when the
    /// camera shakes. Zoom-out is handled by keeping these nodes on the camera.
    static func fullScreenOverlaySize(viewportSize: CGSize, baseScale: CGFloat) -> CGSize {
        let pad = shakeCoveragePadding * 2
        return CGSize(
            width: max(viewportSize.width * baseScale, viewportSize.width + pad),
            height: max(viewportSize.height * baseScale, viewportSize.height + pad)
        )
    }
}
