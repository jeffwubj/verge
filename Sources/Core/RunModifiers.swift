import Foundation

public struct RunModifiers: Equatable, Sendable {
    public static let speedScaleRange: ClosedRange<Double> = 0.85...1.20
    public static let gravityScaleRange: ClosedRange<Double> = 0.88...1.08
    public static let fallSpeedScaleRange: ClosedRange<Double> = 0.82...1.05
    public static let energyGainScaleRange: ClosedRange<Double> = 0.80...1.50
    public static let comboDecayScaleRange: ClosedRange<Double> = 0.85...1.30
    public static let salaryMultiplierRange: ClosedRange<Double> = 0.75...1.50
    public static let perfectEdgeWindowScaleRange: ClosedRange<Double> = 1.0...1.25
    public static let overheadRateScaleRange: ClosedRange<Double> = 0.80...1.60
    public static let flightPickupDensityScaleRange: ClosedRange<Double> = 0.85...1.50
    public static let flightPickupValueScaleRange: ClosedRange<Double> = 1.0...2.5
    public static let sequenceWeightRange: ClosedRange<Double> = 0.5...2.0

    public let city: GameCity
    public let theme: GameTheme

    public let speedScale: Double
    public let gravityScale: Double
    public let fallSpeedScale: Double
    public let energyGainScale: Double
    public let comboDecayScale: Double
    public let salaryMultiplier: Double
    public let perfectEdgeWindowScale: Double
    public let overheadRateScale: Double
    public let flightPickupDensityScale: Double
    public let flightPickupValueScale: Double
    public let weights: CitySequenceWeights

    public let hasWindCycles: Bool
    public let windSpeedAmplitude: Double
    public let hasBeatBonus: Bool
    public let beatBonusEnergy: Double
    public let hasOneTimeShield: Bool
    public let smashEnergyRefund: Double
    public let isSpotlightNight: Bool

    public init(
        city: GameCity,
        theme: GameTheme,
        speedScale: Double = 1.0,
        gravityScale: Double = 1.0,
        fallSpeedScale: Double = 1.0,
        energyGainScale: Double = 1.0,
        comboDecayScale: Double = 1.0,
        salaryMultiplier: Double = 1.0,
        perfectEdgeWindowScale: Double = 1.0,
        overheadRateScale: Double = 1.0,
        flightPickupDensityScale: Double = 1.0,
        flightPickupValueScale: Double = 1.0,
        weights: CitySequenceWeights = CitySequenceWeights(),
        hasWindCycles: Bool = false,
        windSpeedAmplitude: Double = 0.0,
        hasBeatBonus: Bool = false,
        beatBonusEnergy: Double = 0.0,
        hasOneTimeShield: Bool = false,
        smashEnergyRefund: Double = 0.0,
        isSpotlightNight: Bool = false
    ) {
        let clampedOverhead = Self.clamp(overheadRateScale, to: Self.overheadRateScaleRange)
        self.city = city
        self.theme = theme
        self.speedScale = Self.clamp(speedScale, to: Self.speedScaleRange)
        self.gravityScale = Self.clamp(gravityScale, to: Self.gravityScaleRange)
        self.fallSpeedScale = Self.clamp(fallSpeedScale, to: Self.fallSpeedScaleRange)
        self.energyGainScale = Self.clamp(energyGainScale, to: Self.energyGainScaleRange)
        self.comboDecayScale = Self.clamp(comboDecayScale, to: Self.comboDecayScaleRange)
        self.salaryMultiplier = Self.clamp(salaryMultiplier, to: Self.salaryMultiplierRange)
        self.perfectEdgeWindowScale = Self.clamp(perfectEdgeWindowScale, to: Self.perfectEdgeWindowScaleRange)
        self.overheadRateScale = clampedOverhead
        self.flightPickupDensityScale = Self.clamp(flightPickupDensityScale, to: Self.flightPickupDensityScaleRange)
        self.flightPickupValueScale = Self.clamp(flightPickupValueScale, to: Self.flightPickupValueScaleRange)
        self.weights = CitySequenceWeights(
            hallway: Self.clamp(weights.hallway, to: Self.sequenceWeightRange),
            collapse: Self.clamp(weights.collapse, to: Self.sequenceWeightRange),
            bomb: Self.clamp(weights.bomb, to: Self.sequenceWeightRange),
            crane: Self.clamp(weights.crane, to: Self.sequenceWeightRange),
            billboard: Self.clamp(weights.billboard, to: Self.sequenceWeightRange),
            leg: Self.clamp(weights.leg, to: Self.sequenceWeightRange),
            overheadRateScale: clampedOverhead,
            shortRoofBias: Self.clamp(weights.shortRoofBias, to: Self.sequenceWeightRange),
            gapHeightBias: Self.clamp(weights.gapHeightBias, to: Self.sequenceWeightRange)
        )
        self.hasWindCycles = hasWindCycles
        self.windSpeedAmplitude = windSpeedAmplitude
        self.hasBeatBonus = hasBeatBonus
        self.beatBonusEnergy = beatBonusEnergy
        self.hasOneTimeShield = hasOneTimeShield
        self.smashEnergyRefund = smashEnergyRefund
        self.isSpotlightNight = isSpotlightNight
    }

    public static func combine(city: GameCity, theme: GameTheme) -> RunModifiers {
        let cityProfile = city.profile
        let cityWeights = cityProfile.weights
        let themeMod = theme.modifier

        let combinedOverhead = cityWeights.overheadRateScale * themeMod.overheadRateScale
        let combinedWeights = CitySequenceWeights(
            hallway: cityWeights.hallway,
            collapse: cityWeights.collapse * themeMod.collapseBombWeightScale,
            bomb: cityWeights.bomb * themeMod.collapseBombWeightScale,
            crane: cityWeights.crane,
            billboard: cityWeights.billboard,
            leg: cityWeights.leg,
            overheadRateScale: combinedOverhead,
            shortRoofBias: cityWeights.shortRoofBias,
            gapHeightBias: cityWeights.gapHeightBias
        )

        return RunModifiers(
            city: city,
            theme: theme,
            speedScale: cityProfile.speedScale * themeMod.speedScale,
            gravityScale: themeMod.gravityScale,
            fallSpeedScale: cityProfile.fallSpeedScale * themeMod.fallSpeedScale,
            energyGainScale: cityProfile.energyGainScale * themeMod.energyGainScale,
            comboDecayScale: themeMod.comboDecayScale,
            salaryMultiplier: themeMod.salaryMultiplier,
            perfectEdgeWindowScale: cityProfile.perfectEdgeWindowScale,
            overheadRateScale: combinedOverhead,
            flightPickupDensityScale: cityProfile.flightPickupDensityScale,
            flightPickupValueScale: themeMod.flightPickupValueScale,
            weights: combinedWeights,
            hasWindCycles: themeMod.hasWindCycles,
            windSpeedAmplitude: themeMod.windSpeedAmplitude,
            hasBeatBonus: themeMod.hasBeatBonus,
            beatBonusEnergy: themeMod.beatBonusEnergy,
            hasOneTimeShield: themeMod.hasOneTimeShield,
            smashEnergyRefund: themeMod.smashEnergyRefund,
            isSpotlightNight: themeMod.isSpotlightNight
        )
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
