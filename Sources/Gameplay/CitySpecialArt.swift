import CoreGraphics
import SpriteKit
import UIKit

/// City dressing for set pieces. Every node is visual only; LevelBuilder owns contacts.
@MainActor
enum CitySpecialArt {
    private struct Style {
        let wall: UInt32
        let trim: UInt32
        let light: UInt32
        let dark: UInt32
    }

    private static func style(_ city: GameCity) -> Style {
        switch city {
        case .newYork: return Style(wall: 0x51464B, trim: 0xB58C69, light: 0xF4D68D, dark: 0x24232D)
        case .losAngeles: return Style(wall: 0xB59A7D, trim: 0xEBC78B, light: 0xFBE1A3, dark: 0x4B4050)
        case .sanFrancisco: return Style(wall: 0x707C8E, trim: 0xE4C9A1, light: 0xF7D7A0, dark: 0x344057)
        case .tokyo: return Style(wall: 0x343A54, trim: 0xED517E, light: 0x70E5F0, dark: 0x181D36)
        case .london: return Style(wall: 0x6E514A, trim: 0xD4B78F, light: 0xF0D5A0, dark: 0x29252C)
        case .barcelona: return Style(wall: 0xC68463, trim: 0xF1C98E, light: 0x70C6BA, dark: 0x61404B)
        case .beijing: return Style(wall: 0x973E33, trim: 0xC69C67, light: 0xF3CB74, dark: 0x432523)
        case .shanghai: return Style(wall: 0x385974, trim: 0x8DD5E4, light: 0xC8F0E8, dark: 0x1D3348)
        case .bangkok: return Style(wall: 0x75516C, trim: 0xE7AD6C, light: 0xF8D67B, dark: 0x352C48)
        }
    }

    private static func color(_ rgb: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    private static func rect(_ r: CGRect, _ rgb: UInt32, _ z: CGFloat, _ root: SKNode, alpha: CGFloat = 1) {
        guard r.width > 0, r.height > 0 else { return }
        let node = SKSpriteNode(color: color(rgb, alpha: alpha), size: r.size)
        node.position = CGPoint(x: r.midX, y: r.midY)
        node.zPosition = z
        root.addChild(node)
    }

    private static func line(_ points: [CGPoint], _ rgb: UInt32, _ width: CGFloat, _ z: CGFloat, _ root: SKNode) {
        guard let first = points.first else { return }
        let path = CGMutablePath()
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        let node = SKShapeNode(path: path)
        node.strokeColor = color(rgb)
        node.lineWidth = width
        node.zPosition = z
        root.addChild(node)
    }

    private static func label(_ value: String, at p: CGPoint, size: CGFloat, ink: UInt32, z: CGFloat, root: SKNode) {
        let node = SKLabelNode(fontNamed: "Menlo-Bold")
        node.text = value
        node.fontSize = size
        node.fontColor = color(ink)
        node.horizontalAlignmentMode = .center
        node.verticalAlignmentMode = .center
        node.position = p
        node.zPosition = z
        root.addChild(node)
    }

    static func hallInterior(frame: CGRect, city: GameCity, launch: Bool) -> SKNode {
        let root = SKNode()
        let s = style(city)
        let y = frame.minY
        rect(CGRect(x: frame.minX, y: y + 25, width: frame.width, height: 3), s.trim, -3.1, root)
        for x in stride(from: frame.minX + 68, to: frame.maxX - 24, by: 90) {
            // Office glass partitions and workstations stay behind the runner.
            rect(CGRect(x: x, y: y + 5, width: 42, height: 34), s.dark, -3.2, root)
            rect(CGRect(x: x + 3, y: y + 8, width: 36, height: 28), s.light, -3.1, root, alpha: 0.45)
            rect(CGRect(x: x + 2, y: y + 7, width: 38, height: 3), s.trim, -3.0, root)
            rect(CGRect(x: x + 20, y: y + 8, width: 2, height: 26), s.trim, -3.0, root)
        }
        let featureX = frame.maxX - 43
        switch city {
        case .beijing:
            line([CGPoint(x: featureX - 13, y: y + 54), CGPoint(x: featureX, y: y + 62), CGPoint(x: featureX + 13, y: y + 54)], s.trim, 3, -2.8, root)
            rect(CGRect(x: featureX - 8, y: y + 35, width: 16, height: 19), 0xBA4639, -2.7, root)
        case .newYork:
            line([CGPoint(x: featureX - 12, y: y + 12), CGPoint(x: featureX + 12, y: y + 52)], s.trim, 2, -2.8, root)
            line([CGPoint(x: featureX + 12, y: y + 12), CGPoint(x: featureX - 12, y: y + 52)], s.trim, 2, -2.8, root)
        case .losAngeles:
            rect(CGRect(x: featureX - 18, y: y + 42, width: 36, height: 7), s.trim, -2.8, root)
            label("LOT", at: CGPoint(x: featureX, y: y + 45), size: 8, ink: s.dark, z: -2.7, root: root)
        case .sanFrancisco:
            for dx in [-10.0, 0.0, 10.0] {
                line([CGPoint(x: featureX + dx, y: y + 14), CGPoint(x: featureX + dx, y: y + 50)], s.trim, 2, -2.8, root)
            }
        case .tokyo:
            rect(CGRect(x: featureX - 16, y: y + 34, width: 32, height: 20), s.dark, -2.8, root)
            label("終電", at: CGPoint(x: featureX, y: y + 44), size: 9, ink: s.light, z: -2.7, root: root)
        case .london:
            let circle = SKShapeNode(circleOfRadius: 11)
            circle.position = CGPoint(x: featureX, y: y + 43)
            circle.strokeColor = color(0xB94345)
            circle.lineWidth = 4
            circle.zPosition = -2.8
            root.addChild(circle)
            rect(CGRect(x: featureX - 14, y: y + 40, width: 28, height: 6), 0x3A4F7B, -2.7, root)
        case .barcelona:
            line([CGPoint(x: featureX - 14, y: y + 30), CGPoint(x: featureX - 9, y: y + 53), CGPoint(x: featureX + 9, y: y + 53), CGPoint(x: featureX + 14, y: y + 30)], s.trim, 3, -2.8, root)
        case .shanghai:
            line([CGPoint(x: featureX - 14, y: y + 30), CGPoint(x: featureX + 10, y: y + 56)], s.light, 3, -2.8, root)
            line([CGPoint(x: featureX - 4, y: y + 30), CGPoint(x: featureX + 16, y: y + 52)], s.trim, 2, -2.8, root)
        case .bangkok:
            for dx in [-12.0, 0.0, 12.0] {
                line([CGPoint(x: featureX + dx - 5, y: y + 52), CGPoint(x: featureX + dx, y: y + 60), CGPoint(x: featureX + dx + 5, y: y + 52)], s.trim, 2, -2.8, root)
            }
        }
        if launch {
            let px = min(frame.maxX - 70, frame.minX + 76)
            rect(CGRect(x: px - 33, y: y + 33, width: 66, height: 20), s.dark, -2.9, root)
            rect(CGRect(x: px - 30, y: y + 35, width: 60, height: 16), s.light, -2.8, root, alpha: 0.8)
            label("996", at: CGPoint(x: px, y: y + 43), size: 13, ink: s.dark, z: -2.7, root: root)
            rect(CGRect(x: px - 39, y: y + 30, width: 78, height: 3), s.trim, -2.7, root)
        }
        return root
    }

    static func billboard(frame: CGRect, panelHeight: CGFloat, city: GameCity) -> SKNode {
        let root = SKNode()
        // Face graphics sit above the original damage decals while retaining the steel frame.
        root.zPosition = 0.5
        let s = style(city)
        let face = CGRect(x: frame.minX + 33, y: frame.maxY + 34,
                          width: max(1, frame.width - 66), height: max(1, panelHeight - 68))
        rect(face, s.dark, -1.6, root)
        rect(face.insetBy(dx: 5, dy: 5), s.wall, -1.5, root)
        // Large office satire is the primary graphic, framed in each city's signage language.
        let headline = face.height > 104 ? "DDL" : "996"
        let lower = headline == "DDL" ? "996" : "DDL"
        label(headline, at: CGPoint(x: face.midX, y: face.midY + face.height * 0.18),
              size: min(49, face.height * 0.36, face.width * 0.22), ink: s.light, z: -1.2, root: root)
        label(lower, at: CGPoint(x: face.midX, y: face.midY - face.height * 0.20),
              size: min(25, face.height * 0.20), ink: s.trim, z: -1.2, root: root)
        switch city {
        case .newYork:
            for x in stride(from: face.minX + 8, to: face.maxX - 8, by: 14) {
                rect(CGRect(x: x, y: face.minY + 3, width: 5, height: 5), s.light, -1.1, root)
                rect(CGRect(x: x, y: face.maxY - 8, width: 5, height: 5), s.light, -1.1, root)
            }
            label("TIMES SQ", at: CGPoint(x: face.midX, y: face.maxY - 17), size: 9, ink: s.trim, z: -1.0, root: root)
        case .losAngeles:
            label("STUDIO LOT", at: CGPoint(x: face.midX, y: face.maxY - 16), size: 10, ink: s.trim, z: -1.0, root: root)
            for x in stride(from: face.minX + 6, to: face.maxX - 6, by: 13) {
                rect(CGRect(x: x, y: face.maxY - 6, width: 4, height: 4), s.light, -1.0, root)
            }
        case .sanFrancisco:
            line([CGPoint(x: face.minX + 8, y: face.minY + 15), CGPoint(x: face.midX, y: face.minY + 6), CGPoint(x: face.maxX - 8, y: face.minY + 15)], 0xDE5749, 3, -1.0, root)
            label("BAY SHIFT", at: CGPoint(x: face.midX, y: face.maxY - 16), size: 10, ink: s.trim, z: -1.0, root: root)
        case .tokyo:
            rect(CGRect(x: face.minX + 5, y: face.minY + 5, width: 6, height: face.height - 10), s.trim, -1.0, root)
            rect(CGRect(x: face.maxX - 11, y: face.minY + 5, width: 6, height: face.height - 10), s.light, -1.0, root)
            label("残業", at: CGPoint(x: face.midX, y: face.maxY - 15), size: 12, ink: s.light, z: -1.0, root: root)
        case .london:
            rect(CGRect(x: face.minX + 7, y: face.midY - 2, width: face.width - 14, height: 4), 0xB94246, -1.0, root)
            label("MIND THE DEADLINE", at: CGPoint(x: face.midX, y: face.maxY - 16), size: 9, ink: s.trim, z: -1.0, root: root)
        case .barcelona:
            for x in stride(from: face.minX + 4, to: face.maxX - 4, by: 12) {
                rect(CGRect(x: x, y: face.minY + 3, width: 6, height: 6), x.truncatingRemainder(dividingBy: 24) < 12 ? s.light : s.trim, -1.0, root)
            }
            label("HORAS EXTRA", at: CGPoint(x: face.midX, y: face.maxY - 16), size: 9, ink: s.trim, z: -1.0, root: root)
        case .beijing:
            for x in stride(from: face.minX + 7, to: face.maxX - 7, by: 20) {
                line([CGPoint(x: x, y: face.maxY - 9), CGPoint(x: x + 9, y: face.maxY - 2), CGPoint(x: x + 18, y: face.maxY - 9)], s.trim, 2, -1.0, root)
            }
            label("加班", at: CGPoint(x: face.midX, y: face.minY + 14), size: 12, ink: s.light, z: -1.0, root: root)
        case .shanghai:
            for x in stride(from: face.minX + 12, to: face.maxX, by: 22) {
                line([CGPoint(x: x, y: face.minY + 5), CGPoint(x: x + 14, y: face.maxY - 5)], s.trim, 2, -1.0, root)
            }
            label("陆家嘴", at: CGPoint(x: face.midX, y: face.maxY - 15), size: 10, ink: s.light, z: -0.9, root: root)
        case .bangkok:
            for x in stride(from: face.minX + 8, to: face.maxX - 8, by: 18) {
                line([CGPoint(x: x, y: face.maxY - 8), CGPoint(x: x + 8, y: face.maxY - 1), CGPoint(x: x + 16, y: face.maxY - 8)], s.trim, 3, -1.0, root)
            }
            label("BTS 996", at: CGPoint(x: face.midX, y: face.minY + 13), size: 10, ink: s.light, z: -1.0, root: root)
        }
        return root
    }

    static func crane(frame: CGRect, city: GameCity) -> SKNode {
        let root = SKNode()
        let s = style(city)
        let y = frame.maxY
        // Truss and cabin silhouettes stay below the collision top.
        rect(CGRect(x: frame.minX, y: y - 10, width: frame.width, height: 4), s.trim, 2.3, root)
        for x in stride(from: frame.minX + 16, to: frame.maxX - 16, by: 32) {
            line([CGPoint(x: x, y: y - 11), CGPoint(x: x + 16, y: y - 39), CGPoint(x: x + 32, y: y - 11)], s.trim, 2, 2.2, root)
        }
        let badgeX = frame.minX + min(110, frame.width * 0.25)
        rect(CGRect(x: badgeX - 28, y: y - 36, width: 56, height: 21), s.dark, 2.4, root)
        label("996", at: CGPoint(x: badgeX, y: y - 25), size: 15, ink: s.light, z: 2.5, root: root)
        switch city {
        case .beijing:
            line([CGPoint(x: badgeX - 34, y: y - 15), CGPoint(x: badgeX, y: y - 4), CGPoint(x: badgeX + 34, y: y - 15)], s.trim, 4, 2.4, root)
        case .tokyo, .shanghai:
            rect(CGRect(x: frame.maxX - 70, y: y - 38, width: 8, height: 28), s.light, 2.4, root)
            rect(CGRect(x: frame.maxX - 57, y: y - 38, width: 3, height: 28), s.trim, 2.4, root)
        case .sanFrancisco:
            line([CGPoint(x: frame.minX + 45, y: y - 8), CGPoint(x: frame.midX, y: y - 32), CGPoint(x: frame.maxX - 45, y: y - 8)], 0xD25449, 3, 2.4, root)
        case .barcelona:
            for x in stride(from: frame.minX + 38, to: frame.maxX - 30, by: 24) {
                rect(CGRect(x: x, y: y - 8, width: 8, height: 5), s.light, 2.4, root)
            }
        case .bangkok:
            rect(CGRect(x: frame.maxX - 100, y: y - 38, width: 70, height: 8), s.light, 2.4, root)
        case .newYork:
            for x in stride(from: frame.minX + 40, to: frame.maxX - 20, by: 64) {
                line([CGPoint(x: x, y: y - 10), CGPoint(x: x + 32, y: y - 37), CGPoint(x: x + 64, y: y - 10)], s.dark, 3, 2.3, root)
            }
        case .losAngeles:
            let px = frame.maxX - 48
            rect(CGRect(x: px, y: y - 37, width: 3, height: 28), s.dark, 2.4, root)
            for dx in [-14.0, 0.0, 14.0] {
                line([CGPoint(x: px, y: y - 9), CGPoint(x: px + dx, y: y - 21)], s.trim, 2, 2.4, root)
            }
        case .london:
            let cx = frame.maxX - 48
            let circle = SKShapeNode(circleOfRadius: 12)
            circle.position = CGPoint(x: cx, y: y - 25)
            circle.strokeColor = color(0xB94345)
            circle.lineWidth = 4
            circle.zPosition = 2.4
            root.addChild(circle)
            rect(CGRect(x: cx - 15, y: y - 28, width: 30, height: 6), 0x3A4F7B, 2.5, root)
        }
        return root
    }
}
