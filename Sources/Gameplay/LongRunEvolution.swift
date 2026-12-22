import Foundation

/// Adds second-lap route vocabulary to endless runs without changing the legacy or daily path.
enum LongRunEvolution {
    static func plan(from base: EndlessRoutePlan, meters: Int, city: GameCity,
                     weather: WeatherKind, seed: UInt64) -> EndlessRoutePlan {
        guard meters >= 1_600, base.phase != .relax, base.pattern.intensity > 0,
              !base.isTwoBeatFollowUp else { return base }
        let roll = mixed(seed: seed, city: city, meters: meters / 40)
        let pattern: EndlessPattern

        if meters >= 3_200, roll % 4 == 0 {
            // Rare, city-coded multi-action phrases rotate once a district has been repeated.
            let rare: [GameCity: [EndlessPattern]] = [
                .newYork: [.doubleHop, .hopSlide], .losAngeles: [.slideHop, .tripleHop],
                .sanFrancisco: [.stepDownLanding, .shortRoofHop], .tokyo: [.doubleBeam, .slideHop],
                .london: [.lowHallway, .hopSlide], .barcelona: [.shortRoofHop, .shortRoofBeam],
                .beijing: [.hutongHops, .slideHop], .shanghai: [.lowHallway, .hopSlide],
                .bangkok: [.doubleBeam, .hopSlide]
            ]
            pattern = rare[city, default: [.doubleHop, .slideHop]][Int(roll >> 8) % 2]
        } else if meters >= 2_400 {
            // Weather changes the action sequence, so rain/snow/neon affect route reading and input.
            let choices: [EndlessPattern]
            switch weather {
            case .rain: choices = city == .tokyo || city == .bangkok ? [.doubleBeam, .slideHop] : [.slideHop, .hopSlide]
            case .snow: choices = [.singleHop, .doubleHop, .shortRoofHop]
            case .neon: choices = [.hopSlide, .doubleBeam, .slideHop]
            case .embers: choices = [.doubleHop, .tripleHop, .slideHop]
            case .ash: choices = [.hopSlide, .singleBeam, .doubleHop]
            }
            pattern = choices[Int(roll % UInt64(choices.count))]
        } else {
            // First second-lap composites follow each city's established movement preference.
            let choices: [GameCity: [EndlessPattern]] = [
                .newYork: [.doubleHop, .hopSlide], .losAngeles: [.slideHop, .doubleHop],
                .sanFrancisco: [.stepDownLanding, .shortRoofHop], .tokyo: [.doubleBeam, .hopSlide],
                .london: [.lowHallway, .slideHop], .barcelona: [.shortRoofHop, .shortRoofBeam],
                .beijing: [.hutongHops, .doubleHop], .shanghai: [.lowHallway, .hopSlide],
                .bangkok: [.doubleBeam, .slideHop]
            ]
            let preferred = choices[city, default: [.doubleHop, .slideHop]]
            pattern = preferred[Int(roll % UInt64(preferred.count))]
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
