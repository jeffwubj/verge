import SpriteKit
import UIKit

/// Small enamel street signs sit on the facade or the underside of the road deck.
/// All positions are in the runner's distance system, even on a roof spanning two districts.
@MainActor
struct DistrictScenery {
    private var lastChunk = -1
    private var signs: [(index: Int, node: SKSpriteNode)] = []
    private static var textures: [String: SKTexture] = [:]
    private static let span = CGFloat(CityDistrictCatalog.metersPerDistrict) * 10

    mutating func update(chunks: [SequenceChunk], city: GameCity, startX: CGFloat,
                         index: Int, runnerX: CGFloat, view: CGRect) -> (place: Bool, traffic: Bool) {
        signs.removeAll { $0.node.parent?.parent == nil }
        for chunk in chunks where chunk.index > lastChunk {
            lastChunk = chunk.index
            guard chunk.type != .crane, chunk.type != .billboard else { continue }
            let frame = chunk.baseFrame
            let count = max(1, Int(ceil(frame.width / 360)))
            let width = frame.width / CGFloat(count)
            guard width >= 84 else { continue }
            for i in 0..<count {
                let x = frame.minX + CGFloat(i) * width + min(94, width * 0.5)
                let zone = max(0, Int((x - startX) / Self.span))
                let district = CityDistrictCatalog.district(for: city, distanceMeters: zone * CityDistrictCatalog.metersPerDistrict)
                guard let sign = Self.makeSign(district) else { continue }
                sign.position = CGPoint(x: x, y: frame.maxY - (Self.hasVehicles(chunk) ? 37 : 32))
                chunk.rootNode.addChild(sign)
                signs.append((zone, sign))
            }
        }
        let visible = signs.contains { zone, sign in
            guard zone == index, let root = sign.parent, !root.isHidden else { return false }
            let rect = sign.frame.offsetBy(dx: root.position.x, dy: root.position.y)
            return rect.maxX >= runnerX - 64 && view.contains(rect)
        }
        let left = startX + CGFloat(index) * Self.span
        let ahead = view.intersection(CGRect(x: max(left, runnerX), y: view.minY,
                                             width: max(0, left + Self.span - max(left, runnerX)), height: view.height))
        let traffic = chunks.contains { chunk in
            guard chunk.type == .roof, !chunk.rootNode.isHidden, Self.hasVehicles(chunk),
                  ahead.intersects(chunk.frame) else { return false }
            return Self.queueVisible(chunk.solidRects, in: ahead)
        }
        return (visible, traffic)
    }

    // Integration point for SequenceChunk.isTrafficOverpass. The current builder emits
    // a deck 20 points below the roof followed by vehicle contacts sitting on the deck.
    private static func hasVehicles(_ chunk: SequenceChunk) -> Bool {
        let rects = chunk.baseSolidRects
        return rects.count > 1 && rects[0].maxY == chunk.baseFrame.maxY - 20 && rects[1].minY == rects[0].maxY
    }

    static func queueVisible(_ rects: [CGRect], in ahead: CGRect) -> Bool {
        var count = 0
        for vehicle in rects.dropFirst() where ahead.contains(CGPoint(x: vehicle.midX, y: vehicle.midY)) {
            count += 1
            if count == 2 { return true }
        }
        return false
    }

    static func makeSign(_ district: CityDistrict) -> SKSpriteNode? {
        let key = district.nameKey
        if textures[key] == nil {
            guard let image = artwork(key) else { return nil }
            let texture = SKTexture(image: image)
            texture.filteringMode = .nearest
            textures[key] = texture
        }
        let sign = SKSpriteNode(texture: textures[key], size: CGSize(width: 72, height: 24))
        sign.name = key
        sign.zPosition = 3
        return sign
    }

    /// The lettering is local street signage. The HUD carries the translated name.
    private static func artwork(_ key: String) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var label = ""
        let image = UIGraphicsImageRenderer(size: CGSize(width: 72, height: 24), format: format).image { renderer in
            let c = renderer.cgContext
            c.setShouldAntialias(false)
            let ink = UIColor(red: 0.08, green: 0.14, blue: 0.21, alpha: 1)
            let light = UIColor(white: 0.95, alpha: 1)
            let gold = UIColor(red: 1, green: 0.75, blue: 0.31, alpha: 1)
            let aqua = UIColor(red: 0.32, green: 0.85, blue: 0.85, alpha: 1)
            let coral = UIColor(red: 1, green: 0.36, blue: 0.34, alpha: 1)
            func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UIColor) {
                c.setFillColor(color.cgColor)
                c.fill(CGRect(x: x, y: y, width: w, height: h))
            }
            func line(_ points: [(Int, Int)], _ color: UIColor) {
                c.setStrokeColor(color.cgColor)
                c.setLineWidth(2)
                c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                c.strokePath()
            }
            func water() {
                for x in [4, 11, 18] { box(x, 18, 5, 2, aqua) }
                box(9, 15, 10, 1, light)
            }
            func viaduct(_ color: UIColor) {
                box(4, 12, 20, 3, color)
                for x in [7, 18] { box(x, 15, 3, 5, light) }
            }
            func tower(_ x: Int, _ y: Int, _ color: UIColor) {
                box(x, y, 5, 20 - y, color)
                for j in stride(from: y + 2, to: 20, by: 4) { box(x + 1, j, 3, 1, ink) }
            }
            box(0, 0, 72, 24, ink)
            box(1, 1, 70, 22, light)
            box(2, 2, 68, 20, ink)
            switch key {
            case "ny_brownstone", "ldn_brick", "sh_shikumen":
                label = key == "ny_brownstone" ? "VILLAGE" : key == "ldn_brick" ? "VICTORIA" : "石库门"
                for y in [5, 9, 13, 17] {
                    for x in [4, 11, 18] { box(x + (y % 8 == 5 ? 1 : 0), y, 5, 3, coral) }
                }
                box(10, 10, 8, 10, light); box(12, 12, 4, 8, ink)
            case "ny_bridge", "sf_bridge":
                label = key == "ny_bridge" ? "BKLYN" : "GOLDEN"
                let color = key == "ny_bridge" ? gold : coral
                for x in [6, 19] { box(x, 5, 3, 15, color) }
                line([(4, 13), (7, 6), (14, 12), (20, 6), (24, 13)], light)
                box(4, 15, 20, 2, color)
            case "ny_times":
                label = "TIMES SQ"
                box(4, 5, 12, 9, aqua); box(10, 10, 13, 10, coral); box(13, 12, 7, 6, gold)
            case "ny_spire", "bj_cbd", "sh_lujiazui":
                label = key == "ny_spire" ? "MIDTOWN" : key == "bj_cbd" ? "国贸" : "陆家嘴"
                tower(5, 11, light); tower(12, 6, aqua); tower(19, 9, gold)
                box(14, 3, 1, 5, light)
                if key == "sh_lujiazui" { box(10, 10, 9, 6, coral) }
                if key == "bj_cbd" { box(14, 6, 9, 4, aqua) }
            case "la_studio":
                label = "STUDIO"
                box(5, 10, 18, 10, light); box(7, 12, 14, 6, ink)
                line([(5, 9), (23, 5)], light)
                for x in [9, 15, 21] { box(x, 5, 2, 6, gold) }
            case "la_freeway", "bj_ring2", "tyo_traffic", "sh_elevated", "bkk_traffic", "bcn_cabs":
                switch key {
                case "la_freeway": label = "405"
                case "bj_ring2": label = "二环路"
                case "tyo_traffic": label = "首都高"
                case "sh_elevated": label = "延安高架"
                case "bkk_traffic": label = "สุขุมวิท"
                default: label = "DIAGONAL"
                }
                viaduct(aqua)
                line([(6, 10), (14, 5), (22, 10)], light)
                box(13, 5, 2, 6, light)
            case "la_sunset":
                label = "SUNSET"
                line([(11, 20), (14, 8)], gold)
                line([(5, 12), (9, 8), (19, 8), (23, 12)], aqua)
                line([(7, 5), (14, 8), (21, 5)], aqua)
            case "la_coast", "bcn_coast", "sf_fog", "bkk_river":
                label = key == "la_coast" ? "MONICA" : key == "bcn_coast" ? "MAR" : key == "sf_fog" ? "SF BAY" : "เจ้าพระยา"
                water()
                if key == "bkk_river" {
                    for x in [5, 13, 21] { box(x, x == 13 ? 4 : 7, 4, 6, gold) }
                } else if key == "la_coast" {
                    c.setStrokeColor(gold.cgColor); c.strokeEllipse(in: CGRect(x: 8, y: 4, width: 11, height: 11))
                    line([(10, 16), (14, 9), (17, 16)], light)
                } else {
                    line([(7, 12), (14, 5), (14, 12), (7, 12)], light)
                    box(16, 8, 5, 5, key == "sf_fog" ? aqua : gold)
                }
            case "sf_ladies", "bcn_gothic", "bj_hutong":
                label = key == "sf_ladies" ? "ALAMO" : key == "bj_hutong" ? "胡同" : "GÒTIC"
                for (i, color) in [coral, gold, aqua].enumerated() {
                    let x = 5 + i * 7
                    let y = key == "bcn_gothic" ? 4 : key == "bj_hutong" ? 10 : 6 + i * 2
                    line([(x - 1, 13), (x + 2, y), (x + 5, 13)], color)
                    box(x, 13, 5, 7, color); box(x + 2, 16, 2, 4, ink)
                }
            case "sf_cable", "ldn_bus", "ldn_tube", "tyo_rail", "bkk_bts":
                switch key {
                case "sf_cable": label = "POWELL"
                case "ldn_bus": label = "OXFORD"
                case "ldn_tube": label = "TUBE"
                case "tyo_rail": label = "山手線"
                default: label = "BTS"
                }
                let bus = key == "ldn_bus"
                viaduct(bus ? coral : aqua)
                box(5, bus ? 4 : 7, 17, bus ? 10 : 7, bus ? coral : light)
                for x in [7, 12, 17] {
                    box(x, 9, 3, 2, ink)
                    if bus { box(x, 5, 3, 2, ink) }
                }
            case "tyo_shibuya":
                label = "渋谷"
                for x in [4, 9, 14, 19] { line([(x, 18), (x + 4, 8)], light) }
                box(5, 4, 17, 2, coral)
            case "tyo_tower":
                label = "東京タワー"
                line([(6, 20), (11, 13), (14, 4), (17, 13), (22, 20)], coral)
                for y in [10, 14] { box(9, y, 10, 2, light) }
            case "ldn_bigben":
                label = "BIG BEN"
                tower(11, 8, gold); box(9, 8, 9, 8, gold); box(11, 9, 5, 5, ink)
                line([(9, 8), (13, 4), (17, 8)], gold); box(13, 9, 1, 3, light); box(13, 12, 2, 1, light)
            case "bcn_mosaic":
                label = "MOSAIC"
                for i in 0..<5 {
                    for j in 0..<4 { box(4 + i * 4, 4 + j * 4, 3, 3, [gold, aqua, coral][(i + j) % 3]) }
                }
            case "bj_changan":
                label = "长安街"
                for x in [7, 19] {
                    box(x, 6, 2, 14, light); box(x - 3, 8, 8, 2, gold); box(x - 1, 4, 4, 4, gold)
                }
            case "sh_bund":
                label = "外滩"
                water(); line([(4, 9), (14, 4), (24, 9)], gold)
                for x in [6, 11, 16, 21] { box(x, 9, 2, 5, light) }
            case "bkk_market":
                label = "ตลาดนัด"
                for x in stride(from: 4, through: 20, by: 4) { box(x, 6, 4, 6, x % 8 == 0 ? gold : coral) }
                box(5, 12, 2, 7, light); box(21, 12, 2, 7, light); box(5, 17, 18, 3, aqua)
            default: return
            }
            c.setShouldAntialias(true)
            let text = label as NSString
            let size = min(13, 40 / text.size(withAttributes: [.font: UIFont.boldSystemFont(ofSize: 10)]).width * 10)
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: size), .foregroundColor: light]
            let bounds = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: 47 - bounds.width / 2, y: 12 - bounds.height / 2), withAttributes: attributes)
        }
        return label.isEmpty ? nil : image
    }
}
