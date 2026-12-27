import CoreGraphics
import Foundation
import SpriteKit
import UIKit

/// Endless city set pieces. Daily generation never enters this path.
extension LevelBuilder {
    /// Next preplanned step, or nil when the ordinary generator should run.
    func takeCitySetPieceStep(previous: SequenceChunk, speed: CGFloat) -> CitySetPieceStep? {
        if let plan = citySetPiecePlan {
            guard citySetPieceStepIndex < plan.steps.count else {
                citySetPiecePlan = nil
                return nil
            }
            let step = plan.steps[citySetPieceStepIndex]
            citySetPieceStepIndex += 1
            // A boss reservation that moved after planning still wins.
            if step.originX >= nextBossWorldX {
                citySetPiecePlan = nil
                citySetPieceStepIndex = 0
                return nil
            }
            return step
        }

        guard citySetPieceCooldown == 0,
              longSplitRemaining == 0,
              previous.type == .roof,
              !previous.isTrafficOverpass,
              previous.citySetPiece == nil else { return nil }
        // An in-progress long gallery must finish. Ordinary split roofs may precede a set piece.
        if let route = previous.splitRoute, route.deck.width > 1_000 { return nil }

        let meters = max(0, Int((previous.frame.maxX / 10).rounded()))
        guard meters >= CitySetPiecePlanner.earliestMeters else { return nil }
        if endlessDirector?.needsTraffic(at: meters) == true { return nil }
        // Past the hard spacing, the next plain roof belongs to the tower. A new set piece would
        // spend it. London's escape is itself a tower, so it may still start.
        let sinceTower = lastCollapseMeters.map { meters - $0 }
        let towerOverdue = sinceTower.map { $0 >= TowerCollapseRules.spacingMaxMeters - 60 }
            ?? (meters >= TowerCollapseRules.firstByMeters - 120)
        // A set piece that runs into the boss leaves no plain roof for the next tower, and the
        // tower after the boss then lands past 800 m. Once the tower is due, hold the piece.
        let towerDue = sinceTower.map { $0 >= TowerCollapseRules.spacingDueMeters - 60 }
            ?? (meters >= TowerCollapseRules.firstDueMeters)

        // Try the chosen piece, then the rest of the catalog, so one bad entrance
        // (too low for a slope, say) does not stall the city's other pieces.
        var trialBag = citySetPieceBag
        guard let first = CitySetPiecePlanner.choose(
            city: modifiers.city, meters: meters, introduced: citySetPiecesIntroduced,
            recent: recentCitySetPieces, bag: &trialBag, rng: &citySetPieceRNG
        ) else { return nil }
        var candidates = [first]
        let catalog = CitySetPiecePlanner.catalog(for: modifiers.city)
            .filter { meters >= CitySetPiecePlanner.unlockMeters(for: $0) }
        // Before 1600 m, only eligible pieces the city has not shown yet may stand in.
        // A later repeat would hide the rest of the catalog behind the first piece that fits.
        let pending = catalog.filter { $0 != first && !citySetPiecesIntroduced.contains($0) }
        if meters < CitySetPiecePlanner.introductionEndMeters, !pending.isEmpty {
            candidates += pending
        } else {
            candidates += catalog.filter { $0 != first }
        }

        for kind in candidates {
            if towerOverdue, kind != .collapseEscape { continue }
            // Terrain theatres always enter from a calm, plain flat roof — never straight out of
            // a collapse, boss, split route, leg stamp, bomb, or traffic overpass.
            if kind.isTerrainTheatre {
                guard previous.collapseState == nil, previous.bossState == nil,
                      previous.splitRoute == nil, previous.legState == nil,
                      previous.bombState == nil, !previous.isTrafficOverpass else { continue }
            }
            var trial = citySetPieceRNG
            guard var plan = CitySetPiecePlanner.plan(
                kind: kind, entrance: previous.frame, speed: speed, city: modifiers.city, rng: &trial
            ) else { continue }
            let isUnintroducedTerrain = kind.isTerrainTheatre && !citySetPiecesIntroduced.contains(kind)
            if isUnintroducedTerrain {
                // Never shrink epic debut terrain theatres — cleanly defer the next boss if they overlap.
                if plan.endX + 240 >= nextBossWorldX {
                    nextBossWorldX = plan.endX + 240
                }
            } else {
                // Never cross the reserved boss, and never occupy a district that still needs traffic.
                guard plan.endX < nextBossWorldX else { continue }
                if towerDue, kind != .collapseEscape, plan.endX > nextBossWorldX - 2_400 { continue }
                if let last = lastCollapseMeters,
                   kind != .collapseEscape,
                   Int((nextBossWorldX / 10).rounded()) - last <= TowerCollapseRules.spacingMaxMeters,
                   plan.endX > nextBossWorldX - 2_200 { continue }
                guard !spanNeedsTraffic(from: previous.frame.maxX, to: plan.endX) else { continue }
                // A stretch occupies every roof until it ends. If the tower's hard spacing runs out
                // before the stretch does, the tower lands past the limit. London's escape is itself
                // a tower and is spaced by its own rule above.
                if kind != .collapseEscape {
                    let endMeters = Int((plan.endX / 10).rounded())
                    let towerLimit = lastCollapseMeters.map { $0 + TowerCollapseRules.spacingMaxMeters }
                        ?? TowerCollapseRules.firstByMeters
                    if endMeters > towerLimit - 170 { continue }
                }
            }
            // The jump onto a crossing leaves from an ordinary roof, never from a tower that gives way.
            if kind == .waterCrossing, previous.collapseState != nil { continue }
            // London's escape roof counts toward the tower spacing, so it waits when a tower just stood.
            if kind == .collapseEscape, let last = lastCollapseMeters,
               let falling = plan.steps.first(where: { $0.type == .collapse }) {
                let escapeMeters = max(0, Int((falling.originX / 10).rounded()))
                let gap = escapeMeters < TowerCollapseRules.middleMeters
                    ? TowerCollapseRules.spacingDueMeters : 280
                if escapeMeters - last < gap { continue }
            }

            // Corridor ceilings have to clear the entrance roof or the doorway clips the runner.
            if var hall = plan.steps.first, hall.role == .corridor {
                let clearance = previous.frame.maxY + (speed > 480 ? 9 : 7) * GameConfig.tileSize - hall.topY
                hall.hallHeight = max(hall.hallHeight, clearance)
                plan.steps[0] = hall
            }

            citySetPieceRNG = trial
            citySetPieceBag = trialBag
            citySetPiecePlan = plan
            citySetPieceStepIndex = 1
            if !citySetPiecesIntroduced.contains(kind) { citySetPiecesIntroduced.append(kind) }
            lastCitySetPiece = kind
            recentCitySetPieces.append(kind)
            if recentCitySetPieces.count > 4 { recentCitySetPieces.removeFirst() }
            return plan.steps[0]
        }
        return nil
    }

    /// Before the introduction ends, a city that has not shown two catalog pieces yet
    /// gets the next set piece ahead of the ordinary special cadence.
    func citySetPieceIntroductionOwes(previous: SequenceChunk) -> Bool {
        guard citySetPiecePlan == nil, citySetPieceCooldown == 0 else { return false }
        let meters = max(0, Int((previous.frame.maxX / 10).rounded()))
        guard meters >= CitySetPiecePlanner.earliestMeters,
              meters < CitySetPiecePlanner.introductionEndMeters else { return false }
        let eligible = CitySetPiecePlanner.catalog(for: modifiers.city)
            .filter { meters >= CitySetPiecePlanner.unlockMeters(for: $0) }
        let shown = eligible.filter { citySetPiecesIntroduced.contains($0) }
        return !eligible.isEmpty && shown.count < min(2, eligible.count)
    }

    /// True when the runner's body touches water. Standing on the boat stays above it.
    public func hitsWater(_ rect: CGRect) -> Bool {
        waterHit(rect) != nil
    }

    /// The water rectangle the body is touching, if any.
    public func waterHit(_ rect: CGRect) -> CGRect? {
        for chunk in chunks {
            if let water = chunk.waterRects.first(where: { $0.intersects(rect) }) {
                return water
            }
        }
        return nil
    }

    /// Downhill roofs slide on their own. Jumps are legal only inside the marked lip.
    public func downhillControl(playerX: CGFloat, grounded: Bool) -> (forceSlide: Bool, blockJump: Bool) {
        var onSlope = false
        var inMarkedLip = false
        for chunk in chunks where chunk.forcesDownhillSlide {
            let lip = chunk.takeoffEdge.x
            if playerX >= lip - CitySetPiecePlanner.markedTakeoffWidth && playerX <= lip + 10 {
                inMarkedLip = true
            }
            // The slope and the gap after its lip both refuse a fresh jump.
            // The lip itself stays open so the marked takeoff can launch.
            let nextMin = chunks.first(where: { $0.frame.minX >= chunk.frame.maxX - 1 && $0.index > chunk.index })?.frame.minX
                ?? (chunk.frame.maxX + 160)
            if playerX >= chunk.frame.minX - 2 && playerX < nextMin - 2 {
                onSlope = true
            }
        }
        guard onSlope else { return (false, false) }
        return (grounded, !inMarkedLip)
    }

    // MARK: - New Terrain Systems (Slopes, Swim Water, Subway Theatre)

    /// Continuous slope surfaces overlapping a horizontal window around `x`.
    public func slopeSurfaces(nearX x: CGFloat, padding: CGFloat = 240) -> [SlopeSurface] {
        let lower = x - padding
        let upper = x + padding
        var result: [SlopeSurface] = []
        for chunk in chunks {
            if let slope = chunk.slopeSurface, slope.maxX >= lower && slope.minX <= upper {
                result.append(slope)
            }
        }
        return result
    }

    /// Swimmable water volumes overlapping a horizontal window around `x`.
    public func swimWaters(nearX x: CGFloat, padding: CGFloat = 240) -> [SwimWaterVolume] {
        let lower = x - padding
        let upper = x + padding
        var result: [SwimWaterVolume] = []
        for chunk in chunks {
            if let water = chunk.swimWater, water.maxX >= lower && water.minX <= upper {
                result.append(water)
            }
        }
        return result
    }

    /// One-way L1 car roof and L2 catwalk decks from nearby subway sections.
    public func subwayDecks(nearX x: CGFloat) -> [CGRect] {
        var result: [CGRect] = []
        for chunk in chunks {
            guard let section = chunk.subwaySection else { continue }
            if section.maxX >= x - 280 && section.minX <= x + 280 {
                result.append(contentsOf: section.oneWayDecks(nearX: x))
            }
        }
        return result
    }

    /// Returns the active subway section containing `x` (with optional margin), if any.
    public func subwaySection(nearX x: CGFloat, margin: CGFloat = 120) -> SubwaySection? {
        for chunk in chunks {
            if let section = chunk.subwaySection,
               x >= section.minX - margin && x <= section.maxX + margin {
                return section
            }
        }
        return nil
    }

    /// Advances all live subway sections near the camera/runner and returns emitted events.
    public func updateSubways(
        dt: TimeInterval,
        runnerHitbox: CGRect,
        runnerVelocityX: CGFloat,
        runnerOnFloor: Bool
    ) -> [SubwayEvent] {
        var events: [SubwayEvent] = []
        for chunk in chunks {
            guard var section = chunk.subwaySection else { continue }
            // Advance once the runner is approaching or inside the section.
            guard runnerHitbox.maxX >= section.minX - 600 && runnerHitbox.minX <= section.maxX + 600 else {
                continue
            }
            let emitted = section.advance(
                dt: dt,
                runnerHitbox: runnerHitbox,
                runnerVelocityX: runnerVelocityX,
                runnerOnFloor: runnerOnFloor
            )
            chunk.subwaySection = section
            if !emitted.isEmpty {
                events.append(contentsOf: emitted)
            }
        }
        return events
    }

    /// Returns the active camera framing hint for the terrain segment under `playerX`.
    public func terrainCameraHint(playerX: CGFloat) -> TerrainCameraHint {
        for chunk in chunks {
            if let slope = chunk.slopeSurface, playerX >= slope.minX - 24 && playerX <= slope.maxX + 24 {
                if let hint = chunk.terrainCameraHint, hint != .none { return hint }
                let lo = min(slope.startY, slope.endY)
                let hi = max(slope.startY, slope.endY)
                return slope.deltaY < 0 ? .downhill(minY: lo, maxY: hi) : .uphill(minY: lo, maxY: hi)
            }
            if let water = chunk.swimWater, playerX >= water.minX - 24 && playerX <= water.maxX + 24 {
                return .swim(surfaceY: water.surfaceY, bedY: water.bedY)
            }
            if let section = chunk.subwaySection, playerX >= section.minX - 24 && playerX <= section.maxX + 24 {
                return .subway(baseY: section.baseY)
            }
        }
        return .none
    }

    /// Attaches L0 track platform, arched Tube ceiling (when applicable), L2 catwalks,
    /// moving car sprites, oncoming express sprite, station signage, steam grates, and signal light.
    func attachSubwayVisuals(
        section: SubwaySection,
        to chunk: SequenceChunk,
        rootNode: SKNode,
        seed: UInt64
    ) {
        let style: TerrainArtGenerator.SubwayCarStyle
        switch section.theme {
        case .newYorkElevated: style = .nyGraffiti
        case .londonTube: style = .londonTube
        case .tokyoExpress: style = .tokyoCommuter
        case .bangkokBTS: style = .bangkokBTS
        }

        let sectionWidth = max(1, section.maxX - section.minX)

        // L0 track/platform slab running down beneath the screen.
        let deckColor: UIColor
        switch section.theme {
        case .newYorkElevated: deckColor = UIColor(red: 0.22, green: 0.23, blue: 0.26, alpha: 1)
        case .londonTube:      deckColor = UIColor(red: 0.20, green: 0.19, blue: 0.18, alpha: 1)
        case .tokyoExpress:    deckColor = UIColor(red: 0.30, green: 0.32, blue: 0.36, alpha: 1)
        case .bangkokBTS:      deckColor = UIColor(red: 0.28, green: 0.30, blue: 0.30, alpha: 1)
        }
        let foundation = SKSpriteNode(color: deckColor, size: CGSize(width: sectionWidth + 24, height: 340))
        foundation.anchorPoint = CGPoint(x: 0, y: 1)
        foundation.position = CGPoint(x: section.minX - 12, y: section.baseY)
        foundation.zPosition = 1
        rootNode.addChild(foundation)

        // Concrete girder flange & riveted support piers tying the station into the city skyline.
        let girder = SKSpriteNode(color: UIColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1), size: CGSize(width: sectionWidth + 24, height: 12))
        girder.anchorPoint = CGPoint(x: 0, y: 1)
        girder.position = CGPoint(x: section.minX - 12, y: section.baseY - 8)
        girder.zPosition = 1.5
        rootNode.addChild(girder)

        var pierX = section.minX + 64
        while pierX < section.maxX - 32 {
            let pier = SKSpriteNode(color: UIColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.95), size: CGSize(width: 18, height: 320))
            pier.anchorPoint = CGPoint(x: 0.5, y: 1)
            pier.position = CGPoint(x: pierX, y: section.baseY - 18)
            pier.zPosition = 1.2
            rootNode.addChild(pier)
            pierX += 160
        }

        // Backlit station wall so L0/L1 read as a grounded transit deck rather than floating tracks.
        if section.theme != .londonTube {
            let backWall = SKSpriteNode(color: UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 0.62), size: CGSize(width: sectionWidth + 16, height: 96))
            backWall.anchorPoint = CGPoint(x: 0, y: 0)
            backWall.position = CGPoint(x: section.minX - 8, y: section.baseY)
            backWall.zPosition = 0.5
            rootNode.addChild(backWall)

            // NY gritty chaos: graffiti spray-paint tags, crowded commuter silhouettes, flickering tubes,
            // hanging caution cables, and arcing blue third-rail sparks!
            if section.theme == .newYorkElevated {
                let graffitiColors: [UIColor] = [
                    UIColor(red: 0.96, green: 0.24, blue: 0.36, alpha: 0.68),
                    UIColor(red: 0.18, green: 0.88, blue: 0.96, alpha: 0.68),
                    UIColor(red: 0.98, green: 0.80, blue: 0.18, alpha: 0.72),
                    UIColor(red: 0.62, green: 0.30, blue: 0.96, alpha: 0.65),
                    UIColor(red: 0.32, green: 0.92, blue: 0.42, alpha: 0.66),
                ]
                var tagX = section.minX + 70
                var tagIdx = 0
                while tagX < section.maxX - 90 {
                    let tw = CGFloat(34 + (tagIdx * 17) % 42)
                    let th = CGFloat(14 + (tagIdx * 11) % 18)
                    let tag = SKSpriteNode(color: graffitiColors[tagIdx % graffitiColors.count], size: CGSize(width: tw, height: th))
                    tag.anchorPoint = CGPoint(x: 0, y: 0)
                    tag.position = CGPoint(x: tagX, y: section.baseY + 22 + CGFloat((tagIdx * 7) % 24))
                    tag.zPosition = 0.62
                    rootNode.addChild(tag)
                    let slash = SKSpriteNode(color: UIColor(white: 0.96, alpha: 0.38), size: CGSize(width: tw * 0.72, height: 3))
                    slash.position = CGPoint(x: tw * 0.5, y: th * 0.55)
                    slash.zRotation = (tagIdx % 2 == 0) ? 0.12 : -0.10
                    tag.addChild(slash)
                    tagX += 115
                    tagIdx += 1
                }

                // Bustling dark commuter silhouettes crowded along the far platform edge.
                var crowdX = section.minX + 110
                var personIdx = 0
                while crowdX < section.maxX - 110 {
                    let cluster = (personIdx % 3) + 2
                    for c in 0..<cluster {
                        let px = crowdX + CGFloat(c * 14 + (c % 2) * 3)
                        let h = CGFloat(18 + ((personIdx + c) * 5) % 8)
                        let body = SKSpriteNode(color: UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.85), size: CGSize(width: 7, height: h))
                        body.anchorPoint = CGPoint(x: 0.5, y: 0)
                        body.position = CGPoint(x: px, y: section.baseY + 2)
                        body.zPosition = 0.78
                        rootNode.addChild(body)
                        let head = SKSpriteNode(color: UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.9), size: CGSize(width: 5, height: 5))
                        head.position = CGPoint(x: 0, y: h + 2.5)
                        body.addChild(head)
                    }
                    crowdX += 180
                    personIdx += 1
                }

                // Flickering overhead fluorescent tubes & hanging caution hazard stripes.
                var lampX = section.minX + 120
                var lampIdx = 0
                while lampX < section.maxX - 100 {
                    let tube = SKSpriteNode(color: UIColor(red: 1.0, green: 0.94, blue: 0.68, alpha: 0.9), size: CGSize(width: 34, height: 3))
                    tube.position = CGPoint(x: lampX, y: section.baseY + 92)
                    tube.zPosition = 1.7
                    rootNode.addChild(tube)
                    if lampIdx % 2 == 0 {
                        tube.run(.repeatForever(.sequence([
                            .wait(forDuration: 0.6 + Double(lampIdx % 4) * 0.25),
                            .fadeAlpha(to: 0.2, duration: 0.05),
                            .fadeAlpha(to: 0.95, duration: 0.06),
                            .fadeAlpha(to: 0.35, duration: 0.04),
                            .fadeAlpha(to: 0.92, duration: 0.08),
                        ])))
                    }
                    // Caution stripe bar hung right under the catwalk steelwork.
                    let hazard = SKSpriteNode(color: UIColor(red: 0.98, green: 0.76, blue: 0.12, alpha: 0.9), size: CGSize(width: 24, height: 4))
                    hazard.position = CGPoint(x: lampX, y: section.baseY + 86)
                    hazard.zPosition = 1.72
                    rootNode.addChild(hazard)
                    lampX += 210
                    lampIdx += 1
                }

                // Arcing electric blue third-rail sparks along L0 track.
                var sparkX = section.minX + 200
                var sparkIdx = 0
                while sparkX < section.maxX - 180 {
                    let spark = SKSpriteNode(color: UIColor(red: 0.45, green: 0.92, blue: 1.0, alpha: 0.0), size: CGSize(width: 10, height: 6))
                    spark.position = CGPoint(x: sparkX, y: section.baseY + 2)
                    spark.zPosition = 2.7
                    rootNode.addChild(spark)
                    spark.run(.repeatForever(.sequence([
                        .wait(forDuration: 0.8 + Double(sparkIdx % 3) * 0.45),
                        .fadeAlpha(to: 1.0, duration: 0.03),
                        .scale(to: 1.5, duration: 0.06),
                        .fadeAlpha(to: 0.0, duration: 0.08),
                        .scale(to: 1.0, duration: 0.01),
                    ])))
                    sparkX += 320
                    sparkIdx += 1
                }
            }
        }

        // Architectural entrance & exit portal archways overlapping the ramp seams for a seamless city transition.
        let accentBarColor: UIColor
        switch section.theme {
        case .newYorkElevated: accentBarColor = UIColor(red: 0.14, green: 0.54, blue: 0.30, alpha: 1) // classic MTA green
        case .londonTube:      accentBarColor = UIColor(red: 0.82, green: 0.18, blue: 0.18, alpha: 1) // Underground red
        case .tokyoExpress:    accentBarColor = UIColor(red: 0.16, green: 0.62, blue: 0.90, alpha: 1)
        case .bangkokBTS:      accentBarColor = UIColor(red: 0.20, green: 0.72, blue: 0.42, alpha: 1)
        }
        for portalX in [section.minX, section.maxX] {
            // Open steel gantry archway so the transition reads clearly without obscuring trains.
            for side: CGFloat in [-20, 20] {
                let leg = SKSpriteNode(color: UIColor(red: 0.15, green: 0.17, blue: 0.20, alpha: 1), size: CGSize(width: 8, height: 156))
                leg.anchorPoint = CGPoint(x: 0.5, y: 0)
                leg.position = CGPoint(x: portalX + side, y: section.baseY)
                leg.zPosition = 2.1
                rootNode.addChild(leg)
            }
            let beamCap = SKSpriteNode(color: UIColor(red: 0.10, green: 0.12, blue: 0.15, alpha: 1), size: CGSize(width: 58, height: 22))
            beamCap.anchorPoint = CGPoint(x: 0.5, y: 0)
            beamCap.position = CGPoint(x: portalX, y: section.baseY + 148)
            beamCap.zPosition = 3.8
            rootNode.addChild(beamCap)

            let stripe = SKSpriteNode(color: accentBarColor, size: CGSize(width: 54, height: 6))
            stripe.anchorPoint = CGPoint(x: 0.5, y: 0)
            stripe.position = CGPoint(x: portalX, y: section.baseY + 152)
            stripe.zPosition = 3.9
            rootNode.addChild(stripe)

            let apron = SKSpriteNode(color: UIColor(white: 0.46, alpha: 1), size: CGSize(width: 56, height: 10))
            apron.anchorPoint = CGPoint(x: 0.5, y: 1)
            apron.position = CGPoint(x: portalX, y: section.baseY + 2)
            apron.zPosition = 2.9
            rootNode.addChild(apron)
        }

        // Crisp steel rail cap line at L0.
        let railLine = SKSpriteNode(color: UIColor(white: 0.72, alpha: 0.9), size: CGSize(width: sectionWidth + 24, height: 3))
        railLine.anchorPoint = CGPoint(x: 0, y: 1)
        railLine.position = CGPoint(x: section.minX - 12, y: section.baseY)
        railLine.zPosition = 1.6
        rootNode.addChild(railLine)

        // Ties spaced evenly along the track.
        var tieX = section.minX + 12
        while tieX < section.maxX - 8 {
            let tie = SKSpriteNode(color: UIColor(red: 0.14, green: 0.11, blue: 0.09, alpha: 0.85), size: CGSize(width: 8, height: 5))
            tie.anchorPoint = CGPoint(x: 0, y: 1)
            tie.position = CGPoint(x: tieX, y: section.baseY - 3)
            tie.zPosition = 1.4
            rootNode.addChild(tie)
            tieX += 24
        }

        // Theme-specific backdrop / ceiling framing.
        if section.theme == .londonTube {
            let backdrop = SKSpriteNode(color: UIColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 0.82), size: CGSize(width: sectionWidth, height: 180))
            backdrop.anchorPoint = CGPoint(x: 0, y: 0)
            backdrop.position = CGPoint(x: section.minX, y: section.baseY)
            backdrop.zPosition = 0.4
            rootNode.addChild(backdrop)

            let archCap = SKSpriteNode(color: UIColor(red: 0.24, green: 0.22, blue: 0.20, alpha: 1), size: CGSize(width: sectionWidth, height: 14))
            archCap.anchorPoint = CGPoint(x: 0, y: 0)
            archCap.position = CGPoint(x: section.minX, y: section.baseY + 150)
            archCap.zPosition = 1.5
            rootNode.addChild(archCap)

            // Warm strip lights along the tunnel ceiling.
            var lx = section.minX + 90
            while lx < section.maxX - 80 {
                let lamp = SKSpriteNode(color: UIColor(red: 1.0, green: 0.90, blue: 0.58, alpha: 0.95), size: CGSize(width: 44, height: 4))
                lamp.position = CGPoint(x: lx, y: section.baseY + 148)
                lamp.zPosition = 1.7
                rootNode.addChild(lamp)
                lx += 180
            }
        }

        // L2 steel catwalks.
        for rect in section.catwalkRects {
            let beam = SKSpriteNode(color: UIColor(red: 0.34, green: 0.38, blue: 0.44, alpha: 1), size: CGSize(width: rect.width, height: 6))
            beam.anchorPoint = CGPoint(x: 0, y: 1)
            beam.position = CGPoint(x: rect.minX, y: rect.maxY)
            beam.zPosition = 2.4
            rootNode.addChild(beam)

            let topStrip = SKSpriteNode(color: UIColor(red: 0.86, green: 0.72, blue: 0.24, alpha: 0.95), size: CGSize(width: rect.width, height: 2))
            topStrip.anchorPoint = CGPoint(x: 0, y: 1)
            topStrip.position = CGPoint(x: rect.minX, y: rect.maxY)
            topStrip.zPosition = 2.5
            rootNode.addChild(topStrip)
        }

        // Station signage.
        let sign = TerrainArtGenerator.makeSubwayStationSign(text: section.stationName, style: style)
        sign.position = CGPoint(x: section.minX + 180, y: section.baseY + 112)
        sign.zPosition = 1.8
        rootNode.addChild(sign)

        // Live electrified third-rail hazards on L0 (jump over or ride L1/L2).
        for (railIndex, rail) in section.thirdRails.enumerated() {
            let railWidth = max(12, rail.maxX - rail.minX)
            let plate = SKSpriteNode(
                color: UIColor(red: 0.14, green: 0.14, blue: 0.16, alpha: 1),
                size: CGSize(width: railWidth, height: 6)
            )
            plate.anchorPoint = CGPoint(x: 0, y: 0)
            plate.position = CGPoint(x: rail.minX, y: rail.baseY - 1)
            plate.zPosition = 2.2
            rootNode.addChild(plate)

            let stripeCount = max(3, Int(railWidth / 10))
            let stripeW = railWidth / CGFloat(stripeCount)
            for s in 0..<stripeCount {
                let isYellow = s.isMultiple(of: 2)
                let stripe = SKSpriteNode(
                    color: isYellow
                        ? UIColor(red: 0.98, green: 0.80, blue: 0.12, alpha: 1)
                        : UIColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1),
                    size: CGSize(width: stripeW, height: 3)
                )
                stripe.anchorPoint = CGPoint(x: 0, y: 0)
                stripe.position = CGPoint(x: rail.minX + CGFloat(s) * stripeW, y: rail.baseY + 2)
                stripe.zPosition = 2.3
                rootNode.addChild(stripe)
            }

            let railGlow = SKSpriteNode(
                color: UIColor(red: 0.42, green: 0.90, blue: 1.0, alpha: 0.34),
                size: CGSize(width: railWidth + 4, height: 10)
            )
            railGlow.anchorPoint = CGPoint(x: 0, y: 0)
            railGlow.position = CGPoint(x: rail.minX - 2, y: rail.baseY)
            railGlow.zPosition = 2.35
            railGlow.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.58, duration: 0.16),
                SKAction.fadeAlpha(to: 0.16, duration: 0.22)
            ])))
            rootNode.addChild(railGlow)

            for sparkIdx in 0..<2 {
                let arc = SKSpriteNode(
                    color: UIColor(red: 0.78, green: 0.97, blue: 1.0, alpha: 0.95),
                    size: CGSize(width: 2, height: 9)
                )
                let frac = sparkIdx == 0 ? 0.28 : 0.72
                arc.position = CGPoint(x: rail.minX + railWidth * frac, y: rail.baseY + 8)
                arc.zRotation = sparkIdx == 0 ? 0.38 : -0.34
                arc.zPosition = 2.45
                arc.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.wait(forDuration: 0.08 * Double((railIndex + sparkIdx) % 3)),
                    SKAction.fadeAlpha(to: 1.0, duration: 0.05),
                    SKAction.fadeAlpha(to: 0.08, duration: 0.07),
                    SKAction.fadeAlpha(to: 0.92, duration: 0.04),
                    SKAction.fadeAlpha(to: 0.0, duration: 0.18)
                ])))
                rootNode.addChild(arc)
            }
        }

        // Steam grates on L0.
        for grate in section.steamGrates {
            let grateNode = TerrainArtGenerator.makeSteamGrateNode(width: grate.maxX - grate.minX)
            grateNode.position = CGPoint(x: grate.minX, y: grate.baseY)
            grateNode.zPosition = 2.0
            rootNode.addChild(grateNode)
        }

        // Trackside warning signal light.
        let signalNode = TerrainArtGenerator.makeSignalLightNode(name: "subway.signal")
        signalNode.position = CGPoint(x: section.signal.x, y: section.signal.baseY)
        signalNode.zPosition = 2.8
        rootNode.addChild(signalNode)
        chunk.subwaySignalNode = signalNode

        // Same-direction runnable L1 graffiti/commuter cars.
        var carNodes: [Int: SKNode] = [:]
        for car in section.cars {
            let node = TerrainArtGenerator.makeSubwayTrainCar(
                width: car.width,
                height: car.height,
                style: style,
                seed: seed &+ UInt64(car.id) &* 31
            )
            node.position = CGPoint(x: car.minX, y: car.baseY)
            node.zPosition = 2.6
            rootNode.addChild(node)
            carNodes[car.id] = node
        }
        chunk.subwayCarNodes = carNodes

        // Oncoming express train hazard sprite.
        if let express = section.oncomingExpress {
            let expressNode = TerrainArtGenerator.makeSubwayTrainCar(
                width: express.width,
                height: express.height,
                style: .nyExpress,
                seed: seed ^ 0xE798_E550
            )
            expressNode.position = CGPoint(x: express.minX, y: express.baseY)
            expressNode.zPosition = 3.2
            // Dramatic angled headlight cone sweeping ahead of the oncoming express!
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: 0, y: express.height * 0.55))
            beamPath.addLine(to: CGPoint(x: -140, y: express.height + 16))
            beamPath.addLine(to: CGPoint(x: -140, y: -4))
            beamPath.addLine(to: CGPoint(x: 0, y: express.height * 0.25))
            beamPath.closeSubpath()
            let beam = SKShapeNode(path: beamPath)
            beam.fillColor = UIColor(red: 1.0, green: 0.90, blue: 0.42, alpha: 0.30)
            beam.strokeColor = .clear
            beam.zPosition = -0.2
            expressNode.addChild(beam)
            rootNode.addChild(expressNode)
            chunk.subwayExpressNode = expressNode
        }
    }

    /// Synchronizes moving subway car sprites, oncoming express, and flashing warning signal.
    public func syncSubwayVisuals(time: TimeInterval) {
        for chunk in chunks {
            guard let section = chunk.subwaySection else { continue }
            for car in section.cars {
                if let node = chunk.subwayCarNodes[car.id] {
                    node.position = CGPoint(x: car.minX, y: car.baseY)
                }
            }
            if let express = section.oncomingExpress, let expressNode = chunk.subwayExpressNode {
                expressNode.position = CGPoint(x: express.minX, y: express.baseY)
            }
            if let signalNode = chunk.subwaySignalNode {
                let isWarning: Bool
                if case .warning = section.expressState { isWarning = true } else { isWarning = false }
                let flashOn = isWarning && (Int(time * 10) % 2 == 0)
                if let yellow = signalNode.childNode(withName: "subway.signal.yellow") {
                    yellow.alpha = flashOn ? 1.0 : (isWarning ? 0.35 : 0.18)
                }
            }
        }
    }

    private func spanNeedsTraffic(from startX: CGFloat, to endX: CGFloat) -> Bool {
        let startMeters = max(0, Int((startX / 10).rounded()))
        let endMeters = max(startMeters, Int((endX / 10).rounded()))
        var meters = startMeters
        while meters <= endMeters {
            if endlessDirector?.needsTraffic(at: meters) == true { return true }
            meters += CityDistrictCatalog.metersPerDistrict
        }
        // Also sample the district that contains the end, in case the stride skipped it.
        return endlessDirector?.needsTraffic(at: endMeters) == true
    }

    /// One occasional iconic character on a plain roof, or on a city set piece roof once the gap calls for it.
    /// Daily runs never call this. Nothing appears until the first boss is behind the runner.
    /// Spacing is counted in meters: a character waits `minimumSpacingMeters` after the last one,
    /// which reads as roughly one character every 600 to 900 m. A set piece exit roof also qualifies,
    /// and once the spacing has passed a later landing of the stretch does too, so set pieces,
    /// long galleries and the boss cannot line up and hide the cast.
    func placeCityCastIfNeeded(on chunk: SequenceChunk, width: CGFloat, topY: CGFloat, originX: CGFloat) {
        // The first boss roof starts at 1600 m. Stay clear until that encounter is behind the runner.
        guard originX >= CGFloat(CityCastRules.leadIntroductionMeters) * 10 else { return }
        if let lastBoss = chunks.last(where: { $0.bossState != nil }), originX < lastBoss.frame.maxX { return }
        // Before the lead, the gap counts from its introduction meter; afterwards from the last figure.
        let sinceX = lastCityCastX ?? CGFloat(CityCastRules.leadIntroductionMeters) * 10
        let sinceMeters = (originX - sinceX) / 10
        // The stretch's first chunk is the landing the runner has just committed to, so it stays clear.
        // Later roofs of the stretch are ordinary landings; boats, water and falling roofs are not.
        // Once the spacing has passed, those later roofs qualify too, so a stretch that runs into a
        // gallery and a boss cannot hide the cast for most of a kilometer.
        let firstSetPieceChunk = chunk.citySetPiece != nil && chunks.last?.citySetPiece != chunk.citySetPiece
        // Boats, water and falling roofs never qualify, including a water crossing's exit roof.
        let setPieceRoofOK = chunk.citySetPiece == nil
            || ((chunk.isSetPieceExit || (sinceMeters >= CGFloat(CityCastRules.minimumSpacingMeters) && !firstSetPieceChunk))
                && !chunk.isSetPieceBoat && chunk.waterRects.isEmpty && chunk.collapseState == nil)
        guard chunk.type == .roof,
              setPieceRoofOK,
              chunk.bossState == nil,
              !chunk.isTrafficOverpass,
              chunk.splitRoute == nil,
              longSplitRemaining == 0,
              !chunk.forcesDownhillSlide,
              width >= 240,
              chunk.frame.maxX + CityCastRules.bossApproachClearance < nextBossWorldX else { return }
        let meters = max(0, Int((originX / 10).rounded()))
        guard meters >= CityCastRules.leadIntroductionMeters else { return }
        // A relax roof stays empty. The character is a decision, not relief.
        if activeEndlessPlan?.phase == .relax { return }
        // Keep ordinary combination roofs intact; only place a cast figure where its hazard
        // fits clear of existing obstacles and roof edges.
        guard let character = CityCast.select(
            city: modifiers.city, distanceMeters: meters, previous: lastCityCast, seed: currentSeed &+ UInt64(chunk.index)
        ) else { return }
        // Before the second character's meter the lead is the only choice. Once the lead has been
        // met, wait for that meter rather than show the lead twice in a row.
        if character == lastCityCast,
           CityCast.available(in: modifiers.city, atMeters: meters).count < CityCastRules.charactersPerCity {
            return
        }

        // Stand clear of any obstacle the roof already carries. Prefer the right lip and scan
        // left so shorter or multi-obstacle roofs still find a genuinely safe spot.
        let clearance = chunk.citySetPiece == nil ? CityCastRules.obstacleClearance : CityCastRules.setPieceObstacleClearance
        var spots: [CGFloat] = []
        var candidate = originX + width - CityCastRules.takeoffClearance
        while candidate >= originX + 120 {
            spots.append(candidate)
            candidate -= 16
        }
        let characterX = spots.first { x in
            // The figure, not the roof edge, keeps the spacing, so a wide roof cannot bunch two characters.
            if lastCityCastX != nil, (x - sinceX) / 10 < CGFloat(CityCastRules.minimumSpacingMeters) { return false }
            let hazard = CityCastEncounter.hazardRect(dodge: character.dodge, roofY: topY, characterX: x)
            guard hazard.minX >= originX + CityCastRules.landingClearance,
                  hazard.maxX <= originX + width - CityCastRules.takeoffClearance else { return false }
            return chunk.obstacles.allSatisfy { $0.rect.maxX < hazard.minX - clearance || $0.rect.minX > hazard.maxX + clearance }
        }
        guard let characterX else { return }
        let built = CityCastVisuals.build(
            character: character, roofY: topY, characterX: characterX,
            seed: currentSeed &+ UInt64(chunk.index)
        )
        chunk.rootNode.addChild(built.figure)
        chunk.rootNode.addChild(built.threat)
        chunk.cityCast = CityCastEncounter(
            character: character,
            figure: built.figure,
            threat: built.threat,
            hazardRect: built.hazard,
            telegraphSeconds: character.attack.telegraphSeconds
        )
        lastCityCast = character
        lastCityCastX = characterX
    }

    func advanceCityCast(
        _ cast: inout CityCastEncounter,
        playerRect: CGRect,
        playerX: CGFloat,
        sliding: Bool,
        grounded: Bool,
        dt: TimeInterval,
        events: inout [LevelEvent]
    ) {
        switch cast.phase {
        case .waiting:
            // Start the warning only once the figure is on the approach, same idea as the boss.
            if playerX > cast.figure.position.x - 320 {
                cast.phase = .telegraphing
                cast.timer = 0
                events.append(.cityCastTelegraph)
            }
        case .telegraphing:
            cast.timer += dt
            if cast.timer + 1e-9 >= cast.telegraphSeconds {
                cast.phase = .striking
                CityCastVisuals.showAttack(on: &cast, seed: currentSeed)
                events.append(.cityCastAttack)
            }
        case .striking:
            if cast.hits(runner: playerRect, sliding: sliding, grounded: grounded) {
                cast.phase = .resolved
                events.append(.cityCastHit)
            } else if playerX > cast.figure.position.x + 24 {
                cast.cleared = true
                cast.phase = .resolved
                // The spent strike stays drawn behind the runner until the chunk is recycled.
                events.append(.cityCastDodged)
            }
        case .resolved:
            break
        }
    }
}
