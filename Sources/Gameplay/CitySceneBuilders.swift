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

    /// Traffic owns the road and vehicle contacts. All other variants dress the
    /// same city architecture, including legacy office and out-of-city fallbacks.
    static func buildRoof(
        frame: CGRect, city: GameCity, style: ChunkVisualStyle, theme: ThemePalette, seed: Int,
        fillTrafficExit: Bool = false
    ) -> BuiltChunkVisuals {
        if style == .trafficOverpass {
            return buildTrafficJamOverpass(frame: frame, city: city, theme: theme, seed: seed, fillExit: fillTrafficExit)
        }
        // The bridge district is the deck itself. Red cable scribbles on painted houses read as a wireframe.
        if city == .sanFrancisco, style == .sfGoldenGate, frame.width >= 80 {
            let bridge = buildSanFranciscoGoldenGate(frame: frame, theme: theme, seed: seed)
            addCityTrim(frame: frame, city: city, to: bridge.rootNode)
            return bridge
        }

        let facade = buildCityFacade(frame: frame, city: city, theme: theme, seed: seed)
        // Keep signs below the running surface and skyline details behind the runner.
        guard frame.width >= 80 else { return facade }
        var rng = LocalRNG(seed: seed)
        let x = frame.minX + frame.width * rng.cgFloat(in: 0.35...0.65)
        let panel = CGRect(x: x - 24, y: frame.maxY - 49, width: 48, height: 24)
        let base = CGPoint(x: x, y: frame.maxY)
        let detail: SKNode
        switch (city, style) {
        case (.newYork, .timesSquare):
            detail = buildPixelBillboard(rect: panel, primary: hex(0xD93884), secondary: hex(0x25CDE8),
                                         style: rng.int(in: 0..<3), phase: 0)
            detail.zPosition = 2
        case (.beijing, .beijingCBD):
            detail = buildNeonSign(rect: panel, color: hex(0x80D9FF), isVertical: false, pulse: false, phase: 0)
            detail.zPosition = 2
        case (_, .cityAccent):
            detail = buildNeonSign(rect: panel, color: hex(city.profile.skyAccentHex),
                                   isVertical: false, pulse: false, phase: 0)
            detail.zPosition = 2
        case (.london, .londonUnderground):
            detail = makeUndergroundRoundel(center: CGPoint(x: x, y: panel.midY), phase: 0)
            detail.zPosition = 2
        case (.tokyo, .tokyoSuburban):
            detail = makeSwayingPaperLantern(anchor: CGPoint(x: x, y: panel.maxY), bodyColor: hex(0xFF6650),
                                             swayPhase: 0, swayDuration: 2)
            detail.zPosition = 2
        case (.shanghai, .shanghaiLujiazui):
            detail = buildShanghaiSpireFins(frame: frame, theme: theme, rng: &rng)
            detail.zPosition = -3
            detail.alpha = 0.30
        case (.losAngeles, .laBoulevard):
            detail = makePixelPalmTree(base: base, height: 48, theme: theme, phase: 0)
            detail.zPosition = -3
            detail.alpha = 0.30
        case (.bangkok, .bangkokBTS), (.barcelona, .barcelonaPromenade):
            detail = makeHarborOrStationLamp(base: base, height: 36, theme: theme)
            detail.zPosition = -3
            detail.alpha = 0.30
        default:
            return facade
        }
        facade.rootNode.addChild(detail)
        return BuiltChunkVisuals(rootNode: facade.rootNode, solidRects: facade.solidRects,
                                 tintableSprites: facade.tintableSprites, decorNodes: facade.decorNodes + [detail],
                                 overheadBeamNodes: facade.overheadBeamNodes)
    }

    static func buildCityFacade(
        frame: CGRect, city: GameCity, theme: ThemePalette, seed: Int
    ) -> BuiltChunkVisuals {
        let facade: BuiltChunkVisuals
        switch city {
        case .beijing: facade = buildBeijingHutong(frame: frame, theme: theme, seed: seed)
        case .newYork: facade = buildNewYorkBrownstone(frame: frame, theme: theme, seed: seed)
        case .bangkok: facade = buildBangkokNightMarket(frame: frame, theme: theme, seed: seed)
        case .tokyo: facade = buildTokyoShibuya(frame: frame, theme: theme, seed: seed)
        case .shanghai: facade = buildShanghaiShikumen(frame: frame, theme: theme, seed: seed)
        case .london: facade = buildLondonVictorian(frame: frame, theme: theme, seed: seed)
        case .sanFrancisco: facade = buildSanFranciscoVictorian(frame: frame, theme: theme, seed: seed)
        case .losAngeles: facade = buildLosAngelesStudio(frame: frame, theme: theme, seed: seed)
        case .barcelona: facade = buildBarcelonaTerracotta(frame: frame, theme: theme, seed: seed)
        }
        addCityTrim(frame: frame, city: city, to: facade.rootNode)
        return facade
    }

    /// Continue the same inset stripe on catwalks, hall floors and road decks.
    static func addCityTrim(frame: CGRect, city: GameCity, to root: SKNode) {
        let band = CGRect(x: frame.minX, y: frame.maxY - 8, width: frame.width, height: 2)
        addColorRect(band, color: hex(city.profile.skyAccentHex, alpha: 0.78), z: 2, to: root)
    }

    /// Matching upper exterior for a window hallway. The lower exterior is the
    /// regular city facade built by LevelBuilder behind the glass corridor.
    static func buildHallUpperExterior(frame: CGRect, city: GameCity, theme: ThemePalette) -> SKNode {
        let facade = buildCityFacade(frame: frame, city: city, theme: theme, seed: 0x996)
        facade.rootNode.addChild(CitySpecialArt.hallMidWall(frame: frame, city: city))
        facade.rootNode.zPosition = 1.2
        return facade.rootNode
    }

    static func addCollapseCracks(frame: CGRect, to root: SKNode) {
        let path = CGMutablePath()
        for x in stride(from: frame.minX + 22, to: frame.maxX - 10, by: 56) {
            path.move(to: CGPoint(x: x, y: frame.maxY - 1))
            path.addLine(to: CGPoint(x: x - 7, y: frame.maxY - 12))
            path.addLine(to: CGPoint(x: x + 3, y: frame.maxY - 11))
            path.addLine(to: CGPoint(x: x - 5, y: frame.maxY - 26))
        }
        let cracks = SKShapeNode(path: path)
        cracks.strokeColor = hex(0x191720)
        cracks.lineWidth = 2
        cracks.zPosition = 3
        root.addChild(cracks)
    }

    /// Endless towers that will give way. Readable before the runner arrives: splits across the roof
    /// slab, windows knocked out of line, and blocks missing from both parapet corners.
    /// The crack nodes start hairline and are opened by `openCollapseDamage` as the tower reacts.
    static func addTowerDamage(frame: CGRect, seed: Int, to root: SKNode) {
        var rng = SeededRNG(seed: UInt64(bitPattern: Int64(seed)) ^ 0xDA3A_6E11)
        let ink = hex(0x14121A)
        let holder = SKNode()
        holder.name = collapseDamageNodeName
        holder.zPosition = 3.2
        root.addChild(holder)

        // Roof splits: dark notches cut down through the slab, each with a lit broken lip.
        let splits = max(2, min(5, Int(frame.width / 90)))
        for i in 0..<splits {
            let x = frame.minX + frame.width * (CGFloat(i) + 0.5) / CGFloat(splits) + rng.cgFloat(in: -10...10)
            let depth = rng.cgFloat(in: 22...34)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x, y: frame.maxY + 1))
            path.addLine(to: CGPoint(x: x - 5, y: frame.maxY - depth * 0.45))
            path.addLine(to: CGPoint(x: x + 4, y: frame.maxY - depth * 0.6))
            path.addLine(to: CGPoint(x: x - 3, y: frame.maxY - depth))
            let crack = SKShapeNode(path: path)
            crack.strokeColor = ink
            crack.lineWidth = 2.5
            crack.lineCap = .round
            crack.name = collapseCrackNodeName
            holder.addChild(crack)
            let lip = SKShapeNode(path: path)
            lip.strokeColor = UIColor(white: 0.78, alpha: 0.55)
            lip.lineWidth = 1
            lip.position = CGPoint(x: 2, y: 0)
            lip.name = collapseCrackNodeName
            holder.addChild(lip)
        }

        // Facade fracture running down from the roof between the window rows.
        let facade = CGMutablePath()
        var fx = frame.minX + frame.width * rng.cgFloat(in: 0.3...0.7)
        var fy = frame.maxY - 30
        facade.move(to: CGPoint(x: fx, y: fy))
        for _ in 0..<5 {
            fx += rng.cgFloat(in: -9...9)
            fy -= rng.cgFloat(in: 12...20)
            facade.addLine(to: CGPoint(x: fx, y: fy))
        }
        let fracture = SKShapeNode(path: facade)
        fracture.strokeColor = ink.withAlphaComponent(0.85)
        fracture.lineWidth = 2
        fracture.name = collapseCrackNodeName
        holder.addChild(fracture)

        // Windows knocked out of line. Drawn over the facade so the rows no longer line up.
        let glass = hex(0x1B2230)
        let frameTone = UIColor(white: 0.62, alpha: 0.9)
        for row in 0..<2 {
            let count = max(1, Int(frame.width / 64))
            for i in 0..<count where rng.bool(chance: 0.55) {
                let wx = frame.minX + 18 + CGFloat(i) * 64 + rng.cgFloat(in: -4...6)
                guard wx + 14 < frame.maxX - 8 else { continue }
                let wy = frame.maxY - 52 - CGFloat(row) * 34
                let tilt = rng.cgFloat(in: -0.22...0.22)
                let win = SKSpriteNode(color: glass, size: CGSize(width: 12, height: 16))
                win.position = CGPoint(x: wx + rng.cgFloat(in: 3...7), y: wy - rng.cgFloat(in: 2...5))
                win.zRotation = tilt
                holder.addChild(win)
                let sill = SKSpriteNode(color: frameTone, size: CGSize(width: 14, height: 1.5))
                sill.position = CGPoint(x: win.position.x, y: win.position.y - 9)
                sill.zRotation = tilt
                holder.addChild(sill)
            }
        }

        // Blocks missing from both roof corners, with a chipped edge beside each gap.
        for (edgeX, dir) in [(frame.minX, CGFloat(1)), (frame.maxX, CGFloat(-1))] {
            let gap = rng.cgFloat(in: 12...20)
            let bite = SKSpriteNode(color: hex(0x0E0D13), size: CGSize(width: gap, height: 9))
            bite.anchorPoint = CGPoint(x: dir > 0 ? 0 : 1, y: 1)
            bite.position = CGPoint(x: edgeX, y: frame.maxY + 1)
            holder.addChild(bite)
            let chip = SKSpriteNode(color: UIColor(white: 0.7, alpha: 0.6), size: CGSize(width: 3, height: 3))
            chip.position = CGPoint(x: edgeX + dir * (gap + 3), y: frame.maxY - 4)
            holder.addChild(chip)
            // A slab that has slipped down the side, hanging below the roof line.
            let slab = SKSpriteNode(color: hex(0x2A2733), size: CGSize(width: 10, height: 7))
            slab.position = CGPoint(x: edgeX + dir * (gap + 14), y: frame.maxY - 16)
            slab.zRotation = dir * 0.3
            holder.addChild(slab)
        }

        // Hairline until the runner comes near.
        openCollapseDamage(on: root, opening: 0)
    }

    static let collapseDamageNodeName = "towerDamage"
    static let collapseCrackNodeName = "towerCrack"

    /// Opens the cracks from hairline (0) to fully split (1). Windows and missing blocks stay put.
    static func openCollapseDamage(on root: SKNode, opening: CGFloat) {
        guard let holder = root.childNode(withName: collapseDamageNodeName) else { return }
        let t = max(0, min(1, opening))
        for case let crack as SKShapeNode in holder.children where crack.name == collapseCrackNodeName {
            crack.lineWidth = 1 + 3.2 * t
            crack.alpha = 0.7 + 0.3 * t
        }
    }

    private static func bridgeCables(frame: CGRect, intlOrange: UIColor, lightOrange: UIColor) -> SKNode {
        let topY = frame.maxY
        let cableContainer = SKNode()
        cableContainer.zPosition = -0.9
        let midX = frame.midX
        let edgeCableY = topY + 68
        let midCableY = topY + 26
        let ctrlY = midCableY * 2 - edgeCableY
        let start = CGPoint(x: frame.minX, y: edgeCableY)
        let control = CGPoint(x: midX, y: ctrlY)
        let end = CGPoint(x: frame.maxX, y: edgeCableY)
        addQuadCable(from: start, control: control, to: end, thickness: 5.5, color: intlOrange, z: 0.02, to: cableContainer)
        addQuadCable(from: start, control: control, to: end, thickness: 2.2, color: lightOrange, z: 0.04, to: cableContainer)

        var sx = frame.minX + 18
        while sx < frame.maxX - 14 {
            let t = (sx - frame.minX) / max(1, frame.width)
            let cy = (1 - t) * (1 - t) * edgeCableY + 2 * (1 - t) * t * ctrlY + t * t * edgeCableY
            let cableH = max(8, cy - topY)
            addColorRect(CGRect(x: sx - 1.6, y: topY, width: 3.2, height: cableH), color: intlOrange, z: -0.02, to: cableContainer)
            addColorRect(CGRect(x: sx - 0.6, y: topY, width: 1.2, height: cableH), color: lightOrange, z: 0, to: cableContainer)
            addColorRect(CGRect(x: sx - 3, y: cy - 2.5, width: 6, height: 5), color: lightOrange, z: 0.06, to: cableContainer)
            addColorRect(CGRect(x: sx - 2.4, y: topY - 1, width: 4.8, height: 3.2), color: intlOrange, z: 0.05, to: cableContainer)
            sx += 22
        }
        return cableContainer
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
        seed: Int,
        fillExit: Bool = false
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
            addCityTrim(frame: slabRect, city: city, to: root)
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
            var spec = pickVehicleSpec(city: city, index: vehicleIndex, remaining: remaining, rng: &rng)
            // Keep the last roof within 4pt of the takeoff marker. Reserve room for
            // another 34pt car and its widest bumper gap, or finish with this one.
            // Daily runs retain the original packing and contacts.
            if fillExit, remaining - spec.width < 34 + 9 {
                spec.width = remaining >= 34 * 2 + 9 ? remaining - (34 + 9) : remaining
            }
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
            vehicleNode.name = "trafficVehicle"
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
            waterTower.zPosition = -3
            waterTower.alpha = 0.32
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
        let baseTexture: SKTexture = (city.rawValue == "london") ? CityTextures.londonBrick : CityTextures.districtConcrete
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
        switch city.rawValue {
        case "tokyo":
            // Dark charcoal commercial tower base with electric cyan/pink neon accent bands
            // and a crisp konbini emerald/orange storefront trim.
            addColorRect(
                frame,
                color: hex(0x1B1F2A, alpha: 0.80),
                z: 0.2,
                theme: theme,
                tintFactor: 0.16,
                to: root
            )
            let bands: [(CGFloat, UInt32)] = [(26, 0x00F0FF), (64, 0xFF2E9F), (102, 0xFFB830)]
            for (offset, neonHex) in bands {
                let by = topY - offset
                guard by > frame.minY + 10 else { continue }
                addColorRect(CGRect(x: frame.minX, y: by - 1.5, width: frame.width, height: 5), color: hex(neonHex, alpha: 0.22), z: 0.45, to: root)
                addColorRect(CGRect(x: frame.minX, y: by, width: frame.width, height: 2), color: hex(neonHex, alpha: 0.92), z: 0.5, to: root)
            }
            let lowerBandY = max(frame.minY + 4, topY - 120)
            if lowerBandY > frame.minY + 2 && topY - lowerBandY > 36 {
                addColorRect(CGRect(x: frame.minX, y: lowerBandY, width: frame.width, height: 3), color: hex(0x00A651), z: 0.52, to: root)
                addColorRect(CGRect(x: frame.minX, y: lowerBandY + 3, width: frame.width, height: 2.5), color: hex(0xF6F7F9), z: 0.52, to: root)
                addColorRect(CGRect(x: frame.minX, y: lowerBandY + 5.5, width: frame.width, height: 3), color: hex(0xF37021), z: 0.52, to: root)
            }

        case "shanghai":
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

        case "london":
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

        case "sanFrancisco":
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

        case "losAngeles":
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

        case "barcelona":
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

        case "beijing", "newYork", "bangkok":
            break

        default:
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

        // Default lit window grid for cities without custom window builders ("shanghai", "losAngeles", "tokyo").
        if !customWindowsBuilt {
            let isShanghai = city.rawValue == "shanghai"
            let isLosAngeles = city.rawValue == "losAngeles"
            let winW: CGFloat = isShanghai ? 14 : 18
            let winH: CGFloat = isShanghai ? 24 : 18
            let stepX: CGFloat = isShanghai ? 26 : 36
            let stepY: CGFloat = 38
            let startOffset: CGFloat = isLosAngeles ? 58 : 26
            var wy = topY - startOffset - winH
            while wy > max(frame.minY + 12, topY - 148) {
                var wx = frame.minX + 18
                while wx + winW < frame.maxX - 14 {
                    let lit = rng.bool(chance: 0.65)
                    addColorRect(CGRect(x: wx - 1, y: wy - 1, width: winW + 2, height: winH + 2), color: hex(0x161922, alpha: 0.78), z: 0.6, to: root)
                    let fill: UIColor = lit
                        ? (isShanghai && rng.bool(chance: 0.42) ? accentColor.withAlphaComponent(0.84) : hex(0xFFD685, alpha: 0.88))
                        : (isShanghai ? hex(0x13384D, alpha: 0.92) : hex(0x232B3A, alpha: 0.9))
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

    // MARK: - 8. Tokyo Shibuya

    /// Crisp dark charcoal commercial facade packed with bright vertical & horizontal
    /// glowing neon sign strips (electric cyan, hot pink, warm amber), a konbini
    /// emerald/white/orange lower storefront stripe, crosswalk edge dashes along
    /// `frame.maxY`, and glowing rooftop rail lights.
    public static func buildTokyoShibuya(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x5348_4942)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Crisp dark charcoal commercial panel wall.
        addTiledTexture(
            CityTextures.steelFacade,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )
        addColorRect(
            frame,
            color: hex(0x161923, alpha: 0.42),
            z: 0.12,
            theme: theme,
            tintFactor: 0.14,
            to: root
        )

        // Vertical architectural bay dividers.
        var bayX = frame.minX + 54
        while bayX < frame.maxX - 18 {
            addColorRect(
                CGRect(x: bayX, y: frame.minY, width: 2.5, height: frame.height - 10),
                color: hex(0x0E1018),
                z: 0.25,
                to: root
            )
            bayX += 64
        }

        // Subtle white crosswalk stripe edge accent along walkable frame.maxY.
        addColorRect(
            CGRect(x: frame.minX, y: topY - 9, width: frame.width, height: 9),
            color: hex(0x191C26),
            z: 1.25,
            to: root
        )
        addColorRect(
            CGRect(x: frame.minX, y: topY - 10.5, width: frame.width, height: 1.5),
            color: hex(0x00F0FF, alpha: 0.72),
            z: 1.32,
            to: root
        )
        var zebraX = frame.minX + 6
        while zebraX + 10 < frame.maxX - 4 {
            addColorRect(
                CGRect(x: zebraX, y: topY - 5.5, width: 10, height: 3.5),
                color: hex(0xF4F6FA, alpha: 0.92),
                z: 1.38,
                to: root
            )
            zebraX += 18
        }
        // Glowing rooftop rail lights peeking along topY.
        let railY = topY + 2
        addColorRect(
            CGRect(x: frame.minX, y: railY, width: frame.width, height: 1.5),
            color: hex(0x2D3342, alpha: 0.85),
            z: -0.6,
            to: root
        )
        var lx = frame.minX + 16
        var railIdx = 0
        while lx < frame.maxX - 12 {
            let lightColor = (railIdx % 3 == 0) ? hex(0x00F0FF) : (railIdx % 3 == 1 ? hex(0xFF2E9F) : hex(0xFFB830))
            let dot = addColorRect(CGRect(x: lx - 1.5, y: railY + 1, width: 3, height: 2.5), color: lightColor, z: -0.5, to: root)
            let halo = addColorRect(CGRect(x: lx - 3.5, y: railY - 0.5, width: 7, height: 5.5), color: lightColor.withAlphaComponent(0.28), z: -0.55, to: root)
            let pulse = SKAction.sequence([
                SKAction.wait(forDuration: rng.double(in: 0.0...1.2)),
                SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.45, duration: 0.55),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.55)
                ]))
            ])
            dot.run(pulse)
            halo.run(pulse)
            decor.append(dot)
            lx += 28
            railIdx += 1
        }

        // Konbini emerald / white / orange stripe band along lower storefront trim.
        let konbiniTopY = topY - 78
        if konbiniTopY > frame.minY + 14 {
            let kH: CGFloat = 11
            addColorRect(CGRect(x: frame.minX, y: konbiniTopY - kH, width: frame.width, height: kH), color: hex(0xF6F7F9), z: 0.85, to: root)
            addColorRect(CGRect(x: frame.minX, y: konbiniTopY - 3.5, width: frame.width, height: 3.5), color: hex(0x00A651), z: 0.9, to: root)
            addColorRect(CGRect(x: frame.minX, y: konbiniTopY - kH, width: frame.width, height: 3.5), color: hex(0xF37021), z: 0.9, to: root)
            addColorRect(CGRect(x: frame.minX, y: konbiniTopY - kH - 1.5, width: frame.width, height: 1.5), color: hex(0x0E1016), z: 0.92, to: root)

            // Lit convenience-store glass bay below the konbini stripe.
            let storeH: CGFloat = min(38, max(0, (konbiniTopY - kH - 2) - frame.minY))
            if storeH > 10 {
                var sx = frame.minX + 10
                while sx + 38 < frame.maxX - 8 {
                    let sw = min(rng.cgFloat(in: 44...62), frame.maxX - sx - 10)
                    let bayY = konbiniTopY - kH - 2 - storeH
                    addColorRect(CGRect(x: sx, y: bayY, width: sw, height: storeH), color: hex(0xE8F8F5, alpha: 0.72), z: 0.45, to: root)
                    addColorRect(CGRect(x: sx, y: bayY + storeH - 6, width: sw, height: 6), color: hex(0xFFFFFF, alpha: 0.50), z: 0.5, to: root)
                    // Interior shelf pixel bars.
                    addColorRect(CGRect(x: sx + 4, y: bayY + 5, width: sw - 8, height: 3), color: hex(0x2B3748, alpha: 0.65), z: 0.52, to: root)
                    addColorRect(CGRect(x: sx + 6, y: bayY + 12, width: sw - 12, height: 2.5), color: hex(0xF37021, alpha: 0.55), z: 0.52, to: root)
                    addColorRect(CGRect(x: sx + 1, y: bayY, width: 1.5, height: storeH), color: hex(0x161922), z: 0.55, to: root)
                    sx += sw + 10
                }
            }
        }

        // Packed vertical & horizontal glowing Shibuya neon sign strips (cyan, hot pink, amber).
        let neonColors: [UInt32] = [0x00F0FF, 0xFF2E9F, 0xFFB830]
        var nx = frame.minX + 10
        var signIdx = rng.int(in: 0..<neonColors.count)
        while nx < frame.maxX - 20 {
            let isVertical = (signIdx % 3 != 1)
            let neonHex = neonColors[signIdx % neonColors.count]
            let sw: CGFloat = isVertical ? 14 : rng.cgFloat(in: 36...54)
            let sh: CGFloat = isVertical ? rng.cgFloat(in: 42...56) : 16
            let sy = isVertical ? (topY - 72) : (topY - 34 - rng.cgFloat(in: 0...16))
            if nx + sw < frame.maxX - 6 && sy > frame.minY + 10 {
                let sign = buildNeonSign(
                    rect: CGRect(x: nx, y: sy, width: sw, height: sh),
                    color: hex(neonHex),
                    isVertical: isVertical,
                    pulse: true,
                    phase: rng.double(in: 0.0...1.8)
                )
                sign.zPosition = 1.45
                root.addChild(sign)
                decor.append(sign)
            }
            nx += sw + rng.cgFloat(in: 12...24)
            signIdx += 1
        }

        // Compact rooftop billboard frame silhouettes behind topY.
        var bx = frame.minX + 34
        while bx + 28 < frame.maxX - 20 {
            let bh = rng.cgFloat(in: 18...26)
            let bw = rng.cgFloat(in: 24...38)
            let frameNode = SKNode()
            frameNode.zPosition = -0.8
            addColorRect(CGRect(x: bx + 3, y: topY, width: 2, height: bh * 0.45), color: hex(0x282E3D), z: 0, to: frameNode)
            addColorRect(CGRect(x: bx + bw - 5, y: topY, width: 2, height: bh * 0.45), color: hex(0x282E3D), z: 0, to: frameNode)
            let signColor = hex(neonColors[rng.int(in: 0..<neonColors.count)], alpha: 0.72)
            addColorRect(CGRect(x: bx, y: topY + bh * 0.35, width: bw, height: bh * 0.65), color: hex(0x161924), z: 0.04, to: frameNode)
            addColorRect(CGRect(x: bx + 2, y: topY + bh * 0.42, width: bw - 4, height: bh * 0.50), color: signColor, z: 0.08, to: frameNode)
            root.addChild(frameNode)
            decor.append(frameNode)
            bx += bw + rng.cgFloat(in: 54...96)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 9. Tokyo Suburban Viaduct

    /// Elevated commuter rail concrete viaduct with sleek dark steel truss arches,
    /// tiny red/white drink vending machine alcoves along the platform band, warm
    /// hanging paper lanterns, and yellow tactile warning stripe along `frame.maxY`.
    public static func buildTokyoSuburban(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x544F_4B53)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let deckBottomY = max(frame.minY, topY - 46)
        let platformBottomY = max(frame.minY, topY - 76)

        // Concrete viaduct deck slab.
        if deckBottomY < topY {
            let deckRect = CGRect(x: frame.minX, y: deckBottomY, width: frame.width, height: topY - deckBottomY)
            addTiledTexture(
                CityTextures.btsConcrete,
                in: deckRect,
                z: 0.0,
                theme: theme,
                to: root,
                tintable: &tintable
            )
            addColorRect(CGRect(x: frame.minX, y: deckBottomY, width: frame.width, height: 3), color: hex(0x3A414D), z: 0.25, to: root)
        }

        // Sleek dark steel truss arches & piers descending below the deck.
        if deckBottomY > frame.minY + 8 {
            let steelDark = blendTint(hex(0x28303D), theme: theme, factor: 0.20)
            let steelMid = blendTint(hex(0x3D4759), theme: theme, factor: 0.20)
            let bayW: CGFloat = 78
            var archX = frame.minX
            while archX < frame.maxX - 10 {
                let w = min(bayW, frame.maxX - archX)
                let h = deckBottomY - frame.minY
                // Vertical pier column on left edge.
                addColorRect(CGRect(x: archX, y: frame.minY, width: 7, height: h), color: steelDark, z: -0.2, to: root)
                // Recessed concrete arch fill & sleek steel truss diagonal chords.
                if w >= 36 && h >= 24 {
                    let spanMinX = archX + 7
                    let spanW = max(8, w - 7)
                    let archPath = CGMutablePath()
                    archPath.move(to: CGPoint(x: spanMinX, y: deckBottomY - min(h * 0.72, 34)))
                    archPath.addQuadCurve(
                        to: CGPoint(x: spanMinX + spanW, y: deckBottomY - min(h * 0.72, 34)),
                        control: CGPoint(x: spanMinX + spanW * 0.5, y: deckBottomY + 8)
                    )
                    let trussArch = SKShapeNode(path: archPath)
                    trussArch.strokeColor = steelMid
                    trussArch.lineWidth = 3.2
                    trussArch.zPosition = -0.15
                    root.addChild(trussArch)

                    // Vertical truss web bars inside spandrel.
                    var wx = spanMinX + 10
                    while wx < spanMinX + spanW - 6 {
                        addColorRect(CGRect(x: wx, y: deckBottomY - 18, width: 1.5, height: 18), color: steelDark, z: -0.12, to: root)
                        wx += 14
                    }
                    // Tiny horizontal tie chord.
                    addColorRect(CGRect(x: spanMinX, y: deckBottomY - 22, width: spanW, height: 2), color: steelDark, z: -0.1, to: root)
                }
                archX += bayW
            }
            // Right terminal column.
            addColorRect(CGRect(x: frame.maxX - 7, y: frame.minY, width: 7, height: deckBottomY - frame.minY), color: steelDark, z: -0.2, to: root)
        }

        // Tiny red/white Japanese drink vending machine alcoves along the platform band.
        let machineBaseY = topY - 40
        if machineBaseY > frame.minY + 4 {
            var vx = frame.minX + 26
            var vIdx = 0
            while vx + 18 < frame.maxX - 20 {
                let isRed = (vIdx % 2 == 0)
                buildVendingMachineAlcove(
                    origin: CGPoint(x: vx, y: machineBaseY),
                    isRed: isRed,
                    to: root
                )
                vx += rng.cgFloat(in: 72...108)
                vIdx += 1
            }
        }

        // Warm hanging paper lanterns (chochin) strung below the upper eaves lip.
        let eaveY = topY - 8
        addColorRect(CGRect(x: frame.minX, y: eaveY - 2, width: frame.width, height: 2.5), color: hex(0x2D333E), z: 0.9, to: root)
        var lx = frame.minX + 18
        while lx < frame.maxX - 16 {
            let lantern = makeSwayingPaperLantern(
                anchor: CGPoint(x: lx, y: eaveY - 2),
                bodyColor: rng.bool(chance: 0.55) ? hex(0xFFF3D4) : hex(0xE03A32),
                swayPhase: rng.double(in: 0.0...1.8),
                swayDuration: rng.double(in: 2.0...2.8)
            )
            lantern.zPosition = 1.45
            root.addChild(lantern)
            decor.append(lantern)
            lx += 48 + rng.cgFloat(in: 6...16)
        }

        // Yellow tactile warning stripe along walkable frame.maxY.
        let stripeY = topY - 4
        addColorRect(
            CGRect(x: frame.minX, y: stripeY, width: frame.width, height: 4),
            color: hex(0xF5C428),
            z: 1.4,
            theme: theme,
            tintFactor: 0.08,
            to: root
        )
        var tx = frame.minX + 4
        while tx < frame.maxX - 4 {
            addColorRect(CGRect(x: tx, y: stripeY + 1, width: 2.5, height: 2), color: hex(0xD89B0C), z: 1.45, to: root)
            tx += 7
        }
        // Subtle platform band shadow below yellow lip.
        if platformBottomY < stripeY {
            addColorRect(CGRect(x: frame.minX, y: stripeY - 2, width: frame.width, height: 2), color: hex(0x2B303A, alpha: 0.65), z: 1.35, to: root)
        }

        // Background commuter catenary wire masts (purely behind player, z < 0).
        let mastGroup = SKNode()
        mastGroup.zPosition = -1.1
        var mx = frame.minX + 48
        var prevMastX: CGFloat?
        while mx < frame.maxX - 36 {
            let mastH: CGFloat = 42
            addColorRect(CGRect(x: mx - 1.5, y: topY, width: 3, height: mastH), color: hex(0x363E4D), z: 0, to: mastGroup)
            addColorRect(CGRect(x: mx - 9, y: topY + mastH - 3, width: 18, height: 2.5), color: hex(0x2B323E), z: 0.05, to: mastGroup)
            if let prev = prevMastX {
                let path = CGMutablePath()
                let cy = topY + mastH - 3
                path.move(to: CGPoint(x: prev, y: cy))
                path.addQuadCurve(to: CGPoint(x: mx, y: cy), control: CGPoint(x: (prev + mx) * 0.5, y: cy - 6))
                let wire = SKShapeNode(path: path)
                wire.strokeColor = hex(0x1D222C, alpha: 0.65)
                wire.lineWidth = 1.0
                mastGroup.addChild(wire)
            }
            prevMastX = mx
            mx += 124
        }
        root.addChild(mastGroup)
        decor.append(mastGroup)

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 10. Shanghai Shikumen

    /// Classic blue-grey & muted red brick Shikumen archway facades with carved stone
    /// lintels, warm lit lane windows, and bamboo laundry poles with tiny fluttering
    /// pastel shirts/sheets strung across the upper wall.
    public static func buildShanghaiShikumen(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x5348_494B)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Blue-grey brick facade base.
        addTiledTexture(
            CityTextures.shikumenBrick,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Alternating horizontal muted red-brick decorative banding courses.
        let redBand = blendTint(hex(0x8C3B36), theme: theme, factor: 0.18)
        let stoneTrim = blendTint(hex(0xC6C2B8), theme: theme, factor: 0.18)
        for offset in [CGFloat(22), CGFloat(56), CGFloat(92), CGFloat(128)] {
            let cy = topY - offset
            if cy > frame.minY + 4 {
                addColorRect(CGRect(x: frame.minX, y: cy, width: frame.width, height: 6), color: redBand, z: 0.25, to: root)
                addColorRect(CGRect(x: frame.minX, y: cy + 6, width: frame.width, height: 1.5), color: stoneTrim, z: 0.28, to: root)
            }
        }

        // Traditional grey clay-tile roof coping along frame.maxY.
        let capRect = CGRect(x: frame.minX - 3, y: topY - 10, width: frame.width + 6, height: 10)
        addTiledTexture(
            CityTextures.clayTile,
            in: capRect,
            z: 1.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )
        addColorRect(CGRect(x: capRect.minX, y: topY - 2, width: capRect.width, height: 2), color: stoneTrim, z: 1.15, to: root)

        // Shikumen stone-framed archway entrances on wider chunks.
        var archRanges: [ClosedRange<CGFloat>] = []
        if frame.width >= 100 && topY - 98 > frame.minY {
            var ax = frame.minX + 26
            while ax + 46 < frame.maxX - 18 {
                let archW: CGFloat = 46
                let archTop = topY - 34
                let archBottom = max(frame.minY, topY - 96)
                buildShikumenArchway(
                    atX: ax,
                    width: archW,
                    topY: archTop,
                    bottomY: archBottom,
                    stoneColor: stoneTrim,
                    theme: theme,
                    to: root
                )
                archRanges.append((ax - 8)...(ax + archW + 8))
                ax += rng.cgFloat(in: 112...148)
            }
        }

        // Warm lit lane windows with dark wooden mullions.
        let winW: CGFloat = 18
        let winH: CGFloat = 24
        let winY = topY - 46
        if winY > frame.minY + 6 {
            var wx = frame.minX + 18
            while wx + winW < frame.maxX - 14 {
                let midX = wx + winW * 0.5
                let blocked = archRanges.contains { $0.contains(midX) }
                if !blocked {
                    let lit = rng.bool(chance: 0.72)
                    addColorRect(CGRect(x: wx - 2, y: winY - 2, width: winW + 4, height: winH + 4), color: stoneTrim, z: 0.55, to: root)
                    addColorRect(CGRect(x: wx, y: winY, width: winW, height: winH), color: lit ? hex(0xF6C972, alpha: 0.90) : hex(0x28323D), z: 0.62, to: root)
                    addColorRect(CGRect(x: wx + winW * 0.5 - 0.7, y: winY, width: 1.4, height: winH), color: hex(0x3D261C), z: 0.68, to: root)
                    addColorRect(CGRect(x: wx, y: winY + winH * 0.55, width: winW, height: 1.4), color: hex(0x3D261C), z: 0.68, to: root)
                }
                wx += 40
            }
        }

        // Bamboo laundry poles with tiny fluttering pastel shirts/sheets strung across upper wall.
        let garmentColors: [UInt32] = [0xF6F2EA, 0x9AD1D4, 0xF2BAC9, 0xF7E39B, 0xB8D8BA]
        let poleY = topY - 20
        if poleY > frame.minY + 24 {
            var px = frame.minX + 14
            while px + 44 < frame.maxX - 10 {
                let pw = min(rng.cgFloat(in: 54...78), frame.maxX - px - 12)
                let pole = buildBambooLaundryPole(
                    minX: px,
                    maxX: px + pw,
                    y: poleY,
                    colors: garmentColors,
                    rng: &rng
                )
                pole.zPosition = 1.45
                root.addChild(pole)
                decor.append(pole)
                px += pw + rng.cgFloat(in: 30...54)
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

    // MARK: - 11. Shanghai Lujiazui

    /// Sleek reflective teal/cyan glass curtain wall with diagonal mullions, crisp
    /// gold/cyan horizontal neon accent rings, and modern angular roof spire trims
    /// peeking behind the player.
    public static func buildShanghaiLujiazui(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4C55_4A49)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Reflective teal/cyan glass curtain-wall super-texture.
        addTiledTexture(
            CityTextures.glassCurtain,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Subtle sunlit diagonal glass reflection bands.
        let diagNode = SKNode()
        diagNode.zPosition = 0.25
        let diagPath = CGMutablePath()
        var dx = frame.minX - frame.height * 0.35
        while dx < frame.maxX + 16 {
            let x0 = max(frame.minX, dx)
            let x1 = min(frame.maxX, dx + 52)
            let y0 = frame.minY + (x0 - dx) * 1.4
            let y1 = min(topY - 6, frame.minY + (x1 - dx) * 1.4)
            if y1 > y0 && x1 > x0 {
                diagPath.move(to: CGPoint(x: x0, y: y0))
                diagPath.addLine(to: CGPoint(x: x1, y: y1))
            }
            dx += 34
        }
        let diagMullions = SKShapeNode(path: diagPath)
        diagMullions.strokeColor = hex(0x4EE8FF, alpha: 0.28)
        diagMullions.lineWidth = 1.4
        diagNode.addChild(diagMullions)
        root.addChild(diagNode)

        // Vertical structural steel mullions.
        var mx = frame.minX + 16
        while mx < frame.maxX - 8 {
            addColorRect(
                CGRect(x: mx, y: frame.minY, width: 1.8, height: frame.height - 6),
                color: hex(0x16C8E8, alpha: 0.40),
                z: 0.35,
                to: root
            )
            mx += 28
        }

        // Lit reflective office panes scattered subtly across curtain wall.
        var wy = topY - 26
        while wy > max(frame.minY + 10, topY - 140) {
            var wx = frame.minX + 19
            while wx + 18 < frame.maxX - 10 {
                if rng.bool(chance: 0.42) {
                    let isGold = rng.bool(chance: 0.35)
                    addColorRect(
                        CGRect(x: wx, y: wy, width: 22, height: 10),
                        color: isGold ? hex(0xFFD978, alpha: 0.52) : hex(0x6FF2FF, alpha: 0.38),
                        z: 0.3,
                        to: root
                    )
                }
                wx += 28
            }
            wy -= 22
        }

        // Crisp gold & cyan horizontal neon accent rings wrapping the facade.
        let rings: [(CGFloat, UInt32)] = [(20, 0x00E5FF), (56, 0xFFD060), (96, 0x00E5FF), (134, 0xFFD060)]
        for (offset, ringHex) in rings {
            let ry = topY - offset
            guard ry > frame.minY + 8 else { continue }
            let halo = addColorRect(
                CGRect(x: frame.minX, y: ry - 2, width: frame.width, height: 6),
                color: hex(ringHex, alpha: 0.24),
                z: 0.72,
                to: root
            )
            let ring = addColorRect(
                CGRect(x: frame.minX, y: ry, width: frame.width, height: 2.2),
                color: hex(ringHex, alpha: 0.94),
                z: 0.8,
                to: root
            )
            let pulse = SKAction.sequence([
                SKAction.wait(forDuration: rng.double(in: 0.0...1.4)),
                SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.55, duration: 0.9),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.9)
                ]))
            ])
            halo.run(pulse)
            ring.run(pulse)
            decor.append(ring)
        }

        // Sleek brushed-steel walkable crown edge strip along frame.maxY.
        addColorRect(CGRect(x: frame.minX, y: topY - 6, width: frame.width, height: 6), color: hex(0x16384C), z: 1.1, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 2.5, width: frame.width, height: 2.5), color: hex(0x52EEFF), z: 1.25, to: root)

        // Modern angular roof spire trims peeking behind the player.
        let spires = buildShanghaiSpireFins(frame: frame, theme: theme, rng: &rng)
        spires.zPosition = -0.65
        root.addChild(spires)
        decor.append(spires)

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 12. London Victorian

    /// Classic muted London red/ochre brick facade, pale Portland stone belt courses,
    /// tall white-trimmed sash windows with warm amber glow, black wrought-iron balcony
    /// railings, and iconic terracotta chimney pot clusters behind the roofline.
    public static func buildLondonVictorian(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4C4F_4E56)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Muted London red brick facade with warm ochre banding courses.
        addTiledTexture(
            CityTextures.londonBrick,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )
        let ochreBand = blendTint(hex(0xA67D4F, alpha: 0.48), theme: theme, factor: 0.22)
        for offset in [CGFloat(34), CGFloat(82), CGFloat(130)] {
            let cy = topY - offset
            if cy > frame.minY + 6 {
                addColorRect(CGRect(x: frame.minX, y: cy, width: frame.width, height: 5), color: ochreBand, z: 0.2, to: root)
            }
        }

        // Slate mansard eaves strip & pale Portland stone cornice molding.
        let slate = blendTint(hex(0x28313D), theme: theme, factor: 0.20)
        let stone = blendTint(hex(0xDCD5C6), theme: theme, factor: 0.18)
        let whiteTrim = blendTint(hex(0xF6F2E8), theme: theme, factor: 0.14)
        addColorRect(CGRect(x: frame.minX, y: topY - 14, width: frame.width, height: 10), color: slate, z: 0.85, to: root)
        addColorRect(CGRect(x: frame.minX - 2, y: topY - 4, width: frame.width + 4, height: 4), color: stone, z: 1.05, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 16, width: frame.width, height: 2.5), color: stone, z: 0.92, to: root)

        // Stone string courses separating stories.
        for courseOffset in [CGFloat(64), CGFloat(116)] {
            let cy = topY - courseOffset
            if cy > frame.minY + 6 {
                addColorRect(CGRect(x: frame.minX, y: cy, width: frame.width, height: 3.5), color: stone, z: 0.42, to: root)
            }
        }

        // Tall white-trimmed sash windows with warm amber glow & black wrought-iron balcony railings.
        let winW: CGFloat = 18
        let winH: CGFloat = 30
        var wy = topY - 56
        var rowIdx = 0
        while wy > max(frame.minY + 10, topY - 150) {
            var wx = frame.minX + 18
            while wx + winW < frame.maxX - 14 {
                buildWhiteSashWindowWithBalcony(
                    rect: CGRect(x: wx, y: wy, width: winW, height: winH),
                    lit: rng.bool(chance: 0.68),
                    addBalcony: rowIdx == 0,
                    trimColor: whiteTrim,
                    stoneColor: stone,
                    to: root
                )
                wx += 38
            }
            wy -= 52
            rowIdx += 1
        }

        // Iconic terracotta chimney pot clusters peeking behind roofline.
        let chimneys = buildLondonChimneys(frame: frame, theme: theme, rng: &rng)
        chimneys.zPosition = -0.65
        root.addChild(chimneys)
        decor.append(chimneys)

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 13. London Underground Viaduct

    /// Concrete/brick tube overpass viaduct with the iconic navy/red horizontal
    /// Underground stripe motif, glowing station roundel accent blocks, and
    /// yellow safety lip along `frame.maxY`.
    public static func buildLondonUnderground(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4C55_4E44)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let deckBottomY = max(frame.minY, topY - 40)

        // Upper concrete viaduct deck slab.
        if deckBottomY < topY {
            let deckRect = CGRect(x: frame.minX, y: deckBottomY, width: frame.width, height: topY - deckBottomY)
            addTiledTexture(
                CityTextures.overpassConcrete,
                in: deckRect,
                z: 0.0,
                theme: theme,
                to: root,
                tintable: &tintable
            )
            addColorRect(CGRect(x: frame.minX, y: deckBottomY, width: frame.width, height: 3), color: hex(0x2B303A), z: 0.25, to: root)
        }

        // Classic Victorian red-brick tube viaduct arches descending beneath the concrete deck.
        if deckBottomY > frame.minY + 10 {
            let brickRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: deckBottomY - frame.minY)
            addTiledTexture(
                CityTextures.londonBrick,
                in: brickRect,
                z: -0.2,
                theme: theme,
                to: root,
                tintable: &tintable
            )
            let archW: CGFloat = 68
            var ax = frame.minX + 12
            while ax + 34 < frame.maxX - 8 {
                let openingW: CGFloat = min(46, frame.maxX - ax - 10)
                let archH = min(48, max(16, deckBottomY - frame.minY - 6))
                let archBottom = deckBottomY - 6 - archH
                buildRecessedArchOpening(
                    rect: CGRect(x: ax, y: archBottom, width: openingW, height: archH),
                    voidColor: hex(0x161922, alpha: 0.88),
                    trimColor: blendTint(hex(0xC9C2B4), theme: theme, factor: 0.16),
                    z: -0.05,
                    to: root
                )
                ax += archW
            }
        }

        // Iconic Underground navy / white / red horizontal stripe motif along the deck facade.
        let bandY = topY - 25
        if bandY > frame.minY + 4 {
            addColorRect(CGRect(x: frame.minX, y: bandY, width: frame.width, height: 4), color: hex(0x113B92), z: 0.85, to: root)
            addColorRect(CGRect(x: frame.minX, y: bandY + 4, width: frame.width, height: 2), color: hex(0xF6F7F9), z: 0.86, to: root)
            addColorRect(CGRect(x: frame.minX, y: bandY + 6, width: frame.width, height: 4), color: hex(0xDC241F), z: 0.85, to: root)
            addColorRect(CGRect(x: frame.minX, y: bandY - 1.5, width: frame.width, height: 1.5), color: hex(0x1B1F29), z: 0.88, to: root)
        }

        // Glowing station roundel accent blocks mounted along the motif band.
        let roundelY = topY - 20
        if roundelY > frame.minY + 10 {
            var rx = frame.minX + 38
            while rx < frame.maxX - 30 {
                let roundel = makeUndergroundRoundel(
                    center: CGPoint(x: rx, y: roundelY),
                    phase: rng.double(in: 0.0...1.6)
                )
                roundel.zPosition = 1.25
                root.addChild(roundel)
                decor.append(roundel)
                rx += rng.cgFloat(in: 84...116)
            }
        }

        // Yellow safety lip along walkable frame.maxY.
        let lipY = topY - 4
        addColorRect(
            CGRect(x: frame.minX, y: lipY, width: frame.width, height: 4),
            color: hex(0xF5C428),
            z: 1.4,
            theme: theme,
            tintFactor: 0.08,
            to: root
        )
        addColorRect(CGRect(x: frame.minX, y: lipY - 1.5, width: frame.width, height: 1.5), color: hex(0x23262E), z: 1.38, to: root)

        // Vintage cast-iron station lamp posts behind topY (z < 0).
        var lampX = frame.minX + 52
        while lampX < frame.maxX - 42 {
            let lamp = makeHarborOrStationLamp(base: CGPoint(x: lampX, y: topY), height: 34, theme: theme)
            lamp.zPosition = -0.8
            root.addChild(lamp)
            decor.append(lamp)
            lampX += rng.cgFloat(in: 98...134)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 14. San Francisco Victorian (Painted Ladies)

    /// Iconic Painted Ladies pastel vertical row-house strips (sage, dusty-rose,
    /// butter-cream, slate-blue) with crisp white trim moldings, projecting bay
    /// windows, and pitched gable silhouettes peeking behind the roofline.
    public static func buildSanFranciscoVictorian(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x5346_5649)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let pastelPalette: [UInt32] = [0x8FB19D, 0xC99094, 0xEFE4CC, 0x7A97B2]
        let trimWhite = blendTint(hex(0xF8F4EA), theme: theme, factor: 0.14)
        let roofSlate = blendTint(hex(0x36414F), theme: theme, factor: 0.22)

        // Base texture behind trims so theme blending stays subtle and organic.
        addTiledTexture(
            CityTextures.districtConcrete,
            in: frame,
            z: -0.1,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        let bayW: CGFloat = 48
        var bx = frame.minX
        var bayIdx = rng.int(in: 0..<pastelPalette.count)
        while bx < frame.maxX - 1 {
            let w = min(bayW, frame.maxX - bx)
            let sidingColor = blendTint(hex(pastelPalette[bayIdx % pastelPalette.count]), theme: theme, factor: 0.20)
            addColorRect(
                CGRect(x: bx, y: frame.minY, width: w, height: frame.height - 6),
                color: sidingColor,
                z: 0.2,
                to: root
            )
            // Vertical corner pilaster trim separating each row-house.
            addColorRect(
                CGRect(x: bx, y: frame.minY, width: 2.5, height: frame.height - 6),
                color: trimWhite,
                z: 0.42,
                to: root
            )
            // Crisp horizontal clapboard siding shadow lines.
            var sy = topY - 22
            while sy > max(frame.minY + 4, topY - 144) {
                addColorRect(
                    CGRect(x: bx + 2.5, y: sy, width: max(0, w - 2.5), height: 1),
                    color: hex(0x28323B, alpha: 0.16),
                    z: 0.3,
                    to: root
                )
                sy -= 7
            }

            // Crisp white dentil cornice molding along walkable frame.maxY.
            addColorRect(CGRect(x: bx, y: topY - 5, width: w, height: 5), color: trimWhite, z: 1.05, to: root)
            addColorRect(CGRect(x: bx, y: topY - 12, width: w, height: 3), color: trimWhite, z: 0.95, to: root)
            var dx = bx + 4
            while dx < bx + w - 4 {
                addColorRect(CGRect(x: dx, y: topY - 15, width: 2.5, height: 3), color: trimWhite, z: 0.96, to: root)
                dx += 7
            }

            // Projecting angled Victorian bay windows + pitched gable roof silhouette.
            if w >= 30 {
                let bayWinW = min(30, w - 12)
                let bayWinX = bx + (w - bayWinW) * 0.5
                var wy = topY - 52
                while wy > max(frame.minY + 14, topY - 144) {
                    buildSFBayWindow(
                        rect: CGRect(x: bayWinX, y: wy, width: bayWinW, height: 24),
                        lit: rng.bool(chance: 0.68),
                        trimColor: trimWhite,
                        to: root
                    )
                    wy -= 44
                }

                // Pitched gable silhouette peeking behind topY (z < 0).
                let gableH: CGFloat = rng.cgFloat(in: 14...20)
                let gablePath = CGMutablePath()
                gablePath.move(to: CGPoint(x: bx + 3, y: topY - 1))
                gablePath.addLine(to: CGPoint(x: bx + w * 0.5, y: topY + gableH))
                gablePath.addLine(to: CGPoint(x: bx + w - 3, y: topY - 1))
                gablePath.closeSubpath()
                let gable = SKShapeNode(path: gablePath)
                gable.fillColor = roofSlate
                gable.strokeColor = .clear
                gable.lineWidth = 0
                gable.zPosition = -0.65
                root.addChild(gable)
                addColorRect(CGRect(x: bx + 3, y: topY - 2, width: max(4, w - 6), height: 2.5), color: trimWhite, z: -0.62, to: root)
                decor.append(gable)

                // Tiny white attic finial dot inside gable.
                let attic = addColorRect(
                    CGRect(x: bx + w * 0.5 - 3, y: topY + 2, width: 6, height: 6),
                    color: rng.bool(chance: 0.6) ? hex(0xFBE09B, alpha: 0.85) : hex(0x273545),
                    z: -0.6,
                    to: root
                )
                decor.append(attic)
            }

            bx += w
            bayIdx += 1
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 15. San Francisco Golden Gate

    /// Signature International Orange (`#C0362C`) steel deck: solid plate, filled braces,
    /// riveted chords, a thick main cable with clamped suspenders, and a roadway edge
    /// along `frame.maxY`. No wireframe strokes.
    public static func buildSanFranciscoGoldenGate(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x474F_4C44)
        let root = SKNode()
        let tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY
        let intlOrange = blendTint(hex(0xC0362C), theme: theme, factor: 0.10)
        let darkOrange = blendTint(hex(0x8E231B), theme: theme, factor: 0.14)
        let lightOrange = blendTint(hex(0xDF5246), theme: theme, factor: 0.10)

        // Truss girder vertical depth beneath walkable roadway edge.
        let deckDepth: CGFloat = min(56, max(28, frame.height - 6))
        let trussBottomY = topY - deckDepth

        // Subtle steel background backing inside deck slab for readability.
        addColorRect(
            CGRect(x: frame.minX, y: trussBottomY, width: frame.width, height: deckDepth),
            color: hex(0x2B1919, alpha: 0.48),
            z: -0.05,
            to: root
        )

        // Heavy International Orange top & bottom horizontal chords.
        addColorRect(CGRect(x: frame.minX, y: topY - 11, width: frame.width, height: 6), color: intlOrange, z: 0.65, to: root)
        addColorRect(CGRect(x: frame.minX, y: trussBottomY, width: frame.width, height: 6), color: darkOrange, z: 0.65, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 11, width: frame.width, height: 1.5), color: lightOrange, z: 0.72, to: root)
        var rivetX = frame.minX + 8
        while rivetX < frame.maxX - 4 {
            addColorRect(CGRect(x: rivetX, y: topY - 9.2, width: 2, height: 2), color: hex(0xF0C2B0), z: 0.78, to: root)
            addColorRect(CGRect(x: rivetX, y: trussBottomY + 2, width: 2, height: 2), color: hex(0x5C1814), z: 0.78, to: root)
            rivetX += 16
        }

        // Solid plate, then filled X-braces with a lit edge. The deck reads as steel, not a sketch.
        addColorRect(
            CGRect(x: frame.minX, y: trussBottomY + 6, width: frame.width, height: max(4, deckDepth - 17)),
            color: darkOrange,
            z: 0.42,
            to: root
        )
        let panelW: CGFloat = 34
        var px = frame.minX
        while px < frame.maxX - 2 {
            let x1 = min(frame.maxX, px + panelW)
            let y0 = trussBottomY + 5
            let y1 = topY - 10
            addBeam(from: CGPoint(x: px, y: y0), to: CGPoint(x: x1, y: y1), thickness: 5, color: intlOrange, z: 0.52, to: root)
            addBeam(from: CGPoint(x: x1, y: y0), to: CGPoint(x: px, y: y1), thickness: 5, color: intlOrange, z: 0.52, to: root)
            addBeam(from: CGPoint(x: px, y: y0), to: CGPoint(x: x1, y: y1), thickness: 1.6, color: lightOrange, z: 0.56, to: root)
            addColorRect(CGRect(x: px - 2, y: trussBottomY + 4, width: 4, height: max(4, y1 - y0 + 2)), color: intlOrange, z: 0.58, to: root)
            addColorRect(CGRect(x: px - 3, y: y1 - 3, width: 6, height: 6), color: lightOrange, z: 0.74, to: root)
            addColorRect(CGRect(x: px - 1.2, y: y1 - 1.2, width: 2.4, height: 2.4), color: hex(0xF2C2B4), z: 0.76, to: root)
            addColorRect(CGRect(x: px - 3, y: y0 - 2, width: 6, height: 6), color: darkOrange, z: 0.74, to: root)
            px += panelW
        }

        // One tower per wide deck, kept behind the runner.
        if frame.width >= 220 {
            let towerX = frame.midX
            let towerH: CGFloat = 78
            addColorRect(CGRect(x: towerX - 9, y: topY, width: 7, height: towerH), color: intlOrange, z: -0.8, to: root)
            addColorRect(CGRect(x: towerX + 2, y: topY, width: 7, height: towerH), color: darkOrange, z: -0.78, to: root)
            addColorRect(CGRect(x: towerX - 12, y: topY + 28, width: 24, height: 4), color: lightOrange, z: -0.76, to: root)
            addColorRect(CGRect(x: towerX - 12, y: topY + 54, width: 24, height: 4), color: lightOrange, z: -0.76, to: root)
            addColorRect(CGRect(x: towerX - 11, y: topY + towerH, width: 22, height: 6), color: intlOrange, z: -0.74, to: root)
        }

        // Twin Art-Deco vertical support legs below the truss deck.
        if trussBottomY > frame.minY + 6 {
            let legPositions = frame.width >= 180
                ? [frame.minX + 34, frame.maxX - 34]
                : [frame.midX]
            for cx in legPositions {
                addColorRect(CGRect(x: cx - 10, y: frame.minY, width: 20, height: trussBottomY - frame.minY), color: intlOrange, z: -0.2, to: root)
                addColorRect(CGRect(x: cx + 4, y: frame.minY, width: 6, height: trussBottomY - frame.minY), color: darkOrange, z: -0.15, to: root)
                addColorRect(CGRect(x: cx - 10, y: frame.minY, width: 3, height: trussBottomY - frame.minY), color: lightOrange, z: -0.15, to: root)
            }
        }

        // Crisp steel roadway edge deck along walkable frame.maxY.
        addColorRect(CGRect(x: frame.minX, y: topY - 5, width: frame.width, height: 5), color: hex(0x323740), z: 1.25, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 2, width: frame.width, height: 2), color: hex(0xD8DCE4), z: 1.38, to: root)

        let cableContainer = bridgeCables(frame: frame, intlOrange: intlOrange, lightOrange: lightOrange)
        root.addChild(cableContainer)
        decor.append(cableContainer)

        // Warm aviation beacon accents mounted on slim deck pylons.
        var bx = frame.minX + 28
        while bx < frame.maxX - 24 {
            let pylonH: CGFloat = 18
            addColorRect(CGRect(x: bx - 1.5, y: topY, width: 3, height: pylonH), color: darkOrange, z: -0.6, to: root)
            let halo = addColorRect(CGRect(x: bx - 4.5, y: topY + pylonH - 2, width: 9, height: 9), color: hex(0xFF5238, alpha: 0.32), z: -0.55, to: root)
            let bulb = addColorRect(CGRect(x: bx - 1.8, y: topY + pylonH + 0.5, width: 3.6, height: 3.6), color: hex(0xFF6B4A), z: -0.5, to: root)
            let blink = SKAction.sequence([
                SKAction.wait(forDuration: rng.double(in: 0.0...1.6)),
                SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.35, duration: 0.85),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.85)
                ]))
            ])
            halo.run(blink)
            bulb.run(blink)
            decor.append(bulb)
            bx += rng.cgFloat(in: 92...128)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 16. Los Angeles Studio

    /// Sunlit cream/sand stucco soundstage facade with corrugated steel doors, retro
    /// turquoise & coral diner awnings, warm movie-set string bulbs, and tall slender
    /// pixel palm tree crowns peeking above the roof behind the player.
    public static func buildLosAngelesStudio(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4C41_5354)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Sunlit cream/sand stucco facade.
        addTiledTexture(
            CityTextures.stuccoCream,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Clean mid-century parapet cap along walkable frame.maxY.
        let coral = blendTint(hex(0xFF6B57), theme: theme, factor: 0.12)
        let turquoise = blendTint(hex(0x2EC4B6), theme: theme, factor: 0.12)
        addColorRect(CGRect(x: frame.minX, y: topY - 5, width: frame.width, height: 5), color: hex(0xF6EDE0), z: 1.05, theme: theme, tintFactor: 0.16, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 9, width: frame.width, height: 4), color: turquoise, z: 0.95, to: root)
        addColorRect(CGRect(x: frame.minX, y: topY - 12, width: frame.width, height: 3), color: coral, z: 0.92, to: root)

        // Recessed industrial corrugated steel soundstage doors + retro diner awnings.
        let bayY = topY - 96
        if bayY > frame.minY + 4 {
            var bx = frame.minX + 16
            var bayIdx = 0
            while bx + 54 < frame.maxX - 10 {
                let bw = min(rng.cgFloat(in: 56...74), frame.maxX - bx - 12)
                let doorH: CGFloat = 56
                let isTurquoise = (bayIdx % 2 == 0)

                // Corrugated steel roll-up door.
                let doorRect = CGRect(x: bx + 4, y: bayY, width: bw - 8, height: doorH)
                addColorRect(doorRect.insetBy(dx: -2, dy: -1), color: hex(0x3D434D), z: 0.35, to: root)
                addColorRect(doorRect, color: hex(0x7A8390), z: 0.4, to: root)
                var sy = doorRect.minY + 4
                while sy < doorRect.maxY - 2 {
                    addColorRect(CGRect(x: doorRect.minX, y: sy, width: doorRect.width, height: 1.5), color: hex(0x525A66), z: 0.45, to: root)
                    sy += 5
                }

                // Retro turquoise / coral striped diner awning above door.
                let awning = buildCorrugatedAwning(
                    x: bx,
                    topY: bayY + doorH + 14,
                    width: bw,
                    height: 14,
                    bright: isTurquoise ? turquoise : coral,
                    dark: blendTint(hex(0xFFF3DE), theme: theme, factor: 0.14)
                )
                awning.zPosition = 0.95
                root.addChild(awning)

                bx += bw + rng.cgFloat(in: 18...32)
                bayIdx += 1
            }
        }

        // Warm movie-set string bulbs draped right along the upper facade.
        let lights = buildFairyLightString(
            minX: frame.minX + 8,
            maxX: frame.maxX - 8,
            topY: topY - 14,
            rng: &rng
        )
        lights.zPosition = 1.45
        root.addChild(lights)
        decor.append(lights)

        // Tall slender pixel palm tree crowns peeking above the roof behind player (z < 0).
        var px = frame.minX + 36
        while px < frame.maxX - 28 {
            let palm = makePixelPalmTree(
                base: CGPoint(x: px, y: topY - 2),
                height: rng.cgFloat(in: 36...52),
                theme: theme,
                phase: rng.double(in: 0.0...1.6)
            )
            palm.zPosition = -0.68
            root.addChild(palm)
            decor.append(palm)
            px += rng.cgFloat(in: 84...122)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 17. Los Angeles Boulevard

    /// Palm-lined Sunset Boulevard neon strip with glowing cinema marquee dot-light
    /// canopy, retro pastel horizontal fins, and swaying palm silhouettes.
    public static func buildLosAngelesBoulevard(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4C41_424C)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Twilight slate/plum stucco base for vivid retro marquee contrast.
        addTiledTexture(
            CityTextures.shophouseWall,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )
        addColorRect(frame, color: hex(0x2D263E, alpha: 0.45), z: 0.12, theme: theme, tintFactor: 0.16, to: root)

        // Retro pastel horizontal architectural fins across the facade.
        let fins: [(CGFloat, CGFloat, UInt32)] = [
            (6, 3.5, 0xFF8C7A),   // coral
            (11, 2.5, 0x5EEAD4),  // mint turquoise
            (15, 2.0, 0xFDE08D),  // butter gold
            (62, 3.0, 0xC4B5FD),  // pastel lavender
            (67, 2.0, 0x5EEAD4)
        ]
        for (offset, fh, fHex) in fins {
            let fy = topY - offset
            if fy > frame.minY + 4 {
                addColorRect(CGRect(x: frame.minX, y: fy, width: frame.width, height: fh), color: hex(fHex), z: 0.9, theme: theme, tintFactor: 0.12, to: root)
            }
        }

        // Glowing cinema marquee dot-light canopy along upper boulevard band.
        let marqueeTopY = topY - 22
        if marqueeTopY - 26 > frame.minY + 8 {
            var mx = frame.minX + 12
            var mIdx = 0
            while mx + 64 < frame.maxX - 8 {
                let mw = min(rng.cgFloat(in: 72...102), frame.maxX - mx - 10)
                let marquee = buildCinemaMarquee(
                    rect: CGRect(x: mx, y: marqueeTopY - 24, width: mw, height: 24),
                    accentHex: (mIdx % 2 == 0) ? 0xFF5E99 : 0x4DF3FF,
                    phase: rng.double(in: 0.0...1.6)
                )
                marquee.zPosition = 1.35
                root.addChild(marquee)
                decor.append(marquee)
                mx += mw + rng.cgFloat(in: 18...34)
                mIdx += 1
            }
        }

        // Warm lit boulevard storefront windows below the marquee.
        let winY = topY - 104
        if winY > frame.minY + 4 {
            var wx = frame.minX + 18
            while wx + 32 < frame.maxX - 12 {
                let lit = rng.bool(chance: 0.72)
                addColorRect(CGRect(x: wx - 1.5, y: winY - 1.5, width: 35, height: 25), color: hex(0x16141F), z: 0.4, to: root)
                addColorRect(CGRect(x: wx, y: winY, width: 32, height: 22), color: lit ? hex(0xFFB86B, alpha: 0.65) : hex(0x28213A), z: 0.48, to: root)
                wx += 48 + rng.cgFloat(in: 0...14)
            }
        }

        // Palm silhouettes lining Sunset Boulevard behind topY (z < 0).
        var palmX = frame.minX + 30
        while palmX < frame.maxX - 24 {
            let palm = makeSwayingPalmSilhouette(
                base: CGPoint(x: palmX, y: topY - 2),
                height: rng.cgFloat(in: 36...50),
                lean: rng.cgFloat(in: -8...8),
                theme: theme,
                phase: rng.double(in: 0.0...1.6)
            )
            palm.zPosition = -0.7
            root.addChild(palm)
            decor.append(palm)
            palmX += rng.cgFloat(in: 74...108)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - 18. Barcelona Terracotta

    /// Warm Mediterranean ochre/terracotta plaster walls, tall arched wooden shutters,
    /// black wrought-iron balconies, colorful Gaudí mosaic tile cornice band along the
    /// roofline, and striped café awnings.
    public static func buildBarcelonaTerracotta(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4243_4E54)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        let decor: [SKNode] = []

        let topY = frame.maxY

        // Warm ochre/terracotta Mediterranean plaster facade.
        addTiledTexture(
            CityTextures.terracottaPlaster,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Cream stone cornice lip along walkable frame.maxY.
        let stoneTrim = blendTint(hex(0xF5E7CE), theme: theme, factor: 0.16)
        addColorRect(CGRect(x: frame.minX, y: topY - 4, width: frame.width, height: 4), color: stoneTrim, z: 1.15, to: root)

        // Colorful Gaudí trencadís mosaic tile cornice band along the roofline.
        let mosaicColors: [UInt32] = [0x2FD3B2, 0x2D6CC0, 0xF6BE35, 0xE85F47, 0xF5EFE0]
        let bandY = topY - 15
        addColorRect(CGRect(x: frame.minX, y: bandY - 1, width: frame.width, height: 11), color: hex(0x3D261C, alpha: 0.72), z: 0.85, to: root)
        var tx = frame.minX + 2
        var tileIdx = rng.int(in: 0..<mosaicColors.count)
        while tx + 6 < frame.maxX - 1 {
            addColorRect(CGRect(x: tx, y: bandY + 4.5, width: 6, height: 4.5), color: hex(mosaicColors[tileIdx % mosaicColors.count]), z: 0.92, theme: theme, tintFactor: 0.08, to: root)
            addColorRect(CGRect(x: tx + 1, y: bandY, width: 5, height: 4), color: hex(mosaicColors[(tileIdx + 2) % mosaicColors.count]), z: 0.92, theme: theme, tintFactor: 0.08, to: root)
            tx += 8
            tileIdx += 1
        }

        // Tall arched windows flanked by wooden shutters & black wrought-iron balconies.
        let winW: CGFloat = 18
        let winH: CGFloat = 30
        let winY = topY - 58
        if winY > frame.minY + 14 {
            var wx = frame.minX + 24
            while wx + winW < frame.maxX - 20 {
                buildBarcelonaShutteredWindow(
                    rect: CGRect(x: wx, y: winY, width: winW, height: winH),
                    lit: rng.bool(chance: 0.70),
                    shutterColor: blendTint(rng.bool(chance: 0.65) ? hex(0x3E6B4F) : hex(0x6E4229), theme: theme, factor: 0.16),
                    trimColor: stoneTrim,
                    to: root
                )
                wx += 46
            }
        }

        // Lower striped café awnings along ground storefront level.
        let awningY = topY - 72
        if awningY - 16 > frame.minY + 4 {
            var ax = frame.minX + 12
            var aIdx = 0
            while ax + 44 < frame.maxX - 10 {
                let aw = min(rng.cgFloat(in: 48...66), frame.maxX - ax - 12)
                let primaryHex: UInt32 = (aIdx % 2 == 0) ? 0xD94B38 : 0x1E9C94
                let awning = buildCorrugatedAwning(
                    x: ax,
                    topY: awningY,
                    width: aw,
                    height: 13,
                    bright: blendTint(hex(primaryHex), theme: theme, factor: 0.12),
                    dark: blendTint(hex(0xFAF2E1), theme: theme, factor: 0.12)
                )
                awning.zPosition = 1.05
                root.addChild(awning)
                ax += aw + rng.cgFloat(in: 14...26)
                aIdx += 1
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

    // MARK: - 19. Barcelona Promenade

    /// Sunlit stone coastal arch viaduct with rhythmic curved arcade openings beneath
    /// the deck, crisp turquoise sea-glass mosaic trim line along `frame.maxY`, and
    /// warm harbor lamp brackets peeking behind the player.
    public static func buildBarcelonaPromenade(
        frame: CGRect,
        theme: ThemePalette,
        seed: Int
    ) -> BuiltChunkVisuals {
        var rng = LocalRNG(seed: seed ^ 0x4243_4E50)
        let root = SKNode()
        var tintable: [SKSpriteNode] = []
        var decor: [SKNode] = []

        let topY = frame.maxY

        // Sunlit warm coastal stone masonry wall/viaduct.
        addTiledTexture(
            CityTextures.coastalStone,
            in: frame,
            z: 0.0,
            theme: theme,
            to: root,
            tintable: &tintable
        )

        // Subtle sandstone string course below sea-glass mosaic deck lip.
        let stoneLight = blendTint(hex(0xF0DFC2), theme: theme, factor: 0.16)
        addColorRect(CGRect(x: frame.minX, y: topY - 12, width: frame.width, height: 3), color: stoneLight, z: 0.65, to: root)

        // Rhythmic curved coastal arcade openings beneath the promenade deck.
        let arcadeTopY = topY - 22
        if arcadeTopY > frame.minY + 16 {
            let bayW: CGFloat = 62
            var ax = frame.minX + 12
            while ax + 34 < frame.maxX - 8 {
                let openW: CGFloat = min(40, frame.maxX - ax - 10)
                let openH = min(56, max(18, arcadeTopY - frame.minY - 4))
                buildRecessedArchOpening(
                    rect: CGRect(x: ax, y: arcadeTopY - openH, width: openW, height: openH),
                    voidColor: hex(0x163847, alpha: 0.85),
                    trimColor: stoneLight,
                    z: 0.35,
                    to: root
                )
                ax += bayW
            }
        }

        // Crisp turquoise sea-glass mosaic trim line along walkable frame.maxY.
        let seaGlassColors: [UInt32] = [0x1AD1BE, 0x46E8D8, 0x0F9E96, 0xB8F8F0]
        addColorRect(CGRect(x: frame.minX, y: topY - 7, width: frame.width, height: 7), color: hex(0x0B5459), z: 1.1, to: root)
        var gx = frame.minX + 1
        var gIdx = rng.int(in: 0..<seaGlassColors.count)
        while gx + 5 < frame.maxX {
            let w = min(6, frame.maxX - gx)
            addColorRect(CGRect(x: gx, y: topY - 5, width: w, height: 4), color: hex(seaGlassColors[gIdx % seaGlassColors.count]), z: 1.28, to: root)
            gx += 7
            gIdx += 1
        }
        addColorRect(CGRect(x: frame.minX, y: topY - 1.5, width: frame.width, height: 1.5), color: hex(0xE8FAF7), z: 1.38, to: root)

        // Warm harbor lamp brackets rising behind the promenade edge (z < 0).
        var lampX = frame.minX + 42
        while lampX < frame.maxX - 32 {
            let lamp = makeHarborOrStationLamp(base: CGPoint(x: lampX, y: topY), height: 36, theme: theme)
            lamp.zPosition = -0.7
            root.addChild(lamp)
            decor.append(lamp)
            lampX += rng.cgFloat(in: 92...126)
        }

        return BuiltChunkVisuals(
            rootNode: root,
            solidRects: [frame],
            tintableSprites: tintable,
            decorNodes: decor,
            overheadBeamNodes: []
        )
    }

    // MARK: - Wave 5A Shared City Sub-Builders

    private static func buildVendingMachineAlcove(
        origin: CGPoint,
        isRed: Bool,
        to parent: SKNode
    ) {
        let w: CGFloat = 16
        let h: CGFloat = 24
        let bodyColor = isRed ? hex(0xD92B2B) : hex(0xF4F6F9)
        let accentColor = isRed ? hex(0xF4F6F9) : hex(0xD92B2B)
        // Recessed alcove shadow housing.
        addColorRect(CGRect(x: origin.x - 1.5, y: origin.y - 1, width: w + 3, height: h + 2), color: hex(0x181C24), z: 0.55, to: parent)
        addColorRect(CGRect(x: origin.x, y: origin.y, width: w, height: h), color: bodyColor, z: 0.62, to: parent)
        // Top glowing drink display window.
        addColorRect(CGRect(x: origin.x + 2, y: origin.y + 11, width: w - 4, height: 10), color: hex(0xE8F8FF), z: 0.68, to: parent)
        // Tiny colorful drink button pixels.
        let drinkColors: [UInt32] = [0x00A651, 0xFF5A5F, 0x38B6FF, 0xFFB830]
        for row in 0..<2 {
            for col in 0..<4 {
                let dx = origin.x + 2.6 + CGFloat(col) * 2.8
                let dy = origin.y + 12.5 + CGFloat(row) * 4.5
                addColorRect(CGRect(x: dx, y: dy, width: 2, height: 3), color: hex(drinkColors[(row + col) % drinkColors.count]), z: 0.72, to: parent)
            }
        }
        // Mid stripe & lower pickup bin.
        addColorRect(CGRect(x: origin.x, y: origin.y + 8, width: w, height: 2), color: accentColor, z: 0.68, to: parent)
        addColorRect(CGRect(x: origin.x + 2, y: origin.y + 2, width: w - 4, height: 4.5), color: hex(0x232832), z: 0.7, to: parent)
    }

    private static func makeSwayingPaperLantern(
        anchor: CGPoint,
        bodyColor: UIColor,
        swayPhase: Double,
        swayDuration: Double
    ) -> SKNode {
        let pivot = SKNode()
        pivot.position = anchor
        addColorRect(CGRect(x: -0.7, y: -5, width: 1.4, height: 5), color: hex(0x261B16), z: 0, to: pivot)
        addColorRect(CGRect(x: -7, y: -16, width: 14, height: 13), color: hex(0xFFB347, alpha: 0.22), z: -0.05, to: pivot)
        addColorRect(CGRect(x: -3, y: -6.5, width: 6, height: 1.8), color: hex(0x2A1F1A), z: 0.1, to: pivot)
        addColorRect(CGRect(x: -4.5, y: -14.5, width: 9, height: 8.5), color: bodyColor, z: 0.05, to: pivot)
        addColorRect(CGRect(x: -3, y: -16, width: 6, height: 1.8), color: hex(0x2A1F1A), z: 0.1, to: pivot)
        let left = SKAction.rotate(toAngle: -0.08, duration: swayDuration * 0.5)
        left.timingMode = .easeInEaseOut
        let right = SKAction.rotate(toAngle: 0.08, duration: swayDuration * 0.5)
        right.timingMode = .easeInEaseOut
        pivot.run(SKAction.sequence([
            SKAction.wait(forDuration: swayPhase),
            SKAction.repeatForever(SKAction.sequence([left, right]))
        ]))
        return pivot
    }

    private static func buildShikumenArchway(
        atX x: CGFloat,
        width: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        stoneColor: UIColor,
        theme: ThemePalette,
        to parent: SKNode
    ) {
        let height = max(24, topY - bottomY)
        let woodDark = blendTint(hex(0x331E18), theme: theme, factor: 0.16)
        let midX = x + width * 0.5
        // Carved triangular/stepped stone lintel pediment.
        addColorRect(CGRect(x: x - 3, y: topY - 8, width: width + 6, height: 8), color: stoneColor, z: 0.72, to: parent)
        addColorRect(CGRect(x: x + 4, y: topY, width: width - 8, height: 4), color: stoneColor, z: 0.72, to: parent)
        addColorRect(CGRect(x: midX - 8, y: topY + 4, width: 16, height: 3), color: stoneColor, z: 0.72, to: parent)
        // Side stone pilasters.
        addColorRect(CGRect(x: x, y: bottomY, width: 6, height: height), color: stoneColor, z: 0.68, to: parent)
        addColorRect(CGRect(x: x + width - 6, y: bottomY, width: 6, height: height), color: stoneColor, z: 0.68, to: parent)
        // Recessed timber double doors + bronze ring dots.
        addColorRect(CGRect(x: x + 6, y: bottomY, width: width - 12, height: height - 8), color: woodDark, z: 0.58, to: parent)
        addColorRect(CGRect(x: midX - 0.8, y: bottomY, width: 1.6, height: height - 8), color: hex(0x1E120E), z: 0.64, to: parent)
        let ringY = bottomY + height * 0.38
        addColorRect(CGRect(x: midX - 5, y: ringY, width: 2.5, height: 2.5), color: hex(0xD8A84E), z: 0.75, to: parent)
        addColorRect(CGRect(x: midX + 2.5, y: ringY, width: 2.5, height: 2.5), color: hex(0xD8A84E), z: 0.75, to: parent)
    }

    private static func buildBambooLaundryPole(
        minX: CGFloat,
        maxX: CGFloat,
        y: CGFloat,
        colors: [UInt32],
        rng: inout LocalRNG
    ) -> SKNode {
        let node = SKNode()
        // Horizontal bamboo pole.
        addColorRect(CGRect(x: minX, y: y, width: maxX - minX, height: 2), color: hex(0xC9A86A), z: 0.05, to: node)
        addColorRect(CGRect(x: minX, y: y - 1, width: 2, height: 4), color: hex(0x523B22), z: 0.08, to: node)
        addColorRect(CGRect(x: maxX - 2, y: y - 1, width: 2, height: 4), color: hex(0x523B22), z: 0.08, to: node)

        var gx = minX + 6
        while gx + 9 < maxX - 4 {
            let isSheet = rng.bool(chance: 0.35)
            let gw: CGFloat = isSheet ? 10 : 8
            let gh: CGFloat = isSheet ? 15 : 10
            let pivot = SKNode()
            pivot.position = CGPoint(x: gx + gw * 0.5, y: y)
            let cloth = hex(colors[rng.int(in: 0..<colors.count)])
            addColorRect(CGRect(x: -gw * 0.5, y: -gh, width: gw, height: gh), color: cloth, z: 0.02, to: pivot)
            if !isSheet {
                // Tiny sleeves for shirt silhouette.
                addColorRect(CGRect(x: -gw * 0.5 - 2, y: -4, width: 2, height: 3.5), color: cloth, z: 0.02, to: pivot)
                addColorRect(CGRect(x: gw * 0.5, y: -4, width: 2, height: 3.5), color: cloth, z: 0.02, to: pivot)
            }
            let swayDur = rng.double(in: 1.5...2.3)
            let left = SKAction.rotate(toAngle: -0.09, duration: swayDur * 0.5)
            left.timingMode = .easeInEaseOut
            let right = SKAction.rotate(toAngle: 0.09, duration: swayDur * 0.5)
            right.timingMode = .easeInEaseOut
            pivot.run(SKAction.sequence([
                SKAction.wait(forDuration: rng.double(in: 0.0...1.2)),
                SKAction.repeatForever(SKAction.sequence([left, right]))
            ]))
            node.addChild(pivot)
            gx += gw + rng.cgFloat(in: 5...9)
        }
        return node
    }

    private static func buildWhiteSashWindowWithBalcony(
        rect: CGRect,
        lit: Bool,
        addBalcony: Bool,
        trimColor: UIColor,
        stoneColor: UIColor,
        to parent: SKNode
    ) {
        let iron = hex(0x16181D)
        let glass = lit ? hex(0xF8CC78, alpha: 0.92) : hex(0x232B38)
        addColorRect(CGRect(x: rect.minX - 2.5, y: rect.maxY, width: rect.width + 5, height: 4), color: stoneColor, z: 0.6, to: parent)
        addColorRect(CGRect(x: rect.minX - 2.5, y: rect.minY - 3, width: rect.width + 5, height: 3), color: stoneColor, z: 0.6, to: parent)
        addColorRect(rect.insetBy(dx: -1.8, dy: -1.8), color: trimColor, z: 0.56, to: parent)
        addColorRect(rect, color: glass, z: 0.62, to: parent)
        // White Victorian sash glazing bars.
        addColorRect(CGRect(x: rect.midX - 0.7, y: rect.minY, width: 1.4, height: rect.height), color: trimColor, z: 0.7, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.midY - 0.8, width: rect.width, height: 1.6), color: trimColor, z: 0.7, to: parent)
        if addBalcony {
            let railY = rect.minY
            addColorRect(CGRect(x: rect.minX - 3, y: railY + 6, width: rect.width + 6, height: 1.4), color: iron, z: 0.8, to: parent)
            var px = rect.minX - 2.5
            while px <= rect.maxX + 2.5 {
                addColorRect(CGRect(x: px, y: railY - 1, width: 1.1, height: 7), color: iron, z: 0.78, to: parent)
                px += 4
            }
        }
    }

    private static func buildRecessedArchOpening(
        rect: CGRect,
        voidColor: UIColor,
        trimColor: UIColor,
        z: CGFloat,
        to parent: SKNode
    ) {
        let crownH = min(14, rect.width * 0.35)
        let bodyH = max(4, rect.height - crownH)
        // Stone trim frame.
        addColorRect(CGRect(x: rect.minX - 2, y: rect.minY, width: rect.width + 4, height: bodyH + 2), color: trimColor, z: z, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.minY + bodyH, width: rect.width, height: crownH * 0.6 + 2), color: trimColor, z: z, to: parent)
        addColorRect(CGRect(x: rect.minX + 4, y: rect.minY + bodyH + crownH * 0.6, width: rect.width - 8, height: crownH * 0.4 + 1), color: trimColor, z: z, to: parent)
        // Recessed dark arch interior.
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bodyH), color: voidColor, z: z + 0.05, to: parent)
        addColorRect(CGRect(x: rect.minX + 2, y: rect.minY + bodyH, width: rect.width - 4, height: crownH * 0.55), color: voidColor, z: z + 0.05, to: parent)
        addColorRect(CGRect(x: rect.minX + 6, y: rect.minY + bodyH + crownH * 0.55, width: rect.width - 12, height: crownH * 0.35), color: voidColor, z: z + 0.05, to: parent)
    }

    private static func makeUndergroundRoundel(
        center: CGPoint,
        phase: Double
    ) -> SKNode {
        let node = SKNode()
        node.position = center
        let halo = addColorRect(CGRect(x: -13, y: -9, width: 26, height: 18), color: hex(0xFF4238, alpha: 0.24), z: 0, to: node)
        // Pixel-art roundel circle (red ring + white center).
        addColorRect(CGRect(x: -7, y: -7, width: 14, height: 14), color: hex(0xDC241F), z: 0.06, to: node)
        addColorRect(CGRect(x: -8.5, y: -4.5, width: 17, height: 9), color: hex(0xDC241F), z: 0.06, to: node)
        addColorRect(CGRect(x: -4.5, y: -4.5, width: 9, height: 9), color: hex(0xF6F7F9), z: 0.1, to: node)
        // Iconic navy blue horizontal crossbar.
        addColorRect(CGRect(x: -10.5, y: -2.2, width: 21, height: 4.4), color: hex(0x113B92), z: 0.16, to: node)
        addColorRect(CGRect(x: -7, y: -0.6, width: 14, height: 1.2), color: hex(0xFFFFFF, alpha: 0.85), z: 0.2, to: node)

        let pulse = SKAction.sequence([
            SKAction.wait(forDuration: phase),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.45, duration: 0.9),
                SKAction.fadeAlpha(to: 1.0, duration: 0.9)
            ]))
        ])
        halo.run(pulse)
        return node
    }

    private static func makeHarborOrStationLamp(
        base: CGPoint,
        height: CGFloat,
        theme: ThemePalette
    ) -> SKNode {
        let node = SKNode()
        node.position = base
        let iron = blendTint(hex(0x232934), theme: theme, factor: 0.20)
        addColorRect(CGRect(x: -1.5, y: 0, width: 3, height: height), color: iron, z: 0, to: node)
        addColorRect(CGRect(x: -5, y: height - 3, width: 10, height: 2.5), color: iron, z: 0.04, to: node)
        addColorRect(CGRect(x: -7, y: height - 12, width: 14, height: 14), color: hex(0xFFD978, alpha: 0.22), z: -0.04, to: node)
        addColorRect(CGRect(x: -3, y: height - 7, width: 6, height: 6), color: hex(0xFFE699), z: 0.08, to: node)
        return node
    }

    private static func makePixelPalmTree(
        base: CGPoint,
        height: CGFloat,
        theme: ThemePalette,
        phase: Double
    ) -> SKNode {
        let pivot = SKNode()
        pivot.position = base
        let trunkColor = blendTint(hex(0x6E4E37), theme: theme, factor: 0.22)
        let leafDark = blendTint(hex(0x2B6E4C), theme: theme, factor: 0.18)
        let leafLite = blendTint(hex(0x469C6A), theme: theme, factor: 0.16)

        // Stepped slender pixel trunk.
        var y: CGFloat = 0
        var step = 0
        while y < height {
            let offsetX = CGFloat(step / 3) * 0.9
            addColorRect(CGRect(x: -2 + offsetX, y: y, width: 4, height: 6), color: trunkColor, z: 0, to: pivot)
            y += 5
            step += 1
        }
        let crownX = CGFloat(step / 3) * 0.9
        let crownY = height
        // Crisp stepped pixel palm crown fronds.
        addColorRect(CGRect(x: crownX - 16, y: crownY - 2, width: 14, height: 4), color: leafDark, z: 0.06, to: pivot)
        addColorRect(CGRect(x: crownX + 2, y: crownY - 2, width: 14, height: 4), color: leafDark, z: 0.06, to: pivot)
        addColorRect(CGRect(x: crownX - 12, y: crownY + 2, width: 12, height: 4), color: leafLite, z: 0.08, to: pivot)
        addColorRect(CGRect(x: crownX, y: crownY + 2, width: 12, height: 4), color: leafLite, z: 0.08, to: pivot)
        addColorRect(CGRect(x: crownX - 6, y: crownY + 6, width: 12, height: 4), color: leafLite, z: 0.1, to: pivot)
        addColorRect(CGRect(x: crownX - 19, y: crownY - 6, width: 6, height: 4), color: leafDark, z: 0.05, to: pivot)
        addColorRect(CGRect(x: crownX + 13, y: crownY - 6, width: 6, height: 4), color: leafDark, z: 0.05, to: pivot)

        let sway = SKAction.sequence([
            SKAction.wait(forDuration: phase),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.rotate(toAngle: 0.04, duration: 2.1),
                SKAction.rotate(toAngle: -0.04, duration: 2.1)
            ]))
        ])
        pivot.run(sway)
        return pivot
    }

    private static func buildCinemaMarquee(
        rect: CGRect,
        accentHex: UInt32,
        phase: Double
    ) -> SKNode {
        let node = SKNode()
        let accent = hex(accentHex)
        addColorRect(rect.insetBy(dx: -3, dy: -3), color: accent.withAlphaComponent(0.24), z: 0, to: node)
        addColorRect(rect.insetBy(dx: -1.5, dy: -1.5), color: accent, z: 0.05, to: node)
        addColorRect(rect, color: hex(0xFAF4E6), z: 0.1, to: node)
        // Retro lettering bar stripes.
        var sx = rect.minX + 7
        while sx + 6 < rect.maxX - 6 {
            addColorRect(CGRect(x: sx, y: rect.midY - 2, width: 5, height: 4), color: hex(0x231E2E), z: 0.16, to: node)
            sx += 9
        }
        // Chasing marquee dot-light bulbs along top & bottom edges.
        var bx = rect.minX + 3
        var bIdx = 0
        while bx < rect.maxX - 2 {
            for by in [rect.minY + 1, rect.maxY - 3] {
                let bulb = addColorRect(CGRect(x: bx, y: by, width: 2.2, height: 2.2), color: hex(0xFFE07D), z: 0.22, to: node)
                if bIdx % 2 == 0 {
                    bulb.run(SKAction.sequence([
                        SKAction.wait(forDuration: phase * 0.5),
                        SKAction.repeatForever(SKAction.sequence([
                            SKAction.fadeAlpha(to: 0.35, duration: 0.35),
                            SKAction.fadeAlpha(to: 1.0, duration: 0.35)
                        ]))
                    ]))
                }
            }
            bx += 7
            bIdx += 1
        }
        return node
    }

    private static func buildBarcelonaShutteredWindow(
        rect: CGRect,
        lit: Bool,
        shutterColor: UIColor,
        trimColor: UIColor,
        to parent: SKNode
    ) {
        let iron = hex(0x1E1A18)
        let glass = lit ? hex(0xFFE08C, alpha: 0.90) : hex(0x28364A)
        let bodyH = rect.height - 5
        // Wooden shutters flanking window left & right.
        addColorRect(CGRect(x: rect.minX - 6.5, y: rect.minY, width: 5, height: bodyH), color: shutterColor, z: 0.56, to: parent)
        addColorRect(CGRect(x: rect.maxX + 1.5, y: rect.minY, width: 5, height: bodyH), color: shutterColor, z: 0.56, to: parent)
        // Stepped stone arch trim.
        addColorRect(CGRect(x: rect.minX - 1.5, y: rect.minY - 1, width: rect.width + 3, height: bodyH + 2), color: trimColor, z: 0.58, to: parent)
        addColorRect(CGRect(x: rect.minX, y: rect.minY + bodyH + 1, width: rect.width, height: 3), color: trimColor, z: 0.58, to: parent)
        addColorRect(CGRect(x: rect.minX + 3, y: rect.minY + bodyH + 4, width: rect.width - 6, height: 2), color: trimColor, z: 0.58, to: parent)
        // Recessed arched glass.
        addColorRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bodyH), color: glass, z: 0.64, to: parent)
        addColorRect(CGRect(x: rect.minX + 2, y: rect.minY + bodyH, width: rect.width - 4, height: 3), color: glass, z: 0.64, to: parent)
        addColorRect(CGRect(x: rect.minX + 5, y: rect.minY + bodyH + 3, width: rect.width - 10, height: 1.5), color: glass, z: 0.64, to: parent)
        // Black wrought-iron balcony railing.
        addColorRect(CGRect(x: rect.minX - 3, y: rect.minY - 1.5, width: rect.width + 6, height: 1.6), color: iron, z: 0.74, to: parent)
        addColorRect(CGRect(x: rect.minX - 3, y: rect.minY + 5, width: rect.width + 6, height: 1.2), color: iron, z: 0.74, to: parent)
        var px = rect.minX - 2.5
        while px <= rect.maxX + 2.5 {
            addColorRect(CGRect(x: px, y: rect.minY - 1, width: 1.0, height: 6), color: iron, z: 0.72, to: parent)
            px += 4
        }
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

        // Filled trunk and fronds. Stroked curves looked like loose wires.
        let trunkEnd = CGPoint(x: lean, y: height)
        addQuadCable(from: .zero, control: CGPoint(x: lean * 0.2, y: height * 0.55), to: trunkEnd, thickness: 4.2, color: palmColor, z: 0, to: pivot)

        let crown = trunkEnd
        let frondTargets: [CGPoint] = [
            CGPoint(x: -14, y: -4), CGPoint(x: -11, y: 6), CGPoint(x: -4, y: 10),
            CGPoint(x: 5, y: 10), CGPoint(x: 12, y: 5), CGPoint(x: 15, y: -3)
        ]
        for offset in frondTargets {
            addQuadCable(
                from: crown,
                control: CGPoint(x: crown.x + offset.x * 0.55, y: crown.y + max(5, offset.y + 7)),
                to: CGPoint(x: crown.x + offset.x, y: crown.y + offset.y),
                thickness: 3.4,
                color: palmColor,
                z: 0.02,
                to: pivot
            )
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
        case tokyoGreenWhiteTaxi
        case tokyoYellowTaxi
        case tokyoKeiVan
        case tokyoCityBus
    }

    private struct VehicleSpec {
        let kind: VehicleKind
        var width: CGFloat
        let topOffsetFromMaxY: CGFloat
    }

    private static func pickVehicleSpec(
        city: GameCity,
        index: Int,
        remaining: CGFloat,
        rng: inout LocalRNG
    ) -> VehicleSpec {
        switch city.rawValue {
        case "bangkok":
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
        case "newYork":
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
        case "beijing":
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
        case "tokyo":
            let pool: [VehicleKind] = [.tokyoGreenWhiteTaxi, .tokyoKeiVan, .tokyoYellowTaxi, .tokyoCityBus]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .tokyoCityBus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 70...86)), topOffsetFromMaxY: 0)
            case .tokyoKeiVan:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 40...48)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case "london":
            let pool: [VehicleKind] = [.londonDoubleDecker, .londonBlackCab, .londonBlackCab, .londonDoubleDecker]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .londonDoubleDecker:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 72...88)), topOffsetFromMaxY: 2)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case "shanghai":
            let pool: [VehicleKind] = [.shanghaiTaxi, .shanghaiBus, .shanghaiTaxi, .shanghaiTaxi]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .shanghaiBus:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 70...86)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        case "sanFrancisco":
            let pool: [VehicleKind] = [.sfCableCar, .sfSilverBlueEV, .sfSilverBlueEV, .sfCableCar]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .sfCableCar:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 62...76)), topOffsetFromMaxY: 1)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 46...54)), topOffsetFromMaxY: -2)
            }
        case "losAngeles":
            let pool: [VehicleKind] = [.laConvertible, .laStudioVan, .laConvertible, .laConvertible]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .laStudioVan:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 60...72)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 48...56)), topOffsetFromMaxY: -2)
            }
        case "barcelona":
            let pool: [VehicleKind] = [.barcelonaCab, .barcelonaTram, .barcelonaCab, .barcelonaCab]
            let kind = pool[(index + rng.int(in: 0..<2)) % pool.count]
            switch kind {
            case .barcelonaTram:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 72...88)), topOffsetFromMaxY: 0)
            default:
                return VehicleSpec(kind: kind, width: min(remaining, rng.cgFloat(in: 44...52)), topOffsetFromMaxY: -2)
            }
        default:
            return VehicleSpec(kind: .deliveryVan, width: min(remaining, rng.cgFloat(in: 48...60)), topOffsetFromMaxY: 0)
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

        case .tokyoGreenWhiteTaxi:
            // Classic boxy white & emerald-green Japanese taxi with glowing rooftop lantern.
            let white = blendTint(hex(0xF4F6F9), theme: theme, factor: 0.08)
            let green = blendTint(hex(0x168A4A), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 6, width: w, height: 3.5), color: green, z: 0.14, to: node)
            addColorRect(CGRect(x: x + w * 0.12, y: bodyRect.maxY, width: w * 0.68, height: 7), color: white, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.17, y: bodyRect.maxY + 1, width: w * 0.27, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.27, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.42, y: topY - 1, width: 7, height: 2.5), color: hex(0xFF4252), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .tokyoYellowTaxi:
            // Boxy yellow Japanese taxi with crisp crimson waist stripe & amber roof sign.
            let yellow = blendTint(hex(0xF6C927), theme: theme, factor: 0.08)
            let stripe = blendTint(hex(0xC92A2A), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 10)
            addColorRect(bodyRect, color: yellow, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 6.5, width: w, height: 2.5), color: stripe, z: 0.14, to: node)
            addColorRect(CGRect(x: x + w * 0.12, y: bodyRect.maxY, width: w * 0.68, height: 7), color: yellow, z: 0.15, to: node)
            addColorRect(CGRect(x: x + w * 0.17, y: bodyRect.maxY + 1, width: w * 0.27, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.49, y: bodyRect.maxY + 1, width: w * 0.27, height: 5), color: darkGlass, z: 0.2, to: node)
            addColorRect(CGRect(x: x + w * 0.42, y: topY - 1, width: 7, height: 2.5), color: hex(0xFFF3A8), z: 0.25, to: node)
            addWheelPair(x: x, width: w, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .tokyoKeiVan:
            // Compact tall boxy Japanese kei van (cream/silver/mint) with stubby nose.
            let isMint = rng.bool(chance: 0.4)
            let body = blendTint(isMint ? hex(0xC5E8DF) : hex(0xEBEEF2), theme: theme, factor: 0.10)
            let band = blendTint(isMint ? hex(0x499C8B) : hex(0x52647C), theme: theme, factor: 0.12)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: body, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 4), color: band, z: 0.14, to: node)
            addColorRect(CGRect(x: x + 3, y: bottomY + 11, width: w - 16, height: 7), color: darkGlass, z: 0.18, to: node)
            addColorRect(CGRect(x: x + w - 11, y: bottomY + 11, width: 8, height: 7), color: darkGlass, z: 0.18, to: node)
            addWheelPair(x: x + 1, width: w - 2, bottomY: bottomY, tire: tire, hub: hub, to: node)

        case .tokyoCityBus:
            // Red & white Tokyo city bus with crisp blue-tinted windows & glowing amber LED route bar.
            let white = blendTint(hex(0xF4F6F9), theme: theme, factor: 0.08)
            let red = blendTint(hex(0xD93025), theme: theme, factor: 0.10)
            bodyRect = CGRect(x: x, y: bottomY + 3, width: w, height: h - 3)
            addColorRect(bodyRect, color: white, z: 0.1, to: node)
            addColorRect(CGRect(x: x, y: bottomY + 3, width: w, height: 6.5), color: red, z: 0.14, to: node)
            addColorRect(CGRect(x: x, y: topY - 2.5, width: w, height: 2.5), color: red, z: 0.15, to: node)
            addBusWindows(x: x, width: w, y: bottomY + 11.5, height: 6.5, color: hex(0x23384D), to: node)
            addColorRect(CGRect(x: x + w - 11, y: bottomY + 12, width: 8, height: 2.5), color: hex(0xFFD060), z: 0.22, to: node)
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
                addQuadCable(
                    from: CGPoint(x: x0, y: poleTopY - 3 - yOffset),
                    control: CGPoint(x: midX, y: poleTopY - 3 - yOffset - sag),
                    to: CGPoint(x: x1, y: poleTopY - 3 - yOffset),
                    thickness: wireIdx == 0 ? 2.2 : 1.6,
                    color: hex(0x14151B, alpha: 0.9),
                    z: 0.02,
                    to: node
                )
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
            addQuadCable(
                from: CGPoint(x: sx, y: topY),
                control: CGPoint(x: midX, y: topY - 9),
                to: CGPoint(x: ex, y: topY),
                thickness: 1.6,
                color: hex(0x1F1E24, alpha: 0.9),
                z: 0,
                to: node
            )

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

        // Filled stair stringer, rail, and treads. A single stroke reads as a scribble.
        let stairStart = CGPoint(x: minX + 4, y: upperY + 1)
        let stairEnd = CGPoint(x: maxX - 8, y: lowerY + 1)
        addBeam(from: stairStart, to: stairEnd, thickness: 3.2, color: iron, z: 0.1, to: node)
        addBeam(from: CGPoint(x: stairStart.x, y: stairStart.y + 6), to: CGPoint(x: stairEnd.x, y: stairEnd.y + 6), thickness: 1.8, color: iron, z: 0.12, to: node)
        let steps = 6
        for step in 0..<steps {
            let t = CGFloat(step) / CGFloat(steps)
            let x = stairStart.x + (stairEnd.x - stairStart.x) * t
            let y = stairStart.y + (stairEnd.y - stairStart.y) * t
            addColorRect(CGRect(x: x, y: y, width: 7, height: 1.8), color: iron, z: 0.14, to: node)
        }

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
        addBeam(from: CGPoint(x: centerX - 9, y: baseY + 2), to: CGPoint(x: centerX + 9, y: baseY + stiltH - 2), thickness: 2, color: steel, z: 0.02, to: node)
        addBeam(from: CGPoint(x: centerX + 9, y: baseY + 2), to: CGPoint(x: centerX - 9, y: baseY + stiltH - 2), thickness: 2, color: steel, z: 0.02, to: node)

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
        roofNode.strokeColor = .clear
        roofNode.lineWidth = 0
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

    /// A filled steel member. Rotated sprites keep braces solid instead of hairline strokes.
    @discardableResult
    private static func addBeam(
        from start: CGPoint,
        to end: CGPoint,
        thickness: CGFloat,
        color: UIColor,
        z: CGFloat,
        to parent: SKNode
    ) -> SKSpriteNode {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let beam = SKSpriteNode(color: color, size: CGSize(width: max(0.5, hypot(dx, dy)), height: max(0.5, thickness)))
        beam.position = CGPoint(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5)
        beam.zRotation = atan2(dy, dx)
        beam.zPosition = z
        parent.addChild(beam)
        return beam
    }

    private static func addQuadCable(
        from start: CGPoint,
        control: CGPoint,
        to end: CGPoint,
        thickness: CGFloat,
        color: UIColor,
        z: CGFloat,
        to parent: SKNode
    ) {
        let samples = max(8, Int((abs(end.x - start.x) + abs(end.y - start.y)) / 6))
        var previous = start
        for step in 1...samples {
            let t = CGFloat(step) / CGFloat(samples)
            let u = 1 - t
            let point = CGPoint(
                x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
                y: u * u * start.y + 2 * u * t * control.y + t * t * end.y
            )
            addBeam(from: previous, to: point, thickness: thickness, color: color, z: z, to: parent)
            previous = point
        }
    }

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
    static let shikumenBrick = makeBrickSuperTile(
        base: 0x56606E,
        alt: 0x4B5461,
        mortar: 0x353C46,
        speck: 0x6B7686
    )
    static let glassCurtain = makeGlassCurtainSuperTile()
    static let stuccoCream = makeConcreteSuperTile(base: 0xE8D6BC, alt: 0xDFCBB0, speck: 0xF5E7D2, seam: 0xCBB597)
    static let terracottaPlaster = makeConcreteSuperTile(base: 0xCF7D57, alt: 0xC2714D, speck: 0xDE906A, seam: 0xAD5E3D)
    static let coastalStone = makeBrickSuperTile(
        base: 0xD8C7AE,
        alt: 0xCEBC9F,
        mortar: 0xA9977E,
        speck: 0xE8DAC2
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

    private static func makeGlassCurtainSuperTile() -> SKTexture {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(color(0x0D2C3F).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var rng = LocalRNG(seed: 0x4C55_4A49)
            for y in stride(from: CGFloat(0), to: size.height, by: 16) {
                for x in stride(from: CGFloat(0), to: size.width, by: 16) {
                    let shade: UInt32 = rng.bool(chance: 0.45) ? 0x13425C : 0x0F354B
                    cg.setFillColor(color(shade).cgColor)
                    cg.fill(CGRect(x: x + 1, y: y + 1, width: 14, height: 14))
                    if rng.bool(chance: 0.30) {
                        cg.setFillColor(color(0x237596).cgColor)
                        cg.fill(CGRect(x: x + 2, y: y + 2, width: 5, height: 12))
                    }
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
