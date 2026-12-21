import Foundation
import Photos
import UIKit

/// Drives highlight capture across a run. Capture draws the game's own window and taps its
/// own audio, so there is no screen-recording permission prompt. The director starts and stops
/// the recorder, logs gameplay
/// events on the recording clock, picks the clip with `HighlightSelector`, exports it, and
/// deletes every temp file unless the player is still looking at the result card.
///
/// Deletion rule: a clip is deleted unless the player taps Save. Temp run files and exported
/// clips are removed when a new run starts (`runWillStart`), when returning to the menu
/// (`returnToMenu`), when the result card is left without saving, and on app launch
/// (`cleanUpAtLaunch`). Copies the player saved to Photos are never touched.
@MainActor
public final class HighlightDirector {
    /// Seconds of the result card kept at the end of the recording.
    public static let resultCardTail: TimeInterval = 1.2

    private let hud: HUDState
    private let recorder = HighlightRecorder()
    private var events: [HighlightEvent] = []
    private var runID = UUID().uuidString
    /// Bumped on every run start, menu return and discard so late async callbacks are ignored.
    private var generation = 0
    private var isRecordingRun = false
    private var deathTime: TimeInterval?
    private var resultCardTime: TimeInterval?
    private var lastMilestoneMeters = 0
    private var stopTask: Task<Void, Never>?
    private var exportSession: AnyObject?

    public init(hud: HUDState) {
        self.hud = hud
    }

    /// Time on the recording clock; usable from the scene's update loop.
    public var now: TimeInterval { recorder.recordingTime() }

    // MARK: Lifecycle

    /// Removes leftovers from a previous launch or crash.
    public static func cleanUpAtLaunch() {
        HighlightExporter.deleteAllTempFiles()
    }

    /// Called from `beginFreshRun()` before the run starts. Deletes the previous run's files.
    public func runWillStart() {
        discardCurrentRun()
        HighlightExporter.deleteAllTempFiles()
        hud.resetHighlightCard()
        events.removeAll()
        deathTime = nil
        resultCardTime = nil
        lastMilestoneMeters = 0
        runID = UUID().uuidString

        guard hud.highlightRecordingEnabled else { return }
        guard HighlightRecorder.hasEnoughFreeSpace() else {
            hud.highlightCard = .skippedLowStorage
            return
        }
        let gen = generation
        isRecordingRun = true
        recorder.onPerformanceDrop = { [weak self] in
            guard let self, gen == self.generation else { return }
            self.isRecordingRun = false
            self.hud.isHighlightRecording = false
            self.hud.highlightCard = .skippedPerformance
        }
        recorder.start(runID: runID) { [weak self] skip in
            guard let self, gen == self.generation, self.isRecordingRun else { return }
            if skip != nil {
                // Capture unavailable (no window yet): play on without a clip.
                self.isRecordingRun = false
                self.hud.isHighlightRecording = false
            } else {
                self.hud.isHighlightRecording = true
            }
        }
        hud.isHighlightRecording = true
    }

    public func pause() {
        guard isRecordingRun else { return }
        recorder.pause()
    }

    public func resume() {
        guard isRecordingRun else { return }
        recorder.resume()
    }

    /// Called every frame while recording; stops capture at the 10 minute cap.
    public func update() {
        guard isRecordingRun, hud.isHighlightRecording, recorder.didReachCap else { return }
        // Keep what was recorded; the run continues without recording.
        hud.isHighlightRecording = false
    }

    /// The runner died. Keeps recording through the death delay.
    public func noteDeath(cause: HighlightDeathCause) {
        guard isRecordingRun else { return }
        let time = now
        deathTime = time
        events.append(HighlightEvent(time: time, kind: .died(cause: cause)))
    }

    /// The result card is about to appear. Records `resultCardTail` more seconds, then stops,
    /// selects and exports the clip.
    public func resultCardWillAppear() {
        guard isRecordingRun else { return }
        resultCardTime = now
        // The card is SwiftUI, so the last seconds of the clip draw it over the frozen scene.
        recorder.capturesResultCard = true
        hud.highlightCard = .preparing
        let gen = generation
        stopTask?.cancel()
        stopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.resultCardTail * 1_000_000_000))
            guard !Task.isCancelled, let self, gen == self.generation else { return }
            self.finishRecording(generation: gen)
        }
    }

    /// Returning to the menu: stop everything and delete the run's files.
    public func returnToMenu() {
        discardCurrentRun()
        HighlightExporter.deleteAllTempFiles()
        hud.resetHighlightCard()
    }

    /// The result card is going away. Unless nothing was recorded, delete temp files;
    /// a clip shared but not saved is deleted here too if the player leaves the card.
    public func resultCardDismissed() {
        discardCurrentRun()
        HighlightExporter.deleteAllTempFiles()
        hud.resetHighlightCard()
    }

    // MARK: Events

    public func log(_ kind: HighlightEventKind) {
        guard isRecordingRun else { return }
        events.append(HighlightEvent(time: now, kind: kind))
    }

    /// Logs a distance milestone once per mark, plus a new record when the mark passes the best.
    public func logMilestone(meters: Int, isNewRecord: Bool) {
        guard isRecordingRun, meters > lastMilestoneMeters else { return }
        lastMilestoneMeters = meters
        log(.milestone(meters: meters))
        if isNewRecord { log(.newRecord) }
    }

    /// Logs the first time the run passes the previous best distance.
    public func logRecordIfPassed(distance: Int, previousBest: Int) {
        guard isRecordingRun, previousBest > 0, distance > previousBest else { return }
        guard !events.contains(where: { $0.kind == .newRecord }) else { return }
        log(.newRecord)
    }

    // MARK: Save

    /// Saves the exported clip to Photos with add-only permission.
    public func saveClipToPhotos() {
        guard let url = hud.highlightClipURL, hud.highlightSaveState != .saving else { return }
        hud.highlightSaveState = .saving
        let gen = generation
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor [weak self] in
                    guard let self, gen == self.generation else { return }
                    self.hud.highlightSaveState = .denied
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            } completionHandler: { success, _ in
                Task { @MainActor [weak self] in
                    guard let self, gen == self.generation else { return }
                    self.hud.highlightSaveState = success ? .saved : .failed
                    if success { self.hud.highlightSavedToPhotos = true }
                }
            }
        }
    }

    // MARK: Private

    private func finishRecording(generation gen: Int) {
        hud.isHighlightRecording = false
        let events = self.events
        let death = deathTime
        let card = resultCardTime
        recorder.stop { [weak self] recording in
            guard let self, gen == self.generation else {
                if let recording { try? FileManager.default.removeItem(at: recording.url) }
                return
            }
            self.isRecordingRun = false
            guard let recording else {
                self.hud.highlightCard = .failed
                return
            }
            let selection = HighlightSelector.select(
                events: events,
                runDuration: recording.duration,
                deathTime: death,
                resultCardTime: card,
                recordedRange: 0...recording.duration
            )
            self.hud.highlightCard = .exporting(progress: 0)
            HighlightExporter.exportClip(from: recording, range: selection, progress: { [weak self] value in
                guard let self, gen == self.generation, case .exporting = self.hud.highlightCard else { return }
                self.hud.highlightCard = .exporting(progress: value)
            }) { [weak self] url, duration in
                guard let self, gen == self.generation else {
                    if let url { try? FileManager.default.removeItem(at: url) }
                    return
                }
                // The full run recording is no longer needed once the clip exists.
                try? FileManager.default.removeItem(at: recording.url)
                guard let url else {
                    self.hud.highlightCard = .failed
                    return
                }
                self.hud.highlightClipURL = url
                self.hud.highlightClipDuration = duration
                self.hud.highlightCard = .ready
                HighlightExporter.thumbnail(for: url) { [weak self] image in
                    guard let self, gen == self.generation else { return }
                    self.hud.highlightThumbnail = image
                }
            }
        }
    }

    private func discardCurrentRun() {
        generation &+= 1
        recorder.onPerformanceDrop = nil
        stopTask?.cancel()
        stopTask = nil
        if isRecordingRun {
            recorder.discard()
        }
        isRecordingRun = false
        hud.isHighlightRecording = false
    }
}
