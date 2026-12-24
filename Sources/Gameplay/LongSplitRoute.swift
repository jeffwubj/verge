import CoreGraphics
import SpriteKit
import UIKit

/// A three-building continuation of the familiar gallery fork. The ordinary roofs
/// remain the lower route; the gallery is a continuous upper route across their gaps.
/// Kept separate from the pattern director so traffic, stamps and event reservations
/// can treat `reservedRange` as one exclusive span.
enum LongSplitRoute {
    static let followingRoofs = 3
    static let roofWidth: CGFloat = 640
    static let gap: CGFloat = 64
    static let mergeInset: CGFloat = 300

    static func endX(after entryRoof: CGRect) -> CGFloat {
        entryRoof.maxX + CGFloat(followingRoofs) * gap
            + CGFloat(followingRoofs - 1) * roofWidth + mergeInset
    }

    static func followingRoofsEndX(after entryRoof: CGRect) -> CGFloat {
        entryRoof.maxX + CGFloat(followingRoofs) * (gap + roofWidth)
    }

    static func topY(entryTop: CGFloat, step: Int) -> CGFloat {
        max(38, entryTop - (step.isMultiple(of: 2) ? 0 : GameConfig.tileSize))
    }

    /// The gallery starts on the entry roof and leaves 340 points to descend
    /// before the last lip, including at the endless speed cap.
    /// Callers can reserve this range for future events and optional pickups.
    static func reservedRange(route: SplitRoute) -> ClosedRange<CGFloat> {
        route.entry.minX...route.deck.maxX
    }

    @MainActor
    static func addMergePaint(to root: SKNode, roofY: CGFloat, x: CGFloat, city: GameCity) {
        let accent: UIColor
        switch city {
        case .beijing, .shanghai: accent = UIColor(red: 0.96, green: 0.73, blue: 0.27, alpha: 1)
        case .tokyo, .bangkok: accent = UIColor(red: 0.35, green: 0.89, blue: 0.89, alpha: 1)
        default: accent = UIColor(red: 0.80, green: 0.85, blue: 0.98, alpha: 1)
        }
        let ink = UIColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)
        // Outlined pixel lane studs show the upper route descending onto the roof cleanly.
        for i in 0..<5 {
            let dx = CGFloat(i * 12)
            for offsetY in [CGFloat(31 - i * 6), CGFloat(-9)] {
                let outline = SKSpriteNode(color: ink, size: CGSize(width: 9, height: 7))
                outline.anchorPoint = .zero
                outline.position = CGPoint(x: x + dx - 1, y: roofY + offsetY - 1)
                outline.zPosition = 11.9
                root.addChild(outline)
                let pixel = SKSpriteNode(color: accent, size: CGSize(width: 7, height: 5))
                pixel.anchorPoint = .zero
                pixel.position = CGPoint(x: x + dx, y: roofY + offsetY)
                pixel.zPosition = 12
                root.addChild(pixel)
            }
        }
    }
}
