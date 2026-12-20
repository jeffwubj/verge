import Foundation

public enum TrailSkin: String, CaseIterable, Identifiable {
    case classic
    case prism
    case neonDual
    case ember
    case arc

    private static let storageKey = "verge.selectedTrailSkin"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .classic: return "标准残影"
        case .prism: return "棱镜光谱"
        case .neonDual: return "霓虹双线"
        case .ember: return "余烬粒子"
        case .arc: return "雷电弧"
        }
    }

    public var shortName: String {
        switch self {
        case .classic: return "STANDARD"
        case .prism: return "PRISM"
        case .neonDual: return "DUAL LINE"
        case .ember: return "EMBER"
        case .arc: return "ARC"
        }
    }

    public var requiredLevel: Int {
        switch self {
        case .classic: return 1
        case .prism: return 2
        case .neonDual: return 3
        case .ember: return 4
        case .arc: return 5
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
