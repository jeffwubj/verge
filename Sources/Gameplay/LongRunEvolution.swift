import Foundation

/// Adds new second-lap obstacle sequences to endless runs without changing the legacy or daily path.
enum LongRunEvolution {
    static func plan(from base: EndlessRoutePlan, meters: Int, city: GameCity,
                     weather: WeatherKind, seed: UInt64) -> EndlessRoutePlan {
        guard meters >= 1_600, base.phase != .relax, base.pattern.intensity > 0,
              !base.isTwoBeatFollowUp else { return base }
        let roll = mixed(seed: seed, city: city, meters: meters / 40)
        let pattern: EndlessPattern

        if meters >= 3_200, roll % 4 == 0 {
            // Rotate two distinct four-action phrases at low frequency after the first repeat.
            pattern = roll & 0x100 == 0 ? .rareRelay : .rareHopRelay
        } else if meters >= 2_400 {
            // Each weather front has its own obstacle order and consequently different input timing.
            switch weather {
            case .rain: pattern = .rainFront
            case .snow: pattern = .snowDrift
            case .neon: pattern = .neonRelay
            case .embers: pattern = .emberChain
            case .ash: pattern = .longRunWeave
            }
        } else {
            // City preference changes the second-lap compound sequence while keeping the same safe vocabulary.
            let preferences: [GameCity: EndlessPattern] = [
                .newYork: .longRunWeave, .losAngeles: .snowDrift, .sanFrancisco: .longRunWeave,
                .tokyo: .neonRelay, .london: .rainFront, .barcelona: .snowDrift,
                .beijing: .longRunWeave, .shanghai: .rainFront, .bangkok: .neonRelay
            ]
            pattern = preferences[city, default: .longRunWeave]
        }

        return EndlessRoutePlan(pattern: pattern, phase: base.phase, districtIndex: base.districtIndex,
                                isOpening: base.isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
    }

    private static func mixed(seed: UInt64, city: GameCity, meters: Int) -> UInt64 {
        var value = seed ^ (UInt64(bitPattern: Int64(meters)) &* 0x9E3779B97F4A7C15)
        for byte in city.rawValue.utf8 { value = (value ^ UInt64(byte)) &* 0x100000001B3 }
        value ^= value >> 30
        value &*= 0xBF58476D1CE4E5B9
        value ^= value >> 27
        return value
    }
}
