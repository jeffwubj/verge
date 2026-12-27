import CoreGraphics
import Foundation

// MARK: - Tuning

/// Numbers for the chasing boss. Speeds are world points per second.
enum ChaseBossTuning {
    /// The chase can only start once the runner has covered this distance. 1000 m is a major
    /// milestone most runs reach after the opening encounters, and at a typical 300-400 pt/s
    /// it is roughly 25-35 seconds in, so a new run is never ambushed early.
    /// Only begins chasing after the first boss (1600m) and city character (1800m) have appeared.
    static let startDistanceMeters = 2_100
    /// A window whose average speed is under this counts as slow. Endless pacing settles an
    /// unhurried run near 410 pt/s; 340 leaves room for ordinary dips but flags a run that
    /// keeps stumbling.
    static let slowSpeed: CGFloat = 340
    /// The slow average must hold this long. A stumble costs about half a second and a
    /// slowdown box a little over one, so neither can fill the window on its own.
    static let slowWindow: TimeInterval = 4.0
    /// Seconds between the warning and the boss landing behind the runner.
    static let warningSeconds: TimeInterval = 1.2
    /// While warned, the recent average must recover past this to call the warning off.
    static let warningCancelSpeed: CGFloat = 380
    /// Recent-speed window used to cancel a warning once the runner speeds up again.
    static let recentWindow: TimeInterval = 1.0
    /// The runner must hold at least this speed, above the boss pace, to count as pulling away.
    static let escapeMargin: CGFloat = 40
    /// Seconds of sustained pulling away before the boss gives up.
    static let escapeSeconds: TimeInterval = 2.5
    /// Once giving up, the boss leaves when he is this far behind.
    static let giveUpGap: CGFloat = 300
    /// The runner is caught only when the bodies touch. A boss who jumps past without
    /// touching has not caught anyone. Half-width follows the drawn suit, not the empty sprite margin.
    static let bodyHalfWidth: CGFloat = 24
    static let bodyHeight: CGFloat = 128
    /// Still used for jump takeoff and spawn, not for the catch itself.
    static let catchGap: CGFloat = 18
    /// Distance at which Beijing's active briefcase swings out and knocks the boss away.
    static let repelGap: CGFloat = 95
    static let repelKnockbackSpeed: CGFloat = -220
    static let repelLaunchVelocity: CGFloat = 380
    /// Where the boss lands when the chase starts: just behind the visible left edge.
    static let spawnBehind: CGFloat = 150
    /// Chase speed never drops under this, so a crawling runner is always caught.
    static let minimumChaseSpeed: CGFloat = 400
    /// The boss runs this much faster than the runner's pace when the chase began.
    static let chaseLead: CGFloat = 60
    static let maximumChaseSpeed: CGFloat = 1100
    /// Grace after a shield save or a fall rescue.
    static let reviveGraceSeconds: TimeInterval = 3.0
    /// Quiet time after a chase ends before another can start.
    static let cooldownSeconds: TimeInterval = 12
    /// A boss this far behind is off the retained roofs; he just leaves.
    static let lostGap: CGFloat = 600

    // Boss traversal.
    // A heavier arc than the runner's so the boss clears the same gaps and roof rises
    // even when the level built them for a faster pace.
    static let gravity: CGFloat = 1600
    static let jumpVelocity: CGFloat = 760
    /// Seconds a boss jump stays in the air over a level gap.
    static var jumpAirTime: CGFloat { 2 * jumpVelocity / gravity }
    /// Fastest the boss sprints to clear a gap the level built for a fast runner.
    static let maximumJumpSpeed: CGFloat = 1400
}

// MARK: - Terrain

/// A walkable roof top for the boss.
struct ChaseBossSurface: Equatable {
    var minX: CGFloat
    var maxX: CGFloat
    var top: CGFloat
}

/// The roofs the boss runs on, read from the live chunk geometry.
struct ChaseBossTerrain: Equatable {
    var surfaces: [ChaseBossSurface]

    static let empty = ChaseBossTerrain(surfaces: [])

    /// Roof tops from chunk solids, plus split-route decks. Sorted left to right.
    static func from(chunks: [SequenceChunk]) -> ChaseBossTerrain {
        var surfaces: [ChaseBossSurface] = []
        for chunk in chunks {
            // A chunk's roof is its widest solid reaching the frame top; walls are narrow or lower.
            let roof = chunk.solidRects
                .filter { $0.width >= 24 && abs($0.maxY - chunk.frame.maxY) <= 1 }
                .max { $0.width < $1.width }
            if let roof {
                surfaces.append(ChaseBossSurface(minX: roof.minX, maxX: roof.maxX, top: roof.maxY))
            }
            if let route = chunk.splitRoute {
                surfaces.append(ChaseBossSurface(minX: route.deck.minX, maxX: route.deck.maxX, top: route.deck.maxY))
            }
        }
        surfaces.sort { $0.minX < $1.minX }
        return ChaseBossTerrain(surfaces: surfaces)
    }

    /// Highest surface under `x`, if any.
    func surface(at x: CGFloat) -> ChaseBossSurface? {
        surfaces.filter { x >= $0.minX && x <= $0.maxX }.max { $0.top < $1.top }
    }

    /// First surface starting after `x` whose gap from `fromX` is at most `reach`.
    func nextSurface(after x: CGFloat, reach: CGFloat) -> ChaseBossSurface? {
        surfaces.first { $0.minX > x && $0.minX - x <= reach }
    }
}

// MARK: - Frame input

/// Why a chase may not run right now.
enum ChaseBossExclusion: String, Equatable {
    case daily
    case bossEncounter
    case cityCast
    case setPiece
    case split
    case flying
    case revive
}

/// Everything the chase needs to know about one frame.
struct ChaseBossFrame {
    var dt: TimeInterval
    var isEndless: Bool
    var distanceMeters: Int
    var runnerX: CGFloat
    var runnerSpeed: CGFloat
    var runnerFeetY: CGFloat
    /// Standing height unless the runner is sliding. Defaults keep older call sites valid.
    var runnerHeight: CGFloat = GameConfig.playerHeight
    var runnerAlive: Bool
    var exclusion: ChaseBossExclusion?
    var terrain: ChaseBossTerrain
    var briefcaseActive: Bool = false
}

/// What the chase did this frame, for sound, callouts, and the death.
enum ChaseBossEvent: Equatable {
    case warned
    case warningCancelled
    case appeared
    case closing
    case gaveUp
    case repelled
    case caught
    case calledOff
}

// MARK: - Chase

/// The boss in a suit who chases a runner that stays slow.
///
/// Pure simulation: `GameScene` feeds it a `ChaseBossFrame` each step and draws `boss`.
/// The boss moves by running and jumping on the real roof tops; he never teleports.
final class ChaseBoss {
    enum Phase: Equatable {
        case idle
        case warning
        case chasing
        /// Speed is paused for an excluded stretch (boss throw, set piece, split, flight...).
        case paused
        case givingUp
        case caught
    }

    struct Body: Equatable {
        /// Centre x.
        var x: CGFloat
        /// Feet y.
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var grounded: Bool
        /// Distance run, driving the run cycle.
        var stride: CGFloat
        /// Running speed to resume on landing. A jump may sprint faster to clear its gap.
        var cruise: CGFloat = 0
    }

    private(set) var phase: Phase = .idle
    private(set) var boss = Body(x: 0, y: 0, vx: 0, vy: 0, grounded: true, stride: 0)
    private(set) var lastEvent: ChaseBossEvent?
    /// Seconds of running chase time, for tests and pacing of the closing cue.
    private(set) var chaseTime: TimeInterval = 0

    /// Rolling (time, distance) samples of the runner, newest last.
    private var samples: [(t: TimeInterval, x: CGFloat)] = []
    private var clock: TimeInterval = 0
    private var warningTimer: TimeInterval = 0
    private var escapeTimer: TimeInterval = 0
    private var graceTimer: TimeInterval = 0
    private var cooldown: TimeInterval = 0
    private var closingCueTimer: TimeInterval = 0
    /// Pace locked when the chase starts, so a runner who speeds up can pull away.
    private var lockedChaseSpeed: CGFloat = 0
    private var jumpTarget: ChaseBossSurface?
    private var lastRunnerX: CGFloat?

    var isActive: Bool { phase != .idle }
    /// The boss should be drawn.
    var isVisible: Bool { phase == .chasing || phase == .paused || phase == .givingUp || phase == .caught }

    /// Distance from the boss centre to the runner.
    func gap(runnerX: CGFloat) -> CGFloat { runnerX - boss.x }

    /// True only when the boss body overlaps the runner. Being ahead, or jumping past, is not a catch.
    static func bodiesTouch(
        bossX: CGFloat, bossFeetY: CGFloat,
        runnerX: CGFloat, runnerFeetY: CGFloat, runnerHeight: CGFloat
    ) -> Bool {
        let bossLeft = bossX - ChaseBossTuning.bodyHalfWidth
        let bossRight = bossX + ChaseBossTuning.bodyHalfWidth
        let runnerLeft = runnerX - GameConfig.playerWidth / 2
        let runnerRight = runnerX + GameConfig.playerWidth / 2
        let horizontal = bossLeft < runnerRight && bossRight > runnerLeft
        let vertical = bossFeetY < runnerFeetY + runnerHeight && bossFeetY + ChaseBossTuning.bodyHeight > runnerFeetY
        return horizontal && vertical
    }

    func touchesRunner(_ frame: ChaseBossFrame) -> Bool {
        Self.bodiesTouch(
            bossX: boss.x, bossFeetY: boss.y,
            runnerX: frame.runnerX, runnerFeetY: frame.runnerFeetY, runnerHeight: frame.runnerHeight
        )
    }

    /// Average runner speed over the last `window` seconds. Nil until the window is full.
    func averageSpeed(window: TimeInterval) -> CGFloat? {
        guard let first = samples.first, let last = samples.last, last.t - first.t >= window - 1e-9 else { return nil }
        let cutoff = last.t - window
        // Interpolate the position at the cutoff between the two samples around it.
        var startX = first.x
        for i in 1..<samples.count where samples[i].t >= cutoff {
            let a = samples[i - 1], b = samples[i]
            let f = b.t > a.t ? (cutoff - a.t) / (b.t - a.t) : 1
            startX = a.x + (b.x - a.x) * max(0, min(1, f))
            break
        }
        return (last.x - startX) / CGFloat(window)
    }

    func reset() {
        phase = .idle
        samples.removeAll()
        clock = 0
        warningTimer = 0
        escapeTimer = 0
        graceTimer = 0
        cooldown = 0
        chaseTime = 0
        jumpTarget = nil
        lastRunnerX = nil
        lastEvent = nil
    }

    /// A shield save or fall rescue: stand down and hold off for the grace period.
    func noteRevive() {
        standDown()
        graceTimer = ChaseBossTuning.reviveGraceSeconds
    }

    /// Ends any warning or chase without a catch.
    func standDown() {
        if phase != .idle {
            phase = .idle
            cooldown = ChaseBossTuning.cooldownSeconds
        }
        warningTimer = 0
        escapeTimer = 0
        jumpTarget = nil
    }

    @discardableResult
    func update(_ frame: ChaseBossFrame) -> [ChaseBossEvent] {
        var events: [ChaseBossEvent] = []
        lastEvent = nil
        let dt = max(0, min(frame.dt, 1.0 / 20.0))
        clock += dt
        graceTimer = max(0, graceTimer - dt)
        cooldown = max(0, cooldown - dt)

        guard frame.runnerAlive, frame.isEndless else {
            // A catch ends the run. He stays where he caught the runner and laughs; every other
            // ending clears him.
            if !(phase == .caught && frame.isEndless) {
                if phase != .idle { standDown() }
            }
            samples.removeAll()
            return events
        }

        // A runner who jumped back or restarted starts a fresh window.
        if let last = lastRunnerX, frame.runnerX < last - 1 { samples.removeAll() }
        lastRunnerX = frame.runnerX
        var exclusion = frame.exclusion
        if exclusion == nil, graceTimer > 0 { exclusion = .revive }

        // Never let intentionally slower swimming / terrain-theatre traversal poison the boss's
        // rolling average speed window and ambush the runner immediately on exit.
        if exclusion == .setPiece && (phase == .idle || phase == .warning) {
            samples.removeAll()
        } else {
            samples.append((clock, frame.runnerX))
            while let first = samples.first, clock - first.t > ChaseBossTuning.slowWindow + 0.5 { samples.removeFirst() }
        }
        let average = averageSpeed(window: ChaseBossTuning.slowWindow)
        let recent = averageSpeed(window: ChaseBossTuning.recentWindow)

        switch phase {
        case .idle:
            guard frame.distanceMeters >= ChaseBossTuning.startDistanceMeters, cooldown <= 0,
                  exclusion == nil, let average, average < ChaseBossTuning.slowSpeed else { break }
            phase = .warning
            warningTimer = ChaseBossTuning.warningSeconds
            events.append(.warned)

        case .warning:
            if exclusion != nil {
                phase = .idle
                cooldown = max(cooldown, 2.0)
                events.append(.warningCancelled)
                break
            }
            if let recent, recent >= ChaseBossTuning.warningCancelSpeed {
                phase = .idle
                cooldown = max(cooldown, 6.0)
                events.append(.warningCancelled)
                break
            }
            warningTimer -= dt
            if warningTimer <= 0 {
                appear(behind: frame, average: average)
                events.append(.appeared)
            }

        case .chasing, .paused:
            if exclusion != nil {
                phase = .paused
                holdPosition(on: frame.terrain)
            } else {
                // If the boss was held behind a huge culled terrain theatre (e.g., downhill + swim + uphill)
                // and no ground remains under him, gracefully call off the chase instead of floating off-screen.
                let bossHasGround = frame.terrain.surfaces.contains { boss.x >= $0.minX - 40 && boss.x <= $0.maxX + 40 }
                if !bossHasGround && gap(runnerX: frame.runnerX) > 900 {
                    standDown()
                    events.append(.calledOff)
                    break
                }
                phase = .chasing
                chaseTime += dt
                let target = lockedChaseSpeed
                let hitWall = advanceBoss(dt: dt, speed: target, terrain: frame.terrain, runnerX: frame.runnerX)
                if hitWall {
                    // Blocked by a building wall: bounce back and let the runner escape.
                    phase = .givingUp
                    escapeTimer = 0
                    events.append(.gaveUp)
                    break
                }
                // Pulling away: the recent pace stays clearly above the boss. A dash alone
                // cannot fill the window; the runner has to keep it up.
                if let recent, recent >= target + ChaseBossTuning.escapeMargin {
                    escapeTimer += dt
                } else {
                    escapeTimer = max(0, escapeTimer - dt * 2)
                }
                let currentGap = gap(runnerX: frame.runnerX)
                if frame.briefcaseActive && currentGap <= ChaseBossTuning.repelGap && currentGap >= -ChaseBossTuning.bodyHalfWidth * 2 {
                    // Beijing's briefcase knocks the boss back and sends him packing.
                    phase = .givingUp
                    escapeTimer = 0
                    boss.cruise = max(120, frame.runnerSpeed - 160)
                    boss.vx = ChaseBossTuning.repelKnockbackSpeed
                    boss.vy = max(boss.vy, ChaseBossTuning.repelLaunchVelocity)
                    boss.grounded = false
                    jumpTarget = nil
                    events.append(.repelled)
                } else if escapeTimer >= ChaseBossTuning.escapeSeconds {
                    phase = .givingUp
                    escapeTimer = 0
                    events.append(.gaveUp)
                } else if touchesRunner(frame) {
                    phase = .caught
                    boss.vx = 0
                    events.append(.caught)
                } else if currentGap > ChaseBossTuning.lostGap || boss.y < GameConfig.abyssY {
                    // Lost behind the camera or dropped: he leaves rather than teleporting back.
                    phase = .idle
                    cooldown = ChaseBossTuning.cooldownSeconds
                    events.append(.calledOff)
                } else if currentGap < 90 {
                    closingCueTimer -= dt
                    if closingCueTimer <= 0 {
                        closingCueTimer = 0.7
                        events.append(.closing)
                    }
                }
            }

        case .givingUp:
            // He slows to a jog and drops back; no catch is possible now.
            advanceBoss(dt: dt, speed: max(120, frame.runnerSpeed - 160), terrain: frame.terrain, runnerX: frame.runnerX)
            if gap(runnerX: frame.runnerX) >= ChaseBossTuning.giveUpGap || boss.y < GameConfig.abyssY {
                phase = .idle
                cooldown = ChaseBossTuning.cooldownSeconds
            }

        case .caught:
            break
        }
        lastEvent = events.last
        return events
    }

    // MARK: - Boss movement

    private func chaseSpeed(average: CGFloat?, runnerSpeed: CGFloat) -> CGFloat {
        let basis = max(average ?? runnerSpeed, runnerSpeed)
        return min(ChaseBossTuning.maximumChaseSpeed, max(ChaseBossTuning.minimumChaseSpeed, basis + ChaseBossTuning.chaseLead))
    }

    private func appear(behind frame: ChaseBossFrame, average: CGFloat?) {
        lockedChaseSpeed = chaseSpeed(average: average, runnerSpeed: frame.runnerSpeed)
        // Land on a real roof: the one under the spawn point, or else the nearest roof
        // behind the runner. Never in mid-air over a gap.
        let wanted = frame.runnerX - ChaseBossTuning.spawnBehind
        var x = wanted
        var top = frame.runnerFeetY
        if let here = frame.terrain.surface(at: wanted) {
            top = here.top
        } else if let behind = frame.terrain.surfaces
            .filter({ $0.maxX < frame.runnerX - ChaseBossTuning.catchGap && $0.maxX > frame.runnerX - ChaseBossTuning.lostGap })
            .max(by: { $0.maxX < $1.maxX }) {
            x = behind.maxX - 12
            top = behind.top
        } else {
            // No roof behind: do not start the chase.
            phase = .idle
            return
        }
        boss = Body(x: x, y: top, vx: 0, vy: 0, grounded: true, stride: 0)
        jumpTarget = nil
        escapeTimer = 0
        chaseTime = 0
        closingCueTimer = 0
        phase = .chasing
    }

    /// Paused: the boss stays on his roof where he is.
    private func holdPosition(on terrain: ChaseBossTerrain) {
        boss.vx = 0
        if let surface = terrain.surface(at: boss.x), boss.grounded {
            boss.y = surface.top
        }
    }

    /// Runs and jumps the boss across the roofs. Gravity, takeoff at roof edges, wall
    /// blocking, and landings on real roof tops; no position is ever set directly.
    /// Returns `true` when the boss slammed into a vertical building wall and was blocked.
    @discardableResult
    func advanceBoss(dt: TimeInterval, speed: CGFloat, terrain: ChaseBossTerrain, runnerX: CGFloat) -> Bool {
        let step = CGFloat(dt)
        let prevX = boss.x
        let prevY = boss.y
        if boss.grounded || boss.cruise == 0 { boss.vx = speed }
        boss.cruise = speed
        if boss.grounded {
            guard let here = terrain.surface(at: boss.x) else {
                boss.grounded = false
                boss.vy = 0
                fall(dt: dt, terrain: terrain)
                return false
            }
            boss.y = here.top
            // Take off at the roof edge when the next roof is within reach.
            let lookAhead = speed * step + 2
            if boss.x + lookAhead > here.maxX, boss.x < runnerX - ChaseBossTuning.catchGap {
                let gapEnd = terrain.surfaces.filter { $0.minX >= here.maxX - 0.5 }.map(\.minX).min()
                let reach = ChaseBossTuning.maximumJumpSpeed * ChaseBossTuning.jumpAirTime
                if let next = terrain.nextSurface(after: here.maxX - 0.5, reach: reach),
                   (gapEnd ?? next.minX) - here.maxX > 1 {
                    jumpTarget = next
                    // Fly so the arc comes down on the next roof, past its near edge and short of its far edge.
                    // A higher roof is reached sooner on the way down, so the flight time uses its height.
                    let rise = next.top - here.top
                    let v = ChaseBossTuning.jumpVelocity, g = ChaseBossTuning.gravity
                    let disc = v * v - 2 * g * rise
                    let air = disc > 0 ? (v + disc.squareRoot()) / g : ChaseBossTuning.jumpAirTime
                    let earliest = (next.minX + 20 - boss.x) / air
                    let latest = (next.maxX - 20 - boss.x) / air
                    let wanted = min(max(speed, earliest), max(earliest, latest))
                    boss.vx = min(ChaseBossTuning.maximumJumpSpeed, max(speed * 0.6, wanted))
                    boss.grounded = false
                    boss.vy = ChaseBossTuning.jumpVelocity
                }
            }
        }
        let nextX = boss.x + boss.vx * step
        // Real wall blocking: if moving forward hits the side wall of a taller building
        // whose top is clearly above the boss's feet, he gets blocked instead of phasing through.
        if boss.vx > 0, let wall = terrain.surfaces
            .filter({ $0.minX > prevX - 4 && $0.minX <= nextX + 4 && $0.top > prevY + 12 })
            .min(by: { $0.minX < $1.minX }) {
            boss.x = wall.minX - 6
            boss.vx = -75
            boss.vy = max(boss.vy, 110)
            boss.grounded = false
            jumpTarget = nil
            return true
        }
        boss.x = nextX
        boss.stride += boss.vx * step
        if !boss.grounded { fall(dt: dt, terrain: terrain) }
        return false
    }

    private func fall(dt: TimeInterval, terrain: ChaseBossTerrain) {
        let previousY = boss.y
        boss.vy -= ChaseBossTuning.gravity * CGFloat(dt)
        boss.y += boss.vy * CGFloat(dt)
        guard boss.vy <= 0 else { return }
        // Land on the highest roof the feet are over, as long as the fall has only just
        // reached its top. The tolerance covers one step of falling, so a landing is not
        // missed when the feet cross the roof line while still over the gap before it.
        let tolerance = max(2, -boss.vy * CGFloat(dt) + 1)
        let landing = terrain.surfaces
            .filter { boss.x >= $0.minX - 4 && boss.x <= $0.maxX + 4 && previousY >= $0.top - 0.5 && boss.y <= $0.top && boss.y >= $0.top - tolerance }
            .max { $0.top < $1.top }
        if let landing {
            boss.y = landing.top
            boss.vy = 0
            boss.grounded = true
            boss.vx = boss.cruise
            jumpTarget = nil
        }
    }
}

