import CoreGraphics
import Foundation
import SpriteKit
import UIKit

public enum RoofCollectibleKind: String, Equatable, CaseIterable {
    case food, ticket, badge, work
}

public struct RoofCollectible {
    public let id: UUID
    public let kind: RoofCollectibleKind
    public let itemIdentifier: String
    public let value: Int
    public var worldRect: CGRect
    public let node: SKNode
    public var collected: Bool

    public init(id: UUID = UUID(), kind: RoofCollectibleKind, itemIdentifier: String, value: Int, worldRect: CGRect, node: SKNode, collected: Bool = false) {
        self.id = id; self.kind = kind; self.itemIdentifier = itemIdentifier; self.value = value
        self.worldRect = worldRect; self.node = node; self.collected = collected
    }
}

public struct RoofCollectiblePlacement: Equatable {
    public let kind: RoofCollectibleKind
    public let itemIdentifier: String
    public let value: Int
    public let rect: CGRect
}

/// Pure deterministic planner used by the level builder and tests.
public enum RoofCollectiblePlanner {
    private static let itemSize: CGFloat = 14
    private static let edgeMargin: CGFloat = 72
    private static let obstacleClearance: CGFloat = 56
    private static let minimumClearRun: CGFloat = 140

    public static func itemIdentifier(city: GameCity, kind: RoofCollectibleKind) -> String {
        let cityName = city.rawValue.lowercased()
        return "\(cityName)-\(kind.rawValue)"
    }

    public static func plan(seed: UInt64, chunkRect: CGRect, roofY: CGFloat, obstacles: [CGRect], city: GameCity, featured: Bool = false) -> RoofCollectiblePlacement? {
        // A reward is a breather, so leave obstacle combinations entirely clear.
        guard chunkRect.width >= edgeMargin * 2 + minimumClearRun,
              obstacles.count <= 1,
              abs(chunkRect.maxY - roofY) < 1 else { return nil }
        var state = seed == 0 ? 1 : seed
        func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
        let kind = RoofCollectibleKind.allCases[Int(next() % UInt64(RoofCollectibleKind.allCases.count))]
        var clearRuns: [ClosedRange<CGFloat>] = [
            (chunkRect.minX + edgeMargin)...(chunkRect.maxX - edgeMargin)
        ]
        for obstacle in obstacles {
            let blocked = (obstacle.minX - obstacleClearance)...(obstacle.maxX + obstacleClearance)
            clearRuns = clearRuns.flatMap { run -> [ClosedRange<CGFloat>] in
                if blocked.upperBound <= run.lowerBound || blocked.lowerBound >= run.upperBound { return [run] }
                var pieces: [ClosedRange<CGFloat>] = []
                if blocked.lowerBound > run.lowerBound { pieces.append(run.lowerBound...blocked.lowerBound) }
                if blocked.upperBound < run.upperBound { pieces.append(blocked.upperBound...run.upperBound) }
                return pieces
            }
        }
        guard let safest = clearRuns
            .filter({ $0.upperBound - $0.lowerBound >= minimumClearRun })
            .max(by: { ($0.upperBound - $0.lowerBound) < ($1.upperBound - $1.lowerBound) }) else { return nil }
        let jitter = (CGFloat(next() % 10_001) / 10_000 - 0.5) * min(32, safest.upperBound - safest.lowerBound - minimumClearRun)
        let x = (safest.lowerBound + safest.upperBound) * 0.5 + jitter
        // Bottom sits two points above the walkable surface: visible as a reward and
        // collected by a runner who stays on the ground.
        let rect = CGRect(x: x - itemSize * 0.5, y: roofY + 2, width: itemSize, height: itemSize)
        return RoofCollectiblePlacement(kind: kind, itemIdentifier: itemIdentifier(city: city, kind: kind), value: featured ? 4 : 1, rect: rect)
    }

    public static func collect(_ collectible: inout RoofCollectible, playerRect: CGRect) -> Int? {
        guard !collectible.collected, collectible.worldRect.intersects(playerRect) else { return nil }
        collectible.collected = true
        collectible.node.isHidden = true
        return collectible.value
    }
}

/// A shared, high-contrast reward treatment across every city and weather theme.
@MainActor
public enum RoofCollectibleVisualBuilder {
    private static var cachedHaloTexture: SKTexture?

    private static func haloTexture() -> SKTexture {
        if let cachedHaloTexture { return cachedHaloTexture }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image { renderer in
            let context = renderer.cgContext
            let gold = UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1)
            for (radius, alpha) in [(18.0, 0.06), (15.0, 0.10), (12.0, 0.16), (9.0, 0.28)] {
                context.setFillColor(gold.withAlphaComponent(alpha).cgColor)
                context.fillEllipse(in: CGRect(x: 20 - radius, y: 20 - radius, width: radius * 2, height: radius * 2))
            }
            context.setStrokeColor(gold.cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: 9, y: 9, width: 22, height: 22))
            context.setFillColor(UIColor.white.cgColor)
            context.fill(CGRect(x: 3, y: 19, width: 4, height: 2))
            context.fill(CGRect(x: 33, y: 19, width: 4, height: 2))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        cachedHaloTexture = texture
        return texture
    }

    public static func make(texture: SKTexture?, at center: CGPoint) -> SKNode {
        let root = SKNode()
        root.name = "reward.pickup"
        root.position = center
        root.zPosition = GameConfig.playerZ - 0.5

        decorate(root, groundGlow: true)

        let icon = SKSpriteNode(texture: texture, color: .white, size: CGSize(width: 16, height: 16))
        icon.name = "reward.icon"
        icon.zPosition = 1
        icon.colorBlendFactor = 0.3
        root.addChild(icon)
        icon.run(.repeatForever(.sequence([
            .moveBy(x: 0, y: 1.5, duration: 0.5),
            .moveBy(x: 0, y: -1.5, duration: 0.5)
        ])))
        return root
    }

    /// Applies the same reward marker to flight pickups and event tickets.
    public static func decorate(_ root: SKNode, groundGlow: Bool = false) {
        guard root.childNode(withName: "reward.halo") == nil else { return }

        if groundGlow {
            let ground = SKSpriteNode(texture: haloTexture(), size: CGSize(width: 24, height: 5))
            ground.name = "reward.groundGlow"
            ground.position.y = -7
            ground.alpha = 0.55
            ground.zPosition = -1
            root.addChild(ground)
        }

        let halo = SKSpriteNode(texture: haloTexture(), size: CGSize(width: 40, height: 40))
        halo.name = "reward.halo"
        halo.zPosition = -0.5
        root.addChild(halo)
        halo.run(.repeatForever(.sequence([
            .group([.scale(to: 1.18, duration: 0.42), .fadeAlpha(to: 0.55, duration: 0.42)]),
            .group([.scale(to: 0.92, duration: 0.42), .fadeAlpha(to: 1, duration: 0.42)])
        ])))

    }
}

/// Keeps optional flight rewards out of building faces and obstacle hitboxes.
public enum FlightRewardPlacement {
    public static func safeY(
        atX x: CGFloat,
        preferredY: CGFloat,
        minY: CGFloat,
        maxY: CGFloat,
        solids: [CGRect],
        obstacles: [CGRect]
    ) -> CGFloat? {
        guard maxY >= minY else { return nil }
        let preferred = min(max(preferredY, minY), maxY)
        let blockers = solids + obstacles
        for step in 0...28 {
            let offset = CGFloat(step) * 8
            let candidates = step == 0 ? [preferred] : [preferred + offset, preferred - offset]
            for y in candidates where y >= minY && y <= maxY {
                let itemRect = CGRect(x: x - 10, y: y - 10, width: 20, height: 20)
                if blockers.allSatisfy({ !$0.intersects(itemRect) }) { return y }
            }
        }
        return nil
    }
}
