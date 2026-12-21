import Foundation
import SpriteKit
import UIKit

/// Caps decorative transient VFX and honors the system Reduce Motion setting.
///
/// Gameplay telegraphs stay on: runner pose, dash tint, slide silhouette, flight
/// overlays, warning color, and hazard-read particles at a reduced count.
/// Decorative motion (speed lines, expanding rings, high-frequency blinks,
/// extra trail skins) is thinned or held steady when Reduce Motion is enabled.
@MainActor
public enum MotionEffectsPolicy {
    /// Scene-graph name used to count live decorative nodes without scanning art.
    public static let transientNodeName = "fx.transient"

    /// Test seam. `nil` reads `UIAccessibility.isReduceMotionEnabled`.
    public static var reduceMotionOverride: Bool?

    /// Always-on live cap so stacked bursts cannot flood the parent layer.
    public static let defaultLiveTransientCap = 80
    /// Tighter live cap while Reduce Motion is on.
    public static let reducedMotionLiveTransientCap = 32

    public static var prefersReducedMotion: Bool {
        reduceMotionOverride ?? UIAccessibility.isReduceMotionEnabled
    }

    public static var maxLiveTransientNodes: Int {
        prefersReducedMotion ? reducedMotionLiveTransientCap : defaultLiveTransientCap
    }

    public static var allowsDecorativeTrails: Bool { !prefersReducedMotion }
    public static var allowsSpeedLines: Bool { !prefersReducedMotion }
    public static var allowsExpandingRings: Bool { !prefersReducedMotion }
    public static var allowsFullBodySpin: Bool { !prefersReducedMotion }
    public static var allowsParticleSpin: Bool { !prefersReducedMotion }

    /// Scales a requested burst size. Default play keeps the authored count.
    public static func scaledParticleCount(_ requested: Int, minimum: Int = 1) -> Int {
        guard requested > 0 else { return 0 }
        if prefersReducedMotion {
            let reduced = Int((Double(requested) * 0.4).rounded(.up))
            return max(minimum, reduced)
        }
        return requested
    }

    /// Lengthens repeating spawn intervals when Reduce Motion is on.
    public static func spawnInterval(_ base: TimeInterval) -> TimeInterval {
        prefersReducedMotion ? base * 2.5 : base
    }

    /// High-frequency blink used for invulnerability and flight warnings.
    /// Reduce Motion holds a mid alpha so the state stays readable without strobing.
    public static func blinkAlpha(timer: TimeInterval, frequency: Double, dimmed: CGFloat) -> CGFloat {
        if prefersReducedMotion {
            return dimmed + (1.0 - dimmed) * 0.5
        }
        return sin(timer * frequency) > 0 ? dimmed : 1.0
    }

    public static func liveTransientCount(in parent: SKNode) -> Int {
        var count = 0
        for child in parent.children where child.name == transientNodeName {
            count += 1
        }
        return count
    }

    public static func remainingBudget(in parent: SKNode) -> Int {
        max(0, maxLiveTransientNodes - liveTransientCount(in: parent))
    }

    public static func canSpawn(in parent: SKNode, additional: Int = 1) -> Bool {
        remainingBudget(in: parent) >= additional
    }

    public static func markTransient(_ node: SKNode) {
        node.name = transientNodeName
    }

    /// Adds `node` to `parent` when the live budget allows. Returns whether it was attached.
    @discardableResult
    public static func attachTransient(_ node: SKNode, to parent: SKNode) -> Bool {
        guard canSpawn(in: parent) else { return false }
        markTransient(node)
        parent.addChild(node)
        return true
    }

    /// Clears the test override so later cases read the system setting.
    public static func resetForTesting() {
        reduceMotionOverride = nil
    }
}
