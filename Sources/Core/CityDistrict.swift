import Foundation

public enum ChunkVisualStyle: String, Equatable, Sendable {
    case classicOffice
    case beijingHutong
    case trafficOverpass
    case bangkokNightMarket
    case bangkokBTS
    case newYorkBrownstone
    case timesSquare
    case cityAccent
}

public struct CityDistrict: Equatable, Sendable {
    public let index: Int              // 0...3 within city
    public let nameKey: String         // matches L10n.districtTitle(key:)
    public let primaryStyle: ChunkVisualStyle
    public let secondaryStyle: ChunkVisualStyle
    public let trafficChance: Double   // 0.0...0.65 chance a roof chunk becomes trafficOverpass
    public let speedBonusScale: Double // gentle escalation, e.g. 0.0, 0.04, 0.08, 0.12
    public let skyTintHex: UInt32      // subtle sky color blend hint for this district
    public let skyTintStrength: Double // 0.0...0.45
    public let overheadBonusScale: Double

    public init(
        index: Int,
        nameKey: String,
        primaryStyle: ChunkVisualStyle,
        secondaryStyle: ChunkVisualStyle,
        trafficChance: Double,
        speedBonusScale: Double,
        skyTintHex: UInt32,
        skyTintStrength: Double,
        overheadBonusScale: Double
    ) {
        self.index = index
        self.nameKey = nameKey
        self.primaryStyle = primaryStyle
        self.secondaryStyle = secondaryStyle
        self.trafficChance = min(max(trafficChance, 0.0), 0.65)
        self.speedBonusScale = max(0.0, speedBonusScale)
        self.skyTintHex = skyTintHex
        self.skyTintStrength = min(max(skyTintStrength, 0.0), 0.45)
        self.overheadBonusScale = max(0.0, overheadBonusScale)
    }
}

public enum CityDistrictCatalog {
    public static let metersPerDistrict: Int = 400
    private static let districtsPerLap: Int = 4

    public static func districts(for city: GameCity) -> [CityDistrict] {
        switch city {
        case .beijing:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "bj_hutong",
                    primaryStyle: .beijingHutong,
                    secondaryStyle: .classicOffice,
                    trafficChance: 0.08,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xC9986A,
                    skyTintStrength: 0.12,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "bj_ring2",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .beijingHutong,
                    trafficChance: 0.55,
                    speedBonusScale: 0.04,
                    skyTintHex: 0xB8734A,
                    skyTintStrength: 0.18,
                    overheadBonusScale: 1.05
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "bj_cbd",
                    primaryStyle: .classicOffice,
                    secondaryStyle: .timesSquare,
                    trafficChance: 0.12,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x5C7FA3,
                    skyTintStrength: 0.22,
                    overheadBonusScale: 1.15
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "bj_changan",
                    primaryStyle: .beijingHutong,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.30,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x2E1A3D,
                    skyTintStrength: 0.34,
                    overheadBonusScale: 1.25
                )
            ]

        case .bangkok:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "bkk_traffic",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .bangkokNightMarket,
                    trafficChance: 0.60,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xE67E45,
                    skyTintStrength: 0.18,
                    overheadBonusScale: 1.1
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "bkk_bts",
                    primaryStyle: .bangkokBTS,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.35,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x3D6E8F,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.35
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "bkk_market",
                    primaryStyle: .bangkokNightMarket,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.25,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x8F244D,
                    skyTintStrength: 0.30,
                    overheadBonusScale: 1.25
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "bkk_river",
                    primaryStyle: .bangkokBTS,
                    secondaryStyle: .bangkokNightMarket,
                    trafficChance: 0.20,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x1A1B41,
                    skyTintStrength: 0.36,
                    overheadBonusScale: 1.30
                )
            ]

        case .newYork:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "ny_brownstone",
                    primaryStyle: .newYorkBrownstone,
                    secondaryStyle: .classicOffice,
                    trafficChance: 0.10,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xB86B43,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "ny_bridge",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .newYorkBrownstone,
                    trafficChance: 0.55,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x7E6B8F,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.05
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "ny_times",
                    primaryStyle: .timesSquare,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.25,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x2F1E5C,
                    skyTintStrength: 0.32,
                    overheadBonusScale: 1.15
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "ny_spire",
                    primaryStyle: .newYorkBrownstone,
                    secondaryStyle: .timesSquare,
                    trafficChance: 0.20,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x101A33,
                    skyTintStrength: 0.36,
                    overheadBonusScale: 1.20
                )
            ]

        case .shanghai, .losAngeles, .sanFrancisco, .london, .barcelona, .newDelhi:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "generic_downtown",
                    primaryStyle: .cityAccent,
                    secondaryStyle: .classicOffice,
                    trafficChance: 0.12,
                    speedBonusScale: 0.0,
                    skyTintHex: city.profile.skyAccentHex,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "generic_traffic",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.45,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x9C6B50,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.08
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "generic_neon",
                    primaryStyle: .timesSquare,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.18,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x34245C,
                    skyTintStrength: 0.28,
                    overheadBonusScale: 1.16
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "generic_express",
                    primaryStyle: .cityAccent,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.25,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x17203A,
                    skyTintStrength: 0.34,
                    overheadBonusScale: 1.24
                )
            ]
        }
    }

    public static func district(for city: GameCity, distanceMeters: Int) -> CityDistrict {
        let list = districts(for: city)
        return list[districtIndex(for: distanceMeters) % list.count]
    }

    public static func districtIndex(for distanceMeters: Int) -> Int {
        max(0, distanceMeters) / metersPerDistrict
    }

    public static func lap(for distanceMeters: Int) -> Int {
        1 + max(0, distanceMeters) / (metersPerDistrict * districtsPerLap)
    }
}
