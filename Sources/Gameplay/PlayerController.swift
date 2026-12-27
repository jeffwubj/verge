import CoreGraphics
import Foundation

/// Cause of a player death, used for epitaphs, audio cues, and visual feedback.
public enum DeathReason: String, Equatable {
    case wall
    case fall
    case bomb
    case bossProjectile
    case cityCast
    /// Caught from behind by the boss in a suit during an endless chase.
    case bossCatch
    /// Missed the boat and went into the canal. Not a fall off the building.
    case water
}

/// Fine-grained visual/physics death choreography key so subway hits and electrocution
/// get unmistakable outros while preserving `DeathReason` localization and telemetry.
public enum DeathVisualCause: String, Equatable {
    case wall
    case fall
    case bomb
    case water
    case bossProjectile
    case cityCast
    case bossCatch
    case subwayExpress
    case thirdRail

    public static func from(_ reason: DeathReason) -> DeathVisualCause {
        switch reason {
        case .wall:           return .wall
        case .fall:           return .fall
        case .bomb:           return .bomb
        case .water:          return .water
        case .bossProjectile: return .bossProjectile
        case .cityCast:       return .cityCast
        case .bossCatch:      return .bossCatch
        }
    }
}

/// Per-frame player control snapshot fed into `PlayerController.advance(...)`.
public struct PlayerInput: Equatable {
    public var jumpHeld: Bool
    public var jumpJustPressed: Bool
    public var slideHeld: Bool
    public var slideJustPressed: Bool
    public var dashJustPressed: Bool
    public var flightJustPressed: Bool

    public init(
        jumpHeld: Bool = false,
        jumpJustPressed: Bool = false,
        slideHeld: Bool = false,
        slideJustPressed: Bool = false,
        dashJustPressed: Bool = false,
        flightJustPressed: Bool = false
    ) {
        self.jumpHeld = jumpHeld
        self.jumpJustPressed = jumpJustPressed
        self.slideHeld = slideHeld
        self.slideJustPressed = slideJustPressed
        self.dashJustPressed = dashJustPressed
        self.flightJustPressed = flightJustPressed
    }
}

/// A launch zone on a roof. Landing here during a deliberate airborne fast-fall bounces the runner.
public struct CanopyBouncePad: Equatable {
    public let id: Int
    public let minX: CGFloat
    public let maxX: CGFloat
    public let roofY: CGFloat

    public init(id: Int, minX: CGFloat, maxX: CGFloat, roofY: CGFloat) {
        self.id = id
        self.minX = minX
        self.maxX = maxX
        self.roofY = roofY
    }
}

/// Discrete gameplay events emitted by `PlayerController` during simulation steps.
public enum PlayerEvent: Equatable {
    case jumped(isDouble: Bool, isPerfect: Bool)
    /// A deliberate fast-fall landed on canopy pad `id` and launched the runner.
    case canopyBounced(id: Int)
    case landed(hard: Bool, impactSpeed: CGFloat)
    case footstep(onCrane: Bool)
    case stumbled
    case slideStarted
    case slideEnded
    case dashStarted
    case smashedObstacle
    case flightStarted
    case flightEnded
    case flightWallBump
    case outfitShed(stage: Int)
    case shieldSaved
    case springBounced
    case died(reason: DeathReason)
}

/// Discrete terrain interaction events emitted via `PlayerController.onTerrainEvent`.
public enum TerrainEvent: Equatable {
    case enteredSlope(uphill: Bool)
    case kickerBoost
    case apexLaunch
    case enteredWater(impactSpeed: CGFloat)
    case exitedWater
    case dolphinLeaped
    case diveStarted
    case diveEnded
    case hydroDash
}

/// Pure-simulation Verge player physics and moveset controller.
///
/// Uses SpriteKit **Y-up** coordinates:
/// - Gravity subtracts from `velocity.y`; jumping applies positive `velocity.y`.
/// - `position` is the **center** of the physics hitbox (`frame` / `hitbox`).
public final class PlayerController {
    // MARK: - Tuning Constants

    private static let maxFrameDt: TimeInterval = 1.0 / 20.0
    private static let maxSubstepDisplacement: CGFloat = 8.0
    private static let autoStepTolerance: CGFloat = 6.0
    private static let dashVaultTolerance: CGFloat = 24.0
    private static let minJumpHoldLimit: TimeInterval = 0.12
    private static let initialJumpHoldThreshold: TimeInterval = 0.08
    private static let initialJumpVelocityScale: CGFloat = 0.65
    private static let maxSlideHoldOverrun: TimeInterval = 0.35
    private static let stumbleFrameCount: Double = 11.0
    private static let pixelsPerMeter: CGFloat = 10.0
    private static let collisionInset: CGFloat = 0.5
    private static let sweptFaceTolerance: CGFloat = 6.0
    private static let deathMaxFallSpeed: CGFloat = 1000.0
    private static let obstacleStumbleSpeedFactor: CGFloat = 0.7
    // The first mistake and a follow-up hit during recovery should leave enough
    // speed and control to reach the next safe landing.
    private static let earlyObstacleStumbleSpeedFactor: CGFloat = 0.82
    private static let recoveryObstacleStumbleSpeedFactor: CGFloat = 0.84
    private static let earlyRecoveryStumbleDurationScale: Double = 0.75
    private static let recoveryStumbleDurationScale: Double = 0.85

    // MARK: - Public Simulation State

    /// Center of the physics hitbox in world space (Y-up).
    public private(set) var position: CGPoint = .zero
    public private(set) var velocity: CGPoint = .zero
    public private(set) var size: CGSize = CGSize(
        width: GameConfig.playerWidth,
        height: GameConfig.playerHeight
    )

    public var hitbox: CGRect {
        CGRect(
            x: position.x - size.width * 0.5,
            y: position.y - size.height * 0.5,
            width: size.width,
            height: size.height
        )
    }

    /// Alias of `hitbox` for callers using standard geometry naming.
    public var frame: CGRect { hitbox }

    public private(set) var isOnFloor: Bool = false
    public private(set) var isSliding: Bool = false
    public private(set) var isFastFalling: Bool = false
    public private(set) var isDashing: Bool = false
    public private(set) var isFlying: Bool = false
    public private(set) var isStumbling: Bool = false
    public private(set) var isDead: Bool = false
    public private(set) var isOnSlope: Bool = false
    public private(set) var currentSlopeAngle: CGFloat = 0
    public private(set) var isSwimming: Bool = false
    public private(set) var isDiving: Bool = false
    public var isHydroDashing: Bool { hydroDashTimer > 0 && isSwimming }
    public private(set) var activeSwimWater: SwimWaterVolume?
    public private(set) var swimSubmergeDepth: CGFloat = 0
    /// Optional callback for slope/swim terrain events without changing `PlayerEvent`.
    public var onTerrainEvent: ((TerrainEvent) -> Void)?
    /// Set by the scene when the runner is on a crane surface to switch footstep SFX.
    public var onCrane: Bool = false
    private var cityRouteBoostTimer: TimeInterval = 0
    private var cityRouteMinSpeed: CGFloat = 0
    private var cityPlatforms: [CGRect] = []
    private var slopeSurfaces: [SlopeSurface] = []
    private var swimWaters: [SwimWaterVolume] = []
    private var activeSlopeSurface: SlopeSurface?
    private var slopeEntrySpeed: CGFloat = GameConfig.initialVelocityX
    private var swimBaseSpeed: CGFloat = GameConfig.initialVelocityX
    private var preSwimSpeed: CGFloat = GameConfig.initialVelocityX
    private var hydroDashTimer: TimeInterval = 0
    private var dolphinLeapCooldown: TimeInterval = 0

    public func setCityPlatforms(_ platforms: [CGRect]) { cityPlatforms = platforms }
    public func setSlopeSurfaces(_ surfaces: [SlopeSurface]) { slopeSurfaces = surfaces }
    public func setSwimWaters(_ waters: [SwimWaterVolume]) { swimWaters = waters }

    /// Forgiving Option A oncoming express hit: consumes shield or sheds an outfit/stumbles,
    /// then bounces the runner safely upward above `liftY` with brief invulnerability. Never kills.
    public func applySubwayBounce(liftY: CGFloat) -> [PlayerEvent] {
        guard !isDead, !isFlying else { return [] }
        var events: [PlayerEvent] = []
        if shieldCharges > 0 || activeAbility?.blocksHits == true || abilityGuardCharges > 0 {
            lastGuardWasAbility = shieldCharges == 0
            if shieldCharges > 0 {
                shieldCharges -= 1
            } else if activeAbility?.blocksHits != true {
                abilityGuardCharges -= 1
            }
            shieldInvulnTimer = 0.85
            events.append(.shieldSaved)
        } else if !isDashing && shedInvulnTimer <= 0 {
            tryShedOutfit(events: &events)
            triggerStumble()
            events.append(.stumbled)
        }
        let targetCenterY = liftY + size.height * 0.5
        if position.y < targetCenterY {
            position.y = targetCenterY
        }
        velocity.y = max(velocity.y, 290)
        isOnFloor = false
        airJumpsRemaining = max(airJumpsRemaining, 1)
        shedInvulnTimer = max(shedInvulnTimer, 0.75)
        return events
    }

    /// Launches the runner upward from an L0 subway steam grate onto L1 car roofs or L2 catwalks.
    public func applySteamBoost(velocityY: CGFloat) {
        guard !isDead, !isFlying else { return }
        velocity.y = max(velocity.y, velocityY)
        isOnFloor = false
        coyoteTimer = 0
        airJumpsRemaining = max(airJumpsRemaining, 1)
    }

    /// Lethal oncoming express train impact in the subway: shield or briefcase guard saves & lifts;
    /// otherwise the runner is struck and the run ends.
    public func applySubwayExpressHit(liftY: CGFloat) -> [PlayerEvent] {
        guard !isDead, !isFlying else { return [] }
        if shieldInvulnTimer > 0 || shedInvulnTimer > 0 {
            position.y = max(position.y, liftY + size.height * 0.5)
            velocity.y = max(velocity.y, 260)
            return []
        }
        if shieldCharges > 0 || activeAbility?.blocksHits == true || abilityGuardCharges > 0 {
            lastGuardWasAbility = shieldCharges == 0
            if shieldCharges > 0 {
                shieldCharges -= 1
            } else if activeAbility?.blocksHits != true {
                abilityGuardCharges -= 1
            }
            shieldInvulnTimer = 0.85
            position.y = max(position.y, liftY + size.height * 0.5)
            velocity.y = max(velocity.y, 320)
            isOnFloor = false
            airJumpsRemaining = max(airJumpsRemaining, 1)
            return [.shieldSaved]
        }
        return kill(reason: .wall, visualCause: .subwayExpress)
    }

    /// Lethal live third-rail shock on L0: shield or briefcase guard absorbs & pops upward;
    /// otherwise the runner is electrocuted and the run ends.
    public func applySubwayShock() -> [PlayerEvent] {
        guard !isDead, !isFlying else { return [] }
        if shieldInvulnTimer > 0 || shedInvulnTimer > 0 { return [] }
        if shieldCharges > 0 || activeAbility?.blocksHits == true || abilityGuardCharges > 0 {
            lastGuardWasAbility = shieldCharges == 0
            if shieldCharges > 0 {
                shieldCharges -= 1
            } else if activeAbility?.blocksHits != true {
                abilityGuardCharges -= 1
            }
            shieldInvulnTimer = 0.85
            velocity.y = max(velocity.y, 320)
            isOnFloor = false
            airJumpsRemaining = max(airJumpsRemaining, 1)
            return [.shieldSaved]
        }
        return kill(reason: .wall, visualCause: .thirdRail)
    }

    /// Launches from a city route prop; the usual collision and abyss rules still apply.
    public func launchCityRoute(vertical: CGFloat, horizontalBoost: CGFloat, glide: TimeInterval) {
        guard !isDead, !isFlying else { return }
        if isDashing { endDash() }
        velocity.y = max(velocity.y, vertical)
        velocity.x = min(effectiveMaxVelocityX + horizontalBoost, velocity.x + horizontalBoost)
        cityRouteMinSpeed = velocity.x
        cityRouteBoostTimer = 0.55
        flightGlideTimer = max(flightGlideTimer, glide)
        isOnFloor = false
        isFastFalling = false
        jumpHoldTimer = -1
        coyoteTimer = 0
    }

    public private(set) var airJumpsRemaining: Int = 1
    public private(set) var energy: Double = 0
    public private(set) var coyoteTimer: TimeInterval = 0
    public private(set) var jumpBufferTimer: TimeInterval = 0
    public private(set) var dashTimer: TimeInterval = 0
    public private(set) var slideTimer: TimeInterval = 0
    public private(set) var distanceMeters: Int = 0
    public private(set) var epitaphKey: String = DeathReason.fall.rawValue

    // MARK: - Additional Exposed State for Visuals / Audio

    public private(set) var deathReason: DeathReason?
    public private(set) var deathVisualCause: DeathVisualCause?
    public private(set) var deathElapsed: TimeInterval = 0
    /// World bottom-center position of the chasing boss when he catches and hoists the runner overhead.
    public private(set) var bossCatchAnchor: CGPoint?
    private var thirdRailCollapseTriggered: Bool = false
    /// Water surface the runner sank under. Nil unless the death was a canal miss.
    public private(set) var waterSurfaceY: CGFloat?
    /// 0 at the splash, 1 once the body has sunk under the canal.
    public var waterSinkProgress: CGFloat {
        guard deathReason == .water, let surface = waterSurfaceY else { return 0 }
        let submerged = Self.waterRestY(surface: surface)
        let span = max(8, surface - submerged)
        return min(1, max(0, (surface - position.y) / span))
    }
    /// Where the body stops: far enough under the surface that the sprite is hidden.
    static func waterRestY(surface: CGFloat) -> CGFloat {
        surface - 26
    }
    public private(set) var stumbleTimer: TimeInterval = 0
    public private(set) var jumpHoldTimer: TimeInterval = -1
    public private(set) var jumpHoldLimit: TimeInterval = 0
    public private(set) var doubleJumpCounter: Int = 0
    public private(set) var dashCounter: Int = 0
    public private(set) var lastJumpWasPerfect: Bool = false
    public private(set) var startX: CGFloat = 0

    public private(set) var flightTimer: TimeInterval = 0
    public private(set) var flightElapsed: TimeInterval = 0
    public private(set) var flightCounter: Int = 0
    public private(set) var flightGlideTimer: TimeInterval = 0
    public private(set) var flightWallBumpTimer: TimeInterval = 0
    public var isFlightWarning: Bool { isFlying && flightTimer <= GameConfig.flightWarningDuration }
    public private(set) var outfitStage: Int = 0
    public private(set) var shedInvulnTimer: TimeInterval = 0
    /// Run-wide city/theme modifiers. Defaults to identity (`1.0` scales, all flags `false`).
    public var modifiers: RunModifiers = RunModifiers(city: .beijing, theme: .day)
    /// City ability currently in effect. The scene sets it on pickup and clears it when the timer ends.
    public private(set) var activeAbility: RunAbility?
    /// Briefcase guard: stays active (> 0) for the full duration of the Beijing ability.
    public private(set) var abilityGuardCharges: Int = 0
    /// Set when the briefcase, not the theme shield, blocked the last hit. The scene reads it for the callout.
    public private(set) var lastGuardWasAbility = false
    /// True while the runner's hitbox is shrunk below standing height.
    public var isShrunk: Bool { activeAbility?.hitboxScale ?? 1 < 1 }
    /// Sprite scale for the active ability. Grow changes only the look, not the hitbox.
    public var abilityVisualScale: CGFloat { activeAbility?.visualScale ?? 1 }
    private var rushScale: CGFloat { activeAbility?.rushScale ?? 1 }
    /// Standing height for the current ability. Sliding still drops to `slideHeight`.
    private var standingHeight: CGFloat { GameConfig.playerHeight * (activeAbility?.hitboxScale ?? 1) }

    /// Starts or ends an ability. Feet stay planted when the hitbox height changes.
    public func setAbility(_ ability: RunAbility?) {
        let feet = hitbox.minY
        let wasShrunk = isShrunk
        let previousRushScale = rushScale
        let hadExtraJumps = activeAbility == .tripleJump || activeAbility == .springShoes
        activeAbility = ability
        let nextRushScale = rushScale
        if nextRushScale != previousRushScale {
            let ratio = nextRushScale / previousRushScale
            velocity.x = min(effectiveMaxVelocityX, max(0, velocity.x * ratio))
            if isDashing {
                dashBaseVelocityX = min(effectiveMaxVelocityX, max(0, dashBaseVelocityX * ratio))
            }
            if !isOnFloor && !isFlying && !isDashing {
                velocity.y *= ratio
            }
        }
        abilityGuardCharges = ability?.blocksHits == true ? 1 : 0
        if ability == .tripleJump {
            airJumpsRemaining = RunAbility.tripleJump.airJumps
        } else if hadExtraJumps, activeAbility != .springShoes {
            airJumpsRemaining = min(airJumpsRemaining, 1)
        } else if !isSliding, !isOnFloor {
            airJumpsRemaining = max(airJumpsRemaining, 1)
        }
        guard !isSliding else { return }
        size.height = standingHeight
        if isOnFloor || wasShrunk != isShrunk {
            position.y = feet + size.height * 0.5
        }
    }
    /// Optional typhoon wind horizontal speed bias applied by `GameScene`, clamped to `-0.18...0.18`.
    public var windSpeedBias: CGFloat = 0 {
        didSet {
            let clamped = min(max(windSpeedBias, -0.18), 0.18)
            if windSpeedBias != clamped {
                windSpeedBias = clamped
            }
        }
    }
    /// Set by the scene at run start. Daily keeps the original acceleration and rewards.
    public var endlessPacingEnabled = false
    /// Set each frame by the scene while the runner is on a downhill slope roof.
    /// The slide does not time out, and ordinary slide input is unchanged when this is false.
    public var forcedSlide = false

    /// Endless-mode gate for the capped dash-smash refund. Set explicitly by the scene from the
    /// live run mode; daily runs leave it `false` and keep legacy behavior.
    public var dashSmashRefundEnabled: Bool = false
    /// Energy returned by obstacle smashes during the current dash (legacy refund included).
    public private(set) var dashSmashRefundTotal: Double = 0
    /// Obstacles already credited during the current dash.
    private var dashSmashRefundedObstacles: Set<UUID> = []
    public private(set) var shieldCharges: Int = 0
    public private(set) var shieldInvulnTimer: TimeInterval = 0
    public var effectivePerfectEdgeWindow: CGFloat {
        GameConfig.perfectEdgeWindow * CGFloat(modifiers.perfectEdgeWindowScale)
    }
    public var isDashReady: Bool { energy >= GameConfig.dashMinEnergy }
    public var isFlightReady: Bool { energy >= GameConfig.flightMinEnergy }

    /// Animation/SFX speed tier matching original Canabalt thresholds (`1...4`).
    public var speedTier: Int {
        if velocity.x < 150 { return 1 }
        if velocity.x < 300 { return 2 }
        if velocity.x < 550 { return 3 }
        return 4
    }

    // MARK: - Internal Timers & Bookkeeping

    private var slideCooldownTimer: TimeInterval = 0
    /// A jump left a slide while the swipe was still down. That held swipe does not dive or
    /// re-slide until it is released, so the jump that interrupted it keeps its arc.
    private var slideHoldInterruptedByJump = false
    private var dashHangTimer: TimeInterval = 0
    private var maxFallTimer: TimeInterval = 0
    private var footstepTimer: TimeInterval = 0
    private var dashBaseVelocityX: CGFloat = 0
    private var flightBaseVelocityX: CGFloat = 0
    private var flightWallBumpCooldown: TimeInterval = 0
    /// True while the runner is still pressed against the wall that caused the last bump.
    private var flightWallBumpCooldownActive: Bool = false
    private var flightTakeoffY: CGFloat = 0
    private var flightEndedThisStep: Bool = false
    /// Horizontal speed the flight had before a wall stopped it. Given back once the runner is clear.
    private var flightWallHeldSpeed: CGFloat = 0
    /// Remaining climb time granted by a quick tap, so taps shorter than a frame still steer.
    private var flightTapClimbTimer: TimeInterval = 0
    /// True while the finger is climbing (held or inside a tap).
    private var flightClimbing: Bool = false
    /// True once the finger has climbed after takeoff; only then does a release descend.
    private var flightSteeredSinceTakeoff: Bool = false
    /// Time since the climb was released. Drives the short level hold before descent.
    private var flightReleaseTimer: TimeInterval = 0
    /// Vertical speed at the moment steering took over from the takeoff rise, and the handoff clock.
    private var flightHandoffVy: CGFloat = 0
    private var flightHandoffTimer: TimeInterval = 0
    /// Roof the runner is skimming while flying. Steering down settles onto it and flies off its edge.
    private var flightSkimRoof: CGRect?
    /// Set when flight ends over a gap with a roof in reach; the glide holds height until the runner is over it.
    private var flightExitRoofAhead: Bool = false
    private var coyotePerfectEligible: Bool = false
    /// A catwalk catches descending feet only after a deliberate launch.
    var splitRoute: SplitRoute?
    private var routeJumpStart: CGFloat?
    private var consumingBounceSwipe = false
    /// Launch zones armed by the canopy system. Empty leaves landing physics untouched.
    private var canopyPads: [CanopyBouncePad] = []
    /// Upward launch speed applied by a canopy bounce.
    public var canopyBounceVelocity: CGFloat = 480

    /// Replaces the armed canopy pads. The scene refreshes this every frame.
    public func setCanopyPads(_ pads: [CanopyBouncePad]) {
        canopyPads = pads
    }

    // MARK: - Initialization & Reset

    public init(startPosition: CGPoint = .zero) {
        reset(at: startPosition)
    }

    private var speedMultiplier: CGFloat {
        let clampedWind = min(max(windSpeedBias, -0.18), 0.18)
        return max(0.25, CGFloat(modifiers.speedScale) * (1.0 + clampedWind) * rushScale)
    }

    private var effectiveMaxVelocityX: CGFloat {
        max(GameConfig.initialVelocityX * 0.5, GameConfig.maxVelocityX * speedMultiplier)
    }

    /// Gravity including the rush ability. Rush scales speed, jump and gravity together,
    /// so every arc keeps its shape and gaps stay exactly as jumpable as before.
    private var abilityGravity: CGFloat {
        GameConfig.gravity * rushScale * rushScale
    }

    /// Keeps a grounded runner on a roof or deck that just moved vertically.
    /// A jump has already left the floor, so this does not pull an airborne runner back down.
    public func rideSupport(deltaY: CGFloat) {
        guard !isDead, !isFlying, isOnFloor, deltaY != 0 else { return }
        position.y += deltaY
    }

    #if DEBUG
    /// Parks the runner in the air with almost no speed, for the canal death demo.
    public func debugHang(at point: CGPoint) {
        reset(at: point)
        velocity = CGPoint(x: 28, y: -30)
    }
    #endif

    public func reset(at startPosition: CGPoint) {
        let initialVx = GameConfig.initialVelocityX * CGFloat(modifiers.speedScale)
        startX = startPosition.x
        position = startPosition
        velocity = CGPoint(x: initialVx, y: 0)
        size = CGSize(width: GameConfig.playerWidth, height: GameConfig.playerHeight)

        windSpeedBias = 0
        shieldCharges = modifiers.hasOneTimeShield ? 1 : 0
        shieldInvulnTimer = 0
        clearDashSmashRefund()
        activeAbility = nil
        abilityGuardCharges = 0
        lastGuardWasAbility = false

        isOnFloor = false
        isSliding = false
        isFastFalling = false
        isDashing = false
        isFlying = false
        isStumbling = false
        isDead = false
        isOnSlope = false
        currentSlopeAngle = 0
        isSwimming = false
        isDiving = false
        activeSwimWater = nil
        swimSubmergeDepth = 0
        forcedSlide = false
        onCrane = false

        airJumpsRemaining = 1
        energy = 0
        coyoteTimer = 0
        jumpBufferTimer = 0
        dashTimer = 0
        slideTimer = 0
        distanceMeters = 0
        epitaphKey = DeathReason.fall.rawValue

        deathReason = nil
        deathVisualCause = nil
        deathElapsed = 0
        bossCatchAnchor = nil
        thirdRailCollapseTriggered = false
        waterSurfaceY = nil
        stumbleTimer = 0
        jumpHoldTimer = -1
        jumpHoldLimit = 0
        doubleJumpCounter = 0
        dashCounter = 0
        lastJumpWasPerfect = false

        flightTimer = 0
        flightCounter = 0
        flightGlideTimer = 0
        flightWallBumpTimer = 0
        flightWallBumpCooldown = 0
        flightWallBumpCooldownActive = false
        flightTakeoffY = 0
        flightEndedThisStep = false
        flightTapClimbTimer = 0
        flightClimbing = false
        flightSteeredSinceTakeoff = false
        flightReleaseTimer = 0
        flightHandoffVy = 0
        flightHandoffTimer = 0
        flightSkimRoof = nil
        flightExitRoofAhead = false
        flightWallHeldSpeed = 0
        outfitStage = 0
        shedInvulnTimer = 0
        flightElapsed = 0

        slideCooldownTimer = 0
        slideHoldInterruptedByJump = false
        dashHangTimer = 0
        maxFallTimer = 0
        footstepTimer = 0
        dashBaseVelocityX = initialVx
        flightBaseVelocityX = initialVx
        coyotePerfectEligible = false
        splitRoute = nil
        routeJumpStart = nil
        consumingBounceSwipe = false
        canopyPads = []
        cityPlatforms = []
        slopeSurfaces = []
        swimWaters = []
        activeSlopeSurface = nil
        slopeEntrySpeed = initialVx
        swimBaseSpeed = initialVx
        preSwimSpeed = initialVx
        hydroDashTimer = 0
        dolphinLeapCooldown = 0
        cityRouteBoostTimer = 0
        cityRouteMinSpeed = 0
    }

    // MARK: - Energy Helper

    /// Adds (or subtracts) normalized surge energy, clamped to `0...1`.
    public func addEnergy(_ amount: Double) {
        energy = min(max(energy + amount, 0), 1)
    }

    // MARK: - Main Simulation Step

    /// Advances player physics, moveset state, and swept axis-separated AABB collisions.
    ///
    /// Automatically sub-steps high-speed motion (e.g. Surge Dash) to avoid tunneling.
    @discardableResult
    public func advance(
        dt: TimeInterval,
        input: PlayerInput,
        solidRects: [CGRect],
        isNearTakeoffEdge: Bool
    ) -> [PlayerEvent] {
        let clampedDt = min(max(dt, 0), Self.maxFrameDt)
        guard clampedDt > 0 else { return [] }

        var events: [PlayerEvent] = []
        flightEndedThisStep = false

        if isDead {
            stepDead(dt: clampedDt)
            return events
        }

        let dashBoost = (isDashing || isFlying) ? 0 : GameConfig.dashSpeedBoost * (input.dashJustPressed ? 1 : 0)
        let flightBoost = isFlying ? 0 : GameConfig.flightSpeedBoost * (input.flightJustPressed ? 1 : 0)
        let estimatedMove = max(
            abs(velocity.x) + dashBoost + flightBoost,
            max(abs(velocity.y), abs(GameConfig.fastFallVelocity))
        ) * CGFloat(clampedDt)

        let steps = max(1, Int(ceil(estimatedMove / Self.maxSubstepDisplacement)))
        let stepDt = clampedDt / Double(steps)

        for stepIndex in 0..<steps {
            let stepInput: PlayerInput
            if stepIndex == 0 {
                stepInput = input
            } else {
                stepInput = PlayerInput(
                    jumpHeld: input.jumpHeld,
                    jumpJustPressed: false,
                    slideHeld: input.slideHeld,
                    slideJustPressed: false,
                    dashJustPressed: false,
                    flightJustPressed: false
                )
            }

            let stepEvents = stepOnce(
                dt: stepDt,
                input: stepInput,
                solidRects: solidRects,
                isNearTakeoffEdge: isNearTakeoffEdge
            )
            events.append(contentsOf: stepEvents)
            if isDead {
                break
            }
        }

        return events
    }

    // MARK: - Obstacle & Death Interactions

    /// Applies an obstacle collision result.
    ///
    /// - Dashing or flying smashes right through both `.low` and `.overhead` obstacles.
    /// - Sliding passes safely underneath `.overhead` obstacles.
    /// - Otherwise, the runner stumbles, may shed one outfit stage, and loses a
    ///   conservative amount of horizontal velocity. The first hit and hits while
    ///   recovering retain extra speed so an ordinary mistake has a reachable exit.
    ///
    /// Pass the obstacle's identity to let an enabled endless dash-smash refund credit it
    /// once. Callers without an identity, or with the refund disabled, keep legacy behavior.
    @discardableResult
    public func applyObstacleClip(
        kind: ObstacleKind,
        obstacleID: UUID? = nil,
        isBreakable: Bool = true
    ) -> [PlayerEvent] {
        guard !isDead else { return [] }

        if isDashing || isFlying {
            // Flight smashes never refund; the refund is only for a deliberate right-swipe dash.
            if isDashing {
                let themeRefund = modifiers.smashEnergyRefund
                if dashSmashRefundEnabled, let obstacleID {
                    if isBreakable {
                        addEnergy(awardDashSmashRefund(
                            obstacleID: obstacleID,
                            amount: themeRefund > 0 ? themeRefund : GameConfig.dashSmashRefundPerObstacle
                        ))
                    }
                } else if themeRefund > 0 {
                    addEnergy(themeRefund)
                }
            }
            return [.smashedObstacle]
        }

        if kind == .overhead && isSliding {
            return []
        }

        // Grow: the giant runner smashes ordinary low obstacles like a dash would,
        // without the dash's energy refund.
        if kind == .low, activeAbility?.smashesLowObstacles == true, isBreakable {
            return [.smashedObstacle]
        }

        // Beijing's briefcase continuously takes hits for the full ability duration.
        // The obstacle breaks, the runner keeps pace.
        if activeAbility?.blocksHits == true || abilityGuardCharges > 0 {
            if activeAbility?.blocksHits != true {
                abilityGuardCharges -= 1
            }
            lastGuardWasAbility = true
            return [.shieldSaved]
        }

        let wasRecovering = isStumbling
        var events: [PlayerEvent] = []
        let speedFactor: CGFloat
        if wasRecovering {
            speedFactor = Self.recoveryObstacleStumbleSpeedFactor
        } else if outfitStage == 0 {
            speedFactor = Self.earlyObstacleStumbleSpeedFactor
        } else {
            speedFactor = Self.obstacleStumbleSpeedFactor
        }
        velocity.x = max(
            GameConfig.initialVelocityX * 0.5 * speedMultiplier,
            velocity.x * speedFactor
        )
        triggerStumble()
        events.append(.stumbled)
        tryShedOutfit(events: &events)
        return events
    }

    /// Credits one smash against the current dash's refund budget.
    ///
    /// Returns the energy actually granted: zero when the obstacle was already credited this
    /// dash or the budget is spent. The budget is strictly below `GameConfig.dashEnergyCost`.
    private func awardDashSmashRefund(obstacleID: UUID, amount: Double) -> Double {
        let cap = min(GameConfig.dashSmashRefundCapPerDash, GameConfig.dashEnergyCost.nextDown)
        let remaining = cap - dashSmashRefundTotal
        guard amount > 0, remaining > 0 else { return 0 }
        guard dashSmashRefundedObstacles.insert(obstacleID).inserted else { return 0 }
        let granted = min(amount, remaining)
        dashSmashRefundTotal += granted
        return granted
    }

    private func clearDashSmashRefund() {
        dashSmashRefundTotal = 0
        dashSmashRefundedObstacles.removeAll(keepingCapacity: true)
    }

    /// Returns `true` when a dash or flight smash destroys a bomb instead of killing the runner.
    public func smashBombIfInvulnerable() -> Bool {
        isDashing || isFlying
    }

    /// Terminates the current run with the given reason and contextual epitaph key.
    @discardableResult
    public func kill(
        reason: DeathReason,
        visualCause: DeathVisualCause? = nil,
        epitaphKey override: String? = nil
    ) -> [PlayerEvent] {
        guard !isDead else { return [] }

        let cause = visualCause ?? DeathVisualCause.from(reason)
        isDead = true
        deathReason = reason
        deathVisualCause = cause
        deathElapsed = 0
        thirdRailCollapseTriggered = false
        epitaphKey = override ?? cause.rawValue
        isDashing = false
        isFlying = false
        isSliding = false
        isFastFalling = false
        dashTimer = 0
        clearDashSmashRefund()
        slideTimer = 0
        flightTimer = 0
        flightGlideTimer = 0
        jumpHoldTimer = -1
        jumpBufferTimer = 0
        coyoteTimer = 0

        switch cause {
        case .wall:
            velocity.x = -65
            velocity.y = 115
        case .fall:
            velocity.x *= 0.45
            velocity.y = min(velocity.y, -120)
        case .bomb:
            velocity.x = -155
            velocity.y = 260
        case .water:
            // The canal takes the run. Horizontal speed dies in the water, and the body sinks.
            velocity.x *= 0.35
            velocity.y = -70
        case .bossProjectile:
            velocity.x = -110
            velocity.y = 185
        case .cityCast:
            velocity.x = -125
            velocity.y = 210
        case .bossCatch:
            velocity.x = 0
            velocity.y = 0
        case .subwayExpress:
            velocity.x = -230
            velocity.y = 320
        case .thirdRail:
            velocity.x = 0
            velocity.y = 0
        }

        return [.died(reason: reason)]
    }

    /// Anchors the runner's overhead hoist animation to the chasing boss's feet position.
    public func setBossCatchAnchor(_ bossFeetPos: CGPoint) {
        bossCatchAnchor = bossFeetPos
    }

    /// Ends the run in the canal. `surfaceY` is the water line the body sinks under.
    @discardableResult
    public func drown(surfaceY: CGFloat) -> [PlayerEvent] {
        waterSurfaceY = surfaceY
        return kill(reason: .water, visualCause: .water)
    }

    // MARK: - Single Sub-step

    private func stepDead(dt: TimeInterval) {
        let fdt = CGFloat(dt)
        deathElapsed += dt
        let cause = deathVisualCause ?? deathReason.map(DeathVisualCause.from) ?? .fall

        switch cause {
        case .water:
            // Sink under the surface and stop. A canal death does not keep falling like a gap.
            velocity.x *= CGFloat(pow(0.08, dt))
            position.x += velocity.x * fdt
            position.y += velocity.y * fdt
            if let surface = waterSurfaceY {
                let submerged = Self.waterRestY(surface: surface)
                if position.y < submerged {
                    position.y = submerged
                    velocity.y = 0
                }
            }
        case .bossCatch:
            // Grabbed, hoisted overhead, and dangled above the laughing boss!
            velocity = .zero
            guard let anchor = bossCatchAnchor else { return }
            let grabPos = CGPoint(x: anchor.x + 12, y: anchor.y + 82)
            let overheadPos = CGPoint(x: anchor.x, y: anchor.y + ChaseBossArt.spriteSize.height + 6)
            if deathElapsed < 0.18 {
                let t = CGFloat(deathElapsed / 0.18)
                position.x += (grabPos.x - position.x) * min(1.0, t * 0.45 + 0.15)
                position.y += (grabPos.y - position.y) * min(1.0, t * 0.45 + 0.15)
            } else if deathElapsed < 0.46 {
                let raw = CGFloat((deathElapsed - 0.18) / 0.28)
                let eased = 1.0 - (1.0 - raw) * (1.0 - raw) * (1.0 - raw)
                position.x = grabPos.x + (overheadPos.x - grabPos.x) * eased
                position.y = grabPos.y + (overheadPos.y - grabPos.y) * eased
            } else {
                let laughBob = CGFloat(abs(sin((deathElapsed - 0.22) * 14.0))) * 5.0
                position.x = overheadPos.x
                position.y = overheadPos.y + laughBob
            }
        case .thirdRail:
            // Brief electric freeze-jolt on the rail, then hop and collapse.
            if deathElapsed < 0.34 {
                return
            }
            if !thirdRailCollapseTriggered {
                thirdRailCollapseTriggered = true
                velocity.x = -42
                velocity.y = 125
            }
            velocity.y = max(velocity.y - GameConfig.gravity * fdt, -Self.deathMaxFallSpeed)
            position.x += velocity.x * fdt
            position.y += velocity.y * fdt
        case .wall, .subwayExpress:
            // Crisp impact hang frame before ballistic recoil and drop.
            if deathElapsed < 0.055 {
                return
            }
            velocity.y = max(velocity.y - GameConfig.gravity * fdt, -Self.deathMaxFallSpeed)
            position.x += velocity.x * fdt
            position.y += velocity.y * fdt
        case .bomb, .bossProjectile, .cityCast:
            velocity.y = max(velocity.y - GameConfig.gravity * fdt, -Self.deathMaxFallSpeed)
            position.x += velocity.x * fdt
            position.y += velocity.y * fdt
        case .fall:
            velocity.x *= CGFloat(pow(0.35, dt))
            velocity.y = max(velocity.y - GameConfig.gravity * fdt, -Self.deathMaxFallSpeed)
            position.x += velocity.x * fdt
            position.y += velocity.y * fdt
        }
    }

    private func stepOnce(
        dt: TimeInterval,
        input: PlayerInput,
        solidRects: [CGRect],
        isNearTakeoffEdge: Bool
    ) -> [PlayerEvent] {
        var events: [PlayerEvent] = []
        let fdt = CGFloat(dt)

        // Update passive timers.
        slideCooldownTimer = max(0, slideCooldownTimer - dt)
        if isOnFloor {
            coyoteTimer = GameConfig.coyoteTime
            coyotePerfectEligible = isNearTakeoffEdge
            airJumpsRemaining = activeAbility?.airJumps ?? 1
        } else {
            coyoteTimer = max(0, coyoteTimer - dt)
            if coyoteTimer == 0 {
                coyotePerfectEligible = false
            }
        }

        if input.jumpJustPressed {
            jumpBufferTimer = GameConfig.jumpBufferTime
        } else {
            jumpBufferTimer = max(0, jumpBufferTimer - dt)
        }

        shedInvulnTimer = max(0, shedInvulnTimer - dt)
        shieldInvulnTimer = max(0, shieldInvulnTimer - dt)
        dolphinLeapCooldown = max(0, dolphinLeapCooldown - dt)

        // Passive surge energy recharge when not dashing or flying.
        if !isDashing && !isFlying {
            addEnergy(GameConfig.passiveEnergyRate * modifiers.energyGainScale * dt)
        }

        // 1. Flight activation (100% energy). Takes priority over dash so a full meter
        // is not spent on a simultaneous surge.
        if input.flightJustPressed && !isFlying && energy >= GameConfig.flightMinEnergy {
            if isSwimming {
                exitSwimForFlight()
            }
            beginFlight(events: &events)
        }

        if isSwimming && !isFlying {
            stepSwim(dt: dt, input: input)
            return events
        }

        // Check swim water entry before rooftop physics so plunging into water never triggers fall death.
        if !isFlying && !isDead && tryEnterSwimWater(input: input) {
            stepSwim(dt: dt, input: input)
            return events
        }

        // A swipe has a 0.58s tail. Consume it across substeps until release so it
        // cannot turn a bounce into an immediate fast-fall.
        var input = input
        if input.slideJustPressed || !input.slideHeld { consumingBounceSwipe = false }
        if consumingBounceSwipe { input.slideHeld = false }
        // Releasing the swipe ends the jump's interruption; a new swipe is a fresh command.
        if input.slideJustPressed || !input.slideHeld { slideHoldInterruptedByJump = false }

        // Queue the second gesture on approach, then use the normal dash cost and timer.
        if let route = splitRoute, route.launched, !route.broken, !isFlying, !isDashing,
           position.x >= route.panel.minX - velocity.x * 0.50, position.x <= route.panel.maxX {
            if route.kind == .wall {
                if input.dashJustPressed && isDashReady { route.actionQueued = true }
                if route.actionQueued {
                    input.dashJustPressed = isOnFloor && route.panel.minX - position.x < (velocity.x + GameConfig.dashSpeedBoost) * 0.17
                    if input.dashJustPressed { route.actionQueued = false }
                }
            } else if route.kind == .skylight && input.slideJustPressed {
                route.actionQueued = true
            }
        }

        // 2. Surge Dash activation.
        if input.dashJustPressed && !isDashing && !isFlying && energy >= GameConfig.dashMinEnergy {
            activateDash(solidRects: solidRects, events: &events)
        }

        // 3. Flight vertical steering, cruise, roof skimming & wall bump handling.
        if isFlying {
            stepFlight(dt: dt, input: input, solidRects: solidRects, events: &events)
        }

        if isFlying {
            let meters = max(0, Int((position.x - startX) / Self.pixelsPerMeter))
            if meters > distanceMeters {
                distanceMeters = meters
            }
            return events
        }

        // 4. Horizontal speed & active dash timer.
        if isDashing {
            dashTimer -= dt
            if isOnSlope, let slope = activeSlopeSurface {
                let angle = slope.slopeAngle(atX: position.x)
                currentSlopeAngle = angle
                velocity.y = velocity.x * tan(angle)
            } else {
                velocity.y = 0
            }
            if dashTimer <= 0 {
                endDash()
            }
        } else {
            dashHangTimer = max(0, dashHangTimer - dt)
            let speedMult = speedMultiplier
            let maxVx = effectiveMaxVelocityX
            if isOnSlope, let slope = activeSlopeSurface {
                let angle = slope.slopeAngle(atX: position.x)
                currentSlopeAngle = angle
                if angle < 0 {
                    // Downhill tangent gravity with slide bonus and 1.22x overspeed cap.
                    let slideFactor: CGFloat = isSliding ? 1.35 : 1.0
                    let slopeAccel = -GameConfig.gravity * sin(angle) * 0.85 * slideFactor
                    velocity.x = min(maxVx * 1.22, velocity.x + slopeAccel * fdt)
                    if isSliding {
                        addEnergy(0.14 * dt)
                    }
                } else if angle > 0 {
                    // Gentle uphill deceleration floored so the player never stalls or slides backward.
                    let slopeDecel = GameConfig.gravity * sin(angle) * 0.45
                    let uphillFloor = max(210, slopeEntrySpeed * 0.64)
                    velocity.x = max(min(velocity.x, uphillFloor), velocity.x - slopeDecel * fdt)
                }
            } else {
                let accel = horizontalAcceleration(for: velocity.x / speedMult) * speedMult
                velocity.x = min(maxVx, max(0, velocity.x + accel * fdt))
            }
            if cityRouteBoostTimer > 0 {
                cityRouteBoostTimer = max(0, cityRouteBoostTimer - dt)
                velocity.x = max(velocity.x, cityRouteMinSpeed)
            }
        }

        if let route = splitRoute, route.kind == .canopy, !route.launched, !isDashing, splitBounceFits(route),
           isOnFloor, input.slideJustPressed, route.entry.insetBy(dx: -velocity.x * 0.08, dy: 0).contains(position) {
            if isSliding { endSlide(applyCooldown: false, events: &events) }
            launchSplitBounce(route, events: &events)
            input.slideJustPressed = false
            input.slideHeld = false
        }

        // 5. Slide start / continuation / exit (ground) and fast-fall (air).
        // A swipe a jump interrupted stays quiet until the finger lifts. A fresh swipe, or a
        // forced downhill slide, still acts.
        let heldSwipe = input.slideHeld && !slideHoldInterruptedByJump
        if isOnFloor && !isDashing {
            if !isSliding && (forcedSlide || input.slideJustPressed || heldSwipe) && (forcedSlide || slideCooldownTimer <= 0) {
                beginSlide(events: &events)
            } else if isSliding {
                slideTimer -= dt
                let wantsEnd = (slideTimer <= 0 && !heldSwipe) || slideTimer <= -Self.maxSlideHoldOverrun
                if !forcedSlide && wantsEnd && canStandUp(in: solidRects) {
                    endSlide(applyCooldown: true, events: &events)
                }
            }
        } else if !isOnFloor && !isDashing {
            if (input.slideJustPressed || heldSwipe) && !isFastFalling {
                isFastFalling = true
                jumpHoldTimer = -1
                velocity.y = min(velocity.y, GameConfig.fastFallVelocity)
            }
        }

        // 6. Jump (ground/coyote + buffered) and double jump.
        if !isDashing {
            let canGroundJump = isOnFloor || coyoteTimer > 0
            if jumpBufferTimer > 0 && canGroundJump {
                let isPerfect = isOnFloor ? isNearTakeoffEdge : coyotePerfectEligible
                if isSliding {
                    if canStandUp(in: solidRects) {
                        endSlide(applyCooldown: false, events: &events)
                        // The swipe that was holding the slide must not dive the jump away
                        // or drop straight back into a slide on landing.
                        if input.slideHeld { slideHoldInterruptedByJump = true }
                        performGroundJump(isPerfect: isPerfect, events: &events)
                    }
                } else {
                    performGroundJump(isPerfect: isPerfect, events: &events)
                }
            } else if input.jumpJustPressed && !canGroundJump && airJumpsRemaining > 0 {
                if let route = splitRoute, route.kind != .stamp, route.kind != .canopy, !route.launched,
                   velocity.y < 0, position.x >= route.entry.minX - velocity.x * 0.08,
                   position.x <= route.entry.maxX, hitbox.minY - route.roof.maxY <= 58 {
                    // The previous gap can land inside the paint. Save the fresh
                    // press for touchdown instead of spending it on a double jump.
                    jumpBufferTimer = 0.22
                } else {
                    performDoubleJump(events: &events)
                }
            }

            // Variable-height jump continuation while held.
            if jumpHoldTimer > 0 {
                if input.jumpHeld && !isFastFalling {
                    jumpHoldTimer += dt
                    if jumpHoldTimer > jumpHoldLimit {
                        jumpHoldTimer = -1
                    } else if jumpHoldTimer < Self.initialJumpHoldThreshold {
                        velocity.y = GameConfig.maxJumpSpeed * rushScale * Self.initialJumpVelocityScale
                    } else {
                        velocity.y = GameConfig.maxJumpSpeed * rushScale
                    }
                } else {
                    jumpHoldTimer = -1
                }
            }
        }

        // A tap still clears a low box. Only a sustained press started at the
        // painted fork commits to the high lane. Cap the arc before the wall.
        if let start = routeJumpStart, let route = splitRoute, !route.launched,
           jumpHoldTimer >= Self.initialJumpHoldThreshold, start >= route.entry.minX - velocity.x * 0.10,
           start <= route.entry.maxX + velocity.x * 0.14 {
            route.launched = true
            jumpHoldTimer = -1
            velocity.y = min(GameConfig.maxJumpSpeed, (2 * GameConfig.gravity * CGFloat(modifiers.gravityScale) * 44).squareRoot())
        }

        // 7. Gravity (suspended during horizontal Surge Dash and brief post-dash hang time).
        // After flight, a short glide uses reduced gravity and a gentle downward cap.
        if !isDashing && dashHangTimer <= 0 {
            let gliding = flightGlideTimer > 0
            if gliding {
                flightGlideTimer = max(0, flightGlideTimer - dt)
            }
            // Catching a roof ahead: hold height through the stretched glide instead of sinking into the gap.
            var holdingForRoof = gliding && flightExitRoofAhead && flightGlideTimer > 0
            if holdingForRoof, solidRects.contains(where: {
                hitbox.maxX > $0.minX && hitbox.minX < $0.maxX && $0.maxY <= hitbox.minY + 1
            }) {
                // Over the roof now: stop holding and let the ordinary glide bring the runner down.
                holdingForRoof = false
                flightExitRoofAhead = false
                flightGlideTimer = min(flightGlideTimer, GameConfig.flightGlideDuration)
            }
            if !gliding { flightExitRoofAhead = false }
            let isFloatingFall = velocity.y < 0 && !isFastFalling && !isSliding && !isStumbling
            let fallScale = isFloatingFall ? CGFloat(modifiers.fallSpeedScale) : 1.0
            // Umbrella glide: a slow fall while descending, unless the player deliberately dives.
            let umbrella = activeAbility?.glides == true && velocity.y < 0 && !isFastFalling
            let baseGravity = abilityGravity * CGFloat(modifiers.gravityScale) * fallScale
            let gravity = holdingForRoof ? 0 : (gliding ? baseGravity * 0.28 : (umbrella ? baseGravity * 0.32 : baseGravity))
            let maxFallSpeed: CGFloat
            if isFastFalling {
                maxFallSpeed = GameConfig.fastFallVelocity
            } else if holdingForRoof {
                maxFallSpeed = 0
            } else if gliding {
                maxFallSpeed = -GameConfig.maxJumpSpeed * 0.45 * fallScale
            } else if umbrella {
                maxFallSpeed = -GameConfig.maxJumpSpeed * 0.30 * fallScale
            } else {
                maxFallSpeed = -GameConfig.maxJumpSpeed * fallScale * rushScale
            }
            velocity.y -= gravity * fdt
            if velocity.y < maxFallSpeed {
                velocity.y = maxFallSpeed
            }
        }

        // 8. Axis-separated X integration & left-wall resolution.
        resolveHorizontalMovement(dt: fdt, solidRects: solidRects, events: &events)
        if isDead {
            return events
        }

        // 9. Axis-separated Y integration & floor/ceiling resolution.
        resolveVerticalMovement(
            dt: dt,
            input: input,
            solidRects: solidRects,
            isNearTakeoffEdge: isNearTakeoffEdge,
            events: &events
        )

        // 10. High-fall tracking.
        if !isOnFloor && !isDashing && velocity.y <= -GameConfig.maxJumpSpeed + 1.0 {
            maxFallTimer += dt
        } else if isOnFloor {
            maxFallTimer = 0
        }

        // 11. Footsteps while running on ground.
        if isOnFloor && !isSliding && !isDashing {
            let stepInterval = max(0.15, (1.0 - velocity.x / effectiveMaxVelocityX) * 0.35)
            footstepTimer += dt
            if footstepTimer >= stepInterval {
                footstepTimer = 0
                events.append(.footstep(onCrane: onCrane))
            }
        } else {
            footstepTimer = 0
        }

        // 12. Stumble recovery timer.
        if isStumbling {
            stumbleTimer -= dt
            // In Y-up coordinates, descending past -140? Original Canabalt cleared stumble
            // during fall (Y-down velocity.y > -140 means falling/low ascent -> Y-up velocity.y < 140).
            if stumbleTimer <= 0 || (!isOnFloor && velocity.y < 140) {
                isStumbling = false
                stumbleTimer = 0
            }
        }

        // 13. Distance progression & abyss death.
        let meters = max(0, Int((position.x - startX) / Self.pixelsPerMeter))
        if meters > distanceMeters {
            distanceMeters = meters
        }

        if position.y < GameConfig.abyssY && !isDashing && !isFlying && !isSwimming && !isAboveSwimWater() {
            if shieldCharges > 0 {
                shieldCharges -= 1
                lastGuardWasAbility = false
                position.y = max(position.y, 120)
                velocity.y = GameConfig.maxJumpSpeed * 1.35
                isDead = false
                isFastFalling = false
                isStumbling = false
                stumbleTimer = 0
                maxFallTimer = 0
                jumpHoldTimer = -1
                shieldInvulnTimer = 0.85
                airJumpsRemaining = 1
                events.append(.shieldSaved)
            } else {
                events.append(contentsOf: kill(reason: .fall))
            }
        }

        return events
    }

    // MARK: - Collision Resolution

    private func resolveHorizontalMovement(
        dt: CGFloat,
        solidRects: [CGRect],
        events: inout [PlayerEvent]
    ) {
        let prevMaxX = hitbox.maxX
        position.x += velocity.x * dt

        guard velocity.x > 0 else { return }

        for rect in solidRects {
            let current = hitbox
            // Slightly inset vertically so resting cleanly on a floor doesn't trigger a wall hit.
            let verticalCheck = current.insetBy(dx: 0, dy: Self.collisionInset)
            guard verticalCheck.height > 0, verticalCheck.intersects(rect) else { continue }

            // Only treat left-face impacts as walls/steps.
            let hitLeftFace = prevMaxX <= rect.minX + Self.sweptFaceTolerance
                || (current.maxX - rect.minX) < (rect.maxY - current.minY)
            guard hitLeftFace else { continue }

            // Suppress false wall deaths against geometry tucked beneath/along an active slope.
            if isWallSuppressedBySlope(rect: rect) {
                continue
            }

            if isFlying || flightEndedThisStep {
                // Flight ignores wall death. The ending frame also stays clear of a
                // wall the runner was pressed against, so glide can start cleanly.
                position.x = min(position.x, rect.minX - size.width * 0.5)
                continue
            }

            let stepHeight = rect.maxY - current.minY
            let tolerance = isDashing ? Self.dashVaultTolerance : Self.autoStepTolerance

            if stepHeight > 0 && stepHeight <= tolerance && canOccupy(
                center: CGPoint(x: position.x, y: rect.maxY + size.height * 0.5),
                size: size,
                excluding: rect,
                in: solidRects
            ) {
                position.y = rect.maxY + size.height * 0.5
                continue
            }

            // Clamp flush to wall face.
            position.x = rect.minX - size.width * 0.5

            if isDashing {
                // Survive hitting a tall wall mid-surge by ending dash cleanly with a small scramble hop.
                isDashing = false
                dashTimer = 0
                clearDashSmashRefund()
                velocity.x = 0
                velocity.y = max(velocity.y, 220)
                return
            }

            if shieldCharges > 0 || activeAbility?.blocksHits == true || abilityGuardCharges > 0 {
                lastGuardWasAbility = shieldCharges == 0
                if shieldCharges > 0 {
                    shieldCharges -= 1
                } else if activeAbility?.blocksHits != true {
                    abilityGuardCharges -= 1
                }
                position.y = max(position.y, rect.maxY + size.height * 0.5)
                velocity.y = max(velocity.y, GameConfig.maxJumpSpeed * 0.95)
                isFastFalling = false
                isStumbling = false
                stumbleTimer = 0
                jumpHoldTimer = -1
                shieldInvulnTimer = 0.85
                airJumpsRemaining = max(airJumpsRemaining, 1)
                events.append(.shieldSaved)
                return
            }

            if shieldInvulnTimer > 0 {
                position.y = max(position.y, rect.maxY + size.height * 0.5)
                velocity.y = max(velocity.y, GameConfig.maxJumpSpeed * 0.95)
                return
            }

            events.append(contentsOf: kill(reason: .wall))
            return
        }
    }

    private func resolveVerticalMovement(
        dt: Double,
        input: PlayerInput,
        solidRects: [CGRect],
        isNearTakeoffEdge: Bool,
        events: inout [PlayerEvent]
    ) {
        let wasOnFloor = isOnFloor
        // Read before the landing branch clears it: only a fast-fall that began in the air counts.
        let fastFallBeforeLanding = isFastFalling
        // A glide or dash hang that ends on this landing is not a deliberate fast-fall.
        let settledDescent = flightGlideTimer > 0 || dashHangTimer > 0
        let prevMinY = hitbox.minY
        let prevMaxY = hitbox.maxY

        position.y += velocity.y * CGFloat(dt)

        var landedThisStep = false
        var landedOnSlope = false
        var landingSlope: SlopeSurface?
        var landingImpactSpeed: CGFloat = 0

        for rect in solidRects {
            let current = hitbox
            // Slightly inset horizontally so grazing a side wall doesn't trigger a false floor/ceiling hit.
            let horizontalCheck = current.insetBy(dx: Self.collisionInset, dy: 0)
            guard horizontalCheck.width > 0, horizontalCheck.intersects(rect) else { continue }

            if velocity.y <= 0 && prevMinY >= rect.maxY - Self.sweptFaceTolerance && current.minY <= rect.maxY {
                let candidateImpact = abs(velocity.y)
                if !landedThisStep || candidateImpact > landingImpactSpeed {
                    landingImpactSpeed = candidateImpact
                }
                position.y = rect.maxY + size.height * 0.5
                velocity.y = 0
                landedThisStep = true
            } else if velocity.y > 0 && prevMaxY <= rect.minY + Self.sweptFaceTolerance && current.maxY >= rect.minY {
                position.y = rect.minY - size.height * 0.5
                velocity.y = 0
                jumpHoldTimer = -1
            }
        }

        // Continuous slope surface snapping (supports steep downhill follow up to 14pt/substep).
        if let slope = slopeSurface(atX: position.x) {
            let sy = slope.surfaceY(atX: position.x)
            let feetY = hitbox.minY
            let followSlopeWhileDashing = isDashing && isOnSlope && abs(feetY - sy) <= 18
            let stayingOnSlope = isOnSlope && velocity.y <= 0 && feetY >= sy - 18 && feetY <= sy + 14
            let landingOntoSlope = !isOnSlope && velocity.y <= 0 && prevMinY >= sy - 10 && feetY <= sy + 2
            let steppingOntoSlope = wasOnFloor && !isOnSlope && velocity.y <= 0 && abs(prevMinY - sy) <= 10
            if followSlopeWhileDashing || stayingOnSlope || landingOntoSlope || steppingOntoSlope {
                let candidateImpact = abs(velocity.y)
                if !landedThisStep || candidateImpact > landingImpactSpeed {
                    landingImpactSpeed = candidateImpact
                }
                position.y = sy + size.height * 0.5
                if isDashing {
                    let angle = slope.slopeAngle(atX: position.x)
                    velocity.y = velocity.x * tan(angle)
                } else {
                    velocity.y = 0
                }
                landedThisStep = true
                landedOnSlope = true
                landingSlope = slope
            }
        }

        for deck in cityPlatforms where velocity.y <= 0 && prevMinY >= deck.maxY - Self.sweptFaceTolerance &&
            hitbox.minY <= deck.maxY && hitbox.maxX > deck.minX && hitbox.minX < deck.maxX {
            landingImpactSpeed = abs(velocity.y)
            position.y = deck.maxY + size.height * 0.5
            velocity.y = 0
            landedThisStep = true
        }

        if let route = splitRoute, (route.kind == .stamp || route.launched), velocity.y <= 0, prevMinY >= route.deck.maxY - 0.01,
           hitbox.minY <= route.deck.maxY, hitbox.maxX > route.deck.minX, hitbox.minX < route.deck.maxX {
            let deck = route.deck
            let overGlass = route.kind == .skylight && position.x >= route.panel.minX && position.x <= route.panel.maxX
            if overGlass && (route.actionQueued || input.slideJustPressed || input.slideHeld || fastFallBeforeLanding) {
                route.broken = true
                velocity.y = GameConfig.fastFallVelocity
            }
            if !overGlass || !route.broken {
                landingImpactSpeed = abs(velocity.y)
                position.y = deck.maxY + size.height * 0.5
                velocity.y = 0
                landedThisStep = true
            }
        }

        if landedThisStep {
            if let route = splitRoute, route.kind == .canopy, !route.launched,
               !wasOnFloor, fastFallBeforeLanding, !settledDescent, !isDashing, !isStumbling,
               splitBounceFits(route), abs(hitbox.minY - route.roof.maxY) < 1, route.entry.insetBy(dx: -16, dy: 0).contains(position) {
                launchSplitBounce(route, events: &events)
                return
            }
            if !wasOnFloor && fastFallBeforeLanding && !settledDescent && !isDashing && !isStumbling,
               let pad = canopyPadUnderFeet() {
                // Canopy bounce: launch instead of landing. The runner stays airborne and
                // does not slide, so the existing landing rules never see this contact.
                isFastFalling = false
                maxFallTimer = 0
                velocity.y = canopyBounceVelocity
                isOnFloor = false
                jumpHoldTimer = -1
                canopyPads.removeAll { $0.id == pad.id }
                events.append(.canopyBounced(id: pad.id))
                return
            }

            isOnFloor = true
            airJumpsRemaining = activeAbility?.airJumps ?? 1
            coyoteTimer = GameConfig.coyoteTime
            coyotePerfectEligible = isNearTakeoffEdge
            flightGlideTimer = 0
            if landedOnSlope, let slope = landingSlope {
                let wasDifferentSlope = !isOnSlope || activeSlopeSurface != slope
                isOnSlope = true
                activeSlopeSurface = slope
                currentSlopeAngle = slope.slopeAngle(atX: position.x)
                if wasDifferentSlope {
                    slopeEntrySpeed = max(velocity.x, GameConfig.initialVelocityX)
                    onTerrainEvent?(.enteredSlope(uphill: slope.deltaY > 0))
                }
            } else {
                isOnSlope = false
                activeSlopeSurface = nil
                currentSlopeAngle = 0
            }

            // Spring shoes: every landing pops the runner back up unless they are sliding or diving.
            if !wasOnFloor, activeAbility?.bouncesOnLanding == true, !input.slideHeld, !isFastFalling,
               !isSliding, !isDashing, !isStumbling, landingImpactSpeed > 60 {
                maxFallTimer = 0
                velocity.y = RunAbility.springBounceSpeed
                isOnFloor = false
                jumpHoldTimer = -1
                // The auto-launch is free. Both taps after the bounce are real air jumps.
                airJumpsRemaining = RunAbility.springBounceAirJumps
                coyoteTimer = 0
                coyotePerfectEligible = false
                jumpBufferTimer = 0
                events.append(.landed(hard: false, impactSpeed: landingImpactSpeed))
                events.append(.springBounced)
                events.append(.jumped(isDouble: false, isPerfect: false))
                return
            }

            if !wasOnFloor {
                if isFastFalling || input.slideHeld {
                    isFastFalling = false
                    maxFallTimer = 0
                    events.append(.landed(hard: false, impactSpeed: landingImpactSpeed))
                    if !isSliding && !isDashing {
                        beginSlide(events: &events)
                    }
                } else {
                    let isHard = maxFallTimer > GameConfig.stumbleFallDuration
                    maxFallTimer = 0
                    events.append(.landed(hard: isHard, impactSpeed: landingImpactSpeed))
                    if isHard {
                        triggerStumble()
                        events.append(.stumbled)
                        tryShedOutfit(events: &events)
                    }
                }
            }
        } else {
            if wasOnFloor {
                coyotePerfectEligible = coyotePerfectEligible || isNearTakeoffEdge
                coyoteTimer = GameConfig.coyoteTime
            }
            isOnFloor = false
            onCrane = false
            isOnSlope = false
            activeSlopeSurface = nil
            currentSlopeAngle = 0
        }
    }

    // MARK: - Slope & Swim Helpers

    private func slopeSurface(atX x: CGFloat) -> SlopeSurface? {
        guard !slopeSurfaces.isEmpty else { return nil }
        return slopeSurfaces.first { $0.contains(x: x) }
    }

    private func isWallSuppressedBySlope(rect: CGRect) -> Bool {
        guard !slopeSurfaces.isEmpty else { return false }
        let feetY = hitbox.minY
        for slope in slopeSurfaces {
            guard position.x >= slope.minX - 12 && position.x <= slope.maxX + 8 else { continue }
            let clampedX = min(slope.maxX, max(slope.minX, position.x))
            let sy = slope.surfaceY(atX: clampedX)
            if rect.maxY <= sy + 6 && feetY >= sy - 18 {
                return true
            }
        }
        return false
    }

    private func isAboveSwimWater() -> Bool {
        guard !swimWaters.isEmpty else { return false }
        return swimWaters.contains { $0.contains(x: position.x) && hitbox.maxY >= $0.bedY - 24 }
    }

    private func tryEnterSwimWater(input: PlayerInput) -> Bool {
        guard !swimWaters.isEmpty else { return false }
        guard !(dolphinLeapCooldown > 0 && velocity.y > 0) else { return false }
        guard let water = swimWaters.first(where: { $0.contains(x: position.x) && hitbox.minY <= $0.surfaceY }) else {
            return false
        }

        let impactSpeed = abs(velocity.y)
        if isDashing {
            isDashing = false
            dashTimer = 0
            clearDashSmashRefund()
        }
        if isSliding {
            let delta = standingHeight - size.height
            if delta > 0 { position.y += delta * 0.5 }
            size.height = standingHeight
            isSliding = false
            slideTimer = 0
        }

        isSwimming = true
        activeSwimWater = water
        isOnFloor = false
        isOnSlope = false
        activeSlopeSurface = nil
        currentSlopeAngle = 0
        isFastFalling = false
        jumpHoldTimer = -1
        coyoteTimer = 0
        airJumpsRemaining = activeAbility?.airJumps ?? 1
        hydroDashTimer = 0

        preSwimSpeed = max(GameConfig.initialVelocityX, velocity.x)
        swimBaseSpeed = preSwimSpeed
        // Realistic water splash drag on entry: noticeably slower than rooftop sprinting while preserving momentum for exit.
        let entryVx = max(150, min(preSwimSpeed * 0.76, 390)) + water.currentBoostX
        velocity.x = min(effectiveMaxVelocityX, entryVx)
        velocity.y = min(-40, velocity.y * 0.48)
        swimSubmergeDepth = max(0, water.surfaceY - hitbox.midY)

        onTerrainEvent?(.enteredWater(impactSpeed: impactSpeed))
        if input.slideHeld {
            isDiving = true
            onTerrainEvent?(.diveStarted)
        } else {
            isDiving = false
        }
        return true
    }

    private func exitSwimForFlight() {
        isSwimming = false
        isDiving = false
        activeSwimWater = nil
        swimSubmergeDepth = 0
        hydroDashTimer = 0
        onTerrainEvent?(.exitedWater)
    }

    private func stepSwim(dt: TimeInterval, input: PlayerInput) {
        guard let water = activeSwimWater else {
            isSwimming = false
            isDiving = false
            swimSubmergeDepth = 0
            return
        }
        let fdt = CGFloat(dt)

        // Hydro dash uses standard dash energy and grants a brief forward burst.
        if input.dashJustPressed && hydroDashTimer <= 0 && energy >= GameConfig.dashMinEnergy {
            addEnergy(-GameConfig.dashEnergyCost)
            hydroDashTimer = 0.22
            velocity.x = min(effectiveMaxVelocityX, velocity.x + 240)
            dashCounter &+= 1
            onTerrainEvent?(.hydroDash)
        }

        // Dolphin leap when pressing jump near the water surface — active burst rewards rhythmic skipping.
        if input.jumpJustPressed && hitbox.midY >= water.surfaceY - 22 {
            velocity.y = max(velocity.y, GameConfig.maxJumpSpeed * 0.88)
            velocity.x = min(effectiveMaxVelocityX, velocity.x + 45)
            isSwimming = false
            isDiving = false
            activeSwimWater = nil
            swimSubmergeDepth = 0
            hydroDashTimer = 0
            dolphinLeapCooldown = 0.25
            isOnFloor = false
            airJumpsRemaining = activeAbility?.airJumps ?? 1
            onTerrainEvent?(.dolphinLeaped)
            return
        }

        // Dive state follows slideHeld.
        let wantsDive = input.slideHeld
        if wantsDive && !isDiving {
            isDiving = true
            onTerrainEvent?(.diveStarted)
        } else if !wantsDive && isDiving {
            isDiving = false
            onTerrainEvent?(.diveEnded)
        }

        // Passive stroke energy recovery so long swims reward diving & hydro-dashing.
        addEnergy((isDiving ? 0.10 : 0.06) * dt)

        // Realistic water drag: calm, readable swim cruise (capped so high-speed runs still savor the water)
        // and noticeably heavier speed while submerged diving.
        if hydroDashTimer > 0 {
            hydroDashTimer = max(0, hydroDashTimer - dt)
        } else {
            let cruiseBase = max(170, min(swimBaseSpeed * 0.72, 340)) + water.currentBoostX
            let diveBase = max(140, min(swimBaseSpeed * 0.56, 265)) + water.currentBoostX
            let targetVx = isDiving ? diveBase : cruiseBase
            let dragRate: CGFloat = velocity.x > targetVx ? 3.2 : 4.2
            velocity.x += (targetVx - velocity.x) * min(1, fdt * dragRate)
            velocity.x = min(effectiveMaxVelocityX, max(110, velocity.x))
        }

        // Vertical buoyancy vs diving.
        let bedY = water.effectiveBedY(atX: position.x)
        if isDiving {
            let diveTargetY = bedY + 8 + size.height * 0.5
            let dy = diveTargetY - position.y
            velocity.y += (dy * 8.0 - velocity.y * 5.0) * fdt
        } else {
            let surfaceCenterY = water.surfaceY - size.height * 0.25
            if position.y < surfaceCenterY {
                velocity.y += 780 * fdt
            } else {
                let above = position.y - surfaceCenterY
                velocity.y -= above * 28.0 * fdt
            }
            velocity.y *= CGFloat(pow(0.08, dt))
        }

        position.x += velocity.x * fdt
        position.y += velocity.y * fdt

        // Follow basin bed and exit ramp upward so zero-input swims always exit cleanly.
        let newBedY = water.effectiveBedY(atX: position.x)
        let minCenterY = newBedY + size.height * 0.5
        if position.y < minCenterY {
            position.y = minCenterY
            if velocity.y < 0 { velocity.y = 0 }
        }
        let maxCenterY = max(water.surfaceY + size.height * 0.2, minCenterY)
        if position.y > maxCenterY {
            position.y = maxCenterY
            if velocity.y > 0 { velocity.y = 0 }
        }

        swimSubmergeDepth = max(0, water.surfaceY - hitbox.midY)

        let meters = max(0, Int((position.x - startX) / Self.pixelsPerMeter))
        if meters > distanceMeters {
            distanceMeters = meters
        }

        // Seamless exit onto bank when reaching end of water volume or top of exit ramp.
        let onRamp = position.x >= max(water.minX, water.maxX - water.exitRampSpan)
        if position.x >= water.maxX || (onRamp && newBedY >= water.exitTopY - 0.5) {
            position.y = max(position.y, water.exitTopY + size.height * 0.5)
            velocity.y = max(0, velocity.y)
            // Restore most of the pre-swim run speed so the runner enters the exit bank / uphill with momentum.
            velocity.x = min(effectiveMaxVelocityX, max(velocity.x, preSwimSpeed * 0.90))
            isSwimming = false
            isDiving = false
            activeSwimWater = nil
            swimSubmergeDepth = 0
            hydroDashTimer = 0
            isOnFloor = true
            coyoteTimer = GameConfig.coyoteTime
            airJumpsRemaining = activeAbility?.airJumps ?? 1
            onTerrainEvent?(.exitedWater)
        }
    }

    // MARK: - Move Helpers

    /// The armed pad under the runner's feet on the roof just landed on, if any.
    private func canopyPadUnderFeet() -> CanopyBouncePad? {
        guard !canopyPads.isEmpty else { return nil }
        let feetY = hitbox.minY
        return canopyPads.first {
            position.x >= $0.minX && position.x <= $0.maxX && abs(feetY - $0.roofY) < 1.0
        }
    }

    private func horizontalAcceleration(for speedX: CGFloat) -> CGFloat {
        // Smooth diminishing acceleration so open runs never rocket to uncontrollable speed in seconds.
        if speedX < 140 { return 24 }
        if speedX < 240 { return 14 }
        // Ease toward cruising speed. Earned speed above it settles slowly between tricks.
        if endlessPacingEnabled {
            return min(8, max(-4, (410 - speedX) * 0.06))
        }
        if speedX < 340 { return 8 }
        if speedX < 480 { return 4.5 }
        return 2.0
    }

    // Only the speed kept after a trick tapers. Active boosts and energy stay intact.
    private func retainedBoost(_ amount: CGFloat, from base: CGFloat, ceiling: CGFloat = 500) -> CGFloat {
        guard endlessPacingEnabled else { return amount }
        let speed = base / speedMultiplier
        return amount * min(1, max(0, (ceiling - speed) / 250))
    }

    private var splitBounceVelocity: CGFloat {
        (2 * GameConfig.gravity * CGFloat(modifiers.gravityScale) * 100).squareRoot()
    }

    private func splitBounceFits(_ route: SplitRoute) -> Bool {
        CanopyBouncePlanner.landingFits(launchX: position.x, speed: velocity.x,
            gravity: GameConfig.gravity * CGFloat(modifiers.gravityScale), roofMaxX: route.roof.maxX)
    }

    private func launchSplitBounce(_ route: SplitRoute, events: inout [PlayerEvent]) {
        route.launched = true
        consumingBounceSwipe = true
        isFastFalling = false
        maxFallTimer = 0
        velocity.y = splitBounceVelocity
        isOnFloor = false
        jumpHoldTimer = -1
        jumpBufferTimer = 0
        coyoteTimer = 0
        events.append(.canopyBounced(id: route.id))
    }

    private func performGroundJump(isPerfect: Bool, events: inout [PlayerEvent]) {
        jumpHoldLimit = min(
            GameConfig.baseJumpHoldLimitMax,
            max(Self.minJumpHoldLimit, Double(velocity.x / (effectiveMaxVelocityX * 2.5)))
        )
        jumpHoldTimer = 0.0001
        velocity.y = GameConfig.maxJumpSpeed * rushScale * Self.initialJumpVelocityScale

        routeJumpStart = nil
        if let route = splitRoute, !route.launched, abs(hitbox.minY - route.roof.maxY) < 1 {
            switch route.kind {
            case .vent where splitBounceFits(route) && route.entry.insetBy(dx: -velocity.x * 0.14, dy: 0).contains(position):
                route.launched = true
                velocity.y = splitBounceVelocity
                jumpHoldTimer = -1
            case .gallery, .skylight, .wall:
                routeJumpStart = position.x
            default: break
            }
        }

        if isPerfect {
            velocity.x = min(effectiveMaxVelocityX, velocity.x + retainedBoost(GameConfig.perfectBoostX, from: velocity.x))
            addEnergy(GameConfig.perfectEnergyGain * modifiers.energyGainScale)
        }

        // Slope kicker & apex launch impulses.
        if isOnSlope, let slope = activeSlopeSurface {
            switch slope.profile {
            case .grandDownhill(let kickerAngle) where kickerAngle > 0:
                if let kickerMinX = slope.kickerMinX, position.x >= kickerMinX && position.x <= slope.maxX {
                    velocity.y += velocity.x * sin(kickerAngle) * 0.55
                    jumpHoldTimer = -1
                    onTerrainEvent?(.kickerBoost)
                }
            case .grandUphill:
                if let apexMinX = slope.apexMinX, position.x >= apexMinX && position.x <= slope.maxX {
                    velocity.y = max(velocity.y, GameConfig.maxJumpSpeed * 1.12)
                    flightGlideTimer = max(flightGlideTimer, 0.35)
                    jumpHoldTimer = -1
                    onTerrainEvent?(.apexLaunch)
                }
            case .grandDownhill, .ramp:
                break
            }
        }

        lastJumpWasPerfect = isPerfect
        isOnFloor = false
        isOnSlope = false
        activeSlopeSurface = nil
        currentSlopeAngle = 0
        isFastFalling = false
        isStumbling = false
        stumbleTimer = 0
        onCrane = false
        coyoteTimer = 0
        coyotePerfectEligible = false
        jumpBufferTimer = 0

        events.append(.jumped(isDouble: false, isPerfect: isPerfect))
    }

    private func performDoubleJump(events: inout [PlayerEvent]) {
        airJumpsRemaining = max(0, airJumpsRemaining - 1)
        jumpBufferTimer = 0
        jumpHoldTimer = -1
        velocity.y = GameConfig.doubleJumpVelocity * rushScale
        isFastFalling = false
        isStumbling = false
        stumbleTimer = 0
        lastJumpWasPerfect = false
        doubleJumpCounter &+= 1

        events.append(.jumped(isDouble: true, isPerfect: false))
    }

    private func beginSlide(events: inout [PlayerEvent]) {
        guard !isSliding else { return }
        // A shrunk runner is already lower than the slide height; keep the smaller box.
        let slideBox = min(GameConfig.slideHeight, standingHeight)
        let heightDelta = size.height - slideBox
        if heightDelta > 0 {
            position.y -= heightDelta * 0.5
        }
        size.height = slideBox
        isSliding = true
        slideTimer = GameConfig.slideDuration
        isStumbling = false
        stumbleTimer = 0
        events.append(.slideStarted)
    }

    private func endSlide(applyCooldown: Bool, events: inout [PlayerEvent]) {
        guard isSliding else { return }
        let heightDelta = standingHeight - size.height
        if heightDelta > 0 {
            position.y += heightDelta * 0.5
        }
        size.height = standingHeight
        isSliding = false
        slideTimer = 0
        if applyCooldown {
            slideCooldownTimer = GameConfig.slideCooldown
        }
        events.append(.slideEnded)
    }

    private func tryShedOutfit(events: inout [PlayerEvent]) {
        guard !isDead, !isDashing, !isFlying, shedInvulnTimer <= 0, outfitStage < 4 else { return }
        outfitStage += 1
        shedInvulnTimer = GameConfig.shedInvulnDuration
        events.append(.outfitShed(stage: outfitStage))
    }

    // MARK: - Flight

    private func stepFlight(
        dt: TimeInterval,
        input: PlayerInput,
        solidRects: [CGRect],
        events: inout [PlayerEvent]
    ) {
        let fdt = CGFloat(dt)
        flightWallBumpTimer = max(0, flightWallBumpTimer - dt)
        flightWallBumpCooldown = max(0, flightWallBumpCooldown - dt)
        flightTapClimbTimer = max(0, flightTapClimbTimer - dt)

        // Ignore a same-frame slide so a leftover swipe cannot cancel flight on takeoff.
        if input.slideJustPressed && flightElapsed > 0 {
            endFlight(earlyDive: true, solidRects: solidRects, events: &events)
            separateFlightFromSolids(solidRects)
            return
        }

        flightTimer -= dt
        flightElapsed += dt

        // A tap that starts and ends between two frames still climbs for a short moment.
        if input.jumpJustPressed && !input.jumpHeld {
            flightTapClimbTimer = GameConfig.flightTapClimbDuration
        }
        let climbing = input.jumpHeld || flightTapClimbTimer > 0
        if climbing {
            flightSteeredSinceTakeoff = true
            flightReleaseTimer = 0
        } else if flightClimbing {
            flightReleaseTimer = 0
        } else if flightSteeredSinceTakeoff {
            flightReleaseTimer += dt
        }
        flightClimbing = climbing

        let targetVy = flightTargetVelocity(dt: dt, climbing: climbing)
        steerFlightVerticalSpeed(toward: targetVy, dt: fdt)

        resolveFlightHorizontal(dt: fdt, solidRects: solidRects, climbing: climbing, events: &events)
        resolveFlightVertical(dt: fdt, solidRects: solidRects)
        clampFlightAltitude()
        separateFlightFromSolids(solidRects)
        clampFlightAltitude()
        settleFlightSkim(solidRects)

        if flightTimer <= 0 {
            endFlight(earlyDive: false, solidRects: solidRects, events: &events)
            separateFlightFromSolids(solidRects)
        }
    }

    /// Eases vertical speed toward the target with a frame-rate independent response, and limits
    /// how fast the speed itself may change so a press or lift never jerks the runner.
    private func steerFlightVerticalSpeed(toward target: CGFloat, dt: CGFloat) {
        let blend = 1 - exp(-GameConfig.flightSteerResponse * dt)
        var next = velocity.y + (target - velocity.y) * blend
        let maxChange = GameConfig.flightSteerAccel * dt
        next = velocity.y + min(maxChange, max(-maxChange, next - velocity.y))
        velocity.y = min(GameConfig.flightClimbSpeed, max(-GameConfig.flightDescendSpeed, next))
    }

    /// Takeoff eases toward cruise along a smoothstep so the runner lifts instead of rocketing, then
    /// holds cruise height. Once the finger has climbed, holding climbs and releasing glides level
    /// for a moment before descending. Steering blends in from the rise speed instead of snapping.
    private func flightTargetVelocity(dt: TimeInterval, climbing: Bool) -> CGFloat {
        let steerTarget: CGFloat
        if climbing {
            steerTarget = GameConfig.flightClimbSpeed
        } else if !flightSteeredSinceTakeoff {
            steerTarget = 0
        } else if flightReleaseTimer < GameConfig.flightLevelHoldDuration {
            steerTarget = 0
        } else {
            steerTarget = -GameConfig.flightDescendSpeed
        }

        var target = steerTarget
        if flightElapsed < GameConfig.flightRiseDuration && !flightSteeredSinceTakeoff {
            let cruiseTarget = max(GameConfig.flightCruiseY, flightTakeoffY)
            let t = min(1, CGFloat(flightElapsed / GameConfig.flightRiseDuration))
            let eased = t * t * (3 - 2 * t)
            let desiredY = flightTakeoffY + (cruiseTarget - flightTakeoffY) * eased
            let follow = (desiredY - position.y) / max(CGFloat(dt), 1.0 / 120.0)
            target = min(GameConfig.flightClimbSpeed, max(-GameConfig.flightDescendSpeed * 0.35, follow))
            flightHandoffVy = target
            flightHandoffTimer = 0
            return target
        }

        if flightHandoffTimer < GameConfig.flightRiseHandoff {
            flightHandoffTimer += dt
            let w = min(1, CGFloat(flightHandoffTimer / GameConfig.flightRiseHandoff))
            let eased = w * w * (3 - 2 * w)
            target = flightHandoffVy + (steerTarget - flightHandoffVy) * eased
        }
        return target
    }

    /// Returns `true` when `rect` extends above the flight ceiling (e.g. a hallway upper facade)
    /// and there is clear corridor space underneath it to slip through.
    private func hasOpenCorridorUnder(_ rect: CGRect, in solidRects: [CGRect]) -> Bool {
        guard rect.maxY + size.height * 0.5 > GameConfig.flightMaxY + 0.01 else { return false }
        let neededHeight = size.height + 4
        let corridorTop = rect.minY
        guard corridorTop - neededHeight >= 0 else { return false }
        let corridor = CGRect(
            x: rect.minX + 2,
            y: corridorTop - neededHeight,
            width: min(max(12, rect.width - 4), 48),
            height: neededHeight - 0.5
        )
        return !solidRects.contains { other in
            other != rect && other.intersects(corridor)
        }
    }

    private func resolveFlightHorizontal(
        dt: CGFloat,
        solidRects: [CGRect],
        climbing: Bool,
        events: inout [PlayerEvent]
    ) {
        let prevMaxX = hitbox.maxX
        position.x += velocity.x * dt
        // A descending runner covers ground vertically too; the edge test includes this step's drop.
        let descent = max(0, -velocity.y * dt)

        var blockedX: CGFloat?
        var blockedRect: CGRect?
        var wallHitThisStep = false
        var edgeRoof: CGRect?
        let wasSlidingUpWall = flightWallBumpCooldownActive

        for rect in solidRects {
            let current = hitbox
            // A runner held flush against a face shares its edge and does not intersect.
            // Count that contact too, or the wall only registers on the frames it is entered.
            let pressedToFace = abs(current.maxX - rect.minX) <= 0.05
                && current.maxY > rect.minY + 0.05
                && current.minY < rect.maxY - 0.05
            guard current.intersects(rect) || pressedToFace else { continue }
            // Already standing on or clearing this roof: keep flying over it.
            if current.minY >= rect.maxY - 0.05 {
                continue
            }

            let cameFromLeft = prevMaxX <= rect.minX + Self.sweptFaceTolerance
            let overlappingFace = (current.maxX > rect.minX || pressedToFace) && current.minX < rect.minX
            guard cameFromLeft || overlappingFace else { continue }

            let remainingLip = rect.maxY - current.minY
            let standY = rect.maxY + size.height * 0.5
            if remainingLip > 0,
               remainingLip <= GameConfig.flightWallVaultTolerance,
               standY <= GameConfig.flightMaxY + 0.01,
               canOccupy(
                center: CGPoint(x: position.x, y: standY),
                size: size,
                excluding: rect,
                in: solidRects
               ) {
                // Grazing a lip: a few pixels of lift, never a snap up a tall face.
                position.y = standY
                velocity.y = max(velocity.y, 0)
                continue
            }

            // Descending onto a roof edge whose top is within reach of this step: land on it
            // instead of bumping the face. The runner never rises to get there.
            if !climbing,
               velocity.y <= 0,
               remainingLip > 0,
               remainingLip <= descent + GameConfig.flightRoofEdgeReach,
               standY <= GameConfig.flightMaxY + 0.01,
               canOccupy(center: CGPoint(x: position.x, y: standY), size: size, excluding: rect, in: solidRects) {
                if edgeRoof == nil || rect.maxY > edgeRoof!.maxY { edgeRoof = rect }
                continue
            }

            let clearX = rect.minX - size.width * 0.5
            if blockedX == nil || clearX < blockedX! {
                blockedX = clearX
                blockedRect = rect
            }
            wallHitThisStep = true
        }

        if let blockedX {
            position.x = min(position.x, blockedX)
            // The wall absorbs the forward push. Left at flight speed, every frame drives the
            // runner back into the face, and that shove wins over steering: a descend never
            // gets going and the runner stays pinned. The speed comes back once clear.
            if flightWallHeldSpeed <= 0 {
                flightWallHeldSpeed = velocity.x
            }
            velocity.x = 0
            // Hallway upper facades rise to y=480+, well past `flightMaxY`. Pressing UP against
            // one would otherwise pin the runner dead forever at the sky cap. Guide them cleanly
            // downward into the open corridor underneath so flight never soft-locks.
            if let blockedRect {
                let topUnclimbable = blockedRect.maxY + size.height * 0.5 > GameConfig.flightMaxY + 0.01
                if hasOpenCorridorUnder(blockedRect, in: solidRects) &&
                    (climbing || position.y >= GameConfig.flightMaxY - 14) {
                    velocity.y = -GameConfig.flightDescendSpeed
                } else if topUnclimbable &&
                            blockedRect.minY > size.height + 2 &&
                            position.y >= GameConfig.flightMaxY - 14 {
                    // Fallback escape for any tall overhang above flightMaxY that has space underneath.
                    velocity.y = -GameConfig.flightDescendSpeed
                } else if topUnclimbable && position.y >= GameConfig.flightMaxY - 14 {
                    // Truly impassable wall taller than flight ceiling with no gap below: end flight
                    // instead of pinning the runner against the face forever.
                    endFlight(earlyDive: false, solidRects: solidRects, events: &events)
                    return
                } else {
                    // After the finger has steered, an unheld contact keeps the steered speed, so a
                    // released finger can drop along the face and pick a way under instead of being
                    // shoved back up. When actively climbing against a wall face, respond immediately
                    // with crisp upward lift so tapping UP always climbs cleanly over the ledge.
                    let steeringDown = !climbing && flightSteeredSinceTakeoff
                    if climbing {
                        let boost = max(velocity.y + GameConfig.flightSteerAccel * dt * 1.5, GameConfig.flightClimbSpeed * 0.85)
                        velocity.y = min(GameConfig.flightClimbSpeed, boost)
                    } else if !steeringDown {
                        velocity.y = min(GameConfig.flightClimbSpeed, max(velocity.y, 0) + GameConfig.flightSteerAccel * dt)
                    }
                }
            }
        } else {
            if flightWallHeldSpeed > 0 {
                velocity.x = max(velocity.x, flightWallHeldSpeed)
                flightWallHeldSpeed = 0
            }
            if let edgeRoof, edgeRoof.maxY >= hitbox.minY {
                position.y = edgeRoof.maxY + size.height * 0.5
                velocity.y = 0
                flightSkimRoof = edgeRoof
            } else if wasSlidingUpWall && !climbing && velocity.y > 0 {
                // Feet just cleared the wall: stop the assisted climb so the runner does not coast to the ceiling.
                velocity.y = 0
            }
        }

        if wallHitThisStep && !flightWallBumpCooldownActive && flightWallBumpCooldown <= 0 {
            // One bump per contact, and no flight time lost: the wall already stops progress
            // until the feet clear, so a second charge for the same wall was unfair.
            flightWallBumpCooldown = 0.35
            flightWallBumpTimer = 0.25
            events.append(.flightWallBump)
        }
        flightWallBumpCooldownActive = wallHitThisStep
    }

    /// Keeps a skimming runner on its roof, and lets it fly off the far edge or climb away.
    private func settleFlightSkim(_ solidRects: [CGRect]) {
        guard var roof = flightSkimRoof else { return }
        // The roof may have been rebuilt; trust it only while the runner still overlaps it.
        if !solidRects.contains(roof) {
            guard let match = solidRects.first(where: {
                abs($0.maxY - roof.maxY) < 0.5 && hitbox.maxX > $0.minX && hitbox.minX < $0.maxX
            }) else {
                flightSkimRoof = nil
                return
            }
            roof = match
            flightSkimRoof = match
        }
        let overRoof = hitbox.maxX > roof.minX + 0.5 && hitbox.minX < roof.maxX - 0.5
        if !overRoof || velocity.y > 1 || flightClimbing {
            flightSkimRoof = nil
            return
        }
        if abs(hitbox.minY - roof.maxY) <= GameConfig.flightRoofEdgeReach {
            position.y = roof.maxY + size.height * 0.5
            if velocity.y < 0 { velocity.y = 0 }
        }
    }

    private func resolveFlightVertical(dt: CGFloat, solidRects: [CGRect]) {
        let prevMinY = hitbox.minY
        let prevMaxY = hitbox.maxY
        let movingUp = velocity.y > 0
        position.y += velocity.y * dt

        for rect in solidRects {
            let current = hitbox
            let horizontalCheck = current.insetBy(dx: Self.collisionInset, dy: 0)
            guard horizontalCheck.width > 0, horizontalCheck.intersects(rect) else { continue }

            if !movingUp,
               prevMinY >= rect.maxY - Self.sweptFaceTolerance,
               current.minY <= rect.maxY,
               current.maxY > rect.maxY {
                position.y = rect.maxY + size.height * 0.5
                velocity.y = 0
            } else if movingUp,
                      prevMaxY <= rect.minY + Self.sweptFaceTolerance,
                      current.maxY >= rect.minY,
                      current.minY < rect.minY {
                // Rise into an underside (hallway ceiling, crane slab) and stop there.
                position.y = rect.minY - size.height * 0.5
                velocity.y = 0
            }
        }
    }

    private func clampFlightAltitude() {
        let floorY = min(GameConfig.flightMinY, flightTakeoffY)
        if position.y > GameConfig.flightMaxY {
            position.y = GameConfig.flightMaxY
            velocity.y = min(velocity.y, 0)
        } else if position.y < floorY {
            position.y = floorY
            velocity.y = max(velocity.y, 0)
        }
    }

    /// Push the flyer out of solids without hopping onto a tall roof.
    private func separateFlightFromSolids(_ solidRects: [CGRect]) {
        for _ in 0..<4 {
            var moved = false
            for rect in solidRects {
                let current = hitbox
                guard current.intersects(rect) else { continue }

                let overlapLeft = current.maxX - rect.minX
                let overlapRight = rect.maxX - current.minX
                let overlapUp = rect.maxY - current.minY
                let overlapDown = current.maxY - rect.minY
                let smallest = min(overlapLeft, overlapRight, overlapUp, overlapDown)

                if overlapUp <= GameConfig.flightWallVaultTolerance + 0.5,
                   overlapUp <= smallest + 0.01,
                   rect.maxY + size.height * 0.5 <= GameConfig.flightMaxY + 0.01 {
                    position.y += overlapUp
                    velocity.y = max(velocity.y, 0)
                } else if overlapDown <= overlapUp && overlapDown <= overlapLeft {
                    position.y -= overlapDown
                    velocity.y = min(velocity.y, 0)
                } else if overlapLeft <= overlapRight {
                    position.x -= overlapLeft
                } else {
                    position.x += overlapRight
                }
                moved = true
            }
            if !moved { break }
        }
    }

    private func beginFlight(events: inout [PlayerEvent]) {
        addEnergy(-GameConfig.flightEnergyCost)
        if isDashing {
            flightBaseVelocityX = max(dashBaseVelocityX, GameConfig.initialVelocityX)
            isDashing = false
            dashTimer = 0
            clearDashSmashRefund()
        } else {
            flightBaseVelocityX = max(velocity.x, GameConfig.initialVelocityX)
        }
        if isSliding {
            endSlide(applyCooldown: false, events: &events)
        }
        isSliding = false
        isFastFalling = false
        isStumbling = false
        stumbleTimer = 0
        isFlying = true
        flightTimer = GameConfig.flightDuration
        flightElapsed = 0
        flightTakeoffY = position.y
        flightCounter += 1
        isOnFloor = false
        flightGlideTimer = 0
        flightWallBumpCooldownActive = false
        flightWallHeldSpeed = 0
        flightTapClimbTimer = 0
        flightClimbing = false
        flightSteeredSinceTakeoff = false
        flightReleaseTimer = 0
        flightHandoffVy = 0
        flightHandoffTimer = 0
        flightSkimRoof = nil
        jumpHoldTimer = -1
        velocity.x = min(
            effectiveMaxVelocityX,
            max(flightBaseVelocityX, 320) + GameConfig.flightSpeedBoost
        )
        velocity.y = 0
        events.append(.flightStarted)
    }

    private func endFlight(earlyDive: Bool, solidRects: [CGRect], events: inout [PlayerEvent]) {
        isFlying = false
        flightEndedThisStep = true
        flightTimer = 0
        flightSkimRoof = nil
        // A wall that was still holding the runner gives the speed back before the exit settles it.
        if flightWallHeldSpeed > velocity.x {
            velocity.x = flightWallHeldSpeed
        }
        flightWallHeldSpeed = 0
        if earlyDive {
            // The minimum flight cruise speed is temporary, even on an immediate dive.
            let restored = endlessPacingEnabled
                ? flightBaseVelocityX + retainedBoost(GameConfig.flightSpeedBoost * 0.20, from: flightBaseVelocityX)
                : max(flightBaseVelocityX, velocity.x - GameConfig.flightSpeedBoost * 0.6)
            velocity.x = min(effectiveMaxVelocityX, max(0, restored))
            isFastFalling = true
            velocity.y = GameConfig.fastFallVelocity
            airJumpsRemaining = max(airJumpsRemaining, 1)
        } else {
            // Look ahead at the flight pace, then hold for as long as the slowed pace needs.
            let flightSpeed = velocity.x
            velocity.x = min(
                effectiveMaxVelocityX,
                max(flightBaseVelocityX, GameConfig.initialVelocityX * CGFloat(modifiers.speedScale))
            )
            let exitGlide = exitGlideDuration(
                solidRects: solidRects,
                exitSpeed: flightSpeed,
                travelSpeed: velocity.x
            )
            // Keep a gentle descent; only upward motion settles, so the exit never pops.
            velocity.y = min(velocity.y, 0)
            flightGlideTimer = exitGlide
            coyoteTimer = GameConfig.coyoteTime
            airJumpsRemaining = max(airJumpsRemaining, 1)
            maxFallTimer = 0
        }
        events.append(.flightEnded)
    }

    /// Normal glide, stretched when flight ends over a gap and a roof ahead is within reach.
    /// The runner keeps gliding level until its feet are over that roof, then drops onto it under
    /// gravity. Nothing is teleported, and a roof beyond the look-ahead is left alone.
    private func exitGlideDuration(
        solidRects: [CGRect],
        exitSpeed: CGFloat,
        travelSpeed: CGFloat
    ) -> TimeInterval {
        let base = GameConfig.flightGlideDuration
        flightExitRoofAhead = false
        guard exitSpeed > 1 else { return base }
        let feet = hitbox.minY

        // Already above a roof: the ordinary glide drops the runner onto it.
        if solidRects.contains(where: { hitbox.maxX > $0.minX && hitbox.minX < $0.maxX && $0.maxY <= feet + 1 }) {
            return base
        }

        // Nearest roof ahead whose top the feet can still come down on. The look-ahead uses
        // flight speed, because that is the pace the gap was crossed at. After the exit the
        // runner slows, so the hold is the time that slower pace needs to reach the roof.
        let reach = exitSpeed * CGFloat(GameConfig.flightExitLookahead)
        let ahead = solidRects
            .filter { $0.minX > hitbox.minX && $0.minX - hitbox.maxX <= reach && $0.maxY <= feet + 1 }
            .min { $0.minX < $1.minX }
        guard let ahead else { return base }
        flightExitRoofAhead = true
        let distance = max(0, ahead.minX - hitbox.maxX)
        let pace = max(travelSpeed, 1)
        let needed = TimeInterval(distance / pace) + 0.25
        return min(GameConfig.flightExitGlideMax, max(base, needed))
    }

    private func activateDash(solidRects: [CGRect], events: inout [PlayerEvent]) {
        addEnergy(-GameConfig.dashEnergyCost)
        if isSliding && canStandUp(in: solidRects) {
            endSlide(applyCooldown: false, events: &events)
        }
        isDashing = true
        dashTimer = GameConfig.dashDuration
        clearDashSmashRefund()
        dashBaseVelocityX = velocity.x
        velocity.x = min(
            effectiveMaxVelocityX,
            max(velocity.x, GameConfig.initialVelocityX * CGFloat(modifiers.speedScale)) + GameConfig.dashSpeedBoost
        )
        velocity.y = 0
        isFastFalling = false
        isStumbling = false
        stumbleTimer = 0
        jumpHoldTimer = -1
        dashCounter &+= 1
        events.append(.dashStarted)
    }

    private func endDash() {
        isDashing = false
        dashTimer = 0
        clearDashSmashRefund()
        // A slow runner keeps enough of the swipe to finish above the chase pace
        // plus the escape margin. At cruising speed the carry stays smaller, and
        // chained dashes still settle near the old 560 ceiling.
        let carried = dashBaseVelocityX < 360 ? CGFloat(150) : 70
        let bonus = retainedBoost(carried, from: dashBaseVelocityX, ceiling: 560)
        let carriedSpeed = max(dashBaseVelocityX, min(velocity.x, dashBaseVelocityX + bonus))
        velocity.x = min(effectiveMaxVelocityX, carriedSpeed)
        if !isOnFloor {
            // Exiting a surge dash over a gap never drops you suddenly: brief hang time + keep a jump!
            velocity.y = max(velocity.y, 0)
            dashHangTimer = 0.06
            coyoteTimer = max(coyoteTimer, GameConfig.coyoteTime)
            airJumpsRemaining = max(airJumpsRemaining, 1)
        }
    }

    private func triggerStumble() {
        let wasRecovering = isStumbling
        isStumbling = true
        let fps: Double
        if velocity.x > 500 {
            fps = 35
        } else if velocity.x > 300 {
            fps = 28
        } else if velocity.x > 150 {
            fps = 21
        } else {
            fps = 14
        }
        let durationScale = wasRecovering
            ? Self.recoveryStumbleDurationScale
            : (outfitStage == 0 ? Self.earlyRecoveryStumbleDurationScale : 1.0)
        stumbleTimer = Self.stumbleFrameCount / fps * durationScale
    }

    private func canStandUp(in solidRects: [CGRect]) -> Bool {
        let feetY = hitbox.minY
        let standingSize = CGSize(width: size.width, height: standingHeight)
        let standingCenter = CGPoint(x: position.x, y: feetY + standingSize.height * 0.5)
        return canOccupy(center: standingCenter, size: standingSize, excluding: nil, in: solidRects)
    }

    private func canOccupy(
        center: CGPoint,
        size: CGSize,
        excluding excluded: CGRect?,
        in solidRects: [CGRect]
    ) -> Bool {
        let candidate = CGRect(
            x: center.x - size.width * 0.5,
            y: center.y - size.height * 0.5,
            width: size.width,
            height: size.height
        ).insetBy(dx: Self.collisionInset, dy: Self.collisionInset)

        for rect in solidRects {
            if let excluded, rect == excluded { continue }
            if candidate.intersects(rect) {
                return false
            }
        }
        return true
    }
}
