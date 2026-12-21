import CoreGraphics
import Foundation
import SwiftUI
import UIKit

public enum WeatherKind: String, Equatable {
    case ash
    case embers
    case neon
    case rain
    case snow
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

public struct ThemeModifier: Equatable, Sendable {
    public let speedScale: Double
    public let gravityScale: Double
    public let fallSpeedScale: Double
    public let energyGainScale: Double
    public let comboDecayScale: Double
    public let salaryMultiplier: Double
    public let overheadRateScale: Double
    public let collapseBombWeightScale: Double
    public let flightPickupValueScale: Double
    public let hasWindCycles: Bool
    public let windSpeedAmplitude: Double
    public let hasBeatBonus: Bool
    public let beatBonusEnergy: Double
    public let hasOneTimeShield: Bool
    public let smashEnergyRefund: Double
    public let isSpotlightNight: Bool

    public init(
        speedScale: Double = 1.0,
        gravityScale: Double = 1.0,
        fallSpeedScale: Double = 1.0,
        energyGainScale: Double = 1.0,
        comboDecayScale: Double = 1.0,
        salaryMultiplier: Double = 1.0,
        overheadRateScale: Double = 1.0,
        collapseBombWeightScale: Double = 1.0,
        flightPickupValueScale: Double = 1.0,
        hasWindCycles: Bool = false,
        windSpeedAmplitude: Double = 0.0,
        hasBeatBonus: Bool = false,
        beatBonusEnergy: Double = 0.0,
        hasOneTimeShield: Bool = false,
        smashEnergyRefund: Double = 0.0,
        isSpotlightNight: Bool = false
    ) {
        self.speedScale = speedScale
        self.gravityScale = gravityScale
        self.fallSpeedScale = fallSpeedScale
        self.energyGainScale = energyGainScale
        self.comboDecayScale = comboDecayScale
        self.salaryMultiplier = salaryMultiplier
        self.overheadRateScale = overheadRateScale
        self.collapseBombWeightScale = collapseBombWeightScale
        self.flightPickupValueScale = flightPickupValueScale
        self.hasWindCycles = hasWindCycles
        self.windSpeedAmplitude = windSpeedAmplitude
        self.hasBeatBonus = hasBeatBonus
        self.beatBonusEnergy = beatBonusEnergy
        self.hasOneTimeShield = hasOneTimeShield
        self.smashEnergyRefund = smashEnergyRefund
        self.isSpotlightNight = isSpotlightNight
    }
}

public enum GameTheme: String, CaseIterable, Identifiable, Sendable {
    case sunny
    case day
    case night
    case rain
    case snow

    private static let storageKey = "verge.selectedTheme"

    public var id: String { rawValue }

    public var requiredLevel: Int { 1 }

    /// Future IAP identifier metadata (not enforced yet during TestFlight preview).
    public var iapProductID: String? { nil }

    /// All 5 themes are unlocked for play.
    public var isUnlockedForPlay: Bool { true }

    public var modifier: ThemeModifier {
        switch self {
        case .sunny:
            return ThemeModifier(
                energyGainScale: 1.25
            )
        case .day:
            return ThemeModifier()
        case .night:
            return ThemeModifier(
                speedScale: 1.08,
                flightPickupValueScale: 1.20,
                hasBeatBonus: true,
                beatBonusEnergy: 0.10,
                isSpotlightNight: true
            )
        case .rain:
            return ThemeModifier(
                gravityScale: 0.94,
                salaryMultiplier: 1.15,
                hasWindCycles: true,
                windSpeedAmplitude: 0.12
            )
        case .snow:
            return ThemeModifier(
                gravityScale: 0.95,
                fallSpeedScale: 0.90,
                salaryMultiplier: 1.20,
                flightPickupValueScale: 1.20
            )
        }
    }

    public static func loadSaved() -> GameTheme {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let theme = GameTheme(rawValue: raw) else {
            return .day
        }
        return theme
    }

    public func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }

    public var palette: ThemePalette {
        switch self {
        case .sunny:
            return ThemePalette(
                displayName: "晴天",
                shortName: "SUNNY",
                skyTop: UIColor(hex: 0x4FA3E3),
                skyBottom: UIColor(hex: 0xFFF0C2),
                farFog: UIColor(hex: 0xF5E5B8),
                midTint: UIColor(hex: 0x6E8399),
                buildingTint: UIColor(hex: 0x3B4C5E),
                tintStrength: 0.18,
                accent: UIColor(hex: 0xFFD24D),
                secondaryAccent: UIColor(hex: 0xFF9B42),
                calloutColor: UIColor(hex: 0xFFE380),
                weatherKind: .ash,
                vignetteAlpha: 0.14,
                scanlines: false,
                hudBg: UIColor(hex: 0x1D2E3F, alpha: 0.62)
            )
        case .day:
            return ThemePalette(
                displayName: "白天",
                shortName: "DAY",
                skyTop: UIColor(hex: 0x9CA6B2),
                skyBottom: UIColor(hex: 0xE0E5EC),
                farFog: UIColor(hex: 0xC6CBD2),
                midTint: UIColor(hex: 0x6F747D),
                buildingTint: UIColor(hex: 0x3A3D45),
                tintStrength: 0.08,
                accent: UIColor(hex: 0xFFFFFF),
                secondaryAccent: UIColor(hex: 0xD0D4DC),
                calloutColor: UIColor(hex: 0xFFFFFF),
                weatherKind: .ash,
                vignetteAlpha: 0.18,
                scanlines: false,
                hudBg: UIColor(hex: 0x1D1F24, alpha: 0.62)
            )
        case .night:
            return ThemePalette(
                displayName: "晚上",
                shortName: "NIGHT",
                skyTop: UIColor(hex: 0x080B1F),
                skyBottom: UIColor(hex: 0x24174A),
                farFog: UIColor(hex: 0x3F1F6B),
                midTint: UIColor(hex: 0x1B1840),
                buildingTint: UIColor(hex: 0x0C0B22),
                tintStrength: 0.56,
                accent: UIColor(hex: 0x00F5FF),
                secondaryAccent: UIColor(hex: 0xFF2EA6),
                calloutColor: UIColor(hex: 0x5EFBFF),
                weatherKind: .neon,
                vignetteAlpha: 0.36,
                scanlines: true,
                hudBg: UIColor(hex: 0x0A0820, alpha: 0.72)
            )
        case .rain:
            return ThemePalette(
                displayName: "雨",
                shortName: "RAIN",
                skyTop: UIColor(hex: 0x0E1A26),
                skyBottom: UIColor(hex: 0x344E63),
                farFog: UIColor(hex: 0x3E586E),
                midTint: UIColor(hex: 0x1D2F40),
                buildingTint: UIColor(hex: 0x101A24),
                tintStrength: 0.46,
                accent: UIColor(hex: 0x7EC8FF),
                secondaryAccent: UIColor(hex: 0xB8E4FF),
                calloutColor: UIColor(hex: 0xA8DCFF),
                weatherKind: .rain,
                vignetteAlpha: 0.30,
                scanlines: false,
                hudBg: UIColor(hex: 0x0C1722, alpha: 0.70)
            )
        case .snow:
            return ThemePalette(
                displayName: "雪",
                shortName: "SNOW",
                skyTop: UIColor(hex: 0x6B8FAD),
                skyBottom: UIColor(hex: 0xE4F2FC),
                farFog: UIColor(hex: 0xCBE2F2),
                midTint: UIColor(hex: 0x5A768F),
                buildingTint: UIColor(hex: 0x2F4458),
                tintStrength: 0.24,
                accent: UIColor(hex: 0xFFFFFF),
                secondaryAccent: UIColor(hex: 0x8CE6FF),
                calloutColor: UIColor(hex: 0xDFF6FF),
                weatherKind: .snow,
                vignetteAlpha: 0.18,
                scanlines: false,
                hudBg: UIColor(hex: 0x1A2E40, alpha: 0.64)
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
