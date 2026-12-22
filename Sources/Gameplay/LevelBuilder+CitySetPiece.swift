import CoreGraphics
import Foundation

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

        // Try the chosen piece, then the rest of the catalog, so one bad entrance
        // (too low for a slope, say) does not stall the city's other pieces.
        guard let first = CitySetPiecePlanner.choose(
            city: modifiers.city, meters: meters, introduced: citySetPiecesIntroduced,
            last: lastCitySetPiece, rng: &citySetPieceRNG
        ) else { return nil }
        var candidates = [first]
        let catalog = CitySetPiecePlanner.catalog(for: modifiers.city)
        // Before 1600 m, only pieces the city has not shown yet may stand in.
        // A later repeat would hide the rest of the catalog behind the first piece that fits.
        let pending = catalog.filter { $0 != first && !citySetPiecesIntroduced.contains($0) }
        if meters < CitySetPiecePlanner.introductionEndMeters, !pending.isEmpty {
            candidates += pending
        } else {
            candidates += catalog.filter { $0 != first }
        }

        for kind in candidates {
            var trial = citySetPieceRNG
            guard var plan = CitySetPiecePlanner.plan(
                kind: kind, entrance: previous.frame, speed: speed, city: modifiers.city, rng: &trial
            ) else { continue }
            // Never cross the reserved boss, and never occupy a district that still needs traffic.
            guard plan.endX < nextBossWorldX else { continue }
            guard !spanNeedsTraffic(from: previous.frame.maxX, to: plan.endX) else { continue }

            // Corridor ceilings have to clear the entrance roof or the doorway clips the runner.
            if var hall = plan.steps.first, hall.role == .corridor {
                let clearance = previous.frame.maxY + (speed > 480 ? 9 : 7) * GameConfig.tileSize - hall.topY
                hall.hallHeight = max(hall.hallHeight, clearance)
                plan.steps[0] = hall
            }

            citySetPieceRNG = trial
            citySetPiecePlan = plan
            citySetPieceStepIndex = 1
            if !citySetPiecesIntroduced.contains(kind) { citySetPiecesIntroduced.append(kind) }
            lastCitySetPiece = kind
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
        let shown = CitySetPiecePlanner.catalog(for: modifiers.city).filter { citySetPiecesIntroduced.contains($0) }
        return shown.count < 2
    }

    /// True when the runner's body touches water. Standing on the boat stays above it.
    public func hitsWater(_ rect: CGRect) -> Bool {
        for chunk in chunks {
            for water in chunk.waterRects where water.intersects(rect) {
                return true
            }
        }
        return false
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

    /// One iconic character on a plain roof. Daily runs never call this.
    func placeCityCastIfNeeded(on chunk: SequenceChunk, width: CGFloat, topY: CGFloat, originX: CGFloat) {
        if cityCastCooldown > 0 {
            cityCastCooldown -= 1
            return
        }
        guard chunk.type == .roof,
              chunk.citySetPiece == nil,
              chunk.bossState == nil,
              !chunk.isTrafficOverpass,
              chunk.splitRoute == nil,
              longSplitRemaining == 0,
              width >= 240,
              chunk.frame.maxX < nextBossWorldX else { return }
        let meters = max(0, Int((originX / 10).rounded()))
        guard meters >= CityCastRules.leadIntroductionMeters else { return }
        // A relax roof stays empty. The character is a decision, not relief.
        if activeEndlessPlan?.phase == .relax { return }
        // Keep ordinary combination roofs intact; only place a cast figure where its hazard
        // fits clear of existing obstacles and roof edges.
        guard let character = CityCast.select(
            city: modifiers.city, distanceMeters: meters, previous: lastCityCast, seed: currentSeed &+ UInt64(chunk.index)
        ) else { return }

        // Stand clear of any obstacle the roof already carries. Prefer the right lip and scan
        // left so shorter or multi-obstacle roofs still find a genuinely safe spot.
        var spots: [CGFloat] = []
        var candidate = originX + width - 16
        while candidate >= originX + 120 {
            spots.append(candidate)
            candidate -= 16
        }
        guard let characterX = spots.first(where: { x in
            let hazard = CityCastEncounter.hazardRect(dodge: character.dodge, roofY: topY, characterX: x)
            guard hazard.minX >= originX + 48, hazard.maxX <= originX + width - 16 else { return false }
            return chunk.obstacles.allSatisfy { $0.rect.maxX < hazard.minX - 24 || $0.rect.minX > hazard.maxX + 24 }
        }) else { return }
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
        // Leave room for the next split and the ordinary roofs around it.
        cityCastCooldown = 8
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
                cast.threat.isHidden = true
                events.append(.cityCastDodged)
            }
        case .resolved:
            break
        }
    }
}
