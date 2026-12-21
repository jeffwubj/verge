import SpriteKit

/// Shared two-point pixels with a dark outline for bright skies and dark interiors.
@MainActor
enum RooftopIcon: String {
    case arrow, coffee, leave, meeting, parcel

    private var rows: [String] {
        switch self {
        case .arrow: return ["...aa..", "....aa.", ".....aa", "aaaaaaa", ".....aa", "....aa.", "...aa.."]
        case .coffee: return [".....aa", "....a..", "wwwwwww", ".aaaaa.", ".awawa.", ".aaawa.", "..aaa..", "..www.."]
        case .leave: return [".a...a.", "wwwwwww", "aaaaaaa", "wwwwwtw", "wtwwtww", "wwttwww"]
        case .meeting: return [".....aaa.....", ".ww..awa..ww.", ".ww..aaa..ww.", "....wwwww....", "aaaa.....aaaa", "aaaaaaaaaaaaa", "..a.......a.."]
        case .parcel: return ["aaaawaaaa", "aaaawaaaa", "aaaawaaaa", "aaaaaaaaa", "awwwaaaaa", "aaaaaaaaa"]
        }
    }

    private static var cache: [RooftopIcon: SKTexture] = [:]

    private func texture() -> SKTexture {
        if let texture = Self.cache[self] { return texture }
        let pixels = rows
        let size = CGSize(width: pixels[0].count + 2, height: pixels.count + 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            for outline in [true, false] {
                for (y, row) in pixels.enumerated() {
                    for (x, cell) in row.enumerated() where cell != "." {
                        let rect = CGRect(x: x + 1, y: y + 1, width: 1, height: 1)
                        let fill: UIColor = cell == "w" ? .white : (cell == "t" ? .systemTeal : .systemYellow)
                        let color = outline ? UIColor(white: 0.06, alpha: 1) : fill
                        context.setFillColor(color.cgColor)
                        context.fill(outline ? rect.insetBy(dx: -1, dy: -1) : rect)
                    }
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        Self.cache[self] = texture
        return texture
    }

    func place(in parent: SKNode, x: CGFloat, y: CGFloat, angle: CGFloat = 0) {
        let icon = SKSpriteNode(texture: texture())
        icon.name = rawValue
        icon.setScale(2)
        icon.position = CGPoint(x: x.rounded(), y: y.rounded())
        icon.zPosition = 2
        icon.zRotation = angle
        parent.addChild(icon)
    }
}
