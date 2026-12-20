import Foundation

public struct CitySequenceWeights: Equatable, Sendable {
    public let hallway: Double
    public let collapse: Double
    public let bomb: Double
    public let crane: Double
    public let billboard: Double
    public let leg: Double
    public let overheadRateScale: Double
    public let shortRoofBias: Double
    public let gapHeightBias: Double

    public init(
        hallway: Double = 1.0,
        collapse: Double = 1.0,
        bomb: Double = 1.0,
        crane: Double = 1.0,
        billboard: Double = 1.0,
        leg: Double = 1.0,
        overheadRateScale: Double = 1.0,
        shortRoofBias: Double = 1.0,
        gapHeightBias: Double = 1.0
    ) {
        self.hallway = hallway
        self.collapse = collapse
        self.bomb = bomb
        self.crane = crane
        self.billboard = billboard
        self.leg = leg
        self.overheadRateScale = overheadRateScale
        self.shortRoofBias = shortRoofBias
        self.gapHeightBias = gapHeightBias
    }
}

public struct CityProfile: Equatable, Sendable {
    public let speedScale: Double
    public let fallSpeedScale: Double
    public let perfectEdgeWindowScale: Double
    public let energyGainScale: Double
    public let flightPickupDensityScale: Double
    public let weights: CitySequenceWeights
    public let skyAccentHex: UInt32
    public let shortCode: String

    public init(
        speedScale: Double = 1.0,
        fallSpeedScale: Double = 1.0,
        perfectEdgeWindowScale: Double = 1.0,
        energyGainScale: Double = 1.0,
        flightPickupDensityScale: Double = 1.0,
        weights: CitySequenceWeights = CitySequenceWeights(),
        skyAccentHex: UInt32,
        shortCode: String
    ) {
        self.speedScale = speedScale
        self.fallSpeedScale = fallSpeedScale
        self.perfectEdgeWindowScale = perfectEdgeWindowScale
        self.energyGainScale = energyGainScale
        self.flightPickupDensityScale = flightPickupDensityScale
        self.weights = weights
        self.skyAccentHex = skyAccentHex
        self.shortCode = shortCode
    }
}

public enum GameCity: String, CaseIterable, Identifiable, Sendable {
    case beijing
    case shanghai
    case newYork
    case losAngeles
    case sanFrancisco
    case london
    case barcelona
    case newDelhi
    case bangkok

    public static let storageKey = "verge.selectedCity"

    public var id: String { rawValue }

    public var recommendedTheme: GameTheme {
        switch self {
        case .beijing: return .classic
        case .shanghai: return .cyber
        case .newYork: return .dusk
        case .losAngeles: return .dusk
        case .sanFrancisco: return .rain
        case .london: return .rain
        case .barcelona: return .aurora
        case .newDelhi: return .dusk
        case .bangkok: return .crimson
        }
    }

    public var hasCustomArtPack: Bool {
        switch self {
        case .beijing, .newYork, .bangkok:
            return true
        case .shanghai, .losAngeles, .sanFrancisco, .london, .barcelona, .newDelhi:
            return false
        }
    }

    /// Progression metadata only; not enforced while all cities are unlocked for preview.
    public var requiredLevel: Int {
        switch self {
        case .beijing, .newYork, .bangkok:
            return 1
        case .shanghai, .london:
            return 2
        case .sanFrancisco, .losAngeles:
            return 3
        case .barcelona, .newDelhi:
            return 4
        }
    }

    /// Future IAP identifier metadata (not enforced yet during TestFlight preview).
    public var iapProductID: String? {
        switch self {
        case .beijing, .newYork, .bangkok:
            return nil
        case .shanghai, .losAngeles, .sanFrancisco, .london, .barcelona, .newDelhi:
            return "net.hyperpurity.offtheclock.city.\(rawValue)"
        }
    }

    /// All 9 cities are unlocked for TestFlight preview.
    public var isUnlockedForPlay: Bool { true }

    public var assetSubdirectory: String { "city/\(rawValue.lowercased())" }

    public static func loadSaved(defaults: UserDefaults = .standard) -> GameCity {
        guard let raw = defaults.string(forKey: storageKey),
              let city = GameCity(rawValue: raw) else {
            return .beijing
        }
        return city
    }

    public func save(defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.storageKey)
    }

    public var profile: CityProfile {
        switch self {
        case .beijing:
            return CityProfile(
                weights: CitySequenceWeights(hallway: 1.25),
                skyAccentHex: 0xC83E37,
                shortCode: "BJ"
            )
        case .shanghai:
            return CityProfile(
                weights: CitySequenceWeights(hallway: 1.60),
                skyAccentHex: 0x00D4FF,
                shortCode: "SH"
            )
        case .newYork:
            return CityProfile(
                perfectEdgeWindowScale: 1.15,
                weights: CitySequenceWeights(
                    collapse: 1.30,
                    billboard: 1.35,
                    gapHeightBias: 1.25
                ),
                skyAccentHex: 0xF5A623,
                shortCode: "NYC"
            )
        case .losAngeles:
            return CityProfile(
                speedScale: 1.05,
                weights: CitySequenceWeights(
                    bomb: 1.25,
                    crane: 1.30
                ),
                skyAccentHex: 0xFF7849,
                shortCode: "LA"
            )
        case .sanFrancisco:
            return CityProfile(
                weights: CitySequenceWeights(
                    leg: 1.30,
                    gapHeightBias: 1.20
                ),
                skyAccentHex: 0x6BB6D9,
                shortCode: "SF"
            )
        case .london:
            return CityProfile(
                fallSpeedScale: 0.88,
                weights: CitySequenceWeights(
                    hallway: 1.20,
                    billboard: 1.20
                ),
                skyAccentHex: 0x5B7B9A,
                shortCode: "LDN"
            )
        case .barcelona:
            return CityProfile(
                perfectEdgeWindowScale: 1.12,
                weights: CitySequenceWeights(shortRoofBias: 1.50),
                skyAccentHex: 0x2FD3B2,
                shortCode: "BCN"
            )
        case .newDelhi:
            return CityProfile(
                flightPickupDensityScale: 1.35,
                skyAccentHex: 0xFF9F43,
                shortCode: "DEL"
            )
        case .bangkok:
            return CityProfile(
                energyGainScale: 1.10,
                weights: CitySequenceWeights(
                    crane: 1.25,
                    overheadRateScale: 1.45
                ),
                skyAccentHex: 0xFF4757,
                shortCode: "BKK"
            )
        }
    }
}
