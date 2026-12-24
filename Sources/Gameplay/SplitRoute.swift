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
        let dark = UIColor(red: 0.07, green: 0.10, blue: 0.16, alpha: 1)
        let steelDark = UIColor(red: 0.17, green: 0.23, blue: 0.31, alpha: 1)
        let steelMid = UIColor(red: 0.29, green: 0.38, blue: 0.49, alpha: 1)
        let steelLight = UIColor(red: 0.56, green: 0.67, blue: 0.78, alpha: 1)
        let mint = UIColor(red: 0.28, green: 0.96, blue: 0.88, alpha: 1)
        let gold = UIColor(red: 1.0, green: 0.79, blue: 0.23, alpha: 1)
        let amber = UIColor(red: 0.96, green: 0.62, blue: 0.18, alpha: 1)
        let red = UIColor(red: 0.92, green: 0.25, blue: 0.22, alpha: 1)
        let cream = UIColor(red: 0.97, green: 0.93, blue: 0.82, alpha: 1)

        func block(_ parent: SKNode, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                   _ color: UIColor, z: CGFloat = 0) {
            guard w > 0, h > 0 else { return }
            let node = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
            node.anchorPoint = .zero
            node.position = CGPoint(x: x, y: y)
            node.zPosition = z
            parent.addChild(node)
        }

        func strokeSegment(_ parent: SKNode, from a: CGPoint, to b: CGPoint,
                           color: UIColor, width: CGFloat, z: CGFloat = 0) {
            let path = CGMutablePath()
            path.move(to: a)
            path.addLine(to: b)
            let line = SKShapeNode(path: path)
            line.strokeColor = color
            line.lineWidth = width
            line.lineCap = .butt
            line.zPosition = z
            parent.addChild(line)
        }

        func addColumn(x: CGFloat, bottom: CGFloat, topY: CGFloat, width: CGFloat,
                       body: UIColor, highlight: UIColor, z: CGFloat = 0.45) {
            let h = max(0, topY - bottom)
            guard h > 0 else { return }
            // Grounded bolted footing plate.
            block(platform, x - 3, bottom, width + 6, 4, dark, z: z)
            block(platform, x - 2, bottom + 1, width + 4, 2, steelMid, z: z + 0.01)
            // Column shaft with dark casing, steel body, and specular edge.
            block(platform, x - 1, bottom + 4, width + 2, max(0, h - 4), dark, z: z)
            block(platform, x, bottom + 4, width, max(0, h - 4), body, z: z + 0.01)
            block(platform, x + 1, bottom + 4, 2, max(0, h - 4), highlight, z: z + 0.02)
            // Rivet studs along the column.
            var ry = bottom + 8
            while ry < topY - 4 {
                block(platform, x + width - 3, ry, 2, 2, dark.withAlphaComponent(0.75), z: z + 0.03)
                ry += 10
            }
        }

        func addKneeBrace(columnX: CGFloat, beamBottomY: CGFloat, towardRight: Bool, color: UIColor, z: CGFloat = 0.42) {
            let dir: CGFloat = towardRight ? 1 : -1
            let p0 = CGPoint(x: columnX, y: beamBottomY - 12)
            let p1 = CGPoint(x: columnX + dir * 13, y: beamBottomY)
            strokeSegment(platform, from: p0, to: p1, color: dark, width: 4.5, z: z)
            strokeSegment(platform, from: p0, to: p1, color: color, width: 2.2, z: z + 0.01)
        }

        func addGuardrail(from startX: CGFloat, to endX: CGFloat, baseY: CGFloat,
                          postColor: UIColor, railColor: UIColor, z: CGFloat = 0.35) {
            let span = endX - startX
            guard span > 16 else { return }
            block(platform, startX, baseY + 10, span, 2, dark.withAlphaComponent(0.75), z: z)
            block(platform, startX, baseY + 10.5, span, 1.2, railColor, z: z + 0.01)
            block(platform, startX, baseY + 5, span, 1.2, railColor.withAlphaComponent(0.75), z: z + 0.01)
            var px = startX + 2
            while px <= endX - 2 {
                block(platform, px, baseY, 2, 11, postColor, z: z)
                px += 26
            }
            block(platform, endX - 2, baseY, 2, 11, postColor, z: z)
        }

        let floor = roof.maxY
        let top = deck.maxY
        let isLongSplit = deck.width > 1_000
        let rightColumnX = isLongSplit ? (roof.maxX - 18) : (deck.maxX - 10)

        // Soft contact shadow grounded on the roof surface below.
        if kind != .stamp {
            let shadowEnd = min(deck.maxX, roof.maxX - 4)
            block(platform, deck.minX - 2, floor, max(0, shadowEnd - deck.minX + 4), 3,
                  UIColor.black.withAlphaComponent(0.28), z: 0.02)
        }

        switch kind {
        case .gallery:
            // Architectural backdrop behind lower passage (stays behind CityInterior at z = 0.25).
            block(platform, deck.minX + 8, floor + 2, deck.width - 16, max(0, top - floor - 14),
                  dark.withAlphaComponent(0.62), z: 0.05)
            for x in stride(from: deck.minX + 14, to: deck.maxX - 26, by: 36) {
                block(platform, x, floor + 5, 24, max(0, top - floor - 20),
                      mint.withAlphaComponent(0.14), z: 0.08)
                block(platform, x + 11, floor + 5, 2, max(0, top - floor - 20),
                      dark.withAlphaComponent(0.7), z: 0.09)
            }
            // Grounded steel columns with bolted footing plates and diagonal knee braces.
            let beamBottom = top - 13
            addColumn(x: deck.minX + 2, bottom: floor, topY: beamBottom + 1, width: 8,
                      body: steelDark, highlight: steelLight)
            addColumn(x: rightColumnX, bottom: floor, topY: beamBottom + 1, width: 8,
                      body: steelDark, highlight: steelLight)
            addKneeBrace(columnX: deck.minX + 10, beamBottomY: beamBottom, towardRight: true, color: steelMid)
            addKneeBrace(columnX: rightColumnX, beamBottomY: beamBottom, towardRight: false, color: steelMid)

            // Riveted steel I-beam truss fascia.
            block(platform, deck.minX - 2, beamBottom - 1, deck.width + 4, 14, dark, z: 0.48)
            block(platform, deck.minX, beamBottom, deck.width, 12, steelDark, z: 0.50)
            // Bottom and top steel I-beam flanges.
            block(platform, deck.minX, beamBottom, deck.width, 2.5, steelMid, z: 0.52)
            block(platform, deck.minX, top - 3.5, deck.width, 3.5, steelMid, z: 0.52)
            block(platform, deck.minX, top - 2, deck.width, 2, gold, z: 0.55)
            // Diagonal Warren cross-bracing girders + recessed lit glass mullions.
            let bayWidth: CGFloat = 24
            var bx = deck.minX + 4
            var flip = false
            while bx < deck.maxX - 10 {
                let nextX = min(bx + bayWidth, deck.maxX - 4)
                let a = CGPoint(x: bx, y: flip ? top - 4 : beamBottom + 2.5)
                let b = CGPoint(x: nextX, y: flip ? beamBottom + 2.5 : top - 4)
                // Recessed lit glass pane inside the truss bay.
                block(platform, bx + 3, beamBottom + 3, max(0, nextX - bx - 6), 5.5,
                      mint.withAlphaComponent(0.24), z: 0.51)
                strokeSegment(platform, from: a, to: b, color: steelLight.withAlphaComponent(0.85), width: 1.8, z: 0.53)
                block(platform, bx - 1, beamBottom + 2.5, 2, 6.5, dark, z: 0.54)
                block(platform, bx - 0.5, top - 3, 1.5, 1.5, steelLight, z: 0.56)
                bx = nextX
                flip.toggle()
            }
            addGuardrail(from: deck.minX + 2, to: deck.maxX - 2, baseY: top,
                         postColor: steelDark, railColor: steelLight.withAlphaComponent(0.85))

        case .canopy:
            // Rooftop pergola / terrace awning with timber-steel frame and striped sloped roof.
            let headerY = top - 12
            let timberDark = UIColor(red: 0.30, green: 0.19, blue: 0.13, alpha: 1)
            let timberLight = UIColor(red: 0.56, green: 0.38, blue: 0.25, alpha: 1)
            let awningMain = UIColor(red: 0.84, green: 0.28, blue: 0.22, alpha: 1)
            let awningShade = UIColor(red: 0.56, green: 0.15, blue: 0.13, alpha: 1)

            addColumn(x: deck.minX + 2, bottom: floor, topY: headerY + 1, width: 7,
                      body: timberDark, highlight: timberLight)
            addColumn(x: rightColumnX, bottom: floor, topY: headerY + 1, width: 7,
                      body: timberDark, highlight: timberLight)
            addKneeBrace(columnX: deck.minX + 9, beamBottomY: headerY, towardRight: true, color: timberLight)
            addKneeBrace(columnX: rightColumnX, beamBottomY: headerY, towardRight: false, color: timberLight)

            // Bolted structural header beam.
            block(platform, deck.minX - 2, headerY - 1, deck.width + 4, 7, dark, z: 0.48)
            block(platform, deck.minX, headerY, deck.width, 5, timberDark, z: 0.50)
            block(platform, deck.minX, headerY + 3.5, deck.width, 1.5, timberLight, z: 0.51)

            // Scalloped eaves valance hanging cleanly below the header.
            var sx = deck.minX
            var altScallop = false
            while sx < deck.maxX - 2 {
                let sw = min(14, deck.maxX - sx)
                let drop: CGFloat = altScallop ? 4 : 5
                block(platform, sx, headerY - drop, sw, drop, dark, z: 0.46)
                block(platform, sx + 1, headerY - drop + 1, max(0, sw - 2), drop - 1,
                      altScallop ? cream : awningShade, z: 0.47)
                sx += sw
                altScallop.toggle()
            }

            // Striped pitched terrace canopy deck.
            let awningPath = CGMutablePath()
            awningPath.move(to: CGPoint(x: deck.minX - 4, y: headerY + 5))
            awningPath.addLine(to: CGPoint(x: deck.minX + 3, y: top))
            awningPath.addLine(to: CGPoint(x: deck.maxX - 3, y: top))
            awningPath.addLine(to: CGPoint(x: deck.maxX + 4, y: headerY + 5))
            awningPath.closeSubpath()
            let awningBody = SKShapeNode(path: awningPath)
            awningBody.fillColor = awningMain
            awningBody.strokeColor = dark
            awningBody.lineWidth = 1.5
            awningBody.zPosition = 0.52
            platform.addChild(awningBody)

            // Crisp alternating awning tiles/stripes across the canopy deck.
            var tx = deck.minX + 6
            var stripeIndex = 0
            while tx < deck.maxX - 10 {
                let sw = min(12, deck.maxX - tx - 4)
                if stripeIndex.isMultiple(of: 2) {
                    block(platform, tx, headerY + 5.5, sw, top - headerY - 6.5, cream, z: 0.53)
                } else {
                    block(platform, tx, headerY + 5.5, sw, 2, awningShade, z: 0.53)
                }
                tx += 14
                stripeIndex += 1
            }
            // Crisp walkable ridge trim.
            block(platform, deck.minX + 2, top - 2, deck.width - 4, 2, gold, z: 0.55)
            addGuardrail(from: deck.minX + 6, to: deck.maxX - 6, baseY: top,
                         postColor: timberDark, railColor: cream.withAlphaComponent(0.75))

        case .vent:
            // Industrial HVAC sheet-metal duct bridge with louvers, fan grilles, and subtle steam.
            let ductBottom = top - 15
            let metalBody = UIColor(red: 0.39, green: 0.47, blue: 0.55, alpha: 1)
            let metalBright = UIColor(red: 0.64, green: 0.74, blue: 0.82, alpha: 1)
            let louverDark = UIColor(red: 0.11, green: 0.16, blue: 0.22, alpha: 1)

            addColumn(x: deck.minX + 3, bottom: floor, topY: ductBottom + 1, width: 7,
                      body: steelDark, highlight: metalBright)
            addColumn(x: rightColumnX, bottom: floor, topY: ductBottom + 1, width: 7,
                      body: steelDark, highlight: metalBright)
            addKneeBrace(columnX: deck.minX + 10, beamBottomY: ductBottom, towardRight: true, color: metalBody)
            addKneeBrace(columnX: rightColumnX, beamBottomY: ductBottom, towardRight: false, color: metalBody)

            // Main sheet-metal HVAC duct casing.
            block(platform, deck.minX - 2, ductBottom - 1, deck.width + 4, 16, dark, z: 0.48)
            block(platform, deck.minX, ductBottom, deck.width, 14, metalBody, z: 0.50)
            block(platform, deck.minX, ductBottom, deck.width, 2.5, steelDark, z: 0.51)
            block(platform, deck.minX, top - 3, deck.width, 3, metalBright, z: 0.52)
            // Walkable grated top lip with crisp mint safety edge.
            block(platform, deck.minX, top - 2, deck.width, 2, mint, z: 0.55)

            // Flanged sheet-metal segments, recessed louvers, and rotary exhaust fan grilles.
            let segWidth: CGFloat = 44
            var segX = deck.minX + 4
            var segIndex = 0
            while segX < deck.maxX - 18 {
                let w = min(segWidth, deck.maxX - segX - 4)
                // Raised bolted flange rib between duct segments.
                block(platform, segX - 2, ductBottom - 1.5, 4, 16, dark, z: 0.53)
                block(platform, segX - 1, ductBottom - 0.5, 2, 14, metalBright, z: 0.54)
                if w >= 28 {
                    if segIndex.isMultiple(of: 2) {
                        // Recessed horizontal louver grille.
                        let lx = segX + 6
                        let lw = w - 12
                        block(platform, lx, ductBottom + 3, lw, 8, louverDark, z: 0.52)
                        for row in 0..<3 {
                            block(platform, lx + 1.5, ductBottom + 4 + CGFloat(row) * 2.5, lw - 3, 1,
                                  steelLight.withAlphaComponent(0.75), z: 0.53)
                        }
                    } else {
                        // Circular rotary exhaust fan grille.
                        let cx = segX + w * 0.5
                        let cy = ductBottom + 7
                        let housing = SKShapeNode(circleOfRadius: 4.8)
                        housing.fillColor = louverDark
                        housing.strokeColor = metalBright
                        housing.lineWidth = 1.2
                        housing.position = CGPoint(x: cx, y: cy)
                        housing.zPosition = 0.53
                        platform.addChild(housing)
                        strokeSegment(platform, from: CGPoint(x: cx - 3.5, y: cy), to: CGPoint(x: cx + 3.5, y: cy),
                                      color: steelLight, width: 1.1, z: 0.54)
                        strokeSegment(platform, from: CGPoint(x: cx, y: cy - 3.5), to: CGPoint(x: cx, y: cy + 3.5),
                                      color: steelLight, width: 1.1, z: 0.54)
                    }
                }
                segX += segWidth
                segIndex += 1
            }

            // Subtle rising steam wisps above exhaust ports (never drops below alpha 0.14 for VanishingElementTests).
            for frac: CGFloat in [0.24, 0.52, 0.78] {
                let sx = deck.minX + deck.width * frac
                let wisp = SKShapeNode(circleOfRadius: 3.5)
                wisp.fillColor = UIColor(red: 0.85, green: 0.98, blue: 0.97, alpha: 1)
                wisp.strokeColor = .clear
                wisp.alpha = 0.22
                wisp.position = CGPoint(x: sx, y: top + 5)
                wisp.zPosition = 0.30
                platform.addChild(wisp)
                if !MotionEffectsPolicy.prefersReducedMotion {
                    let drift = SKAction.sequence([
                        .group([
                            .moveBy(x: 4, y: 7, duration: 1.1),
                            .fadeAlpha(to: 0.38, duration: 0.55)
                        ]),
                        .group([
                            .moveBy(x: -4, y: -7, duration: 0.01),
                            .fadeAlpha(to: 0.16, duration: 0.01)
                        ])
                    ])
                    wisp.run(.repeatForever(drift))
                }
            }

        case .skylight:
            // Aluminum-framed rooftop skylight / greenhouse deck with gleaming breakable glass panel.
            let frameBottom = top - 12
            let alumDark = UIColor(red: 0.24, green: 0.32, blue: 0.40, alpha: 1)
            let alumLight = UIColor(red: 0.72, green: 0.82, blue: 0.89, alpha: 1)

            addColumn(x: deck.minX + 2, bottom: floor, topY: frameBottom + 1, width: 8,
                      body: alumDark, highlight: alumLight)
            addColumn(x: rightColumnX, bottom: floor, topY: frameBottom + 1, width: 8,
                      body: alumDark, highlight: alumLight)
            addKneeBrace(columnX: deck.minX + 10, beamBottomY: frameBottom, towardRight: true, color: alumLight)
            addKneeBrace(columnX: rightColumnX, beamBottomY: frameBottom, towardRight: false, color: alumLight)

            // Solid aluminum deck segments flanking the skylight cutout.
            let leftSpan = max(0, panel.minX - deck.minX)
            let rightStart = panel.maxX
            let rightSpan = max(0, deck.maxX - rightStart)
            for (sx, sw) in [(deck.minX, leftSpan), (rightStart, rightSpan)] where sw > 0 {
                block(platform, sx - 1, frameBottom - 1, sw + 2, 13, dark, z: 0.48)
                block(platform, sx, frameBottom, sw, 11, alumDark, z: 0.50)
                block(platform, sx, top - 3, sw, 3, alumLight, z: 0.52)
                block(platform, sx, top - 1.5, sw, 1.5, gold, z: 0.54)
                // Aluminum frame mullions along solid flank.
                var mx = sx + 12
                while mx < sx + sw - 6 {
                    block(platform, mx, frameBottom + 2, 2, 7, alumLight.withAlphaComponent(0.55), z: 0.51)
                    mx += 20
                }
            }
            // Side aluminum sill brackets framing the skylight opening.
            block(platform, panel.minX - 3, frameBottom, 3, 12, alumLight, z: 0.55)
            block(platform, panel.maxX, frameBottom, 3, 12, alumLight, z: 0.55)
            addGuardrail(from: deck.minX + 2, to: max(deck.minX + 2, panel.minX - 6), baseY: top,
                         postColor: alumDark, railColor: alumLight.withAlphaComponent(0.85))
            addGuardrail(from: min(deck.maxX - 2, panel.maxX + 6), to: deck.maxX - 2, baseY: top,
                         postColor: alumDark, railColor: alumLight.withAlphaComponent(0.85))

            // Gleaming beveled glass panel inside `glass` (hidden cleanly on shatter).
            block(glass, panel.minX - 1, panel.minY - 2, panel.width + 2, panel.height + 3, dark, z: 0.50)
            block(glass, panel.minX, panel.minY - 1, panel.width, panel.height + 1,
                  UIColor(red: 0.18, green: 0.68, blue: 0.74, alpha: 0.92), z: 0.52)
            block(glass, panel.minX + 1, panel.minY + 1, panel.width - 2, panel.height - 1,
                  mint.withAlphaComponent(0.85), z: 0.54)
            // Bright beveled top glass edge.
            block(glass, panel.minX, panel.maxY - 1.5, panel.width, 1.8, .white, z: 0.58)
            // Aluminum skylight mullions and diagonal specular glints.
            let paneCount = 4
            let paneW = panel.width / CGFloat(paneCount)
            for i in 0..<paneCount {
                let px = panel.minX + CGFloat(i) * paneW
                if i > 0 {
                    block(glass, px - 1, panel.minY - 1, 2, panel.height + 1, alumLight, z: 0.57)
                }
                strokeSegment(glass, from: CGPoint(x: px + 4, y: panel.minY),
                              to: CGPoint(x: px + 11, y: panel.maxY - 1),
                              color: UIColor.white.withAlphaComponent(0.75), width: 1.8, z: 0.56)
            }

        case .wall:
            // Reinforced concrete & steel parapet catwalk with hazard-framed breakable barrier.
            let slabBottom = top - 12
            let concreteDark = UIColor(red: 0.30, green: 0.33, blue: 0.37, alpha: 1)
            let concreteMid = UIColor(red: 0.48, green: 0.51, blue: 0.55, alpha: 1)
            let concreteLight = UIColor(red: 0.70, green: 0.73, blue: 0.76, alpha: 1)

            addColumn(x: deck.minX + 2, bottom: floor, topY: slabBottom + 1, width: 9,
                      body: concreteDark, highlight: concreteLight)
            addColumn(x: rightColumnX, bottom: floor, topY: slabBottom + 1, width: 9,
                      body: concreteDark, highlight: concreteLight)
            addKneeBrace(columnX: deck.minX + 11, beamBottomY: slabBottom, towardRight: true, color: steelMid)
            addKneeBrace(columnX: rightColumnX, beamBottomY: slabBottom, towardRight: false, color: steelMid)

            // Concrete slab deck with expansion seams and steel flashing.
            block(platform, deck.minX - 2, slabBottom - 1, deck.width + 4, 13, dark, z: 0.48)
            block(platform, deck.minX, slabBottom, deck.width, 11, concreteMid, z: 0.50)
            block(platform, deck.minX, slabBottom, deck.width, 3, concreteDark, z: 0.51)
            block(platform, deck.minX, top - 3, deck.width, 3, concreteLight, z: 0.52)
            block(platform, deck.minX, top - 1.5, deck.width, 1.5, gold, z: 0.54)
            var jx = deck.minX + 28
            while jx < deck.maxX - 10 {
                block(platform, jx, slabBottom + 1, 1.5, 9, concreteDark, z: 0.52)
                jx += 32
            }
            addGuardrail(from: deck.minX + 2, to: max(deck.minX + 2, panel.minX - 12), baseY: top,
                         postColor: concreteDark, railColor: concreteLight.withAlphaComponent(0.85))
            addGuardrail(from: min(deck.maxX - 2, panel.maxX + 12), to: deck.maxX - 2, baseY: top,
                         postColor: concreteDark, railColor: concreteLight.withAlphaComponent(0.85))

            // Hazard-framed breakable barrier panel inside `glass` (hidden cleanly on smash).
            // Steel U-channel side tracks bolted to the deck.
            block(glass, panel.minX - 2, top, 3, panel.height + 2, dark, z: 0.52)
            block(glass, panel.maxX - 1, top, 3, panel.height + 2, dark, z: 0.52)
            block(glass, panel.minX - 1, top, 2, panel.height + 1, steelLight, z: 0.53)
            block(glass, panel.maxX - 1, top, 2, panel.height + 1, steelLight, z: 0.53)
            // Barrier body + crisp alternating amber/red hazard diagonal bands.
            block(glass, panel.minX, top, panel.width, panel.height, dark, z: 0.54)
            block(glass, panel.minX + 1.5, top + 1, panel.width - 3, panel.height - 2, red, z: 0.55)
            for i in 0..<5 {
                let sy = top + 3 + CGFloat(i) * 7.5
                strokeSegment(glass, from: CGPoint(x: panel.minX + 2, y: sy),
                              to: CGPoint(x: panel.maxX - 2, y: min(top + panel.height - 2, sy + 5)),
                              color: amber, width: 3.0, z: 0.56)
            }
            // Top steel cap + bright specular highlight edge on the impact side.
            block(glass, panel.minX - 2, top + panel.height, panel.width + 4, 3, dark, z: 0.57)
            block(glass, panel.minX - 1, top + panel.height + 1, panel.width + 2, 1.5, gold, z: 0.58)
            block(glass, panel.minX + 1.5, top + 2, 2, panel.height - 4,
                  UIColor.white.withAlphaComponent(0.82), z: 0.58)

        case .stamp:
            // Heavy industrial press gantry deck.
            platform.alpha = 0.35
            let gantryBottom = top - 11
            block(platform, deck.minX - 2, gantryBottom - 1, deck.width + 4, 12, dark, z: 0.48)
            block(platform, deck.minX, gantryBottom, deck.width, 10, steelDark, z: 0.50)
            block(platform, deck.minX, gantryBottom, deck.width, 2, steelMid, z: 0.51)
            block(platform, deck.minX, top - 2.5, deck.width, 2.5, gold, z: 0.54)
            var gx = deck.minX + 6
            while gx < deck.maxX - 12 {
                let nextX = min(gx + 20, deck.maxX - 4)
                strokeSegment(platform, from: CGPoint(x: gx, y: gantryBottom + 2),
                              to: CGPoint(x: nextX, y: top - 2.5),
                              color: steelMid, width: 1.6, z: 0.52)
                block(platform, gx, top - 6, 2, 2, amber, z: 0.53)
                gx = nextX
            }
            // Bolted industrial caution landing frame on the roof below the press.
            block(approach, roof.midX - 58, floor - 3, 116, 5, dark, z: 0.2)
            block(approach, roof.midX - 56, floor - 2, 112, 3, red, z: 0.22)
            for sx in stride(from: roof.midX - 50, through: roof.midX + 46, by: 16) {
                block(approach, sx, floor - 2, 6, 3, gold, z: 0.24)
            }
            for x in [roof.midX - 36, roof.midX, roof.midX + 36] {
                let chev = CGMutablePath()
                chev.move(to: CGPoint(x: x - 7, y: floor + 14))
                chev.addLine(to: CGPoint(x: x, y: floor + 8))
                chev.addLine(to: CGPoint(x: x + 7, y: floor + 14))
                let outline = SKShapeNode(path: chev)
                outline.strokeColor = dark
                outline.lineWidth = 4
                outline.lineCap = .round
                outline.zPosition = 0.23
                approach.addChild(outline)
                let fill = SKShapeNode(path: chev)
                fill.strokeColor = red
                fill.lineWidth = 2
                fill.lineCap = .round
                fill.zPosition = 0.24
                approach.addChild(fill)
            }
            StampInkVisualBuilder.addTrails(to: sign, x: deck.minX - 4, upperY: top + 14, lowerY: floor + 13)
        }

        if kind != .stamp {
            // Proper bolted jump-ramp curb / spring launch plate integrated into the roof edge.
            let accent = kind == .canopy ? red : (kind == .vent ? mint : gold)
            let plateY = floor - 6
            // Recessed steel base plate embedded cleanly into the roof surface.
            block(approach, entry.minX - 3, plateY, entry.width + 6, 7, dark, z: 0.15)
            block(approach, entry.minX - 1, plateY + 1, entry.width + 2, 4.5, steelDark, z: 0.17)
            // Corner anchor bolts on the mounting plate.
            for bx in [entry.minX + 2, entry.maxX - 4] {
                block(approach, bx, plateY + 2, 2.5, 2.5, steelLight, z: 0.20)
            }
            // Angled beveled launch ramp rising gently toward the elevated deck.
            let rampPath = CGMutablePath()
            rampPath.move(to: CGPoint(x: entry.minX, y: floor))
            rampPath.addLine(to: CGPoint(x: entry.maxX, y: floor))
            rampPath.addLine(to: CGPoint(x: entry.maxX, y: floor + 5))
            rampPath.addLine(to: CGPoint(x: entry.minX + 6, y: floor + 2.5))
            rampPath.closeSubpath()
            let ramp = SKShapeNode(path: rampPath)
            ramp.fillColor = accent
            ramp.strokeColor = dark
            ramp.lineWidth = 1.4
            ramp.zPosition = 0.22
            approach.addChild(ramp)

            // Specular highlight along the sloped launch lip + crisp grip ribs.
            strokeSegment(approach, from: CGPoint(x: entry.minX + 7, y: floor + 2.5),
                          to: CGPoint(x: entry.maxX - 1, y: floor + 4.8),
                          color: UIColor.white.withAlphaComponent(0.85), width: 1.2, z: 0.24)
            var rx = entry.minX + 14
            while rx < entry.maxX - 8 {
                let t = (rx - entry.minX) / max(1, entry.width)
                let ribH = 1.5 + t * 2.5
                block(approach, rx, floor + 0.5, 2, ribH, dark.withAlphaComponent(0.55), z: 0.23)
                rx += 12
            }
            // Kind-specific architectural launch cue (coiled spring base for canopy, louver arrows for vent).
            if kind == .canopy {
                for sx in stride(from: entry.minX + 10, to: entry.maxX - 8, by: 16) {
                    block(approach, sx, floor - 2, 6, 2, cream, z: 0.21)
                }
            } else if kind == .vent {
                for vx in stride(from: entry.minX + 16, to: entry.maxX - 12, by: 22) {
                    let upPath = CGMutablePath()
                    upPath.move(to: CGPoint(x: vx - 4, y: floor + 7))
                    upPath.addLine(to: CGPoint(x: vx, y: floor + 11))
                    upPath.addLine(to: CGPoint(x: vx + 4, y: floor + 7))
                    let cue = SKShapeNode(path: upPath)
                    cue.strokeColor = mint.withAlphaComponent(0.75)
                    cue.lineWidth = 1.6
                    cue.lineCap = .round
                    cue.zPosition = 0.24
                    approach.addChild(cue)
                }
            }

            func icon(_ parent: SKNode, _ texture: SKTexture, _ x: CGFloat, _ y: CGFloat,
                      angle: CGFloat = 0, scale: CGFloat = 2) {
                let sprite = SKSpriteNode(texture: texture)
                sprite.position = CGPoint(x: x, y: y)
                sprite.zRotation = angle
                sprite.setScale(scale)
                parent.addChild(sprite)
            }
            takeoff.isHidden = true
            approach.addChild(takeoff)
            if kind == .wall || kind == .skylight {
                // The breakable panel is the hazard; its own lit edge is the warning.
            } else if perks == nil {
                let token = glyph(["..##..", ".####.", "######", "######", ".####.", "..##.."], color: gold)
                for i in -1...1 { icon(sign, token, deck.midX + CGFloat(i * 20), top + 14) }
            }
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
