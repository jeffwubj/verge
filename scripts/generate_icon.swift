#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Helpers

struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }

    mutating func unit() -> CGFloat {
        CGFloat((next() >> 11) & 0xFFFF) / CGFloat(0xFFFF)
    }

    mutating func range(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low + (high - low) * unit()
    }
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    return CGColor(colorSpace: space, components: [r, g, b, alpha])!
}

func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

func drawLinearGradient(
    in ctx: CGContext,
    rect: CGRect,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let gradient = CGGradient(
        colorsSpace: space,
        colors: colors as CFArray,
        locations: locations
    ) else { return }
    ctx.saveGState()
    ctx.clip(to: rect)
    ctx.drawLinearGradient(
        gradient,
        start: start,
        end: end,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

func drawRadialGlow(
    in ctx: CGContext,
    center: CGPoint,
    radius: CGFloat,
    colors: [CGColor],
    locations: [CGFloat]
) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let gradient = CGGradient(
        colorsSpace: space,
        colors: colors as CFArray,
        locations: locations
    ) else { return }
    ctx.saveGState()
    ctx.drawRadialGradient(
        gradient,
        startCenter: center,
        startRadius: 0,
        endCenter: center,
        endRadius: radius,
        options: [.drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

func strokeGlow(
    in ctx: CGContext,
    path: CGPath,
    outerColor: CGColor,
    midColor: CGColor,
    coreColor: CGColor,
    outerWidth: CGFloat,
    midWidth: CGFloat,
    coreWidth: CGFloat,
    outerBlur: CGFloat,
    midBlur: CGFloat
) {
    ctx.saveGState()
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    ctx.setShadow(offset: .zero, blur: outerBlur, color: outerColor)
    ctx.setStrokeColor(outerColor)
    ctx.setLineWidth(outerWidth)
    ctx.addPath(path)
    ctx.strokePath()

    ctx.setShadow(offset: .zero, blur: midBlur, color: midColor)
    ctx.setStrokeColor(midColor)
    ctx.setLineWidth(midWidth)
    ctx.addPath(path)
    ctx.strokePath()

    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setStrokeColor(coreColor)
    ctx.setLineWidth(coreWidth)
    ctx.addPath(path)
    ctx.strokePath()

    ctx.restoreGState()
}

/// Draws a filled tapered segment cleanly without relying on combined-path winding rules.
func fillCapsule(in ctx: CGContext, from a: CGPoint, to b: CGPoint, r1: CGFloat, r2: CGFloat) {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let len = hypot(dx, dy)
    guard len > 0.001 else { return }
    let nx = -dy / len
    let ny = dx / len

    let quad = CGMutablePath()
    quad.move(to: CGPoint(x: a.x + nx * r1, y: a.y + ny * r1))
    quad.addLine(to: CGPoint(x: b.x + nx * r2, y: b.y + ny * r2))
    quad.addLine(to: CGPoint(x: b.x - nx * r2, y: b.y - ny * r2))
    quad.addLine(to: CGPoint(x: a.x - nx * r1, y: a.y - ny * r1))
    quad.closeSubpath()

    ctx.addPath(quad)
    ctx.fillPath()
    ctx.fillEllipse(in: CGRect(x: a.x - r1, y: a.y - r1, width: r1 * 2, height: r1 * 2))
    ctx.fillEllipse(in: CGRect(x: b.x - r2, y: b.y - r2, width: r2 * 2, height: r2 * 2))
}

func fillTaperedArc(
    in ctx: CGContext,
    start: CGPoint,
    control: CGPoint,
    end: CGPoint,
    startWidth: CGFloat,
    endWidth: CGFloat,
    steps: Int = 36
) {
    var leftPts: [CGPoint] = []
    var rightPts: [CGPoint] = []

    func quadPoint(_ t: CGFloat) -> CGPoint {
        let mt = 1 - t
        return CGPoint(
            x: mt * mt * start.x + 2 * mt * t * control.x + t * t * end.x,
            y: mt * mt * start.y + 2 * mt * t * control.y + t * t * end.y
        )
    }

    func quadTangent(_ t: CGFloat) -> CGPoint {
        let mt = 1 - t
        return CGPoint(
            x: 2 * mt * (control.x - start.x) + 2 * t * (end.x - control.x),
            y: 2 * mt * (control.y - start.y) + 2 * t * (end.y - control.y)
        )
    }

    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps)
        let p = quadPoint(t)
        let tan = quadTangent(t)
        let len = max(hypot(tan.x, tan.y), 0.001)
        let nx = -tan.y / len
        let ny = tan.x / len
        let halfW = (startWidth + (endWidth - startWidth) * t) * 0.5
        leftPts.append(CGPoint(x: p.x + nx * halfW, y: p.y + ny * halfW))
        rightPts.append(CGPoint(x: p.x - nx * halfW, y: p.y - ny * halfW))
    }

    let path = CGMutablePath()
    path.move(to: leftPts[0])
    for i in 1..<leftPts.count {
        path.addLine(to: leftPts[i])
    }
    for i in stride(from: rightPts.count - 1, through: 0, by: -1) {
        path.addLine(to: rightPts[i])
    }
    path.closeSubpath()

    ctx.addPath(path)
    ctx.fillPath()
}

// MARK: - Runner Pose & Seamless Offscreen Silhouette

struct RunnerPose {
    var hip: CGPoint
    var waist: CGPoint
    var shoulder: CGPoint
    var neckBase: CGPoint
    var head: CGPoint
    var headRadius: CGFloat
    var backKnee: CGPoint
    var backFoot: CGPoint
    var backToe: CGPoint
    var frontKnee: CGPoint
    var frontFoot: CGPoint
    var frontToe: CGPoint
    var backElbow: CGPoint
    var backHand: CGPoint
    var frontElbow: CGPoint
    var frontHand: CGPoint
    var scarfTop: (CGPoint, CGPoint, CGPoint)
    var scarfBottom: (CGPoint, CGPoint, CGPoint)

    static func heroPose(offset: CGPoint = .zero, scale: CGFloat = 1.0) -> RunnerPose {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: 512 + (x - 512) * scale + offset.x,
                y: 556 + (y - 556) * scale + offset.y
            )
        }

        return RunnerPose(
            hip: pt(476, 536),
            waist: pt(514, 574),
            shoulder: pt(570, 628),
            neckBase: pt(594, 650),
            head: pt(622, 682),
            headRadius: 32 * scale,
            // Explosive extended back leg driving off the launch edge
            backKnee: pt(398, 470),
            backFoot: pt(312, 412),
            backToe: pt(290, 392),
            // Athletic tucked front leg surging over the gap
            frontKnee: pt(576, 520),
            frontFoot: pt(530, 424),
            frontToe: pt(564, 414),
            // Swept-back trailing arm for aerodynamic balance
            backElbow: pt(484, 636),
            backHand: pt(412, 616),
            // Forward reaching arm slicing upward through the night air
            frontElbow: pt(652, 608),
            frontHand: pt(720, 648),
            // Sleek dynamic scarf ribbon trailing behind neck
            scarfTop: (pt(588, 658), pt(486, 688), pt(288, 592)),
            scarfBottom: (pt(574, 636), pt(480, 654), pt(288, 592))
        )
    }

    /// Renders a completely seamless solid white silhouette mask into a CGContext.
    func drawBodyMask(in ctx: CGContext, scale: CGFloat) {
        ctx.setFillColor(rgba(0xFFFFFF, 1.0))

        // Torso (broad shoulders tapering smoothly to athletic waist & hips)
        let torso = CGMutablePath()
        let dx = shoulder.x - hip.x
        let dy = shoulder.y - hip.y
        let len = max(hypot(dx, dy), 0.001)
        let nx = -dy / len
        let ny = dx / len
        let shW = 28 * scale
        let waistW = 20 * scale
        let hipW = 22 * scale
        torso.move(to: CGPoint(x: hip.x + nx * hipW, y: hip.y + ny * hipW))
        torso.addLine(to: CGPoint(x: waist.x + nx * waistW, y: waist.y + ny * waistW))
        torso.addLine(to: CGPoint(x: shoulder.x + nx * shW, y: shoulder.y + ny * shW))
        torso.addLine(to: CGPoint(x: shoulder.x - nx * (shW * 0.9), y: shoulder.y - ny * (shW * 0.9)))
        torso.addLine(to: CGPoint(x: waist.x - nx * (waistW * 0.92), y: waist.y - ny * (waistW * 0.92)))
        torso.addLine(to: CGPoint(x: hip.x - nx * (hipW * 0.92), y: hip.y - ny * (hipW * 0.92)))
        torso.closeSubpath()
        ctx.addPath(torso)
        ctx.fillPath()

        // Smooth shoulder & hip caps
        ctx.fillEllipse(in: CGRect(x: shoulder.x - 24 * scale, y: shoulder.y - 24 * scale, width: 48 * scale, height: 48 * scale))
        ctx.fillEllipse(in: CGRect(x: hip.x - 22 * scale, y: hip.y - 22 * scale, width: 44 * scale, height: 44 * scale))

        // Neck + head (completely solid, zero overlap cutouts)
        fillCapsule(in: ctx, from: neckBase, to: head, r1: 12 * scale, r2: 12 * scale)
        ctx.fillEllipse(in: CGRect(
            x: head.x - headRadius,
            y: head.y - headRadius,
            width: headRadius * 2,
            height: headRadius * 2
        ))

        // Back leg (thigh + calf + blade foot)
        fillCapsule(in: ctx, from: hip, to: backKnee, r1: 21 * scale, r2: 15 * scale)
        fillCapsule(in: ctx, from: backKnee, to: backFoot, r1: 14 * scale, r2: 9.5 * scale)
        fillCapsule(in: ctx, from: backFoot, to: backToe, r1: 9.5 * scale, r2: 5.5 * scale)

        // Front leg (thigh + calf + dynamic foot)
        fillCapsule(in: ctx, from: hip, to: frontKnee, r1: 22 * scale, r2: 16 * scale)
        fillCapsule(in: ctx, from: frontKnee, to: frontFoot, r1: 15 * scale, r2: 10.5 * scale)
        fillCapsule(in: ctx, from: frontFoot, to: frontToe, r1: 10 * scale, r2: 5.5 * scale)

        // Trailing arm
        fillCapsule(in: ctx, from: shoulder, to: backElbow, r1: 14.5 * scale, r2: 11 * scale)
        fillCapsule(in: ctx, from: backElbow, to: backHand, r1: 11 * scale, r2: 7.5 * scale)

        // Forward reaching arm
        fillCapsule(in: ctx, from: shoulder, to: frontElbow, r1: 15 * scale, r2: 11.5 * scale)
        fillCapsule(in: ctx, from: frontElbow, to: frontHand, r1: 11.5 * scale, r2: 8.5 * scale)
    }

    func scarfPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: scarfTop.0)
        path.addQuadCurve(to: scarfTop.2, control: scarfTop.1)
        path.addQuadCurve(to: scarfBottom.0, control: scarfBottom.1)
        path.closeSubpath()
        return path
    }
}

func makeSilhouetteMask(size: Int, draw: (CGContext) -> Void) -> CGImage? {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let mctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    mctx.setAllowsAntialiasing(true)
    mctx.setShouldAntialias(true)
    draw(mctx)
    return mctx.makeImage()
}

func drawTintedMask(
    in ctx: CGContext,
    mask: CGImage,
    rect: CGRect,
    color: CGColor,
    shadowColor: CGColor? = nil,
    shadowBlur: CGFloat = 0,
    shadowOffset: CGSize = .zero
) {
    ctx.saveGState()
    if let sc = shadowColor {
        ctx.setShadow(offset: shadowOffset, blur: shadowBlur, color: sc)
    }
    ctx.clip(to: rect, mask: mask)
    ctx.setFillColor(color)
    ctx.fill(rect)
    ctx.restoreGState()
}

// MARK: - Scene Drawing

func drawSky(in ctx: CGContext, size: CGFloat, rng: inout SeededGenerator) {
    let full = CGRect(x: 0, y: 0, width: size, height: size)

    // Verge Cyber palette: deep indigo -> midnight plum -> violet dusk gradient
    drawLinearGradient(
        in: ctx,
        rect: full,
        colors: [
            rgba(0x09061B),
            rgba(0x13082B),
            rgba(0x281349),
            rgba(0x3B175A)
        ],
        locations: [0.0, 0.44, 0.78, 1.0],
        start: CGPoint(x: size * 0.5, y: size),
        end: CGPoint(x: size * 0.5, y: 0)
    )

    // Subtle crisp atmospheric stars in upper sky
    ctx.saveGState()
    for i in 0..<38 {
        let sx = rng.range(54, size - 54)
        let sy = rng.range(size * 0.56, size - 52)
        let r = rng.range(1.2, 2.7)
        let alpha = rng.range(0.24, 0.75)
        let color: CGColor
        if i % 6 == 0 {
            color = rgba(0x5EFBFF, alpha)
        } else if i % 8 == 0 {
            color = rgba(0xFF7FD0, alpha * 0.85)
        } else {
            color = rgba(0xEAE6FF, alpha)
        }
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2))
    }
    ctx.restoreGState()

    // Large glowing magenta horizon halo behind the skyline & runner
    drawRadialGlow(
        in: ctx,
        center: CGPoint(x: 530, y: 525),
        radius: 520,
        colors: [
            rgba(0xFF2EA6, 0.58),
            rgba(0x9E2188, 0.34),
            rgba(0x4C1D6F, 0.14),
            rgba(0x281349, 0.0)
        ],
        locations: [0.0, 0.36, 0.70, 1.0]
    )

    // Secondary cyan horizon glow rising up through the leap chasm
    drawRadialGlow(
        in: ctx,
        center: CGPoint(x: 500, y: 245),
        radius: 420,
        colors: [
            rgba(0x00F5FF, 0.54),
            rgba(0x00B8D9, 0.24),
            rgba(0x00F5FF, 0.0)
        ],
        locations: [0.0, 0.45, 1.0]
    )

    // Iconic geometric dusk/cyber sun disc centered behind the leaping silhouette
    let discCenter = CGPoint(x: 520, y: 545)
    let discRadius: CGFloat = 256

    ctx.saveGState()
    let discPath = CGMutablePath()
    discPath.addEllipse(in: CGRect(
        x: discCenter.x - discRadius,
        y: discCenter.y - discRadius,
        width: discRadius * 2,
        height: discRadius * 2
    ))
    ctx.addPath(discPath)
    ctx.clip()

    drawLinearGradient(
        in: ctx,
        rect: CGRect(
            x: discCenter.x - discRadius,
            y: discCenter.y - discRadius,
            width: discRadius * 2,
            height: discRadius * 2
        ),
        colors: [
            rgba(0xFFE6FA, 0.96),
            rgba(0xFF69BD, 0.92),
            rgba(0xFF2EA6, 0.86),
            rgba(0x5AE6FA, 0.72),
            rgba(0x00F5FF, 0.45)
        ],
        locations: [0.0, 0.22, 0.50, 0.80, 1.0],
        start: CGPoint(x: discCenter.x, y: discCenter.y + discRadius),
        end: CGPoint(x: discCenter.x, y: discCenter.y - discRadius)
    )

    // Clean horizontal synthwave cut bands in lower third of disc
    let bandSpecs: [(yOffset: CGFloat, height: CGFloat, alpha: CGFloat)] = [
        (-86, 8, 0.30),
        (-120, 12, 0.46),
        (-160, 17, 0.62),
        (-204, 22, 0.76)
    ]
    for band in bandSpecs {
        ctx.setFillColor(rgba(0x281349, band.alpha))
        ctx.fill(CGRect(
            x: discCenter.x - discRadius,
            y: discCenter.y + band.yOffset,
            width: discRadius * 2,
            height: band.height
        ))
    }
    ctx.restoreGState()

    // Soft glowing rim on the sun disc
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 42, color: rgba(0xFF2EA6, 0.52))
    ctx.setStrokeColor(rgba(0xFFA0DE, 0.34))
    ctx.setLineWidth(3.5)
    ctx.addPath(discPath)
    ctx.strokePath()
    ctx.restoreGState()
}

struct Building {
    var x: CGFloat
    var width: CGFloat
    var height: CGFloat
    var slant: CGFloat = 0
    var antenna: CGFloat = 0
    var litChance: CGFloat = 0.26
    var cyanBias: CGFloat = 0.65
}

func drawBuildingLayer(
    in ctx: CGContext,
    buildings: [Building],
    baseColor: CGColor,
    rimColor: CGColor?,
    rimWidth: CGFloat,
    windowAlpha: CGFloat,
    rng: inout SeededGenerator
) {
    for b in buildings {
        let topLeftY = b.height
        let topRightY = b.height + b.slant

        let path = CGMutablePath()
        path.move(to: CGPoint(x: b.x, y: 0))
        path.addLine(to: CGPoint(x: b.x, y: topLeftY))
        path.addLine(to: CGPoint(x: b.x + b.width, y: topRightY))
        path.addLine(to: CGPoint(x: b.x + b.width, y: 0))
        path.closeSubpath()

        ctx.saveGState()
        ctx.setFillColor(baseColor)
        ctx.addPath(path)
        ctx.fillPath()

        if b.antenna > 0 {
            let ax = b.x + b.width * 0.5
            let ay = max(topLeftY, topRightY) - abs(b.slant) * 0.5
            ctx.fill(CGRect(x: ax - 3, y: ay, width: 6, height: b.antenna))
            ctx.setShadow(offset: .zero, blur: 10, color: rgba(0xFF2EA6, 0.9))
            ctx.setFillColor(rgba(0xFF8FD4, 0.96))
            ctx.fillEllipse(in: CGRect(x: ax - 4.5, y: ay + b.antenna - 4.5, width: 9, height: 9))
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
        }

        if let rim = rimColor {
            ctx.setStrokeColor(rim)
            ctx.setLineWidth(rimWidth)
            ctx.move(to: CGPoint(x: b.x, y: topLeftY))
            ctx.addLine(to: CGPoint(x: b.x + b.width, y: topRightY))
            ctx.strokePath()
        }

        ctx.addPath(path)
        ctx.clip()

        let padX: CGFloat = 14
        let cellW: CGFloat = 13
        let cellH: CGFloat = 9
        let gapX: CGFloat = 11
        let gapY: CGFloat = 14

        var y: CGFloat = 48
        let maxY = min(topLeftY, topRightY) - 24
        while y < maxY {
            var x = b.x + padX
            while x + cellW < b.x + b.width - padX {
                if rng.unit() < b.litChance {
                    let pick = rng.unit()
                    let alpha = windowAlpha * rng.range(0.55, 1.0)
                    if pick < b.cyanBias {
                        ctx.setFillColor(rgba(0x00F5FF, alpha))
                    } else if pick < b.cyanBias + 0.22 {
                        ctx.setFillColor(rgba(0x7FF9FF, alpha * 0.85))
                    } else {
                        ctx.setFillColor(rgba(0xFF2EA6, alpha * 0.85))
                    }
                    ctx.fill(CGRect(x: x, y: y, width: cellW, height: cellH))
                }
                x += cellW + gapX
            }
            y += cellH + gapY
        }

        ctx.restoreGState()
    }
}

func drawSkyline(in ctx: CGContext, size: CGFloat, rng: inout SeededGenerator) {
    // Far hazy geometric towers framing the glowing sun disc
    let farBuildings: [Building] = [
        Building(x: -10, width: 145, height: 615, slant: 18, antenna: 0, litChance: 0.22, cyanBias: 0.55),
        Building(x: 120, width: 122, height: 735, slant: -12, antenna: 62, litChance: 0.18, cyanBias: 0.6),
        Building(x: 228, width: 92, height: 520, slant: 0, antenna: 0, litChance: 0.16, cyanBias: 0.55),
        Building(x: 706, width: 112, height: 575, slant: 14, antenna: 48, litChance: 0.22, cyanBias: 0.55),
        Building(x: 806, width: 118, height: 765, slant: -16, antenna: 72, litChance: 0.24, cyanBias: 0.5),
        Building(x: 912, width: 132, height: 645, slant: 10, antenna: 0, litChance: 0.22, cyanBias: 0.6)
    ]
    drawBuildingLayer(
        in: ctx,
        buildings: farBuildings,
        baseColor: rgba(0x221444, 0.86),
        rimColor: rgba(0xFF5FB8, 0.28),
        rimWidth: 2.0,
        windowAlpha: 0.28,
        rng: &rng
    )

    // Midground skyline silhouettes keeping a wide dramatic central chasm open
    let midBuildings: [Building] = [
        Building(x: -16, width: 158, height: 515, slant: 12, antenna: 0, litChance: 0.28, cyanBias: 0.68),
        Building(x: 132, width: 118, height: 428, slant: -10, antenna: 0, litChance: 0.30, cyanBias: 0.72),
        Building(x: 242, width: 88, height: 320, slant: 0, antenna: 0, litChance: 0.24, cyanBias: 0.78),
        Building(x: 696, width: 104, height: 392, slant: 12, antenna: 0, litChance: 0.28, cyanBias: 0.68),
        Building(x: 794, width: 124, height: 540, slant: -14, antenna: 0, litChance: 0.26, cyanBias: 0.62),
        Building(x: 910, width: 135, height: 472, slant: 8, antenna: 0, litChance: 0.24, cyanBias: 0.58)
    ]
    drawBuildingLayer(
        in: ctx,
        buildings: midBuildings,
        baseColor: rgba(0x161235, 0.96),
        rimColor: rgba(0x00F5FF, 0.24),
        rimWidth: 2.2,
        windowAlpha: 0.42,
        rng: &rng
    )

    // Atmospheric cyan/indigo horizon haze rising from below the chasm
    drawLinearGradient(
        in: ctx,
        rect: CGRect(x: 0, y: 0, width: size, height: 320),
        colors: [
            rgba(0x4C1D6F, 0.0),
            rgba(0x00F5FF, 0.16),
            rgba(0x09061B, 0.68)
        ],
        locations: [0.0, 0.50, 1.0],
        start: CGPoint(x: size * 0.5, y: 320),
        end: CGPoint(x: size * 0.5, y: 0)
    )
}

func drawForegroundRooftops(in ctx: CGContext, size: CGFloat) {
    // Left foreground launch rooftop (bold angled wedge rising toward jump edge)
    let leftTopStart = CGPoint(x: -20, y: 214)
    let leftTopEdge = CGPoint(x: 388, y: 348)
    let leftBottomCorner = CGPoint(x: 356, y: -20)

    let leftRoof = CGMutablePath()
    leftRoof.move(to: CGPoint(x: -20, y: -20))
    leftRoof.addLine(to: leftTopStart)
    leftRoof.addLine(to: leftTopEdge)
    leftRoof.addLine(to: leftBottomCorner)
    leftRoof.closeSubpath()

    ctx.saveGState()
    ctx.setFillColor(rgba(0x0E0D22))
    ctx.addPath(leftRoof)
    ctx.fillPath()

    ctx.addPath(leftRoof)
    ctx.clip()
    drawLinearGradient(
        in: ctx,
        rect: CGRect(x: 0, y: 0, width: 410, height: 365),
        colors: [
            rgba(0x1D1A42, 0.90),
            rgba(0x0E0D22, 0.98),
            rgba(0x060512, 1.0)
        ],
        locations: [0.0, 0.44, 1.0],
        start: CGPoint(x: 190, y: 346),
        end: CGPoint(x: 190, y: 0)
    )

    // Cyan bounce light washing onto the upper facade under the jump-edge strip
    drawLinearGradient(
        in: ctx,
        rect: CGRect(x: 0, y: 170, width: 420, height: 200),
        colors: [
            rgba(0x00F5FF, 0.36),
            rgba(0x00F5FF, 0.0)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: 360, y: 348),
        end: CGPoint(x: 245, y: 205)
    )

    // Minimal geometric facade vents / lit bars
    ctx.setFillColor(rgba(0x00F5FF, 0.16))
    for i in 0..<4 {
        let bx = 54 + CGFloat(i) * 72
        let by = 92 + CGFloat(i) * 24
        ctx.fill(CGRect(x: bx, y: by, width: 32, height: 10))
        ctx.fill(CGRect(x: bx, y: by - 40, width: 32, height: 10))
    }
    ctx.restoreGState()

    // Right foreground landing rooftop across the chasm
    let rightTopEdge = CGPoint(x: 682, y: 274)
    let rightTopEnd = CGPoint(x: size + 20, y: 162)
    let rightBottomLeft = CGPoint(x: 716, y: -20)

    let rightRoof = CGMutablePath()
    rightRoof.move(to: rightBottomLeft)
    rightRoof.addLine(to: rightTopEdge)
    rightRoof.addLine(to: rightTopEnd)
    rightRoof.addLine(to: CGPoint(x: size + 20, y: -20))
    rightRoof.closeSubpath()

    ctx.saveGState()
    ctx.setFillColor(rgba(0x0A091A))
    ctx.addPath(rightRoof)
    ctx.fillPath()

    ctx.addPath(rightRoof)
    ctx.clip()
    drawLinearGradient(
        in: ctx,
        rect: CGRect(x: 670, y: 0, width: 370, height: 295),
        colors: [
            rgba(0x36144C, 0.78),
            rgba(0x0A091B, 0.99)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: 730, y: 270),
        end: CGPoint(x: 855, y: 35)
    )
    // Subtle magenta bounce sheen along landing rooftop top lip
    drawLinearGradient(
        in: ctx,
        rect: CGRect(x: 660, y: 110, width: 380, height: 185),
        colors: [
            rgba(0xFF2EA6, 0.28),
            rgba(0xFF2EA6, 0.0)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: 720, y: 272),
        end: CGPoint(x: 790, y: 165)
    )
    ctx.restoreGState()

    // Glowing magenta rim strip along the landing rooftop
    let landingStrip = CGMutablePath()
    landingStrip.move(to: rightTopEdge)
    landingStrip.addLine(to: rightTopEnd)
    strokeGlow(
        in: ctx,
        path: landingStrip,
        outerColor: rgba(0xFF2EA6, 0.74),
        midColor: rgba(0xFF6BC6, 0.88),
        coreColor: rgba(0xFFE6F6, 0.96),
        outerWidth: 16,
        midWidth: 7.5,
        coreWidth: 3.2,
        outerBlur: 24,
        midBlur: 8
    )

    // Subtle aligned vertical edge highlight down the launch rooftop drop-off
    let dropEnd = lerp(leftTopEdge, leftBottomCorner, 0.34)
    let dropEdge = CGMutablePath()
    dropEdge.move(to: leftTopEdge)
    dropEdge.addLine(to: dropEnd)
    strokeGlow(
        in: ctx,
        path: dropEdge,
        outerColor: rgba(0x00F5FF, 0.44),
        midColor: rgba(0x5EFBFF, 0.62),
        coreColor: rgba(0xDCFFFF, 0.78),
        outerWidth: 9,
        midWidth: 4.5,
        coreWidth: 2.0,
        outerBlur: 14,
        midBlur: 5
    )

    // Iconic bright glowing cyan jump-edge strip along the launch rooftop
    let jumpStrip = CGMutablePath()
    jumpStrip.move(to: leftTopStart)
    jumpStrip.addLine(to: leftTopEdge)
    strokeGlow(
        in: ctx,
        path: jumpStrip,
        outerColor: rgba(0x00F5FF, 0.88),
        midColor: rgba(0x5EFBFF, 0.96),
        coreColor: rgba(0xFFFFFF, 1.0),
        outerWidth: 28,
        midWidth: 12,
        coreWidth: 5.5,
        outerBlur: 36,
        midBlur: 12
    )
}

func drawMotionTrailsAndAfterimages(in ctx: CGContext, size: Int) {
    let fSize = CGFloat(size)
    let fullRect = CGRect(x: 0, y: 0, width: fSize, height: fSize)

    // Soft sweeping tapered neon motion ribbons flowing cleanly behind the leaping runner
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 24, color: rgba(0x00F5FF, 0.65))
    ctx.setFillColor(rgba(0x00F5FF, 0.36))
    fillTaperedArc(
        in: ctx,
        start: CGPoint(x: 494, y: 548),
        control: CGPoint(x: 348, y: 452),
        end: CGPoint(x: 196, y: 318),
        startWidth: 44,
        endWidth: 2
    )

    ctx.setShadow(offset: .zero, blur: 18, color: rgba(0xFF2EA6, 0.65))
    ctx.setFillColor(rgba(0xFF2EA6, 0.34))
    fillTaperedArc(
        in: ctx,
        start: CGPoint(x: 548, y: 632),
        control: CGPoint(x: 382, y: 574),
        end: CGPoint(x: 204, y: 456),
        startWidth: 26,
        endWidth: 2
    )

    ctx.setShadow(offset: .zero, blur: 14, color: rgba(0x5EFBFF, 0.72))
    ctx.setFillColor(rgba(0x7FF9FF, 0.44))
    fillTaperedArc(
        in: ctx,
        start: CGPoint(x: 536, y: 432),
        control: CGPoint(x: 416, y: 392),
        end: CGPoint(x: 292, y: 334),
        startWidth: 16,
        endWidth: 1.5
    )
    ctx.restoreGState()

    // Two sleek seamless afterimage ghosts echoing Verge's Surge Dash trail
    let ghosts: [(offset: CGPoint, scale: CGFloat, color: CGColor)] = [
        (CGPoint(x: -118, y: -90), 0.90, rgba(0xFF2EA6, 0.16)),
        (CGPoint(x: -58, y: -44), 0.96, rgba(0x00F5FF, 0.24))
    ]
    for g in ghosts {
        let pose = RunnerPose.heroPose(offset: g.offset, scale: g.scale)
        if let mask = makeSilhouetteMask(size: size, draw: { pose.drawBodyMask(in: $0, scale: g.scale) }) {
            drawTintedMask(in: ctx, mask: mask, rect: fullRect, color: g.color)
        }
    }

    // Small glowing cyan launch sparks (tiny crisp diamonds kicked off behind back foot)
    let sparks: [(CGPoint, CGFloat, CGFloat)] = [
        (CGPoint(x: 342, y: 388), 5.0, 0.92),
        (CGPoint(x: 302, y: 368), 4.0, 0.78),
        (CGPoint(x: 398, y: 382), 3.6, 0.70),
        (CGPoint(x: 266, y: 346), 3.0, 0.58)
    ]
    ctx.saveGState()
    for (p, r, alpha) in sparks {
        ctx.setShadow(offset: .zero, blur: 10, color: rgba(0x00F5FF, alpha))
        ctx.setFillColor(rgba(0xDCFFFF, alpha))
        let diamond = CGMutablePath()
        diamond.move(to: CGPoint(x: p.x, y: p.y + r))
        diamond.addLine(to: CGPoint(x: p.x + r * 0.75, y: p.y))
        diamond.addLine(to: CGPoint(x: p.x, y: p.y - r))
        diamond.addLine(to: CGPoint(x: p.x - r * 0.75, y: p.y))
        diamond.closeSubpath()
        ctx.addPath(diamond)
        ctx.fillPath()
    }
    ctx.restoreGState()
}

func drawHeroRunner(in ctx: CGContext, size: Int) {
    let fSize = CGFloat(size)
    let fullRect = CGRect(x: 0, y: 0, width: fSize, height: fSize)
    let scale: CGFloat = 1.04
    let pose = RunnerPose.heroPose(offset: CGPoint(x: 16, y: 12), scale: scale)

    // Glowing cyan scarf streaming behind the runner's neck
    let scarf = pose.scarfPath()
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 24, color: rgba(0x00F5FF, 0.85))
    ctx.setFillColor(rgba(0x00F5FF, 0.96))
    ctx.addPath(scarf)
    ctx.fillPath()

    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setStrokeColor(rgba(0xFFFFFF, 0.72))
    ctx.setLineWidth(2.4)
    ctx.setLineJoin(.round)
    ctx.addPath(scarf)
    ctx.strokePath()
    ctx.restoreGState()

    // Seamless unified runner silhouette mask (zero overlapping joint holes!)
    guard let mask = makeSilhouetteMask(size: size, draw: { pose.drawBodyMask(in: $0, scale: scale) }) else {
        return
    }

    // Crisp neon cyan rim glow hugging ONLY the exterior perimeter of the silhouette
    drawTintedMask(
        in: ctx,
        mask: mask,
        rect: fullRect,
        color: rgba(0x00F5FF, 0.92),
        shadowColor: rgba(0x00F5FF, 0.80),
        shadowBlur: 18
    )

    // Slight offset thin cyan inner edge highlight for sharp comic/cyber separation
    drawTintedMask(
        in: ctx,
        mask: mask,
        rect: fullRect.offsetBy(dx: -3.0, dy: 3.0),
        color: rgba(0x7FF9FF, 0.88)
    )
    drawTintedMask(
        in: ctx,
        mask: mask,
        rect: fullRect.offsetBy(dx: 2.8, dy: -2.6),
        color: rgba(0xFF2EA6, 0.55)
    )

    // Razor-crisp dark core silhouette fill on top
    drawTintedMask(
        in: ctx,
        mask: mask,
        rect: fullRect,
        color: rgba(0x060512, 1.0)
    )

    // Iconic glowing cyber visor glint across the runner's face
    ctx.saveGState()
    let head = pose.head
    let r = pose.headRadius
    let visor = CGMutablePath()
    visor.move(to: CGPoint(x: head.x + r * 0.24, y: head.y + r * 0.28))
    visor.addLine(to: CGPoint(x: head.x + r * 0.98, y: head.y + r * 0.14))
    visor.addLine(to: CGPoint(x: head.x + r * 0.88, y: head.y - r * 0.16))
    visor.addLine(to: CGPoint(x: head.x + r * 0.20, y: head.y - r * 0.02))
    visor.closeSubpath()
    ctx.setShadow(offset: .zero, blur: 12, color: rgba(0x00F5FF, 1.0))
    ctx.setFillColor(rgba(0xC8FFFF, 1.0))
    ctx.addPath(visor)
    ctx.fillPath()
    ctx.restoreGState()
}

func drawVignette(in ctx: CGContext, size: CGFloat) {
    drawRadialGlow(
        in: ctx,
        center: CGPoint(x: size * 0.5, y: size * 0.5),
        radius: size * 0.72,
        colors: [
            rgba(0x09061B, 0.0),
            rgba(0x09061B, 0.0),
            rgba(0x050311, 0.42)
        ],
        locations: [0.0, 0.62, 1.0]
    )
}

// MARK: - 24-bit RGB PNG Export (Zero Alpha Channel)

func makeOpaqueRGBImage(from ctx: CGContext, width: Int, height: Int) -> CGImage? {
    guard let srcData = ctx.data else { return nil }
    let srcBytes = srcData.assumingMemoryBound(to: UInt8.self)
    let srcBytesPerRow = ctx.bytesPerRow

    let dstBytesPerPixel = 3
    let dstBytesPerRow = width * dstBytesPerPixel
    var rgbBuffer = Data(count: dstBytesPerRow * height)

    rgbBuffer.withUnsafeMutableBytes { rawDst in
        guard let dst = rawDst.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
        for y in 0..<height {
            let srcRow = srcBytes.advanced(by: y * srcBytesPerRow)
            let dstRow = dst.advanced(by: y * dstBytesPerRow)
            for x in 0..<width {
                let s = x * 4
                let d = x * 3
                dstRow[d] = srcRow[s]         // R
                dstRow[d + 1] = srcRow[s + 1] // G
                dstRow[d + 2] = srcRow[s + 2] // B
            }
        }
    }

    guard let provider = CGDataProvider(data: rgbBuffer as CFData),
          let space = CGColorSpace(name: CGColorSpace.sRGB) else {
        return nil
    }

    return CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 24,
        bytesPerRow: dstBytesPerRow,
        space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
    )
}

func savePNG(_ image: CGImage, to url: URL) throws {
    let dir = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw NSError(domain: "GenerateIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG destination"])
    }

    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "GenerateIcon", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG"])
    }
}

// MARK: - Main

let size = 1024
let fSize = CGFloat(size)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else {
    fputs("error: failed to create CGContext\n", stderr)
    exit(1)
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

var rng = SeededGenerator(seed: 0x5645524745) // "VERGE"

drawSky(in: ctx, size: fSize, rng: &rng)
drawSkyline(in: ctx, size: fSize, rng: &rng)
drawForegroundRooftops(in: ctx, size: fSize)
drawMotionTrailsAndAfterimages(in: ctx, size: size)
drawHeroRunner(in: ctx, size: size)
drawVignette(in: ctx, size: fSize)

guard let rgbImage = makeOpaqueRGBImage(from: ctx, width: size, height: size) else {
    fputs("error: failed to create opaque RGB CGImage\n", stderr)
    exit(1)
}

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let repoRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let outputURL = repoRoot.appendingPathComponent("Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")

do {
    try savePNG(rgbImage, to: outputURL)
    print("Generated \(outputURL.path) (\(size)x\(size) RGB, no alpha)")
} catch {
    fputs("error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
