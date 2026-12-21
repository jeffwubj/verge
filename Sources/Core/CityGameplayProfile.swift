import Foundation

/// The broad pattern families a future pattern director can schedule.
public enum CityPatternFamily: String, CaseIterable, Equatable, Sendable {
    case roofCrossing
    case vehicleRhythm
    case slideEmphasis
    case hallwayTransition
    case heightChanges
    case shortRoofCadence
    case longRecoveryRun
    case beamRhythm
    case lowObstacleBeat
    case scenicRewardArc
}

public enum CityEventPreference: String, CaseIterable, Equatable, Sendable {
    case lastTransit
    case overtimeBoss
    case commuterRush
    case rooftopReward
}

public struct CityGameplayDistrict: Equatable, Sendable {
    public let index: Int
    public let primaryPatternFamily: CityPatternFamily
    public let secondaryPatternFamily: CityPatternFamily

    public init(index: Int, primaryPatternFamily: CityPatternFamily, secondaryPatternFamily: CityPatternFamily) {
        self.index = index
        self.primaryPatternFamily = primaryPatternFamily
        self.secondaryPatternFamily = secondaryPatternFamily
    }
}

/// Deterministic identity data for one city. This layer deliberately contains no SpriteKit or RNG.
public struct CityGameplayProfile: Equatable, Sendable {
    public let city: GameCity
    public let primaryPatternFamily: CityPatternFamily
    public let secondaryPatternFamily: CityPatternFamily
    public let collectibleItemIdentifiers: [String]
    public let eventPreference: CityEventPreference
    public let districts: [CityGameplayDistrict]

    public init(
        city: GameCity,
        primaryPatternFamily: CityPatternFamily,
        secondaryPatternFamily: CityPatternFamily,
        collectibleItemIdentifiers: [String],
        eventPreference: CityEventPreference,
        districts: [CityGameplayDistrict]
    ) {
        self.city = city
        self.primaryPatternFamily = primaryPatternFamily
        self.secondaryPatternFamily = secondaryPatternFamily
        self.collectibleItemIdentifiers = collectibleItemIdentifiers
        self.eventPreference = eventPreference
        self.districts = districts.sorted { $0.index < $1.index }
    }

    public func district(at index: Int) -> CityGameplayDistrict {
        districts[index.clamped(to: 0...3)]
    }

    public func district(for index: Int) -> CityGameplayDistrict { district(at: index) }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int { Swift.min(Swift.max(self, range.lowerBound), range.upperBound) }
}

public enum CityGameplayCatalog {
    public static func profile(for city: GameCity) -> CityGameplayProfile { profiles[city]! }
    public static func district(for city: GameCity, index: Int) -> CityGameplayDistrict { profile(for: city).district(at: index) }
    public static let profiles: [GameCity: CityGameplayProfile] = {
        func districts(_ a: CityPatternFamily, _ b: CityPatternFamily) -> [CityGameplayDistrict] {
            (0..<4).map { i in CityGameplayDistrict(index: i, primaryPatternFamily: i == 0 ? a : b, secondaryPatternFamily: i == 3 ? a : b) }
        }
        return [
            .newYork: CityGameplayProfile(city: .newYork, primaryPatternFamily: .roofCrossing, secondaryPatternFamily: .scenicRewardArc, collectibleItemIdentifiers: ["nyc.bagel", "nyc.subway_ticket"], eventPreference: .lastTransit, districts: districts(.roofCrossing, .scenicRewardArc)),
            .losAngeles: CityGameplayProfile(city: .losAngeles, primaryPatternFamily: .scenicRewardArc, secondaryPatternFamily: .vehicleRhythm, collectibleItemIdentifiers: ["la.cold_brew", "la.clapperboard"], eventPreference: .overtimeBoss, districts: districts(.scenicRewardArc, .vehicleRhythm)),
            .sanFrancisco: CityGameplayProfile(city: .sanFrancisco, primaryPatternFamily: .heightChanges, secondaryPatternFamily: .roofCrossing, collectibleItemIdentifiers: ["sf.oat_latte", "sf.golden_gate_badge"], eventPreference: .rooftopReward, districts: districts(.heightChanges, .roofCrossing)),
            .tokyo: CityGameplayProfile(city: .tokyo, primaryPatternFamily: .slideEmphasis, secondaryPatternFamily: .beamRhythm, collectibleItemIdentifiers: ["tokyo.onigiri", "tokyo.ic_card"], eventPreference: .lastTransit, districts: districts(.slideEmphasis, .beamRhythm)),
            .london: CityGameplayProfile(city: .london, primaryPatternFamily: .longRecoveryRun, secondaryPatternFamily: .lowObstacleBeat, collectibleItemIdentifiers: ["london.tea", "london.bus_ticket"], eventPreference: .lastTransit, districts: districts(.longRecoveryRun, .lowObstacleBeat)),
            .barcelona: CityGameplayProfile(city: .barcelona, primaryPatternFamily: .shortRoofCadence, secondaryPatternFamily: .roofCrossing, collectibleItemIdentifiers: ["barcelona.croissant_coffee", "barcelona.mosaic_badge"], eventPreference: .rooftopReward, districts: districts(.shortRoofCadence, .roofCrossing)),
            .beijing: CityGameplayProfile(city: .beijing, primaryPatternFamily: .lowObstacleBeat, secondaryPatternFamily: .vehicleRhythm, collectibleItemIdentifiers: ["beijing.soy_milk", "beijing.tanghulu"], eventPreference: .overtimeBoss, districts: districts(.lowObstacleBeat, .vehicleRhythm)),
            .shanghai: CityGameplayProfile(city: .shanghai, primaryPatternFamily: .hallwayTransition, secondaryPatternFamily: .roofCrossing, collectibleItemIdentifiers: ["shanghai.iced_americano", "shanghai.bund_ferry_ticket"], eventPreference: .lastTransit, districts: districts(.hallwayTransition, .roofCrossing)),
            .bangkok: CityGameplayProfile(city: .bangkok, primaryPatternFamily: .vehicleRhythm, secondaryPatternFamily: .beamRhythm, collectibleItemIdentifiers: ["bangkok.Thai_tea", "bangkok.bts_ticket"], eventPreference: .lastTransit, districts: districts(.vehicleRhythm, .beamRhythm))
        ]
    }()
}

public extension GameCity {
    var gameplayProfile: CityGameplayProfile { CityGameplayCatalog.profile(for: self) }
}
