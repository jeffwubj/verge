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
        let rise: CGFloat = kind == .vent || kind == .canopy ? 76 : 40
        let half: CGFloat = kind == .stamp ? 124 : 184
        deck = CGRect(x: roof.midX - half, y: y + rise - 6, width: 2 * half, height: 6)
        entry = CGRect(x: deck.minX - 96, y: y, width: 92, height: 20)
        panel = kind == .wall ? CGRect(x: roof.midX + 44, y: deck.maxY, width: 14, height: 40)
            : CGRect(x: deck.minX + 240, y: deck.minY, width: 96, height: 6)
        for node in [platform, approach, glass, sign] { node.zPosition = 12; root.addChild(node) }
        draw()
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
    func update(rect: CGRect, previous: CGRect?, feet: CGFloat?, dashing: Bool) -> [LevelBuilder.LevelEvent] {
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
            label(platform, "→", deck.minX + 12, floor + 9, mint)
        }
        switch kind {
        case .stamp:
            platform.alpha = 0.35
            block(approach, roof.midX - 56, floor, 112, 4, red)
            let warning = L10n.pick(zh: "驳回", ja: "却下", ko: "반려", en: "REJECT", fr: "REFUSÉ", es: "RECHAZO")
            label(approach, "! ↓ \(warning) ↓ !", roof.midX, floor + 11, red)
            let jump = L10n.pick(zh: "长按跳", ja: "長押し", ko: "길게 점프", en: "HOLD JUMP", fr: "MAINTIENS", es: "MANTÉN")
            let slide = L10n.pick(zh: "滑铲回能", ja: "滑って回復", ko: "슬라이드", en: "SLIDE +EN", fr: "GLISSE +EN", es: "DESLIZA +EN")
            label(sign, "↑ \(jump) $10", deck.minX - 4, top + 9, gold)
            label(sign, "↓ \(slide)", deck.minX - 4, floor + 10, mint)
        case .skylight:
            block(glass, panel.minX, panel.minY, panel.width, 6, mint)
            for i in 0..<6 { block(glass, panel.minX + CGFloat(i * 16), panel.minY, 2, 6, .white) }
            let cue = L10n.pick(zh: "下砸", ja: "急降下", ko: "급강하", en: "DROP", fr: "PLONGE", es: "BAJA")
            label(sign, "↓ \(cue) $18", panel.midX, top + 13, mint)
        case .wall:
            for i in 0..<5 {
                block(glass, panel.minX, top + CGFloat(i * 8), 14, 7, red)
                block(glass, panel.minX + 2, top + CGFloat(i * 8), 2, 7, .white)
            }
            let cue = L10n.pick(zh: "冲刺", ja: "ダッシュ", ko: "돌진", en: "DASH", fr: "FONCE", es: "CORRE")
            label(sign, "» \(cue) $18", panel.midX - 66, top + 18, gold)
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
            let cue = kind == .vent
                ? L10n.pick(zh: "借风跳", ja: "風で跳ぶ", ko: "바람 점프", en: "JUMP ↑", fr: "SAUTE ↑", es: "SALTA ↑")
                : L10n.pick(zh: "下砸弹跳", ja: "急降下で跳ぶ", ko: "급강하 반동", en: "DIVE ↓", fr: "PLONGE ↓", es: "BAJA ↓")
            label(approach, cue, entry.midX, floor + 32, mint)
            label(sign, "$14", deck.midX, top + 10, gold)
        case .gallery:
            let cue = L10n.pick(zh: "长按跳上层", ja: "長押しで上へ", ko: "길게 눌러 점프", en: "HOLD ↑", fr: "MAINTIENS ↑", es: "MANTÉN ↑")
            label(sign, "\(cue) $10", deck.minX + 68, top + 10, gold)
        }
        if kind != .stamp { label(platform, "↗", deck.minX - 10, top + 4, gold) }
    }
}
