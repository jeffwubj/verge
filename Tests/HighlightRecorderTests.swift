import CoreGraphics
import XCTest
@testable import Verge

final class HighlightRecorderTests: XCTestCase {
    func testFrameSizeKeepsLandscapeAspectAndEvenEdges() {
        let size = HighlightRecorder.frameSize(
            bounds: CGSize(width: 874, height: 402),
            nativeScale: 3,
            maxEdge: HighlightRecorder.maxFrameEdge
        )
        XCTAssertEqual(size.width, 1920)
        XCTAssertEqual(size.height, 882)
        XCTAssertEqual(Int(size.width) % 2, 0)
        XCTAssertEqual(Int(size.height) % 2, 0)
        XCTAssertLessThanOrEqual(max(size.width, size.height), HighlightRecorder.maxFrameEdge)
        XCTAssertEqual(size.width / size.height, 874 / 402, accuracy: 0.02)
    }

    func testFrameSizeDoesNotUpscalePastNativePixels() {
        let size = HighlightRecorder.frameSize(
            bounds: CGSize(width: 320, height: 180),
            nativeScale: 2,
            maxEdge: 640
        )
        XCTAssertEqual(size.width, 640)
        XCTAssertEqual(size.height, 360)
    }

    func testFrameSizeHonorsAFormerLowerCap() {
        let size = HighlightRecorder.frameSize(
            bounds: CGSize(width: 874, height: 402),
            nativeScale: 3,
            maxEdge: 360
        )
        XCTAssertEqual(size.width, 360)
        XCTAssertEqual(size.height, 164)
    }

    func testScaledImageMatchesRequestedPixelSize() throws {
        let source = try XCTUnwrap(makeImage(width: 2088, height: 960, fill: (220, 40, 40)))
        let target = CGSize(width: 640, height: 294)
        let scaled = try XCTUnwrap(HighlightRecorder.scaledImage(source, to: target))
        XCTAssertEqual(scaled.width, 640)
        XCTAssertEqual(scaled.height, 294)
        XCTAssertFalse(isMostlyBlack(scaled))
    }

    func testScaledImageReturnsSameSizeWithoutCopyingEmptyOutput() throws {
        let source = try XCTUnwrap(makeImage(width: 640, height: 294, fill: (20, 180, 90)))
        let scaled = try XCTUnwrap(HighlightRecorder.scaledImage(source, to: CGSize(width: 640, height: 294)))
        XCTAssertEqual(scaled.width, source.width)
        XCTAssertEqual(scaled.height, source.height)
    }

    func testCaptureRateDropsAfterThreeSlowFramesAndDoesNotDropRecording() {
        var rate = HighlightCaptureRateController()
        XCTAssertEqual(rate.frameRate, HighlightRecorder.targetFrameRate)
        XCTAssertFalse(rate.note(costMs: 14))
        XCTAssertFalse(rate.note(costMs: 14))
        XCTAssertTrue(rate.note(costMs: 14))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.reducedFrameRate)
        XCTAssertFalse(rate.note(costMs: 14))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.reducedFrameRate)
    }

    func testCaptureRateIgnoresASingleSlowFrame() {
        var rate = HighlightCaptureRateController()
        XCTAssertFalse(rate.note(costMs: 14))
        XCTAssertFalse(rate.note(costMs: 4))
        XCTAssertFalse(rate.note(costMs: 14))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.targetFrameRate)
    }

    func testCaptureRateRecoversOnlyAfterALongCheapStreak() {
        var rate = HighlightCaptureRateController()
        _ = rate.note(costMs: 14)
        _ = rate.note(costMs: 14)
        XCTAssertTrue(rate.note(costMs: 14))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.reducedFrameRate)

        for _ in 0..<(HighlightCaptureRateController.recoverCaptureLimit - 1) {
            XCTAssertFalse(rate.note(costMs: 4))
        }
        XCTAssertEqual(rate.frameRate, HighlightRecorder.reducedFrameRate)
        XCTAssertTrue(rate.note(costMs: 4))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.targetFrameRate)
    }

    func testCaptureRateRecoveryRestartsAfterASlowFrame() {
        var rate = HighlightCaptureRateController()
        _ = rate.note(costMs: 14)
        _ = rate.note(costMs: 14)
        _ = rate.note(costMs: 14)

        for _ in 0..<10 {
            XCTAssertFalse(rate.note(costMs: 4))
        }
        XCTAssertFalse(rate.note(costMs: 9))
        for _ in 0..<(HighlightCaptureRateController.recoverCaptureLimit - 1) {
            XCTAssertFalse(rate.note(costMs: 4))
        }
        XCTAssertEqual(rate.frameRate, HighlightRecorder.reducedFrameRate)
        XCTAssertTrue(rate.note(costMs: 4))
        XCTAssertEqual(rate.frameRate, HighlightRecorder.targetFrameRate)
    }

    func testCaptureLimitsStayAtTheGameplaySafeRates() {
        XCTAssertEqual(HighlightRecorder.targetFrameRate, 15)
        XCTAssertEqual(HighlightRecorder.reducedFrameRate, 8)
        XCTAssertEqual(HighlightRecorder.captureBudgetMs, 12)
        XCTAssertEqual(HighlightRecorder.maxFrameEdge, 1920)
        XCTAssertEqual(HighlightRecorder.videoBitRate, 16_000_000)
    }

    private func makeImage(width: Int, height: Int, fill: (UInt8, UInt8, UInt8)) -> CGImage? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = fill.2
            pixels[i + 1] = fill.1
            pixels[i + 2] = fill.0
            pixels[i + 3] = 255
        }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    private func isMostlyBlack(_ image: CGImage) -> Bool {
        guard let data = image.dataProvider?.data, let ptr = CFDataGetBytePtr(data) else { return true }
        let count = min(CFDataGetLength(data), image.bytesPerRow * image.height)
        var lit = 0
        var i = 0
        while i + 2 < count {
            if ptr[i] > 8 || ptr[i + 1] > 8 || ptr[i + 2] > 8 { lit += 1 }
            i += 64
        }
        return lit < 4
    }
}
