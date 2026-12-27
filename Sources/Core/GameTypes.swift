import Foundation
import Observation
import QuartzCore
import UIKit

// MARK: - Core Game Enums

public enum GamePhase: String, Equatable {
    case menu
    case playing
    case paused
    case gameOver
}

public enum SequenceType: Int, CaseIterable, Sendable {
    case roof = 0
    case hallway
    case collapse
    case bomb
    case crane
    case billboard
    case leg
    case boss
}

public enum ObstacleKind: Equatable {
    case low
    case overhead
}

public enum CalloutKind: String, Equatable {
    case perfect
    case slide
    case doubleJump
    case surge
    case newRecord
    case warning
    case flight
}

public enum MusicTrack: String, CaseIterable, Identifiable {
    case run
    case daringescape
    case machrunner

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .run:
            return "Synthwave House"
        case .daringescape:
            return "Midnight Drive"
        case .machrunner:
            return "Cyber Moonlight"
        }
    }

    public var gameplayFile: String {
        "\(rawValue).m4a"
    }

    public var titleFile: String {
        "\(rawValue)-title.m4a"
    }
}

// MARK: - Physics Bitmasks

public struct PhysicsCategory {
    public static let none: UInt32 = 0
    public static let player: UInt32 = 1 << 0
    public static let ground: UInt32 = 1 << 1
    public static let ceiling: UInt32 = 1 << 2
    public static let obstacleLow: UInt32 = 1 << 3
    public static let obstacleOverhead: UInt32 = 1 << 4
    public static let window: UInt32 = 1 << 5
    public static let trigger: UInt32 = 1 << 6
}

// MARK: - Score Popups & Milestone Banners

/// One "+N" popup. Awards landing within a short window merge into the newest popup.
public struct ScorePopup: Equatable {
    public var id: Int
    public var amount: Int
    /// Combo multiplier at the time of the latest merged award (shown when above 1).
    public var multiplier: Int
}

/// A milestone banner currently on screen.
public struct MilestoneBanner: Equatable {
    public var id: Int
    public var milestone: Milestone
    /// The distance just passed the player's previous best.
    public var isNewRecord: Bool
    /// Upcoming distance mark, shown under distance banners.
    public var nextDistanceMark: Int?
}

// MARK: - Run Stats

public struct RunStats: Equatable {
    public var distanceMeters: Int
    public var score: Int
    public var combo: Int
    public var maxCombo: Int
    public var speedKMH: Int
    public var perfectJumps: Int
    public var slides: Int
    public var dashes: Int
    public var energy: Double
    public var isNewRecord: Bool
    public var epitaph: String
    public var epitaphSub: String
    /// Successful swipe-up flights this run.
    public var flights: Int
    /// Outfit shed stage at the end of the run (`0` intact … `4` tank top).
    public var outfitStage: Int

    public init(
        distanceMeters: Int = 0,
        score: Int = 0,
        combo: Int = 0,
        maxCombo: Int = 0,
        speedKMH: Int = 0,
        perfectJumps: Int = 0,
        slides: Int = 0,
        dashes: Int = 0,
        energy: Double = 0,
        isNewRecord: Bool = false,
        epitaph: String = "",
        epitaphSub: String = "",
        flights: Int = 0,
        outfitStage: Int = 0
    ) {
        self.distanceMeters = distanceMeters
        self.score = score
        self.combo = combo
        self.maxCombo = maxCombo
        self.speedKMH = speedKMH
        self.perfectJumps = perfectJumps
        self.slides = slides
        self.dashes = dashes
        self.energy = min(max(energy, 0), 1)
        self.isNewRecord = isNewRecord
        self.epitaph = epitaph
        self.epitaphSub = epitaphSub
        self.flights = max(0, flights)
        self.outfitStage = max(0, outfitStage)
    }
}

// MARK: - Gesture Coach

/// Which in-run gesture cue the HUD is currently showing. Cues are non-interactive overlays.
public enum CoachCue: Equatable {
    case slide
    case dash
    case fumble
    case flight
}

/// Persisted "has the player learned this gesture" flags (UserDefaults `verge.coach.*`).
public enum CoachStore {
    public static let slideDoneKey = "verge.coach.slideDone"
    public static let dashDoneKey = "verge.coach.dashDone"
    /// How many runs have already shown the dash cue (the lesson repeats at most once).
    public static let dashShownRunsKey = "verge.coach.dashShownRuns"
    public static let flightDoneKey = "verge.coach.flightDone"
    /// How many runs have already shown the flight cue.
    public static let flightShownRunsKey = "verge.coach.flightShownRuns"
    /// How many runs have started; used to keep the early slide cue on the first few runs.
    public static let runsPlayedKey = "verge.coach.runsPlayed"

    public static var slideDone: Bool {
        get { UserDefaults.standard.bool(forKey: slideDoneKey) }
        set { UserDefaults.standard.set(newValue, forKey: slideDoneKey) }
    }

    public static var dashDone: Bool {
        get { UserDefaults.standard.bool(forKey: dashDoneKey) }
        set { UserDefaults.standard.set(newValue, forKey: dashDoneKey) }
    }

    public static var dashShownRuns: Int {
        get { UserDefaults.standard.integer(forKey: dashShownRunsKey) }
        set { UserDefaults.standard.set(newValue, forKey: dashShownRunsKey) }
    }

    public static var flightDone: Bool {
        get { UserDefaults.standard.bool(forKey: flightDoneKey) }
        set { UserDefaults.standard.set(newValue, forKey: flightDoneKey) }
    }

    public static var flightShownRuns: Int {
        get { UserDefaults.standard.integer(forKey: flightShownRunsKey) }
        set { UserDefaults.standard.set(newValue, forKey: flightShownRunsKey) }
    }

    public static var runsPlayed: Int {
        get { UserDefaults.standard.integer(forKey: runsPlayedKey) }
        set { UserDefaults.standard.set(newValue, forKey: runsPlayedKey) }
    }

    /// True until the player has completed the first clean beam slide.
    public static var needsSlideLesson: Bool {
        !slideDone
    }

    /// Fresh installs and the first handful of runs still get the early slide prompt.
    public static var isEarlyRun: Bool {
        runsPlayed < 3
    }

    public static func resetAll() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: slideDoneKey)
        defaults.removeObject(forKey: dashDoneKey)
        defaults.removeObject(forKey: dashShownRunsKey)
        defaults.removeObject(forKey: flightDoneKey)
        defaults.removeObject(forKey: flightShownRunsKey)
        defaults.removeObject(forKey: runsPlayedKey)
    }

    /// Existing call sites (including debug `--reset-coach`) keep working.
    public static func reset() {
        resetAll()
    }
}

// MARK: - Highlight Clip State

/// What the result card shows in its highlight area.
public enum HighlightCardState: Equatable {
    /// Recording is off or this run was not recorded; the card shows nothing extra.
    case none
    case skippedLowStorage
    case skippedPerformance
    /// Recording finished; choosing and exporting the clip.
    case preparing
    /// Export progress `0...1`.
    case exporting(progress: Double)
    case ready
    case failed
}

/// Save-to-Photos result shown under the highlight buttons.
public enum HighlightSaveState: Equatable {
    case idle
    case saving
    case saved
    case denied
    case failed
}

// MARK: - Observable HUD State

@MainActor
@Observable
public final class HUDState {
    private enum StorageKey {
        static let bestDistance = "verge.bestDistance"
        static let bestScore = "verge.bestScore"
        static let dailyBestDistancePrefix = "verge.dailyBestDistance."
        static let dailyBestScorePrefix = "verge.dailyBestScore."
        static let selectedTrack = "verge.selectedTrack"
        static let isMuted = "verge.isMuted"
        /// Set after saved pay records are divided by 10 to match the new salary scale.
        static let salaryScaleV2 = "verge.salaryScale.v2"
    }

    public var phase: GamePhase
    public var stats: RunStats {
        didSet {
            let clamped = min(max(stats.energy, 0), 1)
            if stats.energy != clamped {
                stats.energy = clamped
            }
            let ready = clamped >= GameConfig.dashMinEnergy
            if energyReady != ready {
                energyReady = ready
            }
        }
    }
    public var selectedTheme: GameTheme {
        didSet {
            selectedTheme.save()
        }
    }
    public var selectedCity: GameCity {
        didSet {
            selectedCity.save()
        }
    }
    public var selectedArtStyle: ArtStyle {
        didSet {
            selectedArtStyle.save()
        }
    }
    public var selectedTrack: MusicTrack {
        didSet {
            UserDefaults.standard.set(selectedTrack.rawValue, forKey: StorageKey.selectedTrack)
        }
    }
    public var selectedTrailSkin: TrailSkin {
        didSet {
            selectedTrailSkin.save()
        }
    }
    public var selectedAura: PlayerAura {
        didSet {
            selectedAura.save()
        }
    }
    public var selectedTint: PlayerTint {
        didSet {
            selectedTint.save()
        }
    }
    public var runMode: RunMode {
        didSet {
            refreshDailyBestCache()
        }
    }
    public let missions: MissionStore
    public var isMuted: Bool {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: StorageKey.isMuted)
        }
    }
    public var bestDistance: Int
    public var bestScore: Int
    public var dailyBestDistance: Int
    public var dailyBestScore: Int
    public var missionToast: String?
    public var beatPulse: Double {
        didSet {
            let clamped = min(max(beatPulse, 0), 1)
            if beatPulse != clamped {
                beatPulse = clamped
            }
        }
    }
    public var calloutText: String?
    public var calloutID: Int
    public var calloutKind: CalloutKind
    public var energyReady: Bool
    /// True while a surge dash is in progress, so the HUD can hide the ready cue.
    public var isDashing: Bool
    /// True while the player is in a swipe-up flight.
    public var isFlying: Bool = false
    /// True when remaining flight time is low, so the HUD can flash the landing warning.
    public var isFlightWarning: Bool = false
    /// Outfit shed stage mirrored for the compact HUD integrity strip (`0...4`).
    public var outfitStage: Int = 0
    /// Wind direction indicator for typhoon gusts (`-1` headwind, `0` calm, `1` tailwind).
    public var windDirection: Int = 0
    /// True while a one-time protective shield (e.g. Aurora theme) is active.
    public var shieldActive: Bool = false
    /// City ability in effect, and whole seconds left on it. Nil when none is running.
    public var activeAbility: RunAbility? = nil
    public var abilitySecondsLeft: Int = 0
    public var abilityJustAcquired = false
    public var abilityEnding = false
    public var abilityAirJumpsLeft = 0
    public var abilityGuardJustBlocked = false
    /// Incremented when the player swipes up below 100% energy so the surge gauge flashes.
    public var flightBlockedPulseID: Int = 0
    /// True when the current slide cue is the early-run onboarding prompt.
    public var coachSlideStartHint: Bool
    /// Normalized remaining combo timer in `0...1`.
    public var comboTimeRemaining: Double {
        didSet {
            let clamped = min(max(comboTimeRemaining, 0), 1)
            if comboTimeRemaining != clamped {
                comboTimeRemaining = clamped
            }
        }
    }
    /// Gesture cue currently displayed over the playfield (nil when none).
    public var coachCue: CoachCue?
    /// Bumped whenever a cue is (re)shown so the HUD can restart its fade timer.
    public var coachCueID: Int
    /// Game-over tip shown when the coached beam ended the run without a slide.
    public var showSlideTipOnGameOver: Bool
    /// Latest merged "+N" popup; nil when nothing is showing.
    public var scorePopup: ScorePopup?
    /// Milestone banner on screen; nil when none.
    public var milestoneBanner: MilestoneBanner?
    /// Transient district transition banner label (e.g. "胡同早高峰"); nil when hidden.
    public var districtBanner: String? = nil
    /// Bumped whenever a district banner is shown so the HUD restarts its transition.
    public var districtBannerID: Int = 0
    /// Title-screen setting: record each run for a highlight clip.
    public var highlightRecordingEnabled: Bool {
        didSet {
            HighlightRecorder.isEnabled = highlightRecordingEnabled
        }
    }
    /// True while the current run is being recorded (drives the small HUD indicator).
    public var isHighlightRecording: Bool = false
    public var highlightCard: HighlightCardState = .none
    /// Exported clip on the result card; nil until export finishes.
    public var highlightClipURL: URL?
    public var highlightClipDuration: TimeInterval = 0
    public var highlightThumbnail: UIImage?
    public var highlightSaveState: HighlightSaveState = .idle
    /// The player saved this clip to Photos; it is still deleted from temp like any other.
    public var highlightSavedToPhotos: Bool = false

    /// Clears the result-card highlight area for a new run or when the card is dismissed.
    public func resetHighlightCard() {
        highlightCard = .none
        highlightClipURL = nil
        highlightClipDuration = 0
        highlightThumbnail = nil
        highlightSaveState = .idle
        highlightSavedToPhotos = false
    }

    /// Awards inside this window merge into one popup so rapid combos read as a single number.
    private static let scorePopupMergeWindow: TimeInterval = 0.45
    private var scorePopupCounter = 0
    private var lastScorePopupTime: TimeInterval = 0
    private var milestoneCounter = 0

    public init(
        phase: GamePhase = .menu,
        stats: RunStats = RunStats(),
        selectedTheme: GameTheme? = nil,
        selectedCity: GameCity? = nil,
        selectedArtStyle: ArtStyle? = nil,
        selectedTrack: MusicTrack? = nil,
        selectedTrailSkin: TrailSkin? = nil,
        selectedAura: PlayerAura? = nil,
        selectedTint: PlayerTint? = nil,
        runMode: RunMode = .endless,
        missions: MissionStore? = nil,
        isMuted: Bool? = nil
    ) {
        let defaults = UserDefaults.standard
        Self.migrateSalaryScaleIfNeeded(defaults)
        self.phase = phase
        self.stats = stats
        self.selectedTheme = selectedTheme ?? GameTheme.loadSaved()
        self.selectedCity = selectedCity ?? GameCity.loadSaved()
        let resolvedStyle = selectedArtStyle ?? ArtStyle.loadSaved()
        self.selectedArtStyle = resolvedStyle
        ArtStyle.current = resolvedStyle
        if let selectedTrack {
            self.selectedTrack = selectedTrack
        } else if let raw = defaults.string(forKey: StorageKey.selectedTrack),
                  let saved = MusicTrack(rawValue: raw) {
            self.selectedTrack = saved
        } else {
            self.selectedTrack = .run
        }
        self.selectedTrailSkin = selectedTrailSkin ?? TrailSkin.loadSaved()
        self.selectedAura = selectedAura ?? PlayerAura.loadSaved()
        self.selectedTint = selectedTint ?? PlayerTint.loadSaved()
        self.runMode = runMode
        self.missions = missions ?? MissionStore(defaults: defaults)
        self.isMuted = isMuted ?? defaults.bool(forKey: StorageKey.isMuted)
        self.bestDistance = defaults.integer(forKey: StorageKey.bestDistance)
        self.bestScore = defaults.integer(forKey: StorageKey.bestScore)
        let todayKey = RunMode.todayDateKey()
        self.dailyBestDistance = defaults.integer(forKey: StorageKey.dailyBestDistancePrefix + todayKey)
        self.dailyBestScore = defaults.integer(forKey: StorageKey.dailyBestScorePrefix + todayKey)
        self.missionToast = nil
        self.beatPulse = 0
        self.calloutText = nil
        self.calloutID = 0
        self.calloutKind = .perfect
        self.energyReady = stats.energy >= GameConfig.dashMinEnergy
        self.isDashing = false
        self.isFlying = false
        self.isFlightWarning = false
        self.outfitStage = stats.outfitStage
        self.windDirection = 0
        self.shieldActive = false
        self.activeAbility = nil
        self.flightBlockedPulseID = 0
        self.coachSlideStartHint = false
        self.comboTimeRemaining = 0
        self.coachCue = nil
        self.coachCueID = 0
        self.showSlideTipOnGameOver = false
        self.scorePopup = nil
        self.milestoneBanner = nil
        self.highlightRecordingEnabled = HighlightRecorder.isEnabled
    }

    /// Shows "+amount" under the top HUD, merging into the previous popup when it landed
    /// less than `scorePopupMergeWindow` ago.
    public func addScorePopup(_ amount: Int, multiplier: Int, now: TimeInterval = CACurrentMediaTime()) {
        guard amount > 0 else { return }
        if var current = scorePopup, now - lastScorePopupTime < Self.scorePopupMergeWindow {
            current.amount += amount
            current.multiplier = multiplier
            scorePopup = current
        } else {
            scorePopupCounter &+= 1
            scorePopup = ScorePopup(id: scorePopupCounter, amount: amount, multiplier: multiplier)
        }
        lastScorePopupTime = now
    }

    public func clearScorePopup(id: Int) {
        if scorePopup?.id == id {
            scorePopup = nil
        }
    }

    public func showMilestone(_ milestone: Milestone, isNewRecord: Bool, nextDistanceMark: Int?) {
        milestoneCounter &+= 1
        milestoneBanner = MilestoneBanner(
            id: milestoneCounter,
            milestone: milestone,
            isNewRecord: isNewRecord,
            nextDistanceMark: nextDistanceMark
        )
    }

    public func clearMilestone(id: Int) {
        if milestoneBanner?.id == id {
            milestoneBanner = nil
        }
    }

    public func showDistrictBanner(_ title: String) {
        districtBanner = title
        districtBannerID &+= 1
    }

    public func showCoachCue(_ cue: CoachCue, slideStartHint: Bool = false) {
        coachCue = cue
        coachSlideStartHint = cue == .slide && slideStartHint
        coachCueID &+= 1
    }

    /// Full charge required to fly. Derived from `stats.energy` so it stays in sync.
    public var flightReady: Bool { stats.energy >= GameConfig.flightMinEnergy }

    public func hideCoachCue(_ cue: CoachCue? = nil) {
        if cue == nil || coachCue == cue {
            coachCue = nil
            coachSlideStartHint = false
        }
    }

    /// Old records were stored on the pre-rescale point values. Divide them once so a
    /// saved best of $12,160 does not sit forever above the new, smaller payslips.
    private static func migrateSalaryScaleIfNeeded(_ defaults: UserDefaults) {
        guard !defaults.bool(forKey: StorageKey.salaryScaleV2) else { return }
        func rescale(_ key: String) {
            let old = defaults.integer(forKey: key)
            if old > 0 {
                defaults.set(old / 10, forKey: key)
            }
        }
        rescale(StorageKey.bestScore)
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(StorageKey.dailyBestScorePrefix) {
            rescale(key)
        }
        defaults.set(true, forKey: StorageKey.salaryScaleV2)
    }

    public func refreshDailyBestCache() {
        let defaults = UserDefaults.standard
        let key: String
        switch runMode {
        case .daily(let dateKey): key = dateKey
        case .endless: key = RunMode.todayDateKey()
        }
        dailyBestDistance = defaults.integer(forKey: StorageKey.dailyBestDistancePrefix + key)
        dailyBestScore = defaults.integer(forKey: StorageKey.dailyBestScorePrefix + key)
    }

    public func triggerCallout(_ text: String, kind: CalloutKind) {
        calloutKind = kind
        calloutText = text
        calloutID &+= 1
    }

    public func clearCallout() {
        calloutText = nil
    }

    public func resetForNewRun() {
        stats = RunStats()
        calloutText = nil
        missionToast = nil
        comboTimeRemaining = 0
        energyReady = false
        isDashing = false
        isFlying = false
        isFlightWarning = false
        outfitStage = 0
        windDirection = 0
        shieldActive = false
        activeAbility = nil
        abilitySecondsLeft = 0
        abilityJustAcquired = false
        abilityEnding = false
        abilityAirJumpsLeft = 0
        abilityGuardJustBlocked = false
        flightBlockedPulseID = 0
        coachCue = nil
        coachSlideStartHint = false
        showSlideTipOnGameOver = false
        scorePopup = nil
        milestoneBanner = nil
        districtBanner = nil
        lastScorePopupTime = 0
    }

    /// Compares current run metrics against persisted records, saves any new highs,
    /// and updates `stats.isNewRecord`.
    @discardableResult
    public func recordRunCompletion() -> Bool {
        let defaults = UserDefaults.standard
        switch runMode {
        case .daily(let dateKey):
            let distKey = StorageKey.dailyBestDistancePrefix + dateKey
            let scoreKey = StorageKey.dailyBestScorePrefix + dateKey
            let prevDist = defaults.integer(forKey: distKey)
            let prevScore = defaults.integer(forKey: scoreKey)
            let beatDistance = stats.distanceMeters > prevDist
            let beatScore = stats.score > prevScore
            if beatDistance {
                dailyBestDistance = stats.distanceMeters
                defaults.set(dailyBestDistance, forKey: distKey)
            }
            if beatScore {
                dailyBestScore = stats.score
                defaults.set(dailyBestScore, forKey: scoreKey)
            }
            // Also promote to overall endless best if higher.
            if stats.distanceMeters > bestDistance {
                bestDistance = stats.distanceMeters
                defaults.set(bestDistance, forKey: StorageKey.bestDistance)
            }
            if stats.score > bestScore {
                bestScore = stats.score
                defaults.set(bestScore, forKey: StorageKey.bestScore)
            }
            let isNew = beatDistance || beatScore
            stats.isNewRecord = isNew
            return isNew

        case .endless:
            let beatDistance = stats.distanceMeters > bestDistance
            let beatScore = stats.score > bestScore
            let isNew = beatDistance || beatScore

            if beatDistance {
                bestDistance = stats.distanceMeters
                defaults.set(bestDistance, forKey: StorageKey.bestDistance)
            }
            if beatScore {
                bestScore = stats.score
                defaults.set(bestScore, forKey: StorageKey.bestScore)
            }

            stats.isNewRecord = isNew
            return isNew
        }
    }
}
