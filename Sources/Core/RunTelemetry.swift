import Foundation

/// Local, in-memory validation signals for a single gameplay run.
public struct RunTelemetrySnapshot: Equatable, Identifiable {
    public let id: UUID
    public let seed: UInt64
    public let mode: RunMode
    public let city: GameCity
    public let theme: GameTheme
    public let distance: Int
    public let deathReason: String?
    public let directorPhase: String
    public let recentPatternIdentifier: String?
    public let stumbleCount: Int
    public var restartedWithinFiveSeconds: Bool

    public init(
        id: UUID = UUID(), seed: UInt64, mode: RunMode, city: GameCity, theme: GameTheme,
        distance: Int, deathReason: String? = nil, directorPhase: String = "unknown",
        recentPatternIdentifier: String? = nil, stumbleCount: Int = 0,
        restartedWithinFiveSeconds: Bool = false
    ) {
        self.id = id
        self.seed = seed
        self.mode = mode
        self.city = city
        self.theme = theme
        self.distance = distance
        self.deathReason = deathReason
        self.directorPhase = directorPhase
        self.recentPatternIdentifier = recentPatternIdentifier
        self.stumbleCount = stumbleCount
        self.restartedWithinFiveSeconds = restartedWithinFiveSeconds
    }
}

/// Bounded local store. It intentionally has no persistence, networking, or analytics SDK.
public final class RunTelemetry {
    public static let shared = RunTelemetry()
    public let capacity: Int
    public private(set) var recentRuns: [RunTelemetrySnapshot] = []
    private var recordedIDs = Set<UUID>()

    public init(capacity: Int = 20) {
        self.capacity = max(0, capacity)
    }

    /// Records a run once. Re-recording the same run ID updates it without adding a duplicate.
    @discardableResult
    public func record(_ snapshot: RunTelemetrySnapshot) -> Bool {
        guard capacity > 0 else { return false }
        if let index = recentRuns.firstIndex(where: { $0.id == snapshot.id }) {
            recentRuns[index] = snapshot
            recordedIDs.insert(snapshot.id)
            return false
        }
        recentRuns.append(snapshot)
        recordedIDs.insert(snapshot.id)
        if recentRuns.count > capacity { recentRuns.removeFirst(recentRuns.count - capacity) }
        return true
    }

    /// Marks a completed run when the next run starts within the restart window.
    @discardableResult
    public func markRestarted(runID: UUID, at restartDate: Date, after deathDate: Date, window: TimeInterval = 5) -> Bool {
        guard Self.isWithinRestartWindow(deathDate: deathDate, restartDate: restartDate, window: window),
              let index = recentRuns.firstIndex(where: { $0.id == runID }) else { return false }
        guard !recentRuns[index].restartedWithinFiveSeconds else { return false }
        recentRuns[index].restartedWithinFiveSeconds = true
        return true
    }

    public static func isWithinRestartWindow(deathDate: Date, restartDate: Date, window: TimeInterval = 5) -> Bool {
        let elapsed = restartDate.timeIntervalSince(deathDate)
        return elapsed >= 0 && elapsed <= window
    }
}
