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
            return L10n.pick(zh: "单局完成 3 次卡点边缘起跳", ja: "1回の逃亡でギリギリの縁ジャンプを3回", ko: "한 판에서 가장자리 점프 3회", en: "Land 3 edge jumps in one run", fr: "Réussir 3 sauts au bord en une course", es: "Logra 3 saltos al borde en una carrera")
        case .slidesUnderOverhead:
            return L10n.pick(zh: "单局滑过 4 个灯管障碍", ja: "1回の逃亡で蛍光灯を4つ滑り抜ける", ko: "한 판에서 형광등 4개 슬라이딩", en: "Slide under 4 ceiling lights in one run", fr: "Glisser sous 4 néons en une course", es: "Deslízate bajo 4 fluorescentes en una carrera")
        case .dashSmashes:
            return L10n.pick(zh: "冲刺撞飞 2 张办公桌", ja: "ダッシュでデスクを2つ吹き飛ばす", ko: "대시로 책상 2개 날려버리기", en: "Smash 2 desks with a dash", fr: "Renverser 2 bureaux en sprintant", es: "Derriba 2 escritorios con un impulso")
        case .cumulativeDistance:
            return L10n.pick(zh: "累计逃离 1500m", ja: "累計 1500m 逃げ切る", ko: "누적 1500m 탈출", en: "Escape 1500m in total", fr: "Parcourir 1500 m au total", es: "Escapa 1500 m en total")
        case .rainCombo:
            return L10n.pick(zh: "台风通勤达成 ×5 连击", ja: "台風の通勤で×5コンボ", ko: "태풍 출근에서 ×5 콤보", en: "Reach a ×5 combo in the typhoon commute", fr: "Atteindre un combo ×5 sous le typhon", es: "Consigue un combo ×5 con el tifón")
        case .singleRunDistance:
            return L10n.pick(zh: "单局逃出 400m", ja: "1回の逃亡で400m", ko: "한 판에서 400m 탈출", en: "Escape 400m in one run", fr: "Parcourir 400 m en une course", es: "Escapa 400 m en una carrera")
        }
    }

    public var defaultShortTitle: String {
        switch self {
        case .perfectJumpsInRun:
            return L10n.pick(zh: "卡点边缘起跳 ×3", ja: "縁ジャンプ ×3", ko: "가장자리 점프 ×3", en: "Edge jumps ×3", fr: "Sauts au bord ×3", es: "Saltos al borde ×3")
        case .slidesUnderOverhead:
            return L10n.pick(zh: "滑过灯管障碍 ×4", ja: "蛍光灯を滑り抜ける ×4", ko: "형광등 슬라이딩 ×4", en: "Light slides ×4", fr: "Glissades sous néons ×4", es: "Deslizamientos ×4")
        case .dashSmashes:
            return L10n.pick(zh: "冲刺撞飞办公桌 ×2", ja: "デスクを吹き飛ばす ×2", ko: "책상 날리기 ×2", en: "Desk smashes ×2", fr: "Bureaux renversés ×2", es: "Escritorios derribados ×2")
        case .cumulativeDistance:
            return L10n.pick(zh: "累计逃离 1500m", ja: "累計 1500m", ko: "누적 1500m", en: "1500m total", fr: "1500 m au total", es: "1500 m en total")
        case .rainCombo:
            return L10n.pick(zh: "台风通勤 ×5 连击", ja: "台風通勤 ×5コンボ", ko: "태풍 출근 ×5 콤보", en: "Typhoon combo ×5", fr: "Combo typhon ×5", es: "Combo tifón ×5")
        case .singleRunDistance:
            return L10n.pick(zh: "单局逃出 400m", ja: "1回で400m", ko: "한 판에 400m", en: "400m in one run", fr: "400 m en une course", es: "400 m en una carrera")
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

    /// Salary cash bonus awarded when completing this mission.
    public var cashReward: Int {
        max(40, xpReward * 2)
    }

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

// MARK: - Career Achievements

public enum CareerAchievement: String, CaseIterable, Identifiable, Sendable {
    case firstEscape
    case marathonRunner
    case veteranRunner
    case comboKing
    case comboLegend
    case salaryHunter
    case contractMaster
    case slideSpecialist
    case fashionista
    case collectorPro

    public var id: String { rawValue }

    public var target: Int {
        switch self {
        case .firstEscape: return 100
        case .marathonRunner: return 3_000
        case .veteranRunner: return 5_000
        case .comboKing: return 10
        case .comboLegend: return 15
        case .salaryHunter: return 1_500
        case .contractMaster: return 10
        case .slideSpecialist: return 25
        case .fashionista: return 3
        case .collectorPro: return 6
        }
    }

    public var cashReward: Int {
        switch self {
        case .firstEscape: return 150
        case .marathonRunner: return 350
        case .veteranRunner: return 600
        case .comboKing: return 250
        case .comboLegend: return 550
        case .salaryHunter: return 450
        case .contractMaster: return 400
        case .slideSpecialist: return 280
        case .fashionista: return 220
        case .collectorPro: return 500
        }
    }

    public var xpReward: Int {
        switch self {
        case .firstEscape: return 40
        case .marathonRunner: return 80
        case .veteranRunner: return 120
        case .comboKing: return 60
        case .comboLegend: return 110
        case .salaryHunter: return 100
        case .contractMaster: return 90
        case .slideSpecialist: return 65
        case .fashionista: return 55
        case .collectorPro: return 110
        }
    }

    public var iconName: String {
        switch self {
        case .firstEscape: return "figure.run"
        case .marathonRunner: return "map.fill"
        case .veteranRunner: return "trophy.fill"
        case .comboKing: return "flame.fill"
        case .comboLegend: return "bolt.fill"
        case .salaryHunter: return "banknote.fill"
        case .contractMaster: return "checkmark.seal.fill"
        case .slideSpecialist: return "arrow.down.to.line"
        case .fashionista: return "sparkles"
        case .collectorPro: return "crown.fill"
        }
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
        var walletBalance: Int?
        var totalEarned: Int?
        var ownedTrailSkins: [String]?
        var ownedAuras: [String]?
        var ownedTints: [String]?
        var bestComboEver: Int?
        var totalSlidesEver: Int?
        var claimedAchievementIDs: [String]?
    }

    // MARK: - Published Progression State

    public private(set) var activeMissions: [MissionProgress] = []
    public private(set) var pendingToasts: [String] = []
    public private(set) var totalXP: Int = 0
    public private(set) var totalCompletedMissions: Int = 0
    public private(set) var totalDistanceMeters: Int = 0
    public private(set) var walletBalance: Int = 0
    public private(set) var totalEarned: Int = 0
    public private(set) var ownedTrailSkins: Set<TrailSkin> = [.classic]
    public private(set) var ownedAuras: Set<PlayerAura> = [.none]
    public private(set) var ownedTints: Set<PlayerTint> = [.original]
    public private(set) var bestComboEver: Int = 0
    public private(set) var totalSlidesEver: Int = 0
    public private(set) var claimedAchievements: Set<CareerAchievement> = []

    public var ownedPaidCosmeticsCount: Int {
        let trails = ownedTrailSkins.filter { $0.price > 0 }.count
        let auras = ownedAuras.filter { $0.price > 0 }.count
        let tints = ownedTints.filter { $0.price > 0 }.count
        return trails + auras + tints
    }

    public func achievementProgress(_ achievement: CareerAchievement) -> Int {
        switch achievement {
        case .firstEscape:
            return min(achievement.target, max(totalDistanceMeters, defaults.integer(forKey: "verge.bestDistance")))
        case .marathonRunner, .veteranRunner:
            return min(achievement.target, totalDistanceMeters)
        case .comboKing, .comboLegend:
            return min(achievement.target, bestComboEver)
        case .salaryHunter:
            return min(achievement.target, totalEarned)
        case .contractMaster:
            return min(achievement.target, totalCompletedMissions)
        case .slideSpecialist:
            return min(achievement.target, totalSlidesEver)
        case .fashionista, .collectorPro:
            return min(achievement.target, ownedPaidCosmeticsCount)
        }
    }

    public var claimableAchievementCount: Int {
        CareerAchievement.allCases.reduce(0) { count, ach in
            count + (!claimedAchievements.contains(ach) && achievementProgress(ach) >= ach.target ? 1 : 0)
        }
    }

    public func isAchievementClaimed(_ achievement: CareerAchievement) -> Bool {
        claimedAchievements.contains(achievement)
    }

    @discardableResult
    public func claimAchievement(_ achievement: CareerAchievement) -> Bool {
        guard !claimedAchievements.contains(achievement),
              achievementProgress(achievement) >= achievement.target else {
            return false
        }
        claimedAchievements.insert(achievement)
        walletBalance += achievement.cashReward
        totalEarned += achievement.cashReward
        totalXP += achievement.xpReward
        saveState()
        return true
    }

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
            seedWelcomeBalanceIfNeeded()
            saveState()
        } else {
            let rotated = rotateCompletedMissions()
            let filled = ensureActiveSlotCount()
            if rotated || filled {
                saveState()
            }
        }
    }

    // MARK: - Wallet & Cosmetic Shop API

    public func isOwned(trail: TrailSkin) -> Bool {
        trail.price == 0 || ownedTrailSkins.contains(trail)
    }

    public func isOwned(aura: PlayerAura) -> Bool {
        aura.price == 0 || ownedAuras.contains(aura)
    }

    public func isOwned(tint: PlayerTint) -> Bool {
        tint.price == 0 || ownedTints.contains(tint)
    }

    public func depositSalary(_ amount: Int) {
        guard amount > 0 else { return }
        walletBalance += amount
        totalEarned += amount
        saveState()
    }

    @discardableResult
    public func purchase(trail: TrailSkin) -> Bool {
        guard !isOwned(trail: trail) else { return true }
        guard walletBalance >= trail.price else { return false }
        walletBalance -= trail.price
        ownedTrailSkins.insert(trail)
        saveState()
        return true
    }

    @discardableResult
    public func purchase(aura: PlayerAura) -> Bool {
        guard !isOwned(aura: aura) else { return true }
        guard walletBalance >= aura.price else { return false }
        walletBalance -= aura.price
        ownedAuras.insert(aura)
        saveState()
        return true
    }

    @discardableResult
    public func purchase(tint: PlayerTint) -> Bool {
        guard !isOwned(tint: tint) else { return true }
        guard walletBalance >= tint.price else { return false }
        walletBalance -= tint.price
        ownedTints.insert(tint)
        saveState()
        return true
    }

    private func seedWelcomeBalanceIfNeeded() {
        let best = defaults.integer(forKey: "verge.bestScore")
        if best > 0 && walletBalance == 0 && totalEarned == 0 {
            let bonus = max(120, min(best, 300))
            walletBalance = bonus
            totalEarned = bonus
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
        bestComboEver = max(bestComboEver, finalCombo)
        totalSlidesEver += finalSlides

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
        walletBalance = 0
        totalEarned = 0
        ownedTrailSkins = [.classic]
        ownedAuras = [.none]
        ownedTints = [.original]
        bestComboEver = 0
        totalSlidesEver = 0
        claimedAchievements = []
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
        walletBalance += mission.cashReward
        totalEarned += mission.cashReward
        totalCompletedMissions += 1
        pendingToasts.append(L10n.missionCompletedToast(shortTitle: mission.shortTitle, xp: mission.xpReward, cash: mission.cashReward))

        let newLevel = level
        if newLevel > previousLevel {
            pendingToasts.append(L10n.levelUpToast(level: newLevel))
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
            if let savedWallet = decoded.walletBalance {
                walletBalance = max(0, savedWallet)
                totalEarned = max(walletBalance, decoded.totalEarned ?? savedWallet)
            } else {
                walletBalance = 0
                totalEarned = 0
                seedWelcomeBalanceIfNeeded()
            }
            var trails: Set<TrailSkin> = [.classic]
            for raw in decoded.ownedTrailSkins ?? [] {
                if let skin = TrailSkin(rawValue: raw) { trails.insert(skin) }
            }
            ownedTrailSkins = trails
            var auras: Set<PlayerAura> = [.none]
            for raw in decoded.ownedAuras ?? [] {
                if let aura = PlayerAura(rawValue: raw) { auras.insert(aura) }
            }
            ownedAuras = auras
            var tints: Set<PlayerTint> = [.original]
            for raw in decoded.ownedTints ?? [] {
                if let tint = PlayerTint(rawValue: raw) { tints.insert(tint) }
            }
            ownedTints = tints
            bestComboEver = max(0, decoded.bestComboEver ?? 0)
            totalSlidesEver = max(0, decoded.totalSlidesEver ?? 0)
            var claimed: Set<CareerAchievement> = []
            for raw in decoded.claimedAchievementIDs ?? [] {
                if let ach = CareerAchievement(rawValue: raw) { claimed.insert(ach) }
            }
            claimedAchievements = claimed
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
            nextKindIndex: nextKindIndex,
            walletBalance: walletBalance,
            totalEarned: totalEarned,
            ownedTrailSkins: ownedTrailSkins.map(\.rawValue).sorted(),
            ownedAuras: ownedAuras.map(\.rawValue).sorted(),
            ownedTints: ownedTints.map(\.rawValue).sorted(),
            bestComboEver: bestComboEver,
            totalSlidesEver: totalSlidesEver,
            claimedAchievementIDs: claimedAchievements.map(\.rawValue).sorted()
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
