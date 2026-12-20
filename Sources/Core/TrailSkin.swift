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
        case .classic: return "下班残影"
        case .prism: return "PPT 幻彩"
        case .neonDual: return "Excel 荧光线"
        case .ember: return "咖啡热气"
        case .arc: return "消息电弧"
        }
    }

    public var shortName: String {
        switch self {
        case .classic: return "CLOCK-OUT"
        case .prism: return "SLIDE DECK"
        case .neonDual: return "SPREADSHEET"
        case .ember: return "ESPRESSO"
        case .arc: return "PING ARC"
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
