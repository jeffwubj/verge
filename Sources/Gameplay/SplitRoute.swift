import SpriteKit
import UIKit

/// A one-way gallery over the ordinary roof. Both paths finish on the original takeoff lip.
final class SplitRoute {
    enum Kind: CaseIterable { case gallery, canopy, vent, skylight, wall, stamp }
    let kind: Kind
    let deck: CGRect
    let roof: CGRect
    let entry: CGRect
    let panel: CGRect
    let id: Int
    let platform = SKNode()
    let sign = SKNode()
    let glass = SKNode()
    let approach = SKNode()
    let instruction = SKNode()
    private let gesture = SKNode()
    private let followUp = SKNode()
    private let takeoff = SKNode()
    private let holdTicks = SKNode()
    var actionQueued = false
    var paid = false
    var launched = false
    var broken = false
    var reportedBreak = false
    private(set) var lift: CGFloat = 0
    var isOpen: Bool { kind != .stamp || lift >= 1 }

    @MainActor
    init(kind: Kind, roof: CGRect, id: Int, root: SKNode) {
        self.kind = kind
        self.roof = roof
        self.id = id
        let y = roof.maxY
        let rise: CGFloat = kind == .vent || kind == .canopy ? 76 : (kind == .stamp ? 40 : 48)
        let half: CGFloat = kind == .stamp ? 124 : 184
        let officeExit = id == 1 && kind == .gallery
        let extensionX: CGFloat = officeExit ? 56 : 0
        deck = CGRect(x: roof.midX - half - extensionX, y: y + rise - 6, width: 2 * half + extensionX, height: 6)
        // On the office exit the same hold clears the original box at +160.
        if officeExit {
            entry = CGRect(x: roof.minX + 50, y: y, width: 54, height: 20)
        } else if kind == .stamp {
            entry = CGRect(x: deck.minX - 96, y: y, width: 92, height: 20)
        } else {
            entry = CGRect(x: deck.minX - 84, y: y, width: 100, height: 20)
        }
        panel = kind == .wall ? CGRect(x: roof.midX + 94, y: deck.maxY, width: 14, height: 40)
            : CGRect(x: deck.minX + 240, y: deck.minY, width: 96, height: 6)
        for node in [platform, approach, glass, sign] { node.zPosition = 12; root.addChild(node) }
        draw()
        if kind != .stamp {
            // Keep the original low boxes (z = 9) in front of the lower passage.
            platform.zPosition = 8
            instruction.isHidden = true
            instruction.zPosition = GameConfig.playerZ - 1
            root.addChild(instruction)
            instruction.addChild(gesture)
            instruction.addChild(followUp)
        }
    }

    /// The press hangs above the bridge after returning. Use distance as a deadline during boosts.
    @MainActor
    func advance(lead: CGFloat, settled: TimeInterval) -> CGFloat {
        let timed = CGFloat((settled - 0.34) / 0.26)
        lift = min(1, max(lift, timed, (236 - lead) / 104))
        platform.alpha = 0.25 + lift * 0.75
        sign.alpha = lift
        if isOpen { approach.isHidden = true }
        return lift * lift * (3 - 2 * lift)
    }

    @MainActor
    func closeReward() {
        paid = true
        sign.isHidden = true
    }

    @MainActor
    func update(rect: CGRect, previous: CGRect?, feet: CGFloat?, dashing: Bool) -> [LevelBuilder.LevelEvent] {
        var events: [LevelBuilder.LevelEvent] = []
        if kind == .wall && launched && !broken && PickupContact.intersects(panel, from: previous ?? rect, to: rect) {
            broken = true
            if !dashing {
                events.append(.routeWallHit)
                closeReward()
            }
        }
        let reward: Int
        switch kind {
        case .wall, .skylight:
            guard broken, !reportedBreak else { return events }
            reportedBreak = true
            glass.isHidden = true
            if !MotionEffectsPolicy.prefersReducedMotion, let parent = glass.parent { ShardBurstEmitter.emitGibs(in: panel, into: parent, count: 8) }
            events.append(.windowShattered(at: CGPoint(x: panel.midX, y: panel.midY)))
            reward = 18
        case .gallery, .vent, .canopy:
            guard !paid, let feet, abs(feet - deck.maxY) < 0.5,
                  rect.maxX >= deck.midX, rect.minX < deck.maxX else { return events }
            reward = kind == .gallery ? 10 : 14
        case .stamp: return events
        }
        if !paid {
            closeReward()
            events.append(.collectibleCollected(value: reward, at: CGPoint(x: rect.midX, y: rect.midY)))
        }
        return events
    }

    /// The signal leads into the actual paint, even if the pad is beyond the right edge.
    @MainActor
    func guide(runner: PlayerController, camera: CGRect) {
        let x = runner.position.x
        let speed = max(150, runner.velocity.x)
        let secondary = launched && (kind == .wall || kind == .skylight)
        let end = secondary ? panel.minX : entry.maxX
        instruction.isHidden = runner.isFlying || runner.isDead || paid || broken || actionQueued
            || (launched && !secondary) || x > end || entry.minX - x > speed * 1.55
        takeoff.isHidden = instruction.isHidden || secondary || x < entry.minX
        guard !instruction.isHidden else { return }

        gesture.isHidden = secondary
        followUp.isHidden = !secondary
        let start = secondary ? panel.minX - speed * 0.38 : entry.minX
        let ready = x >= start
        for (i, tick) in holdTicks.children.enumerated() {
            tick.alpha = ready && runner.jumpHoldTimer > Double(i) * 0.025 ? 1 : 0.55
        }
        instruction.setScale(ready && !MotionEffectsPolicy.prefersReducedMotion ? 1.15 : 1)
        let targetX = secondary ? panel.midX : entry.midX - 24
        let targetY = secondary ? deck.maxY + 53 : roof.maxY + 48
        instruction.position = CGPoint(x: min(camera.maxX - 90, max(x + 74, targetX)),
                                       y: min(camera.midY + 44, max(camera.midY - 38, targetY)))
    }

    /// Rasterize the small, outlined pixel glyphs once per route, without font fallback.
    @MainActor
    private func glyph(_ rows: [String], color: UIColor) -> SKTexture {
        let size = CGSize(width: CGFloat(rows[0].count + 2), height: CGFloat(rows.count + 2))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for border in [1, 0] {
                (border == 1 ? UIColor.black : color).setFill()
                for (y, row) in rows.enumerated() {
                    for (x, pixel) in row.enumerated() where pixel != "." {
                        context.fill(CGRect(x: x + 1 - border, y: y + 1 - border,
                                            width: 1 + 2 * border, height: 1 + 2 * border))
                    }
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }

    @MainActor
    private func draw() {
        let dark = UIColor(red: 0.06, green: 0.10, blue: 0.17, alpha: 1)
        let mint = UIColor(red: 0.28, green: 0.96, blue: 0.88, alpha: 1)
        let gold = UIColor(red: 1, green: 0.79, blue: 0.23, alpha: 1)
        let red = UIColor(red: 0.95, green: 0.23, blue: 0.21, alpha: 1)
        func block(_ parent: SKNode, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor) {
            let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
            node.anchorPoint = .zero
            node.position = CGPoint(x: x, y: y)
            parent.addChild(node)
        }
        func label(_ parent: SKNode, _ text: String, _ x: CGFloat, _ y: CGFloat, _ color: UIColor) {
            let node = SKLabelNode(fontNamed: "Menlo-Bold")
            node.fontSize = 12
            node.fontColor = color
            node.text = text
            node.position = CGPoint(x: x, y: y)
            node.zPosition = 2
            block(parent, x - node.frame.width / 2 - 5, y - 4, node.frame.width + 10, 18, dark)
            parent.addChild(node)
        }
        let floor = roof.maxY
        let top = deck.maxY
        if kind == .gallery {
            block(platform, deck.minX, floor, deck.width, top - floor - 6, dark.withAlphaComponent(0.72))
            for x in stride(from: deck.minX + 6, to: deck.maxX - 24, by: 32) {
                block(platform, x, floor + 4, 22, 19, mint.withAlphaComponent(0.18))
                block(platform, x + 9, floor + 4, 2, 19, dark)
            }
        }
        // A recessed strip of office windows outlines the lower passage.
        for x in stride(from: deck.minX, to: deck.maxX - 15, by: 16) {
            if kind == .skylight && x >= panel.minX - 1 && x < panel.maxX { continue }
            block(platform, x, top - 6, 16, 6, dark)
            block(platform, x, top - 2, 15, 2, gold)
            block(platform, x, top - 13, 14, 6, mint.withAlphaComponent(0.42))
        }
        if kind != .stamp {
            for x in [deck.minX, deck.maxX - 4] {
                block(platform, x, floor, 4, top - floor - 6, dark.withAlphaComponent(0.55))
            }
            // Inset launch paint leaves the runner and the lower obstacle unobscured.
            block(approach, entry.minX - 3, floor - 10, entry.width + 6, 12, dark)
            let paint = kind == .canopy ? red : kind == .vent ? mint : gold
            block(approach, entry.minX, floor - 8, entry.width, 8, paint)
            for x in stride(from: entry.minX + 2, to: entry.maxX - 4, by: 12) {
                block(approach, x, floor - 7, 4, 6, .white)
                if kind == .vent { block(approach, x, floor + 2, 2, 16, mint) }
            }
            for x in [entry.minX, entry.maxX - 3] { block(approach, x, floor, 3, 12, paint) }
            for i in 0...6 {
                let t = CGFloat(i) / 6
                let x = entry.midX + (deck.minX + 22 - entry.midX) * t
                let y = floor + 12 + (top - floor) * t + 76 * t * (1 - t)
                block(approach, x - 4, y - 4, 8, 8, dark)
                block(approach, x - 2, y - 2, 4, 4, gold)
            }
            func icon(_ parent: SKNode, _ texture: SKTexture, _ x: CGFloat, _ y: CGFloat,
                      angle: CGFloat = 0, scale: CGFloat = 2) {
                let sprite = SKSpriteNode(texture: texture)
                sprite.position = CGPoint(x: x, y: y)
                sprite.zRotation = angle
                sprite.setScale(scale)
                parent.addChild(sprite)
            }
            let arrow = ["....#...", "....##..", "....###.", "########", "########", "....###.", "....##..", "....#..."]
            let up = glyph(arrow, color: gold)
            let low = glyph(arrow, color: mint)
            let white = glyph(arrow, color: .white)
            let hand = glyph(["..##......", "..##......", "..##......", "..##.#....", "..######..",
                              "..#######.", "#.########", "##########", ".#########", "..#######.", "...######."], color: .white)
            // A fork with a straight through-lane and an explicit gesture above it.
            icon(gesture, low, 0, -12)
            icon(gesture, up, 0, 10, angle: .pi / 4)
            if kind == .canopy {
                icon(gesture, white, -24, 0, angle: -.pi / 2, scale: 3)
            } else {
                icon(gesture, hand, -24, -2)
                if kind == .vent {
                    icon(gesture, white, -40, 4, angle: .pi / 2, scale: 1.5)
                } else {
                    // A sustained press fills the three ticks as the finger stays down.
                    gesture.addChild(holdTicks)
                    for i in 0..<3 {
                        block(holdTicks, -33 + CGFloat(i * 6), 13, 5, 4, gold)
                    }
                }
            }
            takeoff.isHidden = true
            approach.addChild(takeoff)
            for x in [entry.minX, entry.maxX] { icon(takeoff, white, x, floor - 20, angle: .pi / 2) }
            icon(approach, up, deck.minX + 38, top + 15)
            icon(platform, low, deck.minX + 24, floor - 16)
            icon(platform, up, deck.maxX + 8, top + 5, angle: -.pi / 4)
            icon(platform, low, deck.maxX + 8, floor - 16)
            icon(platform, white, deck.maxX + 78, floor - 12)
            if kind == .wall || kind == .skylight {
                let angle: CGFloat = kind == .wall ? 0 : -.pi / 2
                icon(followUp, white, -10, 0, angle: angle, scale: 3)
                icon(followUp, up, kind == .wall ? 12 : -10, kind == .wall ? 0 : -19, angle: angle)
                icon(sign, up, panel.minX - 20, top + 16, angle: angle)
            } else {
                let token = glyph(["..##..", ".####.", "######", "######", ".####.", "..##.."], color: gold)
                for i in -1...1 { icon(sign, token, deck.midX + CGFloat(i * 20), top + 14) }
            }
        }
        switch kind {
        case .stamp:
            platform.alpha = 0.25
            sign.alpha = 0
            block(approach, roof.midX - 56, floor, 112, 4, red)
            label(approach, "!  ↓  !", roof.midX, floor + 14, red)
            label(sign, "↑ $10", deck.minX + 36, top + 9, gold)
        case .skylight:
            block(glass, panel.minX, panel.minY, panel.width, 6, mint)
            for i in 0..<6 { block(glass, panel.minX + CGFloat(i * 16), panel.minY, 2, 6, .white) }
        case .wall:
            for i in 0..<5 {
                block(glass, panel.minX, top + CGFloat(i * 8), 14, 7, red)
                block(glass, panel.minX + 2, top + CGFloat(i * 8), 2, 7, .white)
            }
        case .vent, .canopy, .gallery:
            break
        }
    }
}
