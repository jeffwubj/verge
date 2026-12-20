import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case zh
    case en

    public var id: String { rawValue }
}

public enum L10n {
    private static let storageKey = "verge.language"

    public static var preferredLanguage: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: storageKey),
                  let language = AppLanguage(rawValue: raw) else {
                return .system
            }
            return language
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
        }
    }

    public static var isChinese: Bool {
        switch preferredLanguage {
        case .zh:
            return true
        case .en:
            return false
        case .system:
            return Locale.preferredLanguages.first?.hasPrefix("zh") == true
        }
    }

    public static func pick(zh: String, en: String) -> String {
        isChinese ? zh : en
    }

    // MARK: - Menu

    public static var subtitle: String {
        pick(zh: "屋顶极限逃亡", en: "ROOFTOP ESCAPE")
    }

    public static var playButton: String {
        pick(zh: "开始奔跑", en: "PLAY")
    }

    public static var modeEndless: String {
        pick(zh: "无尽", en: "Endless")
    }

    public static var modeDaily: String {
        pick(zh: "每日", en: "Daily")
    }

    public static var bestLabel: String {
        pick(zh: "最佳", en: "Best")
    }

    public static var dailyBestLabel: String {
        pick(zh: "今日", en: "Today")
    }

    public static var drawerTitle: String {
        pick(zh: "任务与外观", en: "Missions & Skins")
    }

    public static var trailSkinTitle: String {
        pick(zh: "冲刺尾迹皮肤", en: "Dash Trail Skins")
    }

    // MARK: - Gesture Controls (title legend, game-over recap)

    public static var gestureJumpTitle: String {
        pick(zh: "轻触", en: "Tap")
    }

    public static var gestureJumpDetail: String {
        pick(zh: "跳跃 · 空中再点 二段跳", en: "Jump · tap again midair for double jump")
    }

    public static var gestureSlideTitle: String {
        pick(zh: "下滑", en: "Swipe down")
    }

    public static var gestureSlideDetail: String {
        pick(zh: "地面滑铲 · 空中速降", en: "Slide on ground · fast-fall in air")
    }

    public static var gestureDashTitle: String {
        pick(zh: "右滑", en: "Swipe right")
    }

    public static var gestureDashDetail: String {
        pick(zh: "冲刺 · 能量过半可用", en: "Dash · available above half energy")
    }

    public static var gestureJumpDetailShort: String {
        pick(zh: "跳跃 · 二段跳", en: "Jump · double jump")
    }

    public static var gestureSlideDetailShort: String {
        pick(zh: "滑铲 · 速降", en: "Slide · fast-fall")
    }

    public static var gestureDashDetailShort: String {
        pick(zh: "冲刺 · 能量过半", en: "Dash · half energy")
    }

    // MARK: - In-run Coach Cues

    public static var coachSlideCue: String {
        pick(zh: "下滑 滑铲", en: "Swipe down to slide")
    }

    public static var coachDashCue: String {
        pick(zh: "能量过半 · 向右滑冲刺", en: "Surge ready · swipe right to dash")
    }

    public static var coachFumbleHint: String {
        pick(zh: "下滑 滑铲 · 右滑 冲刺", en: "Swipe down to slide · right to dash")
    }

    public static var gameOverSlideTip: String {
        pick(zh: "提示：看到横梁时下滑滑铲", en: "Tip: swipe down to slide under beams")
    }

    public static var controlsRecapTitle: String {
        pick(zh: "操作", en: "CONTROLS")
    }

    public static var surgeMeterLabel: String {
        pick(zh: "冲刺能量", en: "Surge energy")
    }

    // MARK: - Score Popups & Milestones

    public static func milestoneDistanceTitle(_ meters: Int) -> String {
        let text = groupedNumber(meters)
        return pick(zh: "\(text) 米", en: "\(text) m")
    }

    public static func milestoneScoreTitle(_ points: Int) -> String {
        groupedNumber(points)
    }

    public static var milestoneDistanceCaption: String {
        pick(zh: "距离里程碑", en: "DISTANCE")
    }

    public static var milestoneScoreCaption: String {
        pick(zh: "分数突破", en: "SCORE")
    }

    public static var milestoneNewRecord: String {
        pick(zh: "新纪录", en: "NEW RECORD")
    }

    public static func milestoneNextGoal(_ meters: Int) -> String {
        let text = groupedNumber(meters)
        return pick(zh: "下一目标 \(text) 米", en: "Next goal \(text) m")
    }

    public static func groupedNumber(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: isChinese ? "zh_CN" : "en_US")
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    // MARK: - HUD

    public static var pausedTitle: String {
        pick(zh: "已暂停", en: "PAUSED")
    }

    public static var resume: String {
        pick(zh: "继续游戏", en: "Resume")
    }

    public static var restart: String {
        pick(zh: "重新开始", en: "Restart")
    }

    public static var returnToMenu: String {
        pick(zh: "返回标题", en: "Title")
    }

    public static var dashLabel: String {
        pick(zh: "冲刺", en: "DASH")
    }

    public static var slideLabel: String {
        pick(zh: "滑铲", en: "SLIDE")
    }

    public static var comboLabel: String {
        pick(zh: "连击", en: "COMBO")
    }

    // MARK: - Game Over

    public static var runEnded: String {
        pick(zh: "奔跑终止", en: "Run Ended")
    }

    public static var newRecord: String {
        pick(zh: "新纪录", en: "NEW RECORD")
    }

    public static var dailyBest: String {
        pick(zh: "今日最佳", en: "DAILY BEST")
    }

    public static var distance: String {
        pick(zh: "距离", en: "Distance")
    }

    public static var score: String {
        pick(zh: "分数", en: "Score")
    }

    public static var maxCombo: String {
        pick(zh: "最高连击", en: "Max Combo")
    }

    public static var perfectJumps: String {
        pick(zh: "完美起跳", en: "Perfect Jumps")
    }

    public static var slides: String {
        pick(zh: "滑铲", en: "Slides")
    }

    public static var dashes: String {
        pick(zh: "冲刺", en: "Dashes")
    }

    public static var playAgain: String {
        pick(zh: "再来一局", en: "Play Again")
    }

    public static var backToTitle: String {
        pick(zh: "返回标题", en: "Title")
    }

    // MARK: - Themes

    public static func themeLabel(for theme: GameTheme) -> String {
        switch theme {
        case .classic: return pick(zh: "灰雾", en: "CLASSIC")
        case .dusk: return pick(zh: "黄昏", en: "DUSK")
        case .cyber: return pick(zh: "赛博", en: "CYBER")
        case .rain: return pick(zh: "暴雨", en: "RAIN")
        case .aurora: return pick(zh: "极光", en: "AURORA")
        case .crimson: return pick(zh: "赤红", en: "CRIMSON")
        case .abyss: return pick(zh: "深海", en: "ABYSS")
        }
    }

    public static func themeDisplayName(for theme: GameTheme) -> String {
        switch theme {
        case .classic: return pick(zh: "灰雾原版", en: "Classic Mist")
        case .dusk: return pick(zh: "黄昏琥珀", en: "Amber Dusk")
        case .cyber: return pick(zh: "赛博霓虹", en: "Cyber Neon")
        case .rain: return pick(zh: "暴雨暗夜", en: "Storm Night")
        case .aurora: return pick(zh: "极光白昼", en: "Aurora Day")
        case .crimson: return pick(zh: "赤红警报", en: "Crimson Alert")
        case .abyss: return pick(zh: "深海微光", en: "Abyss Glow")
        }
    }

    // MARK: - Trail Skins

    public static func skinDisplayName(for skin: TrailSkin) -> String {
        switch skin {
        case .classic: return pick(zh: "标准残影", en: "Standard")
        case .prism: return pick(zh: "棱镜光谱", en: "Prism")
        case .neonDual: return pick(zh: "霓虹双线", en: "Dual Line")
        case .ember: return pick(zh: "余烬粒子", en: "Ember")
        case .arc: return pick(zh: "雷电弧", en: "Arc")
        }
    }
}
