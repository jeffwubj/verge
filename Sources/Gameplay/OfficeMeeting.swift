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
    var reservedRoofs: Set<Int> { Set([invitation?.index, envelope?.index].compactMap { $0 }) }

    func reset() {
        finish()
        declined = false
        finished = false
    }

    func finish() {
        invitation?.node.removeFromParent()
        envelope?.node.removeFromParent()
        invitation = nil
        envelope = nil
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
            // Ordinary auto-step roofs have a flat run-out after the stair. Leave
            // at least 100 pt for the runner to land from the 22 pt drop.
            let stair = chunk.solidRects.count == 5
                && chunk.solidRects.dropFirst().elementsEqual(LevelBuilder.rewardSteps(on: roof))
            guard snapshot.isPlainSlab || stair, !snapshot.hasSetPiece,
                  !chunks.contains(where: { $0.type == .boss && $0.frame.insetBy(dx: -600, dy: 0).intersects(roof) }) else { continue }
            let offer = invitation == nil
            let x = offer ? max(roof.midX, roof.maxX - (stair ? 100 : 140)) : roof.maxX - 64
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
                // A muted envelope previews the opportunity until the player declines.
                node.alpha = declined ? 1 : 0.55
                envelope = mark
                break
            }
        }
    }

    func advance(previous: CGRect, player: CGRect, grounded: Bool, sliding: Bool) -> Event? {
        guard let invitation else { return nil }
        let p = invitation.point
        if !declined {
            if player.maxX >= p.x - 48, previous.minX <= p.x + 48,
               grounded, sliding, abs(player.minY - p.y) < 2 {
                declined = true
                envelope?.node.alpha = 1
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
        if offer {
            block(0, 2, 96, 4, ink)
            block(0, 3, 96, 2, gold)
            block(0, 52, 152, 34, gold)
            block(0, 52, 148, 30, ink)
            for (line, y) in [("17:59  " + OfficeMeetingCopy.title, 59), (OfficeMeetingCopy.action, 45)] {
                let label = SKLabelNode(fontNamed: "Menlo-Bold")
                label.text = line
                label.fontSize = 12
                label.verticalAlignmentMode = .center
                label.fontColor = y == 59 ? .white : gold
                label.position.y = CGFloat(y)
                label.zPosition = 1
                label.setScale(min(1, 140 / max(1, label.frame.width)))
                root.addChild(label)
            }
            for i in 0...3 {
                block(0, 32 - i * 2, 16 - i * 4, 2, gold)
            }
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

enum OfficeMeetingCopy {
    static var title: String {
        L10n.pick(zh: "紧急拉会", ja: "緊急会議", ko: "긴급 회의", en: "URGENT MEETING", fr: "RÉUNION URGENTE", es: "REUNIÓN URGENTE")
    }
    static var action: String {
        L10n.pick(zh: "下滑拒会领红包", ja: "下スライドで断って賞金", ko: "아래로 밀어 거절하고 보너스", en: "SLIDE TO DECLINE +$", fr: "GLISSE POUR REFUSER +$", es: "DESLIZA PARA PASAR +$")
    }
    static var declined: String {
        L10n.pick(zh: "拒会成功 · 前方找红包", ja: "辞退！封筒を探せ", ko: "거절 성공 · 봉투를 찾아라", en: "DECLINED · FIND THE ENVELOPE", fr: "REFUSÉ · CHERCHE L’ENVELOPPE", es: "RECHAZADA · BUSCA EL SOBRE")
    }
    static var expired: String {
        L10n.pick(zh: "红包已过期", ja: "封筒は期限切れ", ko: "봉투 만료", en: "BONUS EXPIRED", fr: "PRIME EXPIRÉE", es: "BONO CADUCADO")
    }
    static var skipped: String {
        L10n.pick(zh: "会议已错过", ja: "会議をスルー", ko: "회의 건너뜀", en: "MEETING MISSED", fr: "RÉUNION MANQUÉE", es: "REUNIÓN PERDIDA")
    }
}
