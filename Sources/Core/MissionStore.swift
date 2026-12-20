import Foundation
import Observation

// MARK: - Mission Types

public enum MissionKind: String, Codable, CaseIterable, Sendable {
    case perfectJumpsInRun
    case slidesUnderOverhead
    case dashSmashes
    case cumulativeDistance
    case rainCombo
    case singleRunDistance

    public var defaultTarget: Int {
        switch self {
        case .perfectJumpsInRun:
            return 3
        case .slidesUnderOverhead:
            return 4
        case .dashSmashes:
            return 2
        case .cumulativeDistance:
            return 1500
        case .rainCombo:
            return 5
        case .singleRunDistance:
            return 400
        }
    }

    public var defaultXPReward: Int {
        switch self {
        case .perfectJumpsInRun:
            return 35
        case .slidesUnderOverhead:
            return 40
        case .dashSmashes:
            return 45
        case .cumulativeDistance:
            return 60
        case .rainCombo:
            return 50
        case .singleRunDistance:
            return 40
        }
    }

    public var defaultTitle: String {
        switch self {
        case .perfectJumpsInRun:
            return "单局完成 3 次卡点边缘起跳"
        case .slidesUnderOverhead:
            return "单局滑过 4 个灯管障碍"
        case .dashSmashes:
            return "冲刺撞飞 2 张办公桌"
        case .cumulativeDistance:
            return "累计逃离 1500m"
        case .rainCombo:
            return "台风通勤达成 ×5 连击"
        case .singleRunDistance:
            return "单局逃出 400m"
        }
    }

    public var defaultShortTitle: String {
        switch self {
        case .perfectJumpsInRun:
            return "卡点边缘起跳 ×3"
        case .slidesUnderOverhead:
            return "滑过灯管障碍 ×4"
        case .dashSmashes:
            return "冲刺撞飞办公桌 ×2"
        case .cumulativeDistance:
            return "累计逃离 1500m"
        case .rainCombo:
            return "台风通勤 ×5 连击"
        case .singleRunDistance:
            return "单局逃出 400m"
        }
    }

    fileprivate var resetsPerRun: Bool {
        switch self {
        case .perfectJumpsInRun, .slidesUnderOverhead, .rainCombo, .singleRunDistance:
            return true
        case .dashSmashes, .cumulativeDistance:
            return false
        }
    }
}

public struct MissionProgress: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: MissionKind
    public let title: String
    public let shortTitle: String
    public let target: Int
    public var current: Int
    public let xpReward: Int

    public var isCompleted: Bool {
        current >= target
    }

    public var progressFraction: Double {
        min(max(Double(current) / Double(max(1, target)), 0), 1)
    }

    public init(
        id: String,
        kind: MissionKind,
        title: String,
        shortTitle: String,
        target: Int,
        current: Int = 0,
        xpReward: Int
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.shortTitle = shortTitle
        self.target = max(1, target)
        self.current = min(max(current, 0), max(1, target))
        self.xpReward = max(0, xpReward)
    }
}

// MARK: - Observable Mission Store

@MainActor
@Observable
public final class MissionStore {
    public static let storageKey = "verge.missions.v1"
    public static let activeMissionCount = 3
    public static let xpPerLevel = 100

    private static let initialRotationOrder: [MissionKind] = [
        .perfectJumpsInRun,
        .slidesUnderOverhead,
        .cumulativeDistance,
        .dashSmashes,
        .rainCombo,
        .singleRunDistance
    ]

    private struct PersistedState: Codable {
        var activeMissions: [MissionProgress]
        var awardedMissionIDs: [String]
        var totalXP: Int
        var totalCompletedMissions: Int
        var totalDistanceMeters: Int
        var nextMissionSequence: Int
        var nextKindIndex: Int
    }

    // MARK: - Published Progression State

    public private(set) var activeMissions: [MissionProgress] = []
    public private(set) var pendingToasts: [String] = []
    public private(set) var totalXP: Int = 0
    public private(set) var totalCompletedMissions: Int = 0
    public private(set) var totalDistanceMeters: Int = 0

    public var level: Int {
        1 + totalXP / Self.xpPerLevel
    }

    public var levelProgressFraction: Double {
        Double(totalXP % Self.xpPerLevel) / Double(Self.xpPerLevel)
    }

    // MARK: - Persistence & Internal Tracking

    private let defaults: UserDefaults
    private var awardedMissionIDs: Set<String> = []
    private var nextMissionSequence: Int = 1
    private var nextKindIndex: Int = 0

    // Per-run counters
    private var runPerfectJumps: Int = 0
    private var runSlides: Int = 0
    private var runDistanceMeters: Int = 0
    private var appliedCumulativeRunDistance: Int = 0
    private var runMaxCombo: Int = 0
    private var runRainMaxCombo: Int = 0

    // MARK: - Init

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if !loadState() {
            seedDefaultMissions()
            saveState()
        } else {
            let rotated = rotateCompletedMissions()
            let filled = ensureActiveSlotCount()
            if rotated || filled {
                saveState()
            }
        }
    }

    // MARK: - Run Lifecycle & Recording API

    /// Resets per-run counters and ensures 3 active missions are ready for a new run.
    public func startNewRun() {
        resetRunCounters()
        var didChange = rotateCompletedMissions()
        didChange = ensureActiveSlotCount() || didChange

        for index in activeMissions.indices {
            if activeMissions[index].kind.resetsPerRun,
               !activeMissions[index].isCompleted,
               activeMissions[index].current != 0 {
                activeMissions[index].current = 0
                didChange = true
            }
        }

        if didChange {
            saveState()
        }
    }

    public func recordPerfectJump(count: Int = 1) {
        guard count > 0 else { return }
        runPerfectJumps += count
        if setProgress(for: .perfectJumpsInRun, value: runPerfectJumps) {
            saveState()
        }
    }

    public func recordOverheadSlide(count: Int = 1) {
        guard count > 0 else { return }
        runSlides += count
        if setProgress(for: .slidesUnderOverhead, value: runSlides) {
            saveState()
        }
    }

    public func recordDashSmash(count: Int = 1) {
        guard count > 0 else { return }
        if incrementProgress(for: .dashSmashes, by: count) {
            saveState()
        }
    }

    public func recordRunUpdate(distanceMeters: Int, combo: Int, theme: GameTheme, persist: Bool = true) {
        let safeDistance = max(0, distanceMeters)
        let safeCombo = max(0, combo)
        var didChange = false
        var completedAny = false

        if safeDistance > runDistanceMeters {
            runDistanceMeters = safeDistance
            let prevSingleCompleted = activeMissions.contains { $0.kind == .singleRunDistance && $0.isCompleted }
            let prevCumCompleted = activeMissions.contains { $0.kind == .cumulativeDistance && $0.isCompleted }
            didChange = setProgress(for: .singleRunDistance, value: runDistanceMeters) || didChange

            let cumulativeDelta = runDistanceMeters - appliedCumulativeRunDistance
            if cumulativeDelta > 0 {
                appliedCumulativeRunDistance = runDistanceMeters
                didChange = incrementProgress(for: .cumulativeDistance, by: cumulativeDelta) || didChange
            }
            let nowSingleCompleted = activeMissions.contains { $0.kind == .singleRunDistance && $0.isCompleted }
            let nowCumCompleted = activeMissions.contains { $0.kind == .cumulativeDistance && $0.isCompleted }
            completedAny = (!prevSingleCompleted && nowSingleCompleted) || (!prevCumCompleted && nowCumCompleted)
        }

        if safeCombo > runMaxCombo {
            runMaxCombo = safeCombo
        }

        if theme == .rain, safeCombo > runRainMaxCombo {
            runRainMaxCombo = safeCombo
            let prevRainCompleted = activeMissions.contains { $0.kind == .rainCombo && $0.isCompleted }
            didChange = setProgress(for: .rainCombo, value: runRainMaxCombo) || didChange
            let nowRainCompleted = activeMissions.contains { $0.kind == .rainCombo && $0.isCompleted }
            completedAny = completedAny || (!prevRainCompleted && nowRainCompleted)
        }

        if didChange && (persist || completedAny) {
            saveState()
        }
    }

    /// Commits run totals, updates matching missions, rotates completed slots into fresh missions,
    /// and resets per-run counters.
    ///
    /// Note: `dashes` is accepted for `RunStats` parity; obstacle smash progress is tracked
    /// authoritatively via `recordDashSmash(count:)` so uncollided dashes do not falsely complete
    /// `dashSmashes` missions.
    public func finishRun(
        distanceMeters: Int,
        maxCombo: Int,
        perfectJumps: Int,
        slides: Int,
        dashes: Int,
        theme: GameTheme
    ) {
        let safeDistance = max(0, distanceMeters)
        let safeMaxCombo = max(0, maxCombo)
        let safePerfectJumps = max(0, perfectJumps)
        let safeSlides = max(0, slides)
        _ = dashes

        let finalDistance = max(runDistanceMeters, safeDistance)
        let finalPerfectJumps = max(runPerfectJumps, safePerfectJumps)
        let finalSlides = max(runSlides, safeSlides)
        let finalCombo = max(runMaxCombo, safeMaxCombo)

        totalDistanceMeters += finalDistance

        let remainingDistanceDelta = max(0, finalDistance - appliedCumulativeRunDistance)
        if remainingDistanceDelta > 0 {
            appliedCumulativeRunDistance = finalDistance
            _ = incrementProgress(for: .cumulativeDistance, by: remainingDistanceDelta)
        }

        _ = setProgress(for: .singleRunDistance, value: finalDistance)
        _ = setProgress(for: .perfectJumpsInRun, value: finalPerfectJumps)
        _ = setProgress(for: .slidesUnderOverhead, value: finalSlides)

        if theme == .rain {
            let finalRainCombo = max(runRainMaxCombo, finalCombo)
            _ = setProgress(for: .rainCombo, value: finalRainCombo)
        }

        // Rotate completed slots into fresh missions and clear uncompleted per-run progress.
        _ = rotateCompletedMissions()
        _ = ensureActiveSlotCount()
        for index in activeMissions.indices where activeMissions[index].kind.resetsPerRun {
            activeMissions[index].current = 0
        }

        resetRunCounters()
        saveState()
    }

    public func popNextToast() -> String? {
        guard !pendingToasts.isEmpty else { return nil }
        return pendingToasts.removeFirst()
    }

    /// Clears persisted mission and progression data and seeds 3 fresh active missions.
    public func resetAll() {
        defaults.removeObject(forKey: Self.storageKey)
        activeMissions = []
        pendingToasts = []
        awardedMissionIDs = []
        totalXP = 0
        totalCompletedMissions = 0
        totalDistanceMeters = 0
        nextMissionSequence = 1
        nextKindIndex = 0
        resetRunCounters()
        seedDefaultMissions()
        saveState()
    }

    // MARK: - Internal Helpers

    private func resetRunCounters() {
        runPerfectJumps = 0
        runSlides = 0
        runDistanceMeters = 0
        appliedCumulativeRunDistance = 0
        runMaxCombo = 0
        runRainMaxCombo = 0
    }

    @discardableResult
    private func setProgress(for kind: MissionKind, value: Int) -> Bool {
        var didChange = false
        for index in activeMissions.indices where activeMissions[index].kind == kind {
            guard !activeMissions[index].isCompleted else { continue }
            let clamped = min(max(value, 0), activeMissions[index].target)
            if clamped > activeMissions[index].current {
                activeMissions[index].current = clamped
                didChange = true
                handleCompletionIfNeeded(at: index)
            }
        }
        return didChange
    }

    @discardableResult
    private func incrementProgress(for kind: MissionKind, by delta: Int) -> Bool {
        guard delta > 0 else { return false }
        var didChange = false
        for index in activeMissions.indices where activeMissions[index].kind == kind {
            guard !activeMissions[index].isCompleted else { continue }
            let nextValue = min(activeMissions[index].current + delta, activeMissions[index].target)
            if nextValue != activeMissions[index].current {
                activeMissions[index].current = nextValue
                didChange = true
                handleCompletionIfNeeded(at: index)
            }
        }
        return didChange
    }

    private func handleCompletionIfNeeded(at index: Int) {
        let mission = activeMissions[index]
        guard mission.isCompleted, !awardedMissionIDs.contains(mission.id) else {
            return
        }

        let previousLevel = level
        awardedMissionIDs.insert(mission.id)
        totalXP += mission.xpReward
        totalCompletedMissions += 1
        pendingToasts.append("任务完成：\(mission.shortTitle) +\(mission.xpReward) XP")

        let newLevel = level
        if newLevel > previousLevel {
            pendingToasts.append("等级提升！Lv.\(newLevel)")
        }
    }

    @discardableResult
    private func rotateCompletedMissions() -> Bool {
        var didRotate = false
        for index in activeMissions.indices where activeMissions[index].isCompleted {
            let oldID = activeMissions[index].id
            var excludedKinds = Set(
                activeMissions.enumerated()
                    .filter { $0.offset != index && !$0.element.isCompleted }
                    .map(\.element.kind)
            )
            excludedKinds.insert(activeMissions[index].kind)
            let replacement = makeNextMission(excluding: excludedKinds)
            activeMissions[index] = replacement
            awardedMissionIDs.remove(oldID)
            didRotate = true
        }
        return didRotate
    }

    @discardableResult
    private func ensureActiveSlotCount() -> Bool {
        var didChange = false
        if activeMissions.count > Self.activeMissionCount {
            activeMissions = Array(activeMissions.prefix(Self.activeMissionCount))
            let activeIDs = Set(activeMissions.map(\.id))
            awardedMissionIDs = awardedMissionIDs.intersection(activeIDs)
            didChange = true
        }
        while activeMissions.count < Self.activeMissionCount {
            let existingKinds = Set(activeMissions.map(\.kind))
            activeMissions.append(makeNextMission(excluding: existingKinds))
            didChange = true
        }
        return didChange
    }

    private func seedDefaultMissions() {
        activeMissions = []
        awardedMissionIDs = []
        nextKindIndex = 0
        for _ in 0..<Self.activeMissionCount {
            let existingKinds = Set(activeMissions.map(\.kind))
            activeMissions.append(makeNextMission(excluding: existingKinds))
        }
    }

    private func makeNextMission(excluding excludedKinds: Set<MissionKind>) -> MissionProgress {
        let order = Self.initialRotationOrder
        var chosenKind = order[nextKindIndex % order.count]

        for offset in 0..<order.count {
            let candidateIndex = (nextKindIndex + offset) % order.count
            let candidate = order[candidateIndex]
            if !excludedKinds.contains(candidate) {
                chosenKind = candidate
                nextKindIndex = (candidateIndex + 1) % order.count
                break
            }
        }

        let id = "\(chosenKind.rawValue)-\(nextMissionSequence)"
        nextMissionSequence += 1

        return MissionProgress(
            id: id,
            kind: chosenKind,
            title: chosenKind.defaultTitle,
            shortTitle: chosenKind.defaultShortTitle,
            target: chosenKind.defaultTarget,
            current: 0,
            xpReward: chosenKind.defaultXPReward
        )
    }

    // MARK: - UserDefaults Persistence

    private func loadState() -> Bool {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return false
        }
        do {
            let decoded = try JSONDecoder().decode(PersistedState.self, from: data)
            activeMissions = decoded.activeMissions.map { mission in
                MissionProgress(
                    id: mission.id,
                    kind: mission.kind,
                    title: mission.kind.defaultTitle,
                    shortTitle: mission.kind.defaultShortTitle,
                    target: mission.target,
                    current: mission.current,
                    xpReward: mission.xpReward
                )
            }
            awardedMissionIDs = Set(decoded.awardedMissionIDs)
            totalXP = max(0, decoded.totalXP)
            totalCompletedMissions = max(0, decoded.totalCompletedMissions)
            totalDistanceMeters = max(0, decoded.totalDistanceMeters)
            nextMissionSequence = max(1, decoded.nextMissionSequence)
            nextKindIndex = max(0, decoded.nextKindIndex) % Self.initialRotationOrder.count
            return true
        } catch {
            return false
        }
    }

    private func saveState() {
        let activeIDs = Set(activeMissions.map(\.id))
        awardedMissionIDs = awardedMissionIDs.intersection(activeIDs)

        let state = PersistedState(
            activeMissions: activeMissions,
            awardedMissionIDs: Array(awardedMissionIDs).sorted(),
            totalXP: totalXP,
            totalCompletedMissions: totalCompletedMissions,
            totalDistanceMeters: totalDistanceMeters,
            nextMissionSequence: nextMissionSequence,
            nextKindIndex: nextKindIndex
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
