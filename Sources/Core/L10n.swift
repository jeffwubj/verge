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

    public static var controlJump: String {
        pick(zh: "轻触 跳跃(二段)", en: "Tap Jump (Double)")
    }

    public static var controlSlide: String {
        pick(zh: "下滑 翻滚", en: "Swipe Down Slide")
    }

    public static var controlDash: String {
        pick(zh: "冲刺 / 右滑", en: "Dash / Swipe Right")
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
