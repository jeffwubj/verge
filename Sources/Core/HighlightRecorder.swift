import AVFoundation
import CoreMedia
import Foundation
import ReplayKit
import UIKit

/// Why a run was not recorded. Recording is always optional; the game plays the same either way.
public enum HighlightSkipReason: Equatable, Sendable {
    case disabled
    case lowStorage
    case captureUnavailable
    case captureFailed
}

/// Finalized recording of one run.
public struct HighlightRecording: Sendable {
    public var url: URL
    /// Seconds of video in the file (paused time removed).
    public var duration: TimeInterval
    /// True when writing stopped early (disk full, capture error) but the file is still playable.
    public var isPartial: Bool
}

/// Records the whole screen plus game audio during a run with ReplayKit's in-app capture
/// and writes H.264 + AAC to a temp mp4.
///
/// Time base: every event and sample is placed on a *recording clock* that starts at zero with
/// the first video frame and does not advance while the game is paused. Paused samples are
/// dropped and the paused span is subtracted from later presentation timestamps, so audio and
/// video stay in sync and the pause menu never appears in the video.
///
/// Threading: ReplayKit delivers samples on its own queue; all writer work happens on a private
/// serial queue, so capture never blocks the main thread. The public API is main-thread only
/// apart from `recordingTime()`, which any thread may call.
public final class HighlightRecorder: @unchecked Sendable {
    public static let maxRunDuration: TimeInterval = 600
    public static let minimumFreeBytes: Int64 = 500 * 1024 * 1024
    public static let targetFrameRate: Double = 30
    public static let videoBitRate = 5_000_000
    public static let audioBitRate = 128_000

    /// Directory holding every temp run file and exported clip.
    public static var runsDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("highlight-runs", isDirectory: true)
    }

    // MARK: Settings

    private static let enabledKey = "verge.highlight.enabled"

    /// Player setting from the title screen. Defaults to on.
    public static var isEnabled: Bool {
        get {
            let defaults = UserDefaults.standard
            return defaults.object(forKey: enabledKey) == nil ? true : defaults.bool(forKey: enabledKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Free space check before a run. Unknown capacity does not block recording.
    public static func hasEnoughFreeSpace() -> Bool {
        let values = try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return free >= minimumFreeBytes
    }

    // MARK: Time base (shared across threads)

    private let clockLock = NSLock()
    /// `CACurrentMediaTime` of the first captured video frame; nil until capture delivers one.
    private var firstFrameHostTime: TimeInterval?
    /// Host time the current pause began, if paused.
    private var pauseBeganHostTime: TimeInterval?
    /// Total paused seconds already finished.
    private var pausedTotal: TimeInterval = 0
    /// Last recording time a sample was written at, so events never run past the video.
    private var lastSampleTime: TimeInterval = 0

    /// Current time on the recording clock. Frozen while paused. Any thread.
    public func recordingTime(now: TimeInterval = CACurrentMediaTime()) -> TimeInterval {
        clockLock.lock()
        defer { clockLock.unlock() }
        guard let first = firstFrameHostTime else { return 0 }
        let reference = pauseBeganHostTime ?? now
        return max(0, reference - first - pausedTotal)
    }

    // MARK: State

    private let writerQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.highlight-writer", qos: .utility)
    private var isCapturing = false
    private var outputURL: URL?
    private var cappedOut = false

    // Writer state, touched only on `writerQueue`.
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var sessionStarted = false
    private var firstVideoPTS: CMTime?
    private var lastWrittenVideoPTS = CMTime.invalid
    private var lastWrittenAudioPTS = CMTime.invalid
    private var writerFailed = false
    private var reachedCap = false
    /// Pauses as (begin PTS, end PTS) not yet applied to the sample timeline.
    private var pendingPauses: [(begin: TimeInterval, end: TimeInterval?)] = []
    private let pauseLock = NSLock()
    private var droppingSamples = false

    public init() {}

    // MARK: Capture

    /// Starts capture for `runID`. Calls `completion` on the main queue with a skip reason, or nil on success.
    public func start(runID: String, completion: @escaping @MainActor (HighlightSkipReason?) -> Void) {
        guard !isCapturing else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable else {
            DispatchQueue.main.async { completion(.captureUnavailable) }
            return
        }
        let url = Self.runsDirectory.appendingPathComponent("\(runID).mp4")
        try? FileManager.default.createDirectory(at: Self.runsDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: url)

        resetState()
        outputURL = url
        recorder.isMicrophoneEnabled = false
        recorder.isCameraEnabled = false
        isCapturing = true

        recorder.startCapture(handler: { [weak self] sample, type, error in
            guard let self else { return }
            if error != nil {
                self.writerQueue.async { self.writerFailed = true }
                return
            }
            self.handle(sample: sample, type: type)
        }, completionHandler: { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                if error != nil {
                    self.isCapturing = false
                    completion(.captureFailed)
                } else {
                    completion(nil)
                }
            }
        })
    }

    /// Freezes the recording clock and drops samples until `resume()`.
    public func pause() {
        clockLock.lock()
        if pauseBeganHostTime == nil, firstFrameHostTime != nil {
            pauseBeganHostTime = CACurrentMediaTime()
        }
        let began = pauseBeganHostTime
        clockLock.unlock()
        guard began != nil else {
            // Paused before the first frame: just drop samples until resume.
            pauseLock.lock(); droppingSamples = true; pauseLock.unlock()
            return
        }
        pauseLock.lock()
        droppingSamples = true
        pendingPauses.append((begin: began!, end: nil))
        pauseLock.unlock()
    }

    public func resume() {
        let now = CACurrentMediaTime()
        clockLock.lock()
        if let began = pauseBeganHostTime {
            pausedTotal += max(0, now - began)
            pauseBeganHostTime = nil
        }
        clockLock.unlock()
        pauseLock.lock()
        droppingSamples = false
        if let last = pendingPauses.indices.last, pendingPauses[last].end == nil {
            pendingPauses[last].end = now
        }
        pauseLock.unlock()
    }

    /// Stops capture and finishes the file. Calls `completion` on the main queue with the
    /// recording, or nil when nothing playable was written.
    public func stop(completion: @escaping @MainActor (HighlightRecording?) -> Void) {
        guard isCapturing else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        isCapturing = false
        let url = outputURL
        RPScreenRecorder.shared().stopCapture { [weak self] error in
            guard let self else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self.writerQueue.async {
                let result = self.finishWriting(url: url, captureError: error)
                DispatchQueue.main.async { completion(result) }
            }
        }
    }

    /// Stops capture and deletes the file (quit to menu, restart).
    public func discard() {
        let url = outputURL
        let wasCapturing = isCapturing
        isCapturing = false
        let cleanup: () -> Void = { [weak self] in
            self?.writerQueue.async {
                self?.writer?.cancelWriting()
                self?.writer = nil
                self?.videoInput = nil
                self?.audioInput = nil
                if let url { try? FileManager.default.removeItem(at: url) }
            }
        }
        if wasCapturing {
            RPScreenRecorder.shared().stopCapture { _ in cleanup() }
        } else {
            cleanup()
        }
    }

    // MARK: Sample handling (ReplayKit queue)

    private func handle(sample: CMSampleBuffer, type: RPSampleBufferType) {
        guard type == .video || type == .audioApp else { return }
        guard CMSampleBufferDataIsReady(sample) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        guard pts.isValid else { return }
        let ptsSeconds = CMTimeGetSeconds(pts)

        pauseLock.lock()
        let dropping = droppingSamples
        pauseLock.unlock()

        if type == .video {
            clockLock.lock()
            if firstFrameHostTime == nil && !dropping {
                // Sample PTS and CACurrentMediaTime share the mach host clock.
                firstFrameHostTime = ptsSeconds
            }
            clockLock.unlock()
        }
        guard !dropping else { return }

        writerQueue.async { [weak self] in
            self?.write(sample: sample, type: type, pts: pts, ptsSeconds: ptsSeconds)
        }
    }

    // MARK: Writing (writer queue)

    private func write(sample: CMSampleBuffer, type: RPSampleBufferType, pts: CMTime, ptsSeconds: TimeInterval) {
        guard !writerFailed, let url = outputURL else { return }

        if type == .video, writer == nil {
            setUpWriter(firstVideoSample: sample, url: url)
        }
        guard let writer, writer.status == .writing || writer.status == .unknown else {
            if writer?.status == .failed { writerFailed = true }
            return
        }

        // Drop samples that fall inside a pause, and shift later ones back by the paused span.
        pauseLock.lock()
        let pauses = pendingPauses
        pauseLock.unlock()
        var offset: TimeInterval = 0
        for pause in pauses {
            if ptsSeconds >= pause.begin {
                if let end = pause.end {
                    if ptsSeconds < end { return }
                    offset += end - pause.begin
                } else {
                    return
                }
            }
        }
        let adjusted = CMTimeSubtract(pts, CMTime(seconds: offset, preferredTimescale: 1_000_000))

        if type == .video {
            guard let videoInput else { return }
            if firstVideoPTS == nil {
                firstVideoPTS = adjusted
                writer.startSession(atSourceTime: .zero)
                sessionStarted = true
            }
            guard let first = firstVideoPTS else { return }
            let relative = CMTimeSubtract(adjusted, first)
            let seconds = CMTimeGetSeconds(relative)
            if seconds > Self.maxRunDuration {
                if !reachedCap {
                    reachedCap = true
                    DispatchQueue.main.async { [weak self] in self?.cappedOut = true }
                }
                return
            }
            // Keep about 30 fps even when the screen renders at 60/120 Hz.
            if lastWrittenVideoPTS.isValid,
               seconds - CMTimeGetSeconds(lastWrittenVideoPTS) < (1.0 / Self.targetFrameRate) * 0.9 {
                return
            }
            guard videoInput.isReadyForMoreMediaData else { return }
            guard let retimed = Self.retimed(sample, to: relative) else { return }
            if videoInput.append(retimed) {
                lastWrittenVideoPTS = relative
                clockLock.lock()
                lastSampleTime = max(lastSampleTime, seconds)
                clockLock.unlock()
            } else {
                writerFailed = true
            }
        } else {
            guard sessionStarted, let audioInput, let first = firstVideoPTS else { return }
            let relative = CMTimeSubtract(adjusted, first)
            guard CMTimeCompare(relative, .zero) >= 0 else { return }
            if lastWrittenAudioPTS.isValid, CMTimeCompare(relative, lastWrittenAudioPTS) <= 0 { return }
            guard audioInput.isReadyForMoreMediaData else { return }
            guard let retimed = Self.retimed(sample, to: relative) else { return }
            if audioInput.append(retimed) {
                lastWrittenAudioPTS = relative
            }
            // Audio failures do not fail the recording; a silent clip is still useful.
        }
    }

    private func setUpWriter(firstVideoSample sample: CMSampleBuffer, url: URL) {
        guard let format = CMSampleBufferGetFormatDescription(sample) else { return }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        // H.264 wants even dimensions.
        let width = Int(dimensions.width) & ~1
        let height = Int(dimensions.height) & ~1
        guard width > 0, height > 0 else { return }
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
            writer.shouldOptimizeForNetworkUse = true
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: Self.videoBitRate,
                    AVVideoExpectedSourceFrameRateKey: Int(Self.targetFrameRate),
                    AVVideoMaxKeyFrameIntervalKey: Int(Self.targetFrameRate) * 2,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]
            let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            video.expectsMediaDataInRealTime = true
            // The game is landscape-only; write the orientation ReplayKit reports so the clip
            // plays back landscape whichever way the phone was held.
            video.transform = Self.videoTransform(for: sample)

            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: Self.audioBitRate
            ]
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audio.expectsMediaDataInRealTime = true

            guard writer.canAdd(video), writer.canAdd(audio) else { writerFailed = true; return }
            writer.add(video)
            writer.add(audio)
            guard writer.startWriting() else { writerFailed = true; return }
            self.writer = writer
            self.videoInput = video
            self.audioInput = audio
        } catch {
            writerFailed = true
        }
    }

    /// Writer queue. Finishes the file and reports it when playable.
    private func finishWriting(url: URL?, captureError: Error?) -> HighlightRecording? {
        defer {
            writer = nil
            videoInput = nil
            audioInput = nil
        }
        guard let url, let writer, sessionStarted else {
            if let url { try? FileManager.default.removeItem(at: url) }
            return nil
        }
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting { semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + 8)
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        let duration = lastWrittenVideoPTS.isValid ? CMTimeGetSeconds(lastWrittenVideoPTS) : 0
        guard duration > 0.5 else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return HighlightRecording(url: url, duration: duration, isPartial: writerFailed || captureError != nil)
    }

    private func resetState() {
        clockLock.lock()
        firstFrameHostTime = nil
        pauseBeganHostTime = nil
        pausedTotal = 0
        lastSampleTime = 0
        clockLock.unlock()
        pauseLock.lock()
        pendingPauses.removeAll()
        droppingSamples = false
        pauseLock.unlock()
        cappedOut = false
        writerQueue.async {
            self.writer = nil
            self.videoInput = nil
            self.audioInput = nil
            self.sessionStarted = false
            self.firstVideoPTS = nil
            self.lastWrittenVideoPTS = .invalid
            self.lastWrittenAudioPTS = .invalid
            self.writerFailed = false
            self.reachedCap = false
        }
    }

    /// True once the 10 minute cap was reached. Read on the main thread.
    public var didReachCap: Bool { cappedOut }

    // MARK: Helpers

    private static func retimed(_ sample: CMSampleBuffer, to time: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        var timings = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: max(count, 1))
        CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: timings.count, arrayToFill: &timings, entriesNeededOut: &count)
        let shift = CMTimeSubtract(time, timings[0].presentationTimeStamp)
        for index in timings.indices {
            timings[index].presentationTimeStamp = CMTimeAdd(timings[index].presentationTimeStamp, shift)
            if timings[index].decodeTimeStamp.isValid {
                timings[index].decodeTimeStamp = CMTimeAdd(timings[index].decodeTimeStamp, shift)
            }
        }
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault, sampleBuffer: sample,
                                             sampleTimingEntryCount: timings.count, sampleTimingArray: &timings,
                                             sampleBufferOut: &copy)
        return copy
    }

    /// Maps ReplayKit's per-sample orientation attachment onto a track transform.
    /// Buffers usually arrive already upright in the interface orientation; when they arrive in
    /// the sensor's native orientation the transform rotates them.
    private static func videoTransform(for sample: CMSampleBuffer) -> CGAffineTransform {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]],
              let raw = attachments.first?[RPVideoSampleOrientationKey as CFString] as? NSNumber,
              let orientation = CGImagePropertyOrientation(rawValue: raw.uint32Value) else {
            return .identity
        }
        switch orientation {
        case .down, .downMirrored:
            return CGAffineTransform(rotationAngle: .pi)
        case .left, .leftMirrored:
            return CGAffineTransform(rotationAngle: -.pi / 2)
        case .right, .rightMirrored:
            return CGAffineTransform(rotationAngle: .pi / 2)
        default:
            return .identity
        }
    }
}

// MARK: - Export & Files

/// Cuts the selected range out of a run recording into a shareable mp4, and owns temp file cleanup.
public enum HighlightExporter {
    /// Exports `range` of the recording to `<runID>-clip.mp4` next to it.
    public static func exportClip(
        from recording: HighlightRecording,
        range: HighlightSelection,
        progress: @escaping @MainActor (Double) -> Void = { _ in },
        completion: @escaping @MainActor (URL?, TimeInterval) -> Void
    ) {
        let asset = AVURLAsset(url: recording.url)
        let output = recording.url.deletingLastPathComponent()
            .appendingPathComponent(recording.url.deletingPathExtension().lastPathComponent + "-clip.mp4")
        try? FileManager.default.removeItem(at: output)
        let start = max(0, range.start)
        let end = min(recording.duration, max(range.end, start + 0.5))
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            DispatchQueue.main.async { completion(nil, 0) }
            return
        }
        session.outputURL = output
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        end: CMTime(seconds: end, preferredTimescale: 600))
        // Poll export progress on the main queue; the timer stops itself when the export ends.
        DispatchQueue.main.async {
            let timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { timer in
                let value = Double(session.progress)
                let running = session.status == .waiting || session.status == .exporting
                MainActor.assumeIsolated { progress(value) }
                if !running { timer.invalidate() }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
        session.exportAsynchronously {
            let ok = session.status == .completed
            DispatchQueue.main.async { completion(ok ? output : nil, ok ? end - start : 0) }
        }
    }

    /// A thumbnail from the clip for the result card.
    public static func thumbnail(for url: URL, completion: @escaping @MainActor (UIImage?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 480)
            let image = (try? generator.copyCGImage(at: CMTime(seconds: 0.4, preferredTimescale: 600), actualTime: nil))
                .map { UIImage(cgImage: $0) }
            DispatchQueue.main.async { completion(image) }
        }
    }

    /// Deletes every temp run recording and exported clip. Saved Photos copies are untouched
    /// because they live outside the app's temp directory.
    public static func deleteAllTempFiles() {
        let directory = HighlightRecorder.runsDirectory
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
