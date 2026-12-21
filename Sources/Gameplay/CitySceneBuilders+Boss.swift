import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Boss Chunk Dressing

/// City-specific landmark, skyline, and roof-prop dressing for the computer-throwing
/// boss chunk. Presentation only: no solid rects, no collision, fully deterministic
/// for a given `seed`.
extension CitySceneBuilders {
    /// Dressing entry point used by `BossVisualBuilders.buildBossEncounter`.
    /// Collects sprites that follow `ThemePalette.buildingTint` into `tintable`.
    public static func buildBossDressing(
        frame: CGRect,
        city: GameCity,
        theme: ThemePalette,
        seed: Int,
        tintable: inout [SKSpriteNode]
    ) -> SKNode {
        let style = city.bossStyle
        let root = SKNode()
        root.name = BossVisualBuilders.NodeName.dressing
        var rng = BossVisualRNG(seed: BossCityStyles.placementSeed(
            runSeed: UInt64(bitPattern: Int64(seed)),
            chunkIndex: 0,
            city: city,
            salt: 0x4452_4553
        ))

        let skyline = buildBossSkyline(frame: frame, style: style, theme: theme, rng: &rng, tintable: &tintable)
        skyline.zPosition = 0
        root.addChild(skyline)

        let landmark = buildBossLandmark(style: style, theme: theme, rng: &rng)
        landmark.name = BossVisualBuilders.NodeName.landmark
        // Landmark sits behind the boss, offset toward the trailing edge so the silhouette stays readable.
        let landmarkSide: CGFloat = rng.bool(chance: 0.5) ? -1 : 1
        landmark.position = CGPoint(x: frame.midX + landmarkSide * frame.width * 0.32, y: frame.maxY)
        landmark.zPosition = 0.2
        root.addChild(landmark)

        let prop = buildBossRoofProp(style: style, theme: theme, rng: &rng)
        prop.name = BossVisualBuilders.NodeName.roofProp
        prop.position = CGPoint(x: frame.midX - landmarkSide * frame.width * 0.36, y: frame.maxY)
        prop.zPosition = 0.4
        root.addChild(prop)

        // Ambient haze band hugging the roof line, coloured by the city effect palette.
        let haze = SKSpriteNode(
            color: BossVisualBuilders.effectColor(style.effects.ambientParticle, theme: theme, alpha: 0.10),
            size: CGSize(width: frame.width, height: 26)
        )
        haze.position = CGPoint(x: frame.midX, y: frame.maxY + 13)
        haze.zPosition = 0.6
        haze.blendMode = .add
        root.addChild(haze)
        haze.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.55, duration: 1.6),
            SKAction.fadeAlpha(to: 1.0, duration: 1.6)
        ])))

        return root
    }

    /// Convenience overload without tint tracking.
    public static func buildBossDressing(frame: CGRect, city: GameCity, theme: ThemePalette, seed: Int) -> SKNode {
        var ignored: [SKSpriteNode] = []
        return buildBossDressing(frame: frame, city: city, theme: theme, seed: seed, tintable: &ignored)
    }

    // MARK: Skyline

    /// Deterministic skyline strip spanning the chunk width, tiled at the city's tile width.
    static func buildBossSkyline(
        frame: CGRect,
        style: BossCityStyle,
        theme: ThemePalette,
        rng: inout BossVisualRNG,
        tintable: inout [SKSpriteNode]
    ) -> SKNode {
        let node = SKNode()
        node.name = BossVisualBuilders.NodeName.skyline
        let tile = CGFloat(style.dressing.skylineTileWidth)
        let base = blendBossTint(BossArtGenerator.uiColor(style.dressing.skyline), theme: theme, factor: 0.35)
        let lit = BossVisualBuilders.effectColor(style.dressing.landmarkLight, theme: theme, alpha: 0.85)

        var blocks: [CGRect] = []
        var windows: [CGRect] = []
        var signature: UInt64 = 14_695_981_039_346_656_037

        var x = frame.minX
        while x < frame.maxX {
            let w = min(tile, frame.maxX - x)
            var bx = x
            while bx < x + w - 4 {
                let bw = min(rng.cgFloat(in: 14...30), x + w - bx)
                let bh = rng.cgFloat(in: 28...74)
                blocks.append(CGRect(x: bx - frame.minX, y: 0, width: bw, height: bh))
                signature = (signature ^ UInt64((bw * 100).rounded())) &* 1_099_511_628_211
                signature = (signature ^ UInt64((bh * 100).rounded())) &* 1_099_511_628_211

                // Lit windows, deterministic per block.
                var wy = frame.maxY + 6
                while wy < frame.maxY + bh - 6 {
                    var wx = bx + 3
                    while wx < bx + bw - 4 {
                        if rng.bool(chance: 0.35) {
                            windows.append(CGRect(x: wx - frame.minX, y: wy - frame.maxY + 2, width: 3, height: 3))
                        }
                        wx += 6
                    }
                    wy += 8
                }

                bx += bw + rng.cgFloat(in: 2...6)
            }
            x += tile
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: frame.width, height: 96), format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: 0, y: 96)
            context.scaleBy(x: 1, y: -1)
            context.setFillColor(base.cgColor)
            context.fill(blocks)
            context.setFillColor(lit.cgColor)
            context.fill(windows)
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        let skyline = SKSpriteNode(texture: texture, size: image.size)
        skyline.name = "boss.skyline.image.\(signature)"
        skyline.anchorPoint = CGPoint(x: 0, y: 0)
        skyline.position = CGPoint(x: frame.minX, y: frame.maxY - 2)
        node.addChild(skyline)
        tintable.append(skyline)
        return node
    }

    private static func addSkylineRoofDetail(style: BossCityStyle, x: CGFloat, topY: CGFloat, theme: ThemePalette, to node: SKNode) {
        let fill = blendBossTint(BossArtGenerator.uiColor(style.dressing.landmarkFill), theme: theme, factor: 0.25)
        switch style.dressing.landmark {
        case .artDecoSpire, .latticeTower, .pearlTower:
            addBossRect(CGRect(x: x - 1, y: topY, width: 2, height: 14), color: fill, z: 0.1, to: node)
            addBossRect(CGRect(x: x - 1.5, y: topY + 14, width: 3, height: 3), color: BossVisualBuilders.effectColor(style.effects.telegraph, theme: theme, alpha: 0.9), z: 0.1, to: node)
        case .clockTower, .drumTower, .basilicaSpires, .templeSpire:
            addBossRect(CGRect(x: x - 5, y: topY, width: 10, height: 5), color: fill, z: 0.1, to: node)
            addBossRect(CGRect(x: x - 2, y: topY + 5, width: 4, height: 4), color: fill, z: 0.1, to: node)
        case .hillsideSign, .suspensionBridge:
            addBossRect(CGRect(x: x - 6, y: topY, width: 12, height: 3), color: fill, z: 0.1, to: node)
        }
    }

    // MARK: Landmarks

    /// Landmark silhouette anchored with its base at local `(0, 0)`.
    static func buildBossLandmark(style: BossCityStyle, theme: ThemePalette, rng: inout BossVisualRNG) -> SKNode {
        let node = SKNode()
        let fill = blendBossTint(BossArtGenerator.uiColor(style.dressing.landmarkFill), theme: theme, factor: 0.28)
        let light = BossVisualBuilders.effectColor(style.dressing.landmarkLight, theme: theme, alpha: 0.95)
        let wobble = rng.cgFloat(in: -2...2)

        switch style.dressing.landmark {
        case .artDecoSpire:
            addBossRect(CGRect(x: -14, y: 0, width: 28, height: 70), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -10, y: 70, width: 20, height: 16), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -6, y: 86, width: 12, height: 12), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -1, y: 98, width: 2, height: 22 + wobble), color: fill, z: 0, to: node)
            for row in 0..<6 {
                addBossRect(CGRect(x: -8, y: CGFloat(10 + row * 10), width: 3, height: 5), color: light, z: 0.05, to: node)
                addBossRect(CGRect(x: 5, y: CGFloat(10 + row * 10), width: 3, height: 5), color: light, z: 0.05, to: node)
            }
        case .hillsideSign:
            addBossPath(hillPath(width: 120, height: 40 + wobble), fill: fill, z: 0, to: node)
            let letters = "VERGE"
            for (i, _) in letters.enumerated() {
                addBossRect(CGRect(x: CGFloat(-30 + i * 13), y: 30 + CGFloat(i) * 1.5, width: 9, height: 14), color: light, z: 0.05, to: node)
            }
        case .suspensionBridge:
            addBossRect(CGRect(x: -70, y: 22, width: 140, height: 4), color: fill, z: 0, to: node)
            for tx in [CGFloat(-40), CGFloat(40)] {
                addBossRect(CGRect(x: tx - 3, y: 0, width: 6, height: 64), color: fill, z: 0.02, to: node)
                addBossRect(CGRect(x: tx - 5, y: 44, width: 10, height: 3), color: fill, z: 0.03, to: node)
                addBossRect(CGRect(x: tx - 5, y: 56, width: 10, height: 3), color: fill, z: 0.03, to: node)
            }
            let cable = CGMutablePath()
            cable.move(to: CGPoint(x: -70, y: 30))
            cable.addQuadCurve(to: CGPoint(x: -40, y: 62), control: CGPoint(x: -56, y: 34))
            cable.addQuadCurve(to: CGPoint(x: 40, y: 62), control: CGPoint(x: 0, y: 30))
            cable.addQuadCurve(to: CGPoint(x: 70, y: 30), control: CGPoint(x: 56, y: 34))
            let cableNode = SKShapeNode(path: cable)
            cableNode.strokeColor = fill
            cableNode.lineWidth = 1.5
            cableNode.zPosition = 0.01
            node.addChild(cableNode)
            for sx in stride(from: CGFloat(-64), through: 64, by: 8) {
                let t = abs(sx) / 70
                let h = 26 + (1 - t) * 4
                addBossRect(CGRect(x: sx, y: h, width: 1, height: max(2, 40 - h + 20 * (1 - abs(abs(sx) - 40) / 40))), color: fill, z: 0.01, to: node)
            }
        case .latticeTower:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -18, y: 0))
            path.addLine(to: CGPoint(x: -6, y: 60))
            path.addLine(to: CGPoint(x: -3, y: 60))
            path.addLine(to: CGPoint(x: -1, y: 96 + wobble))
            path.addLine(to: CGPoint(x: 1, y: 96 + wobble))
            path.addLine(to: CGPoint(x: 3, y: 60))
            path.addLine(to: CGPoint(x: 6, y: 60))
            path.addLine(to: CGPoint(x: 18, y: 0))
            path.closeSubpath()
            addBossPath(path, fill: fill, z: 0, to: node)
            addBossRect(CGRect(x: -12, y: 26, width: 24, height: 6), color: fill, z: 0.02, to: node)
            addBossRect(CGRect(x: -8, y: 48, width: 16, height: 5), color: fill, z: 0.02, to: node)
            addBossRect(CGRect(x: -2, y: 96 + wobble, width: 4, height: 4), color: light, z: 0.05, to: node)
        case .clockTower:
            addBossRect(CGRect(x: -9, y: 0, width: 18, height: 78), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -11, y: 78, width: 22, height: 6), color: fill, z: 0, to: node)
            addBossPath(trianglePath(width: 22, height: 18 + wobble, baseY: 84), fill: fill, z: 0, to: node)
            let face = SKShapeNode(circleOfRadius: 6)
            face.fillColor = light
            face.strokeColor = fill
            face.lineWidth = 1.5
            face.position = CGPoint(x: 0, y: 66)
            face.zPosition = 0.05
            node.addChild(face)
            addBossRect(CGRect(x: -0.5, y: 66, width: 1, height: 4), color: fill, z: 0.06, to: node)
            addBossRect(CGRect(x: 0, y: 65.5, width: 3, height: 1), color: fill, z: 0.06, to: node)
        case .basilicaSpires:
            addBossRect(CGRect(x: -26, y: 0, width: 52, height: 34), color: fill, z: 0, to: node)
            for (i, sx) in [CGFloat(-20), CGFloat(-7), CGFloat(7), CGFloat(20)].enumerated() {
                let h: CGFloat = (i == 1 || i == 2) ? 62 : 48
                addBossRect(CGRect(x: sx - 3, y: 34, width: 6, height: h), color: fill, z: 0.01, to: node)
                addBossPath(trianglePath(width: 8, height: 10 + wobble, baseY: 34 + h, centerX: sx), fill: fill, z: 0.01, to: node)
            }
            addBossRect(CGRect(x: -4, y: 14, width: 8, height: 12), color: light, z: 0.05, to: node)
        case .drumTower:
            addBossRect(CGRect(x: -22, y: 0, width: 44, height: 26), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -18, y: 26, width: 36, height: 20), color: fill, z: 0.01, to: node)
            addBossPath(roofPath(width: 52, height: 12, baseY: 46), fill: fill, z: 0.02, to: node)
            addBossPath(roofPath(width: 40, height: 10 + wobble, baseY: 60), fill: fill, z: 0.02, to: node)
            for i in 0..<3 {
                addBossRect(CGRect(x: CGFloat(-12 + i * 9), y: 32, width: 5, height: 8), color: light, z: 0.05, to: node)
            }
        case .pearlTower:
            addBossRect(CGRect(x: -1.5, y: 0, width: 3, height: 104 + wobble), color: fill, z: 0.02, to: node)
            for (cy, r) in [(CGFloat(22), CGFloat(13)), (CGFloat(62), CGFloat(9)), (CGFloat(90), CGFloat(4))] {
                let sphere = SKShapeNode(circleOfRadius: r)
                sphere.fillColor = fill
                sphere.strokeColor = .clear
                sphere.position = CGPoint(x: 0, y: cy)
                sphere.zPosition = 0.03
                node.addChild(sphere)
                addBossRect(CGRect(x: -r * 0.4, y: cy + r * 0.2, width: r * 0.5, height: r * 0.3), color: light, z: 0.05, to: node)
            }
            for lx in [CGFloat(-12), CGFloat(12)] {
                addBossRect(CGRect(x: lx - 1, y: 0, width: 2, height: 30), color: fill, z: 0.01, to: node)
            }
        case .templeSpire:
            addBossRect(CGRect(x: -16, y: 0, width: 32, height: 14), color: fill, z: 0, to: node)
            addBossRect(CGRect(x: -12, y: 14, width: 24, height: 12), color: fill, z: 0.01, to: node)
            addBossRect(CGRect(x: -8, y: 26, width: 16, height: 12), color: fill, z: 0.02, to: node)
            addBossPath(trianglePath(width: 14, height: 40 + wobble, baseY: 38), fill: fill, z: 0.03, to: node)
            addBossRect(CGRect(x: -1, y: 78 + wobble, width: 2, height: 8), color: light, z: 0.05, to: node)
            addBossRect(CGRect(x: -6, y: 18, width: 4, height: 6), color: light, z: 0.05, to: node)
            addBossRect(CGRect(x: 2, y: 18, width: 4, height: 6), color: light, z: 0.05, to: node)
        }
        return node
    }

    // MARK: Roof Props

    /// Rooftop prop anchored with its base at local `(0, 0)`.
    static func buildBossRoofProp(style: BossCityStyle, theme: ThemePalette, rng: inout BossVisualRNG) -> SKNode {
        let node = SKNode()
        let primary = blendBossTint(BossArtGenerator.uiColor(style.dressing.propPrimary), theme: theme, factor: 0.22)
        let secondary = blendBossTint(BossArtGenerator.uiColor(style.dressing.propSecondary), theme: theme, factor: 0.22)
        let light = BossVisualBuilders.effectColor(style.dressing.landmarkLight, theme: theme, alpha: 0.9)

        switch style.dressing.roofProp {
        case .waterTower:
            addBossRect(CGRect(x: -8, y: 0, width: 2, height: 14), color: secondary, z: 0, to: node)
            addBossRect(CGRect(x: 6, y: 0, width: 2, height: 14), color: secondary, z: 0, to: node)
            addBossRect(CGRect(x: -10, y: 14, width: 20, height: 16), color: primary, z: 0.01, to: node)
            addBossPath(trianglePath(width: 24, height: 8, baseY: 30), fill: secondary, z: 0.02, to: node)
        case .palmTree:
            addBossRect(CGRect(x: -1.5, y: 0, width: 3, height: 34), color: secondary, z: 0, to: node)
            for angle in stride(from: CGFloat(0.2), to: .pi, by: 0.5) {
                let frond = SKSpriteNode(color: primary, size: CGSize(width: 18, height: 3))
                frond.anchorPoint = CGPoint(x: 0, y: 0.5)
                frond.position = CGPoint(x: 0, y: 34)
                frond.zRotation = angle + rng.cgFloat(in: -0.05...0.05)
                frond.zPosition = 0.01
                node.addChild(frond)
                let frondL = SKSpriteNode(color: primary, size: CGSize(width: 18, height: 3))
                frondL.anchorPoint = CGPoint(x: 1, y: 0.5)
                frondL.position = CGPoint(x: 0, y: 34)
                frondL.zRotation = -angle * 0.6
                frondL.zPosition = 0.01
                node.addChild(frondL)
            }
        case .cableCarStop:
            addBossRect(CGRect(x: -1, y: 0, width: 2, height: 30), color: secondary, z: 0, to: node)
            addBossRect(CGRect(x: -9, y: 24, width: 18, height: 8), color: primary, z: 0.01, to: node)
            addBossRect(CGRect(x: -6, y: 26, width: 12, height: 4), color: light, z: 0.02, to: node)
            addBossRect(CGRect(x: -14, y: 0, width: 28, height: 2), color: secondary, z: 0.01, to: node)
        case .vendingMachine:
            addBossRect(CGRect(x: -9, y: 0, width: 18, height: 30), color: primary, z: 0, to: node)
            addBossRect(CGRect(x: -7, y: 12, width: 14, height: 15), color: light, z: 0.01, to: node)
            for row in 0..<3 {
                for col in 0..<3 {
                    addBossRect(CGRect(x: CGFloat(-6 + col * 4), y: CGFloat(14 + row * 4), width: 3, height: 3), color: row == 1 ? secondary : primary, z: 0.02, to: node)
                }
            }
            addBossRect(CGRect(x: -7, y: 3, width: 14, height: 5), color: secondary, z: 0.01, to: node)
            let glow = addBossRect(CGRect(x: -11, y: -1, width: 22, height: 33), color: light.withAlphaComponent(0.18), z: -0.01, to: node)
            glow.blendMode = .add
        case .phoneBox:
            addBossRect(CGRect(x: -8, y: 0, width: 16, height: 32), color: primary, z: 0, to: node)
            addBossRect(CGRect(x: -9, y: 32, width: 18, height: 3), color: primary, z: 0.01, to: node)
            addBossRect(CGRect(x: -6, y: 4, width: 12, height: 24), color: light, z: 0.02, to: node)
            addBossRect(CGRect(x: -0.5, y: 4, width: 1, height: 24), color: primary, z: 0.03, to: node)
            addBossRect(CGRect(x: -6, y: 16, width: 12, height: 1), color: primary, z: 0.03, to: node)
        case .mosaicBench:
            addBossRect(CGRect(x: -14, y: 6, width: 28, height: 4), color: secondary, z: 0.01, to: node)
            addBossRect(CGRect(x: -12, y: 0, width: 3, height: 6), color: primary, z: 0, to: node)
            addBossRect(CGRect(x: 9, y: 0, width: 3, height: 6), color: primary, z: 0, to: node)
            for i in 0..<7 {
                addBossRect(CGRect(x: CGFloat(-14 + i * 4), y: 10, width: 4, height: 6), color: i % 2 == 0 ? primary : secondary, z: 0.01, to: node)
            }
        case .paperLanternPole:
            addBossRect(CGRect(x: -1, y: 0, width: 2, height: 36), color: secondary, z: 0, to: node)
            addBossRect(CGRect(x: -1, y: 34, width: 16, height: 2), color: secondary, z: 0.01, to: node)
            let lantern = SKNode()
            lantern.position = CGPoint(x: 12, y: 34)
            addBossRect(CGRect(x: -0.5, y: -4, width: 1, height: 4), color: secondary, z: 0, to: lantern)
            let body = SKShapeNode(ellipseOf: CGSize(width: 12, height: 14))
            body.fillColor = primary
            body.strokeColor = secondary
            body.lineWidth = 1
            body.position = CGPoint(x: 0, y: -11)
            lantern.addChild(body)
            addBossRect(CGRect(x: -3, y: -19, width: 6, height: 2), color: secondary, z: 0.01, to: lantern)
            lantern.zPosition = 0.02
            node.addChild(lantern)
            lantern.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.rotate(toAngle: 0.08, duration: 1.1),
                SKAction.rotate(toAngle: -0.08, duration: 1.1)
            ])))
        case .neonBillboard:
            addBossRect(CGRect(x: -1.5, y: 0, width: 3, height: 18), color: secondary, z: 0, to: node)
            addBossRect(CGRect(x: -18, y: 18, width: 36, height: 20), color: primary, z: 0.01, to: node)
            let strip = addBossRect(CGRect(x: -16, y: 26, width: 32, height: 3), color: light, z: 0.02, to: node)
            strip.blendMode = .add
            addBossRect(CGRect(x: -16, y: 21, width: 20, height: 3), color: BossVisualBuilders.effectColor(style.effects.impact, theme: theme, alpha: 0.9), z: 0.02, to: node)
            strip.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.4, duration: 0.5),
                SKAction.fadeAlpha(to: 1.0, duration: 0.5)
            ])))
        case .tukTuk:
            addBossRect(CGRect(x: -14, y: 4, width: 28, height: 12), color: primary, z: 0.01, to: node)
            addBossPath(roofPath(width: 26, height: 6, baseY: 22), fill: secondary, z: 0.02, to: node)
            addBossRect(CGRect(x: -12, y: 16, width: 24, height: 6), color: light.withAlphaComponent(0.6), z: 0.015, to: node)
            for wx in [CGFloat(-9), CGFloat(9)] {
                let wheel = SKShapeNode(circleOfRadius: 4)
                wheel.fillColor = secondary
                wheel.strokeColor = .clear
                wheel.position = CGPoint(x: wx, y: 4)
                wheel.zPosition = 0.03
                node.addChild(wheel)
            }
        }
        return node
    }

    // MARK: Local Helpers

    @discardableResult
    private static func addBossRect(_ rect: CGRect, color: UIColor, z: CGFloat, to parent: SKNode) -> SKSpriteNode {
        let sprite = SKSpriteNode(color: color, size: CGSize(width: max(0.5, rect.width), height: max(0.5, rect.height)))
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        sprite.zPosition = z
        parent.addChild(sprite)
        return sprite
    }

    private static func addBossPath(_ path: CGPath, fill: UIColor, z: CGFloat, to parent: SKNode) {
        let shape = SKShapeNode(path: path)
        shape.fillColor = fill
        shape.strokeColor = .clear
        shape.lineWidth = 0
        shape.zPosition = z
        parent.addChild(shape)
    }

    private static func trianglePath(width: CGFloat, height: CGFloat, baseY: CGFloat, centerX: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: centerX - width / 2, y: baseY))
        path.addLine(to: CGPoint(x: centerX, y: baseY + height))
        path.addLine(to: CGPoint(x: centerX + width / 2, y: baseY))
        path.closeSubpath()
        return path
    }

    /// Upcurved East-Asian roof profile.
    private static func roofPath(width: CGFloat, height: CGFloat, baseY: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -width / 2 - 3, y: baseY + 2))
        path.addQuadCurve(to: CGPoint(x: 0, y: baseY + height), control: CGPoint(x: -width / 4, y: baseY))
        path.addQuadCurve(to: CGPoint(x: width / 2 + 3, y: baseY + 2), control: CGPoint(x: width / 4, y: baseY))
        path.addLine(to: CGPoint(x: width / 2, y: baseY - 2))
        path.addLine(to: CGPoint(x: -width / 2, y: baseY - 2))
        path.closeSubpath()
        return path
    }

    private static func hillPath(width: CGFloat, height: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -width / 2, y: 0))
        path.addQuadCurve(to: CGPoint(x: width / 2, y: 0), control: CGPoint(x: 0, y: height * 1.6))
        path.closeSubpath()
        return path
    }

    private static func blendBossTint(_ base: UIColor, theme: ThemePalette, factor: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        base.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        theme.buildingTint.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let f = min(1, max(0, factor * (0.5 + theme.tintStrength)))
        return UIColor(red: r1 + (r2 - r1) * f, green: g1 + (g2 - g1) * f, blue: b1 + (b2 - b1) * f, alpha: a1)
    }
}
