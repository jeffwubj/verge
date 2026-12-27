import CoreGraphics
import Foundation
import SpriteKit

/// Visual and regional theme for a 3-tier subway/rail set-piece section.
public enum SubwayTheme: String, Equatable, CaseIterable, Sendable {
    /// Open-air elevated steel track with graffiti cars, steam grates, and green station signs.
    case newYorkElevated
    /// Arched underground tunnel ceiling with warm yellow strip lights and roundel signs.
    case londonTube
    /// Clean high-speed elevated commuter rail.
    case tokyoExpress
    /// Tropical elevated skytrain viaduct.
    case bangkokBTS

    /// Curated station names displayed on platform signage for each theme.
    public var stationNames: [String] {
        switch self {
        case .newYorkElevated:
            return ["CANAL ST", "FULTON", "TIMES SQ", "14 ST", "BLEECKER", "JAY ST"]
        case .londonTube:
            return ["HOLBORN", "OXFORD CIR", "PICCADILLY", "BANK", "ANGEL", "EUSTON"]
        case .tokyoExpress:
            return ["SHIBUYA", "SHINJUKU", "UENO", "AKIHABARA", "GINZA", "IKEBUKURO"]
        case .bangkokBTS:
            return ["SIAM", "ASOK", "MO CHIT", "NANA", "CHIT LOM", "ARI"]
        }
    }
}

/// A moving rail car inside a subway section.
/// Same-direction cars provide runnable L1 roof decks; the oncoming express is strictly a hazard.
public struct SubwayCar: Equatable, Sendable {
    public let id: Int
    public var minX: CGFloat
    public let width: CGFloat
    public let baseY: CGFloat
    public let height: CGFloat
    public let speedX: CGFloat
    public let isExpressOncoming: Bool

    public init(
        id: Int,
        minX: CGFloat,
        width: CGFloat,
        baseY: CGFloat,
        height: CGFloat,
        speedX: CGFloat,
        isExpressOncoming: Bool = false
    ) {
        self.id = id
        self.minX = minX
        self.width = width
        self.baseY = baseY
        self.height = height
        self.speedX = speedX
        self.isExpressOncoming = isExpressOncoming
    }

    public var maxX: CGFloat { minX + width }
    public var deckY: CGFloat { baseY + height }
    public var deckRect: CGRect {
        CGRect(x: minX, y: deckY - 4, width: width, height: 4)
    }
    public var hazardRect: CGRect {
        CGRect(x: minX + 4, y: baseY, width: max(1, width - 8), height: max(1, height - 4))
    }
}

/// An L0 steam grate that launches the runner upward onto L1 car roofs or L2 catwalks.
public struct SteamGrate: Equatable, Sendable {
    public let minX: CGFloat
    public let maxX: CGFloat
    public let baseY: CGFloat
    public let boostVelocityY: CGFloat

    public init(minX: CGFloat, maxX: CGFloat, baseY: CGFloat, boostVelocityY: CGFloat) {
        self.minX = minX
        self.maxX = maxX
        self.baseY = baseY
        self.boostVelocityY = boostVelocityY
    }
}

/// Electrified live third-rail segment along L0. Touching it while grounded & unshielded shocks the runner.
public struct ThirdRailHazard: Equatable, Sendable {
    public let minX: CGFloat
    public let maxX: CGFloat
    public let baseY: CGFloat

    public init(minX: CGFloat, maxX: CGFloat, baseY: CGFloat) {
        self.minX = minX
        self.maxX = maxX
        self.baseY = baseY
    }
}

/// Trackside warning signal that telegraphs the oncoming express train.
public struct SubwaySignal: Equatable, Sendable {
    public let x: CGFloat
    public let baseY: CGFloat
    public var active: Bool
    public var warningProgress: CGFloat

    public init(x: CGFloat, baseY: CGFloat, active: Bool = false, warningProgress: CGFloat = 0) {
        self.x = x
        self.baseY = baseY
        self.active = active
        self.warningProgress = warningProgress
    }
}

/// Gameplay and audio events emitted by `SubwaySection.advance(...)`.
public enum SubwayEvent: Equatable, Sendable {
    case enteredSection(theme: SubwayTheme)
    case expressWarningStarted(leadTime: TimeInterval)
    case expressPassed(nearMiss: Bool)
    /// Forgiving collision outcome: caller sheds an outfit/stumbles and bounces runner upward.
    case expressHitBounce(suggestedLiftY: CGFloat)
    case steamGrateBoost(velocityY: CGFloat)
    case thirdRailShock
    case railClack
}

/// Self-contained 3-tier subway/rail theatre simulation.
///
/// Tier layout:
/// - **L0 (`baseY`)**: Track/platform floor with steam grates and oncoming express hazard.
/// - **L1 (`baseY + trainHeight`)**: Same-direction moving graffiti train car roofs (one-way decks).
/// - **L2 (`catwalkY`)**: Upper steel catwalk segments (one-way decks).
public struct SubwaySection: Equatable, Sendable {
    public enum ExpressState: Equatable, Sendable {
        case idle
        case warning(remaining: TimeInterval)
        case running
        case passed
        case hitResolved
    }

    public static let expressWarningDuration: TimeInterval = 1.15
    public static let minLength: CGFloat = 960
    public static let maxLength: CGFloat = 2_800
    public static let defaultTrainHeight: CGFloat = 38
    public static let defaultCatwalkOffset: CGFloat = 78
    public static let deckQueryPadding: CGFloat = 120
    public static let nearMissVerticalThreshold: CGFloat = 42
    public static let expressClearanceTolerance: CGFloat = 6
    public static let railClackInterval: TimeInterval = 0.48
    public static let grateCooldownDuration: TimeInterval = 0.35

    public let theme: SubwayTheme
    public let minX: CGFloat
    public let maxX: CGFloat
    public let baseY: CGFloat
    public let trainHeight: CGFloat
    public let catwalkY: CGFloat
    public let catwalkRects: [CGRect]
    public let stationName: String
    public let steamGrates: [SteamGrate]
    public let thirdRails: [ThirdRailHazard]
    public var cars: [SubwayCar]
    public var oncomingExpress: SubwayCar?
    public var signal: SubwaySignal
    public private(set) var expressState: ExpressState

    private let expressSpeed: CGFloat
    private let carWrapGap: CGFloat
    private var hasEnteredSection: Bool
    private var nearMissObserved: Bool
    private var railClackTimer: TimeInterval
    private var grateCooldowns: [TimeInterval]
    private var expressWavesRemaining: Int

    /// Deterministic SplitMix64 PRNG so identical seeds always generate identical sections.
    private struct SeededRNG {
        var state: UInt64

        mutating func nextUInt64() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func nextCGFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
            let unit = Double(nextUInt64() >> 11) / Double(1 << 53)
            return range.lowerBound + CGFloat(unit) * (range.upperBound - range.lowerBound)
        }

        mutating func nextInt(in range: ClosedRange<Int>) -> Int {
            let span = UInt64(range.upperBound - range.lowerBound + 1)
            return range.lowerBound + Int(nextUInt64() % span)
        }
    }

    public static func build(
        theme: SubwayTheme,
        startX: CGFloat,
        length: CGFloat,
        baseY: CGFloat,
        referenceSpeed: CGFloat,
        seed: UInt64
    ) -> SubwaySection {
        let clampedLength = min(maxLength, max(minLength, length))
        let endX = startX + clampedLength
        let safeRefSpeed = max(120, abs(referenceSpeed))
        let trainHeight = defaultTrainHeight
        let catwalkY = baseY + defaultCatwalkOffset

        var rng = SeededRNG(state: seed ^ themeSeedSalt(theme))

        // Station signage
        let names = theme.stationNames
        let stationName = names[rng.nextInt(in: 0...(names.count - 1))]

        // Scale car count with track length: 5–6 moving cars on long theatres, 3–4 on compact ones.
        let carCount = clampedLength >= 1_900 ? rng.nextInt(in: 5...6) : rng.nextInt(in: 3...4)
        let carGap = rng.nextCGFloat(in: 56...92)
        let carSpeedFactor = rng.nextCGFloat(in: 0.35...0.52)
        let carSpeed = safeRefSpeed * carSpeedFactor
        let totalGapWidth = carGap * CGFloat(carCount - 1)
        let leadPadding = rng.nextCGFloat(in: 120...180)
        let usableWidth = max(480, clampedLength - leadPadding - 140 - totalGapWidth)
        let baseCarWidth = min(230, max(130, usableWidth / CGFloat(carCount)))

        var cars: [SubwayCar] = []
        cars.reserveCapacity(carCount)
        var cursorX = startX + leadPadding
        for index in 0..<carCount {
            let jitter = rng.nextCGFloat(in: -14...14)
            let width = min(240, max(120, baseCarWidth + jitter))
            cars.append(
                SubwayCar(
                    id: index + 1,
                    minX: cursorX,
                    width: width,
                    baseY: baseY,
                    height: trainHeight,
                    speedX: carSpeed,
                    isExpressOncoming: false
                )
            )
            cursorX += width + carGap
        }

        // 2 L0 steam grates: one before the first car and one inside a gap between cars.
        let grateWidth: CGFloat = 46
        let grateBoost: CGFloat = 520
        var steamGrates: [SteamGrate] = []
        let firstGrateMinX = max(startX + 36, cars[0].minX - 84)
        steamGrates.append(
            SteamGrate(
                minX: firstGrateMinX,
                maxX: firstGrateMinX + grateWidth,
                baseY: baseY,
                boostVelocityY: grateBoost
            )
        )
        if cars.count >= 2 {
            let gapIndex = min(cars.count - 2, max(0, rng.nextInt(in: 0...(cars.count - 2))))
            let gapStart = cars[gapIndex].maxX
            let gapEnd = cars[gapIndex + 1].minX
            let gapCenter = (gapStart + gapEnd) * 0.5
            steamGrates.append(
                SteamGrate(
                    minX: gapCenter - grateWidth * 0.5,
                    maxX: gapCenter + grateWidth * 0.5,
                    baseY: baseY,
                    boostVelocityY: grateBoost
                )
            )
        }
        if clampedLength >= 1_900 && cars.count >= 4 {
            let laterGapStart = cars[cars.count - 2].maxX
            let laterGapEnd = cars[cars.count - 1].minX
            let laterCenter = (laterGapStart + laterGapEnd) * 0.5
            steamGrates.append(
                SteamGrate(
                    minX: laterCenter - grateWidth * 0.5,
                    maxX: laterCenter + grateWidth * 0.5,
                    baseY: baseY,
                    boostVelocityY: grateBoost
                )
            )
        }

        // Upper L2 steel catwalk decks at catwalkY (4 on long theatres, 2–3 on compact ones).
        let catwalkCount = clampedLength >= 1_900 ? 4 : rng.nextInt(in: 2...3)
        let catwalkSpacing = (clampedLength - 220) / CGFloat(catwalkCount)
        var catwalkRects: [CGRect] = []
        catwalkRects.reserveCapacity(catwalkCount)
        for index in 0..<catwalkCount {
            let segmentWidth = rng.nextCGFloat(in: 140...220)
            let segStart = startX + 140 + CGFloat(index) * catwalkSpacing + rng.nextCGFloat(in: -18...18)
            let clampedStart = min(endX - segmentWidth - 36, max(startX + 80, segStart))
            catwalkRects.append(
                CGRect(x: clampedStart, y: catwalkY - 4, width: segmentWidth, height: 4)
            )
        }

        // Oncoming express train hazard (long theatres recycle for a thrilling 2nd faster wave).
        let expressSpeed = max(300, abs(referenceSpeed) * (theme == .newYorkElevated ? 0.98 : 0.92))
        let expressWidth: CGFloat = 240
        let oncomingExpress = SubwayCar(
            id: 900,
            minX: endX + 180,
            width: expressWidth,
            baseY: baseY,
            height: trainHeight,
            speedX: -expressSpeed,
            isExpressOncoming: true
        )

        let signal = SubwaySignal(
            x: startX + 360,
            baseY: baseY,
            active: false,
            warningProgress: 0
        )

        let extraWaves = clampedLength >= 1_900 ? 1 : 0

        // Live electrified third-rail segments along L0 (strictly clear of portals & steam grates).
        var thirdRails: [ThirdRailHazard] = []
        if clampedLength >= 1_600 {
            let railWidth: CGFloat = theme == .newYorkElevated ? 68 : 56
            let strideX: CGFloat = theme == .newYorkElevated ? 520 : 680
            var rx = startX + 340
            while rx + railWidth < endX - 240 {
                let clearOfGrates = steamGrates.allSatisfy { rx > $0.maxX + 64 || rx + railWidth < $0.minX - 64 }
                if clearOfGrates {
                    thirdRails.append(ThirdRailHazard(minX: rx, maxX: rx + railWidth, baseY: baseY))
                    rx += strideX
                } else {
                    rx += 120
                }
            }
        }

        return SubwaySection(
            theme: theme,
            minX: startX,
            maxX: endX,
            baseY: baseY,
            trainHeight: trainHeight,
            catwalkY: catwalkY,
            catwalkRects: catwalkRects,
            stationName: stationName,
            steamGrates: steamGrates,
            thirdRails: thirdRails,
            cars: cars,
            oncomingExpress: oncomingExpress,
            signal: signal,
            expressState: .idle,
            expressSpeed: expressSpeed,
            carWrapGap: carGap,
            hasEnteredSection: false,
            nearMissObserved: false,
            railClackTimer: 0,
            grateCooldowns: Array(repeating: 0, count: steamGrates.count),
            expressWavesRemaining: extraWaves
        )
    }

    /// Returns runnable one-way L1 same-direction car roofs and L2 catwalk segments near `x`.
    /// Never returns the oncoming express as a floor or wall.
    public func oneWayDecks(nearX x: CGFloat) -> [CGRect] {
        let lower = x - Self.deckQueryPadding
        let upper = x + Self.deckQueryPadding
        var decks: [CGRect] = []
        decks.reserveCapacity(cars.count + catwalkRects.count)

        for car in cars where !car.isExpressOncoming {
            let rect = car.deckRect
            if rect.maxX >= lower && rect.minX <= upper {
                decks.append(rect)
            }
        }
        for rect in catwalkRects {
            if rect.maxX >= lower && rect.minX <= upper {
                decks.append(rect)
            }
        }
        return decks
    }

    /// Advances moving cars, express telegraph/motion, steam grates, and rail clack cadence.
    public mutating func advance(
        dt: TimeInterval,
        runnerHitbox: CGRect,
        runnerVelocityX: CGFloat,
        runnerOnFloor: Bool
    ) -> [SubwayEvent] {
        let clampedDt = max(0, dt)
        var events: [SubwayEvent] = []

        // Section entry event (emitted once).
        if !hasEnteredSection && runnerHitbox.maxX >= minX && runnerHitbox.minX <= maxX {
            hasEnteredSection = true
            events.append(.enteredSection(theme: theme))
        }

        // Advance same-direction cars and recycle smoothly within the section bounds.
        if clampedDt > 0 && !cars.isEmpty {
            let dtFloat = CGFloat(clampedDt)
            for i in cars.indices {
                cars[i].minX += cars[i].speedX * dtFloat
            }
            let wrapThreshold = maxX + 60
            for i in cars.indices where cars[i].minX > wrapThreshold {
                let earliestMinX = cars.map(\.minX).min() ?? minX
                cars[i].minX = min(minX - cars[i].width, earliestMinX - carWrapGap - cars[i].width)
            }
        }

        // Advance oncoming express state machine.
        let triggerMinX = minX + 120
        let triggerMaxX = minX + 420
        switch expressState {
        case .idle:
            if oncomingExpress != nil &&
                runnerHitbox.midX >= triggerMinX &&
                runnerHitbox.midX <= triggerMaxX {
                if expressWavesRemaining > 0, var express = oncomingExpress {
                    // Long theatres position wave 1 to roar past in the first half so wave 2 has room ahead.
                    let idealMinX = runnerHitbox.midX + expressSpeed * CGFloat(Self.expressWarningDuration) + 180
                    express.minX = min(express.minX, idealMinX)
                    oncomingExpress = express
                }
                expressState = .warning(remaining: Self.expressWarningDuration)
                signal.active = true
                signal.warningProgress = 0
                events.append(.expressWarningStarted(leadTime: Self.expressWarningDuration))
            }

        case .warning(let remaining):
            let nextRemaining = max(0, remaining - clampedDt)
            signal.active = true
            signal.warningProgress = CGFloat(
                min(1, max(0, 1 - nextRemaining / Self.expressWarningDuration))
            )
            if nextRemaining <= 0 {
                expressState = .running
            } else {
                expressState = .warning(remaining: nextRemaining)
            }

        case .running:
            if var express = oncomingExpress {
                express.minX -= expressSpeed * CGFloat(clampedDt)
                oncomingExpress = express

                let clearY = express.baseY + express.height - Self.expressClearanceTolerance
                let horizontallyOverlapping = runnerHitbox.maxX >= express.minX &&
                    runnerHitbox.minX <= express.maxX

                if runnerHitbox.minY < clearY && runnerHitbox.intersects(express.hazardRect) {
                    expressState = .hitResolved
                    signal.active = false
                    events.append(.expressHitBounce(suggestedLiftY: baseY + trainHeight + 16))
                } else {
                    if horizontallyOverlapping && runnerHitbox.minY >= clearY {
                        let clearanceAboveRoof = runnerHitbox.minY - (express.baseY + express.height)
                        if clearanceAboveRoof <= Self.nearMissVerticalThreshold {
                            nearMissObserved = true
                        }
                    }
                    if express.maxX < runnerHitbox.minX {
                        expressState = .passed
                        signal.active = false
                        events.append(.expressPassed(nearMiss: nearMissObserved))
                    }
                }
            }

        case .passed, .hitResolved:
            // Long theatres fire a thrilling 2nd oncoming express wave while plenty of track remains ahead.
            if expressWavesRemaining > 0, var express = oncomingExpress, (maxX - runnerHitbox.midX) >= 480 {
                expressWavesRemaining -= 1
                express.minX = min(maxX + 180, runnerHitbox.midX + expressSpeed * CGFloat(Self.expressWarningDuration) + 180)
                oncomingExpress = express
                nearMissObserved = false
                expressState = .warning(remaining: Self.expressWarningDuration)
                signal.active = true
                signal.warningProgress = 0
                events.append(.expressWarningStarted(leadTime: Self.expressWarningDuration))
            } else if var express = oncomingExpress {
                // Keep express rolling off-screen leftward without re-emitting pass/hit events.
                express.minX -= expressSpeed * CGFloat(clampedDt)
                oncomingExpress = express
            }
        }

        // Steam grate boosts on L0 (with per-grate cooldown).
        for index in steamGrates.indices {
            if grateCooldowns[index] > 0 {
                grateCooldowns[index] = max(0, grateCooldowns[index] - clampedDt)
            }
            let grate = steamGrates[index]
            let horizontalOverlap = runnerHitbox.maxX >= grate.minX && runnerHitbox.minX <= grate.maxX
            let verticalOnL0 = runnerHitbox.minY >= baseY - 4 && runnerHitbox.minY <= baseY + 12
            if horizontalOverlap && verticalOnL0 && grateCooldowns[index] <= 0 {
                grateCooldowns[index] = Self.grateCooldownDuration
                events.append(.steamGrateBoost(velocityY: grate.boostVelocityY))
            }
        }

        // Electrified third-rail contact on L0 (real hazard — jump over or ride L1/L2!).
        for rail in thirdRails {
            let horizontalOverlap = runnerHitbox.maxX > rail.minX + 4 && runnerHitbox.minX < rail.maxX - 4
            let touchingRail = runnerHitbox.minY >= baseY - 4 && runnerHitbox.minY <= baseY + 6
            if horizontalOverlap && touchingRail {
                events.append(.thirdRailShock)
                break
            }
        }

        // Rail clack cadence while grounded on a moving same-direction car.
        let onMovingCar = runnerOnFloor && cars.contains { car in
            !car.isExpressOncoming &&
                runnerHitbox.maxX >= car.minX &&
                runnerHitbox.minX <= car.maxX &&
                abs(runnerHitbox.minY - car.deckY) <= 6
        }
        if onMovingCar && (runnerVelocityX != 0 || clampedDt > 0) {
            railClackTimer += clampedDt
            while railClackTimer >= Self.railClackInterval {
                railClackTimer -= Self.railClackInterval
                events.append(.railClack)
            }
        } else {
            railClackTimer = 0
        }

        return events
    }

    /// Concise layout diagnostic summary for integration logging and debugging.
    public func layoutSummary() -> String {
        "SubwaySection(\(theme.rawValue), station: \"\(stationName)\", x: \(Int(minX))...\(Int(maxX)), cars: \(cars.count), grates: \(steamGrates.count), catwalks: \(catwalkRects.count), express: \(expressState))"
    }

    private static func themeSeedSalt(_ theme: SubwayTheme) -> UInt64 {
        switch theme {
        case .newYorkElevated: return 0x0000_0001_5EED_0001
        case .londonTube:      return 0x0000_0002_5EED_0002
        case .tokyoExpress:    return 0x0000_0003_5EED_0003
        case .bangkokBTS:      return 0x0000_0004_5EED_0004
        }
    }
}
