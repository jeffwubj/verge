import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Camera-centered weather particle system and dynamic speed-line overlay.
///
/// Uses lightweight pooled `SKSpriteNode` particles with procedural textures so
/// resizing, theme switching, and high-speed wind deflection remain crisp and stutter-free.
@MainActor
public final class WeatherEffects: SKNode {
    // MARK: - Particle Models

    private struct WeatherParticle {
        let sprite: SKSpriteNode
        var vx: CGFloat
        var vy: CGFloat
        var wobblePhase: CGFloat
        var wobbleAmp: CGFloat
        var wobbleFreq: CGFloat
        var baseAlpha: CGFloat
        var depth: CGFloat
    }

    private struct SpeedLine {
        let sprite: SKSpriteNode
        var speedFactor: CGFloat
        var baseLength: CGFloat
        var laneY: CGFloat
        var alphaScale: CGFloat
    }

    /// Horizontal wind factor in `-1...1` (negative = headwind pushing left, positive = tailwind).
    public var windFactor: CGFloat = 0

    // MARK: - State

    private var viewportSize: CGSize
    private var palette: ThemePalette

    private let weatherLayer = SKNode()
    private let horizonGlowNode = SKSpriteNode()
    private let speedLineLayer = SKNode()

    private var particles: [WeatherParticle] = []
    private var speedLines: [SpeedLine] = []

    private var currentSpeedIntensity: CGFloat = 0
    private var externalSpeedIntensity: CGFloat = 0
    private var elapsed: TimeInterval = 0

    private let streakTexture: SKTexture
    private let glowDotTexture: SKTexture
    private let ashFlakeTexture: SKTexture
    private let snowFlakeTexture: SKTexture
    private let speedLineTexture: SKTexture

    // MARK: - Init

    public init(viewportSize: CGSize, theme: ThemePalette) {
        self.viewportSize = Self.sanitizedSize(viewportSize)
        self.palette = theme

        self.streakTexture = Self.makeStreakTexture(width: 2, height: 22)
        self.glowDotTexture = Self.makeGlowDotTexture(diameter: 14)
        self.ashFlakeTexture = Self.makeAshFlakeTexture(size: 10)
        self.snowFlakeTexture = Self.makeGlowDotTexture(diameter: 12)
        self.speedLineTexture = Self.makeSpeedLineTexture(width: 96, height: 3)

        super.init()

        weatherLayer.zPosition = 0
        horizonGlowNode.zPosition = -1
        horizonGlowNode.anchorPoint = CGPoint(x: 0.5, y: 0.0)
        weatherLayer.addChild(horizonGlowNode)
        addChild(weatherLayer)

        speedLineLayer.zPosition = 2
        addChild(speedLineLayer)

        rebuildHorizonGlow()
        rebuildParticles()
        rebuildSpeedLines()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public API

    public func resize(to viewportSize: CGSize) {
        let safe = Self.sanitizedSize(viewportSize)
        guard abs(safe.width - self.viewportSize.width) > 0.5 ||
              abs(safe.height - self.viewportSize.height) > 0.5 else {
            return
        }
        self.viewportSize = safe
        rebuildHorizonGlow()
        redistributeParticles()
        redistributeSpeedLines()
    }

    public func applyTheme(_ theme: ThemePalette) {
        self.palette = theme
        rebuildHorizonGlow()
        rebuildParticles()
        updateSpeedLineColors(isDashing: false)
    }

    /// Directly drives or spikes the speed-lines overlay intensity (`0...1`).
    public func setSpeedIntensity(_ intensity: CGFloat) {
        let clamped = max(0, min(1, intensity))
        externalSpeedIntensity = clamped
        currentSpeedIntensity = clamped
        speedLineLayer.alpha = clamped
    }

    public func update(dt: TimeInterval, worldSpeedX: CGFloat, isDashing: Bool) {
        let clampedDT = CGFloat(min(max(dt, 0), 0.05))
        elapsed += Double(clampedDT)

        updateParticles(dt: clampedDT, worldSpeedX: worldSpeedX)
        updateHorizonGlowPulse()

        // Smoothly ramp speed lines from running speed and spike sharply during Surge Dash.
        let normalizedSpeed = max(0, min(1, (worldSpeedX - 240) / 480))
        let speedDriven = normalizedSpeed * normalizedSpeed * 0.78
        if externalSpeedIntensity > 0 {
            externalSpeedIntensity = max(0, externalSpeedIntensity - clampedDT * 2.4)
        }
        let targetIntensity: CGFloat = isDashing
            ? 1.0
            : max(speedDriven, externalSpeedIntensity)

        let lerpRate: CGFloat = targetIntensity > currentSpeedIntensity ? 14.0 : 4.5
        let blend = min(1, lerpRate * clampedDT)
        currentSpeedIntensity += (targetIntensity - currentSpeedIntensity) * blend

        updateSpeedLines(dt: clampedDT, worldSpeedX: worldSpeedX, isDashing: isDashing)
    }

    // MARK: - Weather Builders

    private func rebuildHorizonGlow() {
        let w = viewportSize.width
        let h = viewportSize.height
        horizonGlowNode.size = CGSize(width: w + 48, height: h * 0.28)
        horizonGlowNode.position = CGPoint(x: 0, y: -h * 0.5 - 8)

        guard palette.weatherKind == .neon else {
            horizonGlowNode.isHidden = true
            return
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let size = CGSize(width: 8, height: 96)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                palette.accent.withAlphaComponent(0.0).cgColor,
                palette.secondaryAccent.withAlphaComponent(0.18).cgColor,
                palette.accent.withAlphaComponent(0.32).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.65, 1.0]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        horizonGlowNode.texture = tex
        horizonGlowNode.blendMode = .add
        horizonGlowNode.isHidden = false
        horizonGlowNode.alpha = 0.72
    }

    private func rebuildParticles() {
        for p in particles {
            p.sprite.removeFromParent()
        }
        particles.removeAll()

        let count: Int
        switch palette.weatherKind {
        case .rain:
            count = 46
        case .embers:
            count = 32
        case .neon:
            count = 28
        case .ash:
            count = 28
        case .snow:
            count = 36
        }

        particles.reserveCapacity(count)
        for index in 0..<count {
            let particle = makeParticle(for: palette.weatherKind, index: index)
            randomizePosition(for: particle.sprite)
            weatherLayer.addChild(particle.sprite)
            particles.append(particle)
        }
    }

    private func makeParticle(for kind: WeatherKind, index: Int) -> WeatherParticle {
        let sprite = SKSpriteNode()
        let depth = CGFloat.random(in: 0.45...1.0)

        switch kind {
        case .rain:
            sprite.texture = streakTexture
            let width = 0.9 + depth * 1.1
            let height = 16 + depth * 20
            sprite.size = CGSize(width: width, height: height)
            sprite.color = (index % 3 == 0)
                ? palette.secondaryAccent
                : UIColor(red: 0.76, green: 0.90, blue: 1.0, alpha: 1.0)
            sprite.colorBlendFactor = 1.0
            sprite.zRotation = 0.24
            let alpha = 0.16 + depth * 0.28
            sprite.alpha = alpha
            return WeatherParticle(
                sprite: sprite,
                vx: -95 - depth * 85,
                vy: -390 - depth * 230,
                wobblePhase: 0,
                wobbleAmp: 0,
                wobbleFreq: 0,
                baseAlpha: alpha,
                depth: depth
            )

        case .embers:
            sprite.texture = glowDotTexture
            let size = 3.0 + depth * 4.5
            sprite.size = CGSize(width: size, height: size)
            sprite.color = (index % 2 == 0) ? palette.accent : palette.secondaryAccent
            sprite.colorBlendFactor = 1.0
            sprite.blendMode = .add
            let alpha = 0.32 + depth * 0.56
            sprite.alpha = alpha
            return WeatherParticle(
                sprite: sprite,
                vx: -28 - depth * 42,
                vy: 26 + depth * 44,
                wobblePhase: CGFloat.random(in: 0...(2 * .pi)),
                wobbleAmp: CGFloat.random(in: 8...22),
                wobbleFreq: CGFloat.random(in: 1.4...2.8),
                baseAlpha: alpha,
                depth: depth
            )

        case .neon:
            sprite.texture = streakTexture
            let width = 1.0 + depth * 1.2
            let height = 10 + depth * 16
            sprite.size = CGSize(width: width, height: height)
            sprite.color = (index % 3 == 0) ? palette.secondaryAccent : palette.accent
            sprite.colorBlendFactor = 1.0
            sprite.blendMode = .alpha
            sprite.zRotation = 0.14
            let alpha = 0.16 + depth * 0.26
            sprite.alpha = alpha
            return WeatherParticle(
                sprite: sprite,
                vx: -55 - depth * 60,
                vy: -220 - depth * 180,
                wobblePhase: CGFloat.random(in: 0...(2 * .pi)),
                wobbleAmp: 0,
                wobbleFreq: CGFloat.random(in: 2.5...5.0),
                baseAlpha: alpha,
                depth: depth
            )

        case .ash:
            sprite.texture = ashFlakeTexture
            let size = 1.8 + depth * 2.8
            sprite.size = CGSize(width: size * 1.55, height: size * 0.92)
            sprite.color = (index % 2 == 0)
                ? UIColor(white: 0.97, alpha: 1.0)
                : UIColor(white: 0.78, alpha: 1.0)
            sprite.colorBlendFactor = 1.0
            sprite.zRotation = CGFloat.random(in: -0.62...0.48)
            let alpha = 0.16 + depth * 0.26
            sprite.alpha = alpha
            return WeatherParticle(
                sprite: sprite,
                vx: -38 - depth * 56,
                vy: -18 - depth * 30,
                wobblePhase: CGFloat.random(in: 0...(2 * .pi)),
                wobbleAmp: CGFloat.random(in: 10...26),
                wobbleFreq: CGFloat.random(in: 0.9...2.0),
                baseAlpha: alpha,
                depth: depth
            )

        case .snow:
            sprite.texture = snowFlakeTexture
            let t = max(0, min(1, (depth - 0.45) / 0.55))
            let size = 2.2 + t * 2.4
            sprite.size = CGSize(width: size, height: size)
            sprite.color = (index % 4 == 0)
                ? palette.secondaryAccent
                : UIColor(red: 0.90, green: 0.96, blue: 1.0, alpha: 1.0)
            sprite.colorBlendFactor = 1.0
            let alpha = 0.32 + t * 0.28
            sprite.alpha = alpha
            return WeatherParticle(
                sprite: sprite,
                vx: -20 - t * 32,
                vy: -26 - t * 30,
                wobblePhase: CGFloat.random(in: 0...(2 * .pi)),
                wobbleAmp: CGFloat.random(in: 12...28),
                wobbleFreq: CGFloat.random(in: 1.0...2.2),
                baseAlpha: alpha,
                depth: depth
            )
        }
    }

    private func rebuildSpeedLines() {
        for line in speedLines {
            line.sprite.removeFromParent()
        }
        speedLines.removeAll()

        let count = 14
        speedLines.reserveCapacity(count)

        for i in 0..<count {
            let sprite = SKSpriteNode(texture: speedLineTexture)
            // Keep center horizontal band open so the runner silhouette stays crisp.
            let isTop = (i % 2 == 0)
            let laneFraction = CGFloat.random(in: 0.20...0.48)
            let laneY = isTop ? laneFraction : -laneFraction
            let baseLength = CGFloat.random(in: 70...165)
            let thickness = CGFloat.random(in: 1.2...2.8)
            sprite.size = CGSize(width: baseLength, height: thickness)
            sprite.blendMode = .add
            sprite.alpha = 0
            speedLineLayer.addChild(sprite)

            speedLines.append(
                SpeedLine(
                    sprite: sprite,
                    speedFactor: CGFloat.random(in: 0.9...1.75),
                    baseLength: baseLength,
                    laneY: laneY,
                    alphaScale: CGFloat.random(in: 0.35...0.9)
                )
            )
        }

        redistributeSpeedLines()
        updateSpeedLineColors(isDashing: false)
        speedLineLayer.alpha = currentSpeedIntensity
    }

    private func updateSpeedLineColors(isDashing: Bool) {
        for (i, line) in speedLines.enumerated() {
            if isDashing {
                line.sprite.color = (i % 2 == 0) ? palette.accent : palette.secondaryAccent
            } else {
                line.sprite.color = (i % 4 == 0) ? palette.accent : UIColor.white
            }
            line.sprite.colorBlendFactor = 1.0
        }
    }

    private func redistributeParticles() {
        for p in particles {
            randomizePosition(for: p.sprite)
        }
    }

    private func randomizePosition(for sprite: SKSpriteNode) {
        let halfW = viewportSize.width * 0.5 + 32
        let halfH = viewportSize.height * 0.5 + 32
        sprite.position = CGPoint(
            x: CGFloat.random(in: -halfW...halfW),
            y: CGFloat.random(in: -halfH...halfH)
        )
    }

    private func redistributeSpeedLines() {
        let halfW = viewportSize.width * 0.5 + 90
        for line in speedLines {
            line.sprite.position = CGPoint(
                x: CGFloat.random(in: -halfW...halfW),
                y: line.laneY * viewportSize.height
            )
        }
    }

    // MARK: - Updates

    private func updateParticles(dt: CGFloat, worldSpeedX: CGFloat) {
        let halfW = viewportSize.width * 0.5 + 36
        let halfH = viewportSize.height * 0.5 + 36
        let spanW = halfW * 2
        let spanH = halfH * 2
        let windPush = max(0, min(320, worldSpeedX * 0.34))
        let clampedWind = max(-1, min(1, windFactor))
        let typhoonDrift = clampedWind * 260

        for i in particles.indices {
            let depth = particles[i].depth
            let wobble: CGFloat
            if particles[i].wobbleAmp > 0 {
                particles[i].wobblePhase += particles[i].wobbleFreq * dt
                wobble = sin(particles[i].wobblePhase) * particles[i].wobbleAmp
            } else {
                wobble = 0
            }

            let isSnow = palette.weatherKind == .snow
            let effectiveVX = particles[i].vx + (typhoonDrift - windPush) * depth + (isSnow ? wobble : 0)
            let dx = effectiveVX * dt
            let dy = (particles[i].vy + (isSnow ? wobble * 0.15 : wobble * 0.35)) * dt
            particles[i].sprite.position.x += dx
            particles[i].sprite.position.y += dy

            if palette.weatherKind == .rain {
                // Angle streaks with net horizontal wind so headwinds lean steeply back
                // and tailwinds ease vertical or tip forward.
                let slope = -effectiveVX / max(1, abs(particles[i].vy))
                particles[i].sprite.zRotation = max(-0.85, min(0.95, atan(slope)))
            } else if palette.weatherKind == .embers {
                let twinkle = 0.72 + 0.28 * sin(particles[i].wobblePhase * 1.9)
                particles[i].sprite.alpha = particles[i].baseAlpha * twinkle
            } else if palette.weatherKind == .neon {
                let flicker = 0.82 + 0.18 * sin(CGFloat(elapsed) * particles[i].wobbleFreq + particles[i].wobblePhase)
                particles[i].sprite.alpha = particles[i].baseAlpha * flicker
            } else if isSnow {
                let shimmer = 0.85 + 0.15 * sin(particles[i].wobblePhase * 1.3)
                particles[i].sprite.alpha = particles[i].baseAlpha * shimmer
            }

            if particles[i].sprite.position.x < -halfW {
                particles[i].sprite.position.x += spanW
                particles[i].sprite.position.y = CGFloat.random(in: -halfH...halfH)
            } else if particles[i].sprite.position.x > halfW {
                particles[i].sprite.position.x -= spanW
                particles[i].sprite.position.y = CGFloat.random(in: -halfH...halfH)
            }

            if particles[i].sprite.position.y < -halfH {
                particles[i].sprite.position.y += spanH
                particles[i].sprite.position.x = CGFloat.random(in: -halfW...halfW)
            } else if particles[i].sprite.position.y > halfH {
                particles[i].sprite.position.y -= spanH
                particles[i].sprite.position.x = CGFloat.random(in: -halfW...halfW)
            }
        }
    }

    private func updateHorizonGlowPulse() {
        guard !horizonGlowNode.isHidden else { return }
        let pulse = 0.58 + 0.16 * sin(elapsed * 1.8)
        horizonGlowNode.alpha = CGFloat(pulse)
    }

    private func updateSpeedLines(dt: CGFloat, worldSpeedX: CGFloat, isDashing: Bool) {
        speedLineLayer.alpha = currentSpeedIntensity
        guard currentSpeedIntensity > 0.02 else { return }

        let halfW = viewportSize.width * 0.5 + 140
        let baseSpeed = max(560, worldSpeedX * (isDashing ? 3.2 : 2.1))

        for (i, line) in speedLines.enumerated() {
            line.sprite.position.x -= baseSpeed * line.speedFactor * dt
            let stretch: CGFloat = isDashing ? 1.55 : (0.85 + currentSpeedIntensity * 0.55)
            line.sprite.size.width = line.baseLength * stretch
            line.sprite.alpha = line.alphaScale * (isDashing ? 0.82 : 0.42)
            line.sprite.color = isDashing
                ? ((i % 2 == 0) ? palette.accent : palette.secondaryAccent)
                : ((i % 4 == 0) ? palette.accent : UIColor.white)

            if line.sprite.position.x < -halfW {
                line.sprite.position.x = halfW + CGFloat.random(in: 20...140)
                line.sprite.position.y = line.laneY * viewportSize.height
            }
        }
    }

    // MARK: - Helpers

    private static func sanitizedSize(_ size: CGSize) -> CGSize {
        CGSize(width: max(320, size.width), height: max(200, size.height))
    }

    private static func makeStreakTexture(width: Int, height: Int) -> SKTexture {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor.white.withAlphaComponent(0.0).cgColor,
                UIColor.white.withAlphaComponent(0.95).cgColor,
                UIColor.white.withAlphaComponent(0.15).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.78, 1.0]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: CGFloat(height)),
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeGlowDotTexture(diameter: Int) -> SKTexture {
        let size = CGSize(width: diameter, height: diameter)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let colors = [
                UIColor.white.withAlphaComponent(1.0).cgColor,
                UIColor.white.withAlphaComponent(0.45).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.35, 1.0]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: size.width * 0.5,
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }

    private static func makeAshFlakeTexture(size: Int) -> SKTexture {
        let dim = CGSize(width: size, height: size)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: dim, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.saveGState()
            cg.translateBy(x: CGFloat(size) * 0.5, y: CGFloat(size) * 0.5)
            cg.rotate(by: -0.38)

            let paperW = max(4, CGFloat(size) - 1.6)
            let paperH = max(2.4, CGFloat(size) * 0.52)
            let paper = CGRect(x: -paperW * 0.5, y: -paperH * 0.5, width: paperW, height: paperH)
            UIColor(white: 0.98, alpha: 1.0).setFill()
            cg.fill(paper)

            UIColor(white: 0.70, alpha: 0.95).setStroke()
            cg.setLineWidth(0.7)
            cg.stroke(paper.insetBy(dx: 0.2, dy: 0.2))

            // Tiny folded memo corner so the flake reads as office paper, not ash.
            let fold: CGFloat = min(2.2, paperH * 0.55)
            cg.move(to: CGPoint(x: paper.maxX - fold, y: paper.maxY))
            cg.addLine(to: CGPoint(x: paper.maxX, y: paper.maxY - fold))
            cg.addLine(to: CGPoint(x: paper.maxX, y: paper.maxY))
            cg.closePath()
            UIColor(white: 0.86, alpha: 1.0).setFill()
            cg.fillPath()

            UIColor(white: 0.62, alpha: 0.55).setStroke()
            cg.setLineWidth(0.5)
            cg.move(to: CGPoint(x: paper.minX + 1.2, y: paper.midY + 0.3))
            cg.addLine(to: CGPoint(x: paper.maxX - 2.4, y: paper.midY + 0.3))
            cg.strokePath()

            cg.restoreGState()
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .nearest
        return tex
    }

    private static func makeSpeedLineTexture(width: Int, height: Int) -> SKTexture {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor.white.withAlphaComponent(0.0).cgColor,
                UIColor.white.withAlphaComponent(0.95).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.25, 1.0]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: CGFloat(width), y: 0),
                    options: []
                )
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }
}
