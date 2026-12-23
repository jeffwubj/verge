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
        guard points.count >= 2 else { return }
        for index in 1..<points.count {
            let start = points[index - 1]
            let end = points[index]
            let dx = end.x - start.x
            let dy = end.y - start.y
            let beam = SKSpriteNode(color: color(rgb), size: CGSize(width: max(0.5, hypot(dx, dy)), height: max(1, width)))
            beam.position = CGPoint(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5)
            beam.zRotation = atan2(dy, dx)
            beam.zPosition = z
            root.addChild(beam)
        }
    }

    private static func roundel(at point: CGPoint, z: CGFloat, root: SKNode) {
        rect(CGRect(x: point.x - 11, y: point.y - 7, width: 22, height: 14), 0xB94345, z, root)
        rect(CGRect(x: point.x - 7, y: point.y - 10, width: 14, height: 20), 0xB94345, z, root)
        rect(CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10), 0xF4F1EA, z + 0.05, root)
        rect(CGRect(x: point.x - 14, y: point.y - 3, width: 28, height: 6), 0x3A4F7B, z + 0.1, root)
    }

    private static func polygon(_ points: [CGPoint], _ rgb: UInt32, _ z: CGFloat, _ root: SKNode) {
        guard let first = points.first else { return }
        let path = CGMutablePath()
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = color(rgb)
        node.strokeColor = .clear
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
            roundel(at: CGPoint(x: featureX, y: y + 43), z: -2.8, root: root)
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

    /// Mid-wall windows and fittings start clear of the shatterable corridor and
    /// stop below the original roofline, leaving both the runner and glass visible.
    static func hallMidWall(frame: CGRect, city: GameCity) -> SKNode {
        let root = SKNode()
        root.name = "hall.midWall.\(city.rawValue)"
        let s = style(city)
        let low = frame.minY + 25
        let high = frame.maxY - 85
        guard high > low + 20, frame.width > 90 else { return root }
        for x in stride(from: frame.minX + 22, to: frame.maxX - 30, by: 58) {
            for y in stride(from: low, to: high, by: 55) {
                let w: CGFloat = city == .shanghai || city == .tokyo ? 31 : 29
                let opening = CGRect(x: x, y: y, width: w, height: 34)
                rect(opening.insetBy(dx: -4, dy: -4), s.trim, 2.2, root)
                rect(opening, s.dark, 2.3, root)
                rect(opening.insetBy(dx: 4, dy: 4), s.light, 2.4, root, alpha: 0.83)
                switch city {
                case .newYork, .london:
                    rect(CGRect(x: x + 2, y: y + 16, width: w - 4, height: 3), s.dark, 2.5, root)
                    rect(CGRect(x: x - 6, y: y - 7, width: w + 12, height: 4), s.trim, 2.5, root)
                case .sanFrancisco:
                    rect(CGRect(x: x + w / 2 - 1, y: y + 3, width: 3, height: 29), s.trim, 2.5, root)
                    rect(CGRect(x: x - 5, y: y - 6, width: w + 10, height: 4), s.trim, 2.5, root)
                case .beijing:
                    for dx in [9.0, 18.0] {
                        rect(CGRect(x: x + dx, y: y + 2, width: 2, height: 30), s.dark, 2.5, root)
                    }
                    rect(CGRect(x: x + 2, y: y + 16, width: w - 4, height: 2), s.dark, 2.5, root)
                case .barcelona:
                    line([CGPoint(x: x, y: y + 31), CGPoint(x: x + 6, y: y + 39),
                          CGPoint(x: x + w - 6, y: y + 39), CGPoint(x: x + w, y: y + 31)], s.trim, 3, 2.5, root)
                    rect(CGRect(x: x - 5, y: y - 7, width: w + 10, height: 3), s.dark, 2.5, root)
                case .tokyo, .shanghai:
                    rect(CGRect(x: x + w / 2 - 1, y: y + 2, width: 2, height: 30), s.trim, 2.5, root)
                    rect(CGRect(x: x - 4, y: y - 5, width: w + 8, height: 3), s.light, 2.5, root)
                case .losAngeles:
                    rect(CGRect(x: x - 5, y: y + 34, width: w + 10, height: 5), s.trim, 2.5, root)
                case .bangkok:
                    rect(CGRect(x: x - 6, y: y + 32, width: w + 12, height: 6), s.trim, 2.5, root)
                    rect(CGRect(x: x - 4, y: y - 5, width: w + 8, height: 3), s.light, 2.5, root)
                }
            }
        }
        if city == .beijing {
            rect(CGRect(x: frame.minX, y: low - 12, width: frame.width, height: 5), s.trim, 2.1, root)
        } else if city == .shanghai || city == .tokyo {
            for x in stride(from: frame.minX + 8, to: frame.maxX, by: 72) {
                rect(CGRect(x: x, y: low - 9, width: 4, height: high - low + 45), s.trim, 2.1, root, alpha: 0.75)
            }
        }
        return root
    }

    /// Entire sign silhouette, supports and walkable lip. All shapes stay inside the
    /// billboard chunk's generated bounds so the original collision slab remains exact.
    static func billboard(frame: CGRect, panelHeight: CGFloat, city: GameCity, theme: ThemePalette) -> SKNode {
        let root = SKNode()
        root.name = "billboard.city.\(city.rawValue)"
        let s = style(city)
        let l = frame.minX, r = frame.maxX, top = frame.maxY
        let h = panelHeight
        let bottom = top + 23
        let upper = top + h - 22
        let width = frame.width
        let supportBottom = frame.minY
        let body = CGRect(x: l + 14, y: bottom, width: width - 28, height: upper - bottom)
        let face = body.insetBy(dx: 13, dy: 11)
        let weatherShade = min(0.20, theme.tintStrength * 0.25)

        // Supports are varied in width, position and material; none intrudes above the deck.
        switch city {
        case .newYork:
            for x in [l + width * 0.25, l + width * 0.75] {
                rect(CGRect(x: x - 7, y: supportBottom, width: 14, height: top - supportBottom + 26), 0x343746, -2, root)
                for y in stride(from: supportBottom + 16, to: top - 4, by: 24) {
                    line([CGPoint(x: x - 6, y: y), CGPoint(x: x + 6, y: y + 18)], s.trim, 2, -1.8, root)
                }
            }
        case .losAngeles:
            for x in [l + 31, r - 37] {
                rect(CGRect(x: x, y: supportBottom, width: 6, height: top - supportBottom + 26), s.trim, -2, root)
            }
        case .sanFrancisco:
            for x in [l + 36, r - 46] {
                rect(CGRect(x: x, y: supportBottom, width: 10, height: top - supportBottom + 26), s.wall, -2, root)
                rect(CGRect(x: x - 5, y: top - 16, width: 20, height: 8), s.trim, -1.9, root)
            }
        case .tokyo:
            rect(CGRect(x: r - 39, y: supportBottom, width: 10, height: top - supportBottom + 30), s.trim, -2, root)
            rect(CGRect(x: r - 35, y: supportBottom, width: 3, height: top - supportBottom + 30), s.light, -1.9, root)
        case .london:
            rect(CGRect(x: l + 31, y: supportBottom, width: width - 62, height: top - supportBottom + 25), s.wall, -2, root)
            for x in stride(from: l + 36, to: r - 30, by: 22) {
                for y in stride(from: supportBottom + 12, to: top, by: 12) {
                    rect(CGRect(x: x, y: y, width: 11, height: 2), s.dark, -1.9, root)
                }
            }
        case .barcelona:
            for x in [l + 28, r - 38] {
                rect(CGRect(x: x, y: supportBottom, width: 10, height: top - supportBottom + 25), s.trim, -2, root)
                rect(CGRect(x: x - 4, y: top - 19, width: 18, height: 5), s.light, -1.9, root)
            }
        case .beijing:
            for x in [l + 25, r - 35] {
                rect(CGRect(x: x, y: supportBottom, width: 10, height: top - supportBottom + 30), 0x70352B, -2, root)
                rect(CGRect(x: x - 3, y: top - 20, width: 16, height: 5), s.trim, -1.9, root)
            }
        case .shanghai:
            polygon([CGPoint(x: l + 34, y: supportBottom), CGPoint(x: l + 45, y: top + 26),
                     CGPoint(x: l + 55, y: top + 26), CGPoint(x: l + 49, y: supportBottom)], s.dark, -2, root)
            polygon([CGPoint(x: r - 49, y: supportBottom), CGPoint(x: r - 55, y: top + 26),
                     CGPoint(x: r - 45, y: top + 26), CGPoint(x: r - 34, y: supportBottom)], s.dark, -2, root)
        case .bangkok:
            for x in [l + 25, r - 35] {
                rect(CGRect(x: x, y: supportBottom, width: 10, height: top - supportBottom + 27), 0x7D4B5E, -2, root)
                for y in stride(from: supportBottom + 12, to: top - 4, by: 19) {
                    rect(CGRect(x: x - 3, y: y, width: 16, height: 3), s.trim, -1.9, root)
                }
            }
        }

        // Primary mass and outline use each city's established architecture.
        switch city {
        case .newYork:
            rect(CGRect(x: l + 4, y: bottom - 5, width: width - 8, height: upper - bottom + 10), 0x202633, -1.7, root)
            rect(CGRect(x: l + 9, y: bottom, width: width - 18, height: upper - bottom), s.trim, -1.6, root)
            rect(body, 0x1E2F47, -1.5, root)
            for x in stride(from: l + 12, to: r - 12, by: 14) {
                rect(CGRect(x: x, y: upper - 4, width: 5, height: 4), s.light, -1.3, root)
                rect(CGRect(x: x, y: bottom, width: 5, height: 4), s.light, -1.3, root)
            }
        case .losAngeles:
            polygon([CGPoint(x: l + 8, y: bottom - 5), CGPoint(x: r - 8, y: bottom - 5),
                     CGPoint(x: r - 20, y: upper + 9), CGPoint(x: l + 20, y: upper + 9)], s.trim, -1.7, root)
            rect(body.insetBy(dx: 3, dy: 4), 0x584756, -1.5, root)
            for x in stride(from: l + 21, to: r - 18, by: 15) {
                rect(CGRect(x: x, y: upper + 4, width: 5, height: 5), s.light, -1.3, root)
            }
        case .sanFrancisco:
            polygon([CGPoint(x: l + 9, y: bottom - 4), CGPoint(x: r - 9, y: bottom - 4),
                     CGPoint(x: r - 9, y: upper), CGPoint(x: frame.midX, y: upper + 17),
                     CGPoint(x: l + 9, y: upper)], s.trim, -1.7, root)
            rect(body.insetBy(dx: 5, dy: 3), s.wall, -1.5, root)
            for x in [l + 18, r - 23] {
                rect(CGRect(x: x, y: bottom + 5, width: 5, height: upper - bottom - 10), s.trim, -1.3, root)
            }
        case .tokyo:
            rect(CGRect(x: l + 17, y: bottom - 9, width: width - 24, height: upper - bottom + 18), s.trim, -1.7, root)
            rect(CGRect(x: l + 22, y: bottom - 4, width: width - 34, height: upper - bottom + 8), s.dark, -1.6, root)
            rect(CGRect(x: l + 8, y: bottom + 17, width: 15, height: upper - bottom - 34), s.light, -1.3, root)
            rect(CGRect(x: r - 18, y: bottom + 8, width: 10, height: upper - bottom - 16), s.light, -1.3, root)
        case .london:
            rect(CGRect(x: l + 8, y: bottom - 8, width: width - 16, height: upper - bottom + 16), s.dark, -1.7, root)
            rect(CGRect(x: l + 15, y: bottom - 2, width: width - 30, height: upper - bottom + 4), s.trim, -1.6, root)
            rect(CGRect(x: l + 21, y: bottom + 4, width: width - 42, height: upper - bottom - 8), 0xE8DCC1, -1.5, root)
            for x in stride(from: l + 14, to: r - 12, by: 19) {
                rect(CGRect(x: x, y: upper + 3, width: 9, height: 4), s.wall, -1.3, root)
            }
        case .barcelona:
            polygon([CGPoint(x: l + 8, y: bottom - 6), CGPoint(x: r - 8, y: bottom - 6),
                     CGPoint(x: r - 8, y: upper - 6), CGPoint(x: r - 28, y: upper + 9),
                     CGPoint(x: frame.midX, y: upper + 17), CGPoint(x: l + 28, y: upper + 9),
                     CGPoint(x: l + 8, y: upper - 6)], s.trim, -1.7, root)
            rect(body.insetBy(dx: 6, dy: 5), s.wall, -1.5, root)
            for x in stride(from: l + 16, to: r - 12, by: 14) {
                rect(CGRect(x: x, y: bottom - 2, width: 7, height: 6), x.truncatingRemainder(dividingBy: 28) < 14 ? s.light : 0x4FAAB0, -1.3, root)
            }
        case .beijing:
            rect(CGRect(x: l + 6, y: bottom - 5, width: width - 12, height: upper - bottom + 8), 0x682C29, -1.7, root)
            rect(CGRect(x: l + 13, y: bottom + 3, width: width - 26, height: upper - bottom - 3), 0xA64135, -1.5, root)
            polygon([CGPoint(x: l + 5, y: upper + 1), CGPoint(x: l + 27, y: upper + 12),
                     CGPoint(x: r - 27, y: upper + 12), CGPoint(x: r - 5, y: upper + 1),
                     CGPoint(x: r - 5, y: upper - 4), CGPoint(x: l + 5, y: upper - 4)], s.dark, -1.3, root)
            for x in stride(from: l + 21, to: r - 17, by: 18) {
                line([CGPoint(x: x, y: upper + 3), CGPoint(x: x + 9, y: upper + 9), CGPoint(x: x + 18, y: upper + 3)], s.trim, 2, -1.2, root)
            }
        case .shanghai:
            polygon([CGPoint(x: l + 12, y: bottom - 4), CGPoint(x: r - 12, y: bottom - 4),
                     CGPoint(x: r - 27, y: upper + 7), CGPoint(x: l + 27, y: upper + 7)], s.trim, -1.7, root)
            polygon([CGPoint(x: l + 19, y: bottom + 3), CGPoint(x: r - 19, y: bottom + 3),
                     CGPoint(x: r - 31, y: upper), CGPoint(x: l + 31, y: upper)], s.wall, -1.5, root)
            for x in stride(from: l + 38, to: r - 32, by: 28) {
                line([CGPoint(x: x, y: bottom + 8), CGPoint(x: x + 13, y: upper - 6)], s.light, 2, -1.3, root)
            }
        case .bangkok:
            polygon([CGPoint(x: l + 6, y: bottom - 5), CGPoint(x: r - 6, y: bottom - 5),
                     CGPoint(x: r - 18, y: upper + 4), CGPoint(x: l + 18, y: upper + 4)], s.wall, -1.7, root)
            rect(body.insetBy(dx: 5, dy: 3), s.dark, -1.5, root)
            polygon([CGPoint(x: l + 6, y: upper + 2), CGPoint(x: frame.midX, y: upper + 19),
                     CGPoint(x: r - 6, y: upper + 2)], s.trim, -1.3, root)
            for x in stride(from: l + 24, to: r - 14, by: 25) {
                rect(CGRect(x: x, y: upper - 9, width: 9, height: 11), s.light, -1.2, root)
            }
        }

        // City-specific face shape sits within the frame; DDL remains a fixed central anchor.
        let innerFace = city == .london ? face.insetBy(dx: 5, dy: 2) : face
        let paper = city == .london ? 0xF0E3C9 : s.dark
        rect(innerFace, paper, -1.1, root)
        if weatherShade > 0 {
            rect(innerFace, 0x152433, -1.05, root, alpha: weatherShade)
        }
        let ink = city == .london ? s.dark : s.light
        label("DDL", at: CGPoint(x: innerFace.midX, y: innerFace.midY + innerFace.height * 0.13),
              size: min(55, innerFace.height * 0.36, innerFace.width * 0.24), ink: ink, z: -0.8, root: root)
        label("996", at: CGPoint(x: innerFace.midX, y: innerFace.midY - innerFace.height * 0.24),
              size: min(27, innerFace.height * 0.19), ink: city == .london ? 0xB64242 : s.trim, z: -0.8, root: root)
        let caption: String
        switch city {
        case .newYork: caption = "TIMES SQ"
        case .losAngeles: caption = "STUDIO LOT"
        case .sanFrancisco: caption = "BAY SHIFT"
        case .tokyo: caption = "残業"
        case .london: caption = "MIND THE DDL"
        case .barcelona: caption = "HORAS EXTRA"
        case .beijing: caption = "加班"
        case .shanghai: caption = "陆家嘴"
        case .bangkok: caption = "BTS 996"
        }
        label(caption, at: CGPoint(x: innerFace.midX, y: innerFace.maxY - 12),
              size: min(10, innerFace.width * 0.055), ink: ink, z: -0.7, root: root)

        // The visual deck remains flush with the collision top, with no sign art over the runner.
        rect(CGRect(x: l, y: top - 13, width: width, height: 13), s.dark, 2, root)
        rect(CGRect(x: l, y: top - 2, width: width, height: 2), s.trim, 2.2, root)
        for x in stride(from: l + 8, to: r - 6, by: 22) {
            rect(CGRect(x: x, y: top - 10, width: 3, height: 4), s.light, 2.3, root)
        }
        return root
    }

    static func crane(frame: CGRect, city: GameCity) -> SKNode {
        let root = SKNode()
        let s = style(city)
        let y = frame.maxY
        // Solid girder, then braces. A bare zigzag read as a wire drawing.
        rect(CGRect(x: frame.minX, y: y - 40, width: frame.width, height: 30), s.dark, 2.05, root)
        rect(CGRect(x: frame.minX, y: y - 10, width: frame.width, height: 5), s.trim, 2.3, root)
        rect(CGRect(x: frame.minX, y: y - 40, width: frame.width, height: 4), s.trim, 2.3, root)
        for x in stride(from: frame.minX + 16, to: frame.maxX - 16, by: 32) {
            line([CGPoint(x: x, y: y - 12), CGPoint(x: x + 16, y: y - 36), CGPoint(x: x + 32, y: y - 12)], s.trim, 3, 2.2, root)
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
            rect(CGRect(x: frame.minX + 36, y: y - 22, width: frame.width - 72, height: 5), 0xD25449, 2.45, root)
            rect(CGRect(x: frame.midX - 8, y: y - 34, width: 16, height: 16), 0x8E231B, 2.5, root)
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
            roundel(at: CGPoint(x: frame.maxX - 48, y: y - 25), z: 2.4, root: root)
        }
        return root
    }
}
