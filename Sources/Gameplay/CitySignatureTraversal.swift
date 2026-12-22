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
        func bar(_ rect: CGRect, _ shade: UIColor) {
            let node = SKSpriteNode(color: shade, size: rect.size)
            node.position = CGPoint(x: rect.midX, y: rect.midY)
            root.addChild(node)
        }
        // A lit launch plate and a visibly separate route are readable without text.
        bar(CGRect(x: x - 24, y: roofY, width: 48, height: 5), color)
        bar(deck, color.withAlphaComponent(0.85))
        for i in 0..<4 {
            let px = deck.minX + CGFloat(i) * deck.width / 3
            bar(CGRect(x: px, y: deck.minY - 4, width: 3, height: 9), color)
        }
        switch city {
        case .newYork:
            for i in 0..<5 { bar(CGRect(x: x + CGFloat(i) * 12, y: roofY + CGFloat(i) * 14, width: 20, height: 3), color) }
        case .losAngeles:
            bar(CGRect(x: x - 15, y: roofY + 8, width: 44, height: 14), color.withAlphaComponent(0.6))
            for px in [x - 6, x + 15] { bar(CGRect(x: px, y: roofY + 2, width: 8, height: 7), .black) }
        case .sanFrancisco:
            for i in 0..<5 { bar(CGRect(x: x + CGFloat(i) * 9, y: roofY + CGFloat(i) * 8, width: 12, height: 3), color) }
        case .tokyo:
            for px in [x - 28, x + 28] { bar(CGRect(x: px, y: roofY + 4, width: 4, height: 31), color) }
            bar(CGRect(x: x - 28, y: roofY + 33, width: 56, height: 3), color)
        case .london:
            let umbrella = SKShapeNode(ellipseOf: CGSize(width: 44, height: 13))
            umbrella.position = CGPoint(x: x, y: roofY + 29)
            umbrella.fillColor = color
            umbrella.strokeColor = .clear
            root.addChild(umbrella)
        case .barcelona:
            for i in 0..<3 { bar(CGRect(x: deck.minX + CGFloat(i) * 69, y: deck.minY - CGFloat(i % 2) * 8, width: 44, height: 4), color) }
        case .beijing:
            bar(CGRect(x: x + 16, y: roofY + 16, width: 5, height: 31), color)
            bar(CGRect(x: x + 16, y: roofY + 32, width: 36, height: 4), color)
        case .shanghai:
            for i in 0..<3 { bar(CGRect(x: x + CGFloat(i) * 20, y: roofY + 15, width: 2, height: 28), color) }
        case .bangkok:
            for i in 0..<5 { bar(CGRect(x: x + CGFloat(i) * 14, y: roofY + CGFloat(i) * 9, width: 18, height: 3), color) }
        }
        return root
    }
}
