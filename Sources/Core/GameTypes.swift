import Foundation
import Observation

// MARK: - Core Game Enums

public enum GamePhase: String, Equatable {
    case menu
    case playing
    case paused
    case gameOver
}

public enum SequenceType: Int, CaseIterable {
    case roof = 0
    case hallway
    case collapse
    case bomb
    case crane
    case billboard
    case leg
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
}

public enum MusicTrack: String, CaseIterable, Identifiable {
    case run
    case daringescape
    case machrunner

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .run:
            return "RUN"
        case .daringescape:
            return "DARING ESCAPE"
        case .machrunner:
            return "MACH RUNNER"
        }
    }

    public var gameplayFile: String {
        "\(rawValue).mp3"
    }

    public var titleFile: String {
        "\(rawValue)-title.mp3"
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
        epitaphSub: String = ""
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
    }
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
    /// Normalized remaining combo timer in `0...1`.
    public var comboTimeRemaining: Double {
        didSet {
            let clamped = min(max(comboTimeRemaining, 0), 1)
            if comboTimeRemaining != clamped {
                comboTimeRemaining = clamped
            }
        }
    }

    public init(
        phase: GamePhase = .menu,
        stats: RunStats = RunStats(),
        selectedTheme: GameTheme? = nil,
        selectedTrack: MusicTrack? = nil,
        selectedTrailSkin: TrailSkin? = nil,
        runMode: RunMode = .endless,
        missions: MissionStore? = nil,
        isMuted: Bool? = nil
    ) {
        let defaults = UserDefaults.standard
        self.phase = phase
        self.stats = stats
        self.selectedTheme = selectedTheme ?? GameTheme.loadSaved()
        if let selectedTrack {
            self.selectedTrack = selectedTrack
        } else if let raw = defaults.string(forKey: StorageKey.selectedTrack),
                  let saved = MusicTrack(rawValue: raw) {
            self.selectedTrack = saved
        } else {
            self.selectedTrack = .run
        }
        self.selectedTrailSkin = selectedTrailSkin ?? TrailSkin.loadSaved()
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
        self.comboTimeRemaining = 0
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
