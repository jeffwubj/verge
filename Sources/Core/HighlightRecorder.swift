import AVFoundation
import CoreMedia
import Foundation
import SpriteKit
import UIKit
#if DEBUG
import os
#endif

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

/// Records a run by snapshotting the game's own SpriteKit scene and tapping the game's
/// own audio mix, then writes H.264 + AAC to a temp mp4.
///
/// This never uses ReplayKit or any screen-capture API, so iOS shows no recording prompt and
/// no recording indicator: the app only reads pixels and samples it produced itself. Gameplay
/// capture asks SpriteKit for a scene texture on the main thread and turns that texture into
/// pixels off the main thread. Frames are taken at `targetFrameRate` and skipped while the
/// previous one is still being encoded, which keeps at most one native snapshot in memory.
///
/// Time base: every frame and audio buffer is placed on a *recording clock* that starts at zero
/// with the first video frame and does not advance while the game is paused. Paused frames and
/// buffers are dropped, so audio and video stay in sync and the pause menu never appears.
///
/// Threading: the display link and scene snapshot run on the main thread; pixel readback and
/// downscale run on a private capture queue; audio taps arrive on the audio thread; writer work
/// happens on a private serial queue. The public API is main-thread only apart from
/// `recordingTime()`, which any thread may call.
public final class HighlightRecorder: NSObject, @unchecked Sendable {
#if DEBUG
    private static let perfLog = Logger(subsystem: "net.hyperpurity.offtheclock", category: "capture-perf")
#endif
    public static let maxRunDuration: TimeInterval = 600
    public static let minimumFreeBytes: Int64 = 500 * 1024 * 1024
    public static let targetFrameRate: Double = 10
    /// Longest edge of the recorded frame in pixels; bigger screens are scaled down.
    /// 1280 px (720p landscape) keeps pixel art and rooftop motion crisp while cutting
    /// pixel readback, scaling, and H.264 encode work by >2x versus 1080p so gameplay stays smooth.
    public static let maxFrameEdge: CGFloat = 1280
    static let captureBudgetMs: Double = 6
    /// Capture rate used after a few slow draws, so recording continues without stealing the frame.
    static let reducedFrameRate: Double = 6
    /// Skip the opening beat: the first window snapshot was landing as a 50ms hitch at run start.
    private static let captureWarmup: TimeInterval = 0.7
    public static let videoBitRate = 8_000_000
    public static let audioBitRate = 128_000
    /// Shared RGB space for frame scaling. Created once; `CGColorSpaceCreateDeviceRGB()` per frame is wasted work.
    private static let rgbColorSpace = CGColorSpaceCreateDeviceRGB()

    /// Directory holding every temp run file and exported clip.
    public static var runsDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("highlight-runs", isDirectory: true)
    }

    // MARK: Settings

    private static let enabledKey = "verge.highlight.enabled"

    /// Set once the player flips the title-screen switch. Until then the saved flag is not a choice.
    private static let chosenKey = "verge.highlight.chosen"

    /// Player setting from the title screen. On until the player turns it off.
    /// A slow capture lowers the recording rate; it does not turn this setting off.
    public static var isEnabled: Bool {
        get {
            let defaults = UserDefaults.standard
            // An earlier build stored "off" when capture was slow, using this same key.
            // That was not the player turning recording off, so the first launch after
            // the update turns it back on. A later choice is kept.
            if defaults.object(forKey: chosenKey) == nil {
                defaults.set(true, forKey: chosenKey)
                defaults.set(true, forKey: enabledKey)
                return true
            }
            if defaults.object(forKey: enabledKey) == nil { return true }
            return defaults.bool(forKey: enabledKey)
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(true, forKey: chosenKey)
            defaults.set(newValue, forKey: enabledKey)
        }
    }

    /// Free space check before a run. Unknown capacity does not block recording.
    public static func hasEnoughFreeSpace() -> Bool {
        let values = try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return free >= minimumFreeBytes
    }

    // MARK: Time base (shared across threads)

    private let clockLock = NSLock()
    /// `CACurrentMediaTime` of the first captured video frame; nil until one is drawn.
    private var firstFrameHostTime: TimeInterval?
    /// Host time the current pause began, if paused.
    private var pauseBeganHostTime: TimeInterval?
    /// Total paused seconds already finished.
    private var pausedTotal: TimeInterval = 0
    /// Last recording time a frame was written at, so events never run past the video.
    private var lastSampleTime: TimeInterval = 0

    /// Maps a host time onto the recording clock. Frozen while paused; paused spans are removed.
    private func mapToClock(_ host: TimeInterval) -> TimeInterval? {
        clockLock.lock()
        defer { clockLock.unlock() }
        guard let first = firstFrameHostTime else { return nil }
        let reference = min(host, pauseBeganHostTime ?? host)
        return max(0, reference - first - pausedTotal)
    }

    /// Current time on the recording clock. Frozen while paused. Any thread.
    public func recordingTime(now: TimeInterval = CACurrentMediaTime()) -> TimeInterval {
        mapToClock(now) ?? 0
    }

    /// True while `host` falls inside the current pause.
    private func isPaused(at host: TimeInterval) -> Bool {
        clockLock.lock()
        defer { clockLock.unlock() }
        guard let began = pauseBeganHostTime else { return false }
        return host >= began
    }

    // MARK: State (main thread)

    private let writerQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.highlight-writer", qos: .utility)
    /// Pixel readback happens here at utility priority so capture never preempts gameplay rendering or audio.
    private let captureQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.highlight-capture", qos: .utility)
    private var isCapturing = false
    private var isPausedCapture = false
    private var outputURL: URL?
    private var cappedOut = false
    private var displayLink: CADisplayLink?
    private weak var captureWindow: UIWindow?
    /// SpriteKit view inside the window. Snapshotting it skips the SwiftUI overlay pass.
    private weak var captureView: SKView?
    /// Gameplay frames are the SpriteKit snapshot only. Drawing the SwiftUI HUD on top
    /// cost 140ms a frame. The result card is the one stretch that needs the overlay.
    public var capturesResultCard = false
    private var captureBeganHostTime: TimeInterval = 0
    /// Pixel size of recorded frames, fixed by the first frame.
    private var frameSize = CGSize.zero
    /// Set while a captured frame waits to be encoded, so the next tick skips instead of queueing.
    private let busyLock = NSLock()
    private var encoderBusy = false
    /// Current capture rate. Drops to `reducedFrameRate` after repeated slow draws,
    /// and climbs back to `targetFrameRate` only after a sustained cheap streak.
    private var captureRate = HighlightCaptureRateController()
    /// Called on the main thread when window capture would make gameplay stutter.
    /// Slow capture now lowers the recording rate instead of calling this.
    public var onPerformanceDrop: (() -> Void)?

    // Writer state, touched only on `writerQueue`.
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var pixelAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var audioInput: AVAssetWriterInput?
    private var audioFormat: AVAudioFormat?
    private var sessionStarted = false
    private var lastWrittenVideoPTS = CMTime.invalid
    private var lastWrittenAudioEnd = CMTime.invalid
    private var writerFailed = false
    private var reachedCap = false

    public override init() { super.init() }

    // MARK: Capture

    /// Starts capture for `runID`. Calls `completion` on the main queue with a skip reason, or nil on success.
    public func start(runID: String, completion: @escaping @MainActor (HighlightSkipReason?) -> Void) {
        guard !isCapturing else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        guard let window = Self.activeWindow(), window.bounds.width > 1, window.bounds.height > 1 else {
            DispatchQueue.main.async { completion(.captureUnavailable) }
            return
        }
        // Wait for any cleanup still deleting the previous run, or it could remove this file
        // just as the writer creates it ("Cannot create file").
        HighlightExporter.waitForPendingCleanup()
        let url = Self.runsDirectory.appendingPathComponent("\(runID).mp4")
        try? FileManager.default.createDirectory(at: Self.runsDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: url)

        resetState()
        outputURL = url
        captureWindow = window
        captureView = Self.spriteView(in: window)
        capturesResultCard = false
        captureBeganHostTime = CACurrentMediaTime()
        frameSize = Self.frameSize(for: window)
        isCapturing = true
        isPausedCapture = false
        captureRate = HighlightCaptureRateController()

        let link = CADisplayLink(target: self, selector: #selector(displayLinkFired(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: Float(Self.reducedFrameRate),
            maximum: Float(Self.targetFrameRate),
            preferred: Float(Self.targetFrameRate)
        )
        link.add(to: .main, forMode: .common)
        displayLink = link

        MainActor.assumeIsolated {
            AudioManager.shared.beginHighlightAudioTap { [weak self] buffer, hostSeconds in
                self?.handleAudio(buffer, hostSeconds: hostSeconds)
            }
        }
        DispatchQueue.main.async { completion(nil) }
    }

    /// Freezes the recording clock and drops frames and audio until `resume()`.
    public func pause() {
        guard isCapturing else { return }
        isPausedCapture = true
        clockLock.lock()
        if pauseBeganHostTime == nil, firstFrameHostTime != nil {
            pauseBeganHostTime = CACurrentMediaTime()
        }
        clockLock.unlock()
    }

    public func resume() {
        guard isCapturing else { return }
        let now = CACurrentMediaTime()
        clockLock.lock()
        if let began = pauseBeganHostTime {
            pausedTotal += max(0, now - began)
            pauseBeganHostTime = nil
        }
        clockLock.unlock()
        isPausedCapture = false
    }

    /// Stops capture and finishes the file. Calls `completion` on the main queue with the
    /// recording, or nil when nothing playable was written.
    public func stop(completion: @escaping @MainActor (HighlightRecording?) -> Void) {
        guard isCapturing else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        isCapturing = false
        stopCaptureSources()
        let url = outputURL
        writerQueue.async { [weak self] in
            let result = self?.finishWriting(url: url)
            DispatchQueue.main.async { completion(result ?? nil) }
        }
    }

    /// Stops capture and deletes the file (quit to menu, restart).
    public func discard() {
        let url = outputURL
        let wasCapturing = isCapturing
        isCapturing = false
        if wasCapturing { stopCaptureSources() }
        writerQueue.async { [weak self] in
            self?.writer?.cancelWriting()
            self?.clearWriter()
            if let url { try? FileManager.default.removeItem(at: url) }
        }
    }

    private func stopCaptureSources() {
        displayLink?.invalidate()
        displayLink = nil
        captureWindow = nil
        MainActor.assumeIsolated {
            AudioManager.shared.endHighlightAudioTap()
        }
    }

    // MARK: Video frames (main thread)

    @objc private func displayLinkFired(_ link: CADisplayLink) {
        guard isCapturing, !isPausedCapture, let window = captureWindow else { return }
        if CACurrentMediaTime() - captureBeganHostTime < Self.captureWarmup { return }
        // The run can start before SwiftUI has attached the SpriteKit view. Look again
        // until it is in the window, otherwise every frame falls back to drawHierarchy.
        if captureView?.window == nil {
            captureView = Self.spriteView(in: window)
        }
        busyLock.lock()
        let busy = encoderBusy
        busyLock.unlock()
        guard !busy else {
            return
        }

        // Timestamp when the frame is grabbed, which is what the clip shows.
        let host = CACurrentMediaTime()
        let drawStart = host
        let size = frameSize

        // The result card is SwiftUI, so that short tail still has to read the window
        // on the main thread. Gameplay only asks SpriteKit for a snapshot texture here;
        // turning that texture into pixels happens off the main thread.
        if capturesResultCard || captureView?.scene == nil {
            guard let image = Self.draw(window: window, spriteView: captureView, pixelSize: size, includeOverlays: capturesResultCard)?.copy() else { return }
            let drawMs = (CACurrentMediaTime() - drawStart) * 1000
            noteCaptureCost(drawMs, link: link)
            finishCapture(image: image, host: host, size: size)
            return
        }

        guard let scene = captureView?.scene,
              let texture = captureView?.texture(from: scene) else { return }
        let drawMs = (CACurrentMediaTime() - drawStart) * 1000
        #if DEBUG
        if drawMs > 6 {
            Self.perfLog.notice("[CAPTURE] main=\(drawMs, format: .fixed(precision: 1))ms snapshot")
        }
        #endif
        noteCaptureCost(drawMs, link: link)

        clockLock.lock()
        if firstFrameHostTime == nil { firstFrameHostTime = host }
        clockLock.unlock()
        guard let seconds = mapToClock(host) else { return }

        busyLock.lock(); encoderBusy = true; busyLock.unlock()
        captureQueue.async { [weak self] in
            // cgImage() waits for the GPU. Doing that here keeps the wait off gameplay.
            autoreleasepool {
                let readStart = CACurrentMediaTime()
                let image = texture.cgImage()
                #if DEBUG
                let readMs = (CACurrentMediaTime() - readStart) * 1000
                if readMs > 6 {
                    Self.perfLog.notice("[CAPTURE] readback=\(readMs, format: .fixed(precision: 1))ms size=\(image.width)x\(image.height)")
                }
                #endif
                // Draw directly into the writer's CVPixelBuffer in a single pass instead of
                // allocating an intermediate full-frame bitmap + CGImage copy.
                self?.writerQueue.async {
                    autoreleasepool {
                        self?.writeVideo(image: image, seconds: seconds, size: size)
                    }
                    guard let self else { return }
                    self.busyLock.lock(); self.encoderBusy = false; self.busyLock.unlock()
                }
            }
        }
    }

    private func noteCaptureCost(_ drawMs: Double, link: CADisplayLink) {
        guard captureRate.note(costMs: drawMs) else { return }
        // Keep the clip. Capturing less often costs the game less than throwing the run away.
        // Recovery waits for a long cheap streak so a single fast frame cannot bounce the rate.
        if captureRate.frameRate <= Self.reducedFrameRate {
            let rate = Float(Self.reducedFrameRate)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        } else {
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(Self.reducedFrameRate),
                maximum: Float(Self.targetFrameRate),
                preferred: Float(Self.targetFrameRate)
            )
        }
    }

    private func finishCapture(image: CGImage, host: TimeInterval, size: CGSize) {
        clockLock.lock()
        if firstFrameHostTime == nil { firstFrameHostTime = host }
        clockLock.unlock()
        guard let seconds = mapToClock(host) else { return }

        busyLock.lock(); encoderBusy = true; busyLock.unlock()
        writerQueue.async { [weak self] in
            autoreleasepool {
                self?.writeVideo(image: image, seconds: seconds, size: size)
            }
            guard let self else { return }
            self.busyLock.lock(); self.encoderBusy = false; self.busyLock.unlock()
        }
    }

    /// Draws the game into a BGRA image of `pixelSize`.
    /// Snapshotting the SpriteKit view avoids re-rendering the SwiftUI HUD, which was
    /// costing 20–90ms on the main thread. The HUD is drawn on top only when it can be
    /// separated from the game view; otherwise the game frame is kept.
    #if DEBUG
    private static var lastTextureMs: Double = 0
    private static var lastOverlayMs: Double = 0
    #endif

    private static func draw(window: UIWindow, spriteView: SKView?, pixelSize: CGSize, includeOverlays: Bool) -> CGImage? {
        let bounds = window.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = pixelSize.width / bounds.width
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: bounds.size, format: format)
        if let spriteView, spriteView.bounds.width > 1, spriteView.scene != nil {
            // `texture(from:)` plus `cgImage()` read the full scene back from the GPU and
            // cost ~100ms on the main thread. Drawing the view that is already on screen
            // into the small frame stays inside the capture budget.
            let frame = spriteView.convert(spriteView.bounds, to: window)
            let texStart = CACurrentMediaTime()
            let image = renderer.image { ctx in
                UIColor.black.setFill()
                ctx.fill(bounds)
                spriteView.drawHierarchy(in: frame, afterScreenUpdates: false)
            }
            #if DEBUG
            lastTextureMs = (CACurrentMediaTime() - texStart) * 1000
            #endif
            let overlayStart = CACurrentMediaTime()
            if includeOverlays {
                // The result card is frozen gameplay, so one window draw is enough to keep the card.
                let card = renderer.image { _ in
                    window.drawHierarchy(in: bounds, afterScreenUpdates: false)
                }
                #if DEBUG
                lastOverlayMs = (CACurrentMediaTime() - overlayStart) * 1000
                #endif
                return card.cgImage ?? image.cgImage
            }
            #if DEBUG
            lastOverlayMs = 0
            #endif
            return image.cgImage
        }
        #if DEBUG
        lastTextureMs = -1
        lastOverlayMs = -1
        #endif
        // `afterScreenUpdates: false` reads the frame already on screen instead of forcing a layout.
        let image = renderer.image { _ in
            window.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
        return image.cgImage
    }

    private static func spriteView(in view: UIView) -> SKView? {
        if let skView = view as? SKView { return skView }
        for subview in view.subviews {
            if let found = spriteView(in: subview) { return found }
        }
        return nil
    }

    /// Even pixel dimensions that fit inside `maxFrameEdge`, keeping the window's aspect ratio.
    static func frameSize(for window: UIWindow) -> CGSize {
        frameSize(bounds: window.bounds.size, nativeScale: window.screen.scale, maxEdge: maxFrameEdge)
    }

    static func frameSize(bounds: CGSize, nativeScale: CGFloat, maxEdge: CGFloat) -> CGSize {
        let longestPoints = max(bounds.width, bounds.height)
        let scale = min(nativeScale, maxEdge / max(longestPoints, 1))
        let width = (Int(bounds.width * scale) / 2) * 2
        let height = (Int(bounds.height * scale) / 2) * 2
        return CGSize(width: max(width, 2), height: max(height, 2))
    }

    /// Downscales `image` to `size` with high-quality filtering. Returns nil if a bitmap cannot be created.
    static func scaledImage(_ image: CGImage, to size: CGSize) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        guard width > 0, height > 0 else { return nil }
        if image.width == width, image.height == height { return image }
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: rgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private static func activeWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    // MARK: Audio (audio thread)

    private func handleAudio(_ buffer: AVAudioPCMBuffer, hostSeconds: TimeInterval) {
        guard buffer.frameLength > 0 else { return }
        // A buffer spans `duration` seconds ending at delivery; place it by its start.
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate
        let startHost = hostSeconds - duration
        guard !isPaused(at: hostSeconds), let seconds = mapToClock(startHost) else { return }
        guard let copy = Self.copy(buffer) else { return }
        writerQueue.async { [weak self] in
            self?.writeAudio(buffer: copy, seconds: seconds)
        }
    }

    /// Deep copy, because the tap reuses its buffer after the callback returns.
    private static func copy(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return nil }
        copy.frameLength = buffer.frameLength
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        if let source = buffer.floatChannelData, let destination = copy.floatChannelData {
            let count = buffer.format.isInterleaved ? 1 : channels
            let samples = buffer.format.isInterleaved ? frames * channels : frames
            for channel in 0..<count {
                destination[channel].update(from: source[channel], count: samples)
            }
            return copy
        }
        if let source = buffer.int16ChannelData, let destination = copy.int16ChannelData {
            let count = buffer.format.isInterleaved ? 1 : channels
            let samples = buffer.format.isInterleaved ? frames * channels : frames
            for channel in 0..<count {
                destination[channel].update(from: source[channel], count: samples)
            }
            return copy
        }
        return nil
    }

    // MARK: Writing (writer queue)

    private func writeVideo(image: CGImage, seconds: TimeInterval, size: CGSize) {
        guard !writerFailed, let url = outputURL else { return }
        if writer == nil {
            setUpWriter(url: url, size: size)
        }
        guard let writer, let videoInput, let pixelAdaptor else { return }
        guard writer.status == .writing else {
            if writer.status == .failed { writerFailed = true }
            return
        }
        if seconds > Self.maxRunDuration {
            if !reachedCap {
                reachedCap = true
                DispatchQueue.main.async { [weak self] in self?.cappedOut = true }
            }
            return
        }
        if lastWrittenVideoPTS.isValid,
           seconds - CMTimeGetSeconds(lastWrittenVideoPTS) < (1.0 / Self.targetFrameRate) * 0.5 {
            return
        }
        guard videoInput.isReadyForMoreMediaData, let pool = pixelAdaptor.pixelBufferPool else { return }
        var pixelBuffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer)
        guard let pixelBuffer else { return }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: CVPixelBufferGetWidth(pixelBuffer),
            height: CVPixelBufferGetHeight(pixelBuffer),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: Self.rgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        let targetWidth = Int(size.width)
        let targetHeight = Int(size.height)
        context?.interpolationQuality = (image.width == targetWidth && image.height == targetHeight) ? .none : .medium
        context?.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        guard context != nil else { return }

        let pts = CMTime(seconds: seconds, preferredTimescale: 600)
        if pixelAdaptor.append(pixelBuffer, withPresentationTime: pts) {
            lastWrittenVideoPTS = pts
            if !sessionStarted { sessionStarted = true }
            clockLock.lock()
            lastSampleTime = max(lastSampleTime, seconds)
            clockLock.unlock()
        } else {
            writerFailed = true
        }
    }

    private func writeAudio(buffer: AVAudioPCMBuffer, seconds: TimeInterval) {
        guard !writerFailed, sessionStarted, let writer, writer.status == .writing,
              let audioInput, let audioFormat else { return }
        guard buffer.format == audioFormat else { return }
        var start = CMTime(seconds: seconds, preferredTimescale: CMTimeScale(audioFormat.sampleRate))
        // Keep the audio timeline monotonic; small tap jitter must not overlap the previous buffer.
        if lastWrittenAudioEnd.isValid, CMTimeCompare(start, lastWrittenAudioEnd) < 0 {
            let gap = CMTimeGetSeconds(CMTimeSubtract(lastWrittenAudioEnd, start))
            guard gap < 0.1 else { return }
            start = lastWrittenAudioEnd
        }
        // Audio that starts before the first video frame has no place on the timeline.
        guard CMTimeCompare(start, .zero) >= 0 else { return }
        guard let sample = Self.sampleBuffer(from: buffer, at: start) else { return }
        guard audioInput.isReadyForMoreMediaData else { return }
        if audioInput.append(sample) {
            let frames = CMTime(value: CMTimeValue(buffer.frameLength), timescale: CMTimeScale(audioFormat.sampleRate))
            lastWrittenAudioEnd = CMTimeAdd(start, frames)
        }
        // Audio failures do not fail the recording; a silent clip is still useful.
    }

    private func setUpWriter(url: URL, size: CGSize) {
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
            writer.shouldOptimizeForNetworkUse = true
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height),
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: Self.videoBitRate,
                    AVVideoExpectedSourceFrameRateKey: Int(Self.targetFrameRate),
                    AVVideoMaxKeyFrameIntervalKey: Int(Self.targetFrameRate) * 2,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]
            let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            video.expectsMediaDataInRealTime = true
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height)
            ])

            let format = AudioManager.highlightAudioFormat
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: Int(format.channelCount),
                AVEncoderBitRateKey: Self.audioBitRate
            ]
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audio.expectsMediaDataInRealTime = true

            guard writer.canAdd(video), writer.canAdd(audio) else { writerFailed = true; return }
            writer.add(video)
            writer.add(audio)
            guard writer.startWriting() else {
                writerFailed = true
                return
            }
            writer.startSession(atSourceTime: .zero)
            self.writer = writer
            self.videoInput = video
            self.pixelAdaptor = adaptor
            self.audioInput = audio
            self.audioFormat = format
        } catch {
            writerFailed = true
        }
    }

    /// Writer queue. Finishes the file and reports it when playable.
    private func finishWriting(url: URL?) -> HighlightRecording? {
        defer { clearWriter() }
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
        return HighlightRecording(url: url, duration: duration, isPartial: writerFailed)
    }

    private func clearWriter() {
        writer = nil
        videoInput = nil
        pixelAdaptor = nil
        audioInput = nil
        audioFormat = nil
    }

    private func resetState() {
        clockLock.lock()
        firstFrameHostTime = nil
        pauseBeganHostTime = nil
        pausedTotal = 0
        lastSampleTime = 0
        clockLock.unlock()
        busyLock.lock(); encoderBusy = false; busyLock.unlock()
        cappedOut = false
        writerQueue.async {
            self.clearWriter()
            self.sessionStarted = false
            self.lastWrittenVideoPTS = .invalid
            self.lastWrittenAudioEnd = .invalid
            self.writerFailed = false
            self.reachedCap = false
        }
        // The first frame can arrive within milliseconds of `start`, before a queued reset would run,
        // and the stale reset would then throw away the writer that frame just created.
        writerQueue.sync {}
    }

    /// True once the 10 minute cap was reached. Read on the main thread.
    public var didReachCap: Bool { cappedOut }

    // MARK: Helpers

    /// Wraps a PCM buffer as a sample buffer with its own copy of the audio data.
    private static func sampleBuffer(from buffer: AVAudioPCMBuffer, at time: CMTime) -> CMSampleBuffer? {
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(buffer.format.sampleRate)),
            presentationTimeStamp: time,
            decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        let createStatus = CMSampleBufferCreate(
            allocator: kCFAllocatorDefault,
            dataBuffer: nil,
            dataReady: false,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: buffer.format.formatDescription,
            sampleCount: CMItemCount(buffer.frameLength),
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 0,
            sampleSizeArray: nil,
            sampleBufferOut: &sample
        )
        guard createStatus == noErr, let sample else { return nil }
        let setStatus = CMSampleBufferSetDataBufferFromAudioBufferList(
            sample,
            blockBufferAllocator: kCFAllocatorDefault,
            blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: 0,
            bufferList: buffer.audioBufferList
        )
        guard setStatus == noErr else { return nil }
        return sample
    }
}

/// Main-thread capture-rate stepper. Slow frames drop to the reduced rate; recovery needs a
/// long cheap streak so the recorder does not oscillate and steal gameplay frames.
struct HighlightCaptureRateController: Equatable {
    static let slowCaptureLimit = 3
    static let recoverCaptureLimit = 30
    static let recoverBudgetMs = 6.0

    private(set) var frameRate = HighlightRecorder.targetFrameRate
    private var consecutiveSlowCaptures = 0
    private var consecutiveFastCaptures = 0

    /// Returns true when `frameRate` changed.
    mutating func note(costMs: Double) -> Bool {
        if frameRate > HighlightRecorder.reducedFrameRate {
            consecutiveSlowCaptures = costMs > HighlightRecorder.captureBudgetMs ? consecutiveSlowCaptures + 1 : 0
            consecutiveFastCaptures = 0
            guard consecutiveSlowCaptures >= Self.slowCaptureLimit else { return false }
            frameRate = HighlightRecorder.reducedFrameRate
            consecutiveSlowCaptures = 0
            return true
        }

        consecutiveFastCaptures = costMs <= Self.recoverBudgetMs ? consecutiveFastCaptures + 1 : 0
        consecutiveSlowCaptures = 0
        guard consecutiveFastCaptures >= Self.recoverCaptureLimit else { return false }
        frameRate = HighlightRecorder.targetFrameRate
        consecutiveFastCaptures = 0
        return true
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
        let work = DispatchWorkItem { try? FileManager.default.removeItem(at: directory) }
        cleanupLock.lock()
        pendingCleanup = work
        cleanupLock.unlock()
        cleanupQueue.async(execute: work)
    }

    /// Blocks until a queued cleanup has finished, so a new recording never races its deletion.
    public static func waitForPendingCleanup() {
        cleanupLock.lock()
        let work = pendingCleanup
        cleanupLock.unlock()
        work?.wait()
    }

    private static let cleanupQueue = DispatchQueue(label: "net.hyperpurity.offtheclock.highlight-cleanup", qos: .utility)
    private static let cleanupLock = NSLock()
    nonisolated(unsafe) private static var pendingCleanup: DispatchWorkItem?
}
