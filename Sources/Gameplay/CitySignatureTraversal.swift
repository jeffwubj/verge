import SpriteKit

/// One deterministic, optional upper route per city. The original roof remains the safe miss route.
@MainActor
final class CitySignatureTraversal {
    enum Gesture { case jump, slide, dash }
    struct Design {
        let gesture: Gesture
        let rise: CGFloat
        let span: CGFloat
        let launchY: CGFloat
        let boostX: CGFloat
        let glide: TimeInterval
        let color: UIColor
    }
    struct Offer {
        let chunk: Int
        let city: GameCity
        let triggerX: CGFloat
        let roofY: CGFloat
        let deck: CGRect
        let root: SKNode
        var launched = false
        var missed = false
        var chain = 0
    }

    private(set) var offer: Offer?
    private(set) var firstSeenMeters: Int?
    private(set) var launchCount = 0
    private(set) var missCount = 0
    private var nextX: CGFloat = 0
    private var mode: RunMode = .endless
    private var city: GameCity = .beijing
    private var startX: CGFloat = 0

    static func design(_ city: GameCity) -> Design {
        switch city {
        case .newYork: return Design(gesture: .jump, rise: 64, span: 170, launchY: 460, boostX: 20, glide: 0, color: .orange)
        case .losAngeles: return Design(gesture: .slide, rise: 30, span: 220, launchY: 340, boostX: 195, glide: 0, color: .yellow)
        case .sanFrancisco: return Design(gesture: .jump, rise: 46, span: 210, launchY: 385, boostX: 110, glide: 0, color: .cyan)
        case .tokyo: return Design(gesture: .slide, rise: 26, span: 200, launchY: 305, boostX: 165, glide: 0, color: .magenta)
        case .london: return Design(gesture: .jump, rise: 66, span: 260, launchY: 270, boostX: 80, glide: 1.0, color: .cyan)
        case .barcelona: return Design(gesture: .jump, rise: 48, span: 215, launchY: 395, boostX: 55, glide: 0, color: .orange)
        case .beijing: return Design(gesture: .slide, rise: 36, span: 190, launchY: 350, boostX: 85, glide: 0, color: .red)
        case .shanghai: return Design(gesture: .dash, rise: 31, span: 235, launchY: 345, boostX: 155, glide: 0, color: .cyan)
        case .bangkok: return Design(gesture: .jump, rise: 55, span: 230, launchY: 415, boostX: 75, glide: 0, color: .green)
        }
    }

    func reset(city: GameCity, mode: RunMode, startX: CGFloat) {
        clear()
        self.city = city
        self.mode = mode
        self.startX = startX
        nextX = startX + 500
        firstSeenMeters = nil
        launchCount = 0
        missCount = 0
    }

    func clear() {
        offer?.root.removeFromParent()
        offer = nil
        nextX = .infinity
    }

    var reservedIndex: Int? { offer?.chunk }

    /// Plans on a clear, ordinary roof before its entrance enters the camera.
    func sync(chunks: [SequenceChunk], cameraRight: CGFloat, runner: PlayerController,
              nextBossX: CGFloat, reserved: (Int) -> Bool, cameraLeft: CGFloat = -.infinity) {
        if mode == .endless, let offer {
            // Deck posts and the longest ledge reach a few points past the deck's right edge.
            let drawnRight = offer.deck.maxX + 24
            if !chunks.contains(where: { $0.index == offer.chunk }) || drawnRight < cameraLeft {
                // The route art stays on its roof until it has scrolled off the left edge.
                self.offer?.root.removeFromParent()
                self.offer = nil
            }
        }
        guard mode == .endless, !runner.isDead, !runner.isFlying else { return }
        if let offer {
            if firstSeenMeters == nil && offer.triggerX <= cameraRight {
                firstSeenMeters = max(0, Int((offer.triggerX - startX) / 10))
            }
            return
        }
        guard cameraRight + 460 >= nextX else { return }
        for chunk in chunks {
            let frame = chunk.frame
            guard frame.minX >= nextX - 100, frame.minX > cameraRight + 50,
                  frame.width >= 260, [.roof, .billboard, .crane].contains(chunk.type), chunk.splitRoute == nil,
                  chunk.citySetPiece == nil, chunk.slopeSurface == nil, chunk.swimWater == nil, chunk.subwaySection == nil,
                  chunk.solidRects.count == 1,
                  !reserved(chunk.index), frame.maxX + 500 < nextBossX else { continue }
            let d = Self.design(city)
            guard let x = [frame.minX + 50, frame.minX + 90, frame.minX + 130].first(where: { x in
                let span = min(d.span, frame.maxX - x - 68)
                let launch = CGRect(x: x - 35, y: frame.maxY, width: 70, height: 28)
                return span >= (city == .london ? 220 : 110) &&
                    chunk.obstacles.allSatisfy { !$0.rect.intersects(launch) } &&
                    chunk.collectibles.allSatisfy { !$0.worldRect.intersects(launch) }
            }) else { continue }
            let span = min(d.span, frame.maxX - x - 68)
            let deck = CGRect(x: x + 48, y: frame.maxY + d.rise, width: span, height: 4)
            let root = Self.makeArt(city: city, x: x, roofY: frame.maxY, deck: deck, color: d.color)
            chunk.rootNode.addChild(root)
            offer = Offer(chunk: chunk.index, city: city, triggerX: x, roofY: frame.maxY, deck: deck, root: root)
            nextX = frame.maxX + 1_650
            break
        }
    }

    func platforms(nearX x: CGFloat) -> [CGRect] {
        guard let offer, x + 25 >= offer.deck.minX, x - 25 <= offer.deck.maxX else { return [] }
        return [offer.deck]
    }

    /// A gesture in the marked approach changes the actual trajectory. Missing leaves the roof intact.
    func update(runner: PlayerController, input: PlayerInput, cameraRight: CGFloat) -> Bool {
        guard var offer, !runner.isDead else { return false }
        let x = runner.position.x
        let d = Self.design(offer.city)
        if !offer.launched && !offer.missed {
            if x > offer.triggerX + 48 {
                offer.missed = true
                missCount += 1
            } else if x >= offer.triggerX - 36 && x <= offer.triggerX + 40 {
                let gesture: Bool
                switch d.gesture {
                case .jump: gesture = input.jumpJustPressed && !runner.isOnFloor
                case .slide: gesture = input.slideJustPressed && runner.isSliding
                case .dash: gesture = input.dashJustPressed && runner.isDashing
                }
                if gesture && abs(runner.hitbox.minY - offer.roofY) < 34 {
                    runner.launchCityRoute(vertical: d.launchY, horizontalBoost: d.boostX, glide: d.glide)
                    offer.launched = true
                    launchCount += 1
                    self.offer = offer
                    return true
                }
            }
        }
        // Barcelona's close-set balcony ledges bounce on deliberate second taps.
        if offer.city == .barcelona && offer.launched && offer.chain < 2 &&
            x > offer.deck.minX + CGFloat(offer.chain) * 70 && x < offer.deck.maxX &&
            runner.hitbox.minY >= offer.deck.maxY - 12 && runner.hitbox.minY <= offer.deck.maxY + 24 &&
            input.jumpJustPressed && !runner.isDashing {
            runner.launchCityRoute(vertical: 310, horizontalBoost: 45, glide: 0)
            offer.chain += 1
            self.offer = offer
            return true
        }
        self.offer = offer
        return false
    }

    private static func makeArt(city: GameCity, x: CGFloat, roofY: CGFloat, deck: CGRect, color: UIColor) -> SKNode {
        let root = SKNode()
        root.name = "citySignature.\(city.rawValue)"
        root.zPosition = GameConfig.playerZ - 3

        let ink = UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
        let steelDark = UIColor(red: 0.19, green: 0.23, blue: 0.30, alpha: 1)
        let steelMid = UIColor(red: 0.33, green: 0.39, blue: 0.48, alpha: 1)
        let steelLight = UIColor(red: 0.62, green: 0.70, blue: 0.79, alpha: 1)
        let woodDark = UIColor(red: 0.32, green: 0.20, blue: 0.12, alpha: 1)
        let woodMid = UIColor(red: 0.54, green: 0.36, blue: 0.22, alpha: 1)
        let accentWarm = color

        func block(_ rect: CGRect, _ shade: UIColor, z: CGFloat = 0) {
            let w = max(1, rect.width.rounded())
            let h = max(1, rect.height.rounded())
            let node = SKSpriteNode(color: shade, size: CGSize(width: w, height: h))
            node.position = CGPoint(x: rect.minX.rounded() + w * 0.5, y: rect.minY.rounded() + h * 0.5)
            node.zPosition = z
            root.addChild(node)
        }

        func outlinedBlock(_ rect: CGRect, fill: UIColor, topHighlight: UIColor? = nil, z: CGFloat = 0.2) {
            block(rect.insetBy(dx: -1, dy: -1), ink, z: z - 0.1)
            block(rect, fill, z: z)
            if let topHighlight, rect.height >= 2 {
                block(CGRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1), topHighlight, z: z + 0.05)
            }
        }

        func strut(from a: CGPoint, to b: CGPoint, width: CGFloat = 2, shade: UIColor, z: CGFloat = 0.05) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = max(1, hypot(dx, dy))
            let node = SKSpriteNode(color: shade, size: CGSize(width: len, height: width))
            node.position = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
            node.zRotation = atan2(dy, dx)
            node.zPosition = z
            root.addChild(node)
        }

        // 1. Rooftop launch pad: grounded steel/concrete threshold plate with subtle chevrons & bollards.
        let padW: CGFloat = 52
        outlinedBlock(CGRect(x: x - padW * 0.5, y: roofY, width: padW, height: 5), fill: steelMid, topHighlight: steelLight, z: 0.2)
        block(CGRect(x: x - padW * 0.5 + 2, y: roofY + 1, width: padW - 4, height: 2), accentWarm.withAlphaComponent(0.9), z: 0.28)
        for bx in stride(from: x - padW * 0.5 + 4, through: x + padW * 0.5 - 6, by: 10) {
            block(CGRect(x: bx, y: roofY + 1, width: 4, height: 2), steelDark, z: 0.3)
        }
        // Small side bumper bolts on the launch pad
        for side: CGFloat in [-1, 1] {
            let px = x + side * (padW * 0.5 - 2)
            outlinedBlock(CGRect(x: px - 2, y: roofY + 5, width: 4, height: 4), fill: steelDark, topHighlight: accentWarm, z: 0.25)
        }

        // 2. Elevated catwalk deck: steel I-beam girder with lattice cross-bracing, rivets, and guard posts.
        let deckH: CGFloat = 6
        let deckRect = CGRect(x: deck.minX, y: deck.maxY - deckH, width: deck.width, height: deckH)
        outlinedBlock(deckRect, fill: steelDark, topHighlight: steelLight, z: 0.25)
        // Mid flange & colored safety trim strip along the girder web
        block(CGRect(x: deckRect.minX + 1, y: deckRect.minY + 2, width: deckRect.width - 2, height: 2), steelMid, z: 0.28)
        block(CGRect(x: deckRect.minX + 2, y: deckRect.maxY - 2, width: deckRect.width - 4, height: 1), accentWarm.withAlphaComponent(0.92), z: 0.32)

        // End caps & guard stanchions with rivets
        let postCount = max(3, Int((deck.width / 52).rounded()) + 1)
        for i in 0..<postCount {
            let t = CGFloat(i) / CGFloat(max(1, postCount - 1))
            let px = (deckRect.minX + 2 + t * (deckRect.width - 6)).rounded()
            // Rivet plate on girder face
            outlinedBlock(CGRect(x: px - 1, y: deckRect.minY - 3, width: 4, height: deckH + 4), fill: steelMid, topHighlight: steelLight, z: 0.34)
            block(CGRect(x: px, y: deckRect.minY + 2, width: 2, height: 2), ink, z: 0.36)
            // Short low stanchion on top rail (subtle, doesn't block player silhouette)
            if i == 0 || i == postCount - 1 {
                outlinedBlock(CGRect(x: px, y: deckRect.maxY, width: 2, height: 6), fill: steelMid, topHighlight: accentWarm, z: 0.18)
            }
        }
        // Subtle under-deck steel truss brackets anchoring visually to the building
        let bracketDrop = min(14, max(8, deck.minY - roofY - 12))
        for side: CGFloat in [0, 1] {
            let bx = side == 0 ? deckRect.minX + 4 : deckRect.maxX - 4
            let anchorX = side == 0 ? deckRect.minX + 18 : deckRect.maxX - 18
            strut(from: CGPoint(x: bx, y: deckRect.minY), to: CGPoint(x: anchorX, y: deckRect.minY - bracketDrop), width: 2, shade: ink, z: 0.12)
            strut(from: CGPoint(x: bx, y: deckRect.minY), to: CGPoint(x: anchorX, y: deckRect.minY - bracketDrop), width: 1, shade: steelMid, z: 0.14)
        }
        // Rivet studs repeated along the girder
        for rx in stride(from: deckRect.minX + 10, through: deckRect.maxX - 10, by: 16) {
            block(CGRect(x: rx, y: deckRect.minY + 2, width: 1, height: 1), steelLight.withAlphaComponent(0.75), z: 0.33)
        }

        // 3. City-authentic approach structure (no bare floating single-color lines!)
        switch city {
        case .newYork:
            // Classic iron fire-escape staircase with diagonal stringer, steel treads, and handrail posts.
            let stepCount = 5
            let stepTop = deck.maxY - 6
            let startPt = CGPoint(x: x + 2, y: roofY + 3)
            let endPt = CGPoint(x: deck.minX + 2, y: stepTop)
            strut(from: startPt, to: endPt, width: 4, shade: ink, z: 0.1)
            strut(from: startPt, to: endPt, width: 2, shade: steelMid, z: 0.13)
            // Parallel handrail
            let railStart = CGPoint(x: startPt.x - 1, y: startPt.y + 11)
            let railEnd = CGPoint(x: endPt.x - 1, y: endPt.y + 11)
            strut(from: railStart, to: railEnd, width: 2.5, shade: ink, z: 0.11)
            strut(from: railStart, to: railEnd, width: 1, shade: steelLight, z: 0.14)
            for i in 0..<stepCount {
                let t = CGFloat(i) / CGFloat(stepCount - 1)
                let sx = (x + t * (deck.minX - x - 12)).rounded()
                let sy = (roofY + 4 + t * (stepTop - roofY - 8)).rounded()
                // Tread with dark iron frame + warm safety nosing
                outlinedBlock(CGRect(x: sx - 2, y: sy, width: 18, height: 4), fill: steelDark, topHighlight: steelLight, z: 0.22)
                block(CGRect(x: sx, y: sy + 2, width: 14, height: 1), accentWarm, z: 0.26)
                // Vertical baluster connecting tread to handrail
                let postX = sx + 2
                block(CGRect(x: postX, y: sy + 4, width: 2, height: 8), ink, z: 0.15)
                block(CGRect(x: postX, y: sy + 4, width: 1, height: 8), steelMid, z: 0.17)
            }

        case .losAngeles:
            // Studio stunt ramp with scaffold legs and diagonal cross-braces
            outlinedBlock(CGRect(x: x - 14, y: roofY + 6, width: 44, height: 14), fill: steelDark, topHighlight: accentWarm, z: 0.2)
            for px in [x - 8, x + 18] {
                outlinedBlock(CGRect(x: px, y: roofY, width: 6, height: 8), fill: steelMid, z: 0.18)
            }
            strut(from: CGPoint(x: x - 8, y: roofY + 6), to: CGPoint(x: x + 20, y: roofY + 18), width: 2, shade: accentWarm.withAlphaComponent(0.7), z: 0.22)
            for sx in stride(from: x - 8, through: x + 22, by: 10) {
                block(CGRect(x: sx, y: roofY + 9, width: 5, height: 3), accentWarm, z: 0.25)
            }

        case .sanFrancisco:
            // Timber & iron cable-car approach steps with brass side rail
            for i in 0..<5 {
                let t = CGFloat(i) / 4
                let sx = (x + t * 36).rounded()
                let sy = (roofY + 2 + t * 34).rounded()
                outlinedBlock(CGRect(x: sx, y: sy, width: 14, height: 5), fill: woodMid, topHighlight: steelLight, z: 0.2)
                block(CGRect(x: sx, y: sy, width: 14, height: 2), woodDark, z: 0.22)
            }
            strut(from: CGPoint(x: x + 2, y: roofY + 10), to: CGPoint(x: x + 46, y: roofY + 46), width: 2.5, shade: ink, z: 0.23)
            strut(from: CGPoint(x: x + 2, y: roofY + 10), to: CGPoint(x: x + 46, y: roofY + 46), width: 1, shade: accentWarm, z: 0.25)

        case .tokyo:
            // Elevated gantry gate with dark-outlined beams and glowing lantern accent
            for px in [x - 24, x + 24] {
                outlinedBlock(CGRect(x: px - 2, y: roofY, width: 6, height: 32), fill: steelDark, topHighlight: steelLight, z: 0.19)
                block(CGRect(x: px, y: roofY + 4, width: 2, height: 24), accentWarm.withAlphaComponent(0.85), z: 0.22)
            }
            outlinedBlock(CGRect(x: x - 28, y: roofY + 30, width: 58, height: 6), fill: steelMid, topHighlight: accentWarm, z: 0.24)
            // Small paper lantern hanging from crossbar
            outlinedBlock(CGRect(x: x - 3, y: roofY + 21, width: 6, height: 7), fill: UIColor(red: 1.0, green: 0.90, blue: 0.65, alpha: 1), topHighlight: accentWarm, z: 0.26)

        case .london:
            // Arched wrought-iron canopy awning with brass pole & scalloped trim
            outlinedBlock(CGRect(x: x - 1, y: roofY, width: 3, height: 28), fill: steelMid, topHighlight: steelLight, z: 0.16)
            let umbrella = SKShapeNode(ellipseOf: CGSize(width: 48, height: 14))
            umbrella.position = CGPoint(x: x, y: roofY + 29)
            umbrella.fillColor = UIColor(red: 0.16, green: 0.36, blue: 0.48, alpha: 1)
            umbrella.strokeColor = ink
            umbrella.lineWidth = 1.6
            umbrella.zPosition = 0.22
            root.addChild(umbrella)
            let trim = SKShapeNode(rectOf: CGSize(width: 44, height: 2), cornerRadius: 1)
            trim.position = CGPoint(x: x, y: roofY + 24)
            trim.fillColor = accentWarm
            trim.strokeColor = .clear
            trim.zPosition = 0.24
            root.addChild(trim)

        case .barcelona:
            // Stone-bracketed terracotta balcony ledges
            for i in 0..<3 {
                let lx = deck.minX + CGFloat(i) * 69
                let ly = deck.minY - CGFloat(i % 2) * 8 - 3
                outlinedBlock(CGRect(x: lx, y: ly, width: 44, height: 6), fill: woodMid, topHighlight: accentWarm, z: 0.2)
                for bx in stride(from: lx + 6, through: lx + 36, by: 15) {
                    outlinedBlock(CGRect(x: bx, y: ly - 4, width: 4, height: 4), fill: steelDark, z: 0.17)
                }
            }

        case .beijing:
            // Crimson-lacquer courtyard gate post & upturned beam with gold studs
            outlinedBlock(CGRect(x: x + 14, y: roofY, width: 7, height: 36), fill: UIColor(red: 0.62, green: 0.16, blue: 0.15, alpha: 1), topHighlight: accentWarm, z: 0.19)
            outlinedBlock(CGRect(x: x + 12, y: roofY + 32, width: 40, height: 6), fill: UIColor(red: 0.52, green: 0.14, blue: 0.13, alpha: 1), topHighlight: UIColor(red: 0.96, green: 0.78, blue: 0.28, alpha: 1), z: 0.23)
            outlinedBlock(CGRect(x: x + 44, y: roofY + 23, width: 6, height: 7), fill: UIColor(red: 0.96, green: 0.30, blue: 0.22, alpha: 1), topHighlight: UIColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 1), z: 0.25)

        case .shanghai:
            // Art-deco steel gantry struts with illuminated neon tube frames
            for i in 0..<3 {
                let px = x + CGFloat(i) * 18
                outlinedBlock(CGRect(x: px, y: roofY + 4, width: 4, height: 28), fill: steelDark, topHighlight: steelLight, z: 0.18)
                block(CGRect(x: px + 1, y: roofY + 8, width: 2, height: 18), accentWarm, z: 0.22)
            }
            outlinedBlock(CGRect(x: x - 2, y: roofY + 28, width: 44, height: 4), fill: steelMid, topHighlight: accentWarm, z: 0.24)

        case .bangkok:
            // Elevated bamboo/timber skywalk steps with cross-lashing and support rail
            for i in 0..<5 {
                let t = CGFloat(i) / 4
                let sx = (x + t * 50).rounded()
                let sy = (roofY + 3 + t * 38).rounded()
                outlinedBlock(CGRect(x: sx, y: sy, width: 18, height: 5), fill: woodMid, topHighlight: accentWarm, z: 0.2)
                block(CGRect(x: sx + 2, y: sy, width: 2, height: 5), woodDark, z: 0.22)
                block(CGRect(x: sx + 14, y: sy, width: 2, height: 5), woodDark, z: 0.22)
            }
            strut(from: CGPoint(x: x + 2, y: roofY + 3), to: CGPoint(x: x + 64, y: roofY + 41), width: 2, shade: ink, z: 0.16)
        }
        return root
    }
}
