import SpriteKit

/// A once-per-run, two-stop workplace story. Each first stop commits a branch;
/// the second stop is placed only after that choice, so the consequence is visible and playable.
@MainActor
final class WorkdayStory {
    enum Story: String, CaseIterable { case recoverFile, coverClockIn, catchLastTrain }
    enum Branch: Equatable { case careful, fast }
    enum Result: Equatable { case branchChosen(Branch), paid(Int), missed }

    private(set) var story: Story?
    private(set) var branch: Branch?
    private(set) var first: SKNode?
    private(set) var followup: SKNode?
    private(set) var reservedIndex: Int?
    private(set) var settled = false
    private(set) var generatedCount = 0
    private var followupIndex: Int?
    private static let maximumStoriesPerRun = 3
    private static let cooldown: CGFloat = 2_600
    private var nextStartX: CGFloat = 0
    private var runSeed: UInt64 = 0
    private let defaults = UserDefaults.standard

    func reset(seed: UInt64 = 0) {
        clear(); settled = false; generatedCount = 0; runSeed = seed; nextStartX = 0
    }
    func clear() {
        first?.removeFromParent(); followup?.removeFromParent()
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
              city: GameCity, reserved: Set<Int>) {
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

    func advance(previous: CGRect, player: CGRect, grounded: Bool, sliding: Bool, dashing: Bool) -> Result? {
        guard !settled else { return nil }
        if let first, branch == nil {
            let point = first.position
            guard player.maxX >= point.x - 40, previous.minX <= point.x + 40 else {
                if player.minX > point.x + 50 {
                    settled = true; nextStartX = player.maxX + Self.cooldown
                    clear(); return .missed
                }
                return nil
            }
            let choice: Branch = (sliding || dashing) ? .fast : .careful
            if let story { defaults.set(story.rawValue, forKey: "verge.endless.lastWorkdayStory") }
            branch = choice
            first.removeFromParent(); self.first = nil
            return .branchChosen(choice)
        }
        if let followup, let branch {
            let point = followup.position
            let target = CGRect(x: point.x - 38, y: point.y + 1, width: 76, height: 24)
            if PickupContact.intersects(target, from: previous, to: player), grounded {
                let pay = Self.reward(story: story!, branch: branch)
                settled = true; nextStartX = player.maxX + Self.cooldown
                clear(); return .paid(pay)
            }
            if player.minX > target.maxX { settled = true; clear(); return .missed }
        }
        return nil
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
        icon.place(in: root, x: 0, y: branch == nil ? 45 : 30)
        RooftopIcon.arrow.place(in: root, x: 0, y: branch == nil ? 25 : 14, angle: -.pi / 2)
        let bar = SKSpriteNode(color: color, size: CGSize(width: branch == nil ? 88 : 64, height: 4))
        root.addChild(bar)
        return root
    }
}

private extension Int {
    func modulo(_ n: Int) -> Int { ((self % n) + n) % n }
}
