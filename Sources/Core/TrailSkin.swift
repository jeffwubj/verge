import Foundation

public enum TrailSkin: String, CaseIterable, Identifiable, Sendable {
    case classic
    case prism
    case neonDual
    case sunset
    case ember
    case arc
    case sakura
    case goldRush
    case aurora

    private static let storageKey = "verge.selectedTrailSkin"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .classic: return "下班残影"
        case .prism: return "PPT 幻彩"
        case .neonDual: return "Excel 荧光线"
        case .sunset: return "晚霞冲刺"
        case .ember: return "咖啡热气"
        case .arc: return "消息电弧"
        case .sakura: return "樱花通勤"
        case .goldRush: return "年终奖碎金"
        case .aurora: return "极光夜航"
        }
    }

    public var shortName: String {
        switch self {
        case .classic: return "CLOCK-OUT"
        case .prism: return "SLIDE DECK"
        case .neonDual: return "SPREADSHEET"
        case .sunset: return "SUNSET RUSH"
        case .ember: return "ESPRESSO"
        case .arc: return "PING ARC"
        case .sakura: return "SAKURA PETAL"
        case .goldRush: return "YEAR BONUS"
        case .aurora: return "AURORA"
        }
    }

    /// Salary price calibrated to ~$150-$220 per average run.
    public var price: Int {
        switch self {
        case .classic: return 0
        case .prism: return 180
        case .neonDual: return 380
        case .sunset: return 490
        case .ember: return 650
        case .arc: return 980
        case .sakura: return 1180
        case .goldRush: return 1500
        case .aurora: return 2200
        }
    }

    /// Preview swatch hex colors for the shop UI.
    public var previewHexes: [UInt32] {
        switch self {
        case .classic: return [0xD9E4F5, 0x7A90B2]
        case .prism: return [0xFF5FA2, 0x5CE1E6, 0xFFE66D]
        case .neonDual: return [0x38EF7D, 0x00F5D4]
        case .sunset: return [0xFF7B54, 0xFFB26B, 0xC06C84]
        case .ember: return [0xFF9F43, 0xEE5253]
        case .arc: return [0x70E4FF, 0x3D5AF1]
        case .sakura: return [0xFFC2D4, 0xFF8FAB, 0xFFF0F3]
        case .goldRush: return [0xFFE066, 0xF59F00, 0xFFF3BF]
        case .aurora: return [0x2EC4B6, 0x5E60CE, 0x80FFDB]
        }
    }

    public var requiredLevel: Int {
        switch self {
        case .classic: return 1
        case .prism: return 2
        case .neonDual: return 3
        case .sunset: return 4
        case .ember: return 5
        case .arc: return 6
        case .sakura: return 7
        case .goldRush: return 8
        case .aurora: return 9
        }
    }

    public func isUnlocked(forLevel level: Int) -> Bool {
        level >= requiredLevel
    }

    public static func loadSaved() -> TrailSkin {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let skin = TrailSkin(rawValue: raw) else {
            return .classic
        }
        return skin
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }
}

/// Pure-code aura glow & subtle particle ring around the player (no sprite redraws).
public enum PlayerAura: String, CaseIterable, Identifiable, Sendable {
    case none
    case mintBreeze
    case frostGlow
    case amberSpark
    case violetMist
    case overtimeRed
    case solarFlare
    case rainbowHalo
    case auroraRing

    private static let storageKey = "verge.selectedPlayerAura"

    public var id: String { rawValue }

    public var price: Int {
        switch self {
        case .none: return 0
        case .mintBreeze: return 220
        case .frostGlow: return 360
        case .amberSpark: return 480
        case .violetMist: return 640
        case .overtimeRed: return 850
        case .solarFlare: return 1100
        case .rainbowHalo: return 1400
        case .auroraRing: return 1900
        }
    }

    public var previewHexes: [UInt32] {
        switch self {
        case .none: return [0x6C757D, 0xADB5BD]
        case .mintBreeze: return [0x64DFDF, 0x80FFDB]
        case .frostGlow: return [0x90E0EF, 0xCAF0F8]
        case .amberSpark: return [0xFFC857, 0xFF8C42]
        case .violetMist: return [0x9B5DE5, 0xC77DFF]
        case .overtimeRed: return [0xFF4D6D, 0xFF758F]
        case .solarFlare: return [0xFFB703, 0xFB8500]
        case .rainbowHalo: return [0xFF70A6, 0xFFD670, 0x70D6FF]
        case .auroraRing: return [0x48BFE3, 0x56CFE1, 0x72EFDD]
        }
    }

    public static func loadSaved() -> PlayerAura {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let aura = PlayerAura(rawValue: raw) else {
            return .none
        }
        return aura
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }
}

/// Subtle color-blend filter applied to the existing player sprite (zero sprite redraws).
public enum PlayerTint: String, CaseIterable, Identifiable, Sendable {
    case original
    case midnight
    case espresso
    case matcha
    case sakura
    case slateBlue
    case cyber
    case neonViolet
    case gilded

    private static let storageKey = "verge.selectedPlayerTint"

    public var id: String { rawValue }

    public var price: Int {
        switch self {
        case .original: return 0
        case .midnight: return 200
        case .espresso: return 350
        case .matcha: return 460
        case .sakura: return 580
        case .slateBlue: return 720
        case .cyber: return 920
        case .neonViolet: return 1280
        case .gilded: return 1800
        }
    }

    public var tintHex: UInt32 {
        switch self {
        case .original: return 0xFFFFFF
        case .midnight: return 0x5C7CFA
        case .espresso: return 0xB07D56
        case .matcha: return 0x74C69D
        case .sakura: return 0xFF9EB5
        case .slateBlue: return 0x748CAB
        case .cyber: return 0x38D9A9
        case .neonViolet: return 0x9775FA
        case .gilded: return 0xFFD43B
        }
    }

    public var blendFactor: Double {
        switch self {
        case .original: return 0.0
        case .midnight: return 0.28
        case .espresso: return 0.26
        case .matcha: return 0.27
        case .sakura: return 0.28
        case .slateBlue: return 0.28
        case .cyber: return 0.28
        case .neonViolet: return 0.30
        case .gilded: return 0.34
        }
    }

    public static func loadSaved() -> PlayerTint {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let tint = PlayerTint(rawValue: raw) else {
            return .original
        }
        return tint
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }
}
