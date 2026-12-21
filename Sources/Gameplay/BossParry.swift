import CoreGraphics
import Foundation
import SpriteKit
import UIKit

// MARK: - Rules

/// Pure rules for the endless-mode boss return-to-sender parry.
///
/// The boss still throws exactly one device per encounter. In endless runs the telegraph
/// marks that throw as returnable; meeting it with a fresh right-swipe dash sends it back
/// at the boss for one bonus. A dash that started too early still smashes it like before,
/// flight still smashes it, and ordinary avoidance stays safe. Daily runs keep the legacy
/// behaviour untouched: no parry, no cue, smash or death exactly as before.
public typealias BossContactOutcome = BossParryRules.Contact

public enum BossParryRules {
    /// What happens when the thrown device reaches the runner.
    public enum Contact: Equatable {
        /// Fresh dash in an endless run: the device flies back at the boss.
        case parried
        /// Dash or flight without a parry: the device breaks, as in legacy play.
        case smashed
        /// Unprotected contact: the runner is hit.
        case struck
    }

    /// A dash counts as a parry only if it began at most this long before contact.
    /// Dashing early enough that the window has passed keeps the old smash result.
    public static let parryDashWindow: TimeInterval = 0.14
    /// One-time salary bonus for a successful return.
    public static let bonusPay: Int = 10
    /// Flight time of the returned device back to the boss.
    public static let returnFlightDuration: TimeInterval = 0.34
    /// Frame step cap shared with the level simulation.
    static let maxStep: TimeInterval = 0.05
    /// Slack for float rounding so a dash exactly at the window edge still parries.
    static let windowEpsilon: TimeInterval = 0.0005

    /// Dash time already spent when `dashTimer` still reads `dashRemaining`.
    public static func dashElapsed(dashRemaining: TimeInterval) -> TimeInterval {
        max(0, GameConfig.dashDuration - dashRemaining)
    }

    /// Decides a contact. `parryEnabled` is false in daily runs.
    public static func contact(
        parryEnabled: Bool,
        isDashing: Bool,
        isFlying: Bool,
        dashRemaining: TimeInterval
    ) -> Contact {
        if parryEnabled, isDashing, !isFlying,
           dashElapsed(dashRemaining: dashRemaining) <= parryDashWindow + windowEpsilon {
            return .parried
        }
        if isDashing || isFlying { return .smashed }
        return .struck
    }
}

// MARK: - Return Flight

/// Straight, deterministic flight of a parried device from the contact point back to the boss.
struct BossParryReturnFlight: Equatable {
    let start: CGPoint
    let end: CGPoint
    let duration: TimeInterval
    private(set) var elapsed: TimeInterval = 0

    init(start: CGPoint, end: CGPoint, duration: TimeInterval = BossParryRules.returnFlightDuration) {
        self.start = start
        self.end = end
        self.duration = max(0.05, duration)
    }

    var isComplete: Bool { elapsed >= duration }

    /// Advances by `dt` (capped like the level step) and returns the new position.
    mutating func advance(dt: TimeInterval) -> CGPoint {
        elapsed = min(duration, elapsed + min(max(dt, 0), BossParryRules.maxStep))
        let t = CGFloat(elapsed / duration)
        // Ease out so the device leaves the runner fast and lands on the boss with a readable beat.
        let eased = 1 - (1 - t) * (1 - t)
        return CGPoint(
            x: start.x + (end.x - start.x) * eased,
            y: start.y + (end.y - start.y) * eased + sin(t * .pi) * 18
        )
    }
}

// MARK: - Encounter State

/// Parry state of the single boss encounter in flight. Owned by the scene's boss handlers.
@MainActor
final class BossParryEncounter {
    private(set) var boss: BossState?
    private(set) var parryEnabled = false
    private(set) var didParry = false
    private(set) var didAwardBonus = false
    private(set) var returnFlight: BossParryReturnFlight?

    var isReturning: Bool { returnFlight != nil }

    /// Boss roof reached and telegraph started. `parryEnabled` follows the run mode.
    func beginTelegraph(boss: BossState, parryEnabled: Bool) {
        clearVisuals()
        self.boss = boss
        self.parryEnabled = parryEnabled
        didParry = false
        didAwardBonus = false
        returnFlight = nil
        // The scene draws the telegraph cue itself so it can pass the city style.
    }

    /// Device left the boss's hand.
    func noteLaunch() {
        guard parryEnabled, let boss else { return }
        BossParryVisuals.markParryable(projectileNode: boss.projectileNode)
    }

    /// Starts the return flight. Returns `false` if this encounter already parried or has no boss,
    /// so a repeated contact can never start a second flight or pay twice.
    @discardableResult
    func beginReturn() -> Bool {
        guard parryEnabled, !didParry, let boss else { return false }
        didParry = true
        // The telegraph captured a value copy of BossState. Its node tracks the live throw.
        let contact = boss.projectileNode.position
        let style = BossParryVisuals.currentStyle(for: boss.bossNode)
        BossParryVisuals.beginReturn(
            bossNode: boss.bossNode,
            projectileNode: boss.projectileNode,
            from: contact,
            style: style
        )
        returnFlight = BossParryReturnFlight(
            start: contact,
            end: BossParryVisuals.recoilTarget(bossNode: boss.bossNode)
        )
        return true
    }

    /// Claims the one parry bonus. Returns `true` only the first time after a parry.
    func claimBonus() -> Bool {
        guard didParry, !didAwardBonus else { return false }
        didAwardBonus = true
        return true
    }

    /// Advances the return flight. Returns `true` on the frame the device reaches the boss.
    func advanceReturn(dt: TimeInterval) -> Bool {
        guard var flight = returnFlight, let boss else { return false }
        let position = flight.advance(dt: dt)
        boss.projectileNode.position = position
        guard flight.isComplete else {
            returnFlight = flight
            return false
        }
        returnFlight = nil
        BossParryVisuals.finishReturn(
            bossNode: boss.bossNode,
            projectileNode: boss.projectileNode,
            foreground: boss.projectileNode.parent,
            style: BossParryVisuals.currentStyle(for: boss.bossNode)
        )
        return true
    }

    /// Encounter ended without a parry (smash, miss, or hit): drop the cue.
    func endWithoutParry() {
        clearVisuals()
    }

    /// Restart, menu, city switch, or leaving the run. Safe to call repeatedly.
    func reset() {
        clearVisuals()
        boss = nil
        parryEnabled = false
        didParry = false
        didAwardBonus = false
        returnFlight = nil
    }

    private func clearVisuals() {
        guard let boss else { return }
        BossParryVisuals.removeCue(from: boss.bossNode)
        BossParryVisuals.removeCue(from: boss.projectileNode)
        if returnFlight != nil {
            BossVisualBuilders.settleProjectile(boss.projectileNode)
        }
    }
}

// MARK: - Visuals

/// Non-colour parry cues and the boss recoil. Shapes carry the meaning; colour only reinforces.
/// Nodes are children of the boss or projectile, so chunk recycling removes them automatically.
@MainActor
enum BossParryVisuals {
    enum NodeName {
        static let telegraphCue = "boss.parry.cue"
        static let projectileCue = "boss.parry.projectileCue"
        static let recoil = "boss.parry.recoil"
    }

    /// Style stashed on the boss node so recoil art matches the city without extra plumbing.
    private static let styleKey = "boss.parry.style"

    static func currentStyle(for bossNode: SKNode) -> BossCityStyle {
        if let raw = bossNode.userData?[styleKey] as? String, let city = GameCity(rawValue: raw) {
            return city.bossStyle
        }
        return GameCity.beijing.bossStyle
    }

    /// Where the returned device lands: the boss's throwing hand.
    static func recoilTarget(bossNode: SKNode) -> CGPoint {
        let scale = bossNode.xScale
        return CGPoint(
            x: bossNode.position.x + BossVisualMetrics.handOffset.x * scale,
            y: bossNode.position.y + BossVisualMetrics.handOffset.y * scale
        )
    }

    /// Telegraph cue: counter-rotating dashed diamond around the hand plus a chevron pointing
    /// back at the boss. Readable in grayscale and at night because of the shape and outline.
    static func showParryTelegraph(on bossNode: SKNode, city: GameCity? = nil) {
        if let city {
            if bossNode.userData == nil { bossNode.userData = NSMutableDictionary() }
            bossNode.userData?[styleKey] = city.rawValue
        }
        removeCue(from: bossNode)

        let cue = SKNode()
        cue.name = NodeName.telegraphCue
        cue.position = BossVisualMetrics.handOffset
        cue.zPosition = 0.6

        let diamond = SKShapeNode(path: diamondPath(radius: 22))
        diamond.strokeColor = .white
        diamond.fillColor = UIColor.white.withAlphaComponent(0.10)
        diamond.lineWidth = 2.5
        diamond.glowWidth = 0
        cue.addChild(diamond)

        let outline = SKShapeNode(path: diamondPath(radius: 25))
        outline.strokeColor = UIColor.black.withAlphaComponent(0.7)
        outline.fillColor = .clear
        outline.lineWidth = 1.5
        outline.zPosition = -0.1
        cue.addChild(outline)

        let chevron = SKShapeNode(path: returnChevronPath())
        chevron.strokeColor = .white
        chevron.lineWidth = 3
        chevron.lineCap = .round
        chevron.position = CGPoint(x: 34, y: 0)
        cue.addChild(chevron)

        bossNode.addChild(cue)

        if MotionEffectsPolicy.prefersReducedMotion {
            // Static cue: shape alone, no spin or pulse.
            return
        }
        diamond.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi / 2, duration: 0.32)))
        cue.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.15, duration: 0.16),
            SKAction.scale(to: 1.0, duration: 0.16)
        ])))
    }

    /// In-flight cue: a bracket ring around the thrown device, counter to its spin.
    static func markParryable(projectileNode: SKNode) {
        removeCue(from: projectileNode)
        let ring = SKShapeNode(path: bracketRingPath(radius: 17))
        ring.name = NodeName.projectileCue
        ring.strokeColor = .white
        ring.lineWidth = 2.5
        ring.lineCap = .round
        ring.glowWidth = 0
        ring.zPosition = 0.2
        projectileNode.addChild(ring)
        if !MotionEffectsPolicy.prefersReducedMotion {
            ring.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2, duration: 0.6)))
        }
    }

    /// Parry moment: clash spark, the device stops spinning and heads back.
    static func beginReturn(bossNode: SKNode, projectileNode: SKNode, from point: CGPoint, style: BossCityStyle) {
        removeCue(from: bossNode)
        removeCue(from: projectileNode)
        projectileNode.removeAction(forKey: "boss.spin")
        projectileNode.zRotation = 0
        projectileNode.isHidden = false
        if let trail = projectileNode.childNode(withName: BossVisualBuilders.NodeName.projectileTrail) as? SKEmitterNode {
            trail.particleBirthRate = MotionEffectsPolicy.prefersReducedMotion ? 0 : 48
            trail.emissionAngle = 0
        }
        if let parent = projectileNode.parent {
            clashSpark(at: point, in: parent)
        }
        _ = style
    }

    /// Arrival: the device bonks the boss, who reels back with a brief comic wobble.
    static func finishReturn(bossNode: SKNode, projectileNode: SKNode, foreground: SKNode?, style: BossCityStyle) {
        let impactPoint = projectileNode.position
        BossVisualBuilders.settleProjectile(projectileNode)
        if let foreground {
            clashSpark(at: impactPoint, in: foreground)
        }
        playRecoil(on: bossNode, style: style)
    }

    /// Humorous brief recoil: lean back, wobble, recover. Reduce Motion keeps a short lean only.
    static func playRecoil(on bossNode: SKNode, style: BossCityStyle) {
        guard let silhouette = bossNode.childNode(withName: BossVisualBuilders.NodeName.silhouette) else { return }
        silhouette.removeAction(forKey: NodeName.recoil)
        let reduced = MotionEffectsPolicy.prefersReducedMotion
        let lean: CGFloat = reduced ? -0.10 : -0.28
        let recoil = SKAction.sequence([
            SKAction.group([
                SKAction.rotate(toAngle: lean, duration: 0.08),
                SKAction.moveBy(x: reduced ? 2 : 6, y: 0, duration: 0.08)
            ]),
            SKAction.rotate(toAngle: reduced ? 0 : 0.08, duration: 0.10),
            SKAction.rotate(toAngle: reduced ? 0 : -0.04, duration: 0.08),
            SKAction.group([
                SKAction.rotate(toAngle: 0, duration: 0.10),
                SKAction.moveBy(x: reduced ? -2 : -6, y: 0, duration: 0.10)
            ])
        ])
        silhouette.run(recoil, withKey: NodeName.recoil)

        if let glow = bossNode.childNode(withName: BossVisualBuilders.NodeName.angryGlow) as? SKShapeNode {
            glow.run(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.25, duration: 0.08),
                SKAction.fadeAlpha(to: 1.0, duration: 0.30)
            ]))
        }
        if !reduced {
            showDizzyStars(on: bossNode)
        }
        _ = style
    }

    static func removeCue(from node: SKNode) {
        node.childNode(withName: NodeName.telegraphCue)?.removeFromParent()
        node.childNode(withName: NodeName.projectileCue)?.removeFromParent()
    }

    // MARK: Shapes

    static func diamondPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addLine(to: CGPoint(x: radius, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -radius))
        path.addLine(to: CGPoint(x: -radius, y: 0))
        path.closeSubpath()
        return path
    }

    /// `>` chevron mirrored to point back toward the boss (`<`).
    static func returnChevronPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4, y: 8))
        path.addLine(to: CGPoint(x: -4, y: 0))
        path.addLine(to: CGPoint(x: 4, y: -8))
        return path
    }

    /// Four corner brackets: a ring broken into arcs so it reads as a target reticle.
    static func bracketRingPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<4 {
            let start = CGFloat(i) * .pi / 2 + 0.25
            path.addArc(center: .zero, radius: radius, startAngle: start, endAngle: start + .pi / 2 - 0.5, clockwise: false)
        }
        return path
    }

    private static func clashSpark(at point: CGPoint, in parent: SKNode) {
        let spark = SKNode()
        spark.name = MotionEffectsPolicy.transientNodeName
        spark.position = point
        spark.zPosition = 15
        parent.addChild(spark)

        let star = SKShapeNode(path: starPath(radius: 12))
        star.fillColor = .white
        star.strokeColor = UIColor.black.withAlphaComponent(0.6)
        star.lineWidth = 1
        spark.addChild(star)
        let grow: CGFloat = MotionEffectsPolicy.prefersReducedMotion ? 1.2 : 1.8
        star.run(SKAction.group([
            SKAction.scale(to: grow, duration: 0.18),
            SKAction.fadeOut(withDuration: 0.18)
        ]))
        spark.run(SKAction.sequence([SKAction.wait(forDuration: 0.25), SKAction.removeFromParent()]))
    }

    private static func showDizzyStars(on bossNode: SKNode) {
        let stars = SKNode()
        stars.name = MotionEffectsPolicy.transientNodeName
        stars.position = CGPoint(x: 0, y: BossVisualMetrics.silhouetteSize.height * 0.55)
        stars.zPosition = 0.8
        bossNode.addChild(stars)
        for i in 0..<3 {
            let star = SKShapeNode(path: starPath(radius: 4))
            star.fillColor = .white
            star.strokeColor = .clear
            let angle = CGFloat(i) / 3 * .pi * 2
            star.position = CGPoint(x: cos(angle) * 12, y: sin(angle) * 4)
            stars.addChild(star)
        }
        stars.run(SKAction.sequence([
            SKAction.rotate(byAngle: .pi, duration: 0.45),
            SKAction.fadeOut(withDuration: 0.15),
            SKAction.removeFromParent()
        ]))
    }

    static func starPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<8 {
            let r = i.isMultiple(of: 2) ? radius : radius * 0.42
            let a = CGFloat(i) / 8 * .pi * 2
            let p = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Copy

/// Player-facing parry strings. Kept with the boss feature rather than the shared string table.
enum BossParryCopy {
    static var telegraphCallout: String {
        L10n.pick(zh: "出手后下滑躲避 · 右滑反击", ja: "投げたら下にスライド・右で反撃", ko: "던지면 아래로 회피 · 오른쪽으로 반격", en: "SLIDE AFTER THROW · DASH TO RETURN", fr: "GLISSE APRÈS LE LANCER · DASH POUR RENVOYER", es: "DESLIZA TRAS EL LANZAMIENTO · DASH PARA DEVOLVER")
    }

    static var parryCallout: String {
        L10n.pick(zh: "原锅奉还！", ja: "返した！", ko: "되돌려 줬다!", en: "RETURN TO SENDER!", fr: "RETOUR À L'ENVOYEUR !", es: "¡DEVUELTO AL REMITENTE!")
    }
}
