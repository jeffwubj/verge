import SpriteKit
import UIKit

/// One optional invitation per endless run. No physics bodies or level RNG draws.
@MainActor
final class OfficeMeeting {
    enum Event: Equatable { case declined, skipped, paid, expired }
    static let bonus = 5
    static let deadline: CGFloat = 3_200 // 320 m from the invitation

    struct Mark {
        let index: Int
        let point: CGPoint
        let node: SKNode
    }

    private(set) var invitation: Mark?
    private(set) var envelope: Mark?
    private(set) var declined = false
    private(set) var finished = false
    var reservedRoofs: Set<Int> { finished ? [] : Set([declined ? nil : invitation?.index, envelope?.index].compactMap { $0 }) }

    func reset() {
        invitation?.node.removeFromParent()
        envelope?.node.removeFromParent()
        invitation = nil
        envelope = nil
        declined = false
        finished = false
    }

    /// Ends the encounter. Spent markers stay on their roofs until those chunks scroll off
    /// and are recycled; only `reset` removes them early. A skipped invitation is simply passed.
    func finish() {
        finished = true
    }

    /// Canopies have first refusal. Only consider roofs with a generated successor,
    /// since the canopy system hasn't decided the last chunk yet.
    func plan(chunks: [SequenceChunk], edge: CGFloat, startX: CGFloat, nextBossX: CGFloat,
              reserved: Set<Int>) {
        guard !finished, envelope == nil else { return }
        for chunk in chunks.dropLast() {
            let roof = chunk.frame
            guard chunk.index > (invitation?.index ?? 1), chunk.type == .roof,
                  roof.maxX > edge, !reserved.contains(chunk.index), !chunk.isCrane,
                  chunk.obstacles.isEmpty, chunk.windows.isEmpty,
                  roof.maxX + 600 < nextBossX else { continue }
            let snapshot = PigeonChunkSnapshot(chunk: chunk)
            let stair = chunk.solidRects.count == 5
                && chunk.solidRects.dropFirst().elementsEqual(LevelBuilder.rewardSteps(on: roof))
            guard snapshot.isPlainSlab || stair, !snapshot.hasSetPiece,
                  !chunks.contains(where: { $0.type == .boss && $0.frame.insetBy(dx: -600, dy: 0).intersects(roof) }) else { continue }
            let offer = invitation == nil
            let x = offer ? max(roof.midX, roof.maxX - (stair ? 160 : 140))
                : max(roof.minX + 120, edge + 120)
            guard x <= roof.maxX - (offer ? 64 : 42) else { continue }
            if stair, let platform = chunk.solidRects.last, x - platform.maxX < 100 { continue }
            let meters = Int((x - startX) / 10)
            guard x >= edge + 100, x >= roof.minX + (offer ? 104 : 120),
                  meters >= 150, !RooftopPigeonTuning.lastTrainExclusion.contains(meters),
                  offer || chunk.collectibles.allSatisfy({ abs($0.worldRect.midX - x) > 42 }) else { continue }
            if let invitation, x > invitation.point.x + Self.deadline { break }
            let node = Self.marker(offer: offer)
            node.position = CGPoint(x: x.rounded(), y: roof.maxY)
            chunk.rootNode.addChild(node)
            let mark = Mark(index: chunk.index, point: node.position, node: node)
            if offer {
                invitation = mark
            } else {
                node.alpha = declined ? 1 : 0.55
                envelope = mark
                break
            }
        }
        guard envelope == nil, let invitation,
              let chunk = chunks.first(where: { $0.index == invitation.index }) else { return }
        let roof = chunk.frame
        let x = roof.maxX - 42
        let meters = Int((x - startX) / 10)
        guard x > invitation.point.x + 80, x >= edge + 100,
              !RooftopPigeonTuning.lastTrainExclusion.contains(meters),
              chunk.collectibles.allSatisfy({ abs($0.worldRect.midX - x) > 42 }) else { return }
        let node = Self.marker(offer: false)
        node.position = CGPoint(x: x.rounded(), y: roof.maxY)
        node.alpha = 0.55
        chunk.rootNode.addChild(node)
        envelope = Mark(index: chunk.index, point: node.position, node: node)
    }

    func advance(previous: CGRect, player: CGRect, grounded: Bool, sliding: Bool) -> Event? {
        guard !finished, let invitation else { return nil }
        let p = invitation.point
        if !declined {
            if player.maxX >= p.x - 48, previous.minX <= p.x + 48,
               grounded, sliding, abs(player.minY - p.y) < 2 {
                declined = true
                envelope?.node.alpha = 1
                // The runner slid through the invitation, so it is spent like a collected pickup.
                invitation.node.removeFromParent()
                return .declined
            }
            if player.minX > p.x + 48 {
                finish()
                return .skipped
            }
        } else if let envelope {
            let target = CGRect(x: envelope.point.x - 12, y: envelope.point.y + 1, width: 24, height: 18)
            if PickupContact.intersects(target, from: previous, to: player) {
                envelope.node.removeFromParent()
                finish()
                return .paid
            }
            if player.minX > target.maxX { finish(); return .expired }
        } else if player.minX > p.x + Self.deadline {
            finish()
            return .expired
        }
        return nil
    }

    // Static pixel art also keeps the cue readable with Reduce Motion enabled.
    private static func marker(offer: Bool) -> SKNode {
        let root = SKNode()
        root.name = offer ? "officeMeeting.invite" : "officeMeeting.pay"
        root.zPosition = GameConfig.playerZ - 1
        let ink = UIColor(red: 0.09, green: 0.08, blue: 0.17, alpha: 1)
        let gold = UIColor(red: 1, green: 0.84, blue: 0.29, alpha: 1)
        func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UIColor) {
            let pixel = SKSpriteNode(color: color, size: CGSize(width: w, height: h))
            pixel.position = CGPoint(x: x, y: y)
            pixel.zPosition = CGFloat(root.children.count) * 0.001
            root.addChild(pixel)
        }
        let steelMid = UIColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 1)
        if offer {
            // Grounded pixel-art threshold mat with brass trim and corner studs.
            block(0, 2, 98, 7, ink)
            block(0, 2, 94, 5, steelMid)
            block(0, 3, 88, 2, gold)
            for sx in [-42, 42] {
                block(sx, 2, 3, 3, gold)
            }
            RooftopIcon.meeting.place(in: root, x: 0, y: 47)
            RooftopIcon.arrow.place(in: root, x: 0, y: 26, angle: -.pi / 2)
        } else {
            block(0, 10, 24, 18, ink)
            block(0, 10, 20, 14, gold)
            for i in 0...4 {
                for sign in [-1, 1] { block(sign * i * 2, 9 + i, 2, 2, ink) }
            }
            block(0, 26, 10, 2, gold)
            block(0, 26, 2, 10, gold)
        }
        return root
    }
}
