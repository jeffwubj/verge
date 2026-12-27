import Foundation

/// Languages the game ships. `rawValue` doubles as the in-app override key and the
/// `--language=` launch argument used for screenshots.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case zh
    case ja
    case ko
    case en
    case fr
    case es

    public var id: String { rawValue }
}

/// One player-facing string in every shipped language.
///
/// Every `L10n` accessor and every `L10n.pick` call site builds one of these, so adding
/// a language means extending this struct and the compiler flags each string still missing it.
public struct LocalizedText: Sendable, Equatable {
    public let zh: String
    public let ja: String
    public let ko: String
    public let en: String
    public let fr: String
    public let es: String

    public init(zh: String, ja: String, ko: String, en: String, fr: String, es: String) {
        self.zh = zh
        self.ja = ja
        self.ko = ko
        self.en = en
        self.fr = fr
        self.es = es
    }

    public func text(for language: AppLanguage) -> String {
        switch language {
        case .zh: return zh
        case .ja: return ja
        case .ko: return ko
        case .fr: return fr
        case .es: return es
        case .en, .system: return en
        }
    }
}

public enum L10n {
    private static let storageKey = "verge.language"

    /// In-app override. `.system` follows the device's preferred languages.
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

    /// The concrete language every string resolves to right now.
    public static var language: AppLanguage {
        let preferred = preferredLanguage
        return preferred == .system ? systemLanguage() : preferred
    }

    /// First supported language in the device's preference list; English when none match.
    /// All Chinese variants (Hans, Hant, HK) read the Simplified strings the game ships.
    public static func systemLanguage(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for identifier in preferred {
            let code = identifier.lowercased()
            for language in AppLanguage.allCases where language != .system {
                if code == language.rawValue || code.hasPrefix(language.rawValue + "-") {
                    return language
                }
            }
        }
        return .en
    }

    /// Applies `--language=zh|ja|ko|en|fr|es` for screenshots and UI checks. Debug builds only.
    public static func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if DEBUG
        guard let flag = arguments.first(where: { $0.hasPrefix("--language=") }),
              let language = AppLanguage(rawValue: String(flag.dropFirst("--language=".count))),
              language != .system else {
            return
        }
        preferredLanguage = language
        #endif
    }

    public static var isChinese: Bool {
        language == .zh
    }

    /// Chinese, Japanese, and Korean set the title in dense square glyphs, which need a
    /// larger point size and wider tracking than the Latin-script languages.
    public static var usesIdeographicTitle: Bool {
        switch language {
        case .zh, .ja, .ko: return true
        case .en, .fr, .es, .system: return false
        }
    }

    public static func pick(_ text: LocalizedText) -> String {
        text.text(for: language)
    }

    public static func pick(zh: String, ja: String, ko: String, en: String, fr: String, es: String) -> String {
        pick(LocalizedText(zh: zh, ja: ja, ko: ko, en: en, fr: fr, es: es))
    }

    // MARK: - Splash

    public static var splashBrandName: String {
        "HYPER PURITY TECH"
    }

    public static var splashCreditLabel: String {
        pick(
            zh: "出 品",
            ja: "製 作",
            ko: "제 작",
            en: "PRESENTED BY",
            fr: "PRÉSENTÉ PAR",
            es: "PRESENTADO POR"
        )
    }

    // MARK: - Menu

    public static var appTitle: String {
        pick(zh: "准点下班：逃离", ja: "定時退社：脱出", ko: "정시 퇴근: 탈출", en: "OFF THE CLOCK: ESCAPE", fr: "FIN DE SERVICE : ÉVASION", es: "FIN DE JORNADA: ESCAPE")
    }

    public static var subtitle: String {
        pick(zh: "今天坚决不加班", ja: "今日は絶対に残業しない", ko: "오늘은 절대 야근 안 해", en: "NO OVERTIME TODAY", fr: "PAS D'HEURES SUP' AUJOURD'HUI", es: "HOY NO HAY HORAS EXTRA")
    }

    public static var playButton: String {
        pick(zh: "打卡逃跑", ja: "退勤ダッシュ", ko: "퇴근 도주", en: "CLOCK OUT", fr: "POINTER LA SORTIE", es: "FICHAR LA SALIDA")
    }

    public static var modeEndless: String {
        pick(zh: "无尽", ja: "エンドレス", ko: "무한", en: "Endless", fr: "Infini", es: "Infinito")
    }

    public static var modeDaily: String {
        pick(zh: "每日", ja: "デイリー", ko: "일일", en: "Daily", fr: "Quotidien", es: "Diario")
    }

    public static var bestLabel: String {
        pick(zh: "最佳", ja: "ベスト", ko: "최고", en: "Best", fr: "Record", es: "Récord")
    }

    public static var dailyBestLabel: String {
        pick(zh: "今日", ja: "今日", ko: "오늘", en: "Today", fr: "Aujourd'hui", es: "Hoy")
    }

    /// Accessibility label for the leaderboard buttons on the menu and the result card.
    public static var leaderboardAction: String {
        pick(zh: "排行榜", ja: "ランキング", ko: "랭킹", en: "Leaderboard", fr: "Classement", es: "Clasificación")
    }

    /// Shown when the leaderboard button is tapped and Game Center never offers a sign-in screen.
    public static var leaderboardSignInTitle: String {
        pick(zh: "需要登录 Game Center", ja: "Game Center へのサインインが必要です", ko: "Game Center 로그인이 필요합니다", en: "Sign in to Game Center", fr: "Connectez-vous à Game Center", es: "Inicia sesión en Game Center")
    }

    public static var leaderboardSignInMessage: String {
        pick(
            zh: "这台设备还没有登录 Game Center，所以排行榜打不开。请到 设置 > Game Center 登录后再点一次。",
            ja: "このデバイスは Game Center にサインインしていないため、ランキングを開けません。設定 > Game Center でサインインしてから、もう一度タップしてください。",
            ko: "이 기기가 Game Center에 로그인되어 있지 않아 순위를 열 수 없습니다. 설정 > Game Center에서 로그인한 뒤 다시 눌러 주세요.",
            en: "This device is not signed in to Game Center, so the leaderboard cannot open. Sign in from Settings > Game Center, then tap again.",
            fr: "Cet appareil n'est pas connecté à Game Center, le classement ne peut pas s'ouvrir. Connectez-vous dans Réglages > Game Center, puis touchez à nouveau.",
            es: "Este dispositivo no ha iniciado sesión en Game Center, así que la clasificación no puede abrirse. Inicia sesión en Ajustes > Game Center y vuelve a tocar."
        )
    }

    /// Shown when the player is signed in but Game Center never puts the leaderboard on screen.
    public static var leaderboardUnavailableTitle: String {
        pick(zh: "排行榜没有打开", ja: "ランキングを開けませんでした", ko: "순위를 열지 못했습니다", en: "Leaderboard did not open", fr: "Le classement ne s'est pas ouvert", es: "La clasificación no se abrió")
    }

    public static var leaderboardUnavailableMessage: String {
        pick(
            zh: "Game Center 没有显示排行榜。请确认已登录 Game Center，并且网络可用，然后再试一次。",
            ja: "Game Center がランキングを表示しませんでした。サインインと通信を確認して、もう一度お試しください。",
            ko: "Game Center가 순위를 표시하지 않았습니다. 로그인과 네트워크를 확인한 뒤 다시 시도해 주세요.",
            en: "Game Center did not show the leaderboard. Check that you are signed in and online, then try again.",
            fr: "Game Center n'a pas affiché le classement. Vérifiez la connexion et le réseau, puis réessayez.",
            es: "Game Center no mostró la clasificación. Comprueba la sesión y la conexión, e inténtalo de nuevo."
        )
    }

    public static var drawerTitle: String {
        pick(zh: "任务与外观", ja: "ミッションとスキン", ko: "미션 & 스킨", en: "Missions & Skins", fr: "Missions et skins", es: "Misiones y aspectos")
    }

    public static var trailSkinTitle: String {
        pick(zh: "冲刺尾迹皮肤", ja: "ダッシュの軌跡スキン", ko: "대시 꼬리 스킨", en: "Dash Trail Skins", fr: "Traînées de sprint", es: "Estelas de impulso")
    }

    // MARK: - Gesture Controls (title legend, game-over recap)

    public static var gestureJumpTitle: String {
        pick(zh: "轻触", ja: "タップ", ko: "탭", en: "Tap", fr: "Toucher", es: "Tocar")
    }

    public static var gestureJumpDetail: String {
        pick(zh: "跳跃 · 空中再点 二段跳", ja: "ジャンプ · 空中で再タップで二段ジャンプ", ko: "점프 · 공중에서 다시 탭하면 이단 점프", en: "Jump · tap again midair for double jump", fr: "Sauter · retoucher en l'air pour un double saut", es: "Saltar · toca otra vez en el aire para doble salto")
    }

    public static var gestureSlideTitle: String {
        pick(zh: "下滑", ja: "下スワイプ", ko: "아래로 스와이프", en: "Swipe down", fr: "Glisser vers le bas", es: "Deslizar abajo")
    }

    public static var gestureSlideDetail: String {
        pick(zh: "地面滑铲 · 空中速降", ja: "地上でスライディング · 空中で急降下", ko: "지상에서 슬라이딩 · 공중에서 급강하", en: "Slide on ground · fast-fall in air", fr: "Glissade au sol · chute rapide en l'air", es: "Deslizarse en el suelo · caída rápida en el aire")
    }

    public static var gestureDashTitle: String {
        pick(zh: "右滑", ja: "右スワイプ", ko: "오른쪽으로 스와이프", en: "Swipe right", fr: "Glisser à droite", es: "Deslizar a la derecha")
    }

    public static var gestureDashDetail: String {
        pick(zh: "冲刺 · 能量过半可用", ja: "ダッシュ · エネルギーが半分以上で使用可", ko: "대시 · 에너지가 절반 이상일 때 사용 가능", en: "Dash · available above half energy", fr: "Sprint · disponible au-delà de la moitié d'énergie", es: "Impulso · disponible con más de media energía")
    }

    public static var gestureJumpDetailShort: String {
        pick(zh: "跳跃 · 二段跳", ja: "ジャンプ · 二段", ko: "점프 · 이단 점프", en: "Jump · double jump", fr: "Saut · double saut", es: "Salto · doble salto")
    }

    public static var gestureSlideDetailShort: String {
        pick(zh: "滑铲 · 速降", ja: "スライディング · 急降下", ko: "슬라이딩 · 급강하", en: "Slide · fast-fall", fr: "Glissade · chute rapide", es: "Deslizar · caída rápida")
    }

    public static var gestureDashDetailShort: String {
        pick(zh: "冲刺 · 能量过半", ja: "ダッシュ · エネルギー半分以上", ko: "대시 · 에너지 절반 이상", en: "Dash · half energy", fr: "Sprint · mi-énergie", es: "Impulso · media energía")
    }

    public static var gestureFlightTitle: String {
        pick(zh: "上滑", ja: "上スワイプ", ko: "위로 스와이프", en: "Swipe up", fr: "Glisser vers le haut", es: "Deslizar arriba")
    }

    public static var gestureFlightDetail: String {
        pick(zh: "满格起飞逃班", ja: "満タンで飛行して脱出", ko: "가득 차면 비행으로 탈출", en: "Fly at 100%", fr: "Voler à 100 %", es: "Volar al 100 %")
    }

    public static var gestureFlightDetailShort: String {
        pick(zh: "满格起飞", ja: "満タンで飛行", ko: "가득 차면 비행", en: "Fly (MAX)", fr: "Vol (MAX)", es: "Volar (MÁX)")
    }

    // MARK: - In-run Coach Cues

    public static var coachSlideCue: String {
        pick(zh: "下滑 滑铲", ja: "下スワイプでスライディング", ko: "아래로 스와이프해 슬라이딩", en: "Swipe down to slide", fr: "Glissez vers le bas pour glisser", es: "Desliza abajo para deslizarte")
    }

    public static var coachDashCue: String {
        pick(zh: "能量过半 · 向右滑冲刺", ja: "エネルギー充填 · 右スワイプでダッシュ", ko: "에너지 충전 · 오른쪽으로 스와이프해 대시", en: "Surge ready · swipe right to dash", fr: "Énergie prête · glissez à droite pour sprinter", es: "Energía lista · desliza a la derecha para impulsarte")
    }

    public static var coachFlightCue: String {
        pick(zh: "能量已满 · 上滑起飞！", ja: "満タン！上スワイプで飛行！", ko: "충전 완료! 위로 스와이프해 비행!", en: "MAX! Swipe up to Fly!", fr: "PLEIN ! Glissez vers le haut pour voler !", es: "¡AL MÁXIMO! ¡Desliza arriba para volar!")
    }

    public static var coachFumbleHint: String {
        pick(zh: "下滑 滑铲 · 右滑 冲刺 · 上滑 起飞", ja: "下スワイプでスライディング · 右スワイプでダッシュ · 上スワイプで飛行", ko: "아래로 스와이프 슬라이딩 · 오른쪽으로 스와이프 대시 · 위로 스와이프 비행", en: "Swipe down to slide · right to dash · up to fly", fr: "Glissez vers le bas pour glisser · à droite pour sprinter · vers le haut pour voler", es: "Desliza abajo para deslizarte · a la derecha para impulsarte · arriba para volar")
    }

    public static var gameOverSlideTip: String {
        pick(zh: "提示：看到横梁时下滑滑铲", ja: "ヒント：梁が見えたら下スワイプでスライディング", ko: "팁: 보가 보이면 아래로 스와이프해 슬라이딩", en: "Tip: swipe down to slide under beams", fr: "Astuce : glissez vers le bas pour passer sous les poutres", es: "Consejo: desliza abajo para pasar bajo las vigas")
    }

    public static var controlsRecapTitle: String {
        pick(zh: "操作", ja: "操作", ko: "조작", en: "CONTROLS", fr: "COMMANDES", es: "CONTROLES")
    }

    public static var surgeMeterLabel: String {
        pick(zh: "冲刺能量", ja: "ダッシュエネルギー", ko: "대시 에너지", en: "Surge energy", fr: "Énergie de sprint", es: "Energía de impulso")
    }

    public static var coachSlideStartCue: String {
        pick(zh: "遇到低障或想加速 · 下滑滑铲", ja: "低い障害や加速したいとき · 下スワイプでスライディング", ko: "낮은 장애물이나 가속하고 싶을 때 · 아래로 스와이프", en: "Swipe down to slide", fr: "Glissez vers le bas pour glisser", es: "Desliza abajo para deslizarte")
    }

    // MARK: - Surge Charge Readout

    public static func surgeCharging(_ percent: Int) -> String {
        let clamped = min(max(percent, 0), 100)
        return pick(zh: "蓄力 \(clamped)%", ja: "チャージ \(clamped)%", ko: "충전 \(clamped)%", en: "\(clamped)%", fr: "\(clamped) %", es: "\(clamped) %")
    }

    public static func surgeReadyCue(_ percent: Int) -> String {
        let clamped = min(max(percent, 0), 100)
        return pick(
            zh: "\(clamped)% · 右滑冲刺",
            ja: "\(clamped)% · 右スワイプでダッシュ",
            ko: "\(clamped)% · 오른쪽으로 스와이프해 대시",
            en: "\(clamped)% · Swipe → to Dash",
            fr: "\(clamped) % · Glissez → pour sprinter",
            es: "\(clamped) % · Desliza → para impulsarte"
        )
    }

    public static var surgeDashBadge: String {
        pick(zh: "→ 冲刺", ja: "→ ダッシュ", ko: "→ 대시", en: "→ DASH", fr: "→ SPRINT", es: "→ IMPULSO")
    }

    public static var surgeFlightBadge: String {
        pick(zh: "↑ 起飞", ja: "↑ 飛行", ko: "↑ 비행", en: "↑ FLY", fr: "↑ VOL", es: "↑ VOLAR")
    }

    public static var surgeNeedFullHint: String {
        pick(zh: "满格可起飞", ja: "満タンで飛行", ko: "가득 차야 비행", en: "Full to Fly", fr: "Plein pour voler", es: "Lleno para volar")
    }

    public static var flightActiveHint: String {
        pick(
            zh: "按住爬升 · 松手缓降 · 下滑降落",
            ja: "長押し上昇 · 離して下降 · ↓で着地",
            ko: "길게 상승 · 떼면 하강 · ↓ 착지",
            en: "Hold ↑ · Release ↓ · Swipe ↓ Dive",
            fr: "Maintenir ↑ · Relâcher ↓ · ↓ Piqué",
            es: "Mantener ↑ · Soltar ↓ · ↓ Picado"
        )
    }

    public static var flightEndingHint: String {
        pick(zh: "即将降落!", ja: "まもなく着陸!", ko: "곧 착륙!", en: "Landing soon!", fr: "Atterrissage imminent !", es: "¡Aterrizaje inminente!")
    }

    // MARK: - Score Popups & Milestones

    public static func milestoneDistanceTitle(_ meters: Int) -> String {
        let text = groupedNumber(meters)
        return pick(zh: "\(text) 米", ja: "\(text) m", ko: "\(text) m", en: "\(text) m", fr: "\(text) m", es: "\(text) m")
    }

    public static func milestoneScoreTitle(_ points: Int) -> String {
        salaryText(points)
    }

    public static var milestoneDistanceCaption: String {
        pick(zh: "逃离里程碑", ja: "脱出記録", ko: "탈출 기록", en: "ESCAPED", fr: "ÉVASION", es: "ESCAPADO")
    }

    /// Office-escape flavor under major distance banners. Nil when the mark has no line.
    public static func milestoneFlavor(for meters: Int) -> String? {
        switch meters {
        case 500:
            return pick(zh: "冲出园区", ja: "オフィス街を抜けた", ko: "사무 단지 탈출", en: "Out of the office park", fr: "Hors du quartier d'affaires", es: "Fuera del parque empresarial")
        case 1000:
            return pick(zh: "甩开老板", ja: "部長を撒いた", ko: "부장을 따돌렸다", en: "Outran the boss", fr: "Le patron est semé", es: "Dejaste atrás al jefe")
        case 2000:
            return pick(zh: "摆脱消息群", ja: "グループチャットから逃れた", ko: "단톡방에서 벗어났다", en: "Escaped the group chat", fr: "Sorti du groupe de discussion", es: "Escapaste del grupo de chat")
        case 5000:
            return pick(zh: "彻底失联", ja: "完全に音信不通", ko: "완전 연락 두절", en: "Completely offline", fr: "Totalement hors ligne", es: "Completamente desconectado")
        default:
            if meters > 5000 && meters % 5000 == 0 {
                return milestoneFlavor(for: 5000)
            }
            return nil
        }
    }

    public static var milestoneScoreCaption: String {
        pick(zh: "薪水突破", ja: "給料突破", ko: "급여 돌파", en: "PAYDAY", fr: "PAIE", es: "SUELDO")
    }

    public static var milestoneNewRecord: String {
        pick(zh: "新纪录", ja: "新記録", ko: "신기록", en: "NEW RECORD", fr: "NOUVEAU RECORD", es: "NUEVO RÉCORD")
    }

    public static func milestoneNextGoal(_ meters: Int) -> String {
        let text = groupedNumber(meters)
        return pick(zh: "下一目标 \(text) 米", ja: "次の目標 \(text) m", ko: "다음 목표 \(text) m", en: "Next goal \(text) m", fr: "Prochain objectif : \(text) m", es: "Próxima meta: \(text) m")
    }

    /// Subtle job title shown next to the player's level.
    public static func jobTitle(forLevel level: Int) -> String {
        switch max(1, level) {
        case 1:
            return pick(zh: "实习生", ja: "インターン", ko: "인턴", en: "Intern", fr: "Stagiaire", es: "Becario")
        case 2:
            return pick(zh: "专员", ja: "担当", ko: "사원", en: "Associate", fr: "Chargé", es: "Asistente")
        case 3:
            return pick(zh: "主管", ja: "主任", ko: "주임", en: "Lead", fr: "Superviseur", es: "Supervisor")
        case 4:
            return pick(zh: "经理", ja: "課長", ko: "과장", en: "Manager", fr: "Manager", es: "Gerente")
        default:
            return pick(zh: "摸鱼宗师", ja: "逃亡の達人", ko: "탈출의 달인", en: "Escape Legend", fr: "Légende de l'évasion", es: "Leyenda de la fuga")
        }
    }

    public static func groupedNumber(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: numberLocaleIdentifier)
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// The score is the salary earned for escaping, so every score readout is a dollar amount.
    /// Always `$` with comma grouping ("$12,345") so it reads as game money in every language.
    public static func salaryText(_ points: Int) -> String {
        "$" + salaryFormatter.string(from: NSNumber(value: max(0, points)))!
    }

    /// Score gained mid-run: "+$240".
    public static func salaryGainText(_ points: Int) -> String {
        "+" + salaryText(points)
    }

    private static let salaryFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static var numberLocaleIdentifier: String {
        switch language {
        case .zh: return "zh_CN"
        case .ja: return "ja_JP"
        case .ko: return "ko_KR"
        case .fr: return "fr_FR"
        case .es: return "es_ES"
        case .en, .system: return "en_US"
        }
    }

    // MARK: - Trick Callouts

    public static var calloutDoubleJump: String {
        pick(zh: "二段跳!", ja: "二段ジャンプ!", ko: "이단 점프!", en: "DOUBLE JUMP!", fr: "DOUBLE SAUT !", es: "¡DOBLE SALTO!")
    }

    public static var calloutPerfect: String {
        pick(zh: "完美起跳!", ja: "パーフェクト!", ko: "퍼펙트!", en: "PERFECT!", fr: "PARFAIT !", es: "¡PERFECTO!")
    }

    public static var calloutBeatPerfect: String {
        pick(zh: "卡点完美!", ja: "ビートパーフェクト!", ko: "비트 퍼펙트!", en: "BEAT PERFECT!", fr: "PARFAIT EN RYTHME !", es: "¡PERFECTO AL RITMO!")
    }

    public static var calloutSurge: String {
        pick(zh: "冲刺!", ja: "ダッシュ!", ko: "대시!", en: "DASH!", fr: "SPRINT !", es: "¡IMPULSO!")
    }

    public static var calloutBeatSurge: String {
        pick(zh: "卡点冲刺!", ja: "ビートダッシュ!", ko: "비트 대시!", en: "BEAT DASH!", fr: "SPRINT EN RYTHME !", es: "¡IMPULSO AL RITMO!")
    }

    public static var calloutSlide: String {
        pick(zh: "滑铲!", ja: "スライディング!", ko: "슬라이딩!", en: "SLIDE!", fr: "GLISSADE !", es: "¡DESLIZADO!")
    }

    /// Endless-only wet ink left after a REJECT stamp. Missing it is not a failure.
    public static var calloutStampInk: String {
        pick(zh: "湿墨回能", ja: "ウェットインク", ko: "젖은 잉크", en: "WET INK", fr: "ENCRE FRAÎCHE", es: "TINTA FRESCA")
    }

    // MARK: - Outfit Shed Callouts

    public static var shedBriefcase: String {
        pick(zh: "公文包甩飞！", ja: "カバンが吹っ飛んだ！", ko: "가방이 날아갔다!", en: "BRIEFCASE GONE!", fr: "MALLETTE ENVOLÉE !", es: "¡MALETÍN PERDIDO!")
    }

    public static var shedShoes: String {
        pick(zh: "光脚狂奔！", ja: "裸足で全力疾走！", ko: "맨발로 뛰어라!", en: "BAREFOOT MODE!", fr: "PIEDS NUS !", es: "¡DESCALZO!")
    }

    public static var shedCoat: String {
        pick(zh: "风衣不要了！", ja: "コートも脱ぎ捨て！", ko: "코트도 버렸다!", en: "COAT DITCHED!", fr: "MANTEAU ABANDONNÉ !", es: "¡ABRIGO FUERA!")
    }

    public static var shedShirt: String {
        pick(zh: "只剩背心了！", ja: "ランニング一枚！", ko: "나시 한 장만 남았다!", en: "DOWN TO TANK TOP!", fr: "PLUS QU'UN DÉBARDEUR !", es: "¡SOLO QUEDA LA CAMISETA!")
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

    public static var dignityBonus: String {
        pick(zh: "体面加成", ja: "身だしなみボーナス", ko: "단정 보너스", en: "Sharp Bonus", fr: "Bonus soigné", es: "Bonus de estilo")
    }

    public static var outfitIntegrityLabel: String {
        pick(zh: "装备", ja: "装備", ko: "장비", en: "Gear", fr: "Équipement", es: "Equipo")
    }

    /// End-of-run outfit recap. Stage `0` is fully dressed; `4+` is down to a tank top.
    public static func outfitRank(forStage stage: Int) -> String {
        switch max(0, stage) {
        case 0:
            return pick(zh: "体面准点", ja: "完璧な装い", ko: "완벽한 차림", en: "Spotless", fr: "Impeccable", es: "Impecable")
        case 1:
            return pick(zh: "轻装体面", ja: "まだきちんとしている", ko: "아직 단정", en: "Still Sharp", fr: "Encore soigné", es: "Aún impecable")
        case 2:
            return pick(zh: "光脚狂奔", ja: "裸足疾走", ko: "맨발 질주", en: "Barefoot", fr: "Pieds nus", es: "Descalzo")
        case 3:
            return pick(zh: "风衣已丢", ja: "コートなし", ko: "코트 없음", en: "Coatless", fr: "Sans manteau", es: "Sin abrigo")
        default:
            return pick(zh: "背心逃亡", ja: "ランニング逃亡", ko: "나시 도주", en: "Tank-Top Run", fr: "Course en débardeur", es: "Carrera en camiseta")
        }
    }

    // MARK: - HUD

    public static var pausedTitle: String {
        pick(zh: "已暂停", ja: "一時停止", ko: "일시정지", en: "PAUSED", fr: "PAUSE", es: "PAUSA")
    }

    public static var resume: String {
        pick(zh: "继续游戏", ja: "ゲームを続ける", ko: "계속하기", en: "Resume", fr: "Reprendre", es: "Continuar")
    }

    public static var restart: String {
        pick(zh: "重新开始", ja: "最初から", ko: "다시 시작", en: "Restart", fr: "Recommencer", es: "Reiniciar")
    }

    public static var returnToMenu: String {
        pick(zh: "返回标题", ja: "タイトルへ", ko: "타이틀로", en: "Title", fr: "Titre", es: "Inicio")
    }

    public static var dashLabel: String {
        pick(zh: "冲刺", ja: "ダッシュ", ko: "대시", en: "DASH", fr: "SPRINT", es: "IMPULSO")
    }

    public static var slideLabel: String {
        pick(zh: "滑铲", ja: "スライディング", ko: "슬라이딩", en: "SLIDE", fr: "GLISSADE", es: "DESLIZAR")
    }

    public static var comboLabel: String {
        pick(zh: "连击", ja: "コンボ", ko: "콤보", en: "COMBO", fr: "COMBO", es: "COMBO")
    }

    /// The score, relabeled: it is paid out as salary.
    public static var score: String {
        salaryLabel
    }

    public static var salaryLabel: String {
        pick(zh: "薪水", ja: "給料", ko: "급여", en: "Salary", fr: "Salaire", es: "Sueldo")
    }

    // MARK: - Accessibility

    public static var pauseAction: String {
        pick(zh: "暂停", ja: "一時停止", ko: "일시정지", en: "Pause", fr: "Pause", es: "Pausa")
    }

    public static var resumeAction: String {
        pick(zh: "继续", ja: "再開", ko: "계속", en: "Resume", fr: "Reprendre", es: "Continuar")
    }

    public static var muteAction: String {
        pick(zh: "静音", ja: "ミュート", ko: "음소거", en: "Mute", fr: "Couper le son", es: "Silenciar")
    }

    public static var unmuteAction: String {
        pick(zh: "取消静音", ja: "ミュート解除", ko: "음소거 해제", en: "Unmute", fr: "Réactiver le son", es: "Activar sonido")
    }

    public static var switchThemeAction: String {
        pick(zh: "切换主题", ja: "テーマを切り替え", ko: "테마 전환", en: "Switch theme", fr: "Changer de thème", es: "Cambiar tema")
    }

    // MARK: - Missions

    public static func missionCompletedToast(shortTitle: String, xp: Int, cash: Int = 0) -> String {
        let bonus = cash > 0 ? " · +\(salaryText(cash))" : ""
        return pick(
            zh: "任务完成：\(shortTitle) +\(xp) XP\(bonus)",
            ja: "ミッション達成：\(shortTitle) +\(xp) XP\(bonus)",
            ko: "미션 완료: \(shortTitle) +\(xp) XP\(bonus)",
            en: "Mission complete: \(shortTitle) +\(xp) XP\(bonus)",
            fr: "Mission accomplie : \(shortTitle) +\(xp) XP\(bonus)",
            es: "Misión cumplida: \(shortTitle) +\(xp) XP\(bonus)"
        )
    }

    public static func levelUpToast(level: Int) -> String {
        pick(zh: "等级提升！Lv.\(level)", ja: "レベルアップ！Lv.\(level)", ko: "레벨 업! Lv.\(level)", en: "Level up! Lv.\(level)", fr: "Niveau supérieur ! Niv. \(level)", es: "¡Subes de nivel! Nv. \(level)")
    }

    // MARK: - Game Over

    public static var runEnded: String {
        pick(zh: "奔跑终止", ja: "逃亡終了", ko: "도주 종료", en: "Run Ended", fr: "Course terminée", es: "Carrera terminada")
    }

    public static var newRecord: String {
        milestoneNewRecord
    }

    public static var dailyBest: String {
        pick(zh: "今日最佳", ja: "今日のベスト", ko: "오늘의 최고", en: "DAILY BEST", fr: "RECORD DU JOUR", es: "RÉCORD DEL DÍA")
    }

    public static var dailyBadge: String {
        pick(zh: "每日", ja: "デイリー", ko: "일일", en: "DAILY", fr: "QUOTIDIEN", es: "DIARIO")
    }

    public static var distance: String {
        pick(zh: "距离", ja: "距離", ko: "거리", en: "Distance", fr: "Distance", es: "Distancia")
    }

    public static var maxCombo: String {
        pick(zh: "最高连击", ja: "最大コンボ", ko: "최대 콤보", en: "Max Combo", fr: "Combo max", es: "Combo máx.")
    }

    public static var perfectJumps: String {
        pick(zh: "完美起跳", ja: "パーフェクトジャンプ", ko: "퍼펙트 점프", en: "Perfect Jumps", fr: "Sauts parfaits", es: "Saltos perfectos")
    }

    public static var slides: String {
        pick(zh: "滑铲", ja: "スライディング", ko: "슬라이딩", en: "Slides", fr: "Glissades", es: "Deslizamientos")
    }

    public static var dashes: String {
        pick(zh: "冲刺", ja: "ダッシュ", ko: "대시", en: "Dashes", fr: "Sprints", es: "Impulsos")
    }

    public static var statFlights: String {
        pick(zh: "起飞", ja: "飛行", ko: "비행", en: "Flights", fr: "Vols", es: "Vuelos")
    }

    public static var playAgain: String {
        pick(zh: "再逃一次", ja: "もう一度逃げる", ko: "다시 도망가기", en: "Escape Again", fr: "S'évader encore", es: "Escapar otra vez")
    }

    public static var backToTitle: String {
        returnToMenu
    }

    // MARK: - Game Over Payslip

    /// Headline over the distance: "You escaped the office".
    public static var escapeHeadline: String {
        pick(zh: "成功逃离办公室", ja: "オフィスから脱出", ko: "회사 탈출 성공", en: "You escaped the office", fr: "Évasion du bureau réussie", es: "Escapaste de la oficina")
    }

    public static var metersUnit: String {
        pick(zh: "米", ja: "m", ko: "m", en: "m", fr: "m", es: "m")
    }

    public static var payEarnedLabel: String {
        pick(zh: "本局薪水", ja: "今回の給料", ko: "이번 판 급여", en: "Pay earned", fr: "Paie gagnée", es: "Sueldo ganado")
    }

    /// Office-flavored verdict under the salary. Thresholds keep early runs encouraging.
    public static func payRemark(forSalary salary: Int) -> String {
        switch salary {
        case ..<100:
            return pick(zh: "够买一杯美式，今天先活下去", ja: "コーヒー1杯分。今日はまず生き延びよう", ko: "아메리카노 한 잔 값. 오늘은 이만", en: "Covers one coffee. You live to escape again.", fr: "De quoi payer un café. On retentera demain.", es: "Alcanza para un café. Mañana será otro día.")
        case ..<500:
            return pick(zh: "加班费没结，先把沙拉钱赚回来", ja: "残業代は出ない。まず昼ごはん代を", ko: "야근수당은 없지만 점심값은 벌었다", en: "No overtime pay, but lunch is covered.", fr: "Pas d'heures sup' payées, mais le déjeuner est assuré.", es: "Sin horas extra pagadas, pero la comida está cubierta.")
        case ..<2_000:
            return pick(zh: "今天的加班费，你自己跑回来了", ja: "今日の残業代、自分の脚で取り戻した", ko: "오늘의 야근수당, 내 두 다리로 받아냈다", en: "Today's overtime pay, earned on your own two feet.", fr: "Les heures sup' du jour, gagnées à la sueur de tes jambes.", es: "Las horas extra de hoy, ganadas a puro correr.")
        case ..<5_000:
            return pick(zh: "老板看到这张工资条会心疼", ja: "この給与明細を見たら部長が腹を痛める", ko: "이 급여명세서를 보면 부장이 배가 아플 것이다", en: "This payslip would give the boss chest pains.", fr: "Cette fiche de paie ferait mal au cœur du patron.", es: "Esta nómina le daría un infarto al jefe.")
        default:
            return pick(zh: "这薪水，够你辞职带薪休假一个月", ja: "この給料なら辞めて1ヶ月休める", ko: "이 급여라면 퇴사하고 한 달 쉰어도 된다", en: "Enough to quit and take a month off.", fr: "De quoi démissionner et prendre un mois de congé.", es: "Suficiente para renunciar y tomarte un mes libre.")
        }
    }

    /// Best salary for the current mode. Records are saved only after the run, so they
    /// already include this run; a record run is labeled as the new best.
    public static func bestSalaryLine(_ salary: Int, isRecord: Bool, isDaily: Bool) -> String {
        let pay = salaryText(salary)
        if isRecord {
            if isDaily {
                return pick(zh: "今日最高薪水 \(pay)", ja: "今日の最高給料 \(pay)", ko: "오늘의 최고 급여 \(pay)", en: "Best pay today \(pay)", fr: "Meilleure paie du jour \(pay)", es: "Mejor sueldo de hoy \(pay)")
            }
            return pick(zh: "最高薪水 \(pay)", ja: "最高給料 \(pay)", ko: "최고 급여 \(pay)", en: "Best pay \(pay)", fr: "Meilleure paie \(pay)", es: "Mejor sueldo \(pay)")
        }
        if isDaily {
            return pick(zh: "今日最高 \(pay)", ja: "今日の最高 \(pay)", ko: "오늘 최고 \(pay)", en: "Today's best \(pay)", fr: "Record du jour \(pay)", es: "Récord de hoy \(pay)")
        }
        return pick(zh: "最高 \(pay)", ja: "最高 \(pay)", ko: "최고 \(pay)", en: "Best \(pay)", fr: "Record \(pay)", es: "Récord \(pay)")
    }

    public static var shareToX: String {
        pick(zh: "分享", ja: "投稿", ko: "공유", en: "Post", fr: "Publier", es: "Publicar")
    }

    // Short labels for the small stat chips on the payslip card.
    public static var maxComboShort: String {
        pick(zh: "连击", ja: "コンボ", ko: "콤보", en: "Combo", fr: "Combo", es: "Combo")
    }

    public static var perfectJumpsShort: String {
        pick(zh: "完美", ja: "完璧", ko: "퍼펙트", en: "Perfect", fr: "Parfaits", es: "Perfectos")
    }

    public static var shareOther: String {
        pick(zh: "分享到其他应用", ja: "他のアプリでシェア", ko: "다른 앱으로 공유", en: "Share elsewhere", fr: "Partager ailleurs", es: "Compartir en otra app")
    }

    /// Prefilled post for the share sheet and the X composer.
    /// Live App Store download URL included when sharing results to X or other apps.
    public static let appStoreURL = "https://apps.apple.com/app/off-the-clock-escape/id6849879773"

    public static func shareMessage(meters: Int, salary: Int, outfitStage: Int, isDaily: Bool) -> String {
        let distance = groupedNumber(meters)
        let pay = salaryText(salary)
        let rank = outfitRank(forStage: outfitStage)
        let title = appTitle
        let body: String
        if isDaily {
            body = pick(
                zh: "今日挑战：逃离办公室 \(distance) 米，挣到 \(pay) 薪水（\(rank)）。你能跑多远？",
                ja: "今日の挑戦：オフィスから\(distance)m脱出し、給料\(pay)を獲得（\(rank)）。あなたはどこまで逃げられる？",
                ko: "오늘의 도전: 회사에서 \(distance)m 탈출, 급여 \(pay) 획득(\(rank)). 당신은 얼마나 멀리 도망갈 수 있나요?",
                en: "Daily challenge: escaped the office by \(distance) m and earned \(pay) in pay (\(rank)). How far can you run?",
                fr: "Défi du jour : \(distance) m de fuite hors du bureau et \(pay) de paie (\(rank)). Jusqu'où iras-tu ?",
                es: "Reto diario: escapé de la oficina \(distance) m y gané \(pay) de sueldo (\(rank)). ¿Hasta dónde llegas tú?"
            )
        } else {
            body = pick(
                zh: "今天我逃离办公室 \(distance) 米，挣到 \(pay) 薪水（\(rank)）。你能跑多远？",
                ja: "今日はオフィスから\(distance)m脱出し、給料\(pay)を獲得（\(rank)）。あなたはどこまで逃げられる？",
                ko: "오늘 회사에서 \(distance)m 탈출하고 급여 \(pay)를 받았다(\(rank)). 당신은 얼마나 멀리 도망갈 수 있나요?",
                en: "I escaped the office by \(distance) m today and earned \(pay) in pay (\(rank)). How far can you run?",
                fr: "Aujourd'hui j'ai fui le bureau sur \(distance) m et gagné \(pay) (\(rank)). Jusqu'où iras-tu ?",
                es: "Hoy escapé de la oficina \(distance) m y gané \(pay) de sueldo (\(rank)). ¿Hasta dónde llegas tú?"
            )
        }
        return "\(body) — \(title) #OffTheClock\n\(appStoreURL)"
    }

    // MARK: - Highlight Clip

    public static var highlightTitle: String {
        pick(zh: "精彩片段", ja: "ハイライト", ko: "하이라이트", en: "Highlight", fr: "Temps fort", es: "Momento destacado")
    }

    public static var highlightPreparing: String {
        pick(zh: "正在挑选精彩片段…", ja: "ハイライトを選んでいます…", ko: "하이라이트를 고르는 중…", en: "Picking the best moment…", fr: "Sélection du meilleur moment…", es: "Eligiendo el mejor momento…")
    }

    public static var highlightExporting: String {
        pick(zh: "正在导出片段…", ja: "クリップを書き出し中…", ko: "클립 내보내는 중…", en: "Exporting clip…", fr: "Export du clip…", es: "Exportando el clip…")
    }

    public static var highlightSave: String {
        pick(zh: "保存", ja: "保存", ko: "저장", en: "Save", fr: "Enregistrer", es: "Guardar")
    }

    public static var highlightShareClip: String {
        pick(zh: "分享片段", ja: "クリップをシェア", ko: "클립 공유", en: "Share clip", fr: "Partager le clip", es: "Compartir clip")
    }

    public static var highlightSaved: String {
        pick(zh: "已保存到相册", ja: "写真に保存しました", ko: "사진에 저장했어요", en: "Saved to Photos", fr: "Enregistré dans Photos", es: "Guardado en Fotos")
    }

    public static var highlightSaveDenied: String {
        pick(zh: "没有相册权限，可在设置中允许添加照片", ja: "写真へのアクセスがありません。設定で追加を許可してください", ko: "사진 접근 권한이 없어요. 설정에서 추가를 허용해 주세요", en: "No Photos access. Allow adding photos in Settings.", fr: "Pas d'accès aux photos. Autorisez l'ajout dans Réglages.", es: "Sin acceso a Fotos. Permite añadir fotos en Ajustes.")
    }

    public static var highlightSaveFailed: String {
        pick(zh: "保存失败，请重试", ja: "保存できませんでした。もう一度お試しください", ko: "저장하지 못했어요. 다시 시도해 주세요", en: "Couldn't save. Please try again.", fr: "Échec de l'enregistrement. Réessayez.", es: "No se pudo guardar. Inténtalo de nuevo.")
    }

    public static var highlightFailed: String {
        pick(zh: "这次没能生成片段", ja: "今回はクリップを作成できませんでした", ko: "이번에는 클립을 만들지 못했어요", en: "No clip this time", fr: "Pas de clip cette fois", es: "Esta vez no hay clip")
    }

    public static var highlightSkippedLowStorage: String {
        pick(zh: "存储空间不足，本局未录制精彩片段", ja: "空き容量が少ないため、今回は録画しませんでした", ko: "저장 공간이 부족해 이번 판은 녹화하지 않았어요", en: "Recording skipped: low storage", fr: "Enregistrement ignoré : stockage insuffisant", es: "Grabación omitida: poco espacio")
    }

    public static var highlightSkippedPerformance: String {
        pick(zh: "为保持游戏流畅，已暂停精彩片段录制", ja: "動作を滑らかに保つため録画を停止しました", ko: "게임을 원활하게 유지하기 위해 녹화를 중지했어요", en: "Recording stopped to keep the game smooth", fr: "Enregistrement arrêté pour garder le jeu fluide", es: "Grabación detenida para mantener el juego fluido")
    }

    public static var highlightDeleteHint: String {
        pick(zh: "不保存就会删除", ja: "保存しないと削除されます", ko: "저장하지 않으면 삭제돼요", en: "Deleted unless you save it", fr: "Supprimé sauf si vous l'enregistrez", es: "Se borra si no lo guardas")
    }

    public static var highlightRecordingIndicator: String {
        pick(zh: "录制中", ja: "録画中", ko: "녹화 중", en: "REC", fr: "REC", es: "REC")
    }

    public static var highlightToggle: String {
        pick(zh: "精彩片段录制", ja: "ハイライト録画", ko: "하이라이트 녹화", en: "Highlight recording", fr: "Enregistrement des temps forts", es: "Grabación de momentos")
    }

    /// Clip length like "14 s".
    public static func highlightDuration(_ seconds: TimeInterval) -> String {
        let whole = max(1, Int(seconds.rounded()))
        return pick(zh: "\(whole) 秒", ja: "\(whole)秒", ko: "\(whole)초", en: "\(whole) s", fr: "\(whole) s", es: "\(whole) s")
    }

    // MARK: - Epitaphs

    public static var bossLockWarning: String {
        pick(zh: "老板出手后下滑躲避", ja: "投げたら下にスライド", ko: "던지면 아래로 슬라이드", en: "BOSS · SLIDE AFTER THROW", fr: "PATRON · GLISSE APRÈS LE LANCER", es: "JEFE · DESLIZA TRAS EL LANZAMIENTO")
    }

    public static var epitaphBossFlavor: String {
        pick(zh: "下班路上还躲不过老板的电脑", ja: "帰り道でも部長のPCから逃げられなかった", ko: "퇴근길에도 상사의 컴퓨터를 피하지 못했다", en: "The boss's computer followed you home", fr: "L'ordinateur du patron vous a rattrapé", es: "El ordenador del jefe te alcanzó")
    }

    public static var epitaphBombTitle: String {
        pick(zh: "老板笔记本命中", ja: "部長のノートPCが命中", ko: "부장의 노트북에 명중", en: "Hit by the Boss's Laptop", fr: "Touché par l'ordinateur du patron", es: "Alcanzado por el portátil del jefe")
    }

    /// Boss death. Each city throws a different device, so this does not name a laptop.
    public static var epitaphBossTitle: String {
        pick(zh: "老板扔出的设备命中", ja: "部長が投げた機器が命中", ko: "상사가 던진 기기에 명중", en: "Hit by What the Boss Threw", fr: "Touché par ce que le patron a lancé", es: "Alcanzado por lo que lanzó el jefe")
    }

    /// Caught by the chasing boss in a suit.
    public static var epitaphBossCatchTitle: String {
        pick(zh: "被西服老板抓住，押回公司上班", ja: "スーツの部長に捕まり、会社へ連れ戻された", ko: "양복 입은 상사에게 잡혀 회사로 끌려갔다", en: "Caught by the Boss and Taken Back to Work", fr: "Rattrapé par le patron et ramené au travail", es: "Atrapado por el jefe y devuelto al trabajo")
    }

    public static var epitaphBossCatchFlavor: String {
        pick(zh: "老板在天台上追上了你：今天的班，还没上完", ja: "屋上で部長に追いつかれた。今日の仕事はまだ終わっていない", ko: "옥상에서 상사가 따라잡았다. 오늘 업무는 아직 끝나지 않았다", en: "The boss caught up with you on the roof. Today's shift isn't over", fr: "Le patron vous a rattrapé sur le toit. La journée n'est pas finie", es: "El jefe te alcanzó en la azotea. La jornada de hoy no ha terminado")
    }

    /// Warning shown while the chasing boss is about to appear.
    public static var chaseBossWarning: String {
        pick(zh: "老板追来了！快跑", ja: "部長が追ってくる！走れ", ko: "상사가 쫓아온다! 달려", en: "THE BOSS IS COMING! RUN", fr: "LE PATRON ARRIVE ! COUREZ", es: "¡VIENE EL JEFE! CORRE")
    }

    public static var chaseBossAppeared: String {
        pick(zh: "加速甩掉老板", ja: "加速して振り切れ", ko: "가속해서 따돌려라", en: "SPEED UP TO SHAKE HIM", fr: "ACCÉLÉREZ POUR LE SEMER", es: "ACELERA PARA DESPISTARLO")
    }

    public static var epitaphBombFlavor: String {
        pick(zh: "这台电脑算工伤吗？", ja: "このパソコン、労災になる？", ko: "이 노트북, 산재 처리 되나요?", en: "Does this count as workers' comp?", fr: "Ça compte comme accident du travail ?", es: "¿Esto cuenta como accidente laboral?")
    }

    public static var epitaphHallwayTitle: String {
        pick(zh: "一头撞回会议室", ja: "会議室に激突", ko: "회의실로 다시 돌진", en: "Back into the Meeting Room", fr: "Retour forcé en salle de réunion", es: "De vuelta a la sala de reuniones")
    }

    public static var epitaphHallwayFlavor: String {
        pick(zh: "差一点就冲出玻璃幕墙", ja: "あと少しでガラスの壁を抜けられた", ko: "유리 바깥벽을 빠져나갈 뻔했는데", en: "So close to breaking out of the glass wall", fr: "Si près de franchir la façade vitrée", es: "Tan cerca de atravesar la fachada de cristal")
    }

    public static var epitaphCollapseTitle: String {
        pick(zh: "撞上塌陷楼层", ja: "崩落する階に激突", ko: "무너지는 층에 충돌", en: "Hit a Collapsing Floor", fr: "Percuté par un étage qui s'effondre", es: "Choque contra un piso que se derrumba")
    }

    public static var epitaphCollapseFlavor: String {
        pick(zh: "公司还没倒，楼先塌了", ja: "会社より先にビルが崩れた", ko: "회사보다 건물이 먼저 무너졌다", en: "The building collapsed before the company did", fr: "L'immeuble s'est effondré avant l'entreprise", es: "El edificio cayó antes que la empresa")
    }

    public static var epitaphBombWallTitle: String {
        pick(zh: "被笔记本震飞撞墙", ja: "ノートPCの衝撃で壁に激突", ko: "노트북 충격으로 벽에 충돌", en: "Blasted into the Wall", fr: "Projeté contre le mur", es: "Lanzado contra la pared")
    }

    public static var epitaphBombWallFlavor: String {
        pick(zh: "DDL 冲击波太猛了", ja: "締切の衝撃波が強すぎた", ko: "마감 충격파가 너무 거쎄다", en: "The deadline shockwave hit hard", fr: "L'onde de choc de la deadline a frappé fort", es: "La onda expansiva de la fecha límite pegó fuerte")
    }

    public static var epitaphCraneTitle: String {
        pick(zh: "撞上高空维修架", ja: "高所作業の足場に激突", ko: "고소 작업대에 충돌", en: "Hit the Maintenance Rig", fr: "Percuté par l'échafaudage", es: "Choque contra el andamio")
    }

    public static var epitaphCraneFlavor: String {
        pick(zh: "连外墙都在催你加班", ja: "外壁まで残業を催促してくる", ko: "외벽까지 야근을 재촉한다", en: "Even the facade wants overtime", fr: "Même la façade réclame des heures sup'", es: "Hasta la fachada pide horas extra")
    }

    public static var epitaphBillboardTitle: String {
        pick(zh: "撞上 KPI 看板", ja: "KPI看板に激突", ko: "KPI 게시판에 충돌", en: "Slammed into the KPI Board", fr: "Écrasé contre le tableau des KPI", es: "Estrellado contra el panel de KPI")
    }

    public static var epitaphBillboardFlavor: String {
        pick(zh: "季度指标拦住了去路", ja: "四半期目標が出口を塞いだ", ko: "분기 목표가 출구를 막았다", en: "Quarterly targets blocked your exit", fr: "Les objectifs trimestriels ont bloqué la sortie", es: "Los objetivos trimestrales bloquearon la salida")
    }

    public static var epitaphStampTitle: String {
        pick(zh: "被巨型驳回章拍扁", ja: "巨大な却下スタンプに潰された", ko: "거대한 반려 도장에 깔렸다", en: "Flattened by the REJECT Stamp", fr: "Aplati par le tampon REFUSÉ", es: "Aplastado por el sello RECHAZADO")
    }

    public static var epitaphStampFlavor: String {
        pick(zh: "审批未通过，回去重改", ja: "承認されません。やり直しです", ko: "승인 거부. 다시 작성하세요.", en: "Denied. Back to revisions.", fr: "Refusé. À revoir.", es: "Denegado. Vuelve a revisarlo.")
    }

    public static var epitaphWallTitle: String {
        pick(zh: "狠狠撞上写字楼外墙", ja: "オフィスビルの外壁に激突", ko: "사무동 외벽에 정통으로 충돌", en: "Hit the Office Wall", fr: "Percuté le mur de l'immeuble", es: "Choque contra el muro de la oficina")
    }

    public static var epitaphWallFlavor: String {
        pick(zh: "起跳时机慢了半拍", ja: "ジャンプが半拍遅れた", ko: "점프 타이밍이 반 박자 늦었다", en: "Missed the jump by half a beat", fr: "Le saut a raté d'un demi-temps", es: "El salto llegó medio tiempo tarde")
    }

    public static var epitaphRigFallTitle: String {
        pick(zh: "擦窗架失足", ja: "窓掃除ゴンドラから踏み外し", ko: "창문 작업대에서 미끄러짐", en: "Slipped off the Window Rig", fr: "Glissé de la nacelle", es: "Resbaló de la plataforma")
    }

    public static var epitaphRigFallFlavor: String {
        pick(zh: "安全带条款比绳索更长", ja: "安全帯の免責条項がロープより長い", ko: "안전벨트 면책 조항이 로프보다 길다", en: "The harness disclaimer was longer than the rope", fr: "La clause du harnais était plus longue que la corde", es: "La cláusula del arnés era más larga que la cuerda")
    }

    public static var epitaphBillboardFallTitle: String {
        pick(zh: "KPI 看板坠落", ja: "KPI看板から墜落", ko: "KPI 게시판에서 추락", en: "Fell off the KPI Board", fr: "Tombé du tableau des KPI", es: "Caída desde el panel de KPI")
    }

    public static var epitaphBillboardFallFlavor: String {
        pick(zh: "指标没完成，人先掉下去了", ja: "目標未達のまま、先に落ちた", ko: "목표는 못 채우고 먼저 떨어졌다", en: "Missed the target, then the ledge", fr: "Objectif raté, puis le rebord", es: "Falló la meta y luego el borde")
    }

    public static var epitaphCollapseFallFlavor: String {
        pick(zh: "楼板比绩效先崩了", ja: "第4四半期より先に床が折れた", ko: "4분기보다 바닥이 먼저 무너졌다", en: "The floor failed before Q4 did", fr: "Le sol a lâché avant le quatrième trimestre", es: "El suelo cedió antes que el cuarto trimestre")
    }

    public static var epitaphHallwayFallTitle: String {
        pick(zh: "破窗失足", ja: "着地に失敗", ko: "착지 실패", en: "Missed the Landing", fr: "Atterrissage raté", es: "Aterrizaje fallido")
    }

    public static var epitaphHallwayFallFlavor: String {
        pick(zh: "玻璃碎了，落点还在开会", ja: "ガラスは割れた。着地点はまだ会議中。", ko: "유리는 깨졌다. 착지 지점은 아직 회의 중.", en: "The glass broke. The landing stayed in a meeting.", fr: "La vitre a cédé. L'atterrissage était encore en réunion.", es: "El cristal cedió. El aterrizaje seguía en una reunión.")
    }

    public static var epitaphStampFallTitle: String {
        pick(zh: "驳回章震落", ja: "却下スタンプに叩き落とされた", ko: "반려 도장에 떨어졌다", en: "Knocked Down by the REJECT Stamp", fr: "Renversé par le tampon REFUSÉ", es: "Derribado por el sello RECHAZADO")
    }

    public static var epitaphStampFallFlavor: String {
        pick(zh: "盖章力度超出岗位说明书", ja: "押印の力が職務記述を超えていた", ko: "도장 힘이 업무 명세서를 넘었다", en: "Stamp force exceeded the job description", fr: "La force du tampon dépassait la fiche de poste", es: "La fuerza del sello superó la descripción del puesto")
    }

    public static var epitaphGapTitle: String {
        pick(zh: "掉进楼间风口", ja: "ビルの隙間に墜落", ko: "건물 사이로 추락", en: "Dropped into the Gap", fr: "Tombé dans le vide", es: "Caída al vacío")
    }

    public static var epitaphGapFlavor: String {
        pick(zh: "工位还在，人先下班了", ja: "机はそのまま。本人はもう退社済み。", ko: "책상은 그대로. 본인은 이미 퇴근.", en: "Your desk is still there. You already clocked out.", fr: "Votre bureau est toujours là. Vous avez déjà pointé.", es: "Tu escritorio sigue ahí. Tú ya fichaste la salida.")
    }

    // MARK: - Themes

    public static func themeLabel(for theme: GameTheme) -> String {
        switch theme {
        case .sunny: return pick(zh: "晴天", ja: "晴れ", ko: "맑음", en: "SUNNY", fr: "SOLEIL", es: "SOLEADO")
        case .day: return pick(zh: "白天", ja: "昼", ko: "낮", en: "DAY", fr: "JOUR", es: "DÍA")
        case .night: return pick(zh: "晚上", ja: "夜", ko: "밤", en: "NIGHT", fr: "NUIT", es: "NOCHE")
        case .rain: return pick(zh: "雨", ja: "雨", ko: "비", en: "RAIN", fr: "PLUIE", es: "LLUVIA")
        case .snow: return pick(zh: "雪", ja: "雪", ko: "눈", en: "SNOW", fr: "NEIGE", es: "NIEVE")
        }
    }

    public static func themeDisplayName(for theme: GameTheme) -> String {
        themeLabel(for: theme)
    }

    public static func themeEffectLabel(for theme: GameTheme) -> String {
        switch theme {
        case .sunny:
            return pick(zh: "充能+25% · 轻松起飞", ja: "充電+25% · 爽快ダッシュ", ko: "충전+25% · 가벼운 대시", en: "+25% energy · easy dash", fr: "+25 % énergie · élan facile", es: "+25 % energía · impulso ágil")
        case .day:
            return pick(zh: "标准平衡", ja: "標準バランス", ko: "표준 밸런스", en: "Balanced baseline", fr: "Équilibre standard", es: "Equilibrio base")
        case .night:
            return pick(zh: "速度+8% · 踩点回能 · 探照夜航", ja: "速度+8% · ビート充電 · 夜灯", ko: "속도+8% · 비트 충전 · 야간 조명", en: "+8% speed · beat · spotlight", fr: "+8 % vitesse · rythme · phare", es: "+8 % veloc. · pulso · foco")
        case .rain:
            return pick(zh: "低重力阵风 · 薪水+15%", ja: "低重力と突風 · 給料+15%", ko: "저중력 돌풍 · 급여+15%", en: "Wind gusts · +15% pay", fr: "Rafales · +15 % paie", es: "Ráfagas · +15 % sueldo")
        case .snow:
            return pick(zh: "缓落+10% · 飞币+20% · 薪水+20%", ja: "緩降下 · 飛コイン+20% · 給料+20%", ko: "완만한 낙하 · 비행+20% · 급여+20%", en: "Soft fall · +20% coins & pay", fr: "Chute douce · +20 % pièces/paie", es: "Caída suave · +20 % monedas/pago")
        }
    }

    // MARK: - Cities

    public static func cityLabel(for city: GameCity) -> String {
        switch city {
        case .newYork: return pick(zh: "纽约", ja: "ニューヨーク", ko: "뉴욕", en: "New York", fr: "New York", es: "Nueva York")
        case .losAngeles: return pick(zh: "洛杉矶", ja: "ロサンゼルス", ko: "로스앤젤레스", en: "Los Angeles", fr: "Los Angeles", es: "Los Ángeles")
        case .sanFrancisco: return pick(zh: "旧金山", ja: "サンフランシスコ", ko: "샌프란시스코", en: "San Francisco", fr: "San Francisco", es: "San Francisco")
        case .tokyo: return pick(zh: "东京", ja: "東京", ko: "도쿄", en: "Tokyo", fr: "Tokyo", es: "Tokio")
        case .london: return pick(zh: "伦敦", ja: "ロンドン", ko: "런던", en: "London", fr: "Londres", es: "Londres")
        case .barcelona: return pick(zh: "巴塞罗那", ja: "バルセロナ", ko: "바르셀로나", en: "Barcelona", fr: "Barcelone", es: "Barcelona")
        case .beijing: return pick(zh: "北京", ja: "北京", ko: "베이징", en: "Beijing", fr: "Pékin", es: "Pekín")
        case .shanghai: return pick(zh: "上海", ja: "上海", ko: "상하이", en: "Shanghai", fr: "Shanghai", es: "Shanghái")
        case .bangkok: return pick(zh: "曼谷", ja: "バンコク", ko: "방콕", en: "Bangkok", fr: "Bangkok", es: "Bangkok")
        }
    }

    // MARK: - City Pack

    public static var cityLocked: String {
        pick(zh: "未解锁", ja: "ロック中", ko: "잠김", en: "Locked", fr: "Verrouillée", es: "Bloqueada")
    }

    public static var cityPackTitle: String {
        pick(zh: "解锁全部 8 座城市", ja: "残り8都市をアンロック", ko: "나머지 8개 도시 잠금 해제", en: "Unlock all 8 cities", fr: "Débloquer les 8 villes", es: "Desbloquear las 8 ciudades")
    }

    public static var cityPackFreeBadge: String {
        pick(zh: "纽约免费", ja: "NY無料", ko: "뉴욕 무료", en: "NYC FREE", fr: "NY GRATUIT", es: "NY GRATIS")
    }

    public static var menuOptionsAction: String {
        pick(zh: "设置与操作", ja: "設定と操作", ko: "설정 및 조작", en: "Options & Controls", fr: "Options et commandes", es: "Opciones y controles")
    }

    public static var menuOptionsThemeLabel: String {
        pick(zh: "天气主题", ja: "テーマ", ko: "테마", en: "Theme", fr: "Thème", es: "Tema")
    }

    public static var menuOptionsMusicLabel: String {
        pick(zh: "背景音乐", ja: "BGM", ko: "배경음악", en: "Music", fr: "Musique", es: "Música")
    }

    public static var cityPackBody: String {
        pick(
            zh: "一次购买，永久解锁。纽约免费。",
            ja: "一度の購入でずっと使えます。ニューヨークは無料です。",
            ko: "한 번 구매로 영구 이용. 뉴욕은 무료입니다.",
            en: "One purchase, yours forever. New York stays free.",
            fr: "Un seul achat, à vous pour toujours. New York reste gratuite.",
            es: "Una sola compra, para siempre. Nueva York sigue siendo gratis."
        )
    }

    public static func cityPackBuy(price: String) -> String {
        pick(zh: "购买 · \(price)", ja: "購入 · \(price)", ko: "구매 · \(price)", en: "Buy · \(price)", fr: "Acheter · \(price)", es: "Comprar · \(price)")
    }

    public static var cityPackLoading: String {
        pick(zh: "正在加载价格…", ja: "価格を読み込み中…", ko: "가격 불러오는 중…", en: "Loading price…", fr: "Chargement du prix…", es: "Cargando precio…")
    }

    public static var cityPackRetry: String {
        pick(zh: "重新加载价格", ja: "価格を再読み込み", ko: "가격 다시 불러오기", en: "Reload price", fr: "Recharger le prix", es: "Volver a cargar el precio")
    }

    public static var cityPackRestore: String {
        pick(zh: "恢复购买", ja: "購入を復元", ko: "구매 복원", en: "Restore Purchase", fr: "Restaurer l'achat", es: "Restaurar compra")
    }

    public static var cityPackClose: String {
        pick(zh: "关闭", ja: "閉じる", ko: "닫기", en: "Close", fr: "Fermer", es: "Cerrar")
    }

    public static var cityPackPending: String {
        pick(
            zh: "等待家长批准，批准后自动解锁。",
            ja: "保護者の承認待ちです。承認されると自動でアンロックされます。",
            ko: "보호자 승인을 기다리는 중입니다. 승인되면 자동으로 잠금 해제됩니다.",
            en: "Waiting for approval. The cities unlock once it is approved.",
            fr: "En attente d'approbation. Les villes se débloquent dès qu'elle est accordée.",
            es: "Esperando aprobación. Las ciudades se desbloquean cuando se apruebe."
        )
    }

    public static var cityPackUnverified: String {
        pick(
            zh: "无法验证这次购买，城市没有解锁。",
            ja: "購入を確認できなかったため、都市はアンロックされていません。",
            ko: "구매를 확인할 수 없어 도시가 잠금 해제되지 않았습니다.",
            en: "This purchase could not be verified, so the cities stay locked.",
            fr: "Cet achat n'a pas pu être vérifié, les villes restent verrouillées.",
            es: "No se pudo verificar la compra, así que las ciudades siguen bloqueadas."
        )
    }

    public static var cityPackUnavailable: String {
        pick(
            zh: "暂时无法购买，请稍后再试。",
            ja: "現在購入できません。しばらくしてからもう一度お試しください。",
            ko: "지금은 구매할 수 없습니다. 잠시 후 다시 시도해 주세요.",
            en: "Purchases are unavailable right now. Try again later.",
            fr: "Achat indisponible pour le moment. Réessayez plus tard.",
            es: "La compra no está disponible ahora. Inténtalo más tarde."
        )
    }

    public static var cityPackNothingToRestore: String {
        pick(
            zh: "没有找到可恢复的购买。",
            ja: "復元できる購入が見つかりませんでした。",
            ko: "복원할 구매 내역이 없습니다.",
            en: "No purchase was found to restore.",
            fr: "Aucun achat à restaurer.",
            es: "No se encontró ninguna compra que restaurar."
        )
    }

    public static func cityTagline(for city: GameCity) -> String {
        switch city {
        case .newYork: return pick(zh: "高空广告牌", ja: "高層ビルの看板", ko: "고층 빌보드", en: "High billboards", fr: "Hauts panneaux", es: "Altas vallas")
        case .losAngeles: return pick(zh: "快节奏吊车", ja: "高速クレーン", ko: "고속 크레인", en: "Fast cranes", fr: "Grues rapides", es: "Grúas rápidas")
        case .sanFrancisco: return pick(zh: "高差大长坡", ja: "高低差と大脚", ko: "높낮이 구간", en: "Big drops", fr: "Grands écarts", es: "Grandes saltos")
        case .tokyo: return pick(zh: "霓虹电车 rush", ja: "ネオン電車", ko: "네온 전철", en: "Neon rail rush", fr: "Néons & rails", es: "Neón y tren")
        case .london: return pick(zh: "绵密缓落", ja: "ゆるやか降下", ko: "부드러운 낙하", en: "Soft float", fr: "Chute douce", es: "Caída suave")
        case .barcelona: return pick(zh: "短屋顶节奏", ja: "短い屋上連続", ko: "짧은 옥상 리듬", en: "Short roofs", fr: "Toits courts", es: "Techos cortos")
        case .beijing: return pick(zh: "经典早高峰", ja: "王道ラッシュ", ko: "정통 출근길", en: "Balanced rush", fr: "Rush classique", es: "Hora pico pura")
        case .shanghai: return pick(zh: "高密连廊", ja: "連廊ラッシュ", ko: "긴 회랑 구간", en: "Long hallways", fr: "Longs couloirs", es: "Pasillos largos")
        case .bangkok: return pick(zh: "密集横梁", ja: "低い梁が連続", ko: "연속 낮은 보", en: "Low beams", fr: "Poutres basses", es: "Vigas bajas")
        }
    }

    // MARK: - Districts

    public static func districtTitle(key: String) -> String {
        switch key {
        case "ny_brownstone":
            return pick(zh: "格林威治红砖", ja: "グリニッジのレンガ街", ko: "그리니치 벽돌 골목", en: "Brownstone Alley", fr: "Ruelle en grès brun", es: "Callejón brownstone")
        case "ny_bridge":
            return pick(zh: "布鲁克林大桥", ja: "ブルックリン橋", ko: "브루클린 다리", en: "Brooklyn Bridge", fr: "Pont de Brooklyn", es: "Puente de Brooklyn")
        case "ny_times":
            return pick(zh: "时代广场", ja: "タイムズスクエア", ko: "타임스 스퀘어", en: "Times Square", fr: "Times Square", es: "Times Square")
        case "ny_spire":
            return pick(zh: "曼哈顿尖塔", ja: "ミッドタウンの尖塔", ko: "미드타운 첨탑", en: "Midtown Spires", fr: "Flèches de Midtown", es: "Agujas de Midtown")
        case "la_studio":
            return pick(zh: "好莱坞影棚", ja: "ハリウッド撮影所", ko: "할리우드 스튜디오", en: "Studio Backlot", fr: "Studios de cinéma", es: "Estudios de cine")
        case "la_freeway":
            return pick(zh: "405 高速公路", ja: "405号線", ko: "405 고속도로", en: "405 Freeway", fr: "Autoroute 405", es: "Autopista 405")
        case "la_freeway_jam":
            return pick(zh: "405 高速堵车", ja: "405号線大渋滞", ko: "405 고속도로 정체", en: "405 Freeway Jam", fr: "Bouchon sur la 405", es: "Atasco en la 405")
        case "la_sunset":
            return pick(zh: "日落大道", ja: "サンセット大通り", ko: "선셋 대로", en: "Sunset Boulevard", fr: "Sunset Boulevard", es: "Sunset Boulevard")
        case "la_coast":
            return pick(zh: "圣莫尼卡海岸", ja: "サンタモニカ海岸", ko: "산타모니카 해변", en: "Pacific Coast", fr: "Côte Pacifique", es: "Costa del Pacífico")
        case "sf_ladies":
            return pick(zh: "彩绘女士街", ja: "ペインテッド・レディース", ko: "페인티드 레이디스", en: "Painted Ladies", fr: "Painted Ladies", es: "Painted Ladies")
        case "sf_cable":
            return pick(zh: "鲍威尔街缆车线", ja: "パウエル通り線", ko: "파월 거리 노선", en: "Powell St Cable Line", fr: "Ligne de Powell St", es: "Línea de Powell St")
        case "sf_bridge":
            return pick(zh: "金门大桥", ja: "ゴールデンゲート橋", ko: "금문교", en: "Golden Gate", fr: "Golden Gate", es: "Golden Gate")
        case "sf_fog":
            return pick(zh: "旧金山湾", ja: "サンフランシスコ湾", ko: "샌프란시스코만", en: "San Francisco Bay", fr: "Baie de San Francisco", es: "Bahía de San Francisco")
        case "tyo_shibuya":
            return pick(zh: "涩谷十字路口", ja: "渋谷スクランブル", ko: "시부야 스크램블", en: "Shibuya Crossing", fr: "Carrefour de Shibuya", es: "Cruce de Shibuya")
        case "tyo_traffic":
            return pick(zh: "首都高速", ja: "首都高速", ko: "수도고속도로", en: "Shuto Expressway", fr: "Autoroute Shuto", es: "Autopista Shuto")
        case "tyo_rail":
            return pick(zh: "山手线高架", ja: "山手線ガード下", ko: "야마노테선 고가", en: "Yamanote Viaduct", fr: "Viaduc Yamanote", es: "Viaducto Yamanote")
        case "tyo_tower":
            return pick(zh: "东京塔", ja: "東京タワー", ko: "도쿄 타워", en: "Tokyo Tower", fr: "Tour de Tokyo", es: "Torre de Tokio")
        case "ldn_brick":
            return pick(zh: "维多利亚砖巷", ja: "ビクトリア朝の路地", ko: "빅토리아 벽돌 골목", en: "Victorian Lane", fr: "Ruelle victorienne", es: "Callejón victoriano")
        case "ldn_bus":
            return pick(zh: "牛津街", ja: "オックスフォード通り", ko: "옥스퍼드 거리", en: "Oxford Street", fr: "Oxford Street", es: "Oxford Street")
        case "ldn_tube":
            return pick(zh: "伦敦地铁高架", ja: "地下鉄高架ライン", ko: "런던 지하철 고가", en: "Tube Viaduct", fr: "Viaduc du métro", es: "Viaducto del metro")
        case "ldn_bigben":
            return pick(zh: "大本钟", ja: "ビッグベン", ko: "빅벤", en: "Big Ben", fr: "Big Ben", es: "Big Ben")
        case "bcn_gothic":
            return pick(zh: "哥特老城区", ja: "ゴシック地区", ko: "고딕 지구", en: "Gothic Quarter", fr: "Quartier gothique", es: "Barrio Gótico")
        case "bcn_cabs":
            return pick(zh: "对角线大道", ja: "ディアゴナル通り", ko: "디아고날 대로", en: "Avinguda Diagonal", fr: "Avenue Diagonal", es: "Avenida Diagonal")
        case "bcn_mosaic":
            return pick(zh: "马赛克步道", ja: "モザイク遊歩道", ko: "모자이크 산책로", en: "Mosaic Promenade", fr: "Promenade mosaïque", es: "Paseo de mosaico")
        case "bcn_coast":
            return pick(zh: "地中海滨", ja: "地中海沿岸", ko: "지중해 해안", en: "Mediterranean Coast", fr: "Côte méditerranéenne", es: "Costa mediterránea")
        case "bj_hutong":
            return pick(zh: "北京胡同", ja: "北京の胡同", ko: "베이징 후퉁", en: "Beijing Hutongs", fr: "Hutongs de Pékin", es: "Hutongs de Pekín")
        case "bj_ring2":
            return pick(zh: "北京二环路", ja: "北京第二環状線", ko: "베이징 제2순환도로", en: "Second Ring Road", fr: "2e périphérique", es: "Segundo anillo")
        case "bj_ring2_jam":
            return pick(zh: "二环车潮", ja: "第二環状線ラッシュ", ko: "2환순환도로 정체", en: "2nd Ring Traffic", fr: "Trafic du 2e périph'", es: "Tráfico del 2.º anillo")
        case "bj_cbd":
            return pick(zh: "国贸 CBD", ja: "国貿 CBD", ko: "궈마오 CBD", en: "Guomao CBD", fr: "CBD de Guomao", es: "CBD de Guomao")
        case "bj_changan":
            return pick(zh: "长安街", ja: "長安街", ko: "창안제", en: "Chang’an Avenue", fr: "Avenue Chang’an", es: "Avenida Chang’an")
        case "sh_shikumen":
            return pick(zh: "石库门里弄", ja: "石庫門の路地", ko: "석고문 골목", en: "Shikumen Lanes", fr: "Ruelles Shikumen", es: "Callejones Shikumen")
        case "sh_elevated":
            return pick(zh: "延安高架", ja: "延安高架道路", ko: "옌안 고가도로", en: "Yan’an Elevated Road", fr: "Viaduc Yan’an", es: "Viaducto Yan’an")
        case "sh_lujiazui":
            return pick(zh: "陆家嘴霓虹", ja: "陸家嘴ネオン", ko: "루자쭈이 네온", en: "Lujiazui Skyline", fr: "Skyline de Lujiazui", es: "Horizonte de Lujiazui")
        case "sh_bund":
            return pick(zh: "外滩", ja: "外灘", ko: "와이탄", en: "The Bund", fr: "Le Bund", es: "El Bund")
        case "bkk_traffic":
            return pick(zh: "素坤逸路", ja: "スクンビット通り", ko: "수쿰빗 로드", en: "Sukhumvit Road", fr: "Route Sukhumvit", es: "Calle Sukhumvit")
        case "bkk_traffic_jam":
            return pick(zh: "素坤逸大堵车", ja: "スクンビット大渋滞", ko: "수쿰빗 대정체", en: "Sukhumvit Gridlock", fr: "Embouteillage Sukhumvit", es: "Atasco en Sukhumvit")
        case "bkk_bts":
            return pick(zh: "BTS 轻轨高架", ja: "BTS 高架鉄道", ko: "BTS 고가철도", en: "BTS Skytrain", fr: "Skytrain BTS", es: "Skytrain BTS")
        case "bkk_market":
            return pick(zh: "霓虹夜市", ja: "ネオン夜市", ko: "네온 야시장", en: "Neon Night Market", fr: "Marché nocturne néon", es: "Mercado nocturno neón")
        case "bkk_river":
            return pick(zh: "湄南河畔", ja: "チャオプラヤー川岸", ko: "짜오프라야 강변", en: "Chao Phraya River", fr: "Rives du Chao Phraya", es: "Río Chao Phraya")
        case "ny_bridge_jam":
            return pick(zh: "布鲁克林桥堵车", ja: "ブルックリン橋渋滞", ko: "브루클린 다리 정체", en: "Brooklyn Bridge Jam", fr: "Bouchon à Brooklyn", es: "Atasco en el puente")
        case "sf_cable_jam":
            return pick(zh: "鲍威尔街堵车", ja: "パウエル通り渋滞", ko: "파월 거리 정체", en: "Powell Street Jam", fr: "Bouchon sur Powell St", es: "Atasco en Powell St")
        case "tyo_traffic_jam":
            return pick(zh: "首都高堵车", ja: "首都高渋滞", ko: "수도고속도로 정체", en: "Shuto Expressway Jam", fr: "Bouchon sur la Shuto", es: "Atasco en la Shuto")
        case "ldn_bus_jam":
            return pick(zh: "牛津街堵车", ja: "オックスフォード通り渋滞", ko: "옥스퍼드 거리 정체", en: "Oxford Street Jam", fr: "Bouchon sur Oxford St", es: "Atasco en Oxford St")
        case "bcn_cabs_jam":
            return pick(zh: "对角线大道堵车", ja: "ディアゴナル通り渋滞", ko: "디아고날 대로 정체", en: "Diagonal Jam", fr: "Bouchon sur Diagonal", es: "Atasco en Diagonal")
        case "sh_elevated_jam":
            return pick(zh: "延安高架堵车", ja: "延安高架渋滞", ko: "옌안 고가도로 정체", en: "Yan’an Viaduct Jam", fr: "Bouchon sur Yan’an", es: "Atasco en Yan’an")
        default:
            return key
        }
    }

    // MARK: - Modifier Callouts

    public static var shieldSavedCallout: String {
        pick(zh: "护盾挡下！", ja: "シールド発動！", ko: "보호막 방어!", en: "SHIELD SAVED!", fr: "BOUCLIER !", es: "¡ESCUDO!")
    }

    // MARK: - City Abilities

    /// Short name shown on the HUD pill while the ability runs.
    public static func abilityName(_ ability: RunAbility) -> String {
        switch ability {
        case .grow: return pick(zh: "巨人", ja: "巨大化", ko: "거인", en: "GIANT", fr: "GÉANT", es: "GIGANTE")
        case .shrink: return pick(zh: "缩小", ja: "ミニ化", ko: "축소", en: "TINY", fr: "MINI", es: "MINI")
        case .slowMotion: return pick(zh: "慢动作", ja: "スロー", ko: "슬로모션", en: "SLOW-MO", fr: "RALENTI", es: "CÁMARA LENTA")
        case .springShoes: return pick(zh: "弹簧鞋", ja: "バネ靴", ko: "스프링 신발", en: "SPRINGS", fr: "RESSORTS", es: "MUELLES")
        case .umbrellaGlide: return pick(zh: "雨伞滑翔", ja: "傘グライド", ko: "우산 활공", en: "GLIDE", fr: "PLANÉ", es: "PLANEO")
        case .tripleJump: return pick(zh: "三连跳", ja: "三段ジャンプ", ko: "3단 점프", en: "TRIPLE JUMP", fr: "TRIPLE SAUT", es: "TRIPLE SALTO")
        case .briefcaseGuard: return pick(zh: "公文包", ja: "カバン防御", ko: "서류가방", en: "BRIEFCASE", fr: "MALLETTE", es: "MALETÍN")
        case .magnet: return pick(zh: "吸金", ja: "マグネット", ko: "자석", en: "MAGNET", fr: "AIMANT", es: "IMÁN")
        case .rush: return pick(zh: "冲刺", ja: "ラッシュ", ko: "질주", en: "RUSH", fr: "RUSH", es: "RUSH")
        }
    }

    public static var abilityAcquired: String {
        pick(zh: "已拾取", ja: "獲得", ko: "획득", en: "PICKED UP", fr: "OBTENU", es: "RECOGIDO")
    }

    public static func abilityHint(_ ability: RunAbility) -> String {
        switch ability {
        case .grow: return pick(zh: "撞碎矮障碍", ja: "低い障害を粉砕", ko: "낮은 장애물 파괴", en: "Smash low obstacles", fr: "Brise les obstacles bas", es: "Rompe obstáculos bajos")
        case .shrink: return pick(zh: "直接跑过横梁下方", ja: "梁の下を走り抜ける", ko: "빔 아래로 달려서 통과", en: "Run under beams", fr: "Cours sous les poutres", es: "Corre bajo las vigas")
        case .slowMotion: return pick(zh: "整个世界变慢", ja: "世界がスローになる", ko: "세상이 느려짐", en: "The world slows down", fr: "Le monde ralentit", es: "El mundo se ralentiza")
        case .springShoes: return pick(zh: "落地高弹 · 弹起后还能点两次", ja: "着地で高く跳ねる・空中でさらに2回", ko: "착지 시 높이 튕김 · 공중에서 두 번 더 탭", en: "High bounce · Tap twice in the air", fr: "Rebond haut · Deux sauts en l’air", es: "Rebote alto · Dos toques en el aire")
        case .umbrellaGlide: return pick(zh: "在空中缓慢下落", ja: "空中でゆっくり落下", ko: "공중에서 천천히 낙하", en: "Fall more slowly", fr: "Tombe plus lentement", es: "Cae más despacio")
        case .tripleJump: return pick(zh: "空中还能再点两次", ja: "空中でさらに2回タップ", ko: "공중에서 두 번 더 탭", en: "Tap twice more in the air", fr: "Touche deux fois en l’air", es: "Toca dos veces más en el aire")
        case .briefcaseGuard: return pick(zh: "生效期间持续格挡 · 击退老板", ja: "効果中は連続防御・上司を撃退", ko: "지속 방어 · 추격 보스 격퇴", en: "Blocks all hits · Repels boss", fr: "Bloque tout · Repousse le patron", es: "Bloquea todo · Repele al jefe")
        case .magnet: return pick(zh: "吸来附近的美元", ja: "近くのドルを引き寄せる", ko: "근처의 달러를 끌어당김", en: "Pulls in nearby dollars", fr: "Attire les dollars proches", es: "Atrae los dólares cercanos")
        case .rush: return pick(zh: "奔跑速度提升", ja: "走る速度が上がる", ko: "달리기 속도 증가", en: "Run faster", fr: "Cours plus vite", es: "Corre más rápido")
        }
    }

    public static func abilityAirJumpsLeft(_ count: Int) -> String {
        pick(zh: "剩余空中跳跃 \(count) 次", ja: "残り空中ジャンプ \(count) 回", ko: "남은 공중 점프 \(count)회",
             en: "Air jumps left: \(count)", fr: "Sauts en l’air restants : \(count)", es: "Saltos aéreos restantes: \(count)")
    }

    public static var abilityGuardSaved: String {
        pick(zh: "公文包挡下！", ja: "カバンが守った！", ko: "서류가방 방어!", en: "BRIEFCASE SAVED!", fr: "MALLETTE !", es: "¡MALETÍN!")
    }

    public static var abilityGuardRepelledBoss: String {
        pick(zh: "公文包击退老板！", ja: "カバンで上司を撃退！", ko: "서류가방으로 보스 격퇴!", en: "BOSS REPELLED!", fr: "PATRON REPOUSSÉ !", es: "¡JEFE REPELIDO!")
    }

    public static var windTailwindLabel: String {
        pick(zh: "顺风加速", ja: "追い風", ko: "순풍", en: "TAILWIND", fr: "VENT ARRIÈRE", es: "VIENTO A FAVOR")
    }

    public static var windHeadwindLabel: String {
        pick(zh: "逆风减速", ja: "向かい風", ko: "역풍", en: "HEADWIND", fr: "VENT DE FACE", es: "VIENTO EN CONTRA")
    }

    public static var beatBonusCallout: String {
        pick(zh: "卡点回能!", ja: "ビート回復!", ko: "비트 충전!", en: "BEAT BOOST!", fr: "RYTHME + !", es: "¡PULSO +!")
    }

    /// Shown when a crane charge rail pays out. The rail itself is marked with shapes, so this
    /// callout only confirms the result; it is never the sole signal.
    public static func craneRailChargeCallout(_ percent: Int) -> String {
        pick(zh: "滑轨蓄能 +\(percent)%", ja: "レールチャージ +\(percent)%", ko: "레일 충전 +\(percent)%", en: "RAIL CHARGE +\(percent)%", fr: "RAIL CHARGÉ +\(percent) %", es: "RAÍL CARGADO +\(percent)%")
    }

    public static var artComingSoonTag: String {
        pick(zh: "美术筹备中", ja: "アート準備中", ko: "아트 준비 중", en: "Art soon", fr: "Visuel bientôt", es: "Arte pronto")
    }

    // MARK: - Trail Skins & Cosmetic Shop

    public static func skinDisplayName(for skin: TrailSkin) -> String {
        switch skin {
        case .classic: return pick(zh: "下班残影", ja: "退社の残像", ko: "퇴근의 잔상", en: "CLOCK-OUT", fr: "FIN DE SERVICE", es: "FIN DE JORNADA")
        case .prism: return pick(zh: "PPT 幻彩", ja: "スライドの虹", ko: "슬라이드 무지개", en: "SLIDE DECK", fr: "DIAPORAMA", es: "DIAPOSITIVAS")
        case .neonDual: return pick(zh: "Excel 荧光线", ja: "表計算ネオン", ko: "스프레드시트 네온", en: "SPREADSHEET", fr: "TABLEUR", es: "HOJA DE CÁLCULO")
        case .sunset: return pick(zh: "晚霞冲刺", ja: "夕焼けダッシュ", ko: "노을 대시", en: "SUNSET RUSH", fr: "RUSH CRÉPUSCULE", es: "OCASO VELOZ")
        case .ember: return pick(zh: "咖啡热气", ja: "コーヒーの湯気", ko: "커피 김", en: "ESPRESSO", fr: "EXPRESSO", es: "EXPRÉS")
        case .arc: return pick(zh: "消息电弧", ja: "通知のアーク", ko: "알림 아크", en: "PING ARC", fr: "ARC DE NOTIF", es: "ARCO DE AVISO")
        case .sakura: return pick(zh: "樱花通勤", ja: "桜の通勤", ko: "벚꽃 출근", en: "SAKURA PETAL", fr: "PÉTALE SAKURA", es: "PÉTALO SAKURA")
        case .goldRush: return pick(zh: "年终奖碎金", ja: "賞与の金粉", ko: "보너스 금가루", en: "BONUS GOLD", fr: "PRIME D'OR", es: "BONO DORADO")
        case .aurora: return pick(zh: "极光夜航", ja: "オーロラ飛行", ko: "오로라 야간", en: "AURORA", fr: "AURORE", es: "AURORA")
        }
    }

    public static func auraDisplayName(for aura: PlayerAura) -> String {
        switch aura {
        case .none: return pick(zh: "素颜通勤", ja: "ナチュラル", ko: "기본", en: "NATURAL", fr: "NATUREL", es: "NATURAL")
        case .mintBreeze: return pick(zh: "清风护体", ja: "ミントの風", ko: "민트 바람", en: "MINT BREEZE", fr: "BRISE MENTHE", es: "BRISA MENTA")
        case .frostGlow: return pick(zh: "冰雾护体", ja: "フロスト光", ko: "서리 광채", en: "FROST GLOW", fr: "LUEUR GIVRE", es: "BRILLO HELADO")
        case .amberSpark: return pick(zh: "加班余温", ja: "残業の火花", ko: "야근 불꽃", en: "AMBER SPARK", fr: "ÉTINCELLE", es: "CHISPA ÁMBAR")
        case .violetMist: return pick(zh: "暮光紫雾", ja: "薄暮ミスト", ko: "보라 안개", en: "VIOLET MIST", fr: "BRUME VIOLETTE", es: "BRUMA VIOLETA")
        case .overtimeRed: return pick(zh: "KPI 狂暴", ja: "KPI オーラ", ko: "KPI 오라", en: "KPI FURY", fr: "FURIE KPI", es: "FURIA KPI")
        case .solarFlare: return pick(zh: "日落余晖", ja: "ソーラー光", ko: "태양 플레어", en: "SOLAR FLARE", fr: "ÉCLAT SOLAIRE", es: "DESTELLO SOLAR")
        case .rainbowHalo: return pick(zh: "准点光环", ja: "定時ヘイロー", ko: "정시 후광", en: "CLOCK HALO", fr: "HALO 18H", es: "HALO LIBRE")
        case .auroraRing: return pick(zh: "极光星环", ja: "極光リング", ko: "오로라 링", en: "AURORA RING", fr: "ANNEAU AURORE", es: "ANILLO AURORA")
        }
    }

    public static func tintDisplayName(for tint: PlayerTint) -> String {
        switch tint {
        case .original: return pick(zh: "原色风衣", ja: "オリジナル", ko: "기본 코트", en: "ORIGINAL", fr: "ORIGINAL", es: "ORIGINAL")
        case .midnight: return pick(zh: "深夜西装", ja: "ミッドナイト", ko: "미드나잇", en: "MIDNIGHT", fr: "MINUIT", es: "MEDIANOCHE")
        case .espresso: return pick(zh: "拿铁暖棕", ja: "エスプレッソ", ko: "에스프레소", en: "LATTE", fr: "CAFÉ", es: "CAFÉ")
        case .matcha: return pick(zh: "抹茶拿铁", ja: "抹茶ラテ", ko: "말차 라떼", en: "MATCHA", fr: "MATCHA", es: "MATCHA")
        case .sakura: return pick(zh: "春日粉雾", ja: "さくら", ko: "벚꽃", en: "SAKURA", fr: "SAKURA", es: "SAKURA")
        case .slateBlue: return pick(zh: "通勤雾蓝", ja: "スレート", ko: "슬레이트 블루", en: "SLATE BLUE", fr: "BLEU ARDOISE", es: "AZUL PIZARRA")
        case .cyber: return pick(zh: "赛博青柠", ja: "サイバー", ko: "사이버", en: "CYBER", fr: "CYBER", es: "CÍBER")
        case .neonViolet: return pick(zh: "霓虹魅紫", ja: "ネオン紫", ko: "네온 바이올렛", en: "NEON VIOLET", fr: "VIOLET NÉON", es: "VIOLETA NEÓN")
        case .gilded: return pick(zh: "金色传说", ja: "ゴールド", ko: "골드", en: "GILDED", fr: "DORÉ", es: "DORADO")
        }
    }

    public static var drawerTabMissions: String {
        pick(zh: "任务", ja: "ミッション", ko: "미션", en: "Missions", fr: "Missions", es: "Misiones")
    }

    public static var drawerTabShop: String {
        pick(zh: "外观商店", ja: "ショップ", ko: "상점", en: "Shop", fr: "Boutique", es: "Tienda")
    }

    public static var shopCategoryTrails: String {
        pick(zh: "尾迹", ja: "トレイル", ko: "트레일", en: "Trails", fr: "Traînées", es: "Estelas")
    }

    public static var shopCategoryAuras: String {
        pick(zh: "光环", ja: "オーラ", ko: "오라", en: "Auras", fr: "Auras", es: "Auras")
    }

    public static var shopCategoryTints: String {
        pick(zh: "色调", ja: "カラー", ko: "틴트", en: "Tints", fr: "Teintes", es: "Tonos")
    }

    public static var shopEquippedLabel: String {
        pick(zh: "使用中", ja: "装着中", ko: "사용 중", en: "EQUIPPED", fr: "ÉQUIPÉ", es: "EQUIPADO")
    }

    public static var shopOwnedLabel: String {
        pick(zh: "已拥有", ja: "所持", ko: "보유", en: "OWNED", fr: "ACQUIS", es: "TUYO")
    }

    public static var statTotalDistanceLabel: String {
        pick(zh: "总里程", ja: "累計距離", ko: "누적 거리", en: "TOTAL DIST", fr: "DISTANCE", es: "DISTANCIA")
    }

    public static var statMissionsDoneLabel: String {
        pick(zh: "已完成", ja: "達成数", ko: "완료", en: "CLEARED", fr: "COMPLÉTÉ", es: "HECHO")
    }

    public static var statTotalEarnedLabel: String {
        pick(zh: "累计薪资", ja: "累計報酬", ko: "누적 급여", en: "EARNED", fr: "GAGNÉ", es: "GANADO")
    }

    public static var achievementsTitle: String {
        pick(zh: "职场成就（点击领奖）", ja: "実績（タップで受取）", ko: "업적 (탭하여 수령)", en: "CAREER ACHIEVEMENTS · TAP TO CLAIM", fr: "SUCCÈS · TOUCHER POUR RÉCUPÉRER", es: "LOGROS · TOCA PARA RECLAMAR")
    }

    public static var claimRewardLabel: String {
        pick(zh: "领取", ja: "受取", ko: "수령", en: "CLAIM", fr: "PRENDRE", es: "RECLAMAR")
    }

    public static var shopConfirmTitle: String {
        pick(zh: "确认购买", ja: "購入確認", ko: "구매 확인", en: "Confirm Purchase", fr: "Confirmer l'achat", es: "Confirmar compra")
    }

    public static var shopCancelLabel: String {
        pick(zh: "取消", ja: "キャンセル", ko: "취소", en: "Cancel", fr: "Annuler", es: "Cancelar")
    }

    public static var shopBuyLabel: String {
        pick(zh: "购买", ja: "購入", ko: "구매", en: "Buy", fr: "Acheter", es: "Comprar")
    }

    public static var shopNotEnoughTitle: String {
        pick(zh: "余额不足", ja: "残高不足", ko: "잔액 부족", en: "Not Enough Cash", fr: "Solde insuffisant", es: "Saldo insuficiente")
    }

    public static func shopConfirmMessage(name: String, price: Int, balance: Int) -> String {
        pick(
            zh: "确定花费 \(salaryText(price)) 购买「\(name)」吗？\n当前余额：\(salaryText(balance))",
            ja: "\(salaryText(price))で「\(name)」を購入しますか？\n残高：\(salaryText(balance))",
            ko: "\(salaryText(price))로 '\(name)'을(를) 구매할까요?\n잔액: \(salaryText(balance))",
            en: "Spend \(salaryText(price)) to unlock \(name)?\nBalance: \(salaryText(balance))",
            fr: "Dépenser \(salaryText(price)) pour \(name) ?\nSolde : \(salaryText(balance))",
            es: "¿Gastar \(salaryText(price)) en \(name)?\nSaldo: \(salaryText(balance))"
        )
    }

    public static func shopNotEnoughMessage(name: String, needMore: Int) -> String {
        pick(
            zh: "购买「\(name)」还差 \(salaryText(needMore))，再跑几局赚工资吧！",
            ja: "「\(name)」まであと \(salaryText(needMore)) です。",
            ko: "'\(name)' 구매에 \(salaryText(needMore)) 더 필요합니다.",
            en: "You need \(salaryText(needMore)) more for \(name).",
            fr: "Il vous manque \(salaryText(needMore)) pour \(name).",
            es: "Te faltan \(salaryText(needMore)) para \(name)."
        )
    }

    public static func achievementTitle(_ achievement: CareerAchievement) -> String {
        switch achievement {
        case .firstEscape: return pick(zh: "首次逃出 100m", ja: "初脱出 100m", ko: "첫 탈출 100m", en: "Escape 100m", fr: "Fuir 100m", es: "Escapa 100m")
        case .marathonRunner: return pick(zh: "累计逃离 3000m", ja: "累計 3000m", ko: "누적 3000m", en: "3000m Total", fr: "3000m au total", es: "3000m total")
        case .veteranRunner: return pick(zh: "累计逃离 5000m", ja: "累計 5000m", ko: "누적 5000m", en: "5000m Total", fr: "5000m au total", es: "5000m total")
        case .comboKing: return pick(zh: "达成 ×10 连击", ja: "×10 コンボ", ko: "×10 콤보", en: "×10 Combo", fr: "Combo ×10", es: "Combo ×10")
        case .comboLegend: return pick(zh: "达成 ×15 连击", ja: "×15 コンボ", ko: "×15 콤보", en: "×15 Combo", fr: "Combo ×15", es: "Combo ×15")
        case .salaryHunter: return pick(zh: "累计赚取 $1,500", ja: "累計 $1,500", ko: "누적 $1,500", en: "Earn $1,500", fr: "Gagner $1,500", es: "Gana $1,500")
        case .contractMaster: return pick(zh: "完成 10 个任务", ja: "ミッション 10個", ko: "미션 10개", en: "10 Contracts", fr: "10 contrats", es: "10 contratos")
        case .slideSpecialist: return pick(zh: "累计滑铲 25 次", ja: "スライディング 25回", ko: "슬라이드 25회", en: "25 Slides", fr: "25 glissades", es: "25 deslices")
        case .fashionista: return pick(zh: "解锁 3 件外观", ja: "見た目 3個解放", ko: "외형 3개 해금", en: "Own 3 Looks", fr: "3 tenues", es: "3 estilos")
        case .collectorPro: return pick(zh: "解锁 6 件外观", ja: "見た目 6個解放", ko: "외형 6개 해금", en: "Own 6 Looks", fr: "6 tenues", es: "6 estilos")
        }
    }
}
