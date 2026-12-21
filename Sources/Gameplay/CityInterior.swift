import SpriteKit
import UIKit

/// Scenery inside the lower passage. The press needs a clear sightline as it rises.
@MainActor
enum CityInterior: String, CaseIterable {
    case meeting, mall, market

    static func space(city: GameCity, district: CityDistrict) -> CityInterior {
        // In catalog order, starting with the guaranteed gallery in the first district.
        let spaces: [CityInterior]
        switch city {
        case .beijing: spaces = [.market, .mall, .meeting, .mall]
        case .bangkok: spaces = [.market, .mall, .market, .meeting]
        case .newYork: spaces = [.meeting, .market, .mall, .meeting]
        case .losAngeles: spaces = [.meeting, .mall, .market, .mall]
        case .sanFrancisco: spaces = [.mall, .market, .meeting, .market]
        case .tokyo: spaces = [.mall, .meeting, .market, .mall]
        case .london: spaces = [.meeting, .market, .mall, .meeting]
        case .barcelona: spaces = [.market, .meeting, .mall, .market]
        case .shanghai: spaces = [.market, .mall, .meeting, .mall]
        }
        return spaces[district.index]
    }

    // Two ceiling heights per space. Bake the furniture once, independent of city and weather.
    private static var textures: [CityInterior: [Int: SKTexture]] = [:]

    static func install(on route: SplitRoute, city: GameCity, district: CityDistrict, theme: ThemePalette) {
        guard route.kind != .stamp else { return }
        let space = space(city: city, district: district)
        let height = Int(route.deck.minY - route.roof.maxY) - 8
        let size = CGSize(width: route.deck.width - 32, height: CGFloat(height))
        let room = SKSpriteNode(texture: AssetManifest.shared.tiledTexture(named: "hall2", width: size.width, height: size.height))
        room.name = "interior.\(space.rawValue)"
        room.size = size
        room.anchorPoint = .zero
        room.position = CGPoint(x: route.deck.minX + 26, y: route.roof.maxY + 1)
        // Above the gallery backing, below the route icons. Leave the arrow and sill clear.
        room.zPosition = 0.25
        room.color = theme.midTint
        room.colorBlendFactor = 0.55
        let furniture = SKSpriteNode(texture: space.texture(height: height))
        furniture.anchorPoint = .zero
        furniture.size = size
        furniture.zPosition = 0.25
        furniture.color = theme.buildingTint
        furniture.colorBlendFactor = 0.14
        room.addChild(furniture)
        route.platform.addChild(room)
    }

    private func texture(height: Int) -> SKTexture {
        if let texture = Self.textures[self]?[height] { return texture }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 336, height: height), format: format)
        let image = renderer.image { renderer in
            let context = renderer.cgContext
            context.setShouldAntialias(false)
            // Integer coordinates measured up from the passage floor.
            func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: UInt32, alpha: CGFloat = 1) {
                context.setFillColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                                     blue: CGFloat(rgb & 255) / 255, alpha: alpha)
                context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
            }
            let steel: UInt32 = 0x526986, glass: UInt32 = 0x95b4c5, light: UInt32 = 0xffe1ad
            rect(0, 0, 336, height, 0x91a6b8, alpha: 0.78)
            rect(0, 0, 336, 3, glass)
            if height > 32 {
                for x in stride(from: 4, to: 336, by: 56) {
                    rect(x, 29, 48, height - 32, steel)
                    rect(x + 2, 31, 44, height - 36, glass)
                    rect(x + 23, 31, 2, height - 36, steel)
                }
            }
            switch self {
            case .meeting:
                for x in [0, 168] {
                    // Projection screen with bar chart, pendant lights and a conference table.
                    let top = height - 1
                    let bottom = max(10, top - 32)
                    rect(x + 59, bottom, 50, top - bottom, steel)
                    rect(x + 61, bottom + 2, 46, top - bottom - 4, 0xd8e6de)
                    for (i, value) in [2, 4, 3, 6, 8].enumerated() {
                        rect(x + 65 + i * 8, bottom + 3, 5, (top - bottom - 6) * value / 8, 0x59889c)
                    }
                    for dx in [16, 122] {
                        rect(x + dx + 14, height - 5, 2, 5, steel)
                        rect(x + dx, height - 7, 30, 3, light)
                    }
                    for dx in [14, 37, 60, 99, 122, 145] {
                        rect(x + dx, 5, 10, 9, 0x476781)
                        rect(x + dx + 4, 2, 2, 4, steel)
                        rect(x + dx + 1, 1, 8, 2, steel)
                    }
                    for dx in [48, 116] { rect(x + dx, 1, 4, 8, 0x936859) }
                    rect(x + 28, 7, 112, 3, 0xbd875c)
                    rect(x + 28, 10, 112, 1, light)
                }
            case .mall:
                for x in [0, 112, 224] {
                    // Recessed shop entrances between display windows with hanging shirts.
                    rect(x + 2, 1, 28, height - 3, steel)
                    rect(x + 4, 2, 24, height - 6, glass)
                    rect(x + 15, 1, 2, height - 3, steel)
                    rect(x + 34, 2, 74, height - 4, 0xe2d3bd)
                    rect(x + 34, height - 5, 74, 5, 0x856588)
                    rect(x + 41, 19, 60, 1, steel)
                    for (i, color) in [UInt32(0x9870a5), 0x548c93, 0xc77961].enumerated() {
                        let left = x + 44 + i * 21
                        rect(left + 5, 16, 2, 3, steel)
                        rect(left - 2, 11, 16, 5, color)
                        rect(left + 1, 5, 10, 11, color)
                        rect(left + 4, 14, 4, 2, 0xe2d3bd)
                    }
                }
            case .market:
                for x in [0, 84, 168, 252] {
                    // Fabric valances, tasselled lanterns and shallow trays of produce.
                    let top = min(height, 36)
                    for dx in [20, 61] { rect(x + dx, 1, 3, top - 4, 0x86574c) }
                    rect(x + 10, top - 4, 64, 4, 0x915262)
                    for dx in stride(from: 6, to: 78, by: 12) {
                        rect(x + dx, top - 8, 10, 5, dx % 24 == 6 ? 0xc16b51 : 0xe4ba81)
                    }
                    for dx in [6, 66] {
                        rect(x + dx + 5, top - 24, 2, 18, 0x995763)
                        rect(x + dx + 2, top - 21, 8, 12, 0xb44d3c)
                        rect(x + dx, top - 19, 12, 8, 0xe47541)
                        rect(x + dx + 3, top - 19, 6, 8, light)
                    }
                    rect(x + 23, 1, 38, 6, 0x956457)
                    rect(x + 21, 6, 42, 2, light)
                    for i in 0..<6 {
                        rect(x + 25 + i * 6, 8, 5, 3 + i % 3, i < 3 ? 0x678765 : 0xd7864f)
                    }
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        Self.textures[self, default: [:]][height] = texture
        return texture
    }
}
