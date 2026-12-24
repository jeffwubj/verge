import CoreGraphics
import Foundation

/// One city, one ability. Picking up the city's purple-ringed item changes how the
/// runner moves, looks, or survives for a few seconds. Endless runs only.
public enum RunAbility: String, CaseIterable, Equatable {
    /// New York: bigger runner, smashes ordinary low obstacles.
    case grow
    /// Tokyo: half-height runner who walks under every beam.
    case shrink
    /// Los Angeles: the whole world plays back slower.
    case slowMotion
    /// San Francisco: every landing bounces.
    case springShoes
    /// London: slow fall while airborne.
    case umbrellaGlide
    /// Barcelona: two air jumps instead of one.
    case tripleJump
    /// Beijing: the briefcase continuously blocks stumbles and wall hits, and repels the chasing boss.
    case briefcaseGuard
    /// Shanghai: nearby dollars fly to the runner.
    case magnet
    /// Bangkok: faster run with the jump arc kept the same shape.
    case rush

    public static func ability(for city: GameCity) -> RunAbility {
        switch city {
        case .newYork: return .grow
        case .tokyo: return .shrink
        case .losAngeles: return .slowMotion
        case .sanFrancisco: return .springShoes
        case .london: return .umbrellaGlide
        case .barcelona: return .tripleJump
        case .beijing: return .briefcaseGuard
        case .shanghai: return .magnet
        case .bangkok: return .rush
        }
    }

    /// Wall-clock seconds the effect lasts.
    public var duration: TimeInterval {
        switch self {
        case .grow, .shrink: return 9
        case .springShoes, .tripleJump: return 10
        case .slowMotion: return 7
        case .umbrellaGlide: return 12
        case .briefcaseGuard: return 12
        case .magnet: return 16
        case .rush: return 6
        }
    }

    /// Simulation speed while the ability runs. Only slow motion changes it.
    public var timeScale: Double { self == .slowMotion ? 0.6 : 1 }

    /// Runner sprite and hitbox scale. Grow keeps the normal hitbox on purpose:
    /// a bigger collision box would turn the reward into a punishment under beams.
    public var visualScale: CGFloat {
        switch self {
        case .grow: return 1.4
        case .shrink: return 0.55
        default: return 1
        }
    }

    public var hitboxScale: CGFloat { self == .shrink ? 0.55 : 1 }
    public var smashesLowObstacles: Bool { self == .grow }
    public var airJumps: Int { self == .tripleJump ? 2 : 1 }
    public var glides: Bool { self == .umbrellaGlide }
    public var bouncesOnLanding: Bool { self == .springShoes }
    public static let springBounceSpeed = GameConfig.maxJumpSpeed * 0.92
    public static let springBounceAirJumps = 2
    public var blocksHits: Bool { self == .briefcaseGuard }
    public var blocksOneHit: Bool { self == .briefcaseGuard }
    public var repelsChaseBoss: Bool { self == .briefcaseGuard }
    public var pullsDollars: Bool { self == .magnet }
    /// Rush raises speed, jump and gravity together so arcs keep their shape.
    public var rushScale: CGFloat { self == .rush ? 1.2 : 1 }

    public static let pickupNoticeDuration: TimeInterval = 2.5

    /// The HUD warns the player this long before the effect ends.
    public static let endingWarning: TimeInterval = 1.5
    /// Magnet reach in world points, and how fast a pulled dollar closes the gap.
    public static let magnetRadius: CGFloat = 150
    public static let magnetPullSpeed: CGFloat = 520
}

/// Places one ability item per stretch of endless road, on wide clean roofs.
public enum AbilityItemPlanner {
    /// No ability items before the first district ends.
    public static let firstMeters = 400
    /// At most one ability item per district. Dollars stay on the roofs in between.
    public static let spacingMeters = CityDistrictCatalog.metersPerDistrict
    public static let itemSize: CGFloat = 22

    /// Returns the item rect when this roof can host the city's ability item.
    public static func plan(
        seed: UInt64,
        chunkRect: CGRect,
        roofY: CGFloat,
        obstacles: [CGRect],
        meters: Int,
        lastPlacedMeters: Int?
    ) -> CGRect? {
        guard meters >= firstMeters else { return nil }
        if let last = lastPlacedMeters, meters - last < spacingMeters { return nil }
        // A clean, wide roof: the player should see the item early and reach it without a trick.
        guard obstacles.isEmpty, chunkRect.width >= 260, abs(chunkRect.maxY - roofY) < 1 else { return nil }
        var state = seed == 0 ? 1 : seed
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let jitter = (CGFloat(state % 1001) / 1000 - 0.5) * 40
        let x = chunkRect.midX + jitter
        // Floats a little above the roof so it is not mistaken for a floor obstacle.
        return CGRect(x: x - itemSize / 2, y: roofY + 4, width: itemSize, height: itemSize)
    }
}
