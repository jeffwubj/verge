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
    let perks: RoutePerks?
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
    init(kind: Kind, roof: CGRect, id: Int, root: SKNode,
         modifiers: RunModifiers? = nil, obstacles: [CGRect] = [], extendedEndX: CGFloat? = nil) {
        perks = modifiers.flatMap { RoutePerks(kind: kind, modifiers: $0) }
        self.kind = kind
        self.roof = roof
        self.id = id
        let y = roof.maxY
        let rise: CGFloat = kind == .vent || kind == .canopy ? 76 : (kind == .stamp ? 40 : 48)
        let half: CGFloat = kind == .stamp ? 124 : 184
        let officeExit = id == 1 && [.gallery, .canopy, .vent].contains(kind)
        let extensionX: CGFloat = officeExit ? 56 : 0
        let deckStart = roof.midX - half - extensionX
        deck = CGRect(x: deckStart, y: y + rise - 6,
                      width: max(2 * half + extensionX, (extendedEndX ?? 0) - deckStart), height: 6)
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
        draw(obstacles: obstacles)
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

    // Budget to the earlier input, a jump with a short hold. At sprint speed
    // take off just inside the roof (minimum half-width is 0.58 × speed).
    private(set) var stampPreview: SKNode?
    @MainActor
    func previewStamp(playerX: CGFloat, speed: CGFloat, right: CGFloat, cameraY: CGFloat,
                      chunks: [SequenceChunk], flying: Bool) {
        let lead = roof.midX - playerX
        let jumpLead = max(164, speed * 0.54)
        let visibleLead = right - playerX - StampInkBonus.plateWidth / 2
        // Leave a readable interval even if the natural warning just misses the budget.
        let previewLead = max(jumpLead + speed * 0.72, visibleLead + speed * 0.35)
        guard !flying, speed > 0, lead > visibleLead, !isOpen,
              visibleLead - jumpLead < speed * 0.65, lead <= previewLead else {
            stampPreview?.isHidden = true
            return
        }

        // Stay on the facade below the road and ordinary route signs. If a
        // deep drop puts that slot under the gauge, use the clear sky above.
        let x = right - 120
        var low = CGFloat.infinity, high = -CGFloat.infinity
        for chunk in chunks where chunk.frame.maxX > x - 64 && chunk.frame.minX < x + 64 {
            low = min(low, chunk.frame.maxY)
            high = max(high, chunk.splitRoute?.deck.maxY ?? chunk.frame.maxY)
        }
        var y = min(cameraY - 68, low - 36)
        if y < cameraY - 84 { y = max(cameraY + 60, high + 44) }
        guard y <= cameraY + 76 else {
            stampPreview?.isHidden = true
            return
        }
        if stampPreview == nil {
            let node = StampInkVisualBuilder.makeAdvanceSign()
            platform.parent?.addChild(node)
            stampPreview = node
        }
        stampPreview?.position = CGPoint(x: x, y: y)
        stampPreview?.isHidden = false
    }

    // One clock for warning, descent, contact and return. Budget the remaining
    // animation against the live approach, including mid-encounter boosts.
    private var pressProgress: CGFloat = 0
    @MainActor
    func advancePress(dt: TimeInterval, lead: CGFloat, speed: CGFloat) -> CGFloat {
        let travel = max(0, speed) * CGFloat(dt)
        let remaining = max(0, lead - 96)
        let fraction = travel / max(1, remaining + travel)
        pressProgress = min(1, pressProgress + max(CGFloat(dt) / 1.12, (1 - pressProgress) * fraction))
        let descent = min(1, max(0, (pressProgress - 0.24) / 0.23))
        lift = min(1, max(0, (pressProgress - 0.75) / 0.25))
        platform.alpha = 0.35 + lift * 0.65
        approach.isHidden = descent >= 1
        return descent * descent
    }

    @MainActor
    func closeReward() {
        paid = true
        sign.isHidden = true
    }

    @MainActor
    func update(rect: CGRect, previous: CGRect?, feet: CGFloat?, dashing: Bool, sliding: Bool = false) -> [LevelBuilder.LevelEvent] {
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
            guard !paid, let feet, rect.maxX >= deck.midX, rect.minX < deck.maxX else { return events }
            if let perks, sliding,
               abs(feet - roof.maxY) <= (deck.width > 1_000 ? GameConfig.tileSize + 0.5 : 0.5) {
                closeReward()
                return [.paidLeaveCollected(pay: perks.leavePay)]
            }
            guard abs(feet - deck.maxY) < 0.5 else { return events }
            reward = kind == .gallery ? 10 : 14
        case .stamp: return events
        }
        if !paid {
            closeReward()
            events.append(.collectibleCollected(value: reward, at: CGPoint(x: rect.midX, y: rect.midY)))
            if let perks { events.append(.icedCoffeeCollected(percent: perks.coffeePercent)) }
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
    private func draw(obstacles: [CGRect]) {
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
            } else if perks == nil {
                let token = glyph(["..##..", ".####.", "######", "######", ".####.", "..##.."], color: gold)
                for i in -1...1 { icon(sign, token, deck.midX + CGFloat(i * 20), top + 14) }
            }
        }
        switch kind {
        case .stamp:
            platform.alpha = 0.35
            block(approach, roof.midX - 56, floor, 112, 4, red)
            for x in [roof.midX - 36, roof.midX, roof.midX + 36] {
                for i in 0..<4 {
                    let dx = CGFloat(i * 3)
                    block(approach, x - dx - 2, floor + 8 + dx, 4, 4, red)
                    block(approach, x + dx - 2, floor + 8 + dx, 4, 4, red)
                }
            }
            StampInkVisualBuilder.addTrails(to: sign, x: deck.minX - 4, upperY: top + 14, lowerY: floor + 13)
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
        if perks != nil {
            RooftopIcon.coffee.place(in: sign, x: deck.midX, y: top + 14)
            let obstacleX = obstacles.filter { $0.maxX > deck.minX }.map(\.minX).min() ?? deck.maxX
            let x = deck.width > 1_000 ? deck.midX : min(deck.midX, obstacleX - 20)
            let lowerRewardY = floor + 12 - (deck.width > 1_000 ? GameConfig.tileSize : 0)
            RooftopIcon.leave.place(in: sign, x: x, y: lowerRewardY)
            RooftopIcon.arrow.place(in: sign, x: x - 22, y: lowerRewardY, angle: -.pi / 2)
        }
    }
}
