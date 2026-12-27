import CoreGraphics
import Foundation
import SpriteKit

// MARK: - Interactive Prop Records

/// An obstacle placed on a rooftop or inside a hallway.
///
/// Coordinates are in SpriteKit world space (Y-up).
public struct ObstacleInstance: Identifiable {
    public let id: UUID
    public let kind: ObstacleKind
    public var rect: CGRect
    public let node: SKNode
    public var triggered: Bool
    public var clearedRewarded: Bool
    public let isBreakable: Bool

    /// World-space offset of `rect` relative to its owning chunk's `rootNode.position`.
    /// Used to keep hitboxes aligned if the chunk collapses vertically.
    public var localRect: CGRect

    /// Optional child nodes whose color tracks the active `ThemePalette.accent` (overhead hazard beam).
    public weak var accentNode: SKShapeNode?
    public weak var coreAccentNode: SKShapeNode?
    public weak var glowNode: SKShapeNode?
    public var chevronNodes: [SKShapeNode]

    public init(
        id: UUID = UUID(),
        kind: ObstacleKind,
        rect: CGRect,
        node: SKNode,
        triggered: Bool = false,
        clearedRewarded: Bool = false,
        isBreakable: Bool = true,
        localRect: CGRect? = nil,
        accentNode: SKShapeNode? = nil,
        coreAccentNode: SKShapeNode? = nil,
        glowNode: SKShapeNode? = nil,
        chevronNodes: [SKShapeNode] = []
    ) {
        self.id = id
        self.kind = kind
        self.rect = rect
        self.node = node
        self.triggered = triggered
        self.clearedRewarded = clearedRewarded
        self.isBreakable = isBreakable
        self.localRect = localRect ?? rect
        self.accentNode = accentNode
        self.coreAccentNode = coreAccentNode
        self.glowNode = glowNode
        self.chevronNodes = chevronNodes
    }
}

/// A shatterable hallway entrance or exit glass pane.
public struct WindowPane {
    public var rect: CGRect
    public let node: SKNode
    public var shattered: Bool

    public init(rect: CGRect, node: SKNode, shattered: Bool = false) {
        self.rect = rect
        self.node = node
        self.shattered = shattered
    }
}

/// Marks the right-hand lip of a building roof for the "perfect edge jump" mechanic.
public struct TakeoffEdge {
    public var x: CGFloat
    public var y: CGFloat
    public var rewarded: Bool

    public init(x: CGFloat, y: CGFloat, rewarded: Bool = false) {
        self.x = x
        self.y = y
        self.rewarded = rewarded
    }
}

// MARK: - Set-Piece State Machines

/// Runtime state for a crumbling/collapsing building sequence.
public struct CollapseState {
    public var triggered: Bool
    public var fallVelocityY: CGFloat
    public var accelerationY: CGFloat
    public var maxFallSpeed: CGFloat
    public var offsetY: CGFloat
    public var debrisTimer: TimeInterval
    public var finished: Bool

    /// Seconds the roof holds after the runner's feet actually land, before it starts to sink.
    public var contactDelay: TimeInterval
    /// Time already spent in that hold.
    public var contactTimer: TimeInterval
    /// How far the roof is meant to sink during one normal crossing. The next roof is planned from this.
    public var plannedSink: CGFloat

    // Endless towers only. Daily collapses leave every field below at its default and keep the classic fall.
    /// The tower reacts when the runner comes near, not only when their feet land on it.
    public var proximityTriggered: Bool
    /// How this tower gives way. Nil on daily collapses.
    public var style: CollapseStyle?
    /// Seconds from the trigger until the runner comes near. Drives the crack opening.
    public var elapsed: TimeInterval
    /// Seconds the sink takes to reach `plannedSink` after the hold.
    public var rampDuration: TimeInterval
    /// Downward speed once the runner has left the roof.
    public var leaveSpeed: CGFloat
    /// Final drop below the built height. The roof stops here.
    public var finalDepth: CGFloat
    /// Layout speed of the chunk, used to predict the sink at a normal exit.
    public var referenceSpeed: CGFloat
    /// Late roofs keep dropping at this speed while the runner stays on them. Zero earlier.
    public var standSpeed: CGFloat
    /// Sink the roof reaches on its own after the hold. `plannedSink` is what a normal exit sees,
    /// which is smaller when a short roof is crossed before the ramp ends.
    public var crossingSink: CGFloat
    /// Points before the near edge where the approach starts.
    public var approachLead: CGFloat
    /// Set once the runner has cleared the far edge.
    public var runnerLeft: Bool
    /// The runner has stood on this roof since it triggered.
    public var runnerVisited: Bool

    public init(
        triggered: Bool = false,
        fallVelocityY: CGFloat = -60,
        accelerationY: CGFloat = -40,
        maxFallSpeed: CGFloat = -300,
        offsetY: CGFloat = 0,
        debrisTimer: TimeInterval = 0,
        finished: Bool = false,
        contactDelay: TimeInterval = 0,
        contactTimer: TimeInterval = 0,
        plannedSink: CGFloat = 0,
        proximityTriggered: Bool = false,
        style: CollapseStyle? = nil,
        elapsed: TimeInterval = 0,
        rampDuration: TimeInterval = 0.4,
        leaveSpeed: CGFloat = 0,
        finalDepth: CGFloat = 0,
        referenceSpeed: CGFloat = 300,
        standSpeed: CGFloat = 0,
        crossingSink: CGFloat = 0,
        approachLead: CGFloat = 420,
        runnerLeft: Bool = false,
        runnerVisited: Bool = false
    ) {
        self.triggered = triggered
        self.fallVelocityY = fallVelocityY
        self.accelerationY = accelerationY
        self.maxFallSpeed = maxFallSpeed
        self.offsetY = offsetY
        self.debrisTimer = debrisTimer
        self.finished = finished
        self.contactDelay = contactDelay
        self.contactTimer = contactTimer
        self.plannedSink = plannedSink
        self.proximityTriggered = proximityTriggered
        self.style = style
        self.elapsed = elapsed
        self.rampDuration = rampDuration
        self.leaveSpeed = leaveSpeed
        self.finalDepth = finalDepth
        self.referenceSpeed = referenceSpeed
        self.standSpeed = standSpeed
        self.crossingSink = crossingSink
        self.approachLead = approachLead
        self.runnerLeft = runnerLeft
        self.runnerVisited = runnerVisited
    }

    /// Current sink below the built height. Zero until the tower starts to give way.
    public var sunkDepth: CGFloat { max(0, -offsetY) }
}

/// A boat deck that rides the canal. Collision follows the same offset as the hull.
public struct DeckMotion {
    public var amplitude: CGFloat
    public var period: CGFloat
    public var phase: CGFloat
    public var time: CGFloat
    public var offsetY: CGFloat

    public init(amplitude: CGFloat, period: CGFloat, phase: CGFloat, time: CGFloat = 0, offsetY: CGFloat = 0) {
        self.amplitude = amplitude
        self.period = period
        self.phase = phase
        self.time = time
        self.offsetY = offsetY
    }

    /// Vertical offset at the current time. Zero amplitude stays still.
    public func sample() -> CGFloat {
        guard amplitude > 0, period > 0 else { return 0 }
        return amplitude * sin(time * 2 * .pi / period + phase)
    }
}

/// Runtime state for an orbital bomb impact set-piece.
public struct BombState {
    public enum Phase: Equatable {
        case waiting
        case falling
        case embedded
        case detonated
    }

    public var phase: Phase
    public let bombNode: SKSpriteNode
    public let targetCenterY: CGFloat
    public let centerX: CGFloat
    public var velocityY: CGFloat
    public var angularVelocity: CGFloat
    public var angularDrag: CGFloat
    public var hitRect: CGRect
    public var rubbleNodes: [SKSpriteNode]
    public var preSoundPlayed: Bool

    public init(
        phase: Phase = .waiting,
        bombNode: SKSpriteNode,
        targetCenterY: CGFloat,
        centerX: CGFloat,
        velocityY: CGFloat = -1200,
        angularVelocity: CGFloat = 0,
        angularDrag: CGFloat = 0,
        hitRect: CGRect,
        rubbleNodes: [SKSpriteNode] = [],
        preSoundPlayed: Bool = false
    ) {
        self.phase = phase
        self.bombNode = bombNode
        self.targetCenterY = targetCenterY
        self.centerX = centerX
        self.velocityY = velocityY
        self.angularVelocity = angularVelocity
        self.angularDrag = angularDrag
        self.hitRect = hitRect
        self.rubbleNodes = rubbleNodes
        self.preSoundPlayed = preSoundPlayed
    }
}

/// Runtime state for the giant mech leg stomp set-piece.
public struct LegState {
    public enum Phase: Equatable {
        case waiting
        case falling
        case stomped
    }

    public var phase: Phase
    public let legBottomNode: SKSpriteNode
    public let legTopNode: SKSpriteNode
    public let anchorX: CGFloat
    public let targetBottomY: CGFloat
    public var velocityY: CGFloat
    public var preSoundPlayed: Bool
    /// Nodes hidden/crushed when the leg stomps the roof facade.
    public var crushableNodes: [SKNode]
    /// Set once the stamp has caught the runner, so the crush only fires a single time.
    public var crushedPlayer: Bool
    /// Optional wet-ink reward. Nil on daily runs and whenever the stamp roof is armed
    /// with the original lethal-after-landing behavior.
    var ink: StampInkState?

    public init(
        phase: Phase = .waiting,
        legBottomNode: SKSpriteNode,
        legTopNode: SKSpriteNode,
        anchorX: CGFloat,
        targetBottomY: CGFloat,
        velocityY: CGFloat = -1600,
        preSoundPlayed: Bool = false,
        crushableNodes: [SKNode] = [],
        crushedPlayer: Bool = false
    ) {
        self.phase = phase
        self.legBottomNode = legBottomNode
        self.legTopNode = legTopNode
        self.anchorX = anchorX
        self.targetBottomY = targetBottomY
        self.velocityY = velocityY
        self.preSoundPlayed = preSoundPlayed
        self.crushableNodes = crushableNodes
        self.crushedPlayer = crushedPlayer
        self.ink = nil
    }
}


/// Runtime state for the computer throwing boss set-piece.
public struct BossState {
    /// `contact`: the device touched the runner and waits for the scene's hit/smash/parry decision.
    /// `returned`: the device was parried and is flying back to the boss.
    public enum Phase: Equatable { case waiting, telegraphing, launched, contact, returned, resolved }
    static let windup: TimeInterval = 0.8
    /// The first boss roofs keep the readable half-second throw. Later roofs shorten it,
    /// and the last step still leaves time to slide after the device leaves his hand.
    static func flightDuration(distanceMeters: Int) -> TimeInterval {
        let progress = min(1, max(0, Double(distanceMeters - 1_800) / 2_400))
        return 0.50 - 0.12 * progress
    }
    static let leadSpeedLimit: CGFloat = 480
    /// Flight time locked when this boss was placed, from the roof's distance.
    let flight: TimeInterval
    private static let gravity: CGFloat = 900
    var flightTimer: TimeInterval = 0
    var previousRunner: CGPoint = .zero
    public var phase: Phase
    public let bossNode: SKNode
    public let projectileNode: SKNode
    public var target: CGPoint
    public var projectilePosition: CGPoint
    public var velocity: CGVector
    public var telegraphTimer: TimeInterval
    public var previousProjectilePosition: CGPoint
    public var hitRect: CGRect
    public init(bossNode: SKNode, projectileNode: SKNode, target: CGPoint, hitRect: CGRect, distanceMeters: Int = 400) {
        self.phase = .waiting; self.bossNode = bossNode; self.projectileNode = projectileNode
        self.target = target; self.projectilePosition = projectileNode.position; self.velocity = .zero
        self.telegraphTimer = 0; self.previousProjectilePosition = projectileNode.position; self.hitRect = hitRect
        self.flight = Self.flightDuration(distanceMeters: distanceMeters)
        projectileNode.isHidden = true
    }

    mutating func launch(runner: CGPoint) {
        previousRunner = runner
        let duration = CGFloat(flight)
        velocity = CGVector(dx: (target.x - projectilePosition.x) / duration,
                            dy: (target.y - projectilePosition.y) / duration + Self.gravity * duration / 2)
    }

    /// Integrate constant gravity exactly and stop at the marker, including vertical throws.
    mutating func advanceProjectile(dt: TimeInterval) {
        previousProjectilePosition = projectilePosition
        let step = CGFloat(min(dt, flight - flightTimer))
        flightTimer += step
        projectilePosition.x += velocity.dx * step
        projectilePosition.y += (velocity.dy - Self.gravity * step / 2) * step
        velocity.dy -= Self.gravity * step
        projectileNode.position = projectilePosition
    }

    /// Test the two moving bodies in relative coordinates. A world-space swept box can
    /// register a hit after the runner has already passed the device at a different height.
    func intersectsRunner(at runner: CGPoint, sliding: Bool) -> Bool {
        let height = sliding ? GameConfig.slideHeight : GameConfig.playerHeight
        var entry: CGFloat = 0
        var exit: CGFloat = 1
        func overlaps(_ start: CGFloat, _ end: CGFloat, halfSize: CGFloat) -> Bool {
            let delta = end - start
            guard delta != 0 else { return abs(start) <= halfSize }
            let a = (-halfSize - start) / delta
            let b = (halfSize - start) / delta
            entry = max(entry, min(a, b))
            exit = min(exit, max(a, b))
            return entry <= exit
        }
        return overlaps(previousProjectilePosition.x - previousRunner.x, projectilePosition.x - runner.x,
                        halfSize: (hitRect.width + GameConfig.playerWidth) / 2)
            && overlaps(previousProjectilePosition.y - previousRunner.y, projectilePosition.y - runner.y,
                        halfSize: (hitRect.height + height) / 2)
    }
}

// MARK: - Sequence Chunk

/// Represents one procedurally generated building, hallway, crane, billboard, or set-piece chunk.
///
/// `frame.maxY` is the primary walkable roof/floor top surface in SpriteKit Y-up coordinates.
public final class SequenceChunk {
    public let type: SequenceType
    public let index: Int
    public var frame: CGRect
    public let rootNode: SKNode
    public var solidRects: [CGRect]
    public let isCrane: Bool
    public let isTrafficOverpass: Bool
    public var obstacles: [ObstacleInstance]
    public var collectibles: [RoofCollectible]
    public var windows: [WindowPane]
    public var takeoffEdge: TakeoffEdge
    public var doves: [DoveActor]
    public var collapseState: CollapseState?
    public var bombState: BombState?
    var splitRoute: SplitRoute?
    public var legState: LegState?
    public var bossState: BossState?
    public var passed: Bool
    public var craneTriggered: Bool
    /// Endless city set piece this chunk belongs to. Nil on ordinary roofs and in daily runs.
    public var citySetPiece: CitySetPieceKind? = nil
    /// Water rectangles that fail the run on contact. Empty unless this chunk carries a crossing.
    public var waterRects: [CGRect] = []
    /// Downhill slope roofs slide automatically and only allow a jump at the marked lip.
    public var forcesDownhillSlide = false
    /// Boat decks are thin solids. A miss falls past them into the water instead of hitting a wall.
    public var isSetPieceBoat = false
    /// Vertical ride of a boat deck. Nil on a still deck and on every roof.
    public var deckMotion: DeckMotion?
    /// The ordinary roof a city set piece leaves onto. Endless runs may stand a character here.
    public var isSetPieceExit = false
    /// Iconic city character on this ordinary roof. Nil outside endless encounters.
    var cityCast: CityCastEncounter?
    /// Optional continuous slope surface for downhill/uphill/ramp terrain chunks.
    public var slopeSurface: SlopeSurface?
    /// Optional swimmable water volume for river/canal/harbor swim chunks.
    public var swimWater: SwimWaterVolume?
    /// Optional 3-tier subway/rail set-piece simulation attached to subway chunks.
    public var subwaySection: SubwaySection?
    /// Optional camera framing hint for terrain-driven depth and zoom.
    public var terrainCameraHint: TerrainCameraHint?
    /// Sprite references for moving subway cars (keyed by `SubwayCar.id`), oncoming express, and trackside signal.
    public var subwayCarNodes: [Int: SKNode] = [:]
    public var subwayExpressNode: SKNode?
    public var subwaySignalNode: SKNode?

    // Internal bookkeeping for dynamic theme tinting and collapsing geometry.
    let baseFrame: CGRect
    let baseSolidRects: [CGRect]
    let baseTakeoffEdge: TakeoffEdge
    let hallwayCeilingY: CGFloat?
    var tintableSprites: [SKSpriteNode]
    var edgeMarkerNodes: [SKShapeNode]
    var edgeGlowNode: SKShapeNode?
    var detachedNodes: [SKNode]
    var dovesFlushed: Bool

    public init(
        type: SequenceType,
        index: Int,
        frame: CGRect,
        rootNode: SKNode,
        solidRects: [CGRect],
        isCrane: Bool = false,
        isTrafficOverpass: Bool = false,
        obstacles: [ObstacleInstance] = [],
        collectibles: [RoofCollectible] = [],
        windows: [WindowPane] = [],
        takeoffEdge: TakeoffEdge,
        doves: [DoveActor] = [],
        collapseState: CollapseState? = nil,
        bombState: BombState? = nil,
        legState: LegState? = nil,
        bossState: BossState? = nil,
        passed: Bool = false,
        craneTriggered: Bool = false,
        hallwayCeilingY: CGFloat? = nil,
        tintableSprites: [SKSpriteNode] = [],
        edgeMarkerNodes: [SKShapeNode] = [],
        edgeGlowNode: SKShapeNode? = nil
    ) {
        self.type = type
        self.index = index
        self.frame = frame
        self.baseFrame = frame
        self.rootNode = rootNode
        self.solidRects = solidRects
        self.baseSolidRects = solidRects
        self.isCrane = isCrane
        self.isTrafficOverpass = isTrafficOverpass
        self.obstacles = obstacles
        self.collectibles = collectibles
        self.windows = windows
        self.takeoffEdge = takeoffEdge
        self.baseTakeoffEdge = takeoffEdge
        self.doves = doves
        self.collapseState = collapseState
        self.bombState = bombState
        self.legState = legState
        self.bossState = bossState
        self.passed = passed
        self.craneTriggered = craneTriggered
        self.hallwayCeilingY = hallwayCeilingY
        self.tintableSprites = tintableSprites
        self.edgeMarkerNodes = edgeMarkerNodes
        self.edgeGlowNode = edgeGlowNode
        self.detachedNodes = []
        self.dovesFlushed = false
    }

    /// Applies a vertical translation offset (used when a collapsing building drops downward).
    func applyCollapseOffset(_ offsetY: CGFloat) {
        rootNode.position.y = offsetY
        frame = baseFrame.offsetBy(dx: 0, dy: offsetY)
        solidRects = baseSolidRects.map { $0.offsetBy(dx: 0, dy: offsetY) }
        takeoffEdge.x = baseTakeoffEdge.x
        takeoffEdge.y = baseTakeoffEdge.y + offsetY
        for i in obstacles.indices where !obstacles[i].triggered {
            obstacles[i].rect = obstacles[i].localRect.offsetBy(dx: 0, dy: offsetY)
        }
        for i in collectibles.indices where !collectibles[i].collected {
            collectibles[i].worldRect = collectibles[i].worldRect.offsetBy(dx: 0, dy: offsetY)
        }
    }

    /// Moves the boat deck and its hull. The canal stays where it was drawn.
    func applyDeckOffset(_ offsetY: CGFloat) {
        let dy = offsetY - (deckMotion?.offsetY ?? 0)
        frame = baseFrame.offsetBy(dx: 0, dy: offsetY)
        solidRects = baseSolidRects.map { $0.offsetBy(dx: 0, dy: offsetY) }
        takeoffEdge.x = baseTakeoffEdge.x
        takeoffEdge.y = baseTakeoffEdge.y + offsetY
        guard dy != 0 else { return }
        for node in rootNode.children where node.name == "setPieceBoat" || node.name == "setPieceBoatReflection" {
            node.position.y += dy
        }
        for marker in edgeMarkerNodes {
            marker.position.y += dy
        }
        edgeGlowNode?.position.y += dy
    }
}
