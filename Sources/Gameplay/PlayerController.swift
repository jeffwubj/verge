import CoreGraphics
import Foundation

/// Cause of a player death, used for epitaphs, audio cues, and visual feedback.
public enum DeathReason: String, Equatable {
    case wall
    case fall
    case bomb
}

/// Per-frame player control snapshot fed into `PlayerController.advance(...)`.
public struct PlayerInput: Equatable {
    public var jumpHeld: Bool
    public var jumpJustPressed: Bool
    public var slideHeld: Bool
    public var slideJustPressed: Bool
    public var dashJustPressed: Bool

    public init(
        jumpHeld: Bool = false,
        jumpJustPressed: Bool = false,
        slideHeld: Bool = false,
        slideJustPressed: Bool = false,
        dashJustPressed: Bool = false
    ) {
        self.jumpHeld = jumpHeld
        self.jumpJustPressed = jumpJustPressed
        self.slideHeld = slideHeld
        self.slideJustPressed = slideJustPressed
        self.dashJustPressed = dashJustPressed
    }
}

/// Discrete gameplay events emitted by `PlayerController` during simulation steps.
public enum PlayerEvent: Equatable {
    case jumped(isDouble: Bool, isPerfect: Bool)
    case landed(hard: Bool, impactSpeed: CGFloat)
    case footstep(onCrane: Bool)
    case stumbled
    case slideStarted
    case slideEnded
    case dashStarted
    case smashedObstacle
    case died(reason: DeathReason)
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
    public private(set) var isStumbling: Bool = false
    public private(set) var isDead: Bool = false
    /// Set by the scene when the runner is on a crane surface to switch footstep SFX.
    public var onCrane: Bool = false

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
    public private(set) var stumbleTimer: TimeInterval = 0
    public private(set) var jumpHoldTimer: TimeInterval = -1
    public private(set) var jumpHoldLimit: TimeInterval = 0
    public private(set) var doubleJumpCounter: Int = 0
    public private(set) var dashCounter: Int = 0
    public private(set) var lastJumpWasPerfect: Bool = false
    public private(set) var startX: CGFloat = 0

    /// Animation/SFX speed tier matching original Canabalt thresholds (`1...4`).
    public var speedTier: Int {
        if velocity.x < 150 { return 1 }
        if velocity.x < 300 { return 2 }
        if velocity.x < 550 { return 3 }
        return 4
    }

    // MARK: - Internal Timers & Bookkeeping

    private var slideCooldownTimer: TimeInterval = 0
    private var dashHangTimer: TimeInterval = 0
    private var maxFallTimer: TimeInterval = 0
    private var footstepTimer: TimeInterval = 0
    private var dashBaseVelocityX: CGFloat = 0
    private var coyotePerfectEligible: Bool = false

    // MARK: - Initialization & Reset

    public init(startPosition: CGPoint = .zero) {
        reset(at: startPosition)
    }

    public func reset(at startPosition: CGPoint) {
        startX = startPosition.x
        position = startPosition
        velocity = CGPoint(x: GameConfig.initialVelocityX, y: 0)
        size = CGSize(width: GameConfig.playerWidth, height: GameConfig.playerHeight)

        isOnFloor = false
        isSliding = false
        isFastFalling = false
        isDashing = false
        isStumbling = false
        isDead = false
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
        stumbleTimer = 0
        jumpHoldTimer = -1
        jumpHoldLimit = 0
        doubleJumpCounter = 0
        dashCounter = 0
        lastJumpWasPerfect = false

        slideCooldownTimer = 0
        dashHangTimer = 0
        maxFallTimer = 0
        footstepTimer = 0
        dashBaseVelocityX = GameConfig.initialVelocityX
        coyotePerfectEligible = false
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

        if isDead {
            stepDead(dt: clampedDt)
            return events
        }

        let estimatedMove = max(
            abs(velocity.x) + (isDashing ? 0 : GameConfig.dashSpeedBoost * (input.dashJustPressed ? 1 : 0)),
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
                    dashJustPressed: false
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
    /// - Dashing smashes right through both `.low` and `.overhead` obstacles.
    /// - Sliding passes safely underneath `.overhead` obstacles.
    /// - Otherwise, the runner stumbles and drops to 70% horizontal velocity.
    @discardableResult
    public func applyObstacleClip(kind: ObstacleKind) -> [PlayerEvent] {
        guard !isDead else { return [] }

        if isDashing {
            return [.smashedObstacle]
        }

        if kind == .overhead && isSliding {
            return []
        }

        velocity.x = max(
            GameConfig.initialVelocityX * 0.5,
            velocity.x * Self.obstacleStumbleSpeedFactor
        )
        triggerStumble()
        return [.stumbled]
    }

    /// Terminates the current run with the given reason and contextual epitaph key.
    @discardableResult
    public func kill(reason: DeathReason) -> [PlayerEvent] {
        guard !isDead else { return [] }

        isDead = true
        deathReason = reason
        epitaphKey = reason.rawValue
        isDashing = false
        isSliding = false
        isFastFalling = false
        dashTimer = 0
        slideTimer = 0
        jumpHoldTimer = -1
        jumpBufferTimer = 0
        coyoteTimer = 0

        if reason == .wall || reason == .bomb {
            velocity.x = 0
        }

        return [.died(reason: reason)]
    }

    // MARK: - Single Sub-step

    private func stepDead(dt: TimeInterval) {
        // Mirror original Canabalt: wall/bomb deaths drop vertically off screen under gravity.
        if deathReason == .wall || deathReason == .bomb {
            velocity.y = max(velocity.y - GameConfig.gravity * CGFloat(dt), -Self.deathMaxFallSpeed)
            position.y += velocity.y * CGFloat(dt)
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
            airJumpsRemaining = 1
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

        // Passive surge energy recharge when not dashing.
        if !isDashing {
            addEnergy(GameConfig.passiveEnergyRate * dt)
        }

        // 1. Surge Dash activation.
        if input.dashJustPressed && !isDashing && energy >= GameConfig.dashMinEnergy {
            activateDash(solidRects: solidRects, events: &events)
        }

        // 2. Horizontal speed & active dash timer.
        if isDashing {
            dashTimer -= dt
            velocity.y = 0
            if dashTimer <= 0 {
                endDash()
            }
        } else {
            dashHangTimer = max(0, dashHangTimer - dt)
            let accel = horizontalAcceleration(for: velocity.x)
            velocity.x = min(GameConfig.maxVelocityX, max(0, velocity.x + accel * fdt))
        }

        // 3. Slide start / continuation / exit (ground) and fast-fall (air).
        if isOnFloor && !isDashing {
            if !isSliding && (input.slideJustPressed || input.slideHeld) && slideCooldownTimer <= 0 {
                beginSlide(events: &events)
            } else if isSliding {
                slideTimer -= dt
                let wantsEnd = (slideTimer <= 0 && !input.slideHeld) || slideTimer <= -Self.maxSlideHoldOverrun
                if wantsEnd && canStandUp(in: solidRects) {
                    endSlide(applyCooldown: true, events: &events)
                }
            }
        } else if !isOnFloor && !isDashing {
            if (input.slideJustPressed || input.slideHeld) && !isFastFalling {
                isFastFalling = true
                jumpHoldTimer = -1
                velocity.y = min(velocity.y, GameConfig.fastFallVelocity)
            }
        }

        // 4. Jump (ground/coyote + buffered) and double jump.
        if !isDashing {
            let canGroundJump = isOnFloor || coyoteTimer > 0
            if jumpBufferTimer > 0 && canGroundJump {
                let isPerfect = isOnFloor ? isNearTakeoffEdge : coyotePerfectEligible
                if isSliding {
                    if canStandUp(in: solidRects) {
                        endSlide(applyCooldown: false, events: &events)
                        performGroundJump(isPerfect: isPerfect, events: &events)
                    }
                } else {
                    performGroundJump(isPerfect: isPerfect, events: &events)
                }
            } else if input.jumpJustPressed && !canGroundJump && airJumpsRemaining > 0 {
                performDoubleJump(events: &events)
            }

            // Variable-height jump continuation while held.
            if jumpHoldTimer > 0 {
                if input.jumpHeld && !isFastFalling {
                    jumpHoldTimer += dt
                    if jumpHoldTimer > jumpHoldLimit {
                        jumpHoldTimer = -1
                    } else if jumpHoldTimer < Self.initialJumpHoldThreshold {
                        velocity.y = GameConfig.maxJumpSpeed * Self.initialJumpVelocityScale
                    } else {
                        velocity.y = GameConfig.maxJumpSpeed
                    }
                } else {
                    jumpHoldTimer = -1
                }
            }
        }

        // 5. Gravity (suspended during horizontal Surge Dash and brief post-dash hang time).
        if !isDashing && dashHangTimer <= 0 {
            let maxFallSpeed = isFastFalling ? GameConfig.fastFallVelocity : -GameConfig.maxJumpSpeed
            velocity.y -= GameConfig.gravity * fdt
            if velocity.y < maxFallSpeed {
                velocity.y = maxFallSpeed
            }
        }

        // 6. Axis-separated X integration & left-wall resolution.
        resolveHorizontalMovement(dt: fdt, solidRects: solidRects, events: &events)
        if isDead {
            return events
        }

        // 7. Axis-separated Y integration & floor/ceiling resolution.
        resolveVerticalMovement(
            dt: dt,
            input: input,
            solidRects: solidRects,
            isNearTakeoffEdge: isNearTakeoffEdge,
            events: &events
        )

        // 8. High-fall tracking.
        if !isOnFloor && !isDashing && velocity.y <= -GameConfig.maxJumpSpeed + 1.0 {
            maxFallTimer += dt
        } else if isOnFloor {
            maxFallTimer = 0
        }

        // 9. Footsteps while running on ground.
        if isOnFloor && !isSliding && !isDashing {
            let stepInterval = max(0.15, (1.0 - velocity.x / GameConfig.maxVelocityX) * 0.35)
            footstepTimer += dt
            if footstepTimer >= stepInterval {
                footstepTimer = 0
                events.append(.footstep(onCrane: onCrane))
            }
        } else {
            footstepTimer = 0
        }

        // 10. Stumble recovery timer.
        if isStumbling {
            stumbleTimer -= dt
            // In Y-up coordinates, descending past -140? Original Canabalt cleared stumble
            // during fall (Y-down velocity.y > -140 means falling/low ascent -> Y-up velocity.y < 140).
            if stumbleTimer <= 0 || (!isOnFloor && velocity.y < 140) {
                isStumbling = false
                stumbleTimer = 0
            }
        }

        // 11. Distance progression & abyss death.
        let meters = max(0, Int((position.x - startX) / Self.pixelsPerMeter))
        if meters > distanceMeters {
            distanceMeters = meters
        }

        if position.y < GameConfig.abyssY && !isDashing {
            events.append(contentsOf: kill(reason: .fall))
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
                velocity.x = 0
                velocity.y = max(velocity.y, 220)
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
        let prevMinY = hitbox.minY
        let prevMaxY = hitbox.maxY

        position.y += velocity.y * CGFloat(dt)

        var landedThisStep = false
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

        if landedThisStep {
            isOnFloor = true
            airJumpsRemaining = 1
            coyoteTimer = GameConfig.coyoteTime
            coyotePerfectEligible = isNearTakeoffEdge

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
        }
    }

    // MARK: - Move Helpers

    private func horizontalAcceleration(for speedX: CGFloat) -> CGFloat {
        // Smooth diminishing acceleration so open runs never rocket to uncontrollable speed in seconds.
        if speedX < 140 { return 24 }
        if speedX < 240 { return 14 }
        if speedX < 340 { return 8 }
        if speedX < 480 { return 4.5 }
        return 2.0
    }

    private func performGroundJump(isPerfect: Bool, events: inout [PlayerEvent]) {
        jumpHoldLimit = min(
            GameConfig.baseJumpHoldLimitMax,
            max(Self.minJumpHoldLimit, Double(velocity.x / (GameConfig.maxVelocityX * 2.5)))
        )
        jumpHoldTimer = 0.0001
        velocity.y = GameConfig.maxJumpSpeed * Self.initialJumpVelocityScale

        if isPerfect {
            velocity.x = min(GameConfig.maxVelocityX, velocity.x + GameConfig.perfectBoostX)
            addEnergy(GameConfig.perfectEnergyGain)
        }

        lastJumpWasPerfect = isPerfect
        isOnFloor = false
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
        velocity.y = GameConfig.doubleJumpVelocity
        isFastFalling = false
        isStumbling = false
        stumbleTimer = 0
        lastJumpWasPerfect = false
        doubleJumpCounter &+= 1

        events.append(.jumped(isDouble: true, isPerfect: false))
    }

    private func beginSlide(events: inout [PlayerEvent]) {
        guard !isSliding else { return }
        let heightDelta = size.height - GameConfig.slideHeight
        if heightDelta > 0 {
            position.y -= heightDelta * 0.5
        }
        size.height = GameConfig.slideHeight
        isSliding = true
        slideTimer = GameConfig.slideDuration
        isStumbling = false
        stumbleTimer = 0
        events.append(.slideStarted)
    }

    private func endSlide(applyCooldown: Bool, events: inout [PlayerEvent]) {
        guard isSliding else { return }
        let heightDelta = GameConfig.playerHeight - size.height
        if heightDelta > 0 {
            position.y += heightDelta * 0.5
        }
        size.height = GameConfig.playerHeight
        isSliding = false
        slideTimer = 0
        if applyCooldown {
            slideCooldownTimer = GameConfig.slideCooldown
        }
        events.append(.slideEnded)
    }

    private func activateDash(solidRects: [CGRect], events: inout [PlayerEvent]) {
        addEnergy(-GameConfig.dashEnergyCost)
        if isSliding && canStandUp(in: solidRects) {
            endSlide(applyCooldown: false, events: &events)
        }
        isDashing = true
        dashTimer = GameConfig.dashDuration
        dashBaseVelocityX = velocity.x
        velocity.x = min(
            GameConfig.maxVelocityX,
            max(velocity.x, GameConfig.initialVelocityX) + GameConfig.dashSpeedBoost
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
        let carriedSpeed = max(dashBaseVelocityX, min(velocity.x, dashBaseVelocityX + 50))
        velocity.x = min(GameConfig.maxVelocityX, carriedSpeed)
        if !isOnFloor {
            // Exiting a surge dash over a gap never drops you suddenly: brief hang time + keep a jump!
            velocity.y = max(velocity.y, 0)
            dashHangTimer = 0.06
            coyoteTimer = max(coyoteTimer, GameConfig.coyoteTime)
            airJumpsRemaining = max(airJumpsRemaining, 1)
        }
    }

    private func triggerStumble() {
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
        stumbleTimer = Self.stumbleFrameCount / fps
    }

    private func canStandUp(in solidRects: [CGRect]) -> Bool {
        let feetY = hitbox.minY
        let standingSize = CGSize(width: size.width, height: GameConfig.playerHeight)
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
