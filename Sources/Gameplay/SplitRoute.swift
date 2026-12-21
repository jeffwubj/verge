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
    var paid = false
    var launched = false
    var broken = false
    var reportedBreak = false
    private(set) var lift: CGFloat = 0
    var isOpen: Bool { kind != .stamp || lift >= 1 }

    @MainActor
    init(kind: Kind, roof: CGRect, id: Int, root: SKNode,
         modifiers: RunModifiers? = nil, obstacles: [CGRect] = []) {
        perks = modifiers.flatMap { RoutePerks(kind: kind, modifiers: $0) }
        self.kind = kind
        self.roof = roof
        self.id = id
        let y = roof.maxY
        let rise: CGFloat = kind == .vent || kind == .canopy ? 76 : 40
        let half: CGFloat = kind == .stamp ? 124 : 184
        deck = CGRect(x: roof.midX - half, y: y + rise - 6, width: 2 * half, height: 6)
        entry = CGRect(x: deck.minX - 96, y: y, width: 92, height: 20)
        panel = kind == .wall ? CGRect(x: roof.midX + 44, y: deck.maxY, width: 14, height: 40)
            : CGRect(x: deck.minX + 240, y: deck.minY, width: 96, height: 6)
        for node in [platform, approach, glass, sign] { node.zPosition = 12; root.addChild(node) }
        draw(obstacles: obstacles)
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
    func update(rect: CGRect, previous: CGRect?, feet: CGFloat?, dashing: Bool, sliding: Bool = false) -> [LevelBuilder.LevelEvent] {
        var events: [LevelBuilder.LevelEvent] = []
        if kind == .wall && !broken && PickupContact.intersects(panel, from: previous ?? rect, to: rect) {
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
            if let parent = glass.parent { ShardBurstEmitter.emitGibs(in: panel, into: parent, count: 8) }
            events.append(.windowShattered(at: CGPoint(x: panel.midX, y: panel.midY)))
            reward = 18
        case .gallery, .vent, .canopy:
            guard !paid, let feet, rect.maxX >= deck.midX, rect.minX < deck.maxX else { return events }
            if let perks, sliding, abs(feet - roof.maxY) < 0.5 {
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
            RooftopIcon.arrow.place(in: platform, x: deck.minX - 12, y: top + 12, angle: .pi / 4)
        }
        switch kind {
        case .stamp:
            platform.alpha = 0.25
            sign.alpha = 0
            block(approach, roof.midX - 56, floor, 112, 4, red)
            RooftopIcon.arrow.place(in: approach, x: roof.midX, y: floor + 18, angle: -.pi / 2)
            RooftopIcon.arrow.place(in: sign, x: deck.minX + 36, y: top + 14, angle: .pi / 2)
        case .skylight:
            block(glass, panel.minX, panel.minY, panel.width, 6, mint)
            for i in 0..<6 { block(glass, panel.minX + CGFloat(i * 16), panel.minY, 2, 6, .white) }
            RooftopIcon.arrow.place(in: sign, x: panel.midX, y: top + 16, angle: -.pi / 2)
        case .wall:
            for i in 0..<5 {
                block(glass, panel.minX, top + CGFloat(i * 8), 14, 7, red)
                block(glass, panel.minX + 2, top + CGFloat(i * 8), 2, 7, .white)
            }
            for dx: CGFloat in [64, 44] { RooftopIcon.arrow.place(in: sign, x: panel.midX - dx, y: top + 18) }
        case .vent, .canopy:
            if kind == .canopy {
                for i in 0..<2 { block(approach, entry.minX + CGFloat(i * 84), floor, 4, 16, dark) }
                block(approach, entry.minX, floor + 8, 88, 6, red)
            }
            for i in 0..<11 {
                let x = entry.minX + CGFloat(i * 8)
                block(approach, x, floor + (kind == .vent ? 3 : 10), 8, 8, i.isMultiple(of: 2) ? (kind == .vent ? mint : red) : .white)
                if kind == .vent { block(approach, x, floor + 13, 2, CGFloat(12 + i % 3 * 8), mint.withAlphaComponent(0.65)) }
            }
            RooftopIcon.arrow.place(in: approach, x: entry.midX, y: floor + 34, angle: kind == .vent ? .pi / 2 : -.pi / 2)
        case .gallery:
            break
        }
        if perks != nil {
            RooftopIcon.coffee.place(in: sign, x: deck.midX, y: top + 14)
            let obstacleX = obstacles.filter { $0.maxX > deck.minX }.map(\.minX).min() ?? deck.maxX
            let x = min(deck.midX, obstacleX - 20)
            RooftopIcon.leave.place(in: sign, x: x, y: floor + 12)
            RooftopIcon.arrow.place(in: sign, x: x - 22, y: floor + 12, angle: -.pi / 2)
        }
    }
}
