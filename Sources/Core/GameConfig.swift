import CoreGraphics
import Foundation

/// Central gameplay, physics, and coordinate-system constants for Verge.
///
/// SpriteKit uses a Y-up coordinate system. Logical viewport height is fixed at
/// `worldHeight` (320 pt) with a base width of `baseWorldWidth` (480 pt); wider
/// landscape screens dynamically expand the visible horizontal span.
public enum GameConfig {
    // MARK: - World & Tile Geometry

    public static let worldHeight: CGFloat = 320
    public static let baseWorldWidth: CGFloat = 480
    public static let tileSize: CGFloat = 16
    public static let decSize: CGFloat = 20
    public static let abyssY: CGFloat = -164

    /// Accumulated SpriteKit z (`SKView.ignoresSiblingOrder`). Foreground debris peaks near 42;
    /// weather sits just above that debris so rain and snow still cover roofs, while the runner
    /// and overhead beams stay in front for silhouette and slide readability. Hit flash stays at 120.
    public static let weatherZ: CGFloat = 44
    public static let playerZ: CGFloat = 50
    public static let overheadObstacleZ: CGFloat = 56

    // MARK: - Original Canabalt Player Physics (Y-up SpriteKit units)

    public static let initialVelocityX: CGFloat = 150
    public static let maxVelocityX: CGFloat = 1000
    public static let gravity: CGFloat = 1200
    public static let maxJumpSpeed: CGFloat = 360
    public static let dragX: CGFloat = 640
    public static let baseJumpHoldLimitMax: TimeInterval = 0.35
    public static let playerWidth: CGFloat = 16
    public static let playerHeight: CGFloat = 18
    public static let slideHeight: CGFloat = 10
    public static let stumbleFallDuration: TimeInterval = 0.16

    // MARK: - Modded Movement & Game Feel

    public static let coyoteTime: TimeInterval = 0.10
    public static let jumpBufferTime: TimeInterval = 0.12
    public static let doubleJumpVelocity: CGFloat = 340
    public static let slideDuration: TimeInterval = 0.58
    public static let slideCooldown: TimeInterval = 0.10
    public static let fastFallVelocity: CGFloat = -560

    // MARK: - Perfect Edge Jump, Dash/Surge & Combo

    public static let perfectEdgeWindow: CGFloat = 32
    public static let perfectBoostX: CGFloat = 22
    public static let dashDuration: TimeInterval = 0.22
    public static let dashSpeedBoost: CGFloat = 280
    public static let dashMinEnergy: Double = 0.5
    public static let dashEnergyCost: Double = 0.5
    /// Endless-only: energy returned per ordinary breakable obstacle smashed by a deliberate dash.
    public static let dashSmashRefundPerObstacle: Double = 0.08
    /// Endless-only: total smash refund one dash can return. Must stay strictly below `dashEnergyCost`
    /// so smashing can never pay for the next dash.
    public static let dashSmashRefundCapPerDash: Double = 0.20
    public static let perfectEnergyGain: Double = 0.28
    public static let slideEnergyGain: Double = 0.18
    public static let passiveEnergyRate: Double = 0.03
    public static let comboDecayTime: TimeInterval = 4.5

    // MARK: - Flight & Hit-Driven Outfit Shedding

    public static let flightDuration: TimeInterval = 2.6
    public static let flightMinEnergy: Double = 1.0
    public static let flightEnergyCost: Double = 1.0
    public static let flightCruiseY: CGFloat = 242
    public static let flightMinY: CGFloat = 68
    public static let flightMaxY: CGFloat = 276
    public static let flightClimbSpeed: CGFloat = 360
    public static let flightDescendSpeed: CGFloat = 290
    /// How fast vertical speed follows the climb/descend target (per second). Higher = snappier.
    public static let flightSteerResponse: CGFloat = 18
    /// Fastest change of vertical speed while steering (units/s²). Caps the jerk of a press or lift
    /// without slowing the response once the target speed is near.
    public static let flightSteerAccel: CGFloat = 2600
    /// A press shorter than this still climbs for this long, so quick taps read as a nudge upward.
    public static let flightTapClimbDuration: TimeInterval = 0.10
    /// After a climb is released the runner holds its height this long before descending.
    public static let flightLevelHoldDuration: TimeInterval = 0.14
    /// Seconds to blend from the takeoff rise into steering once the finger takes over.
    public static let flightRiseHandoff: TimeInterval = 0.15
    /// Lip height that can be skimmed without a wall bump. Larger values popped the runner onto roofs.
    public static let flightWallVaultTolerance: CGFloat = 6
    /// Extra downward reach used to decide whether a roof edge can be landed on instead of bumped.
    public static let flightRoofEdgeReach: CGFloat = 14
    /// Longest forward look for a roof when flight ends over a gap, measured at flight speed.
    public static let flightExitLookahead: TimeInterval = 0.6
    /// Safety cap on the post-flight height hold. The hold itself lasts only as long as the
    /// slowed runner needs to reach a roof that was inside the look-ahead, and it ends as soon
    /// as the feet are over that roof. One second was too short: flight ends near 520 and the
    /// runner drops back near 150, so a roof still inside the look-ahead could be missed.
    public static let flightExitGlideMax: TimeInterval = 2.4
    public static let flightRiseDuration: TimeInterval = 0.55
    public static let flightWarningDuration: TimeInterval = 0.6
    public static let flightGlideDuration: TimeInterval = 0.25
    public static let flightSpeedBoost: CGFloat = 200
    /// Pay is one tenth of the old point values, so a good run reads as a day's wage
    /// instead of a five-figure bonus. Distance pays $1 every 10 m.
    public static let salaryMetersPerDollar: Int = 10
    public static let doubleJumpPay: Int = 2
    public static let perfectJumpPay: Int = 5
    public static let dashPay: Int = 8
    public static let smashPay: Int = 4
    public static let flightPay: Int = 15
    public static let slidePay: Int = 6
    public static let bombSmashPay: Int = 8
    public static let flightPickupScore: Int = 5
    public static let dignityPayIntact: Int = 15
    public static let dignityPayScuffed: Int = 8
    public static let shedInvulnDuration: TimeInterval = 0.45
}
