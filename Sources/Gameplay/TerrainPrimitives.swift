import CoreGraphics
import Foundation

/// Shape profile for a continuous runnable slope segment.
public enum SlopeProfile: Equatable, Sendable {
    /// Smooth entry tangent (0), steep mid-run descent, optional upturned kicker lip over the last `84pt`.
    case grandDownhill(kickerAngleRadians: CGFloat)
    /// Smooth valley entry tangent (0), steeper mid climb, crisp apex launch lip over the last `72pt`.
    case grandUphill
    /// Clean linear ramp (swim exit ramps, subway viaduct ramps, smooth transitions).
    case ramp
}

/// Pure-simulation continuous slope surface in SpriteKit Y-up world coordinates.
public struct SlopeSurface: Equatable, Sendable {
    public let minX: CGFloat
    public let maxX: CGFloat
    public let startY: CGFloat
    public let endY: CGFloat
    public let profile: SlopeProfile

    public init(
        minX: CGFloat,
        maxX: CGFloat,
        startY: CGFloat,
        endY: CGFloat,
        profile: SlopeProfile
    ) {
        self.minX = minX
        self.maxX = maxX
        self.startY = startY
        self.endY = endY
        self.profile = profile
    }

    public var width: CGFloat {
        max(0, maxX - minX)
    }

    public var deltaY: CGFloat {
        endY - startY
    }

    /// Start X of the upturned kicker lip on `grandDownhill` slopes (last `84pt`), if an upturned lip is configured.
    public var kickerMinX: CGFloat? {
        guard case .grandDownhill(let angle) = profile, angle > 0 else { return nil }
        return max(minX, maxX - 84)
    }

    /// Start X of the crisp apex launch zone on `grandUphill` slopes (last `72pt`).
    public var apexMinX: CGFloat? {
        guard case .grandUphill = profile else { return nil }
        return max(minX, maxX - 72)
    }

    public func contains(x: CGFloat) -> Bool {
        x >= minX && x <= maxX
    }

    /// Returns the continuous walkable surface Y at world coordinate `x`.
    /// Guaranteed exact at `minX` (`startY`) and `maxX` (`endY`).
    public func surfaceY(atX x: CGFloat) -> CGFloat {
        let w = width
        guard w > 0 else { return startY }
        if x <= minX { return startY }
        if x >= maxX { return endY }

        switch profile {
        case .ramp:
            let t = (x - minX) / w
            return startY + deltaY * t

        case .grandDownhill(let kickerAngleRadians):
            if kickerAngleRadians > 0 {
                let kickerW = min(84, w * 0.5)
                let kickerStart = maxX - kickerW
                if x <= kickerStart {
                    let runW = max(1e-4, kickerStart - minX)
                    let t = (x - minX) / runW
                    // Smoothstep: zero tangent at both entry and trough join, steep mid descent.
                    let s = t * t * (3 - 2 * t)
                    return startY + deltaY * s
                } else {
                    let u = (x - kickerStart) / max(1e-4, kickerW)
                    let clampedAngle = min(kickerAngleRadians, 0.55)
                    let maxAmplitude = max(8, abs(deltaY) * 0.35)
                    let amplitude = min(kickerW * tan(clampedAngle), maxAmplitude)
                    // b(0)=0, b'(0)=0 (C1 join), b(1)=0 (exact endY), b'(1)=+amplitude/kickerW (upturned lip).
                    return endY - amplitude * u * u * (1 - u)
                }
            } else {
                let t = (x - minX) / w
                let s = t * t * (3 - 2 * t)
                return startY + deltaY * s
            }

        case .grandUphill:
            let t = (x - minX) / w
            // f(t) = 0.5 * t^2 * (3 - t): f(0)=0, f'(0)=0, f(1)=1, f'(1)=1.5 (crisp upward launch lip).
            let s = 0.5 * t * t * (3 - t)
            return startY + deltaY * s
        }
    }

    /// Exact analytical slope `dy/dx` at world coordinate `x`.
    public func derivative(atX x: CGFloat) -> CGFloat {
        let w = width
        guard w > 0 else { return 0 }
        let cx = min(maxX, max(minX, x))

        switch profile {
        case .ramp:
            return deltaY / w

        case .grandDownhill(let kickerAngleRadians):
            if kickerAngleRadians > 0 {
                let kickerW = min(84, w * 0.5)
                let kickerStart = maxX - kickerW
                if cx <= kickerStart {
                    let runW = max(1e-4, kickerStart - minX)
                    let t = (cx - minX) / runW
                    return (deltaY / runW) * (6 * t * (1 - t))
                } else {
                    let kw = max(1e-4, kickerW)
                    let u = (cx - kickerStart) / kw
                    let clampedAngle = min(kickerAngleRadians, 0.55)
                    let maxAmplitude = max(8, abs(deltaY) * 0.35)
                    let amplitude = min(kickerW * tan(clampedAngle), maxAmplitude)
                    // d/du [ -A * (u^2 - u^3) ] = A * (3u^2 - 2u)
                    return (amplitude / kw) * (3 * u * u - 2 * u)
                }
            } else {
                let t = (cx - minX) / w
                return (deltaY / w) * (6 * t * (1 - t))
            }

        case .grandUphill:
            let t = (cx - minX) / w
            // f'(t) = 1.5 * t * (2 - t)
            return (deltaY / w) * (1.5 * t * (2 - t))
        }
    }

    /// Surface inclination angle in radians (`atan(dy/dx)`). Negative on downhill, positive on uphill.
    public func slopeAngle(atX x: CGFloat) -> CGFloat {
        atan(derivative(atX: x))
    }
}

/// Pure-simulation swimmable water volume with a guaranteed shallow exit ramp.
public struct SwimWaterVolume: Equatable, Sendable {
    public let id: Int
    public let minX: CGFloat
    public let maxX: CGFloat
    public let surfaceY: CGFloat
    public let bedY: CGFloat
    public let currentBoostX: CGFloat
    public let exitRampSpan: CGFloat
    public let exitTopY: CGFloat

    public init(
        id: Int,
        minX: CGFloat,
        maxX: CGFloat,
        surfaceY: CGFloat,
        bedY: CGFloat,
        currentBoostX: CGFloat = 0,
        exitRampSpan: CGFloat = 72,
        exitTopY: CGFloat? = nil
    ) {
        self.id = id
        self.minX = minX
        self.maxX = maxX
        self.surfaceY = surfaceY
        self.bedY = min(bedY, surfaceY - 12)
        self.currentBoostX = currentBoostX
        self.exitRampSpan = max(0, exitRampSpan)
        self.exitTopY = exitTopY ?? surfaceY
    }

    public func contains(x: CGFloat) -> Bool {
        x >= minX && x <= maxX
    }

    /// Flat `bedY` before `maxX - exitRampSpan`, smoothly ramping linearly up to `exitTopY` across the last `exitRampSpan`.
    public func effectiveBedY(atX x: CGFloat) -> CGFloat {
        let rampStart = max(minX, maxX - exitRampSpan)
        guard exitRampSpan > 0, x > rampStart else { return bedY }
        let span = max(1e-4, maxX - rampStart)
        let t = min(1, max(0, (x - rampStart) / span))
        return bedY + (exitTopY - bedY) * t
    }
}

/// Camera framing hint attached to terrain chunks (slopes, swim basins, multi-tier subway).
public enum TerrainCameraHint: Equatable, Sendable {
    case none
    case downhill(minY: CGFloat, maxY: CGFloat)
    case uphill(minY: CGFloat, maxY: CGFloat)
    case swim(surfaceY: CGFloat, bedY: CGFloat)
    case subway(baseY: CGFloat)
}
