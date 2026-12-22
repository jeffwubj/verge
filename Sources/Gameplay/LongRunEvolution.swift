import Foundation

/// Adds new second-lap obstacle sequences to endless runs without changing the legacy or daily path.
enum LongRunEvolution {
    static func plan(from base: EndlessRoutePlan, meters: Int, city: GameCity,
                     weather: WeatherKind, seed: UInt64, recentTokens: [String] = []) -> EndlessRoutePlan {
        guard meters >= 1_600, base.phase != .relax, base.pattern.intensity > 0,
              !base.isTwoBeatFollowUp else { return base }
        let roll = mixed(seed: seed, city: city, meters: meters / 40)
        let candidates: [EndlessPattern]

        if meters >= 3_200, roll % 4 == 0 {
            // Rotate rare phrases while avoiding the last four built action strings.
            candidates = [.rareRelay, .rareHopRelay, .neonRelay, .neonMirror, .emberChain, .emberBack]
        } else if meters >= 2_400 {
            // Each weather front has distinct action orders and alternate variants for cooldowns.
            switch weather {
            case .rain: candidates = [.rainFront, .rainBack]
            case .snow: candidates = [.snowDrift, .snowTail, .tripleHop]
            case .neon: candidates = [.neonRelay, .neonMirror, .rareHopRelay, .emberBack]
            case .embers: candidates = [.emberChain, .emberBack, .snowTail, .rainFront]
            case .ash: candidates = [.longRunWeave, .rainFront, .snowTail]
            }
        } else {
            // City preferences choose a local vocabulary of new compound sequences.
            let preferences: [GameCity: [EndlessPattern]] = [
                .newYork: [.longRunWeave, .rainFront, .snowTail],
                .losAngeles: [.snowDrift, .emberChain, .rareHopRelay],
                .sanFrancisco: [.longRunWeave, .snowTail, .rainBack],
                .tokyo: [.neonRelay, .neonMirror, .rareRelay],
                .london: [.rainFront, .rainBack, .longRunWeave],
                .barcelona: [.snowDrift, .rainFront, .snowTail],
                .beijing: [.longRunWeave, .emberChain, .rareHopRelay],
                .shanghai: [.rainFront, .rainBack, .neonMirror],
                .bangkok: [.neonRelay, .neonMirror, .emberBack]
            ]
            candidates = preferences[city, default: [.longRunWeave, .rainFront, .snowDrift]]
        }

        let recentActions = Set(recentTokens.compactMap { $0.split(separator: ":").last.map(String.init) })
        let cooledCandidates = candidates.filter { recentActions.contains(actionToken(for: $0)) == false }
        guard let selected = (cooledCandidates.isEmpty ? candidates : cooledCandidates)
            .dropFirst(Int(roll % UInt64(cooledCandidates.isEmpty ? candidates.count : cooledCandidates.count))).first else {
            return base
        }
        return EndlessRoutePlan(pattern: selected, phase: base.phase, districtIndex: base.districtIndex,
                                isOpening: base.isOpening, isTwoBeatFollowUp: false, stepsRemaining: 0)
    }

    private static func actionToken(for pattern: EndlessPattern) -> String {
        pattern.actions.map(\.rawValue).joined()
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
