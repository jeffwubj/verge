import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Helpers

@MainActor
private enum PropPalette {
    static let roofSilhouette = UIColor(red: 0x4D / 255.0, green: 0x4D / 255.0, blue: 0x59 / 255.0, alpha: 1)
    static let hallInterior = UIColor(red: 0x35 / 255.0, green: 0x35 / 255.0, blue: 0x3D / 255.0, alpha: 1)
    static let billboardFace = UIColor(red: 0x86 / 255.0, green: 0x86 / 255.0, blue: 0x96 / 255.0, alpha: 1)
    static let steelDark = UIColor(red: 0x1E / 255.0, green: 0x20 / 255.0, blue: 0x28 / 255.0, alpha: 1)
    static let steelMid = UIColor(red: 0x38 / 255.0, green: 0x3C / 255.0, blue: 0x48 / 255.0, alpha: 1)
    static let aluminumDark = UIColor(red: 0x1A / 255.0, green: 0x1C / 255.0, blue: 0x22 / 255.0, alpha: 1)
    static let aluminumMid = UIColor(red: 0x4A / 255.0, green: 0x50 / 255.0, blue: 0x5A / 255.0, alpha: 1)
    static let aluminumLite = UIColor(red: 0x6A / 255.0, green: 0x70 / 255.0, blue: 0x7A / 255.0, alpha: 1)
    static let fluorescentDiffuser = UIColor(red: 0.88, green: 0.93, blue: 0.96, alpha: 0.94)

    static func makePixelSprite(
        texture: SKTexture,
        frame: CGRect,
        zPosition: CGFloat,
        theme: ThemePalette? = nil,
        tintCollector: inout [SKSpriteNode]
    ) -> SKSpriteNode {
        texture.filteringMode = .nearest
        let sprite = SKSpriteNode(texture: texture, size: frame.size)
        sprite.position = CGPoint(x: frame.midX, y: frame.midY)
        sprite.zPosition = zPosition
        if let theme {
            sprite.color = theme.buildingTint
            sprite.colorBlendFactor = theme.tintStrength
            tintCollector.append(sprite)
        }
        return sprite
    }

    static func makeTiledSprite(
        named name: String,
        frame: CGRect,
        zPosition: CGFloat,
        theme: ThemePalette? = nil,
        tintCollector: inout [SKSpriteNode]
    ) -> SKNode {
        // Use a pre-baked ~128×128 super-tile (exact multiple of base tile size) so
        // 16×16 wall/floor sheets cut child node count by ~56× with zero per-size allocs.
        let baseTex = AssetManifest.shared.superTileTexture(named: name)
        baseTex.filteringMode = .nearest
        let tileSize = baseTex.size()
        let tileW = max(1, tileSize.width)
        let tileH = max(1, tileSize.height)

        // Single-tile fast path: return the sprite directly with zero container overhead.
        if frame.width <= tileW + 0.5 && frame.height <= tileH + 0.5 {
            let cropW = min(1, frame.width / tileW)
            let cropH = min(1, frame.height / tileH)
            let tex: SKTexture
            if cropW < 0.99 || cropH < 0.99 {
                // Anchor crop to top-left in UIKit space (high Y in SpriteKit).
                let rect = CGRect(x: 0, y: 1 - cropH, width: cropW, height: cropH)
                tex = SKTexture(rect: rect, in: baseTex)
                tex.filteringMode = .nearest
            } else {
                tex = baseTex
            }
            return makePixelSprite(
                texture: tex,
                frame: frame,
                zPosition: zPosition,
                theme: theme,
                tintCollector: &tintCollector
            )
        }

        // Zero-allocation GPU tiling: reuse the single cached base SKTexture across child
        // sprites (no UIGraphicsImageRenderer, no new Metal upload per building size).
        let container = SKNode()
        container.zPosition = zPosition

        var topY = frame.maxY
        while topY > frame.minY + 0.5 {
            let h = min(tileH, topY - frame.minY)
            let normH = min(1, h / tileH)
            var leftX = frame.minX
            while leftX < frame.maxX - 0.5 {
                let w = min(tileW, frame.maxX - leftX)
                let normW = min(1, w / tileW)
                let tex: SKTexture
                if normW < 0.99 || normH < 0.99 {
                    let rect = CGRect(x: 0, y: 1 - normH, width: normW, height: normH)
                    tex = SKTexture(rect: rect, in: baseTex)
                    tex.filteringMode = .nearest
                } else {
                    tex = baseTex
                }
                let cellFrame = CGRect(x: leftX, y: topY - h, width: w, height: h)
                let sprite = makePixelSprite(
                    texture: tex,
                    frame: cellFrame,
                    zPosition: 0,
                    theme: theme,
                    tintCollector: &tintCollector
                )
                container.addChild(sprite)
                leftX += w
            }
            topY -= h
        }
        return container
    }

    static func makeHorizontalCrackedSprite(
        named name: String,
        frame: CGRect,
        zPosition: CGFloat,
        theme: ThemePalette,
        tintCollector: inout [SKSpriteNode]
    ) -> SKNode {
        let frames = AssetManifest.shared.sliceHorizontalSheet(
            named: name,
            frameWidth: GameConfig.tileSize,
            frameHeight: GameConfig.tileSize
        )
        let container = SKNode()
        let tile = GameConfig.tileSize
        var x = frame.minX
        while x < frame.maxX - 0.5 {
            let w = min(tile, frame.maxX - x)
            var y = frame.minY
            while y < frame.maxY - 0.5 {
                let h = min(tile, frame.maxY - y)
                let chosen = frames.randomElement() ?? AssetManifest.shared.texture(named: name)
                let s = makePixelSprite(
                    texture: chosen,
                    frame: CGRect(x: x, y: y, width: w, height: h),
                    zPosition: zPosition,
                    theme: theme,
                    tintCollector: &tintCollector
                )
                container.addChild(s)
                y += tile
            }
            x += tile
        }
        return container
    }

    static func applyTint(to sprite: SKSpriteNode, theme: ThemePalette) {
        sprite.color = theme.buildingTint
        sprite.colorBlendFactor = theme.tintStrength
    }
}

// MARK: - Building Visual Builder

/// Builds pixel-accurate Canabalt building facades, cracked collapse variants,
/// rooftop silhouettes, pipes, AC units, antennas, skylights, access doors, reservoirs,
/// chainlink fences, and fire escapes in SpriteKit Y-up coordinates.
@MainActor
public enum BuildingVisualBuilder {
    public struct BuildResult {
        public let node: SKNode
        public let tintableSprites: [SKSpriteNode]
        public let decorNodes: [SKNode]
    }

    /// - Parameter frame: `frame.maxY` is the top walkable roof surface; building extends down to `frame.minY`.
    public static func buildFacade(
        frame: CGRect,
        buildingType: SequenceType,
        wallType: Int,
        windowType: Int,
        theme: ThemePalette,
        includeDecorations: Bool = true
    ) -> BuildResult {
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decorNodes: [SKNode] = []

        let tile = GameConfig.tileSize
        let wallIdx = max(1, min(4, wallType + 1))
        let winIdx = max(1, min(4, windowType + 1))
        let isCracked = (buildingType == .collapse)

        let leftWallName = isCracked ? "wall\(wallIdx)-left-cracked" : "wall\(wallIdx)-left"
        let midWallName = isCracked ? "wall\(wallIdx)-middle-cracked" : "wall\(wallIdx)-middle"
        let rightWallName = isCracked ? "wall\(wallIdx)-right-cracked" : "wall\(wallIdx)-right"
        let windowName = "window\(winIdx)"

        let topY = frame.maxY
        let bodyHeight = max(tile, frame.height - tile)
        let bodyMinY = topY - tile - bodyHeight
        let innerMinX = frame.minX + tile
        let innerWidth = max(tile, frame.width - tile * 2)

        // Left & right side walls (extending downward from just below the roof cap).
        let leftRect = CGRect(x: frame.minX, y: bodyMinY, width: tile, height: bodyHeight)
        let rightRect = CGRect(x: frame.maxX - tile, y: bodyMinY, width: tile, height: bodyHeight)

        if isCracked {
            let leftCol = PropPalette.makeHorizontalCrackedSprite(
                named: leftWallName, frame: leftRect, zPosition: 0, theme: theme, tintCollector: &tintable
            )
            let rightCol = PropPalette.makeHorizontalCrackedSprite(
                named: rightWallName, frame: rightRect, zPosition: 0, theme: theme, tintCollector: &tintable
            )
            root.addChild(leftCol)
            root.addChild(rightCol)
        } else {
            root.addChild(PropPalette.makeTiledSprite(
                named: leftWallName, frame: leftRect, zPosition: 0, theme: theme, tintCollector: &tintable
            ))
            root.addChild(PropPalette.makeTiledSprite(
                named: rightWallName, frame: rightRect, zPosition: 0, theme: theme, tintCollector: &tintable
            ))
        }

        // Top roof / floor cap row: [topY - tile, topY].
        let topRowY = topY - tile
        let leftCapRect = CGRect(x: frame.minX, y: topRowY, width: tile, height: tile)
        let midCapRect = CGRect(x: innerMinX, y: topRowY, width: innerWidth, height: tile)
        let rightCapRect = CGRect(x: frame.maxX - tile, y: topRowY, width: tile, height: tile)

        if buildingType == .hallway {
            let floorIdx = Int.random(in: 1...2)
            root.addChild(PropPalette.makePixelSprite(
                texture: AssetManifest.shared.texture(named: "floor\(floorIdx)-left"),
                frame: leftCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
            ))
            root.addChild(PropPalette.makeTiledSprite(
                named: "floor\(floorIdx)-middle",
                frame: midCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
            ))
            root.addChild(PropPalette.makePixelSprite(
                texture: AssetManifest.shared.texture(named: "floor\(floorIdx)-right"),
                frame: rightCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
            ))
        } else {
            // Note: classic Canabalt swaps roof5/roof6 indices — all 6 exist in assets.
            let roofIdx = Int.random(in: 1...6)
            if isCracked {
                root.addChild(PropPalette.makeHorizontalCrackedSprite(
                    named: "roof\(roofIdx)-left-cracked",
                    frame: leftCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
                root.addChild(PropPalette.makeHorizontalCrackedSprite(
                    named: "roof\(roofIdx)-middle-cracked",
                    frame: midCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
                root.addChild(PropPalette.makeHorizontalCrackedSprite(
                    named: "roof\(roofIdx)-right-cracked",
                    frame: rightCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
            } else {
                root.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "roof\(roofIdx)-left"),
                    frame: leftCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
                root.addChild(PropPalette.makeTiledSprite(
                    named: "roof\(roofIdx)-middle",
                    frame: midCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
                root.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "roof\(roofIdx)-right"),
                    frame: rightCapRect, zPosition: 1, theme: theme, tintCollector: &tintable
                ))
            }
        }

        // Alternating middle wall and window strips downward from roof cap.
        let rows = max(1, Int(ceil(bodyHeight / tile)))
        for row in 0..<rows {
            let rowY = topY - tile * CGFloat(row + 2)
            let rowRect = CGRect(x: innerMinX, y: rowY, width: innerWidth, height: tile)
            if row % 2 == 0 {
                if isCracked {
                    root.addChild(PropPalette.makeHorizontalCrackedSprite(
                        named: midWallName, frame: rowRect, zPosition: 0, theme: theme, tintCollector: &tintable
                    ))
                } else {
                    root.addChild(PropPalette.makeTiledSprite(
                        named: midWallName, frame: rowRect, zPosition: 0, theme: theme, tintCollector: &tintable
                    ))
                }
            } else {
                root.addChild(PropPalette.makeTiledSprite(
                    named: windowName, frame: rowRect, zPosition: 0, theme: theme, tintCollector: &tintable
                ))
            }
        }

        // Rooftop silhouettes, props, and fire escapes.
        if includeDecorations && (buildingType == .roof || buildingType == .collapse || buildingType == .bomb || buildingType == .leg) {
            let decContainer = SKNode()
            decorateRooftop(
                into: decContainer,
                baseX: frame.minX,
                baseY: topY,
                width: frame.width,
                theme: theme,
                tintCollector: &tintable
            )
            root.addChild(decContainer)
            decorNodes.append(decContainer)

            // Fire escape ladder along the right side of the building.
            if CGFloat.random(in: 0...1) < 0.5 {
                let escapeRect = CGRect(
                    x: frame.maxX,
                    y: frame.minY,
                    width: tile,
                    height: max(32, frame.height - tile)
                )
                let escapeSprite = PropPalette.makeTiledSprite(
                    named: "escape-trimmed-filled",
                    frame: escapeRect,
                    zPosition: 1,
                    theme: theme,
                    tintCollector: &tintable
                )
                root.addChild(escapeSprite)
                decorNodes.append(escapeSprite)
            }
        }

        return BuildResult(node: root, tintableSprites: tintable, decorNodes: decorNodes)
    }

    private static func decorateRooftop(
        into parent: SKNode,
        baseX: CGFloat,
        baseY: CGFloat,
        width: CGFloat,
        theme: ThemePalette,
        tintCollector: inout [SKSpriteNode]
    ) {
        let tile = GameConfig.tileSize
        let decSize = GameConfig.decSize
        let rt = CGFloat.random(in: 0...1)

        if rt < 0.22 {
            decorateSurfaceProps(into: parent, seqX: baseX, seqY: baseY, seqWidth: width, theme: theme, tintCollector: &tintCollector)
        } else if rt < 0.60, width > decSize * 8 {
            // Block rooftop penthouse silhouette extending upward from `baseY`.
            let maxIndent = max(2, Int((width / decSize) / 4))
            let indent = CGFloat(Int.random(in: 2...maxIndent))
            let rw = width / decSize - indent * 2
            let rh = CGFloat(Int.random(in: 1...3))
            if rw >= 3 {
                let bx = baseX + indent * decSize
                if rh > 2 {
                    let upper = SKSpriteNode(
                        color: PropPalette.roofSilhouette,
                        size: CGSize(width: rw * decSize, height: (rh - 1) * decSize)
                    )
                    upper.position = CGPoint(x: bx + (rw * decSize) / 2, y: baseY + decSize + ((rh - 1) * decSize) / 2)
                    upper.zPosition = -4
                    PropPalette.applyTint(to: upper, theme: theme)
                    tintCollector.append(upper)
                    parent.addChild(upper)

                    let lowerW = max(decSize, (rw - 2) * decSize)
                    let lower = SKSpriteNode(
                        color: PropPalette.roofSilhouette,
                        size: CGSize(width: lowerW, height: decSize)
                    )
                    lower.position = CGPoint(x: bx + decSize + lowerW / 2, y: baseY + decSize / 2)
                    lower.zPosition = -4
                    PropPalette.applyTint(to: lower, theme: theme)
                    tintCollector.append(lower)
                    parent.addChild(lower)
                } else {
                    let block = SKSpriteNode(
                        color: PropPalette.roofSilhouette,
                        size: CGSize(width: rw * decSize, height: rh * decSize)
                    )
                    block.position = CGPoint(x: bx + (rw * decSize) / 2, y: baseY + (rh * decSize) / 2)
                    block.zPosition = -4
                    PropPalette.applyTint(to: block, theme: theme)
                    tintCollector.append(block)
                    parent.addChild(block)
                }
                decorateSurfaceProps(
                    into: parent,
                    seqX: bx,
                    seqY: baseY + rh * decSize,
                    seqWidth: rw * decSize,
                    theme: theme,
                    tintCollector: &tintCollector
                )
            }
        } else if width > tile * 6 {
            // Sloped trapezoid silhouette extending upward from `baseY`.
            let rh: CGFloat = (width < 12 * tile) ? 1 : CGFloat(Int.random(in: 1...3))
            let trapW = max(tile * 4, width - 2 * tile)
            let trapH = tile * rh
            let bevel = min(trapH, trapW * 0.28)
            let startX = baseX + tile

            let path = CGMutablePath()
            path.move(to: CGPoint(x: startX, y: baseY))
            path.addLine(to: CGPoint(x: startX + trapW, y: baseY))
            path.addLine(to: CGPoint(x: startX + trapW - bevel, y: baseY + trapH))
            path.addLine(to: CGPoint(x: startX + bevel, y: baseY + trapH))
            path.closeSubpath()

            let shape = SKShapeNode(path: path)
            shape.fillColor = PropPalette.roofSilhouette.blended(with: theme.buildingTint, fraction: theme.tintStrength)
            shape.strokeColor = .clear
            shape.lineWidth = 0
            shape.zPosition = -4
            parent.addChild(shape)

            let innerW = trapW - bevel * 2
            if innerW > 40 {
                decorateSurfaceProps(
                    into: parent,
                    seqX: startX + bevel,
                    seqY: baseY + trapH,
                    seqWidth: innerW,
                    theme: theme,
                    tintCollector: &tintCollector
                )
            }
        }
    }

    private static func decorateSurfaceProps(
        into parent: SKNode,
        seqX: CGFloat,
        seqY: CGFloat,
        seqWidth: CGFloat,
        theme: ThemePalette,
        tintCollector: inout [SKSpriteNode]
    ) {
        let decSize = GameConfig.decSize
        let tile = GameConfig.tileSize

        // AC units (19×20)
        do {
            let spacing: CGFloat = 40
            let count = Int(seqWidth / spacing)
            for i in 0..<max(0, count) where CGFloat.random(in: 0...1) < 0.30 {
                let s = PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "ac-trimmed"),
                    frame: CGRect(x: seqX + decSize + spacing * CGFloat(i), y: seqY, width: 19, height: 20),
                    zPosition: -3,
                    theme: theme,
                    tintCollector: &tintCollector
                )
                parent.addChild(s)
            }
        }

        if CGFloat.random(in: 0...1) < 0.50 {
            // Horizontal low pipes (pipe1)
            let p1Spacing: CGFloat = 120
            let p1Count = Int((seqWidth - 100) / p1Spacing)
            for i in 0..<max(0, p1Count) where CGFloat.random(in: 0...1) < 0.35 {
                let px = seqX + decSize + p1Spacing * CGFloat(i)
                parent.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "pipe1-left"),
                    frame: CGRect(x: px, y: seqY, width: 13, height: 20),
                    zPosition: -3, theme: theme, tintCollector: &tintCollector
                ))
                let bar = SKSpriteNode(color: PropPalette.roofSilhouette, size: CGSize(width: 75, height: 8))
                bar.position = CGPoint(x: px + 13 + 37.5, y: seqY + 12 + 4)
                bar.zPosition = -3
                PropPalette.applyTint(to: bar, theme: theme)
                tintCollector.append(bar)
                parent.addChild(bar)
                parent.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "pipe1-right"),
                    frame: CGRect(x: px + 88, y: seqY, width: 12, height: 20),
                    zPosition: -3, theme: theme, tintCollector: &tintCollector
                ))
            }

            // Arch pipes (pipe2)
            let p2Spacing: CGFloat = 80
            let p2Count = Int((seqWidth - 40) / p2Spacing)
            for i in 0..<max(0, p2Count) where CGFloat.random(in: 0...1) < 0.35 {
                let px = seqX + decSize + p2Spacing * CGFloat(i) + 2
                parent.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "pipe2-left"),
                    frame: CGRect(x: px, y: seqY, width: 15, height: 35),
                    zPosition: -3, theme: theme, tintCollector: &tintCollector
                ))
                parent.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "pipe2-middle"),
                    frame: CGRect(x: px + 15, y: seqY + 25, width: 10, height: 11),
                    zPosition: -3, theme: theme, tintCollector: &tintCollector
                ))
                parent.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: "pipe2-right"),
                    frame: CGRect(x: px + 25, y: seqY, width: 12, height: 35),
                    zPosition: -3, theme: theme, tintCollector: &tintCollector
                ))
            }

            // Antennas & satellite dishes
            if CGFloat.random(in: 0...1) < 0.55 {
                let aSpacing: CGFloat = 44
                let aCount = Int((seqWidth - 36) / aSpacing)
                for i in 0..<max(0, aCount) where CGFloat.random(in: 0...1) < 0.30 {
                    let ax = seqX + decSize + aSpacing * CGFloat(i)
                    switch Int.random(in: 0...6) {
                    case 0:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna-left"),
                            frame: CGRect(x: ax, y: seqY, width: 18, height: 160),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna-right"),
                            frame: CGRect(x: ax + 18, y: seqY, width: 22, height: 19),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    case 1:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna2-trimmed"),
                            frame: CGRect(x: ax + 3, y: seqY, width: 17, height: 160),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    case 2:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna3-trimmed"),
                            frame: CGRect(x: ax, y: seqY, width: 19, height: 160),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    case 3:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna4-trimmed"),
                            frame: CGRect(x: ax, y: seqY, width: 31, height: 120),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    case 4:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna5-trimmed"),
                            frame: CGRect(x: ax + 12, y: seqY, width: 16, height: 120),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    case 5:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "antenna6-trimmed"),
                            frame: CGRect(x: ax + 6, y: seqY, width: 29, height: 156),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    default:
                        parent.addChild(PropPalette.makePixelSprite(
                            texture: AssetManifest.shared.texture(named: "dishes-trimmed"),
                            frame: CGRect(x: ax + 1, y: seqY, width: 39, height: 160),
                            zPosition: -5, theme: theme, tintCollector: &tintCollector
                        ))
                    }
                }
            }
        } else {
            // Skylights (80×20)
            let skSpacing: CGFloat = 140
            for i in 0..<max(0, Int(seqWidth / skSpacing)) where CGFloat.random(in: 0...1) < 0.5 {
                let x = seqX + decSize + skSpacing * CGFloat(i)
                if x + 80 <= seqX + seqWidth {
                    parent.addChild(PropPalette.makePixelSprite(
                        texture: AssetManifest.shared.texture(named: "skylight"),
                        frame: CGRect(x: x, y: seqY - 1, width: 80, height: 20),
                        zPosition: -3, theme: theme, tintCollector: &tintCollector
                    ))
                }
            }

            // Roof access doors (60×30)
            let accSpacing: CGFloat = 200
            for i in 0..<max(0, Int(seqWidth / accSpacing)) where CGFloat.random(in: 0...1) < 0.25 {
                let x = seqX + decSize + accSpacing * CGFloat(i)
                if x + 60 <= seqX + seqWidth {
                    parent.addChild(PropPalette.makePixelSprite(
                        texture: AssetManifest.shared.texture(named: "access"),
                        frame: CGRect(x: x, y: seqY, width: 60, height: 30),
                        zPosition: -3, theme: theme, tintCollector: &tintCollector
                    ))
                }
            }

            // Water reservoirs (76×120)
            let resSpacing: CGFloat = 200
            for i in 0..<max(0, Int(seqWidth / resSpacing)) where CGFloat.random(in: 0...1) < 0.5 {
                let x = seqX + decSize + resSpacing * CGFloat(i) + 2
                if x + 76 <= seqX + seqWidth {
                    parent.addChild(PropPalette.makePixelSprite(
                        texture: AssetManifest.shared.texture(named: "reservoir-trimmed"),
                        frame: CGRect(x: x, y: seqY, width: 76, height: 120),
                        zPosition: -5, theme: theme, tintCollector: &tintCollector
                    ))
                }
            }
        }

        // Chainlink fences (fence-trimmed 32×19)
        if CGFloat.random(in: 0...1) < 0.40 {
            let n = Int(seqWidth / (tile * 2)) - 2
            if n >= 2 {
                let fenceW = CGFloat(n) * tile * 2
                parent.addChild(PropPalette.makeTiledSprite(
                    named: "fence-trimmed",
                    frame: CGRect(x: seqX + tile * 2, y: seqY, width: fenceW, height: 19),
                    zPosition: -2,
                    theme: theme,
                    tintCollector: &tintCollector
                ))
            }
        }
    }
}

// MARK: - Hallway Visual Builder

/// Builds hallway interiors (`hall1`, `hall2`, `0x35353d` backing, random `doors.png`),
/// the upper facade extending above the ceiling, and entrance/exit shatterable `WindowPane` nodes.
@MainActor
public enum HallVisualBuilder {
    public struct BuildResult {
        public let node: SKNode
        public let windows: [WindowPane]
        public let ceilingRect: CGRect
        public let tintableSprites: [SKSpriteNode]
    }

    public static func buildHallway(
        floorFrame: CGRect,
        hallHeight: CGFloat,
        wallType: Int,
        windowType: Int,
        theme: ThemePalette,
        isLaunchOffice: Bool = false,
        city: GameCity = .newYork
    ) -> BuildResult {
        let root = SKNode()
        var tintable: [SKSpriteNode] = []

        let tile = GameConfig.tileSize
        let floorY = floorFrame.maxY
        let ceilingY = floorY + hallHeight
        let facadeTopY = max(480, ceilingY + 280)
        let facadeHeight = facadeTopY - ceilingY
        let wallIdx = max(1, min(4, wallType + 1))
        let winIdx = max(1, min(4, windowType + 1))

        // 1. Interior backing behind trim and doors with subtle backlit strip so the dark runner pops.
        let interiorBg = SKSpriteNode(
            color: PropPalette.hallInterior,
            size: CGSize(width: floorFrame.width, height: hallHeight)
        )
        interiorBg.position = CGPoint(x: floorFrame.midX, y: floorY + hallHeight / 2)
        interiorBg.zPosition = -6
        PropPalette.applyTint(to: interiorBg, theme: theme)
        tintable.append(interiorBg)
        root.addChild(interiorBg)

        let backlight = SKSpriteNode(
            color: UIColor(white: 0.94, alpha: 0.16 + theme.tintStrength * 0.28),
            size: CGSize(width: floorFrame.width, height: max(12, hallHeight * 0.62))
        )
        backlight.position = CGPoint(x: floorFrame.midX, y: floorY + hallHeight * 0.42)
        backlight.zPosition = -3.5
        root.addChild(backlight)

        // 2. Floor trim strips: hall1 sits flush on floorY, hall2 sits right above hall1.
        root.addChild(PropPalette.makeTiledSprite(
            named: "hall1",
            frame: CGRect(x: floorFrame.minX, y: floorY, width: floorFrame.width, height: tile),
            zPosition: -5, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makeTiledSprite(
            named: "hall2",
            frame: CGRect(x: floorFrame.minX, y: floorY + tile, width: floorFrame.width, height: tile),
            zPosition: -5, theme: theme, tintCollector: &tintable
        ))

        // 3. Random hallway doors (doors.png, 4 frames of 15×24) resting on floorY.
        let doorFrames = AssetManifest.shared.doorFrames
        let doorSlots = max(0, Int((floorFrame.width / tile - 3) / 4))
        for i in 1..<doorSlots where CGFloat.random(in: 0...1) <= 0.65 {
            guard let tex = doorFrames.randomElement() else { continue }
            let dx = floorFrame.minX + CGFloat(i) * tile * 4 - tile
            let door = PropPalette.makePixelSprite(
                texture: tex,
                frame: CGRect(x: dx, y: floorY, width: 15, height: 24),
                zPosition: -4,
                theme: theme,
                tintCollector: &tintable
            )
            root.addChild(door)
        }

        // 4. Upper facade starting at ceilingY and rising upward to facadeTopY.
        let leftFacadeRect = CGRect(x: floorFrame.minX, y: ceilingY, width: tile, height: facadeHeight)
        let rightFacadeRect = CGRect(x: floorFrame.maxX - tile, y: ceilingY, width: tile, height: facadeHeight)
        root.addChild(PropPalette.makeTiledSprite(
            named: "wall\(wallIdx)-left", frame: leftFacadeRect, zPosition: 1, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makeTiledSprite(
            named: "wall\(wallIdx)-right", frame: rightFacadeRect, zPosition: 1, theme: theme, tintCollector: &tintable
        ))

        let innerMinX = floorFrame.minX + tile
        let innerWidth = max(tile, floorFrame.width - tile * 2)
        let rows = max(1, Int(ceil(facadeHeight / tile)))
        for row in 0..<rows {
            let rowY = ceilingY + CGFloat(row) * tile
            let rowRect = CGRect(x: innerMinX, y: rowY, width: innerWidth, height: tile)
            let name = (row % 2 == 0) ? "wall\(wallIdx)-middle" : "window\(winIdx)"
            root.addChild(PropPalette.makeTiledSprite(
                named: name, frame: rowRect, zPosition: 1, theme: theme, tintCollector: &tintable
            ))
        }
        root.addChild(CitySceneBuilders.buildHallUpperExterior(
            frame: CGRect(x: floorFrame.minX, y: ceilingY, width: floorFrame.width, height: facadeHeight), city: city, theme: theme
        ))
        root.addChild(CitySpecialArt.hallInterior(
            frame: CGRect(x: floorFrame.minX, y: floorY, width: floorFrame.width, height: hallHeight),
            city: city, launch: isLaunchOffice
        ))

        // Crisp subtle ceiling lip so the runner easily reads hallway clearance height.
        let lip = SKSpriteNode(
            color: PropPalette.steelDark,
            size: CGSize(width: floorFrame.width, height: 3)
        )
        lip.position = CGPoint(x: floorFrame.midX, y: ceilingY + 1.5)
        lip.zPosition = 2
        root.addChild(lip)

        // 5. Launch office push-open doorway (first corridor) vs shatterable glass panes (later hallways).
        var builtWindows: [WindowPane] = []
        if isLaunchOffice {
            // Warm glowing conference/office room doorway behind the runner that swings open on start!
            let doorX: CGFloat = 24
            let doorFrame = SKSpriteNode(color: UIColor(red: 0.14, green: 0.16, blue: 0.21, alpha: 1), size: CGSize(width: 24, height: 34))
            doorFrame.position = CGPoint(x: doorX, y: floorY + 17)
            doorFrame.zPosition = -2.5
            root.addChild(doorFrame)

            // Warm interior office glow spilling from the opened doorway.
            let roomGlow = SKSpriteNode(color: UIColor(red: 1.0, green: 0.94, blue: 0.78, alpha: 0.72), size: CGSize(width: 18, height: 30))
            roomGlow.position = CGPoint(x: doorX, y: floorY + 15)
            roomGlow.zPosition = -2.2
            root.addChild(roomGlow)

            // Swinging door leaf pushed wide open as the runner bolts out.
            let leaf = SKSpriteNode(color: UIColor(red: 0.36, green: 0.27, blue: 0.20, alpha: 1), size: CGSize(width: 16, height: 30))
            leaf.anchorPoint = CGPoint(x: 0.0, y: 0.5)
            leaf.position = CGPoint(x: doorX - 9, y: floorY + 15)
            leaf.zPosition = 20
            let window = SKSpriteNode(color: UIColor(red: 0.76, green: 0.88, blue: 0.95, alpha: 0.9), size: CGSize(width: 8, height: 10))
            window.position = CGPoint(x: 8, y: 6)
            leaf.addChild(window)
            root.addChild(leaf)

            // Animate pushing open right after frame 0!
            let pushOpen = SKAction.sequence([
                SKAction.wait(forDuration: 0.04),
                SKAction.group([
                    SKAction.scaleX(to: -0.55, duration: 0.22),
                    SKAction.moveBy(x: -2, y: 0, duration: 0.22)
                ])
            ])
            pushOpen.timingMode = .easeOut
            leaf.run(pushOpen)

            // Glowing green EXIT sign above the office launch door.
            let exitBox = SKSpriteNode(color: UIColor(red: 0.12, green: 0.38, blue: 0.24, alpha: 1), size: CGSize(width: 18, height: 6))
            exitBox.position = CGPoint(x: doorX, y: floorY + 38)
            exitBox.zPosition = 2
            let exitGlow = SKSpriteNode(color: UIColor(red: 0.36, green: 0.94, blue: 0.56, alpha: 1), size: CGSize(width: 14, height: 3))
            exitGlow.zPosition = 0.1
            exitBox.addChild(exitGlow)
            root.addChild(exitBox)

            // Open right-side rooftop doorway frame (no shatterable glass wall blocking the launch exit!).
            let exitJamb = SKSpriteNode(color: PropPalette.steelDark, size: CGSize(width: 4, height: hallHeight))
            exitJamb.position = CGPoint(x: floorFrame.maxX - 2, y: floorY + hallHeight / 2)
            exitJamb.zPosition = -1
            root.addChild(exitJamb)
            let rightExitSign = SKSpriteNode(color: UIColor(red: 0.36, green: 0.94, blue: 0.56, alpha: 0.95), size: CGSize(width: 14, height: 4))
            rightExitSign.position = CGPoint(x: floorFrame.maxX - 10, y: ceilingY - 4)
            rightExitSign.zPosition = 2
            root.addChild(rightExitSign)
        } else {
            // Shatterable entrance & exit glass panes for later mid-run hallways.
            let paneWidth: CGFloat = 3
            let triggerWidth: CGFloat = 28

            let exitNode = SKSpriteNode(color: .white, size: CGSize(width: paneWidth, height: hallHeight))
            exitNode.position = CGPoint(x: floorFrame.maxX - paneWidth / 2 - 1, y: floorY + hallHeight / 2)
            exitNode.zPosition = 18
            root.addChild(exitNode)
            builtWindows.append(WindowPane(
                rect: CGRect(x: floorFrame.maxX - triggerWidth * 0.65, y: floorY, width: triggerWidth, height: hallHeight),
                node: exitNode,
                shattered: false
            ))

            let entranceNode = SKSpriteNode(color: .white, size: CGSize(width: paneWidth, height: hallHeight))
            entranceNode.position = CGPoint(x: floorFrame.minX + paneWidth / 2 + 1, y: floorY + hallHeight / 2)
            entranceNode.zPosition = 18
            root.addChild(entranceNode)
            builtWindows.append(WindowPane(
                rect: CGRect(x: floorFrame.minX - 6, y: floorY, width: triggerWidth, height: hallHeight),
                node: entranceNode,
                shattered: false
            ))
        }

        let ceilingRect = CGRect(x: floorFrame.minX, y: ceilingY, width: floorFrame.width, height: facadeHeight)

        return BuildResult(
            node: root,
            windows: builtWindows,
            ceilingRect: ceilingRect,
            tintableSprites: tintable
        )
    }
}

// MARK: - Crane Visual Builder

/// Builds the iconic Canabalt tower crane (`crane1..5` + `antenna5-trimmed`).
@MainActor
public enum CraneVisualBuilder {
    public struct BuildResult {
        public let node: SKNode
        public let tintableSprites: [SKSpriteNode]
    }

    public static func buildCrane(
        frame: CGRect,
        theme: ThemePalette,
        city: GameCity = .newYork
    ) -> BuildResult {
        let root = SKNode()
        var tintable: [SKSpriteNode] = []

        let tile = GameConfig.tileSize
        let topY = frame.maxY
        let beamHeight = tile * 2
        let beamY = topY - beamHeight
        let postHeight = max(tile * 4, frame.height - beamHeight)
        let postY = beamY - postHeight

        let left = Bool.random()
        let cx = frame.width * 0.35

        // Main truss beam along walkable top surface.
        root.addChild(PropPalette.makeTiledSprite(
            named: "crane1",
            frame: CGRect(x: frame.minX, y: beamY, width: frame.width, height: beamHeight),
            zPosition: 1, theme: theme, tintCollector: &tintable
        ))

        let postX: CGFloat
        let counterX: CGFloat
        let cabinX: CGFloat
        let cabinFlip: Bool
        let pulleyX: CGFloat
        let antennaXs: [CGFloat]

        if left {
            postX = frame.minX + cx
            counterX = frame.minX + 8
            cabinX = frame.minX + cx - 8
            cabinFlip = false
            let maxPulleyOffset = max(0, frame.width - cx - 128)
            pulleyX = frame.minX + cx + 64 + CGFloat.random(in: 0...maxPulleyOffset)
            antennaXs = [
                frame.minX + 4,
                frame.minX + cx + 4,
                frame.minX + frame.width - 12
            ]
        } else {
            postX = frame.maxX - cx - tile * 2
            counterX = frame.maxX - 72
            cabinX = frame.maxX - cx - 40
            cabinFlip = true
            let maxPulleyOffset = max(0, frame.width - cx - 128)
            pulleyX = frame.minX + CGFloat.random(in: 0...maxPulleyOffset)
            antennaXs = [
                frame.minX + 4,
                frame.maxX - cx - 12,
                frame.maxX - 12
            ]
        }

        // Vertical lattice post extending downward from beam.
        root.addChild(PropPalette.makeTiledSprite(
            named: "crane2-filled",
            frame: CGRect(x: postX, y: postY, width: tile * 2, height: postHeight),
            zPosition: 0, theme: theme, tintCollector: &tintable
        ))

        // Counterweight (64×48), anchored 4pt below topY.
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "crane3"),
            frame: CGRect(x: counterX, y: topY - 4 - 48, width: 64, height: 48),
            zPosition: 2, theme: theme, tintCollector: &tintable
        ))

        // Operator cabin (48×48), straddling the beam (`top = topY + 9`).
        let cabin = PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "crane4"),
            frame: CGRect(x: cabinX, y: topY + 9 - 48, width: 48, height: 48),
            zPosition: 2, theme: theme, tintCollector: &tintable
        )
        if cabinFlip {
            cabin.xScale = -1
        }
        root.addChild(cabin)

        // Pulley trolley (32×64), hanging below the beam (`top = topY - 20`).
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "crane5"),
            frame: CGRect(x: pulleyX, y: topY - 20 - 64, width: 32, height: 64),
            zPosition: 2, theme: theme, tintCollector: &tintable
        ))

        // Three crane mast antennas (16×120), base resting on topY.
        for ax in antennaXs {
            root.addChild(PropPalette.makePixelSprite(
                texture: AssetManifest.shared.texture(named: "antenna5-trimmed"),
                frame: CGRect(x: ax, y: topY, width: 16, height: 120),
                zPosition: -2, theme: theme, tintCollector: &tintable
            ))
        }

        root.addChild(CitySpecialArt.crane(frame: frame, city: city))
        return BuildResult(node: root, tintableSprites: tintable)
    }
}

// MARK: - Billboard Visual Builder

/// Builds rooftop billboards with steel post, catwalk, framed face, and random damage decals.
@MainActor
public enum BillboardVisualBuilder {
    public struct BuildResult {
        public let node: SKNode
        public let tintableSprites: [SKSpriteNode]
    }

    public static func buildBillboard(
        frame: CGRect,
        panelHeight: CGFloat,
        theme: ThemePalette,
        city: GameCity = .newYork
    ) -> BuildResult {
        let root = SKNode()
        var tintable: [SKSpriteNode] = []

        let tile = GameConfig.tileSize
        let topY = frame.maxY
        let width = frame.width
        let safePanelH = max(tile * 4, panelHeight)

        // Support post extending downward below catwalk.
        let postWidth = tile * 2 - 6
        let post = SKSpriteNode(
            color: PropPalette.roofSilhouette,
            size: CGSize(width: postWidth, height: frame.height)
        )
        post.position = CGPoint(x: frame.midX, y: frame.midY)
        post.zPosition = -2
        PropPalette.applyTint(to: post, theme: theme)
        tintable.append(post)
        root.addChild(post)

        // Bracket collar just below catwalk.
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_post2"),
            frame: CGRect(x: frame.midX - tile, y: topY - 12 - 16, width: 32, height: 16),
            zPosition: 1, theme: theme, tintCollector: &tintable
        ))

        // Billboard face center backing (`0x868696`).
        let centerRect = CGRect(
            x: frame.minX + tile * 2 - 1,
            y: topY + tile * 2,
            width: max(tile * 2, width - tile * 4 + 2),
            height: max(0, safePanelH - tile * 4)
        )
        if centerRect.height > 0 {
            let center = SKSpriteNode(color: PropPalette.billboardFace, size: centerRect.size)
            center.position = CGPoint(x: centerRect.midX, y: centerRect.midY)
            center.zPosition = -3
            PropPalette.applyTint(to: center, theme: theme)
            tintable.append(center)
            root.addChild(center)
        }

        // Bottom frame row: [topY, topY + 32].
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_bottom-left"),
            frame: CGRect(x: frame.minX + 1, y: topY, width: 31, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))
        let midSpanW = max(tile * 2, width - tile * 4)
        root.addChild(PropPalette.makeTiledSprite(
            named: "billboard_bottom-middle",
            frame: CGRect(x: frame.minX + tile * 2, y: topY, width: midSpanW, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_bottom-right"),
            frame: CGRect(x: frame.maxX - 31, y: topY, width: 31, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))

        // Side middle edges.
        if centerRect.height > 0 {
            root.addChild(PropPalette.makeTiledSprite(
                named: "billboard_middle-left",
                frame: CGRect(x: frame.minX + 1, y: topY + tile * 2, width: 32, height: centerRect.height),
                zPosition: -2, theme: theme, tintCollector: &tintable
            ))
            root.addChild(PropPalette.makeTiledSprite(
                named: "billboard_middle-right",
                frame: CGRect(x: frame.maxX - 33, y: topY + tile * 2, width: 32, height: centerRect.height),
                zPosition: -2, theme: theme, tintCollector: &tintable
            ))
        }

        // Top frame row: [topY + safePanelH - 32, topY + safePanelH].
        let panelTopBottomY = topY + safePanelH - 32
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_top-left"),
            frame: CGRect(x: frame.minX + 1, y: panelTopBottomY, width: 31, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makeTiledSprite(
            named: "billboard_top-middle",
            frame: CGRect(x: frame.minX + tile * 2, y: panelTopBottomY, width: midSpanW, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_top-right"),
            frame: CGRect(x: frame.maxX - 31, y: panelTopBottomY, width: 31, height: 32),
            zPosition: -2, theme: theme, tintCollector: &tintable
        ))

        // Random damage decals across the billboard face (64×64).
        let decalNames = Bool.random()
            ? ["billboard_dmg1-filled", "billboard_dmg2-filled", "billboard_dmg3-filled"]
            : ["billboard_dmg3-filled", "billboard_dmg2-filled", "billboard_dmg1-filled"]
        let third = max(24, (width - tile * 4) / 3)
        let decalSpanY = max(1, safePanelH - 64 - tile)
        for (i, name) in decalNames.enumerated() where CGFloat.random(in: 0...1) < (i == 1 ? 0.35 : 0.65) {
            let dx = frame.minX + tile * 2 + CGFloat(i) * third + CGFloat.random(in: 0...max(1, third - 32))
            let dy = topY + tile + CGFloat.random(in: 0...decalSpanY)
            if dx + 64 <= frame.maxX - 6 && dy + 64 <= topY + safePanelH - 4 {
                root.addChild(PropPalette.makePixelSprite(
                    texture: AssetManifest.shared.texture(named: name),
                    frame: CGRect(x: dx, y: dy, width: 64, height: 64),
                    zPosition: -1, theme: theme, tintCollector: &tintable
                ))
            }
        }

        // Walkable catwalk flush with topY (extending downward).
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_catwalk-left"),
            frame: CGRect(x: frame.minX, y: topY - 16, width: 16, height: 16),
            zPosition: 2, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makeTiledSprite(
            named: "billboard_catwalk-middle",
            frame: CGRect(x: frame.minX + tile, y: topY - 13, width: max(tile, width - tile * 2), height: 13),
            zPosition: 2, theme: theme, tintCollector: &tintable
        ))
        root.addChild(PropPalette.makePixelSprite(
            texture: AssetManifest.shared.texture(named: "billboard_catwalk-right"),
            frame: CGRect(x: frame.maxX - 16, y: topY - 16, width: 16, height: 16),
            zPosition: 2, theme: theme, tintCollector: &tintable
        ))

        root.addChild(CitySpecialArt.billboard(frame: frame, panelHeight: safePanelH, city: city))
        return BuildResult(node: root, tintableSprites: tintable)
    }
}

// MARK: - Obstacle Node Builder

/// Builds classic `.low` trip obstacles and modded `.overhead` slide-under industrial beams.
@MainActor
public enum ObstacleNodeBuilder {
    /// Clearance underneath an overhead slide obstacle in points.
    /// Standing runner is `18pt` tall (clips & stumbles); sliding runner is `10pt` tall (clean pass).
    nonisolated public static let overheadClearance: CGFloat = 13
    nonisolated public static let overheadBeamHeight: CGFloat = 22
    nonisolated public static let overheadBeamWidth: CGFloat = 46

    public static func makeLowObstacle(
        originX: CGFloat,
        roofY: CGFloat,
        useAltSheet: Bool
    ) -> ObstacleInstance {
        let sheet = useAltSheet ? AssetManifest.shared.obstacles2 : AssetManifest.shared.obstacles1
        let texture = sheet.randomElement() ?? AssetManifest.shared.texture(named: "obstacles")
        texture.filteringMode = .nearest

        let container = SKNode()
        container.position = CGPoint(x: originX + 9, y: roofY + 9)
        container.zPosition = 9

        // Soft contact shadow keeps the 18pt office prop readable on tinted roofs and hallway floors.
        let shadow = SKSpriteNode(color: UIColor(white: 0.02, alpha: 0.34), size: CGSize(width: 16, height: 3))
        shadow.position = CGPoint(x: 0, y: -8)
        shadow.zPosition = -0.2
        container.addChild(shadow)

        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: 18, height: 18))
        sprite.zPosition = 0
        container.addChild(sprite)

        // Compact, fair trip hitbox sitting flush on roofY.
        let hitRect = CGRect(x: originX + 2, y: roofY, width: 14, height: 9)
        return ObstacleInstance(
            kind: .low,
            rect: hitRect,
            node: container,
            triggered: false,
            clearedRewarded: false,
            isBreakable: true,
            localRect: hitRect
        )
    }

    /// Creates a low-hanging office fluorescent housing / drop-ceiling duct beam
    /// that still requires a slide underneath.
    ///
    /// - Parameter ceilingY: If inside a hallway, hanging rods attach cleanly to the ceiling;
    ///   otherwise rear frame legs anchor down to `roofY` behind the player.
    public static func makeOverheadObstacle(
        originX: CGFloat,
        roofY: CGFloat,
        width: CGFloat = overheadBeamWidth,
        ceilingY: CGFloat? = nil,
        theme: ThemePalette
    ) -> ObstacleInstance {
        let container = SKNode()
        container.zPosition = GameConfig.overheadObstacleZ

        let beamBottomY = roofY + overheadClearance // 13pt clearance (player stand=18, slide=10)
        let beamTopY = beamBottomY + overheadBeamHeight
        let midX = originX + width / 2
        let midY = beamBottomY + overheadBeamHeight / 2

        // Support framing (behind the runner so silhouette reads clearly).
        if let ceilingY, ceilingY > beamTopY {
            let rodH = ceilingY - beamTopY
            for sx in [originX + 8, originX + width - 8] {
                let rod = SKSpriteNode(color: PropPalette.aluminumMid, size: CGSize(width: 2, height: rodH))
                rod.position = CGPoint(x: sx, y: beamTopY + rodH / 2)
                rod.zPosition = -16 // behind player
                container.addChild(rod)
                let bracket = SKSpriteNode(color: PropPalette.aluminumLite, size: CGSize(width: 5, height: 2))
                bracket.position = CGPoint(x: sx, y: beamTopY + 1)
                bracket.zPosition = -15
                container.addChild(bracket)
            }
        } else {
            let postH = overheadClearance + overheadBeamHeight
            for sx in [originX + 3, originX + width - 3] {
                let leg = SKSpriteNode(color: PropPalette.aluminumDark, size: CGSize(width: 2.5, height: postH))
                leg.position = CGPoint(x: sx, y: roofY + postH / 2)
                leg.zPosition = -16 // behind player
                container.addChild(leg)
            }
            // Drop-ceiling frame cap sitting on the housing.
            let cap = SKSpriteNode(color: PropPalette.aluminumMid, size: CGSize(width: width + 6, height: 3))
            cap.position = CGPoint(x: midX, y: beamTopY + 1.5)
            cap.zPosition = 0
            container.addChild(cap)
        }

        // Dark aluminum fluorescent housing. Visual only; hitbox stays 46×22.
        let body = SKSpriteNode(color: PropPalette.aluminumDark, size: CGSize(width: width, height: overheadBeamHeight))
        body.position = CGPoint(x: midX, y: midY)
        body.zPosition = 0
        container.addChild(body)

        let lip = SKSpriteNode(color: PropPalette.aluminumLite, size: CGSize(width: width, height: 1.4))
        lip.position = CGPoint(x: midX, y: beamTopY - 0.7)
        lip.zPosition = 0.15
        container.addChild(lip)

        // Recessed duct channel above the diffuser.
        let flange = SKSpriteNode(color: PropPalette.aluminumMid, size: CGSize(width: width - 4, height: overheadBeamHeight - 9))
        flange.position = CGPoint(x: midX, y: midY + 2.2)
        flange.zPosition = 0.2
        container.addChild(flange)

        // Soft fluorescent diffuser along the bottom face of the housing.
        let diffuser = SKSpriteNode(
            color: PropPalette.fluorescentDiffuser,
            size: CGSize(width: width - 6, height: 3.4)
        )
        diffuser.position = CGPoint(x: midX, y: beamBottomY + 2.4)
        diffuser.zPosition = 0.35
        container.addChild(diffuser)

        let diffuserGlow = SKShapeNode(rectOf: CGSize(width: width - 4, height: 5.2), cornerRadius: 1.4)
        diffuserGlow.position = CGPoint(x: midX, y: beamBottomY + 2.2)
        diffuserGlow.fillColor = UIColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 0.28)
        diffuserGlow.strokeColor = .clear
        diffuserGlow.lineWidth = 0
        diffuserGlow.blendMode = .add
        diffuserGlow.zPosition = 0.4
        container.addChild(diffuserGlow)

        // Theme-accent louver ticks along the diffuser so applyTheme still retints the bar.
        let stripePath = CGMutablePath()
        let stripeStep: CGFloat = 8
        var sx = originX + 4
        while sx < originX + width - 6 {
            stripePath.addRect(CGRect(x: sx, y: beamBottomY + 1.2, width: 3.2, height: 2.2))
            sx += stripeStep
        }
        let stripeNode = SKShapeNode(path: stripePath)
        stripeNode.fillColor = theme.accent.withAlphaComponent(0.9)
        stripeNode.strokeColor = .clear
        stripeNode.lineWidth = 0
        stripeNode.zPosition = 0.5
        container.addChild(stripeNode)

        // Pulsing bottom clearance laser bar aligned exactly with `roofY + overheadClearance`.
        let glowBar = SKShapeNode(rectOf: CGSize(width: width + 4, height: 5), cornerRadius: 2.5)
        glowBar.position = CGPoint(x: midX, y: beamBottomY)
        glowBar.fillColor = theme.accent.withAlphaComponent(0.48)
        glowBar.strokeColor = .clear
        glowBar.lineWidth = 0
        glowBar.blendMode = .add
        glowBar.zPosition = 0.6
        container.addChild(glowBar)

        let coreBar = SKShapeNode(rectOf: CGSize(width: width, height: 2.2), cornerRadius: 1)
        coreBar.position = CGPoint(x: midX, y: beamBottomY)
        coreBar.fillColor = theme.accent
        coreBar.strokeColor = .clear
        coreBar.lineWidth = 0
        coreBar.zPosition = 0.7
        container.addChild(coreBar)

        let pulse = SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.45, duration: 0.36),
            SKAction.fadeAlpha(to: 1.0, duration: 0.36)
        ]))
        glowBar.run(pulse)

        // Crisp downward chevrons reading "SLIDE!" from far away.
        var chevrons: [SKShapeNode] = []
        let chevronCount = max(2, Int(width / 16))
        let chevronSpan = width - 14
        for i in 0..<chevronCount {
            let cx = originX + 7 + (chevronCount > 1 ? chevronSpan * CGFloat(i) / CGFloat(chevronCount - 1) : chevronSpan / 2)
            let cy = beamTopY - 6
            let chevPath = CGMutablePath()
            chevPath.move(to: CGPoint(x: cx - 3.5, y: cy + 2.5))
            chevPath.addLine(to: CGPoint(x: cx, y: cy - 1.5))
            chevPath.addLine(to: CGPoint(x: cx + 3.5, y: cy + 2.5))
            let chev = SKShapeNode(path: chevPath)
            chev.strokeColor = theme.accent
            chev.lineWidth = 1.6
            chev.lineCap = .round
            chev.lineJoin = .round
            chev.zPosition = 0.8
            container.addChild(chev)
            chevrons.append(chev)
        }

        let bob = SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: -1.8, duration: 0.28),
            SKAction.moveBy(x: 0, y: 1.8, duration: 0.28)
        ]))
        for chev in chevrons {
            chev.run(bob)
        }

        let hitRect = CGRect(x: originX, y: beamBottomY, width: width, height: overheadBeamHeight)
        return ObstacleInstance(
            kind: .overhead,
            rect: hitRect,
            node: container,
            triggered: false,
            clearedRewarded: false,
            isBreakable: true,
            localRect: hitRect,
            accentNode: stripeNode,
            coreAccentNode: coreBar,
            glowNode: glowBar,
            chevronNodes: chevrons
        )
    }

    public static func applyTheme(to obstacle: ObstacleInstance, theme: ThemePalette) {
        guard obstacle.kind == .overhead else { return }
        obstacle.accentNode?.fillColor = theme.accent.withAlphaComponent(0.9)
        obstacle.coreAccentNode?.fillColor = theme.accent
        obstacle.glowNode?.fillColor = theme.accent.withAlphaComponent(0.48)
        for chev in obstacle.chevronNodes {
            chev.strokeColor = theme.accent
        }
    }
}

// MARK: - Takeoff Edge Marker Builder

/// Builds the glowing takeoff lip across the last `perfectEdgeWindow` points of a building roof.
@MainActor
public enum TakeoffEdgeMarkerBuilder {
    public static func buildMarker(
        edgeX: CGFloat,
        roofY: CGFloat,
        theme: ThemePalette
    ) -> (container: SKNode, markers: [SKShapeNode], glow: SKShapeNode) {
        let windowW = GameConfig.perfectEdgeWindow
        let container = SKNode()
        container.zPosition = 7

        let startX = edgeX - windowW
        let glow = SKShapeNode(rectOf: CGSize(width: windowW + 4, height: 6), cornerRadius: 3)
        glow.position = CGPoint(x: startX + windowW / 2, y: roofY + 0.5)
        glow.fillColor = theme.accent.withAlphaComponent(0.46)
        glow.strokeColor = .clear
        glow.lineWidth = 0
        glow.blendMode = .add
        container.addChild(glow)

        let strip = SKShapeNode(rectOf: CGSize(width: windowW, height: 2.2), cornerRadius: 1)
        strip.position = CGPoint(x: startX + windowW / 2, y: roofY + 0.5)
        strip.fillColor = theme.accent
        strip.strokeColor = .clear
        strip.lineWidth = 0
        container.addChild(strip)

        // Small crisp upward lip tick at the exact right corner.
        let tickPath = CGMutablePath()
        tickPath.move(to: CGPoint(x: edgeX - 5, y: roofY + 2))
        tickPath.addLine(to: CGPoint(x: edgeX - 1, y: roofY + 6))
        tickPath.addLine(to: CGPoint(x: edgeX + 1, y: roofY + 2))
        let tick = SKShapeNode(path: tickPath)
        tick.strokeColor = theme.accent
        tick.fillColor = .clear
        tick.lineWidth = 1.4
        tick.lineCap = .round
        tick.lineJoin = .round
        container.addChild(tick)

        let pulse = SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.45, duration: 0.55),
            SKAction.fadeAlpha(to: 1.0, duration: 0.55)
        ]))
        glow.run(pulse)

        return (container, [strip, tick], glow)
    }
}

// MARK: - Dove Actor

/// Pixel dove sprite (`dove.png`, 4 frames of 10×10) that idles on rooftops
/// and flutters upward & away when the runner approaches.
@MainActor
public final class DoveActor {
    public let node: SKSpriteNode
    public let triggerX: CGFloat
    public var isFlying: Bool = false
    private var velocity: CGVector = .zero
    private var acceleration: CGVector = .zero
    private let facingSign: CGFloat

    public init(position: CGPoint, roofStartX: CGFloat) {
        let frames = AssetManifest.shared.doveFrames
        let idleTex = frames.count >= 4 ? frames[3] : (frames.first ?? AssetManifest.shared.texture(named: "dove"))
        idleTex.filteringMode = .nearest

        let sprite = SKSpriteNode(texture: idleTex, size: CGSize(width: 10, height: 10))
        sprite.position = CGPoint(x: position.x, y: position.y + 5)
        sprite.zPosition = 17
        self.facingSign = Bool.random() ? 1 : -1
        sprite.xScale = facingSign
        self.node = sprite
        self.triggerX = roofStartX + CGFloat.random(in: 0...max(0, (position.x - roofStartX) * 0.55))
    }

    public func update(dt: TimeInterval, playerX: CGFloat, playerVelocityX: CGFloat) -> Bool {
        var didFlushNow = false
        if !isFlying && playerX > triggerX {
            isFlying = true
            didFlushNow = true
            let frames = AssetManifest.shared.doveFrames
            if frames.count >= 3 {
                let start = Int.random(in: 0..<3)
                let flyFrames = [frames[start], frames[(start + 1) % 3], frames[(start + 2) % 3]]
                let anim = SKAction.repeatForever(SKAction.animate(with: flyFrames, timePerFrame: 1.0 / 15.0, resize: false, restore: false))
                node.run(anim, withKey: "fly")
            }
            velocity = CGVector(dx: 0, dy: CGFloat.random(in: 50...100))
            let horizAccel = (playerVelocityX - 300) * CGFloat.random(in: 0.25...1.0)
            acceleration = CGVector(dx: facingSign * horizAccel, dy: CGFloat.random(in: 50...350))
        }

        if isFlying {
            let fdt = CGFloat(dt)
            velocity.dx += acceleration.dx * fdt
            velocity.dy += acceleration.dy * fdt
            node.position.x += velocity.dx * fdt
            node.position.y += velocity.dy * fdt
        }
        return didFlushNow
    }
}

// MARK: - Shard & Debris Burst Emitter

/// Lightweight SpriteKit particle burst helper for shattered glass, bomb/collapse gibs, and sparks.
@MainActor
public enum ShardBurstEmitter {
    private static var gibFramesCache: [SKTexture]?

    private static func gibFrames() -> [SKTexture] {
        if let cached = gibFramesCache {
            return cached
        }
        let frames = AssetManifest.shared.sliceHorizontalSheet(
            named: "demo_gibs",
            frameWidth: 20,
            frameHeight: 20
        )
        gibFramesCache = frames
        return frames
    }

    /// Emits spinning glass shard sprites (`glass.png`) flying along the player's momentum.
    public static func emitGlassShards(
        at origin: CGPoint,
        height: CGFloat,
        playerVelocityX: CGFloat,
        into parent: SKNode,
        count: Int = 22
    ) {
        let shards = AssetManifest.shared.glassShards
        guard !shards.isEmpty else { return }

        let spawnCount = min(
            MotionEffectsPolicy.scaledParticleCount(count),
            MotionEffectsPolicy.remainingBudget(in: parent)
        )
        for _ in 0..<spawnCount {
            let tex = shards.randomElement()!
            let sprite = SKSpriteNode(texture: tex, size: CGSize(width: 8, height: 8))
            sprite.position = CGPoint(
                x: origin.x + CGFloat.random(in: -2...2),
                y: origin.y + CGFloat.random(in: -height / 2...height / 2)
            )
            sprite.zPosition = 22
            guard MotionEffectsPolicy.attachTransient(sprite, to: parent) else { break }

            let vx = playerVelocityX * CGFloat.random(in: 0.45...1.45)
            let vy = CGFloat.random(in: -50...110)
            let spin = MotionEffectsPolicy.allowsParticleSpin ? CGFloat.random(in: -10...10) : 0
            let lifetime = Double.random(in: 0.7...1.2)
            runBallisticParticle(sprite, vx: vx, vy: vy, gravity: -520, angularVelocity: spin, lifetime: lifetime)
        }
    }

    /// Emits tumbling concrete/steel debris chunks (`demo_gibs.png`) for collapses, bombs, and leg stomps.
    public static func emitGibs(
        in rect: CGRect,
        into parent: SKNode,
        count: Int = 18,
        speedXRange: ClosedRange<CGFloat> = -180...180,
        speedYRange: ClosedRange<CGFloat> = 40...260,
        gravity: CGFloat = -680
    ) {
        let frames = gibFrames()
        let spawnCount = min(
            MotionEffectsPolicy.scaledParticleCount(count),
            MotionEffectsPolicy.remainingBudget(in: parent)
        )
        for _ in 0..<spawnCount {
            let sprite: SKSpriteNode
            if let tex = frames.randomElement() {
                sprite = SKSpriteNode(texture: tex, size: CGSize(width: 14, height: 14))
            } else {
                sprite = SKSpriteNode(color: PropPalette.roofSilhouette, size: CGSize(width: 10, height: 10))
            }
            sprite.position = CGPoint(
                x: CGFloat.random(in: rect.minX...max(rect.minX + 1, rect.maxX)),
                y: CGFloat.random(in: rect.minY...max(rect.minY + 1, rect.maxY))
            )
            sprite.zPosition = 21
            guard MotionEffectsPolicy.attachTransient(sprite, to: parent) else { break }

            runBallisticParticle(
                sprite,
                vx: CGFloat.random(in: speedXRange),
                vy: CGFloat.random(in: speedYRange),
                gravity: gravity,
                angularVelocity: MotionEffectsPolicy.allowsParticleSpin ? CGFloat.random(in: -12...12) : 0,
                lifetime: Double.random(in: 0.85...1.4)
            )
        }
    }

    /// Emits crisp accent-tinted sparks when dashing through or clipping an obstacle.
    public static func emitSparks(
        at origin: CGPoint,
        color: UIColor,
        playerVelocityX: CGFloat,
        into parent: SKNode,
        count: Int = 10
    ) {
        let spawnCount = min(
            MotionEffectsPolicy.scaledParticleCount(count),
            MotionEffectsPolicy.remainingBudget(in: parent)
        )
        for _ in 0..<spawnCount {
            let s = SKSpriteNode(color: color, size: CGSize(width: 4, height: 2))
            s.position = origin
            s.zPosition = 22
            s.blendMode = .add
            guard MotionEffectsPolicy.attachTransient(s, to: parent) else { break }

            let vx = playerVelocityX * CGFloat.random(in: 0.3...1.1) + CGFloat.random(in: -60...90)
            let vy = CGFloat.random(in: 30...190)
            let spin = MotionEffectsPolicy.allowsParticleSpin ? CGFloat.random(in: -14...14) : 0
            runBallisticParticle(s, vx: vx, vy: vy, gravity: -480, angularVelocity: spin, lifetime: Double.random(in: 0.25...0.55))
        }
    }

    private static func runBallisticParticle(
        _ node: SKSpriteNode,
        vx: CGFloat,
        vy: CGFloat,
        gravity: CGFloat,
        angularVelocity: CGFloat,
        lifetime: TimeInterval
    ) {
        // Use pure native SpriteKit actions (zero per-frame Swift customAction closures).
        let t = CGFloat(lifetime)
        let dx = vx * t
        let totalDy = vy * t + 0.5 * gravity * t * t
        let rotate = SKAction.rotate(byAngle: angularVelocity * t, duration: lifetime)
        let fadeDelay = lifetime * 0.65
        let fade = SKAction.sequence([
            SKAction.wait(forDuration: fadeDelay),
            SKAction.fadeOut(withDuration: lifetime - fadeDelay)
        ])

        let move: SKAction
        if vy > 0 && gravity < 0 {
            let apexTime = min(lifetime * 0.8, TimeInterval(vy / -gravity))
            let remTime = max(0.01, lifetime - apexTime)
            let apexDx = vx * CGFloat(apexTime)
            let apexDy = vy * CGFloat(apexTime) + 0.5 * gravity * CGFloat(apexTime * apexTime)
            let up = SKAction.moveBy(x: apexDx, y: apexDy, duration: apexTime)
            up.timingMode = .easeOut
            let down = SKAction.moveBy(x: dx - apexDx, y: totalDy - apexDy, duration: remTime)
            down.timingMode = .easeIn
            move = SKAction.sequence([up, down])
        } else {
            let m = SKAction.moveBy(x: dx, y: totalDy, duration: lifetime)
            m.timingMode = .easeIn
            move = m
        }

        let group = SKAction.group([move, rotate, fade])
        node.run(SKAction.sequence([group, SKAction.removeFromParent()]))
    }
}

// MARK: - UIColor Blend Helper

private extension UIColor {
    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        let t = max(0, min(1, fraction))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        )
    }
}
