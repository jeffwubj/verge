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
    /// Endless stamp fork: the seeded open/close cycle that starts once the first press lifts.
    private(set) var stampCycle: StampCycle?
    /// True once the first press has fully lifted and the cycle owns the stamp.
    private(set) var stampCycleStarted = false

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
        let officeExit = id == 1 && kind == .gallery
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
        guard !flying, speed > 0, lead > visibleLead, !isOpen, !stampCycleStarted,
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
        return descent * descent
    }

    /// Arms the cycle from the run seed and this roof's sequence id, so a replayed run
    /// stamps in the same rhythm without touching the layout RNG.
    @MainActor
    func beginStampCycle(seed: UInt64, meters: Int) {
        guard kind == .stamp, !stampCycleStarted else { return }
        stampCycleStarted = true
        stampCycle = StampCycle(seed: seed, routeID: id, meters: meters, roofWidth: roof.width)
        syncStampCycle()
    }

    /// Advances the armed cycle. Returns true on the frame the stamp finishes lifting again.
    @MainActor
    @discardableResult
    func advanceStampCycle(dt: TimeInterval) -> Bool {
        guard stampCycleStarted, var cycle = stampCycle else { return false }
        let reopened = cycle.advance(dt: dt)
        stampCycle = cycle
        syncStampCycle()
        return reopened
    }

    @MainActor
    private func syncStampCycle() {
        guard let cycle = stampCycle else { return }
        lift = cycle.lift
        platform.alpha = 0.35 + lift * 0.65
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
            func icon(_ parent: SKNode, _ texture: SKTexture, _ x: CGFloat, _ y: CGFloat,
                      angle: CGFloat = 0, scale: CGFloat = 2) {
                let sprite = SKSpriteNode(texture: texture)
                sprite.position = CGPoint(x: x, y: y)
                sprite.zRotation = angle
                sprite.setScale(scale)
                parent.addChild(sprite)
            }
            // No floating hands, arrows, hold ticks or dotted jump arcs: the painted launch pad and
            // the deck itself show the route. Only the reward sign keeps its small marker.
            takeoff.isHidden = true
            approach.addChild(takeoff)
            if kind == .wall || kind == .skylight {
                // The breakable panel is the hazard; its own lit edge is the warning.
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

/// Open/close rhythm of an endless REJECT stamp after its first press lifts.
///
/// Both lanes pass the stamp only while the press is fully raised: the lower roof runs under the
/// raised face, and the upper catwalk exists only while `lift == 1`. While the face is down or
/// moving, the catwalk is gone and the face blocks the roof; a runner caught under it is crushed
/// exactly as by the first press.
///
/// Every close is telegraphed by `warningDuration` of blinking lamps and hatch marks before the
/// face moves. The rhythm is planned from the run seed and the roof id, against a reference pace
/// for that distance, so a replayed run stamps alike. The plan always leaves the runner, at that
/// pace, room to cross the face during a single open window.
@MainActor
struct StampCycle: Equatable {
    /// Half-width of the lethal face, matching `LevelBuilder.stampCrushHalfWidth`.
    static let crushHalfWidth: CGFloat = 56
    /// Seconds between the face starting to drop and the crush turning live.
    static let closingDuration: TimeInterval = 0.16
    /// Seconds for the face to rise again.
    static let openingDuration: TimeInterval = 0.20
    /// Slack for the longest simulation step plus one rendered frame.
    static let stepSlack: TimeInterval = 0.08
    /// Shortest landed hold that still reads as a closed stamp.
    static let minimumHold: TimeInterval = 0.22

    let openDuration: TimeInterval
    let warningDuration: TimeInterval
    let closedHold: TimeInterval
    /// Pace the rhythm was planned for.
    let referenceSpeed: CGFloat
    private(set) var phase: Phase = .open
    private(set) var phaseTime: TimeInterval = 0

    enum Phase: Equatable { case open, warning, closing, closed, opening }

    /// Reference pace of a normal endless run at `meters`: the opening pace, rising to the
    /// endless cap. The live runner can be faster or slower; the plan keeps a wide margin.
    static func referenceSpeed(meters: Int) -> CGFloat {
        let t = min(1, max(0, CGFloat(meters) / 3_000))
        return 260 + 430 * t
    }

    init(seed: UInt64, routeID: Int, meters: Int, roofWidth: CGFloat) {
        var rng = SeededRNG(seed: seed ^ (UInt64(truncatingIfNeeded: routeID) &* 0x9E37_79B9) ^ 0x5A3C_1E55)
        // Early roofs stay forgiving; from 600 m the rhythm tightens until 3 km.
        let t = min(1.0, max(0.0, Double(meters - 600) / 2_400))
        func lerp(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        let speed = Self.referenceSpeed(meters: meters)
        referenceSpeed = speed
        warningDuration = lerp(0.64, 0.46)
        let hold = lerp(0.42, 0.66) * rng.double(in: 0.92...1.08)
        closedHold = max(Self.minimumHold, hold)
        // Crossing budget: from the moment the face lifts, the reference runner must reach the
        // face, clear it and leave the catwalk before the warning starts.
        let half = GameConfig.playerWidth / 2
        let anchorLead = roofWidth / 2
        let cross = TimeInterval((anchorLead + Self.crushHalfWidth + half + 124 + half) / speed)
        let needed = Self.openingDuration + cross + Self.stepSlack
        openDuration = max(lerp(1.50, 0.90), needed) * rng.double(in: 1.0...1.10)
    }

    /// 0 landed, 1 fully raised.
    var lift: CGFloat {
        switch phase {
        case .open, .warning: return 1
        case .closing: return CGFloat(1 - min(1, phaseTime / Self.closingDuration))
        case .closed: return 0
        case .opening: return CGFloat(min(1, phaseTime / Self.openingDuration))
        }
    }

    var isOpen: Bool { phase == .open || phase == .warning }

    /// Blinking telegraph, 0...1. Steady at its peak under Reduce Motion.
    var warningPulse: CGFloat {
        guard phase == .warning else { return 0 }
        if MotionEffectsPolicy.prefersReducedMotion { return 1 }
        return CGFloat(0.55 + 0.45 * sin(phaseTime * 2 * .pi * 4.5))
    }

    /// Seconds from the face landing until it is fully raised again.
    var closedSpan: TimeInterval { closedHold + Self.openingDuration }

    /// Advances one step. Returns true on the frame the face is fully raised again.
    @discardableResult
    mutating func advance(dt: TimeInterval) -> Bool {
        phaseTime += dt
        var reopened = false
        // Phases are short, but a long frame may cross more than one boundary.
        for _ in 0..<4 {
            switch phase {
            case .open where phaseTime >= openDuration:
                enter(.warning, overflow: phaseTime - openDuration)
            case .warning where phaseTime >= warningDuration:
                enter(.closing, overflow: phaseTime - warningDuration)
            case .closing where phaseTime >= Self.closingDuration:
                enter(.closed, overflow: phaseTime - Self.closingDuration)
            case .closed where phaseTime >= closedHold:
                enter(.opening, overflow: phaseTime - closedHold)
            case .opening where phaseTime >= Self.openingDuration:
                enter(.open, overflow: phaseTime - Self.openingDuration)
                reopened = true
            default:
                return reopened
            }
        }
        return reopened
    }

    private mutating func enter(_ next: Phase, overflow: TimeInterval) {
        phase = next
        phaseTime = max(0, overflow)
    }

    /// Seconds a runner at `speed` needs, once the face lifts, to clear it on the lower roof.
    static func lowerLaneClearTime(roofWidth: CGFloat, speed: CGFloat) -> TimeInterval {
        TimeInterval((roofWidth / 2 + crushHalfWidth + GameConfig.playerWidth / 2) / max(speed, 1))
    }
}

/// Lamps and hatch marks that blink before the stamp drops, so the warning never relies on color.
@MainActor
enum StampWarningVisuals {
    static let nodeName = "stamp.warning"

    static func make(anchorX: CGFloat, roofY: CGFloat) -> SKNode {
        let root = SKNode()
        root.name = nodeName
        root.zPosition = 13
        root.isHidden = true
        let lamp = UIColor(red: 1, green: 0.86, blue: 0.25, alpha: 1)
        for side: CGFloat in [-1, 1] {
            let housing = SKSpriteNode(color: UIColor(white: 0.06, alpha: 0.92), size: CGSize(width: 16, height: 16))
            housing.position = CGPoint(x: anchorX + side * 74, y: roofY + 64)
            root.addChild(housing)
            let bulb = SKShapeNode(circleOfRadius: 5)
            bulb.name = "stamp.warning.lamp"
            bulb.fillColor = lamp
            bulb.strokeColor = .white
            bulb.lineWidth = 1.5
            bulb.position = housing.position
            root.addChild(bulb)
        }
        // Down chevrons over the face's landing zone: the press is about to come down.
        for i in 0..<3 {
            let path = CGMutablePath()
            let y = roofY + 50 - CGFloat(i * 9)
            path.move(to: CGPoint(x: anchorX - 10, y: y + 5))
            path.addLine(to: CGPoint(x: anchorX, y: y))
            path.addLine(to: CGPoint(x: anchorX + 10, y: y + 5))
            let chevron = SKShapeNode(path: path)
            chevron.name = "stamp.warning.chevron"
            chevron.strokeColor = lamp
            chevron.lineWidth = 3
            chevron.lineCap = .square
            root.addChild(chevron)
        }
        return root
    }

    static func update(_ node: SKNode, cycle: StampCycle?) {
        guard let cycle, cycle.phase == .warning || cycle.phase == .closing else {
            node.isHidden = true
            return
        }
        node.isHidden = false
        let pulse = cycle.phase == .closing ? 1 : cycle.warningPulse
        for child in node.children {
            child.alpha = child.name == "stamp.warning.chevron" ? 0.35 + 0.65 * pulse : 0.25 + 0.75 * pulse
        }
    }
}
