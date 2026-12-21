import CoreGraphics
import Foundation
import SpriteKit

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
    public static func itemIdentifier(city: GameCity, kind: RoofCollectibleKind) -> String {
        let cityName = city.rawValue.lowercased()
        return "\(cityName)-\(kind.rawValue)"
    }

    public static func plan(seed: UInt64, chunkRect: CGRect, roofY: CGFloat, obstacles: [CGRect], city: GameCity, featured: Bool = false) -> RoofCollectiblePlacement? {
        guard chunkRect.width >= 180 else { return nil }
        var state = seed == 0 ? 1 : seed
        func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
        let kind = RoofCollectibleKind.allCases[Int(next() % UInt64(RoofCollectibleKind.allCases.count))]
        let margin: CGFloat = 44
        let itemSize: CGFloat = 14
        let minX = chunkRect.minX + margin
        let maxX = chunkRect.maxX - margin
        guard maxX >= minX else { return nil }
        for _ in 0..<8 {
            let x = minX + CGFloat(next() % 10_000) / 10_000 * (maxX - minX)
            let rect = CGRect(x: x - itemSize / 2, y: roofY + 12, width: itemSize, height: itemSize)
            let blocked = obstacles.contains { $0.insetBy(dx: 12, dy: 8).intersects(rect) }
            // Chunk frames end at the roof, while the pickup floats above it, so only the
            // horizontal span decides whether the item stays on this roof.
            let lane = chunkRect.insetBy(dx: margin, dy: 0)
            let onRoof = rect.minX >= lane.minX && rect.maxX <= lane.maxX
            if !blocked && onRoof {
                return RoofCollectiblePlacement(kind: kind, itemIdentifier: itemIdentifier(city: city, kind: kind), value: featured ? 4 : 1, rect: rect)
            }
        }
        return nil
    }

    public static func collect(_ collectible: inout RoofCollectible, playerRect: CGRect) -> Int? {
        guard !collectible.collected, collectible.worldRect.intersects(playerRect) else { return nil }
        collectible.collected = true
        collectible.node.isHidden = true
        return collectible.value
    }
}
