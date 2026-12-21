import SpriteKit

/// Optional scenery only. No physics bodies, terrain edits or draws from the level generator.
@MainActor
final class CityEncounter {
    enum Kind: String, CaseIterable {
        case tunnel, courier

        func weight(city: GameCity, theme: GameTheme, recent: Kind?) -> Int {
            var weight = 4
            switch self {
            case .tunnel:
                if [.london, .tokyo, .beijing, .bangkok].contains(city) { weight += 3 }
                if theme == .rain || theme == .night { weight += 4 }
            case .courier:
                if [.sanFrancisco, .shanghai, .newYork, .losAngeles, .barcelona].contains(city) { weight += 3 }
                if theme == .sunny || theme == .day || theme == .snow { weight += 4 }
            }
            if recent == self { return max(1, weight / 4) }
            return weight
        }

        var cue: LocalizedText {
            switch self {
            case .tunnel:
                return LocalizedText(zh: "↓ 滑铲穿隧道", ja: "↓ トンネルでスライド", ko: "↓ 터널 슬라이드",
                                     en: "↓ SLIDE · TUNNEL", fr: "↓ GLISSE · TUNNEL", es: "↓ DESLIZA · TÚNEL")
            case .courier:
                return LocalizedText(zh: "→ 冲刺送件", ja: "→ ダッシュで配達", ko: "→ 대시 배달",
                                     en: "→ DASH · DELIVER", fr: "→ FONCE · LIVRE", es: "→ IMPULSO · ENTREGA")
            }
        }
    }

    static let historyKey = "verge.endless.lastCityEncounter"
    private let defaults: UserDefaults
    private var rng = SeededRNG(seed: 0)
    private var recent: Kind?
    private var nextX: CGFloat = .infinity
    private var root: SKNode?
    // Keep the deck reserved even after flight or culling dismisses the artwork.
    private(set) var reservedCrane: Int?
    private(set) var index: Int?
    private(set) var kind: Kind?
    private var seen = false
    private var paid = false

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func reset(seed: UInt64, mode: RunMode, startX: CGFloat) {
        clear()
        guard mode == .endless else { return }
        rng = SeededRNG(seed: seed ^ 0x4349_5459_4741_5445)
        nextX = startX + 4_000
        if let raw = defaults.string(forKey: Self.historyKey), let last = Kind(rawValue: raw) {
            recent = last
        }
    }

    func clear() {
        dismiss()
        reservedCrane = nil
        nextX = .infinity
        recent = nil
    }

    func dismiss() {
        root?.removeFromParent()
        root = nil
        index = nil
        kind = nil
        seen = false
        paid = false
    }

    /// Called after canopy and flock planning. Only ordinary roofs need a successor for both planners.
    func update(chunks: [SequenceChunk], runner: PlayerController, previous: CGRect,
                city: GameCity, theme: GameTheme, camera: ClosedRange<CGFloat>, nextBossX: CGFloat,
                suspended: Bool, reserved: (Int) -> Bool) -> Int? {
        guard nextX.isFinite else { return nil }
        if let reservedCrane, !chunks.contains(where: { $0.index == reservedCrane }) {
            self.reservedCrane = nil
        }
        if suspended || runner.isDead || runner.isFlying {
            dismiss()
            return nil
        }
        if let root, let index, let kind {
            let point = root.position
            guard point.x + 84 >= camera.lowerBound, chunks.contains(where: { $0.index == index }),
                  !reserved(index) else { dismiss(); return nil }
            if !seen && point.x - 84 <= camera.upperBound {
                seen = true
                recent = kind
                defaults.set(kind.rawValue, forKey: Self.historyKey)
            }
            let zone = CGRect(x: point.x - 48, y: point.y, width: 96, height: 32)
            guard !paid, seen, PickupContact.intersects(zone, from: previous, to: runner.hitbox) else { return nil }
            switch kind {
            case .tunnel: guard runner.isSliding && runner.isOnFloor else { return nil }
            case .courier: guard runner.isDashing else { return nil }
            }
            paid = true
            root.childNode(withName: "prize")?.removeFromParent()
            (root.childNode(withName: "cue") as? SKLabelNode)?.text = "✓"
            return kind == .tunnel ? 45 : 75
        }

        guard runner.distanceMeters >= 400, camera.upperBound + 460 >= nextX,
              runner.velocity.x <= 480 else { return nil }
        for chunk in chunks {
            let frame = chunk.frame
            guard frame.minX >= nextX,
                  frame.width >= 320, chunk.type == .crane || chunk.type == .billboard ||
                    (chunk.type == .roof && chunk.index != chunks.last?.index),
                  chunk.splitRoute == nil, chunk.solidRects.count == 1,
                  let slab = chunk.solidRects.first, abs(slab.maxY - frame.maxY) < 0.5,
                  slab.minX <= frame.minX, slab.maxX >= frame.maxX,
                  chunk.obstacles.isEmpty, !reserved(chunk.index),
                  frame.maxX + 600 < nextBossX,
                  !chunks.contains(where: { $0.type == .boss && $0.frame.maxX + 600 > frame.minX && $0.frame.minX < frame.maxX + 600 })
            else { continue }
            let trainStart = runner.startX + CGFloat(LastTrainEvent.lowerBound * 10)
            let trainEnd = runner.startX + CGFloat(LastTrainEvent.upperBound * 10)
            guard frame.maxX < trainStart || frame.minX > trainEnd else { continue }
            // Wide recovery roofs usually have a salary pickup in the middle.
            // Keep that lane clear and allow a full landing and takeoff on either side.
            let positions = [frame.midX, frame.minX + 160, frame.maxX - 160]
            guard let x = positions.first(where: { x in
                x - 84 > camera.upperBound && x - runner.position.x >= runner.velocity.x * 0.65 &&
                    chunk.collectibles.allSatisfy { abs($0.worldRect.midX - x) >= 108 }
            }) else { continue }
            if chunk.isCrane {
                // Roll once on generation, before the scene installs the normal rail.
                guard rng.bool(chance: 0.65) else { continue }
                reservedCrane = chunk.index
            }
            let tunnel = Kind.tunnel.weight(city: city, theme: theme, recent: recent)
            let courier = Kind.courier.weight(city: city, theme: theme, recent: recent)
            let choice: Kind = runner.isDashReady && rng.int(in: 0..<(tunnel + courier)) >= tunnel ? .courier : .tunnel
            let node = Self.makeGate(choice)
            node.position = CGPoint(x: x, y: slab.maxY)
            chunk.rootNode.addChild(node)
            root = node
            index = chunk.index
            kind = choice
            nextX = frame.maxX + rng.cgFloat(in: 5_200...8_500)
            break
        }
        return nil
    }

    /// Static silhouettes and symbols stay readable with Reduce Motion and sound off.
    private static func makeGate(_ kind: Kind) -> SKNode {
        let root = SKNode()
        root.name = "cityEncounter.\(kind.rawValue)"
        root.zPosition = GameConfig.playerZ - 4
        let ink = UIColor(white: 0.07, alpha: 0.94)
        let accent: UIColor = kind == .tunnel ? .cyan : .orange
        func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor) {
            let block = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
            block.position = CGPoint(x: x, y: y)
            root.addChild(block)
        }
        for side: CGFloat in [-1, 1] {
            if kind == .tunnel {
                bar(side * 60, 16, 10, 32, ink)
                for step in 0..<5 {
                    bar(side * (60 - CGFloat(step * 5)), 32 + CGFloat(step * 4), 10, 5, accent)
                }
            } else {
                bar(side * 56, 30, 8, 60, ink)
                bar(side * 56, 58, 10, 5, accent)
                for step in 1...5 {
                    let h = CGFloat(42 - step * 5)
                    bar(side * CGFloat(56 - step * 9), h / 2, 2, h, accent)
                }
            }
        }
        bar(0, 2, 96, 4, accent)
        bar(0, 63, 164, 21, ink)
        let cue = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
        cue.name = "cue"
        cue.text = kind.cue.text(for: L10n.language)
        cue.fontSize = 13
        cue.verticalAlignmentMode = .center
        cue.position.y = 63
        cue.setScale(min(1, 154 / max(1, cue.frame.width)))
        root.addChild(cue)
        let prize = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
        prize.name = "prize"
        prize.text = kind == .tunnel ? "↓ $ ↓" : "✉ »"
        prize.fontSize = 18
        prize.position.y = 16
        bar(0, 23, 48, 23, ink)
        prize.zPosition = 1
        cue.zPosition = 1
        root.addChild(prize)
        return root
    }
}
