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

    public static var appTitle: String {
        pick(zh: "准点下班", en: "OFF THE CLOCK")
    }

    public static var subtitle: String {
        pick(zh: "今天坚决不加班", en: "NO OVERTIME TODAY")
    }

    public static var playButton: String {
        pick(zh: "打卡逃跑", en: "CLOCK OUT")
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
        pick(zh: "逃离里程碑", en: "ESCAPED")
    }

    /// Office-escape flavor under major distance banners. Nil when the mark has no line.
    public static func milestoneFlavor(for meters: Int) -> String? {
        switch meters {
        case 500:
            return pick(zh: "冲出园区", en: "Out of the office park")
        case 1000:
            return pick(zh: "甩开老板", en: "Outran the boss")
        case 2000:
            return pick(zh: "摆脱消息群", en: "Escaped the group chat")
        case 5000:
            return pick(zh: "彻底失联", en: "Completely offline")
        default:
            if meters > 5000 && meters % 5000 == 0 {
                return pick(zh: "彻底失联", en: "Completely offline")
            }
            return nil
        }
    }

    /// Subtle job title shown next to the player's level.
    public static func jobTitle(forLevel level: Int) -> String {
        switch max(1, level) {
        case 1:
            return pick(zh: "实习生", en: "Intern")
        case 2:
            return pick(zh: "专员", en: "Associate")
        case 3:
            return pick(zh: "主管", en: "Lead")
        case 4:
            return pick(zh: "经理", en: "Manager")
        default:
            return pick(zh: "摸鱼宗师", en: "Escape Legend")
        }
    }

    // MARK: - Outfit Shed Callouts

    public static var shedBriefcase: String {
        pick(zh: "公文包甩飞！", en: "BRIEFCASE GONE!")
    }

    public static var shedShoes: String {
        pick(zh: "光脚狂奔！", en: "BAREFOOT MODE!")
    }

    public static var shedCoat: String {
        pick(zh: "风衣不要了！", en: "COAT DITCHED!")
    }

    public static var shedShirt: String {
        pick(zh: "只剩背心了！", en: "DOWN TO TANK TOP!")
    }

    public static func shedCallout(forStage stage: Int) -> String? {
        switch stage {
        case 1: return shedBriefcase
        case 2: return shedShoes
        case 3: return shedCoat
        case 4: return shedShirt
        default: return nil
        }
    }

    // MARK: - Surge Charge Readout

    public static func surgeCharging(_ percent: Int) -> String {
        let clamped = min(max(percent, 0), 100)
        return pick(zh: "蓄力 \(clamped)%", en: "\(clamped)%")
    }

    public static func surgeReadyCue(_ percent: Int) -> String {
        let clamped = min(max(percent, 0), 100)
        return pick(zh: "蓄力 \(clamped)% · 右滑冲刺", en: "\(clamped)% · Swipe right to dash")
    }

    public static var coachSlideStartCue: String {
        pick(zh: "遇到低障或想加速 · 下滑滑铲", en: "Swipe down to slide")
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
        pick(zh: "再逃一次", en: "Escape Again")
    }

    public static var backToTitle: String {
        pick(zh: "返回标题", en: "Title")
    }

    // MARK: - Themes

    public static func themeLabel(for theme: GameTheme) -> String {
        switch theme {
        case .classic: return pick(zh: "阴天早八", en: "MORNING")
        case .dusk: return pick(zh: "晚六点下班", en: "6:00 PM")
        case .cyber: return pick(zh: "深夜通宵", en: "OVERTIME")
        case .rain: return pick(zh: "台风通勤", en: "TYPHOON")
        case .aurora: return pick(zh: "带薪休假", en: "PTO DAY")
        case .crimson: return pick(zh: "DDL 警报", en: "DEADLINE")
        case .abyss: return pick(zh: "凌晨三点", en: "3:00 AM")
        }
    }

    public static func themeDisplayName(for theme: GameTheme) -> String {
        themeLabel(for: theme)
    }

    // MARK: - Trail Skins

    public static func skinDisplayName(for skin: TrailSkin) -> String {
        switch skin {
        case .classic: return pick(zh: "下班残影", en: "CLOCK-OUT")
        case .prism: return pick(zh: "PPT 幻彩", en: "SLIDE DECK")
        case .neonDual: return pick(zh: "Excel 荧光线", en: "SPREADSHEET")
        case .ember: return pick(zh: "咖啡热气", en: "ESPRESSO")
        case .arc: return pick(zh: "消息电弧", en: "PING ARC")
        }
    }
}
