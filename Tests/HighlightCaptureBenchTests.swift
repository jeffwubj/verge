import SpriteKit
import UIKit
import XCTest
@testable import Verge

/// Simulator timings for the highlight capture paths. These numbers are evidence,
/// not pass/fail gates: device GPU readback is expected to cost more.
final class HighlightCaptureBenchTests: XCTestCase {
    func testLiveSceneCapturePathTimingsOnSimulator() throws {
        guard let found = Self.waitForLiveScene(timeout: 4) else {
            throw XCTSkip("Live SKView was not attached in the test host")
        }
        let window = found.window
        let view = found.view
        let scene = try XCTUnwrap(view.scene, "Live scene missing")
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))

        var snapshotSize = CGSize.zero
        let snapshotMs = medianMs(samples: 8) {
            _ = view.texture(from: scene)
        }
        let readbackMs = medianMs(samples: 6) {
            if let texture = view.texture(from: scene) {
                let image = texture.cgImage()
                snapshotSize = CGSize(width: image.width, height: image.height)
            }
        }
        let draw360 = drawHierarchyMs(view: view, longestEdge: 360)
        let draw480 = drawHierarchyMs(view: view, longestEdge: 480)
        let draw540 = drawHierarchyMs(view: view, longestEdge: 540)
        let draw640 = drawHierarchyMs(view: view, longestEdge: 640)

        var scaleMs = 0.0
        var scaledSize = CGSize.zero
        if let texture = view.texture(from: scene) {
            let image = texture.cgImage()
            snapshotSize = CGSize(width: image.width, height: image.height)
            scaledSize = frameSize(bounds: window.bounds.size, maxEdge: HighlightRecorder.maxFrameEdge, nativeScale: window.screen.scale)
            scaleMs = medianMs(samples: 8) {
                _ = scale(image, to: scaledSize)
            }
        }

        print("[BENCH] live window=\(Int(window.bounds.width))x\(Int(window.bounds.height)) view=\(Int(view.bounds.width))x\(Int(view.bounds.height)) scene=\(Int(scene.size.width))x\(Int(scene.size.height)) scale=\(view.contentScaleFactor)")
        print("[BENCH] texture(from:) main=\(fmt(snapshotMs))ms")
        print("[BENCH] texture+cgImage total=\(fmt(readbackMs))ms image=\(Int(snapshotSize.width))x\(Int(snapshotSize.height))")
        print("[BENCH] scaleNativeTo\(Int(HighlightRecorder.maxFrameEdge))=\(fmt(scaleMs))ms target=\(Int(scaledSize.width))x\(Int(scaledSize.height))")
        print("[BENCH] drawHierarchy 360=\(fmt(draw360.ms))ms blank=\(draw360.blank) size=\(draw360.size)")
        print("[BENCH] drawHierarchy 480=\(fmt(draw480.ms))ms blank=\(draw480.blank) size=\(draw480.size)")
        print("[BENCH] drawHierarchy 540=\(fmt(draw540.ms))ms blank=\(draw540.blank) size=\(draw540.size)")
        print("[BENCH] drawHierarchy 640=\(fmt(draw640.ms))ms blank=\(draw640.blank) size=\(draw640.size)")

        XCTAssertGreaterThan(snapshotSize.width, 1)
    }

    private func drawHierarchyMs(view: SKView, longestEdge: CGFloat) -> (ms: Double, blank: Bool, size: String) {
        let bounds = view.bounds
        var blank = true
        var size = "0x0"
        let ms = medianMs(samples: 6) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = longestEdge / max(bounds.width, bounds.height)
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: bounds.size, format: format)
            let image = renderer.image { ctx in
                UIColor.black.setFill()
                ctx.fill(bounds)
                view.drawHierarchy(in: bounds, afterScreenUpdates: false)
            }
            if let cg = image.cgImage {
                size = "\(cg.width)x\(cg.height)"
                blank = isMostlyBlack(cg)
            }
        }
        return (ms, blank, size)
    }

    private func frameSize(bounds: CGSize, maxEdge: CGFloat, nativeScale: CGFloat) -> CGSize {
        let longestPoints = max(bounds.width, bounds.height)
        let scale = min(nativeScale, maxEdge / max(longestPoints, 1))
        let width = (Int(bounds.width * scale) / 2) * 2
        let height = (Int(bounds.height * scale) / 2) * 2
        return CGSize(width: max(width, 2), height: max(height, 2))
    }

    private func scale(_ image: CGImage, to size: CGSize) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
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

    private func medianMs(samples: Int, _ work: () -> Void) -> Double {
        work()
        var values: [Double] = []
        for _ in 0..<samples {
            let start = CACurrentMediaTime()
            work()
            values.append((CACurrentMediaTime() - start) * 1000)
        }
        values.sort()
        return values[values.count / 2]
    }

    private func fmt(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    private static func waitForLiveScene(timeout: TimeInterval) -> (window: UIWindow, view: SKView)? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let window = activeWindow(), let view = spriteView(in: window), view.scene != nil, view.bounds.width > 1 {
                return (window, view)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        return nil
    }

    private static func activeWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first
    }

    private static func spriteView(in view: UIView) -> SKView? {
        if let skView = view as? SKView { return skView }
        for subview in view.subviews {
            if let found = spriteView(in: subview) { return found }
        }
        return nil
    }
}
