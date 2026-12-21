import Foundation

public enum ChunkVisualStyle: String, Equatable, Sendable {
    case classicOffice
    case beijingHutong
    case beijingCBD
    case trafficOverpass
    case bangkokNightMarket
    case bangkokBTS
    case newYorkBrownstone
    case timesSquare
    case tokyoShibuya
    case tokyoSuburban
    case shanghaiShikumen
    case shanghaiLujiazui
    case londonVictorian
    case londonUnderground
    case sfVictorian
    case sfGoldenGate
    case laStudio
    case laBoulevard
    case barcelonaTerracotta
    case barcelonaPromenade
    case cityAccent
}

public struct CityDistrict: Equatable, Sendable {
    public let index: Int              // 0...3 within city
    public let nameKey: String         // matches L10n.districtTitle(key:)
    var trafficTitleKey: String? { primaryStyle == .trafficOverpass ? nameKey + "_jam" : nil }

    // Styles select district details over the city facade. Only traffic changes geometry.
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
                    secondaryStyle: .cityAccent,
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
                    primaryStyle: .beijingCBD,
                    secondaryStyle: .beijingHutong,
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
                    secondaryStyle: .cityAccent,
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

        case .losAngeles:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "la_studio",
                    primaryStyle: .laStudio,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.12,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xFF9A62,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "la_freeway",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .laStudio,
                    trafficChance: 0.58,
                    speedBonusScale: 0.04,
                    skyTintHex: 0xE67E45,
                    skyTintStrength: 0.22,
                    overheadBonusScale: 1.08
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "la_sunset",
                    primaryStyle: .laBoulevard,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.22,
                    speedBonusScale: 0.08,
                    skyTintHex: 0xB84A62,
                    skyTintStrength: 0.28,
                    overheadBonusScale: 1.16
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "la_coast",
                    primaryStyle: .laStudio,
                    secondaryStyle: .laBoulevard,
                    trafficChance: 0.18,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x3A2E5C,
                    skyTintStrength: 0.34,
                    overheadBonusScale: 1.24
                )
            ]

        case .sanFrancisco:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "sf_ladies",
                    primaryStyle: .sfVictorian,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.10,
                    speedBonusScale: 0.0,
                    skyTintHex: 0x8CC4D9,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "sf_cable",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .sfVictorian,
                    trafficChance: 0.48,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x6B8EA3,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.06
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "sf_bridge",
                    primaryStyle: .sfGoldenGate,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.20,
                    speedBonusScale: 0.08,
                    skyTintHex: 0xB8523A,
                    skyTintStrength: 0.28,
                    overheadBonusScale: 1.18
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "sf_fog",
                    primaryStyle: .sfVictorian,
                    secondaryStyle: .sfGoldenGate,
                    trafficChance: 0.16,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x2B3B4E,
                    skyTintStrength: 0.36,
                    overheadBonusScale: 1.24
                )
            ]

        case .tokyo:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "tyo_shibuya",
                    primaryStyle: .tokyoShibuya,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.16,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xFF5C8A,
                    skyTintStrength: 0.18,
                    overheadBonusScale: 1.05
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "tyo_traffic",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .tokyoShibuya,
                    trafficChance: 0.52,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x4A5B8C,
                    skyTintStrength: 0.22,
                    overheadBonusScale: 1.15
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "tyo_rail",
                    primaryStyle: .tokyoSuburban,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.24,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x2F3F6B,
                    skyTintStrength: 0.28,
                    overheadBonusScale: 1.28
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "tyo_tower",
                    primaryStyle: .tokyoShibuya,
                    secondaryStyle: .tokyoSuburban,
                    trafficChance: 0.20,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x1D1238,
                    skyTintStrength: 0.36,
                    overheadBonusScale: 1.32
                )
            ]

        case .london:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "ldn_brick",
                    primaryStyle: .londonVictorian,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.10,
                    speedBonusScale: 0.0,
                    skyTintHex: 0x7A8FA3,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "ldn_bus",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .londonVictorian,
                    trafficChance: 0.52,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x8F4D4A,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.08
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "ldn_tube",
                    primaryStyle: .londonUnderground,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.22,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x2E4366,
                    skyTintStrength: 0.28,
                    overheadBonusScale: 1.18
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "ldn_bigben",
                    primaryStyle: .londonVictorian,
                    secondaryStyle: .londonUnderground,
                    trafficChance: 0.18,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x1C2538,
                    skyTintStrength: 0.34,
                    overheadBonusScale: 1.24
                )
            ]

        case .barcelona:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "bcn_gothic",
                    primaryStyle: .barcelonaTerracotta,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.08,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xE09165,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "bcn_cabs",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .barcelonaTerracotta,
                    trafficChance: 0.50,
                    speedBonusScale: 0.04,
                    skyTintHex: 0xC99F49,
                    skyTintStrength: 0.20,
                    overheadBonusScale: 1.06
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "bcn_mosaic",
                    primaryStyle: .barcelonaPromenade,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.16,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x2BA89C,
                    skyTintStrength: 0.26,
                    overheadBonusScale: 1.14
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "bcn_coast",
                    primaryStyle: .barcelonaTerracotta,
                    secondaryStyle: .barcelonaPromenade,
                    trafficChance: 0.14,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x1F3D5E,
                    skyTintStrength: 0.32,
                    overheadBonusScale: 1.20
                )
            ]

        case .shanghai:
            return [
                CityDistrict(
                    index: 0,
                    nameKey: "sh_shikumen",
                    primaryStyle: .shanghaiShikumen,
                    secondaryStyle: .cityAccent,
                    trafficChance: 0.10,
                    speedBonusScale: 0.0,
                    skyTintHex: 0xA86E5C,
                    skyTintStrength: 0.14,
                    overheadBonusScale: 1.0
                ),
                CityDistrict(
                    index: 1,
                    nameKey: "sh_elevated",
                    primaryStyle: .trafficOverpass,
                    secondaryStyle: .shanghaiShikumen,
                    trafficChance: 0.54,
                    speedBonusScale: 0.04,
                    skyTintHex: 0x4A6B8F,
                    skyTintStrength: 0.22,
                    overheadBonusScale: 1.10
                ),
                CityDistrict(
                    index: 2,
                    nameKey: "sh_lujiazui",
                    primaryStyle: .shanghaiLujiazui,
                    secondaryStyle: .trafficOverpass,
                    trafficChance: 0.20,
                    speedBonusScale: 0.08,
                    skyTintHex: 0x185B8F,
                    skyTintStrength: 0.30,
                    overheadBonusScale: 1.22
                ),
                CityDistrict(
                    index: 3,
                    nameKey: "sh_bund",
                    primaryStyle: .shanghaiShikumen,
                    secondaryStyle: .shanghaiLujiazui,
                    trafficChance: 0.18,
                    speedBonusScale: 0.12,
                    skyTintHex: 0x111C38,
                    skyTintStrength: 0.36,
                    overheadBonusScale: 1.28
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

/// One place and at most one verified traffic report per district, including the opening.
struct DistrictAnnouncements {
    private(set) var index = -1
    private(set) var remaining: TimeInterval = 0
    private var placeShown = false
    private var trafficShown = false
    private var showingTraffic = false

    mutating func update(dt: TimeInterval, meters: Int, district: CityDistrict,
                         placeVisible: Bool, trafficVisible: Bool, busy: Bool) -> String? {
        let next = CityDistrictCatalog.districtIndex(for: meters)
        if index != next {
            self = DistrictAnnouncements()
            index = next
        }
        remaining = max(0, remaining - dt)
        if busy || (showingTraffic && !trafficVisible) {
            remaining = 0
            return nil
        }
        // Give the opening controls a clear beat. Recheck the live view after any delay.
        guard meters >= 15, placeVisible else { return nil }
        if trafficVisible, !trafficShown, let key = district.trafficTitleKey {
            trafficShown = true
            placeShown = true
            showingTraffic = true
            remaining = 2.8
            return key
        }
        guard !placeShown else { return nil }
        placeShown = true
        remaining = 2.8
        return district.nameKey
    }
}
