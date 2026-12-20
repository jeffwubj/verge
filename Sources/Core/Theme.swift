import CoreGraphics
import Foundation
import SwiftUI
import UIKit

public enum WeatherKind: String, Equatable {
    case ash
    case embers
    case neon
    case rain
}

public struct ThemePalette {
    public let displayName: String
    public let shortName: String
    public let skyTop: UIColor
    public let skyBottom: UIColor
    public let farFog: UIColor
    public let midTint: UIColor
    public let buildingTint: UIColor
    public let tintStrength: CGFloat
    public let accent: UIColor
    public let secondaryAccent: UIColor
    public let calloutColor: UIColor
    public let weatherKind: WeatherKind
    public let vignetteAlpha: CGFloat
    public let scanlines: Bool
    public let hudBg: UIColor

    // MARK: - SwiftUI Color Convenience Accessors

    public var skyTopColor: Color { Color(uiColor: skyTop) }
    public var skyBottomColor: Color { Color(uiColor: skyBottom) }
    public var farFogColor: Color { Color(uiColor: farFog) }
    public var midTintColor: Color { Color(uiColor: midTint) }
    public var buildingTintColor: Color { Color(uiColor: buildingTint) }
    public var accentColor: Color { Color(uiColor: accent) }
    public var secondaryAccentColor: Color { Color(uiColor: secondaryAccent) }
    public var calloutSwiftUIColor: Color { Color(uiColor: calloutColor) }
    public var hudBgColor: Color { Color(uiColor: hudBg) }

    public init(
        displayName: String,
        shortName: String,
        skyTop: UIColor,
        skyBottom: UIColor,
        farFog: UIColor,
        midTint: UIColor,
        buildingTint: UIColor,
        tintStrength: CGFloat,
        accent: UIColor,
        secondaryAccent: UIColor,
        calloutColor: UIColor,
        weatherKind: WeatherKind,
        vignetteAlpha: CGFloat,
        scanlines: Bool,
        hudBg: UIColor
    ) {
        self.displayName = displayName
        self.shortName = shortName
        self.skyTop = skyTop
        self.skyBottom = skyBottom
        self.farFog = farFog
        self.midTint = midTint
        self.buildingTint = buildingTint
        self.tintStrength = tintStrength
        self.accent = accent
        self.secondaryAccent = secondaryAccent
        self.calloutColor = calloutColor
        self.weatherKind = weatherKind
        self.vignetteAlpha = vignetteAlpha
        self.scanlines = scanlines
        self.hudBg = hudBg
    }
}

public enum GameTheme: String, CaseIterable, Identifiable {
    case classic
    case dusk
    case cyber
    case rain

    private static let storageKey = "verge.selectedTheme"

    public var id: String { rawValue }

    public static func loadSaved() -> GameTheme {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let theme = GameTheme(rawValue: raw) else {
            return .classic
        }
        return theme
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }

    public var palette: ThemePalette {
        switch self {
        case .classic:
            return ThemePalette(
                displayName: "灰雾原版",
                shortName: "CLASSIC",
                skyTop: UIColor(hex: 0xA9ACB2),
                skyBottom: UIColor(hex: 0xDCE0E5),
                farFog: UIColor(hex: 0xC6CBD2),
                midTint: UIColor(hex: 0x6F747D),
                buildingTint: UIColor(hex: 0x3A3D45),
                tintStrength: 0.08,
                accent: UIColor(hex: 0xFFFFFF),
                secondaryAccent: UIColor(hex: 0xD0D4DC),
                calloutColor: UIColor(hex: 0xFFFFFF),
                weatherKind: .ash,
                vignetteAlpha: 0.22,
                scanlines: false,
                hudBg: UIColor(hex: 0x1D1F24, alpha: 0.62)
            )
        case .dusk:
            return ThemePalette(
                displayName: "黄昏琥珀",
                shortName: "DUSK",
                skyTop: UIColor(hex: 0x2F1E3A),
                skyBottom: UIColor(hex: 0xE88D48),
                farFog: UIColor(hex: 0xB85D43),
                midTint: UIColor(hex: 0x4A2B36),
                buildingTint: UIColor(hex: 0x241724),
                tintStrength: 0.42,
                accent: UIColor(hex: 0xFFB84D),
                secondaryAccent: UIColor(hex: 0xFF6B4A),
                calloutColor: UIColor(hex: 0xFFD27D),
                weatherKind: .embers,
                vignetteAlpha: 0.34,
                scanlines: false,
                hudBg: UIColor(hex: 0x23141E, alpha: 0.66)
            )
        case .cyber:
            return ThemePalette(
                displayName: "赛博霓虹",
                shortName: "CYBER",
                skyTop: UIColor(hex: 0x09061B),
                skyBottom: UIColor(hex: 0x281349),
                farFog: UIColor(hex: 0x4C1D6F),
                midTint: UIColor(hex: 0x1D1A42),
                buildingTint: UIColor(hex: 0x0E0D22),
                tintStrength: 0.56,
                accent: UIColor(hex: 0x00F5FF),
                secondaryAccent: UIColor(hex: 0xFF2EA6),
                calloutColor: UIColor(hex: 0x5EFBFF),
                weatherKind: .neon,
                vignetteAlpha: 0.42,
                scanlines: true,
                hudBg: UIColor(hex: 0x0B0820, alpha: 0.72)
            )
        case .rain:
            return ThemePalette(
                displayName: "暴雨暗夜",
                shortName: "RAIN",
                skyTop: UIColor(hex: 0x0D1621),
                skyBottom: UIColor(hex: 0x2C4154),
                farFog: UIColor(hex: 0x3A5066),
                midTint: UIColor(hex: 0x1C2B3A),
                buildingTint: UIColor(hex: 0x101822),
                tintStrength: 0.48,
                accent: UIColor(hex: 0x7EC8FF),
                secondaryAccent: UIColor(hex: 0xB8E4FF),
                calloutColor: UIColor(hex: 0xA8DCFF),
                weatherKind: .rain,
                vignetteAlpha: 0.38,
                scanlines: false,
                hudBg: UIColor(hex: 0x0C1520, alpha: 0.70)
            )
        }
    }
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}
