import SpriteKit

/// A short sequence of two-stop workplace stories. Each first stop commits a gesture branch;
/// the second stop requires a story-specific action after the cooldown.
@MainActor
final class WorkdayStory {
    enum Story: String, CaseIterable { case recoverFile, coverClockIn, catchLastTrain }
    enum Branch: Equatable { case careful, fast }
    enum Action: Equatable { case jump, slide, dash }
    struct PerformedActions {
        let jumpStarted: Bool
        let slideActive: Bool
        let dashStarted: Bool
        let dashActive: Bool
    }
    enum Result: Equatable { case branchChosen(Branch), paid(Int), missed }

    private(set) var story: Story?
    private(set) var branch: Branch?
    private(set) var first: SKNode?
    private(set) var followup: SKNode?
    private(set) var reservedIndex: Int?
    private(set) var settled = false
    private(set) var generatedCount = 0
    private var followupIndex: Int?
    private var spentMarkers: [SKNode] = []
    private static let maximumStoriesPerRun = 3
    private static let cooldown: CGFloat = 2_600
    private var nextStartX: CGFloat = 0
    private var runSeed: UInt64 = 0
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func reset(seed: UInt64 = 0) {
        clear(); settled = false; generatedCount = 0; runSeed = seed; nextStartX = 0
    }
    /// Ends the current story. With `removeMarkers` false the markers stay drawn on their
    /// roofs until those chunks scroll off; only a restart removes them early.
    func clear(removeMarkers: Bool = true) {
        if removeMarkers {
            first?.removeFromParent(); followup?.removeFromParent()
            spentMarkers.forEach { $0.removeFromParent() }
            spentMarkers.removeAll()
        } else {
            // Left on their roofs until the chunks scroll off; a restart still removes them.
            spentMarkers += [first, followup].compactMap { $0 }
        }
        first = nil; followup = nil; story = nil; branch = nil
        reservedIndex = nil; followupIndex = nil
    }

    static func preferredStory(city: GameCity) -> Story {
        switch city.gameplayProfile.eventPreference {
        case .lastTransit: return city == .losAngeles ? .coverClockIn : .catchLastTrain
        case .overtimeBoss: return .coverClockIn
        case .commuterRush: return .catchLastTrain
        case .rooftopReward: return .recoverFile
        }
    }

    /// Stats-based distribution has no RNG coupling to level generation. Every city
    /// receives all stories over a long run; its signature preference receives extra weight.
    static func weightedStory(city: GameCity, roll: Int) -> Story {
        let all = Story.allCases
        let preferred = preferredStory(city: city)
        let deck = [preferred, preferred, preferred] + all.filter { $0 != preferred }
        return deck[roll.modulo(deck.count)]
    }

    func plan(chunks: [SequenceChunk], edge: CGFloat, playerX: CGFloat, nextBossX: CGFloat,
              city: GameCity, reserved: Set<Int>, mode: RunMode = .endless) {
        guard !mode.isDaily else { clear(); return }
        if settled {
            guard generatedCount < Self.maximumStoriesPerRun, edge >= nextStartX else { return }
            settled = false
        }
        if story == nil {
            for chunk in chunks where [.roof, .billboard, .crane].contains(chunk.type) && chunk.index > (reservedIndex ?? -1) {
                let roof = chunk.frame
                guard roof.minX > edge + 50, roof.maxX + 500 < nextBossX, roof.width >= 260,
                      chunk.solidRects.count == 1, chunk.splitRoute == nil,
                      !reserved.contains(chunk.index),
                      let x = Self.safeMarkerX(in: chunk, margin: 48) else { continue }
                let citySalt = city.rawValue.utf8.reduce(UInt64(0)) { $0 &* 31 &+ UInt64($1) }
                let storyRoll = (runSeed ^ citySalt ^ UInt64(generatedCount &* 0x9E37)) % 10_000
                var selected = Self.weightedStory(city: city, roll: Int(storyRoll))
                if defaults.string(forKey: "verge.endless.lastWorkdayStory") == selected.rawValue {
                    let deck = Story.allCases
                    selected = deck[((deck.firstIndex(of: selected) ?? 0) + 1) % deck.count]
                }
                let node = marker(selected, branch: nil, city: city)
                node.position = CGPoint(x: x, y: roof.maxY)
                story = selected
                chunk.rootNode.addChild(node); first = node; reservedIndex = chunk.index; generatedCount += 1
                return
            }
        } else if branch != nil && followup == nil {
            for chunk in chunks where [.roof, .billboard, .crane].contains(chunk.type) && chunk.index > (reservedIndex ?? -1) {
                let roof = chunk.frame
                guard roof.minX > edge + 50, roof.maxX + 500 < nextBossX, roof.width >= 260,
                      chunk.solidRects.count == 1, chunk.splitRoute == nil,
                      !reserved.contains(chunk.index),
                      let x = Self.safeMarkerX(in: chunk, margin: 42) else { continue }
                let node = marker(story!, branch: branch, city: city)
                node.position = CGPoint(x: x, y: roof.maxY)
                chunk.rootNode.addChild(node); followup = node; followupIndex = chunk.index; reservedIndex = chunk.index
                return
            }
        }
    }

    func advance(previous: CGRect, player: CGRect, grounded: Bool, actions: PerformedActions) -> Result? {
        guard !settled else { return nil }
        if let first, branch == nil {
            let point = first.position
            if player.minX > point.x + 50 {
                settled = true; nextStartX = player.maxX + Self.cooldown
                clear(removeMarkers: false); return .missed
            }
            guard grounded, player.maxX >= point.x - 40, previous.minX <= point.x + 40 else { return nil }
            let choice: Branch?
            if actions.jumpStarted { choice = .careful }
            else if actions.dashStarted { choice = .fast }
            else { choice = nil }
            guard let choice else { return nil }
            if let story { defaults.set(story.rawValue, forKey: "verge.endless.lastWorkdayStory") }
            branch = choice
            // The marker stays on its roof after the choice and leaves with the chunk.
            return .branchChosen(choice)
        }
        if let followup, let story, let branch {
            let point = followup.position
            let target = CGRect(x: point.x - 38, y: point.y + 1, width: 76, height: 24)
            if PickupContact.intersects(target, from: previous, to: player),
               actionWasPerformed(Self.requiredAction(story: story, branch: branch), actions: actions) {
                let pay = Self.reward(story: story, branch: branch)
                settled = true; nextStartX = player.maxX + Self.cooldown
                // Paid like a pickup: the follow-up marker goes, the first one leaves with its chunk.
                followup.removeFromParent()
                self.followup = nil
                clear(removeMarkers: false); return .paid(pay)
            }
            if player.minX > target.maxX {
                settled = true; nextStartX = player.maxX + Self.cooldown
                clear(removeMarkers: false); return .missed
            }
        }
        return nil
    }

    static func requiredAction(story: Story, branch: Branch) -> Action {
        switch (story, branch) {
        case (.recoverFile, .careful), (.catchLastTrain, .careful): return .jump
        case (.recoverFile, .fast), (.coverClockIn, .careful): return .slide
        case (.coverClockIn, .fast), (.catchLastTrain, .fast): return .dash
        }
    }

    static func performedActions(events: [PlayerEvent], isSliding: Bool, isDashing: Bool) -> PerformedActions {
        let jumpStarted = events.contains { if case .jumped = $0 { return true }; return false }
        let slideStarted = events.contains(.slideStarted)
        let dashStarted = events.contains(.dashStarted)
        return PerformedActions(jumpStarted: jumpStarted, slideActive: slideStarted || isSliding,
                                dashStarted: dashStarted, dashActive: dashStarted || isDashing)
    }

    private func actionWasPerformed(_ action: Action, actions: PerformedActions) -> Bool {
        switch action {
        case .jump: return actions.jumpStarted
        case .slide: return actions.slideActive
        case .dash: return actions.dashActive
        }
    }

    private static func safeMarkerX(in chunk: SequenceChunk, margin: CGFloat) -> CGFloat? {
        let roof = chunk.frame
        let candidates = stride(from: roof.minX + margin + 8, through: roof.maxX - margin - 8, by: 48)
        for x in candidates {
            let zone = CGRect(x: x - margin, y: roof.maxY - 2, width: margin * 2, height: 30)
            if chunk.obstacles.allSatisfy({ !$0.rect.intersects(zone) }) &&
                chunk.collectibles.allSatisfy({ !$0.worldRect.intersects(zone) }) { return x }
        }
        return nil
    }

    static func reward(story: Story, branch: Branch) -> Int {
        switch (story, branch) {
        case (.recoverFile, .careful): return 180
        case (.recoverFile, .fast): return 95
        case (.coverClockIn, .careful): return 120
        case (.coverClockIn, .fast): return 165
        case (.catchLastTrain, .careful): return 150
        case (.catchLastTrain, .fast): return 110
        }
    }

    private func marker(_ story: Story, branch: Branch?, city: GameCity) -> SKNode {
        let root = SKNode(); root.zPosition = GameConfig.playerZ - 2
        root.name = "workday.\(story.rawValue).\(branch?.hashValue ?? 0)"
        let cityColor: UIColor
        switch city {
        case .newYork, .losAngeles: cityColor = .systemOrange
        case .sanFrancisco, .london: cityColor = .systemCyan
        case .tokyo, .shanghai: cityColor = .systemPink
        case .barcelona, .bangkok: cityColor = .systemGreen
        case .beijing: cityColor = .systemRed
        }
        let color: UIColor = branch == nil ? cityColor : (branch == .fast ? .orange : .cyan)
        let icon: RooftopIcon
        switch story {
        case .recoverFile: icon = .parcel
        case .coverClockIn: icon = .meeting
        case .catchLastTrain: icon = .leave
        }
        let ink = UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
        let steelDark = UIColor(red: 0.20, green: 0.24, blue: 0.31, alpha: 1)
        let steelLight = UIColor(red: 0.62, green: 0.70, blue: 0.78, alpha: 1)
        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: UIColor, z: CGFloat = 0) {
            let outline = SKSpriteNode(color: ink, size: CGSize(width: w + 2, height: h + 2))
            outline.position = CGPoint(x: x.rounded(), y: y.rounded())
            outline.zPosition = z
            root.addChild(outline)
            let node = SKSpriteNode(color: fill, size: CGSize(width: w, height: h))
            node.position = CGPoint(x: x.rounded(), y: y.rounded())
            node.zPosition = z + 0.01
            root.addChild(node)
        }
        icon.place(in: root, x: 0, y: branch == nil ? 45 : 34)
        if let branch {
            let action = Self.requiredAction(story: story, branch: branch)
            let angle: CGFloat = action == .jump ? .pi / 2 : (action == .slide ? -.pi / 2 : 0)
            RooftopIcon.arrow.place(in: root, x: 0, y: 15, angle: angle)
            for step in 0..<4 {
                let height: CGFloat = action == .jump ? CGFloat(5 + step * 3) : (action == .slide ? 5 : 8)
                let sx = CGFloat(step - 2) * 14 + 7
                let sy = 1 + height * 0.5
                block(sx, sy, 8, height, steelDark, z: 0.05)
                let cap = SKSpriteNode(color: color, size: CGSize(width: 8, height: 2))
                cap.position = CGPoint(x: sx.rounded(), y: (sy + height * 0.5 - 1).rounded())
                cap.zPosition = 0.08
                root.addChild(cap)
            }
        } else {
            RooftopIcon.arrow.place(in: root, x: -23, y: 22, angle: .pi / 2)
            RooftopIcon.arrow.place(in: root, x: 23, y: 22)
        }
        let padW: CGFloat = branch == nil ? 88 : 66
        block(0, 2, padW, 5, steelDark, z: 0.02)
        let trim = SKSpriteNode(color: color, size: CGSize(width: padW - 6, height: 2))
        trim.position = CGPoint(x: 0, y: 3)
        trim.zPosition = 0.06
        root.addChild(trim)
        for side: CGFloat in [-1, 1] {
            let stud = SKSpriteNode(color: steelLight, size: CGSize(width: 2, height: 2))
            stud.position = CGPoint(x: side * (padW * 0.5 - 3), y: 2)
            stud.zPosition = 0.07
            root.addChild(stud)
        }
        return root
    }
}

private extension Int {
    func modulo(_ n: Int) -> Int { ((self % n) + n) % n }
}
