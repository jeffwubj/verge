import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Procedural, pixel-art-compatible SpriteKit builders for city-specific playable
/// chunks and traffic-jam set pieces.
///
/// All geometry uses SpriteKit **Y-up** coordinates where `frame.maxY` is the primary
/// walkable top surface and buildings/piers extend downward to `frame.minY`.
/// Every builder is strictly deterministic for a given `seed` so `RunMode.daily`
/// stays identical across launches and devices.
@MainActor
public enum CitySceneBuilders {
    /// Result matching what `LevelBuilder` needs to construct a walkable chunk.
    public struct BuiltChunkVisuals {
        public let rootNode: SKNode
        public let solidRects: [CGRect]
        public let tintableSprites: [SKSpriteNode]
        public let decorNodes: [SKNode]
        public let overheadBeamNodes: [SKNode]

        public init(
            rootNode: SKNode,
            solidRects: [CGRect],
            tintableSprites: [SKSpriteNode],
            decorNodes: [SKNode],
            overheadBeamNodes: [SKNode]
        ) {
            self.rootNode = rootNode
            self.solidRects = solidRects
            self.tintableSprites = tintableSprites
            self.decorNodes = decorNodes
            self.overheadBeamNodes = overheadBeamNodes
        }
    }

    // MARK: - 1. Beijing Hutong

    /// Vermilion/terracotta courtyard wall, curved grey clay-tile eaves with upturned
    /// finials, dark-wood lattice windows, optional courtyard archway, and gently
    /// swaying red paper lanterns.
    public static func buildBeijingHutong(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4855_544F)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let wallTopY = topY - 12

        // Main vermilion courtyard wall (textured so LevelBuilder.applyTheme blends harmoniously).
        if wallTopY > frame.minY + 1 {
            let wallRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: wallTopY - frame.minY)
            addTiledTexture(
                CityTextures.hutongBrick,
                in: wallRect,
                z: 0,
                theme: theme,
                to: root,
                tintable: &tintable
            )
        }

        // Grey carved stone plinth band (anchored within visible facade region).
        let plinthY = max(frame.minY, topY - 118)
        let plinthHeight = min(14, max(0, wallTopY - plinthY))
        if plinthHeight > 2 {
            let plinthRect = CGRect(x: frame.minX, y: plinthY, width: frame.width, height: plinthHeight)
            addColorRect(plinthRect, color: hex(0x6D7178), z: 0.4, theme: theme, tintFactor: 0.22, to: root)
            addColorRect(
                CGRect(x: frame.minX, y: plinthY + plinthHeight - 2, width: frame.width, height: 2),
                color: hex(0x9BA0A8),
                z: 0.5,
                theme: theme,
                tintFactor: 0.16,
                to: root
            )
        }

        // Subtle mid-wall dark brick cornice course below windows.
        let corniceY = topY - 76
        if corniceY > frame.minY + 6 {
            addColorRect(
                CGRect(x: frame.minX, y: corniceY, width: frame.width, height: 4),
                color: hex(0x6A221E),
                z: 0.4,
                theme: theme,
                tintFactor: 0.18,
                to: root
            )
            addColorRect(
                CGRect(x: frame.minX, y: corniceY + 4, width: frame.width, height: 2),
                color: hex(0xC29B63),
                z: 0.5,
                theme: theme,
                tintFactor: 0.15,
                to: root
            )
        }

        // Dark timber soffit beam + painted bracket dots (dougong motif) under eaves.
        let beamY = topY - 16
        if beamY > frame.minY + 2 {
            addColorRect(
                CGRect(x: frame.minX - 2, y: beamY, width: frame.width + 4, height: 4),
                color: hex(0x3B1D17),
                z: 0.8,
                theme: theme,
                tintFactor: 0.14,
                to: root
            )
            var bx = frame.minX + 6
            while bx < frame.maxX - 8 {
                addColorRect(
                    CGRect(x: bx, y: beamY + 1, width: 4, height: 2),
                    color: hex(0xD8A74A),
                    z: 0.9,
                    theme: theme,
                    tintFactor: 0.10,
                    to: root
                )
                bx += 14
            }
        }

        // Curved grey clay-tile roof cap extending slightly past wall edges.
        let eaveOverhang: CGFloat = 6
        let capRect = CGRect(x: frame.minX - eaveOverhang, y: topY - 12, width: frame.width + eaveOverhang * 2, height: 12)
        addTiledTexture(
            CityTextures.clayTile,
            in: capRect,
            z: 1.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Crisp walkable roof ridge highlight + eaves shadow line.
        addColorRect(
            CGRect(x: capRect.minX, y: topY - 2, width: capRect.width, height: 2),
            color: hex(0x9AA0AA),
            z: 1.2,
            theme: theme,
            tintFactor: 0.14,
            to: root
        )
        addColorRect(
            CGRect(x: capRect.minX, y: topY - 13, width: capRect.width, height: 2),
            color: hex(0x282B31),
            z: 1.1,
            theme: theme,
            tintFactor: 0.10,
            to: root
        )

        // Clay-tile vertical rib ridges.
        var rx = capRect.minX + 4
        while rx < capRect.maxX - 3 {
            addColorRect(
                CGRect(x: rx, y: topY - 11, width: 1.5, height: 9),
                color: hex(0x31353C, alpha: 0.65),
                z: 1.15,
                theme: theme,
                tintFactor: 0.10,
                to: root
            )
            rx += 8
        }

        // Stepped upturned corner finials at left and right eaves.
        let finialColor = blendTint(hex(0x616770), theme: theme, factor: 0.18)
        let finialHighlight = blendTint(hex(0xB4BAC4), theme: theme, factor: 0.14)
        for isRight in [false, true] {
            let dir: CGFloat = isRight ? 1 : -1
            let edgeX = isRight ? capRect.maxX - 2 : capRect.minX - 2
            addColorRect(CGRect(x: edgeX + dir * 2, y: topY - 6, width: 4, height: 5), color: finialColor, z: 1.6, to: root)
            addColorRect(CGRect(x: edgeX + dir * 5, y: topY - 3, width: 3, height: 5), color: finialColor, z: 1.6, to: root)
            addColorRect(CGRect(x: edgeX + dir * 7, y: topY, width: 2.5, height: 3.5), color: finialHighlight, z: 1.7, to: root)
        }

        // Optional traditional courtyard archway on wider chunks.
        var archwayRange: ClosedRange<CGFloat>?
        if frame.width >= 150 && topY - 108 > frame.minY {
            let archW: CGFloat = 54
            let archCenter = frame.minX + frame.width * rng.cgFloat(in: 0.34...0.66)
            let archMinX = max(frame.minX + 18, min(frame.maxX - archW - 18, archCenter - archW / 2))
            archwayRange = (archMinX - 10)...(archMinX + archW + 10)
            buildHutongArchway(
                atX: archMinX,
                width: archW,
                topY: topY - 30,
                bottomY: max(frame.minY, topY - 104),
                theme: theme,
                to: root
            )
        }

        // Traditional dark-wood lattice windows with warm amber interior glow.
        let winW: CGFloat = 28
        let winH: CGFloat = 30
        let winY = topY - 58
        if winY > frame.minY + 4 {
            var wx = frame.minX + 22
            while wx + winW < frame.maxX - 16 {
                let winMidX = wx + winW * 0.5
                let blockedByArch = archwayRange.map { $0.contains(winMidX) } ?? false
                if !blockedByArch {
                    buildLatticeWindow(
                        rect: CGRect(x: wx, y: winY, width: winW, height: winH),
                        lit: rng.bool(chance: 0.85),
                        theme: theme,
                        to: root
                    )
                }
                wx += 52 + rng.cgFloat(in: 0...10)
            }
        }

        // Gently swaying glowing red paper lanterns hung under the eaves.
        var lx = frame.minX + 18
        while lx < frame.maxX - 16 {
            let lantern = makeSwayingLantern(
                anchor: CGPoint(x: lx, y: beamY),
                swayPhase: rng.double(in: 0.0...1.8),
                swayDuration: rng.double(in: 1.9...2.7)
            )
            lantern.zPosition = 1.6
            root.addChild(lantern)
            decor.append(lantern)
            lx += 48 + rng.cgFloat(in: 4...18)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 2. Traffic-Jam Overpass (Star Set Piece)

    /// Elevated concrete highway overpass packed bumper-to-bumper with city-specific
    /// jumpable vehicles. Both the continuous base highway slab AND each vehicle roof
    /// are included in `solidRects` so players never unfairly clip into the abyss.
    public static func buildTrafficJamOverpass(
        frame: CGRect,
        city: GameCity,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x5452_4146)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []
        var solidRects: [CGRect] = []

        let topY = frame.maxY
        let deckHeightOffset: CGFloat = 20
        let baseSlabHeight = max(8, frame.height - deckHeightOffset)
        let baseSlabRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: baseSlabHeight)
        solidRects.append(baseSlabRect)

        // Visual road surface slightly below frame.maxY so vehicle wheels rest cleanly on asphalt.
        let roadTopY = topY - 22
        let slabBottomY = max(frame.minY, roadTopY - 28)

        // Support piers descending down to frame.minY.
        let pierWidth: CGFloat = 22
        let pierTopY = slabBottomY
        if pierTopY > frame.minY + 4 {
            let span = max(1, frame.width - 56)
            let pierCount = max(1, Int(ceil(span / 140)))
            let step = pierCount == 1 ? 0 : span / CGFloat(pierCount - 1)
            for i in 0..<pierCount {
                let cx = pierCount == 1
                    ? frame.midX
                    : (frame.minX + 28 + CGFloat(i) * step)
                let pierRect = CGRect(x: cx - pierWidth * 0.5, y: frame.minY, width: pierWidth, height: pierTopY - frame.minY)
                addTiledTexture(
                    CityTextures.overpassConcrete,
                    in: pierRect,
                    z: -0.4,
                    theme: theme,
                    to: root,
                    tintable: &tintable
                )
                // Side shadow strip on pier.
                addColorRect(
                    CGRect(x: pierRect.maxX - 5, y: pierRect.minY, width: 5, height: pierRect.height),
                    color: hex(0x1E222A, alpha: 0.45),
                    z: -0.3,
                    to: root
                )
                // Flared concrete pier cap bracket.
                let capRect = CGRect(x: cx - pierWidth * 0.85, y: pierTopY - 9, width: pierWidth * 1.7, height: 9)
                addColorRect(capRect, color: hex(0x5B616C), z: -0.2, theme: theme, tintFactor: 0.28, to: root)
                addColorRect(
                    CGRect(x: capRect.minX, y: capRect.minY, width: capRect.width, height: 2),
                    color: hex(0x232730, alpha: 0.6),
                    z: -0.1,
                    to: root
                )
            }
        }

        // Main concrete elevated highway deck slab.
        if roadTopY > slabBottomY + 1 {
            let slabRect = CGRect(x: frame.minX, y: slabBottomY, width: frame.width, height: roadTopY - slabBottomY)
            addTiledTexture(
                CityTextures.overpassConcrete,
                in: slabRect,
                z: 0.0,
                theme: theme,
                to: root,
                tintable: &tintable
            )
            // Underside shadow soffit.
            addColorRect(
                CGRect(x: frame.minX, y: slabBottomY, width: frame.width, height: 4),
                color: hex(0x21252D),
                z: 0.2,
                theme: theme,
                tintFactor: 0.20,
                to: root
            )
            // Asphalt road fascia band.
            addColorRect(
                CGRect(x: frame.minX, y: roadTopY - 6, width: frame.width, height: 6),
                color: hex(0x2C3038),
                z: 0.3,
                theme: theme,
                tintFactor: 0.22,
                to: root
            )
            // Subtle horizontal expansion seams.
            var jx = frame.minX + 74
            while jx < frame.maxX - 24 {
                addColorRect(
                    CGRect(x: jx, y: slabBottomY + 4, width: 2, height: max(4, roadTopY - slabBottomY - 10)),
                    color: hex(0x232730, alpha: 0.55),
                    z: 0.4,
                    to: root
                )
                jx += 82
            }
        }

        // Dashed yellow/white lane markings along the highway parapet band.
        let dashY = max(slabBottomY + 9, roadTopY - 13)
        let dashColor = blendTint(city == .bangkok ? hex(0xF5C23B) : hex(0xE8ECF2), theme: theme, factor: 0.14)
        var dx = frame.minX + 8
        var dashIdx = 0
        while dx < frame.maxX - 10 {
            let dw: CGFloat = 18
            let color = (dashIdx % 2 == 0) ? dashColor : blendTint(hex(0xE8ECF2), theme: theme, factor: 0.14)
            addColorRect(CGRect(x: dx, y: dashY, width: min(dw, frame.maxX - dx - 2), height: 2.5), color: color, z: 0.5, to: root)
            dx += 34
            dashIdx += 1
        }

        // Background guardrail posts & thin steel rail behind vehicles.
        let railY = roadTopY + 5
        addColorRect(
            CGRect(x: frame.minX, y: railY, width: frame.width, height: 2),
            color: hex(0x9BA3B0, alpha: 0.72),
            z: -0.5,
            theme: theme,
            tintFactor: 0.20,
            to: root
        )
        var px = frame.minX + 8
        while px < frame.maxX - 6 {
            addColorRect(
                CGRect(x: px, y: roadTopY - 1, width: 2, height: 8),
                color: hex(0x6D7480, alpha: 0.8),
                z: -0.6,
                theme: theme,
                tintFactor: 0.20,
                to: root
            )
            px += 26
        }

        // Overhead hanging highway streetlamp posts (purely background, z < 0).
        var lampX = frame.minX + 46
        while lampX < frame.maxX - 36 {
            let lamp = makeHighwayStreetlamp(x: lampX, baseY: roadTopY, theme: theme)
            lamp.zPosition = -1.2
            root.addChild(lamp)
            decor.append(lamp)
            lampX += 118 + rng.cgFloat(in: 0...28)
        }

        // Bumper-to-bumper city-specific jumpable vehicles.
        // Tight bumper gaps (5...9 pt < playerWidth 16 pt) and height deltas <= 4 pt
        // (<= PlayerController.autoStepTolerance 6 pt) prevent unfair wall-hit deaths.
        var cursorX = frame.minX + 4
        let maxEndX = frame.maxX - 4
        var vehicleIndex = 0

        while cursorX + 34 <= maxEndX {
            let remaining = maxEndX - cursorX
            let spec = pickVehicleSpec(city: city, index: vehicleIndex, remaining: remaining, rng: &rng)
            guard spec.width >= 30 else { break }

            let carVisualBottomY = roadTopY - 2
            let carTopY = topY + spec.topOffsetFromMaxY
            let carSolidBottomY = baseSlabRect.maxY
            if carTopY > carSolidBottomY + 2 {
                solidRects.append(CGRect(x: cursorX, y: carSolidBottomY, width: spec.width, height: carTopY - carSolidBottomY))
            }

            let vehicleNode = buildVehicleNode(
                x: cursorX,
                bottomY: carVisualBottomY,
                topY: carTopY,
                spec: spec,
                theme: theme,
                rng: &rng
            )
            vehicleNode.zPosition = 1.0
            root.addChild(vehicleNode)
            decor.append(vehicleNode)

            let gap = rng.cgFloat(in: 5...9)
            cursorX += spec.width + gap
            vehicleIndex += 1
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: solidRects,
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 3. Bangkok Night Market

    /// Warm charcoal shophouse facade packed with glowing neon signs, colorful slanted
    /// corrugated awnings, sagging black overhead power-wire arcs, and roof fairy lights.
    public static func buildBangkokNightMarket(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4E49_4748)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Shophouse base concrete/charcoal facade.
        addTiledTexture(
            CityTextures.shophouseWall,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Crisp concrete parapet trim along walkable frame.maxY.
        addColorRect(
            CGRect(x: frame.minX, y: topY - 4, width: frame.width, height: 4),
            color: hex(0x6D707A),
            z: 0.9,
            theme: theme,
            tintFactor: 0.22,
            to: root
        )
        addColorRect(
            CGRect(x: frame.minX, y: topY - 6, width: frame.width, height: 2),
            color: hex(0x212329),
            z: 0.85,
            to: root
        )

        // Upper recessed storefront windows.
        let winY = topY - 28
        if winY > frame.minY + 12 {
            var wx = frame.minX + 16
            while wx + 22 < frame.maxX - 12 {
                let lit = rng.bool(chance: 0.72)
                addColorRect(CGRect(x: wx - 1, y: winY - 1, width: 24, height: 15), color: hex(0x181A20), z: 0.4, to: root)
                addColorRect(
                    CGRect(x: wx, y: winY, width: 22, height: 13),
                    color: lit ? hex(0xE8A849, alpha: 0.88) : hex(0x242A36),
                    z: 0.5,
                    to: root
                )
                if lit {
                    addColorRect(CGRect(x: wx + 10, y: winY, width: 2, height: 13), color: hex(0x2D241C), z: 0.6, to: root)
                }
                wx += 38 + rng.cgFloat(in: 0...14)
            }
        }

        // Row of colorful slanted corrugated metal awnings along mid-level.
        let awningPalette: [(UInt32, UInt32)] = [
            (0x1DA39E, 0x157470), // teal
            (0xE85C52, 0xB83C34), // coral
            (0xE8B230, 0xBA8618), // mustard
            (0x2C64B8, 0x1D4482)  // cobalt
        ]
        let awningTopY = topY - 36
        if awningTopY - 20 > frame.minY + 6 {
            var ax = frame.minX + 6
            var awningIdx = rng.int(in: 0..<awningPalette.count)
            while ax + 34 < frame.maxX - 4 {
                let aw = min(rng.cgFloat(in: 44...64), frame.maxX - ax - 6)
                guard aw >= 28 else { break }
                let (brightHex, darkHex) = awningPalette[awningIdx % awningPalette.count]
                let bayH: CGFloat = 46
                let bayBottom = max(frame.minY, awningTopY - bayH)

                // Recessed warm glowing market stall opening beneath awning.
                if awningTopY - 14 > bayBottom + 4 {
                    addColorRect(
                        CGRect(x: ax + 2, y: bayBottom, width: aw - 4, height: awningTopY - 14 - bayBottom),
                        color: hex(0x21191A),
                        z: 0.3,
                        to: root
                    )
                    addColorRect(
                        CGRect(x: ax + 5, y: bayBottom + 6, width: aw - 10, height: max(4, awningTopY - 22 - bayBottom)),
                        color: hex(0xFFB357, alpha: 0.42),
                        z: 0.35,
                        to: root
                    )
                    // Stall counter ledge.
                    addColorRect(
                        CGRect(x: ax + 2, y: bayBottom + 4, width: aw - 4, height: 3),
                        color: hex(0x7B5B44),
                        z: 0.45,
                        to: root
                    )
                }

                // Slanted awning polygon + corrugated vertical stripes.
                let awningNode = buildCorrugatedAwning(
                    x: ax,
                    topY: awningTopY,
                    width: aw,
                    height: 14,
                    bright: blendTint(hex(brightHex), theme: theme, factor: 0.14),
                    dark: blendTint(hex(darkHex), theme: theme, factor: 0.18)
                )
                awningNode.zPosition = 1.0
                root.addChild(awningNode)

                ax += aw + rng.cgFloat(in: 4...10)
                awningIdx += 1
            }
        }

        // Vivid neon signage panels (vertical & horizontal glowing shop signs).
        let neonColors: [UInt32] = [0xFF2EA6, 0x00F0FF, 0xFFB830, 0x7CFF5B, 0xFF5252]
        var sx = frame.minX + 12
        var signIdx = rng.int(in: 0..<neonColors.count)
        while sx < frame.maxX - 24 {
            let isVertical = rng.bool(chance: 0.55)
            let neonHex = neonColors[signIdx % neonColors.count]
            let sw: CGFloat = isVertical ? 14 : rng.cgFloat(in: 30...46)
            let sh: CGFloat = isVertical ? rng.cgFloat(in: 36...52) : 14
            let sy = isVertical ? (topY - 62) : (topY - 26 - rng.cgFloat(in: 0...4))
            if sx + sw < frame.maxX - 6 && sy > frame.minY + 8 {
                let signNode = buildNeonSign(
                    rect: CGRect(x: sx, y: sy, width: sw, height: sh),
                    color: hex(neonHex),
                    isVertical: isVertical,
                    pulse: signIdx % 2 == 0,
                    phase: rng.double(in: 0.0...1.6)
                )
                signNode.zPosition = 1.5
                root.addChild(signNode)
                decor.append(signNode)
            }
            sx += sw + rng.cgFloat(in: 24...44)
            signIdx += 1
        }

        // Iconic sagging black overhead power-wire arcs behind the roof edge.
        let wiresNode = buildSaggingPowerWires(frame: frame, rng: &rng)
        wiresNode.zPosition = -1.1
        root.addChild(wiresNode)
        decor.append(wiresNode)

        // Warm fairy-light bulbs strung right along the roof edge.
        let lightsNode = buildFairyLightString(
            minX: frame.minX + 6,
            maxX: frame.maxX - 6,
            topY: topY - 4,
            rng: &rng
        )
        lightsNode.zPosition = 1.6
        root.addChild(lightsNode)
        decor.append(lightsNode)

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 4. Bangkok BTS Viaduct

    /// Sleek elevated concrete Skytrain rail beam with expansion joints, heavy T-shaped
    /// pillars down to `frame.minY`, crisp yellow safety edge stripe, overhead gantry
    /// arches, and periodic green/blue platform indicator lights.
    public static func buildBangkokBTSViaduct(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4254_5356)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let flangeBottomY = max(frame.minY, topY - 24)
        let girderBottomY = max(frame.minY, topY - 48)

        // Heavy T-shaped concrete pillars extending all the way down to frame.minY.
        if girderBottomY > frame.minY + 4 {
            let usableW = max(1, frame.width - 72)
            let pillarCount = max(1, Int(ceil(usableW / 145)))
            let step = pillarCount == 1 ? 0 : usableW / CGFloat(pillarCount - 1)

            for i in 0..<pillarCount {
                let cx = pillarCount == 1
                    ? frame.midX
                    : (frame.minX + 36 + CGFloat(i) * step)
                let shaftW: CGFloat = 26
                let shaftRect = CGRect(x: cx - shaftW * 0.5, y: frame.minY, width: shaftW, height: girderBottomY - frame.minY)
                addTiledTexture(
                    CityTextures.btsConcrete,
                    in: shaftRect,
                    z: -0.3,
                    theme: theme,
                    to: root,
                    tintable: &tintable
                )
                // Center vertical recessed flute + side shadow.
                addColorRect(
                    CGRect(x: cx - 3, y: shaftRect.minY, width: 6, height: shaftRect.height),
                    color: hex(0x525861, alpha: 0.42),
                    z: -0.2,
                    to: root
                )
                addColorRect(
                    CGRect(x: shaftRect.maxX - 4, y: shaftRect.minY, width: 4, height: shaftRect.height),
                    color: hex(0x2B2F36, alpha: 0.45),
                    z: -0.2,
                    to: root
                )

                // Flared T-shaped concrete head cap.
                let capW: CGFloat = 68
                let capRect = CGRect(x: cx - capW * 0.5, y: girderBottomY - 14, width: capW, height: 14)
                addColorRect(capRect, color: hex(0x9BA1AA), z: -0.1, theme: theme, tintFactor: 0.24, to: root)
                // Tapered under-step for strong T-pillar silhouette.
                addColorRect(
                    CGRect(x: cx - capW * 0.36, y: girderBottomY - 22, width: capW * 0.72, height: 8),
                    color: hex(0x828891),
                    z: -0.15,
                    theme: theme,
                    tintFactor: 0.26,
                    to: root
                )
                // Shadow lip directly beneath girder.
                addColorRect(
                    CGRect(x: capRect.minX, y: capRect.maxY - 3, width: capRect.width, height: 3),
                    color: hex(0x32363E, alpha: 0.55),
                    z: 0.0,
                    to: root
                )
            }
        }

        // Lower box girder concrete beam.
        if flangeBottomY > girderBottomY + 1 {
            let girderRect = CGRect(x: frame.minX, y: girderBottomY, width: frame.width, height: flangeBottomY - girderBottomY)
            addTiledTexture(
                CityTextures.btsConcrete,
                in: girderRect,
                z: 0.2,
                theme: theme,
                to: root,
                tintable: &tintable
            )
            addColorRect(
                CGRect(x: frame.minX, y: girderBottomY, width: frame.width, height: 4),
                color: hex(0x3E434D),
                z: 0.35,
                theme: theme,
                tintFactor: 0.20,
                to: root
            )
        }

        // Upper sleek rail deck flange.
        let flangeRect = CGRect(x: frame.minX, y: flangeBottomY, width: frame.width, height: topY - flangeBottomY)
        addTiledTexture(
            CityTextures.btsConcrete,
            in: flangeRect,
            z: 0.5,
            theme: theme,
            to: root,
            tintable: &tintable
        )
        addColorRect(
            CGRect(x: frame.minX, y: flangeBottomY, width: frame.width, height: 3),
            color: hex(0x454B54),
            z: 0.6,
            theme: theme,
            tintFactor: 0.20,
            to: root
        )

        // Crisp expansion joints along deck & box girder.
        var jx = frame.minX + 64
        while jx < frame.maxX - 24 {
            addColorRect(
                CGRect(x: jx, y: girderBottomY + 4, width: 2, height: max(4, topY - girderBottomY - 8)),
                color: hex(0x323740, alpha: 0.62),
                z: 0.8,
                to: root
            )
            addColorRect(
                CGRect(x: jx + 2, y: girderBottomY + 4, width: 1, height: max(4, topY - girderBottomY - 8)),
                color: hex(0xD4D9E0, alpha: 0.35),
                z: 0.8,
                to: root
            )
            jx += 72 + rng.cgFloat(in: 0...16)
        }

        // Acoustic barrier panel recesses along upper side.
        var rx = frame.minX + 14
        while rx + 26 < frame.maxX - 10 {
            addColorRect(
                CGRect(x: rx, y: topY - 19, width: 22, height: 10),
                color: hex(0x6D7480, alpha: 0.38),
                z: 0.7,
                to: root
            )
            rx += 34
        }

        // Crisp yellow safety edge stripe along walkable frame.maxY.
        let stripeY = topY - 3.5
        addColorRect(
            CGRect(x: frame.minX, y: stripeY, width: frame.width, height: 3.5),
            color: hex(0xF5C428),
            z: 1.4,
            theme: theme,
            tintFactor: 0.08,
            to: root
        )
        // High-contrast dark hazard end dashes.
        for edgeX in [frame.minX + 2, frame.maxX - 18] {
            for i in 0..<3 {
                addColorRect(
                    CGRect(x: edgeX + CGFloat(i) * 6, y: stripeY, width: 3, height: 3.5),
                    color: hex(0x23262B),
                    z: 1.5,
                    to: root
                )
            }
        }

        // Periodic tiny green/blue BTS platform indicator lights.
        var lx = frame.minX + 24
        var lightIdx = 0
        while lx < frame.maxX - 20 {
            let isGreen = (lightIdx % 2 == 0)
            let ledColor = isGreen ? hex(0x2EE88A) : hex(0x38B6FF)
            let glow = addColorRect(
                CGRect(x: lx - 3, y: topY - 15, width: 10, height: 5),
                color: ledColor.withAlphaComponent(0.28),
                z: 1.4,
                to: root
            )
            let core = addColorRect(
                CGRect(x: lx - 1, y: topY - 13.5, width: 6, height: 2),
                color: ledColor,
                z: 1.5,
                to: root
            )
            let delay = rng.double(in: 0.0...1.2)
            let pulse = SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.45, duration: 0.7),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.7)
                ]))
            ])
            core.run(pulse)
            glow.run(pulse)
            decor.append(core)
            lx += 58
            lightIdx += 1
        }

        // Overhead steel gantry arches (purely background, z < 0).
        let gantryContainer = SKNode()
        gantryContainer.zPosition = -1.2
        var gx = frame.minX + 54
        var prevGantryX: CGFloat?
        while gx < frame.maxX - 42 {
            let gantryH: CGFloat = 46
            let colW: CGFloat = 3.5
            let steel = blendTint(hex(0x49515E), theme: theme, factor: 0.24)
            let steelDark = blendTint(hex(0x2B303A), theme: theme, factor: 0.20)
            addColorRect(CGRect(x: gx - 2, y: topY, width: colW, height: gantryH), color: steel, z: 0, to: gantryContainer)
            addColorRect(CGRect(x: gx - 10, y: topY + gantryH - 4, width: 22, height: 4), color: steelDark, z: 0.1, to: gantryContainer)
            addColorRect(CGRect(x: gx - 7, y: topY + gantryH - 12, width: 16, height: 2), color: steel, z: 0.1, to: gantryContainer)
            // Small overhead signal pod.
            addColorRect(CGRect(x: gx + 9, y: topY + gantryH - 7, width: 3, height: 3), color: hex(0x38B6FF, alpha: 0.8), z: 0.2, to: gantryContainer)
            if let prev = prevGantryX {
                // Catenary wire spanning adjacent gantries.
                let wirePath = CGMutablePath()
                let y0 = topY + gantryH - 4
                wirePath.move(to: CGPoint(x: prev, y: y0))
                wirePath.addQuadCurve(to: CGPoint(x: gx, y: y0), control: CGPoint(x: (prev + gx) * 0.5, y: y0 - 7))
                let wire = SKShapeNode(path: wirePath)
                wire.strokeColor = hex(0x1E222A, alpha: 0.72)
                wire.lineWidth = 1.0
                gantryContainer.addChild(wire)
            }
            prevGantryX = gx
            gx += 126
        }
        root.addChild(gantryContainer)
        decor.append(gantryContainer)

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 5. New York Brownstone

    /// Warm terracotta/reddish-brown brick facade with carved stone cornice molding,
    /// tall double-hung sash windows, zig-zag black steel fire-escape landings/ladders,
    /// and a rooftop wooden water tower silhouette peeking behind the edge.
    public static func buildNewYorkBrownstone(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4E59_4252)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Main brownstone brick facade.
        addTiledTexture(
            CityTextures.brownstoneBrick,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Carved limestone/sandstone cornice molding at frame.maxY.
        let corniceBase = blendTint(hex(0x9C8470), theme: theme, factor: 0.24)
        let corniceLite = blendTint(hex(0xC2AE99), theme: theme, factor: 0.18)
        let corniceDark = blendTint(hex(0x47332A), theme: theme, factor: 0.20)
        addColorRect(CGRect(x: frame.minX - 3, y: topY - 4, width: frame.width + 6, height: 4), color: corniceLite, z: 1.0, to: root)
        addColorRect(CGRect(x: frame.minX - 2, y: topY - 11, width: frame.width + 4, height: 7), color: corniceBase, z: 0.95, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 14, width: frame.width, height: 3), color: corniceDark, z: 0.9, to: root)

        // Decorative dentil brackets under cornice.
        var dx = frame.minX + 6
        while dx < frame.maxX - 6 {
            addColorRect(CGRect(x: dx, y: topY - 16, width: 4, height: 3), color: corniceBase, z: 0.92, to: root)
            dx += 12
        }

        // Stone belt courses separating apartment floors.
        for courseOffset in [CGFloat(72), CGFloat(130)] {
            let cy = topY - courseOffset
            if cy > frame.minY + 8 {
                addColorRect(
                    CGRect(x: frame.minX, y: cy, width: frame.width, height: 4),
                    color: corniceBase,
                    z: 0.5,
                    to: root
                )
                addColorRect(
                    CGRect(x: frame.minX, y: cy - 2, width: frame.width, height: 2),
                    color: corniceDark,
                    z: 0.45,
                    to: root
                )
            }
        }

        // Tall double-hung sash windows in 2 visible rows.
        let winW: CGFloat = 18
        let winH: CGFloat = 34
        let spacing: CGFloat = 38
        let startX = frame.minX + 20
        var columnXs: [CGFloat] = []
        var colX = startX
        while colX + winW < frame.maxX - 16 {
            columnXs.append(colX)
            colX += spacing
        }

        for rowOffset in [CGFloat(60), CGFloat(118)] {
            let wy = topY - rowOffset
            guard wy > frame.minY + 8 else { continue }
            for wx in columnXs {
                buildBrownstoneWindow(
                    rect: CGRect(x: wx, y: wy, width: winW, height: winH),
                    lit: rng.bool(chance: 0.62),
                    lintelColor: corniceBase,
                    sillColor: corniceLite,
                    to: root
                )
            }
        }

        // Iconic zig-zag black steel fire-escape ladder & balcony landings.
        if columnXs.count >= 2 && topY - 126 > frame.minY + 4 {
            let startIdx = rng.int(in: 0..<max(1, columnXs.count - 1))
            let leftBayX = columnXs[startIdx] - 8
            let rightBayX = (startIdx + 1 < columnXs.count)
                ? columnXs[startIdx + 1] + winW + 8
                : columnXs[startIdx] + winW + 20
            let fireEscape = buildFireEscape(
                minX: leftBayX,
                maxX: min(frame.maxX - 6, rightBayX),
                upperY: topY - 64,
                lowerY: topY - 122
            )
            fireEscape.zPosition = 1.4
            root.addChild(fireEscape)
            decor.append(fireEscape)
        }

        // Rooftop wooden water tower on steel stilts peeking behind the roof edge.
        if frame.width >= 112 {
            let towerX = frame.minX + frame.width * rng.cgFloat(in: 0.24...0.78)
            let waterTower = makeRooftopWaterTower(centerX: towerX, baseY: topY, theme: theme)
            waterTower.zPosition = -1.3
            root.addChild(waterTower)
            decor.append(waterTower)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 6. Times Square Deck

    /// Dark modern steel frame plastered with glowing animated-feel pixel billboards
    /// and a crisp illuminated marquee strip along `frame.maxY`.
    public static func buildTimesSquareDeck(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x5449_4D45)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Dark modern steel panel frame.
        addTiledTexture(
            CityTextures.steelFacade,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Vertical structural steel I-beams.
        var bx = frame.minX + 6
        while bx < frame.maxX - 6 {
            addColorRect(
                CGRect(x: bx, y: frame.minY, width: 4, height: frame.height - 10),
                color: hex(0x1E232D),
                z: 0.35,
                to: root
            )
            bx += 68
        }

        // Crisp illuminated edge marquee strip along frame.maxY.
        let marqueeH: CGFloat = 10
        addColorRect(
            CGRect(x: frame.minX, y: topY - marqueeH, width: frame.width, height: marqueeH),
            color: hex(0x141720),
            z: 1.3,
            to: root
        )
        addColorRect(
            CGRect(x: frame.minX, y: topY - 2, width: frame.width, height: 2),
            color: theme.accent,
            z: 1.5,
            to: root
        )
        addColorRect(
            CGRect(x: frame.minX, y: topY - marqueeH, width: frame.width, height: 1.5),
            color: hex(0xFFCC44),
            z: 1.45,
            to: root
        )
        var mx = frame.minX + 6
        var bulbIdx = 0
        while mx < frame.maxX - 6 {
            let bulbColor = (bulbIdx % 3 == 0) ? theme.accent : (bulbIdx % 3 == 1 ? hex(0xFFF3B0) : hex(0xFF47B8))
            let bulb = addColorRect(CGRect(x: mx, y: topY - 6.5, width: 3, height: 3), color: bulbColor, z: 1.55, to: root)
            if bulbIdx % 2 == 0 {
                bulb.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.35, duration: 0.38),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.38)
                ])))
            }
            mx += 11
            bulbIdx += 1
        }

        // Grid of vivid glowing pixel billboards.
        let posterPalette: [UInt32] = [
            0x00E8FF, 0xFF2EA6, 0xFFD026, 0x2AF58C, 0xFF4E50, 0x8A5CFF
        ]
        var cx = frame.minX + 10
        var posterIdx = rng.int(in: 0..<posterPalette.count)
        while cx + 44 < frame.maxX - 6 {
            let colW = min(rng.cgFloat(in: 52...82), frame.maxX - cx - 8)
            guard colW >= 40 else { break }

            // Upper large billboard.
            let upperH: CGFloat = rng.cgFloat(in: 42...56)
            let upperY = topY - marqueeH - 6 - upperH
            if upperY > frame.minY + 8 {
                let primaryHex = posterPalette[posterIdx % posterPalette.count]
                let accentHex = posterPalette[(posterIdx + 2) % posterPalette.count]
                let bb = buildPixelBillboard(
                    rect: CGRect(x: cx, y: upperY, width: colW, height: upperH),
                    primary: hex(primaryHex),
                    secondary: hex(accentHex),
                    style: posterIdx % 4,
                    phase: rng.double(in: 0.0...1.8)
                )
                bb.zPosition = 1.0
                root.addChild(bb)
                decor.append(bb)

                // Lower secondary billboard / ticker screen.
                let lowerH: CGFloat = rng.cgFloat(in: 28...40)
                let lowerY = upperY - 8 - lowerH
                if lowerY > frame.minY + 8 {
                    let p2 = posterPalette[(posterIdx + 1) % posterPalette.count]
                    let a2 = posterPalette[(posterIdx + 4) % posterPalette.count]
                    let bb2 = buildPixelBillboard(
                        rect: CGRect(x: cx, y: lowerY, width: colW, height: lowerH),
                        primary: hex(p2),
                        secondary: hex(a2),
                        style: (posterIdx + 2) % 4,
                        phase: rng.double(in: 0.0...1.8)
                    )
                    bb2.zPosition = 1.0
                    root.addChild(bb2)
                    decor.append(bb2)
                }
            }

            cx += colW + 8
            posterIdx += 1
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 7. District Tint Accent (City Architectural Facades)

    /// Distinct architectural facades, city-colored cornice trim from
    /// `city.profile.skyAccentHex`, and tailored window/rooftop details so all
    /// 6 district cities read immediately differently across every theme.
    public static func buildDistrictTintAccent(
        frame: CGRect,
        city: GameCity,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ Int(city.profile.skyAccentHex & 0xFFFF_FFFF))
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let accentColor = hex(city.profile.skyAccentHex)

        // Base tiled architectural texture (harmonizes with theme tint).
        let baseTexture: SKTexture = (city == .london) ? CityTextures.londonBrick : CityTextures.districtConcrete
        addTiledTexture(
            baseTexture,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        var customWindowsBuilt = false

        // City-specific architectural facade, roofline props, and window treatment.
        switch city {
        case .shanghai:
            // Sleek cyan/teal glass curtain wall with warm neon accent bands & rooftop spire fins.
            addColorRect(
                frame,
                color: hex(0x0F2B3D, alpha: 0.72),
                z: 0.2,
                theme: theme,
                tintFactor: 0.18,
                to: root
            )
            // Subtle glossy diagonal-stepped glass sheen bands.
            var sheenX = frame.minX + 14
            while sheenX < frame.maxX - 18 {
                addColorRect(
                    CGRect(x: sheenX, y: frame.minY, width: 10, height: frame.height - 10),
                    color: hex(0x66EEFF, alpha: 0.09),
                    z: 0.25,
                    to: root
                )
                sheenX += 56
            }
            // Crisp cyan/teal vertical curtain-wall mullions.
            var mx = frame.minX + 14
            while mx < frame.maxX - 8 {
                addColorRect(
                    CGRect(x: mx, y: frame.minY, width: 2, height: frame.height - 10),
                    color: hex(0x16D4EE, alpha: 0.42),
                    z: 0.4,
                    to: root
                )
                mx += 26
            }
            // Horizontal warm neon accent bands across spandrels.
            let neonBands: [(CGFloat, UInt32)] = [(30, 0xFF8A3D), (76, 0xFF5FA2), (122, 0xFFD060)]
            for (offset, neonHex) in neonBands {
                let by = topY - offset
                guard by > frame.minY + 10 else { continue }
                let halo = addColorRect(
                    CGRect(x: frame.minX, y: by - 2, width: frame.width, height: 6),
                    color: hex(neonHex, alpha: 0.22),
                    z: 0.45,
                    to: root
                )
                let band = addColorRect(
                    CGRect(x: frame.minX, y: by, width: frame.width, height: 2),
                    color: hex(neonHex, alpha: 0.90),
                    z: 0.5,
                    to: root
                )
                let pulse = SKAction.sequence([
                    SKAction.wait(forDuration: rng.double(in: 0.0...1.2)),
                    SKAction.repeatForever(SKAction.sequence([
                        SKAction.fadeAlpha(to: 0.55, duration: 0.85),
                        SKAction.fadeAlpha(to: 1.0, duration: 0.85)
                    ]))
                ])
                halo.run(pulse)
                band.run(pulse)
                decor.append(band)
            }
            // Rooftop metallic spire fins peeking behind topY.
            let spires = buildShanghaiSpireFins(frame: frame, theme: theme, rng: &rng)
            spires.zPosition = -0.6
            root.addChild(spires)
            decor.append(spires)

        case .london:
            // Classic muted red brick facade (CityTextures.londonBrick) with slate mansard band,
            // black wrought-iron window trim, Juliet balconies, and terracotta chimney pots.
            customWindowsBuilt = true
            let mansardColor = blendTint(hex(0x28303B), theme: theme, factor: 0.22)
            let stoneColor = blendTint(hex(0xC9C1B2), theme: theme, factor: 0.20)
            addColorRect(
                CGRect(x: frame.minX, y: topY - 16, width: frame.width, height: 12),
                color: mansardColor.withAlphaComponent(0.90),
                z: 0.35,
                to: root
            )
            // Pale Portland stone string courses between stories.
            for courseOffset in [CGFloat(18), CGFloat(66), CGFloat(114)] {
                let cy = topY - courseOffset
                if cy > frame.minY + 6 {
                    addColorRect(
                        CGRect(x: frame.minX, y: cy, width: frame.width, height: 3),
                        color: stoneColor.withAlphaComponent(0.75),
                        z: 0.42,
                        to: root
                    )
                }
            }
            // Classic Georgian sash windows with black wrought-iron trim & Juliet balcony rails.
            let winW: CGFloat = 18
            let winH: CGFloat = 24
            var wy = topY - 56
            var rowIdx = 0
            while wy > max(frame.minY + 12, topY - 150) {
                var wx = frame.minX + 18
                while wx + winW < frame.maxX - 14 {
                    buildLondonIronWindow(
                        rect: CGRect(x: wx, y: wy, width: winW, height: winH),
                        lit: rng.bool(chance: 0.62),
                        addBalcony: rowIdx == 0,
                        stoneColor: stoneColor,
                        to: root
                    )
                    wx += 38
                }
                wy -= 48
                rowIdx += 1
            }
            // Brick chimney stacks with terracotta pots peeking behind topY.
            let chimneys = buildLondonChimneys(frame: frame, theme: theme, rng: &rng)
            chimneys.zPosition = -0.6
            root.addChild(chimneys)
            decor.append(chimneys)

        case .sanFrancisco:
            // Pastel Victorian painted-ladies vertical siding strips (sage/slate/cream/dusty-rose)
            // with ornate bay window trims.
            customWindowsBuilt = true
            let pastelPalette: [UInt32] = [0x8FB19D, 0x7A97B2, 0xEFE4CC, 0xC99094]
            let trimWhite = blendTint(hex(0xF6F2E8), theme: theme, factor: 0.16)
            let bayW: CGFloat = 46
            var bx = frame.minX
            var bayIdx = rng.int(in: 0..<pastelPalette.count)
            while bx < frame.maxX - 1 {
                let w = min(bayW, frame.maxX - bx)
                let baseHex = pastelPalette[bayIdx % pastelPalette.count]
                let sidingColor = blendTint(hex(baseHex), theme: theme, factor: 0.22)
                addColorRect(
                    CGRect(x: bx, y: frame.minY, width: w, height: frame.height - 9),
                    color: sidingColor.withAlphaComponent(0.92),
                    z: 0.25,
                    to: root
                )
                // Crisp vertical corner pilaster separating adjoining townhouses.
                addColorRect(
                    CGRect(x: bx, y: frame.minY, width: 2.5, height: frame.height - 9),
                    color: trimWhite,
                    z: 0.4,
                    to: root
                )
                // Subtle horizontal clapboard siding shadow lines.
                var sy = topY - 22
                while sy > max(frame.minY + 4, topY - 140) {
                    addColorRect(
                        CGRect(x: bx + 2.5, y: sy, width: max(0, w - 2.5), height: 1),
                        color: hex(0x28323B, alpha: 0.14),
                        z: 0.3,
                        to: root
                    )
                    sy -= 7
                }
                // Cream dentil cornice strip under roofline.
                addColorRect(
                    CGRect(x: bx, y: topY - 14, width: w, height: 5),
                    color: trimWhite,
                    z: 0.5,
                    to: root
                )
                var dx = bx + 4
                while dx < bx + w - 4 {
                    addColorRect(
                        CGRect(x: dx, y: topY - 17, width: 2.5, height: 3),
                        color: trimWhite,
                        z: 0.52,
                        to: root
                    )
                    dx += 7
                }
                // Ornate projecting bay window stack if bay is wide enough.
                if w >= 30 {
                    let bayWinW = min(28, w - 12)
                    let bayWinX = bx + (w - bayWinW) * 0.5
                    var wy = topY - 54
                    while wy > max(frame.minY + 14, topY - 142) {
                        buildSFBayWindow(
                            rect: CGRect(x: bayWinX, y: wy, width: bayWinW, height: 24),
                            lit: rng.bool(chance: 0.65),
                            trimColor: trimWhite,
                            to: root
                        )
                        wy -= 44
                    }
                    // Tiny Victorian decorative crest peeking above roofline.
                    let crest = addColorRect(
                        CGRect(x: bayWinX + 2, y: topY, width: bayWinW - 4, height: 5),
                        color: trimWhite.withAlphaComponent(0.92),
                        z: -0.55,
                        to: root
                    )
                    decor.append(crest)
                }
                bx += w
                bayIdx += 1
            }

        case .losAngeles:
            // Sunlit stucco low-rise walls with retro strip signage & tiny swaying palm silhouettes.
            addColorRect(
                frame,
                color: hex(0xE8D2B5, alpha: 0.80),
                z: 0.2,
                theme: theme,
                tintFactor: 0.24,
                to: root
            )
            // Mid-century horizontal sunset stripes along upper facade.
            let stripes: [(CGFloat, CGFloat, UInt32)] = [
                (14, 3.5, 0xFF7849),
                (19, 2.5, 0xF7B84B),
                (23, 2.0, 0x2EC4B6)
            ]
            for (offset, sh, sHex) in stripes {
                let sy = topY - offset
                if sy > frame.minY + 4 {
                    addColorRect(
                        CGRect(x: frame.minX, y: sy, width: frame.width, height: sh),
                        color: hex(sHex),
                        z: 0.42,
                        theme: theme,
                        tintFactor: 0.14,
                        to: root
                    )
                }
            }
            // Retro strip signage boards mounted along the low-rise storefront band.
            let signPalette: [(UInt32, UInt32)] = [
                (0x2EC4B6, 0xFFF2D6),
                (0xFF5A5F, 0xFFE68A),
                (0xF7B84B, 0x1E2A3A)
            ]
            var sx = frame.minX + 16
            var signIdx = rng.int(in: 0..<signPalette.count)
            let signY = topY - 46
            if signY > frame.minY + 12 {
                while sx + 48 < frame.maxX - 12 {
                    let sw = min(rng.cgFloat(in: 54...76), frame.maxX - sx - 12)
                    let (bgHex, fgHex) = signPalette[signIdx % signPalette.count]
                    let sign = buildLARetroSign(
                        rect: CGRect(x: sx, y: signY, width: sw, height: 15),
                        bg: hex(bgHex),
                        fg: hex(fgHex)
                    )
                    sign.zPosition = 0.9
                    root.addChild(sign)
                    decor.append(sign)
                    sx += sw + rng.cgFloat(in: 24...42)
                    signIdx += 1
                }
            }
            // Tiny swaying palm silhouettes peeking behind the roofline.
            var palmX = frame.minX + 32
            while palmX < frame.maxX - 24 {
                let palm = makeSwayingPalmSilhouette(
                    base: CGPoint(x: palmX, y: topY - 2),
                    height: rng.cgFloat(in: 30...42),
                    lean: rng.cgFloat(in: -7...7),
                    theme: theme,
                    phase: rng.double(in: 0.0...1.6)
                )
                palm.zPosition = -0.65
                root.addChild(palm)
                decor.append(palm)
                palmX += rng.cgFloat(in: 82...118)
            }

        case .barcelona:
            // Warm terracotta stucco walls with colorful mosaic tile cornice band & arched windows.
            customWindowsBuilt = true
            addColorRect(
                frame,
                color: hex(0xCC7B58, alpha: 0.78),
                z: 0.2,
                theme: theme,
                tintFactor: 0.22,
                to: root
            )
            // Warm sandstone floor divider course.
            if topY - 68 > frame.minY + 6 {
                addColorRect(
                    CGRect(x: frame.minX, y: topY - 68, width: frame.width, height: 4),
                    color: hex(0xE8D2B0, alpha: 0.72),
                    z: 0.35,
                    theme: theme,
                    tintFactor: 0.18,
                    to: root
                )
            }
            // Colorful trencadis mosaic tile cornice band.
            let mosaicColors: [UInt32] = [0x2FD3B2, 0x2D6CC0, 0xF6BE35, 0xE85F47, 0xF5EFE0]
            let bandY = topY - 19
            addColorRect(
                CGRect(x: frame.minX, y: bandY - 1, width: frame.width, height: 10),
                color: hex(0x3D261C, alpha: 0.65),
                z: 0.45,
                to: root
            )
            var tx = frame.minX + 2
            var tileIdx = rng.int(in: 0..<mosaicColors.count)
            while tx + 6 < frame.maxX - 1 {
                let topTile = hex(mosaicColors[tileIdx % mosaicColors.count])
                let botTile = hex(mosaicColors[(tileIdx + 2) % mosaicColors.count])
                addColorRect(CGRect(x: tx, y: bandY + 4, width: 6, height: 4), color: topTile, z: 0.5, theme: theme, tintFactor: 0.10, to: root)
                addColorRect(CGRect(x: tx + 1, y: bandY, width: 5, height: 3.5), color: botTile, z: 0.5, theme: theme, tintFactor: 0.10, to: root)
                tx += 8
                tileIdx += 1
            }
            // Arched Mediterranean windows with cream voussoir trim & wrought-iron balconies.
            let archW: CGFloat = 18
            let archH: CGFloat = 24
            var wy = topY - 56
            while wy > max(frame.minY + 12, topY - 148) {
                var wx = frame.minX + 18
                while wx + archW < frame.maxX - 14 {
                    buildBarcelonaArchedWindow(
                        rect: CGRect(x: wx, y: wy, width: archW, height: archH),
                        lit: rng.bool(chance: 0.66),
                        theme: theme,
                        to: root
                    )
                    wx += 38
                }
                wy -= 46
            }

        case .newDelhi:
            // Warm sandstone walls with decorative scalloped cornice bands & festive triangular bunting flags!
            customWindowsBuilt = true
            addColorRect(
                frame,
                color: hex(0xD4905B, alpha: 0.80),
                z: 0.2,
                theme: theme,
                tintFactor: 0.22,
                to: root
            )
            // Carved red-sandstone belt courses.
            let redSandstone = blendTint(hex(0xA34936), theme: theme, factor: 0.20)
            let creamSandstone = blendTint(hex(0xF0CFA0), theme: theme, factor: 0.18)
            for offset in [CGFloat(22), CGFloat(72), CGFloat(122)] {
                let cy = topY - offset
                if cy > frame.minY + 6 {
                    addColorRect(CGRect(x: frame.minX, y: cy, width: frame.width, height: 4), color: redSandstone, z: 0.38, to: root)
                    addColorRect(CGRect(x: frame.minX, y: cy + 4, width: frame.width, height: 1.5), color: creamSandstone, z: 0.4, to: root)
                }
            }
            // Decorative scalloped cornice band along topY - 18.
            let scallopY = topY - 18
            var scx = frame.minX + 2
            while scx + 10 < frame.maxX - 1 {
                addColorRect(CGRect(x: scx, y: scallopY + 4, width: 10, height: 5), color: creamSandstone, z: 0.48, to: root)
                addColorRect(CGRect(x: scx + 1.5, y: scallopY + 1.5, width: 7, height: 3), color: redSandstone, z: 0.49, to: root)
                addColorRect(CGRect(x: scx + 3.5, y: scallopY, width: 3, height: 2), color: hex(0xFFD060), z: 0.5, to: root)
                scx += 12
            }
            // Arched jharokha-style sandstone window frames.
            let jw: CGFloat = 20
            let jh: CGFloat = 24
            var wy = topY - 58
            while wy > max(frame.minY + 12, topY - 150) {
                var wx = frame.minX + 18
                while wx + jw < frame.maxX - 14 {
                    buildDelhiJharokhaWindow(
                        rect: CGRect(x: wx, y: wy, width: jw, height: jh),
                        lit: rng.bool(chance: 0.70),
                        trim: creamSandstone,
                        archAccent: redSandstone,
                        to: root
                    )
                    wx += 40
                }
                wy -= 48
            }
            // Festive triangular bunting flags strung along the roofline!
            let bunting = buildFestiveBuntingFlags(
                minX: frame.minX + 4,
                maxX: frame.maxX - 4,
                topY: topY - 4,
                rng: &rng
            )
            bunting.zPosition = 1.45
            root.addChild(bunting)
            decor.append(bunting)

        case .beijing, .newYork, .bangkok:
            break
        }

        // City-colored cornice trim right under frame.maxY.
        addColorRect(
            CGRect(x: frame.minX, y: topY - 4, width: frame.width, height: 4),
            color: accentColor,
            z: 1.2,
            theme: theme,
            tintFactor: 0.14,
            to: root
        )
        addColorRect(
            CGRect(x: frame.minX, y: topY - 9, width: frame.width, height: 5),
            color: hex(0x222630, alpha: 0.85),
            z: 1.0,
            to: root
        )
        // Subtle glowing edge accent dashes along cornice.
        var ex = frame.minX + 12
        while ex < frame.maxX - 16 {
            let dot = addColorRect(
                CGRect(x: ex, y: topY - 7.5, width: 8, height: 2),
                color: accentColor.withAlphaComponent(0.75),
                z: 1.25,
                to: root
            )
            decor.append(dot)
            ex += 36
        }

        // Default lit window grid for cities without custom window builders (.shanghai, .losAngeles).
        if !customWindowsBuilt {
            let winW: CGFloat = (city == .shanghai) ? 14 : 18
            let winH: CGFloat = (city == .shanghai) ? 24 : 18
            let stepX: CGFloat = (city == .shanghai) ? 26 : 36
            let stepY: CGFloat = 38
            let startOffset: CGFloat = (city == .losAngeles) ? 58 : 26
            var wy = topY - startOffset - winH
            while wy > max(frame.minY + 12, topY - 148) {
                var wx = frame.minX + 18
                while wx + winW < frame.maxX - 14 {
                    let lit = rng.bool(chance: 0.65)
                    addColorRect(CGRect(x: wx - 1, y: wy - 1, width: winW + 2, height: winH + 2), color: hex(0x161922, alpha: 0.78), z: 0.6, to: root)
                    let fill: UIColor = lit
                        ? (city == .shanghai && rng.bool(chance: 0.42) ? accentColor.withAlphaComponent(0.84) : hex(0xFFD685, alpha: 0.88))
                        : (city == .shanghai ? hex(0x13384D, alpha: 0.92) : hex(0x232B3A, alpha: 0.9))
                    addColorRect(CGRect(x: wx, y: wy, width: winW, height: winH), color: fill, z: 0.7, to: root)
                    if lit {
                        addColorRect(CGRect(x: wx, y: wy + winH * 0.5, width: winW, height: 1.5), color: hex(0x26201A, alpha: 0.55), z: 0.8, to: root)
                    }
                    wx += stepX
                }
                wy -= stepY
            }
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - District Facade Sub-Builders

    private static func buildShanghaiSpireFins(
        frame: CGRect,
        theme: ThemePalette,
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        let metal = blendTint(hex(0x3B586E), theme: theme, factor: 0.22)
        let cyan = hex(0x00E5FF)
        var fx = frame.minX + 36
        while fx < frame.maxX - 28 {
            let finH = rng.cgFloat(in: 18...32)
            addColorRect(CGRect(x: fx - 6, y: frame.maxY, width: 12, height: finH * 0.45), color: metal, z: 0, to: node)
            addColorRect(CGRect(x: fx - 3, y: frame.maxY + finH * 0.42, width: 6, height: finH * 0.36), color: metal, z: 0.02, to: node)
            addColorRect(CGRect(x: fx - 1, y: frame.maxY + finH * 0.72, width: 2, height: finH * 0.34), color: cyan.withAlphaComponent(0.9), z: 0.05, to: node)
            addColorRect(CGRect(x: fx - 2.5, y: frame.maxY + finH, width: 5, height: 3), color: cyan.withAlphaComponent(0.35), z: 0.04, to: node)
            fx += rng.cgFloat(in: 84...120)
        }
        return node
    }

    private static func buildLondonIronWindow(
        rect: CGRect,
        lit: Bool,
        addBalcony: Bool,
        stoneColor: UIColor,
        to parent: SKNode
    ) {
        let iron = hex(0x16181D)
        let glass = lit ? hex(0xF8CC78, alpha: 0.90) : hex(0x232B38)
        // Pale stone lintel & sill.
        addColorRect(CGRect(x: rect.minX - 2, y: rect.maxY, width: rect.width + 4, height: 3.5), color: stoneColor, z: 0.65, to: parent)
        addColorRect(CGRect(x: rect.minX - 2, y: rect.minY - 2.5, width: rect.width + 4, height: 2.5), color: stoneColor, z: 0.65, to: parent)
        // Black wrought-iron outer frame & glazing bars.
        addColorRect(rect.insetBy(dx: -1.5, dy: -1.5), color: iron, z: 0.58, to: parent)
        addColorRect(rect, color: glass, z: 0.62, to: parent)
        addColorRect(CGRect(x: rect.midX - 0.6, y: rect.minY, width: 1.2, height: rect.height), color: iron, z: 0.7, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.midY - 0.6, width: rect.width, height: 1.2), color: iron, z: 0.7, to: parent)
        if addBalcony {
            let railY = rect.minY
            addColorRect(CGRect(x: rect.minX - 2.5, y: railY + 5.5, width: rect.width + 5, height: 1.2), color: iron, z: 0.8, to: parent)
            var px = rect.minX - 2
            while px <= rect.maxX + 2 {
                addColorRect(CGRect(x: px, y: railY - 1, width: 1.0, height: 6.5), color: iron, z: 0.78, to: parent)
                px += 4
            }
        }
    }

    private static func buildLondonChimneys(
        frame: CGRect,
        theme: ThemePalette,
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        let brick = blendTint(hex(0x6E322C), theme: theme, factor: 0.24)
        let cap = blendTint(hex(0x9E9588), theme: theme, factor: 0.20)
        let pot = blendTint(hex(0xB8563E), theme: theme, factor: 0.18)
        var cx = frame.minX + 34
        while cx < frame.maxX - 30 {
            let stackW: CGFloat = 20
            let stackH: CGFloat = rng.cgFloat(in: 14...20)
            addColorRect(CGRect(x: cx - stackW * 0.5, y: frame.maxY, width: stackW, height: stackH), color: brick, z: 0, to: node)
            addColorRect(CGRect(x: cx - stackW * 0.5 - 1.5, y: frame.maxY + stackH - 2.5, width: stackW + 3, height: 2.5), color: cap, z: 0.05, to: node)
            // Trio of terracotta chimney pots.
            for offset in [CGFloat(-6), CGFloat(0), CGFloat(6)] {
                addColorRect(CGRect(x: cx + offset - 2, y: frame.maxY + stackH, width: 4, height: 7), color: pot, z: 0.04, to: node)
                addColorRect(CGRect(x: cx + offset - 2.5, y: frame.maxY + stackH + 5.5, width: 5, height: 1.5), color: hex(0x8C3D2B), z: 0.06, to: node)
            }
            cx += rng.cgFloat(in: 92...132)
        }
        return node
    }

    private static func buildSFBayWindow(
        rect: CGRect,
        lit: Bool,
        trimColor: UIColor,
        to parent: SKNode
    ) {
        let glass = lit ? hex(0xFBE09B, alpha: 0.90) : hex(0x273545)
        // Projecting white wooden bay box & pediment cap.
        addColorRect(rect.insetBy(dx: -3, dy: -2), color: trimColor, z: 0.55, to: parent)
        addColorRect(CGRect(x: rect.minX - 4, y: rect.maxY + 1, width: rect.width + 8, height: 3), color: trimColor, z: 0.65, to: parent)
        addColorRect(CGRect(x: rect.minX - 4, y: rect.minY - 3, width: rect.width + 8, height: 2.5), color: hex(0x363D45, alpha: 0.25), z: 0.52, to: parent)
        // Three narrow angled Victorian window panes.
        let gap: CGFloat = 2
        let paneW = max(3, (rect.width - gap * 2) / 3)
        for i in 0..<3 {
            let px = rect.minX + CGFloat(i) * (paneW + gap)
            addColorRect(CGRect(x: px, y: rect.minY, width: paneW, height: rect.height), color: glass, z: 0.68, to: parent)
            addColorRect(CGRect(x: px, y: rect.midY, width: paneW, height: 1.2), color: trimColor, z: 0.72, to: parent)
        }
    }

    private static func buildLARetroSign(
        rect: CGRect,
        bg: UIColor,
        fg: UIColor
    ) -> SKNode {
        let node = SKNode()
        addColorRect(rect.insetBy(dx: -1.5, dy: -1.5), color: hex(0x1E222A, alpha: 0.85), z: 0, to: node)
        addColorRect(rect, color: bg, z: 0.05, to: node)
        // Retro cream/neon starburst dot & stylized horizontal bar lettering.
        addColorRect(CGRect(x: rect.minX + 3, y: rect.midY - 3, width: 5, height: 6), color: fg, z: 0.1, to: node)
        var gx = rect.minX + 12
        while gx + 4 < rect.maxX - 4 {
            addColorRect(CGRect(x: gx, y: rect.midY - 2, width: 4, height: 4), color: fg, z: 0.1, to: node)
            gx += 7
        }
        return node
    }

    private static func makeSwayingPalmSilhouette(
        base: CGPoint,
        height: CGFloat,
        lean: CGFloat,
        theme: ThemePalette,
        phase: Double
    ) -> SKNode {
        let pivot = SKNode()
        pivot.position = base
        let palmColor = blendTint(hex(0x2B3942), theme: theme, factor: 0.25)

        // Slender curved trunk built with CGMutablePath.
        let trunkPath = CGMutablePath()
        trunkPath.move(to: .zero)
        trunkPath.addQuadCurve(to: CGPoint(x: lean, y: height), control: CGPoint(x: lean * 0.2, y: height * 0.55))
        let trunk = SKShapeNode(path: trunkPath)
        trunk.strokeColor = palmColor
        trunk.lineWidth = 3.0
        trunk.lineCap = .round
        pivot.addChild(trunk)

        // Drooping silhouette palm frond arcs.
        let crown = CGPoint(x: lean, y: height)
        let frondTargets: [CGPoint] = [
            CGPoint(x: -14, y: -4), CGPoint(x: -11, y: 6), CGPoint(x: -4, y: 10),
            CGPoint(x: 5, y: 10), CGPoint(x: 12, y: 5), CGPoint(x: 15, y: -3)
        ]
        for offset in frondTargets {
            let fPath = CGMutablePath()
            fPath.move(to: crown)
            fPath.addQuadCurve(
                to: CGPoint(x: crown.x + offset.x, y: crown.y + offset.y),
                control: CGPoint(x: crown.x + offset.x * 0.55, y: crown.y + max(5, offset.y + 7))
            )
            let frond = SKShapeNode(path: fPath)
            frond.strokeColor = palmColor
            frond.lineWidth = 2.6
            frond.lineCap = .round
            pivot.addChild(frond)
        }

        let sway = SKAction.sequence([
            SKAction.wait(forDuration: phase),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.rotate(toAngle: 0.04, duration: 2.0),
                SKAction.rotate(toAngle: -0.04, duration: 2.0)
            ]))
        ])
        pivot.run(sway)
        return pivot
    }

    private static func buildBarcelonaArchedWindow(
        rect: CGRect,
        lit: Bool,
        theme: ThemePalette,
        to parent: SKNode
    ) {
        let trim = blendTint(hex(0xF5E7CE), theme: theme, factor: 0.16)
        let glass = lit ? hex(0xFFE08C, alpha: 0.90) : hex(0x28364A)
        let iron = hex(0x1E1A18)
        let bodyH = rect.height - 5
        // Cream stone outer arch frame (stepped pixel crown).
        addColorRect(CGRect(x: rect.minX - 2, y: rect.minY - 1, width: rect.width + 4, height: bodyH + 3), color: trim, z: 0.58, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.minY + bodyH + 2, width: rect.width, height: 3), color: trim, z: 0.58, to: parent)
        addColorRect(CGRect(x: rect.minX + 3, y: rect.minY + bodyH + 5, width: rect.width - 6, height: 2), color: trim, z: 0.58, to: parent)
        // Recessed arched glass.
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bodyH), color: glass, z: 0.64, to: parent)
        addColorRect(CGRect(x: rect.minX + 2, y: rect.minY + bodyH, width: rect.width - 4, height: 3), color: glass, z: 0.64, to: parent)
        addColorRect(CGRect(x: rect.minX + 5, y: rect.minY + bodyH + 3, width: rect.width - 10, height: 1.5), color: glass, z: 0.64, to: parent)
        // Delicate iron balcony sill bar.
        addColorRect(CGRect(x: rect.minX - 2, y: rect.minY + 4, width: rect.width + 4, height: 1.2), color: iron, z: 0.72, to: parent)
        addColorRect(CGRect(x: rect.minX - 2, y: rect.minY - 1, width: rect.width + 4, height: 1.5), color: iron, z: 0.72, to: parent)
    }

    private static func buildDelhiJharokhaWindow(
        rect: CGRect,
        lit: Bool,
        trim: UIColor,
        archAccent: UIColor,
        to parent: SKNode
    ) {
        let glass = lit ? hex(0xFFCA66, alpha: 0.90) : hex(0x3B2320)
        let bodyH = rect.height - 6
        // Carved sandstone canopy & stepped scalloped arch surround.
        addColorRect(CGRect(x: rect.minX - 2.5, y: rect.minY - 2, width: rect.width + 5, height: bodyH + 4), color: trim, z: 0.56, to: parent)
        addColorRect(CGRect(x: rect.minX - 3, y: rect.maxY, width: rect.width + 6, height: 3), color: archAccent, z: 0.62, to: parent)
        addColorRect(CGRect(x: rect.minX - 1, y: rect.maxY + 3, width: rect.width + 2, height: 2), color: trim, z: 0.62, to: parent)
        // Recessed arched opening.
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bodyH), color: glass, z: 0.66, to: parent)
        addColorRect(CGRect(x: rect.minX + 3, y: rect.minY + bodyH, width: rect.width - 6, height: 3), color: glass, z: 0.66, to: parent)
        addColorRect(CGRect(x: rect.minX + 6, y: rect.minY + bodyH + 3, width: rect.width - 12, height: 2), color: glass, z: 0.66, to: parent)
        // Subtle lattice mullion cross.
        addColorRect(CGRect(x: rect.midX - 0.6, y: rect.minY, width: 1.2, height: bodyH), color: archAccent.withAlphaComponent(0.65), z: 0.72, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.minY + bodyH * 0.45, width: rect.width, height: 1.2), color: archAccent.withAlphaComponent(0.65), z: 0.72, to: parent)
    }

    private static func buildFestiveBuntingFlags(
        minX: CGFloat,
        maxX: CGFloat,
        topY: CGFloat,
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        let flagColors: [UInt32] = [0xFFA822, 0xFF6B2B, 0xE83E8C, 0x1FB66F, 0x1CA9B8]
        let span: CGFloat = 56
        var sx = minX
        var colorIdx = rng.int(in: 0..<flagColors.count)
        while sx < maxX - 8 {
            let ex = min(maxX, sx + span)
            let midX = (sx + ex) * 0.5
            let sag: CGFloat = 10
            let cordPath = CGMutablePath()
            cordPath.move(to: CGPoint(x: sx, y: topY))
            cordPath.addQuadCurve(to: CGPoint(x: ex, y: topY), control: CGPoint(x: midX, y: topY - sag))
            let cord = SKShapeNode(path: cordPath)
            cord.strokeColor = hex(0x3B2318, alpha: 0.85)
            cord.lineWidth = 1.0
            node.addChild(cord)

            let steps = 5
            for i in 0..<steps {
                let t0 = CGFloat(i) / CGFloat(steps)
                let t1 = CGFloat(i + 1) / CGFloat(steps)
                let x0 = (1 - t0) * (1 - t0) * sx + 2 * (1 - t0) * t0 * midX + t0 * t0 * ex
                let y0 = (1 - t0) * (1 - t0) * topY + 2 * (1 - t0) * t0 * (topY - sag) + t0 * t0 * topY
                let x1 = (1 - t1) * (1 - t1) * sx + 2 * (1 - t1) * t1 * midX + t1 * t1 * ex
                let y1 = (1 - t1) * (1 - t1) * topY + 2 * (1 - t1) * t1 * (topY - sag) + t1 * t1 * topY
                let tipX = (x0 + x1) * 0.5
                let tipY = (y0 + y1) * 0.5 - 9

                let tri = CGMutablePath()
                tri.move(to: CGPoint(x: x0 + 0.5, y: y0))
                tri.addLine(to: CGPoint(x: x1 - 0.5, y: y1))
                tri.addLine(to: CGPoint(x: tipX, y: tipY))
                tri.closeSubpath()
                let flag = SKShapeNode(path: tri)
                flag.fillColor = hex(flagColors[colorIdx % flagColors.count])
                flag.strokeColor = .clear
                flag.zPosition = 0.05
                node.addChild(flag)
                colorIdx += 1
            }
            sx = ex
        }
        return node
    }

    // MARK: - Hutong Sub-Builders

    private static func buildHutongArchway(
        atX x: CGFloat,
        width: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        theme: ThemePalette,
        to parent: SKNode
    ) {
        let height = max(24, topY - bottomY)
        let woodDark = blendTint(hex(0x471B16), theme: theme, factor: 0.16)
        let pillarRed = blendTint(hex(0x6E1F1A), theme: theme, factor: 0.18)
        let gold = blendTint(hex(0xE0B04E), theme: theme, factor: 0.12)

        // Recessed dark courtyard interior opening.
        addColorRect(CGRect(x: x + 6, y: bottomY, width: width - 12, height: height - 8), color: hex(0x1E1212), z: 0.6, to: parent)
        // Double wooden door center seam & gold knockers.
        let doorMidX = x + width * 0.5
        addColorRect(CGRect(x: doorMidX - 1, y: bottomY, width: 2, height: height - 12), color: hex(0x3D1714), z: 0.7, to: parent)
        let knockerY = bottomY + height * 0.42
        addColorRect(CGRect(x: doorMidX - 6, y: knockerY, width: 3, height: 3), color: gold, z: 0.85, to: parent)
        addColorRect(CGRect(x: doorMidX + 3, y: knockerY, width: 3, height: 3), color: gold, z: 0.85, to: parent)

        // Left & right lacquered pillars.
        addColorRect(CGRect(x: x, y: bottomY, width: 6, height: height), color: pillarRed, z: 0.9, to: parent)
        addColorRect(CGRect(x: x + width - 6, y: bottomY, width: 6, height: height), color: pillarRed, z: 0.9, to: parent)

        // Stone threshold step.
        addColorRect(CGRect(x: x - 4, y: bottomY, width: width + 8, height: 4), color: hex(0x8D9199), z: 0.95, theme: theme, tintFactor: 0.20, to: parent)

        // Overhead lintel beam + gold plaque.
        addColorRect(CGRect(x: x - 5, y: topY - 9, width: width + 10, height: 9), color: woodDark, z: 1.0, to: parent)
        addColorRect(CGRect(x: doorMidX - 10, y: topY - 7, width: 20, height: 5), color: hex(0x2B1914), z: 1.05, to: parent)
        addColorRect(CGRect(x: doorMidX - 9, y: topY - 6, width: 18, height: 3), color: gold, z: 1.1, to: parent)
    }

    private static func buildLatticeWindow(
        rect: CGRect,
        lit: Bool,
        theme: ThemePalette,
        to parent: SKNode
    ) {
        let wood = blendTint(hex(0x461F18), theme: theme, factor: 0.16)
        let paper = lit ? hex(0xF5C76A) : hex(0x4A3A36)

        if lit {
            addColorRect(
                rect.insetBy(dx: -3, dy: -3),
                color: hex(0xFFB347, alpha: 0.18),
                z: 0.55,
                to: parent
            )
        }
        addColorRect(rect.insetBy(dx: -2, dy: -2), color: wood, z: 0.65, to: parent)
        addColorRect(rect, color: paper, z: 0.72, to: parent)

        // Traditional wooden cross-lattice mullions.
        addColorRect(CGRect(x: rect.midX - 0.75, y: rect.minY, width: 1.5, height: rect.height), color: wood, z: 0.82, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.midY - 0.75, width: rect.width, height: 1.5), color: wood, z: 0.82, to: parent)
        addColorRect(CGRect(x: rect.minX + rect.width * 0.25, y: rect.minY, width: 1, height: rect.height), color: wood, z: 0.80, to: parent)
        addColorRect(CGRect(x: rect.maxX - rect.width * 0.25 - 1, y: rect.minY, width: 1, height: rect.height), color: wood, z: 0.80, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.minY + rect.height * 0.25, width: rect.width, height: 1), color: wood, z: 0.80, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.maxY - rect.height * 0.25 - 1, width: rect.width, height: 1), color: wood, z: 0.80, to: parent)
        // Center square accent ring.
        addColorRect(CGRect(x: rect.midX - 4, y: rect.midY - 4, width: 8, height: 8), color: wood, z: 0.83, to: parent)
        addColorRect(CGRect(x: rect.midX - 2.5, y: rect.midY - 2.5, width: 5, height: 5), color: paper, z: 0.84, to: parent)
    }

    private static func makeSwayingLantern(
        anchor: CGPoint,
        swayPhase: Double,
        swayDuration: Double
    ) -> SKNode {
        let pivot = SKNode()
        pivot.position = anchor

        // Hanging cord.
        addColorRect(CGRect(x: -0.75, y: -6, width: 1.5, height: 6), color: hex(0x2A1815), z: 0, to: pivot)
        // Soft outer warm red glow.
        addColorRect(CGRect(x: -9, y: -19, width: 18, height: 15), color: hex(0xFF4528, alpha: 0.24), z: -0.05, to: pivot)
        // Gold top & bottom caps.
        addColorRect(CGRect(x: -3.5, y: -7.5, width: 7, height: 2), color: hex(0xE8B44A), z: 0.1, to: pivot)
        addColorRect(CGRect(x: -3.5, y: -17.5, width: 7, height: 2), color: hex(0xE8B44A), z: 0.1, to: pivot)
        // Vivid red paper lantern body (pixel rounded profile).
        addColorRect(CGRect(x: -5.5, y: -16, width: 11, height: 9), color: hex(0xD92622), z: 0.05, to: pivot)
        addColorRect(CGRect(x: -6.5, y: -14.5, width: 13, height: 6), color: hex(0xE8322E), z: 0.06, to: pivot)
        // Warm glowing center core.
        addColorRect(CGRect(x: -3, y: -14, width: 6, height: 5), color: hex(0xFFA852, alpha: 0.9), z: 0.08, to: pivot)
        // Crimson tassel.
        addColorRect(CGRect(x: -1, y: -23, width: 2, height: 5.5), color: hex(0xC82420), z: 0.04, to: pivot)

        let left = SKAction.rotate(toAngle: -0.10, duration: swayDuration * 0.5)
        left.timingMode = .easeInEaseOut
        let right = SKAction.rotate(toAngle: 0.10, duration: swayDuration * 0.5)
        right.timingMode = .easeInEaseOut
        pivot.run(SKAction.sequence([
            SKAction.wait(forDuration: swayPhase),
            SKAction.repeatForever(SKAction.sequence([left, right]))
        ]))

        return pivot
    }

    // MARK: - Traffic-Jam Vehicle Sub-Builders

    private enum VehicleKind {
        case bangkokPinkTaxi
        case bangkokGreenYellowTaxi
        case bangkokTukTuk
        case bangkokMinibus
        case nycYellowCab
        case nycTownCar
        case nycRedVan
        case beijingBus
        case beijingTaxi
        case deliveryVan
        case londonDoubleDecker
        case londonBlackCab
        case shanghaiTaxi
        case shanghaiBus
        case sfCableCar
        case sfSilverBlueEV
        case laConvertible
        case laStudioVan
        case barcelonaCab
        case barcelonaTram
        case delhiAutoRickshaw
        case delhiCityBus
    }

    private struct VehicleSpec {
        let kind: VehicleKind
        let width: CGFloat
        let topOffsetFromMaxY: CGFloat
    }

    private static func pickVehicleSpec(
        city: GameCity,
        index: Int,
        remaining: CGFloat,
        rng: inout LocalRNG
    ) -> VehicleSpec {
        switch city {
        case .bangkok:
            let pool: [VehicleKind] = [.bangkokPinkTaxi, .bangkokTukTuk, .bangkokGreenYellowTaxi, .bangkokMinibus]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .bangkokTukTuk:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 34...40)), topOffsetFromMaxY: -1)
            case .bangkokMinibus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 62...74)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case .newYork:
            let pool: [VehicleKind] = [.nycYellowCab, .nycYellowCab, .nycTownCar, .nycRedVan]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .nycRedVan:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 58...70)), topOffsetFromMaxY: 0)
            case .nycTownCar:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 48...56)), topOffsetFromMaxY: -2)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 46...54)), topOffsetFromMaxY: -2)
            }
        case .beijing:
            let pool: [VehicleKind] = [.beijingBus, .beijingTaxi, .deliveryVan, .beijingTaxi]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .beijingBus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 72...88)), topOffsetFromMaxY: 0)
            case .deliveryVan:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 54...64)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case .london:
            let pool: [VehicleKind] = [.londonDoubleDecker, .londonBlackCab, .londonBlackCab, .londonDoubleDecker]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .londonDoubleDecker:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 72...88)), topOffsetFromMaxY: 2)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case .shanghai:
            let pool: [VehicleKind] = [.shanghaiTaxi, .shanghaiBus, .shanghaiTaxi, .shanghaiTaxi]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .shanghaiBus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 70...86)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case .sanFrancisco:
            let pool: [VehicleKind] = [.sfCableCar, .sfSilverBlueEV, .sfSilverBlueEV, .sfCableCar]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .sfCableCar:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 62...76)), topOffsetFromMaxY: 1)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 46...54)), topOffsetFromMaxY: -2)
            }
        case .losAngeles:
            let pool: [VehicleKind] = [.laConvertible, .laStudioVan, .laConvertible, .laConvertible]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .laStudioVan:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 60...72)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 48...56)), topOffsetFromMaxY: -2)
            }
        case .barcelona:
            let pool: [VehicleKind] = [.barcelonaCab, .barcelonaTram, .barcelonaCab, .barcelonaCab]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .barcelonaTram:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 72...88)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case .newDelhi:
            let pool: [VehicleKind] = [.delhiAutoRickshaw, .delhiCityBus, .delhiAutoRickshaw, .delhiAutoRickshaw]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .delhiCityBus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 70...86)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 34...42)), topOffsetFromMaxY: -1)
            }
        }
    }

    private static func buildVehicleNode(
        x: CGFloat,
        bottomY: CGFloat,
        topY: CGFloat,
        spec: VehicleSpec,
        theme: ThemePalette,
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        let w = spec.width
        let h = max(16, topY - bottomY)
        let darkGlass = hex(0x1D2533)
        let tire = hex(0x181A1F)
        let hub = hex(0xA6AEB8)

        let bodyRect: CGRect
        switch spec.kind {
        case .bangkokPinkTaxi:
            let body = blendTint(hex(0xF24E9A), theme: theme, factor: 0.10)
            let roof = blendTint(hex(0xD93884), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: body, z: 0.1, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: roof, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.21, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            // Roof TAXI sign.
            addColorRect(CGRect(x: x + w * 0.40, y: topY - 1, width: 8, height: 2.5), color: hex(0xFFF3A8), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .bangkokGreenYellowTaxi:
            let lower = blendTint(hex(0x1EA65B), theme: theme, factor: 0.10)
            let upper = blendTint(hex(0xF5D028), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: (h - 10) * 0.55), color: lower, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3 + (h - 10) * 0.55, width: w, height: (h - 10) * 0.45), color: upper, z: 0.12, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: upper, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.21, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.40, y: topY - 1, width: 8, height: 2.5), color: hex(0xFF4252), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .bangkokTukTuk:
            let teal = blendTint(hex(0x0FA3B1), theme: theme, factor: 0.10)
            let gold = blendTint(hex(0xF7C948), theme: theme, factor: 0.08)
            let canopy = blendTint(hex(0x1E6570), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 11)
            addColorRect(bodyRect, color: teal, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 3), color: gold, z: 0.15, to: node)
            // Open-air tuk-tuk pillars + canvas roof!
            addColorRect(CGRect(x: x + 4, y: bodyRect.maxY, width: 2, height: 7), color: hex(0xD8DCE4), z: 0.18, to: node)
            addColorRect(CGRect(x: x + w - 7, y: bodyRect.maxY, width: 2, height: 7), color: hex(0xD8DCE4), z: 0.18, to: node)
            addColorRect(CGRect(x: x + 2, y: bodyRect.maxY + 5, width: w - 4, height: 3.5), color: canopy, z: 0.2, to: node)
            addColorRect(CGRect(x: x + 3, y: bodyRect.maxY + 7.5, width: w - 6, height: 1.5), color: gold, z: 0.22, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .bangkokMinibus:
            let cream = blendTint(hex(0xF4EAD2), theme: theme, factor: 0.10)
            let red = blendTint(hex(0xD93830), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: cream, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 7), color: red, z: 0.14, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 12, height: 6, color: darkGlass, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .nycYellowCab:
            let yellow = blendTint(hex(0xF7C61E), theme: theme, factor: 0.08)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: yellow, z: 0.1, to: node)
            // Classic black/white checker stripe along side.
            var cx = x + 3
            var odd = false
            while cx < x + w - 4 {
                addColorRect(CGRect(x: cx, y: bottomY + 6, width: 3, height: 2), color: odd ? hex(0xFFFFFF) : hex(0x16181E), z: 0.18, to: node)
                cx += 3
                odd.toggle()
            }
            addColorRect(CGRect(x: x + w * 0.18, y: bodyRect.maxY, width: w * 0.58, height: 7), color: yellow, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.22, y: bodyRect.maxY + 1, width: w * 0.23, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.23, height: 5), color: darkGlass, z: 0.2, to: node)
            // Glowing roof TAXI medallion light.
            addColorRect(CGRect(x: x + w * 0.39, y: topY - 1.5, width: 9, height: 3), color: hex(0xFFF6C2), z: 0.25, to: node)
            addColorRect(CGRect(x: x + w * 0.36, y: topY - 2, width: 15, height: 4), color: hex(0xFFD84A, alpha: 0.30), z: 0.22, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .nycTownCar:
            let dark = blendTint(hex(0x282E3A), theme: theme, factor: 0.14)
            let trim = hex(0x737C8C)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: dark, z: 0.1, to: node)
            addColorRect(CGRect(x: x + 2, y: bottomY + 6, width: w - 4, height: 1), color: trim, z: 0.16, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: dark, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.20, y: bodyRect.maxY + 1, width: w * 0.25, height: 5), color: hex(0x141820), z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.25, height: 5), color: hex(0x141820), z: 0.2, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .nycRedVan:
            let red = blendTint(hex(0xC9362E), theme: theme, factor: 0.12)
            let roof = blendTint(hex(0xECEEF2), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: red, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: topY - 2, width: w, height: 2), color: roof, z: 0.14, to: node)
            addColorRect(CGRect(x: x + w - 14, y: bottomY + 12, width: 11, height: 6), color: darkGlass, z: 0.18, to: node)
            addColorRect(CGRect(x: x + 4, y: bottomY + 9, width: w - 22, height: 6), color: hex(0xF5EFE6, alpha: 0.86), z: 0.16, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .beijingBus:
            let blue = blendTint(hex(0x2867A8), theme: theme, factor: 0.12)
            let green = blendTint(hex(0x369C6B), theme: theme, factor: 0.12)
            let white = blendTint(hex(0xECEFF4), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 8), color: (rng.bool(chance: 0.5) ? blue : green), z: 0.14, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 13, height: 6, color: darkGlass, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .beijingTaxi:
            let lower = blendTint(hex(0x2D75B8), theme: theme, factor: 0.12)
            let upper = blendTint(hex(0xE8ECEF), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: (h - 10) * 0.55), color: lower, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3 + (h - 10) * 0.55, width: w, height: (h - 10) * 0.45), color: upper, z: 0.12, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: upper, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.21, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.40, y: topY - 1, width: 8, height: 2.5), color: hex(0xFF4747), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .deliveryVan:
            let white = blendTint(hex(0xE4E8EE), theme: theme, factor: 0.10)
            let stripe = blendTint(hex(0x3F82C4), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 7, width: w, height: 3), color: stripe, z: 0.14, to: node)
            addColorRect(CGRect(x: x + w - 13, y: bottomY + 12, width: 10, height: 6), color: darkGlass, z: 0.18, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .londonDoubleDecker:
            // Tall flat-roofed iconic crimson London double-decker bus with upper & lower window strips.
            let red = blendTint(hex(0xC91C22), theme: theme, factor: 0.08)
            let deepRed = blendTint(hex(0x981318), theme: theme, factor: 0.10)
            let creamBelt = blendTint(hex(0xF5EFE2), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: red, z: 0.1, to: node)
            // Lower skirt shadow + cream route-divider belt.
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 3), color: deepRed, z: 0.13, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 13, width: w, height: 1.5), color: creamBelt, z: 0.15, to: node)
            // Flat roof cap highlight.
            addColorRect(CGRect(x: x, y: topY - 1.5, width: w, height: 1.5), color: hex(0xE84449), z: 0.16, to: node)
            // Lower & upper window strips.
            addBusWindows(x: x, width: w, y: bottomY + 6.5, height: 5.5, color: darkGlass, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 16, height: 6.5, color: darkGlass, to: node)
            // Glowing amber front route-number sign board.
            addColorRect(CGRect(x: x + w - 10, y: bottomY + 12.5, width: 8, height: 2.5), color: hex(0xFFD966), z: 0.22, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .londonBlackCab:
            // Classic upright black London hackney carriage with chrome grille & glowing amber "TAXI" sign.
            let black = blendTint(hex(0x1B1E24), theme: theme, factor: 0.12)
            let roofEdge = hex(0x363C47)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 11)
            addColorRect(bodyRect, color: black, z: 0.1, to: node)
            addColorRect(CGRect(x: x + w * 0.10, y: bodyRect.maxY, width: w * 0.66, height: 8), color: black, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.10, y: topY - 1.5, width: w * 0.66, height: 1.5), color: roofEdge, z: 0.17, to: node)
            addColorRect(CGRect(x: x + w * 0.15, y: bodyRect.maxY + 1.5, width: w * 0.26, height: 5.5), color: hex(0x364152), z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.45, y: bodyRect.maxY + 1.5, width: w * 0.26, height: 5.5), color: hex(0x364152), z: 0.2, to: node)
            // Chrome bumper / sill strip.
            addColorRect(CGRect(x: x + 2, y: bottomY + 4, width: w - 4, height: 1.2), color: hex(0xB8C0CC), z: 0.18, to: node)
            // Warm glowing amber roof TAXI light near windshield.
            addColorRect(CGRect(x: x + w * 0.62, y: topY - 1, width: 7, height: 2.5), color: hex(0xFFB338), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .shanghaiTaxi:
            // Classic teal/blue & crisp white Shanghai taxi.
            let teal = blendTint(hex(0x0FA6B8), theme: theme, factor: 0.10)
            let white = blendTint(hex(0xF0F5F8), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: (h - 10) * 0.56), color: teal, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3 + (h - 10) * 0.56, width: w, height: (h - 10) * 0.44), color: white, z: 0.12, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: white, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.21, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: darkGlass, z: 0.2, to: node)
            // Cyan illuminated roof light.
            addColorRect(CGRect(x: x + w * 0.40, y: topY - 1, width: 8, height: 2.5), color: hex(0x4DF3FF), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .shanghaiBus:
            // Sleek white modern Shanghai city bus with cyan/teal lower band & panoramic windows.
            let white = blendTint(hex(0xF2F6FA), theme: theme, factor: 0.10)
            let teal = blendTint(hex(0x168EB0), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 6), color: teal, z: 0.14, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 9, width: w, height: 1.5), color: hex(0x00D4FF), z: 0.15, to: node)
            // Flush panoramic tinted window band.
            addColorRect(CGRect(x: x + 3, y: bottomY + 12, width: w - 6, height: 7), color: darkGlass, z: 0.18, to: node)
            addColorRect(CGRect(x: x + 5, y: bottomY + 17, width: w - 10, height: 1), color: hex(0x52B8D8, alpha: 0.45), z: 0.19, to: node)
            // Rooftop electric battery / AC pod.
            addColorRect(CGRect(x: x + w * 0.26, y: topY, width: w * 0.36, height: 2), color: hex(0xCFD8E2), z: 0.16, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .sfCableCar:
            // Iconic San Francisco red & cream cable-car silhouette.
            let crimson = blendTint(hex(0xB82E2A), theme: theme, factor: 0.08)
            let cream = blendTint(hex(0xF4EAD2), theme: theme, factor: 0.10)
            let gold = blendTint(hex(0xD8A844), theme: theme, factor: 0.10)
            let forest = blendTint(hex(0x234D38), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            // Wooden footboard + forest skirt + crimson body + cream upper deck.
            addColorRect(CGRect(x: x + 2, y: bottomY + 3, width: w - 4, height: 3), color: forest, z: 0.11, to: node)
            addColorRect(CGRect(x: x + 1, y: bottomY + 6, width: w - 2, height: 6), color: crimson, z: 0.12, to: node)
            addColorRect(CGRect(x: x + 1, y: bottomY + 11.5, width: w - 2, height: 1.5), color: gold, z: 0.15, to: node)
            addColorRect(CGRect(x: x + 2, y: bottomY + 13, width: w - 4, height: 7), color: cream, z: 0.13, to: node)
            // Open-air window bays + warm interior cabin glow.
            addBusWindows(x: x + 3, width: w - 6, y: bottomY + 13.5, height: 5.5, color: hex(0xF5CE7A, alpha: 0.72), to: node)
            // Stepped clerestory roof cap.
            addColorRect(CGRect(x: x - 1, y: topY - 4, width: w + 2, height: 2.5), color: cream, z: 0.18, to: node)
            addColorRect(CGRect(x: x + 6, y: topY - 2, width: w - 12, height: 2.5), color: crimson, z: 0.19, to: node)
            addWheelPair(x: x + 4, width: w - 8, bottomY: bottomY, tire: tire, hub: hex(0x6D7480), to: node)

        case .sfSilverBlueEV:
            // Clean silver & ice-blue modern Bay Area EV sedan/hatchback.
            let silver = blendTint(hex(0xCFD8E3), theme: theme, factor: 0.10)
            let blueTrim = blendTint(hex(0x4E94C4), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: silver, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 3), color: blueTrim, z: 0.14, to: node)
            // Sleek panoramic dark-glass canopy roof.
            addColorRect(CGRect(x: x + w * 0.18, y: bodyRect.maxY, width: w * 0.56, height: 6.5), color: darkGlass, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.22, y: topY - 1.5, width: w * 0.48, height: 1.5), color: silver, z: 0.17, to: node)
            // Subtle LED cyan front accent bar.
            addColorRect(CGRect(x: x + w - 8, y: bottomY + 8, width: 7, height: 1.5), color: hex(0x7FE8FF), z: 0.22, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hex(0xD8E0EA), to: node)

        case .laConvertible:
            // Sunburst coral/gold vintage open-top convertible with angled windshield & tailfin glint.
            let isCoral = rng.bool(chance: 0.55)
            let body = blendTint(isCoral ? hex(0xFF6B57) : hex(0xF5B638), theme: theme, factor: 0.08)
            let trim = hex(0xF5EFE6)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 12)
            addColorRect(bodyRect, color: body, z: 0.1, to: node)
            // Chrome beltline stripe & tiny rear tailfin.
            addColorRect(CGRect(x: x, y: bodyRect.maxY - 2, width: w, height: 1.5), color: trim, z: 0.15, to: node)
            addColorRect(CGRect(x: x, y: bodyRect.maxY, width: 6, height: 2.5), color: body, z: 0.14, to: node)
            // Open cockpit seats & tiny passenger silhouette.
            addColorRect(CGRect(x: x + w * 0.26, y: bodyRect.maxY, width: 4, height: 4), color: hex(0x3D2B24), z: 0.12, to: node)
            addColorRect(CGRect(x: x + w * 0.44, y: bodyRect.maxY, width: 4, height: 5), color: hex(0x2D303A), z: 0.13, to: node)
            // Swept low windshield.
            addColorRect(CGRect(x: x + w * 0.58, y: bodyRect.maxY, width: 6, height: 6), color: hex(0x88D4F5, alpha: 0.85), z: 0.16, to: node)
            addColorRect(CGRect(x: x + w * 0.62, y: bodyRect.maxY, width: 1.8, height: 6.5), color: trim, z: 0.18, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hex(0xF2F5F8), to: node)

        case .laStudioVan:
            // Dark charcoal/obsidian LA studio grip & production van with brushed silver trim & roof rack.
            let darkBody = blendTint(hex(0x232730), theme: theme, factor: 0.12)
            let stripe = blendTint(hex(0xFF7849), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: darkBody, z: 0.1, to: node)
            addColorRect(CGRect(x: x + 4, y: bottomY + 9, width: w - 20, height: 3), color: stripe, z: 0.14, to: node)
            addColorRect(CGRect(x: x + 4, y: bottomY + 13, width: w - 24, height: 1.5), color: hex(0xC8D0DC), z: 0.14, to: node)
            addColorRect(CGRect(x: x + w - 13, y: bottomY + 12, width: 10, height: 6), color: hex(0x3E4C63), z: 0.18, to: node)
            // Rooftop studio equipment rack rail.
            addColorRect(CGRect(x: x + 6, y: topY, width: w - 22, height: 1.5), color: hex(0x8892A2), z: 0.17, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .barcelonaCab:
            // Iconic sunny yellow & jet-black Barcelona taxi.
            let yellow = blendTint(hex(0xF8C81E), theme: theme, factor: 0.08)
            let black = blendTint(hex(0x181B22), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            // Black lower body & front/rear fenders with vivid yellow doors.
            addColorRect(bodyRect, color: black, z: 0.1, to: node)
            addColorRect(CGRect(x: x + w * 0.22, y: bottomY + 4, width: w * 0.56, height: h - 12), color: yellow, z: 0.13, to: node)
            addColorRect(CGRect(x: x + w * 0.16, y: bodyRect.maxY, width: w * 0.62, height: 7), color: black, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.21, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: hex(0x303A4A), z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.24, height: 5), color: hex(0x303A4A), z: 0.2, to: node)
            // Iconic glowing green Barcelona free-taxi roof light.
            addColorRect(CGRect(x: x + w * 0.41, y: topY - 1, width: 7, height: 2.5), color: hex(0x2EE88A), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .barcelonaTram:
            // Sleek white & Mediterranean teal coastal tram.
            let white = blendTint(hex(0xF4F7FA), theme: theme, factor: 0.10)
            let teal = blendTint(hex(0x16B8A8), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 5.5), color: teal, z: 0.14, to: node)
            addColorRect(CGRect(x: x, y: topY - 2.5, width: w, height: 2.5), color: teal, z: 0.15, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 11, height: 7.5, color: darkGlass, to: node)
            // Articulated center bellows seam.
            addColorRect(CGRect(x: x + w * 0.5 - 1.5, y: bottomY + 3, width: 3, height: h - 3), color: hex(0x3A424E), z: 0.2, to: node)
            addWheelPair(x: x + 4, width: w - 8, bottomY: bottomY, tire: tire, hub: hex(0x9BA4B0), to: node)

        case .delhiAutoRickshaw:
            // Bright emerald green & vivid golden-yellow New Delhi auto-rickshaw.
            let green = blendTint(hex(0x169C54), theme: theme, factor: 0.08)
            let yellow = blendTint(hex(0xF7C927), theme: theme, factor: 0.08)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 11)
            addColorRect(bodyRect, color: green, z: 0.1, to: node)
            // Vivid yellow curved hood band & upper canopy roof.
            addColorRect(CGRect(x: x, y: bodyRect.maxY - 3, width: w, height: 3), color: yellow, z: 0.14, to: node)
            addColorRect(CGRect(x: x + 3, y: bodyRect.maxY, width: 2, height: 7), color: hex(0x232830), z: 0.16, to: node)
            addColorRect(CGRect(x: x + w - 6, y: bodyRect.maxY, width: 2, height: 7), color: hex(0x232830), z: 0.16, to: node)
            addColorRect(CGRect(x: x + 1, y: bodyRect.maxY + 5, width: w - 2, height: 4), color: yellow, z: 0.2, to: node)
            addColorRect(CGRect(x: x + 3, y: bodyRect.maxY + 7.5, width: w - 6, height: 1.5), color: green, z: 0.22, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .delhiCityBus:
            // Vibrant saffron orange & deep crimson red New Delhi city bus.
            let saffron = blendTint(hex(0xFF8C24), theme: theme, factor: 0.08)
            let crimson = blendTint(hex(0xC22E2A), theme: theme, factor: 0.10)
            let cream = blendTint(hex(0xF6EAD4), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: saffron, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 7), color: crimson, z: 0.14, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 10, width: w, height: 1.5), color: cream, z: 0.15, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 12.5, height: 6.5, color: darkGlass, to: node)
            // Subtle roof luggage rail.
            addColorRect(CGRect(x: x + 6, y: topY, width: w - 12, height: 1.5), color: hex(0x463B36), z: 0.17, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)
        }

        // Glowing red taillight (left/rear) & warm amber headlight (right/front).
        addColorRect(CGRect(x: x - 1, y: bottomY + 6, width: 3, height: 3), color: hex(0xFF2B2B), z: 0.3, to: node)
        addColorRect(CGRect(x: x - 4, y: bottomY + 4, width: 6, height: 7), color: hex(0xFF2B2B, alpha: 0.24), z: 0.25, to: node)
        addColorRect(CGRect(x: x + w - 2, y: bottomY + 6, width: 3, height: 3), color: hex(0xFFE68A), z: 0.3, to: node)
        addColorRect(CGRect(x: x + w, y: bottomY + 4.5, width: 7, height: 5.5), color: hex(0xFFE27A, alpha: 0.22), z: 0.25, to: node)

        // Subtle pixel exhaust puff on select vehicles.
        if rng.bool(chance: 0.45) {
            let puff = addColorRect(
                CGRect(x: x - 5, y: bottomY + 2, width: 3.5, height: 3),
                color: hex(0xCFD6E0, alpha: 0.45),
                z: 0.05,
                to: node
            )
            let rise = SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: -5, y: 5, duration: 0.75),
                    SKAction.fadeOut(withDuration: 0.75)
                ]),
                SKAction.group([
                    SKAction.moveBy(x: 5, y: -5, duration: 0),
                    SKAction.fadeAlpha(to: 0.45, duration: 0)
                ])
            ])
            puff.run(SKAction.repeatForever(rise))
        }

        return node
    }

    private static func addWheelPair(
        x: CGFloat,
        width: CGFloat,
        bottomY: CGFloat,
        tire: UIColor,
        hub: UIColor,
        to parent: SKNode
    ) {
        let positions = [x + 8, x + width - 14]
        for wx in positions {
            addColorRect(CGRect(x: wx, y: bottomY, width: 6, height: 6), color: tire, z: 0.28, to: parent)
            addColorRect(CGRect(x: wx + 1.5, y: bottomY + 1.5, width: 3, height: 3), color: hub, z: 0.3, to: parent)
        }
    }

    private static func addBusWindows(
        x: CGFloat,
        width: CGFloat,
        y: CGFloat,
        height: CGFloat,
        color: UIColor,
        to parent: SKNode
    ) {
        var wx = x + 4
        while wx + 8 < x + width - 3 {
            addColorRect(CGRect(x: wx, y: y, width: 8, height: height), color: color, z: 0.18, to: parent)
            wx += 11
        }
    }

    private static func makeHighwayStreetlamp(
        x: CGFloat,
        baseY: CGFloat,
        theme: ThemePalette
    ) -> SKNode {
        let node = SKNode()
        let pole = blendTint(hex(0x464D5A), theme: theme, factor: 0.22)
        addColorRect(CGRect(x: x - 1.5, y: baseY, width: 3, height: 52), color: pole, z: 0, to: node)
        addColorRect(CGRect(x: x - 1.5, y: baseY + 50, width: 16, height: 2.5), color: pole, z: 0.05, to: node)
        addColorRect(CGRect(x: x + 10, y: baseY + 48, width: 6, height: 2.5), color: hex(0xFFE08C), z: 0.1, to: node)
        addColorRect(CGRect(x: x + 4, y: baseY + 26, width: 18, height: 22), color: hex(0xFFD270, alpha: 0.12), z: -0.05, to: node)
        return node
    }

    // MARK: - Night Market Sub-Builders

    private static func buildCorrugatedAwning(
        x: CGFloat,
        topY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        bright: UIColor,
        dark: UIColor
    ) -> SKNode {
        let node = SKNode()
        let stripeW: CGFloat = 6
        var sx = x
        var odd = false
        while sx < x + width - 0.5 {
            let sw = min(stripeW, x + width - sx)
            addColorRect(
                CGRect(x: sx, y: topY - height, width: sw, height: height),
                color: odd ? dark : bright,
                z: 0.1,
                to: node
            )
            // Scalloped drip tip.
            addColorRect(
                CGRect(x: sx + 1, y: topY - height - 2, width: max(1, sw - 2), height: 2),
                color: odd ? dark : bright,
                z: 0.1,
                to: node
            )
            sx += sw
            odd.toggle()
        }
        // Top mounting bar + shadow lip.
        addColorRect(CGRect(x: x, y: topY - 2, width: width, height: 2), color: hex(0x23262E), z: 0.2, to: node)
        addColorRect(CGRect(x: x, y: topY - height - 3, width: width, height: 1.5), color: hex(0x16141A, alpha: 0.5), z: 0.05, to: node)
        return node
    }

    private static func buildNeonSign(
        rect: CGRect,
        color: UIColor,
        isVertical: Bool,
        pulse: Bool,
        phase: Double
    ) -> SKNode {
        let node = SKNode()
        let glow = addColorRect(rect.insetBy(dx: -3, dy: -3), color: color.withAlphaComponent(0.24), z: 0, to: node)
        addColorRect(rect.insetBy(dx: -1, dy: -1), color: hex(0x14141C), z: 0.05, to: node)
        addColorRect(rect, color: hex(0x1D1828), z: 0.1, to: node)

        // Glowing tube border.
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1.5), color: color, z: 0.18, to: node)
        addColorRect(CGRect(x: rect.minX, y: rect.maxY - 1.5, width: rect.width, height: 1.5), color: color, z: 0.18, to: node)
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: 1.5, height: rect.height), color: color, z: 0.18, to: node)
        addColorRect(CGRect(x: rect.maxX - 1.5, y: rect.minY, width: 1.5, height: rect.height), color: color, z: 0.18, to: node)

        // Abstract crisp pixel-glyph strokes inside the sign.
        if isVertical {
            var gy = rect.minY + 5
            while gy < rect.maxY - 5 {
                addColorRect(CGRect(x: rect.minX + 3.5, y: gy, width: rect.width - 7, height: 2), color: color, z: 0.22, to: node)
                gy += 6
            }
        } else {
            var gx = rect.minX + 4
            while gx < rect.maxX - 6 {
                addColorRect(CGRect(x: gx, y: rect.minY + 4, width: 4, height: rect.height - 8), color: color, z: 0.22, to: node)
                gx += 7
            }
        }

        if pulse {
            let action = SKAction.sequence([
                SKAction.wait(forDuration: phase),
                SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.62, duration: 0.55),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.55)
                ]))
            ])
            glow.run(action)
        }
        return node
    }

    private static func buildSaggingPowerWires(frame: CGRect, rng: inout LocalRNG) -> SKNode {
        let node = SKNode()
        let topY = frame.maxY
        let poleTopY = topY + 34

        var poles: [CGFloat] = [frame.minX + 14]
        var px = frame.minX + 120
        while px < frame.maxX - 30 {
            poles.append(px)
            px += rng.cgFloat(in: 105...145)
        }
        poles.append(frame.maxX - 14)

        for x in poles {
            addColorRect(CGRect(x: x - 1.5, y: topY, width: 3, height: poleTopY - topY), color: hex(0x2B2C33), z: 0, to: node)
            addColorRect(CGRect(x: x - 9, y: poleTopY - 4, width: 18, height: 2), color: hex(0x23242B), z: 0.05, to: node)
        }

        for i in 0..<(poles.count - 1) {
            let x0 = poles[i]
            let x1 = poles[i + 1]
            let midX = (x0 + x1) * 0.5
            for wireIdx in 0..<3 {
                let yOffset = CGFloat(wireIdx) * 4.0
                let sag = 10 + CGFloat(wireIdx) * 4.5 + rng.cgFloat(in: 0...5)
                let path = CGMutablePath()
                path.move(to: CGPoint(x: x0, y: poleTopY - 3 - yOffset))
                path.addQuadCurve(
                    to: CGPoint(x: x1, y: poleTopY - 3 - yOffset),
                    control: CGPoint(x: midX, y: poleTopY - 3 - yOffset - sag)
                )
                let wire = SKShapeNode(path: path)
                wire.strokeColor = hex(0x14151B, alpha: 0.85)
                wire.lineWidth = (wireIdx == 0) ? 1.4 : 1.0
                node.addChild(wire)
            }
        }
        return node
    }

    private static func buildFairyLightString(
        minX: CGFloat,
        maxX: CGFloat,
        topY: CGFloat,
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        let span: CGFloat = 52
        var sx = minX
        while sx < maxX - 10 {
            let ex = min(maxX, sx + span)
            let midX = (sx + ex) * 0.5
            let path = CGMutablePath()
            path.move(to: CGPoint(x: sx, y: topY))
            path.addQuadCurve(to: CGPoint(x: ex, y: topY), control: CGPoint(x: midX, y: topY - 9))
            let cord = SKShapeNode(path: path)
            cord.strokeColor = hex(0x1F1E24, alpha: 0.85)
            cord.lineWidth = 1.0
            node.addChild(cord)

            let steps = 4
            for i in 1..<steps {
                let t = CGFloat(i) / CGFloat(steps)
                let bx = (1 - t) * (1 - t) * sx + 2 * (1 - t) * t * midX + t * t * ex
                let by = (1 - t) * (1 - t) * topY + 2 * (1 - t) * t * (topY - 9) + t * t * topY
                let bulbColor = (i % 2 == 0) ? hex(0xFFE08C) : hex(0xFFF6CC)
                let bulb = addColorRect(CGRect(x: bx - 1.25, y: by - 2, width: 2.5, height: 2.5), color: bulbColor, z: 0.1, to: node)
                if rng.bool(chance: 0.4) {
                    bulb.run(SKAction.repeatForever(SKAction.sequence([
                        SKAction.fadeAlpha(to: 0.45, duration: rng.double(in: 0.5...0.9)),
                        SKAction.fadeAlpha(to: 1.0, duration: rng.double(in: 0.5...0.9))
                    ])))
                }
            }
            sx = ex
        }
        return node
    }

    // MARK: - Brownstone Sub-Builders

    private static func buildBrownstoneWindow(
        rect: CGRect,
        lit: Bool,
        lintelColor: UIColor,
        sillColor: UIColor,
        to parent: SKNode
    ) {
        addColorRect(rect.insetBy(dx: -1.5, dy: -1.5), color: hex(0x281B18), z: 0.6, to: parent)
        addColorRect(CGRect(x: rect.minX - 2, y: rect.maxY, width: rect.width + 4, height: 4), color: lintelColor, z: 0.78, to: parent)
        addColorRect(CGRect(x: rect.minX - 2.5, y: rect.minY - 3, width: rect.width + 5, height: 3), color: sillColor, z: 0.80, to: parent)
        let glassColor = lit ? hex(0xF6C972, alpha: 0.92) : hex(0x1E2634)
        addColorRect(rect, color: glassColor, z: 0.7, to: parent)
        if lit {
            // Subtle half-drawn shade at top of window.
            addColorRect(CGRect(x: rect.minX, y: rect.maxY - 6, width: rect.width, height: 6), color: hex(0xD9A44E, alpha: 0.65), z: 0.72, to: parent)
        }
        // Double-hung sash divider bar.
        addColorRect(CGRect(x: rect.minX, y: rect.midY - 0.75, width: rect.width, height: 1.5), color: hex(0x241B19), z: 0.76, to: parent)
        addColorRect(CGRect(x: rect.midX - 0.5, y: rect.minY, width: 1, height: rect.height), color: hex(0x241B19, alpha: 0.7), z: 0.75, to: parent)
    }

    private static func buildFireEscape(
        minX: CGFloat,
        maxX: CGFloat,
        upperY: CGFloat,
        lowerY: CGFloat
    ) -> SKNode {
        let node = SKNode()
        let iron = hex(0x16191F)
        let w = max(24, maxX - minX)

        for y in [upperY, lowerY] {
            // Balcony steel floor landing.
            addColorRect(CGRect(x: minX, y: y, width: w, height: 2.5), color: iron, z: 0.1, to: node)
            // Top guardrail bar.
            addColorRect(CGRect(x: minX, y: y + 11, width: w, height: 1.5), color: iron, z: 0.1, to: node)
            // Vertical railing pickets.
            var px = minX
            while px <= maxX + 0.5 {
                addColorRect(CGRect(x: px, y: y, width: 1.2, height: 12), color: iron, z: 0.08, to: node)
                px += 6
            }
        }

        // Zig-zag diagonal stair connecting upper landing to lower landing.
        let path = CGMutablePath()
        path.move(to: CGPoint(x: minX + 4, y: upperY + 1))
        path.addLine(to: CGPoint(x: maxX - 8, y: lowerY + 1))
        let stringer = SKShapeNode(path: path)
        stringer.strokeColor = iron
        stringer.lineWidth = 2.0
        node.addChild(stringer)

        let upperRailPath = CGMutablePath()
        upperRailPath.move(to: CGPoint(x: minX + 4, y: upperY + 7))
        upperRailPath.addLine(to: CGPoint(x: maxX - 8, y: lowerY + 7))
        let rail = SKShapeNode(path: upperRailPath)
        rail.strokeColor = iron
        rail.lineWidth = 1.2
        node.addChild(rail)

        // Vertical drop ladder dangling from lower landing.
        let lx = minX + 8
        addColorRect(CGRect(x: lx, y: lowerY - 22, width: 1.4, height: 24), color: iron, z: 0.08, to: node)
        addColorRect(CGRect(x: lx + 6, y: lowerY - 22, width: 1.4, height: 24), color: iron, z: 0.08, to: node)
        var ry = lowerY - 20
        while ry < lowerY {
            addColorRect(CGRect(x: lx, y: ry, width: 7.4, height: 1.2), color: iron, z: 0.09, to: node)
            ry += 5
        }

        return node
    }

    private static func makeRooftopWaterTower(
        centerX: CGFloat,
        baseY: CGFloat,
        theme: ThemePalette
    ) -> SKNode {
        let node = SKNode()
        let steel = blendTint(hex(0x282B33), theme: theme, factor: 0.22)
        let wood = blendTint(hex(0x6E4B35), theme: theme, factor: 0.24)
        let woodDark = blendTint(hex(0x4D3222), theme: theme, factor: 0.24)
        let roof = blendTint(hex(0x3B3E47), theme: theme, factor: 0.24)

        // Steel stilt legs + cross-bracing.
        let stiltH: CGFloat = 18
        addColorRect(CGRect(x: centerX - 10, y: baseY, width: 2, height: stiltH), color: steel, z: 0, to: node)
        addColorRect(CGRect(x: centerX + 8, y: baseY, width: 2, height: stiltH), color: steel, z: 0, to: node)
        let brace = CGMutablePath()
        brace.move(to: CGPoint(x: centerX - 9, y: baseY + 2))
        brace.addLine(to: CGPoint(x: centerX + 9, y: baseY + stiltH - 2))
        brace.move(to: CGPoint(x: centerX + 9, y: baseY + 2))
        brace.addLine(to: CGPoint(x: centerX - 9, y: baseY + stiltH - 2))
        let braceNode = SKShapeNode(path: brace)
        braceNode.strokeColor = steel
        braceNode.lineWidth = 1.0
        node.addChild(braceNode)

        // Platform deck.
        let deckY = baseY + stiltH
        addColorRect(CGRect(x: centerX - 13, y: deckY, width: 26, height: 2.5), color: steel, z: 0.05, to: node)

        // Cylindrical cedar barrel + iron hoops.
        let tankRect = CGRect(x: centerX - 11, y: deckY + 2.5, width: 22, height: 20)
        addColorRect(tankRect, color: wood, z: 0.06, to: node)
        addColorRect(CGRect(x: tankRect.maxX - 5, y: tankRect.minY, width: 5, height: tankRect.height), color: woodDark, z: 0.07, to: node)
        for hoopOffset in [CGFloat(4), CGFloat(10), CGFloat(16)] {
            addColorRect(CGRect(x: tankRect.minX, y: tankRect.minY + hoopOffset, width: tankRect.width, height: 1.5), color: steel, z: 0.09, to: node)
        }

        // Conical shingled roof cap.
        let roofPath = CGMutablePath()
        roofPath.move(to: CGPoint(x: tankRect.minX - 2, y: tankRect.maxY))
        roofPath.addLine(to: CGPoint(x: centerX, y: tankRect.maxY + 11))
        roofPath.addLine(to: CGPoint(x: tankRect.maxX + 2, y: tankRect.maxY))
        roofPath.closeSubpath()
        let roofNode = SKShapeNode(path: roofPath)
        roofNode.fillColor = roof
        roofNode.strokeColor = steel
        roofNode.lineWidth = 0.8
        node.addChild(roofNode)

        return node
    }

    // MARK: - Times Square Sub-Builder

    private static func buildPixelBillboard(
        rect: CGRect,
        primary: UIColor,
        secondary: UIColor,
        style: Int,
        phase: Double
    ) -> SKNode {
        let node = SKNode()
        // Outer glow halo.
        let glow = addColorRect(rect.insetBy(dx: -3, dy: -3), color: primary.withAlphaComponent(0.22), z: 0, to: node)
        // Dark housing frame.
        addColorRect(rect.insetBy(dx: -2, dy: -2), color: hex(0x10131A), z: 0.05, to: node)
        // Poster backdrop.
        addColorRect(rect, color: primary, z: 0.1, to: node)

        switch style {
        case 0:
            // High-contrast diagonal-ish stepped blocks & disc emblem.
            addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.34), color: secondary, z: 0.15, to: node)
            addColorRect(CGRect(x: rect.minX + 6, y: rect.midY, width: rect.width * 0.42, height: rect.height * 0.28), color: hex(0xFFFFFF, alpha: 0.88), z: 0.18, to: node)
            addColorRect(CGRect(x: rect.maxX - 18, y: rect.midY - 2, width: 12, height: 12), color: hex(0x12151E), z: 0.18, to: node)
        case 1:
            // Equalizer vertical graphic bars.
            var bx = rect.minX + 5
            var barIdx = 0
            while bx + 5 < rect.maxX - 4 {
                let bh = rect.height * (0.28 + CGFloat((barIdx * 3) % 5) * 0.12)
                addColorRect(CGRect(x: bx, y: rect.minY + 4, width: 5, height: bh), color: (barIdx % 2 == 0) ? secondary : hex(0xFFFFFF, alpha: 0.85), z: 0.18, to: node)
                bx += 8
                barIdx += 1
            }
        case 2:
            // Bold media poster bands + dark center ticker bar.
            addColorRect(CGRect(x: rect.minX, y: rect.midY - 5, width: rect.width, height: 10), color: hex(0x12141E), z: 0.16, to: node)
            var tx = rect.minX + 5
            while tx + 6 < rect.maxX - 4 {
                addColorRect(CGRect(x: tx, y: rect.midY - 2, width: 6, height: 4), color: secondary, z: 0.2, to: node)
                tx += 9
            }
        default:
            // Split geometric ad poster.
            addColorRect(CGRect(x: rect.minX + rect.width * 0.5, y: rect.minY, width: rect.width * 0.5, height: rect.height), color: secondary, z: 0.15, to: node)
            addColorRect(CGRect(x: rect.minX + 6, y: rect.maxY - 12, width: rect.width - 12, height: 5), color: hex(0xFFFFFF, alpha: 0.86), z: 0.19, to: node)
        }

        let pulse = SKAction.sequence([
            SKAction.wait(forDuration: phase),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.78, duration: 0.8),
                SKAction.fadeAlpha(to: 1.0, duration: 0.8)
            ]))
        ])
        glow.run(pulse)
        return node
    }

    // MARK: - Low-Level Helpers

    @discardableResult
    private static func addColorRect(
        _ rect: CGRect,
        color: UIColor,
        z: CGFloat,
        theme: ThemePalette? = nil,
        tintFactor: CGFloat = 0,
        to parent: SKNode
    ) -> SKSpriteNode {
        let finalColor = theme.map { blendTint(color, theme: $0, factor: tintFactor) } ?? color
        let sprite = SKSpriteNode(color: finalColor, size: CGSize(width: max(0.5, rect.width), height: max(0.5, rect.height)))
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        sprite.zPosition = z
        parent.addChild(sprite)
        return sprite
    }

    private static func addTiledTexture(
        _ baseTexture: SKTexture,
        in frame: CGRect,
        z: CGFloat,
        theme: ThemePalette,
        to parent: SKNode,
        tintable: inout [SKSpriteNode]
    ) {
        let size = baseTexture.size()
        let tileW = max(1, size.width)
        let tileH = max(1, size.height)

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
                    let crop = CGRect(x: 0, y: 1 - normH, width: normW, height: normH)
                    tex = SKTexture(rect: crop, in: baseTexture)
                    tex.filteringMode = .nearest
                } else {
                    tex = baseTexture
                }
                let sprite = SKSpriteNode(texture: tex, size: CGSize(width: w, height: h))
                sprite.position = CGPoint(x: leftX + w * 0.5, y: topY - h * 0.5)
                sprite.zPosition = z
                sprite.color = theme.buildingTint
                sprite.colorBlendFactor = theme.tintStrength
                parent.addChild(sprite)
                tintable.append(sprite)
                leftX += w
            }
            topY -= h
        }
    }

    private static func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    private static func blendTint(_ base: UIColor, theme: ThemePalette, factor: CGFloat) -> UIColor {
        guard factor > 0 else { return base }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        base.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        theme.buildingTint.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let f = min(1, max(0, factor))
        return UIColor(
            red: r1 + (r2 - r1) * f,
            green: g1 + (g2 - g1) * f,
            blue: b1 + (b2 - b1) * f,
            alpha: a1
        )
    }
}

// MARK: - Deterministic Local SplitMix64 RNG

private struct LocalRNG {
    private var state: UInt64

    init(seed: Int) {
        self.state = UInt64(bitPattern: Int64(seed)) ^ 0xD1B5_4A32_D192_ED03
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(in range: Range<Int>) -> Int {
        guard !range.isEmpty else { return range.lowerBound }
        let span = UInt64(range.upperBound - range.lowerBound)
        return range.lowerBound + Int(next() % span)
    }

    mutating func cgFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return range.lowerBound + CGFloat(unit) * (range.upperBound - range.lowerBound)
    }

    mutating func double(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }

    mutating func bool(chance: Double) -> Bool {
        if chance <= 0 { return false }
        if chance >= 1 { return true }
        return double(in: 0.0...1.0) < chance
    }
}

// MARK: - Cached Procedural Pixel Super-Textures

@MainActor
private enum CityTextures {
    static let hutongBrick = makeBrickSuperTile(
        base: 0x98312A,
        alt: 0xA83B33,
        mortar: 0x6F231E,
        speck: 0xB84B3F
    )
    static let brownstoneBrick = makeBrickSuperTile(
        base: 0x6E3A30,
        alt: 0x7F463B,
        mortar: 0x4E2822,
        speck: 0x8F5346
    )
    static let clayTile = makeClayTileSuperTile()
    static let overpassConcrete = makeConcreteSuperTile(base: 0x747A86, alt: 0x6B717D, speck: 0x848B98, seam: 0x565C66)
    static let btsConcrete = makeConcreteSuperTile(base: 0x9DA3AC, alt: 0x9298A2, speck: 0xB0B6BF, seam: 0x737982)
    static let shophouseWall = makeConcreteSuperTile(base: 0x423E40, alt: 0x4B4648, speck: 0x575254, seam: 0x302C2E)
    static let steelFacade = makeSteelPanelSuperTile()
    static let districtConcrete = makeConcreteSuperTile(base: 0x5E6570, alt: 0x565D68, speck: 0x6E7682, seam: 0x434954)
    static let londonBrick = makeBrickSuperTile(
        base: 0x8C433B,
        alt: 0x7E3A33,
        mortar: 0x5B2E29,
        speck: 0xA2564D
    )

    private static func makeBrickSuperTile(base: UInt32, alt: UInt32, mortar: UInt32, speck: UInt32) -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(color(mortar).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var rng = LocalRNG(seed: Int(base))
            let rowH: CGFloat = 8
            let brickW: CGFloat = 16
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                let offset: CGFloat = (row % 2 == 0) ? 0 : -brickW * 0.5
                var x = offset
                while x < size.width {
                    let c = rng.bool(chance: 0.48) ? base : alt
                    cg.setFillColor(color(c).cgColor)
                    cg.fill(CGRect(x: x + 1, y: y + 1, width: brickW - 2, height: rowH - 2))
                    if rng.bool(chance: 0.35) {
                        cg.setFillColor(color(speck).cgColor)
                        cg.fill(CGRect(x: x + 2, y: y + 2, width: 4, height: 2))
                    }
                    x += brickW
                }
                y += rowH
                row += 1
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        return tex
    }

    private static func makeClayTileSuperTile() -> SKTexture {
        let size = CGSize(width: 128, height: 16)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(color(0x474C54).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var x: CGFloat = 0
            while x < size.width {
                cg.setFillColor(color(0x5B616B).cgColor)
                cg.fill(CGRect(x: x + 1, y: 2, width: 6, height: 12))
                cg.setFillColor(color(0x32363D).cgColor)
                cg.fill(CGRect(x: x + 7, y: 0, width: 1, height: 16))
                cg.setFillColor(color(0x767D88).cgColor)
                cg.fill(CGRect(x: x + 2, y: 2, width: 4, height: 3))
                x += 8
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        return tex
    }

    private static func makeConcreteSuperTile(base: UInt32, alt: UInt32, speck: UInt32, seam: UInt32) -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(color(base).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var rng = LocalRNG(seed: Int(base))
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    if rng.bool(chance: 0.45) {
                        cg.setFillColor(color(alt).cgColor)
                        cg.fill(CGRect(x: x, y: y, width: 8, height: 8))
                    }
                    if rng.bool(chance: 0.25) {
                        cg.setFillColor(color(speck).cgColor)
                        cg.fill(CGRect(x: x + 2, y: y + 2, width: 2, height: 2))
                    }
                    x += 8
                }
                y += 8
            }
            cg.setFillColor(color(seam).cgColor)
            for sy in stride(from: CGFloat(31), to: size.height, by: 32) {
                cg.fill(CGRect(x: 0, y: sy, width: size.width, height: 1))
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        return tex
    }

    private static func makeSteelPanelSuperTile() -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(color(0x1C2029).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            cg.setFillColor(color(0x262B38).cgColor)
            for y in stride(from: CGFloat(0), to: size.height, by: 32) {
                for x in stride(from: CGFloat(0), to: size.width, by: 32) {
                    cg.fill(CGRect(x: x + 2, y: y + 2, width: 28, height: 28))
                }
            }
            cg.setFillColor(color(0x363D4D).cgColor)
            for y in stride(from: CGFloat(4), to: size.height, by: 32) {
                for x in stride(from: CGFloat(4), to: size.width, by: 32) {
                    cg.fill(CGRect(x: x, y: y, width: 2, height: 2))
                    cg.fill(CGRect(x: x + 22, y: y, width: 2, height: 2))
                }
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .nearest
        return tex
    }

    private static func color(_ hexValue: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hexValue >> 16) & 0xFF) / 255.0,
            green: CGFloat((hexValue >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hexValue & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}
