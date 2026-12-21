import XCTest
@testable import Verge

final class RunModifiersTests: XCTestCase {
    func testAllFiveThemeModifiersMatchDesign() {
        let sunny = GameTheme.sunny.modifier
        XCTAssertEqual(sunny.energyGainScale, 1.25, accuracy: 0.0001)
        XCTAssertEqual(sunny.speedScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(sunny.gravityScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(sunny.fallSpeedScale, 1.0, accuracy: 0.0001)
        XCTAssertFalse(sunny.hasWindCycles)
        XCTAssertFalse(sunny.hasBeatBonus)
        XCTAssertFalse(sunny.isSpotlightNight)

        let day = GameTheme.day.modifier
        XCTAssertEqual(day, ThemeModifier())

        let night = GameTheme.night.modifier
        XCTAssertEqual(night.speedScale, 1.08, accuracy: 0.0001)
        XCTAssertTrue(night.hasBeatBonus)
        XCTAssertEqual(night.beatBonusEnergy, 0.10, accuracy: 0.0001)
        XCTAssertEqual(night.flightPickupValueScale, 1.20, accuracy: 0.0001)
        XCTAssertTrue(night.isSpotlightNight)

        let rain = GameTheme.rain.modifier
        XCTAssertEqual(rain.gravityScale, 0.94, accuracy: 0.0001)
        XCTAssertEqual(rain.salaryMultiplier, 1.15, accuracy: 0.0001)
        XCTAssertTrue(rain.hasWindCycles)
        XCTAssertEqual(rain.windSpeedAmplitude, 0.12, accuracy: 0.0001)

        let snow = GameTheme.snow.modifier
        XCTAssertEqual(snow.fallSpeedScale, 0.90, accuracy: 0.0001)
        XCTAssertEqual(snow.gravityScale, 0.95, accuracy: 0.0001)
        XCTAssertEqual(snow.flightPickupValueScale, 1.20, accuracy: 0.0001)
        XCTAssertEqual(snow.salaryMultiplier, 1.20, accuracy: 0.0001)

        for theme in GameTheme.allCases {
            XCTAssertTrue(theme.isUnlockedForPlay, "\(theme) should be unlocked for preview")
            XCTAssertNil(theme.iapProductID, "\(theme) should have nil iapProductID")
        }
    }

    func testSafetyClampsForOutOfRangeValues() {
        let tooLow = RunModifiers(
            city: .beijing,
            theme: .day,
            speedScale: 0.1,
            gravityScale: 0.1,
            fallSpeedScale: 0.1,
            energyGainScale: 0.1,
            comboDecayScale: 0.1,
            salaryMultiplier: 0.1,
            perfectEdgeWindowScale: 0.1,
            overheadRateScale: 0.1,
            flightPickupDensityScale: 0.1,
            flightPickupValueScale: 0.1,
            weights: CitySequenceWeights(
                hallway: 0.1,
                collapse: 0.1,
                bomb: 0.1,
                crane: 0.1,
                billboard: 0.1,
                leg: 0.1,
                overheadRateScale: 0.1,
                shortRoofBias: 0.1,
                gapHeightBias: 0.1
            )
        )
        XCTAssertEqual(tooLow.speedScale, 0.85, accuracy: 0.0001)
        XCTAssertEqual(tooLow.gravityScale, 0.88, accuracy: 0.0001)
        XCTAssertEqual(tooLow.fallSpeedScale, 0.82, accuracy: 0.0001)
        XCTAssertEqual(tooLow.energyGainScale, 0.80, accuracy: 0.0001)
        XCTAssertEqual(tooLow.comboDecayScale, 0.85, accuracy: 0.0001)
        XCTAssertEqual(tooLow.salaryMultiplier, 0.75, accuracy: 0.0001)
        XCTAssertEqual(tooLow.perfectEdgeWindowScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(tooLow.overheadRateScale, 0.80, accuracy: 0.0001)
        XCTAssertEqual(tooLow.flightPickupDensityScale, 0.85, accuracy: 0.0001)
        XCTAssertEqual(tooLow.flightPickupValueScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.hallway, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.collapse, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.bomb, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.crane, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.billboard, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.leg, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.overheadRateScale, 0.80, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.shortRoofBias, 0.5, accuracy: 0.0001)
        XCTAssertEqual(tooLow.weights.gapHeightBias, 0.5, accuracy: 0.0001)

        let tooHigh = RunModifiers(
            city: .beijing,
            theme: .day,
            speedScale: 9.0,
            gravityScale: 9.0,
            fallSpeedScale: 9.0,
            energyGainScale: 9.0,
            comboDecayScale: 9.0,
            salaryMultiplier: 9.0,
            perfectEdgeWindowScale: 9.0,
            overheadRateScale: 9.0,
            flightPickupDensityScale: 9.0,
            flightPickupValueScale: 9.0,
            weights: CitySequenceWeights(
                hallway: 9.0,
                collapse: 9.0,
                bomb: 9.0,
                crane: 9.0,
                billboard: 9.0,
                leg: 9.0,
                overheadRateScale: 9.0,
                shortRoofBias: 9.0,
                gapHeightBias: 9.0
            )
        )
        XCTAssertEqual(tooHigh.speedScale, 1.20, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.gravityScale, 1.08, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.fallSpeedScale, 1.05, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.energyGainScale, 1.50, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.comboDecayScale, 1.30, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.salaryMultiplier, 1.50, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.perfectEdgeWindowScale, 1.25, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.overheadRateScale, 1.60, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.flightPickupDensityScale, 1.50, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.flightPickupValueScale, 2.5, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.hallway, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.collapse, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.bomb, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.crane, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.billboard, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.leg, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.overheadRateScale, 1.60, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.shortRoofBias, 2.0, accuracy: 0.0001)
        XCTAssertEqual(tooHigh.weights.gapHeightBias, 2.0, accuracy: 0.0001)
    }

    func testAllCityThemeCombinationsStayWithinSafetyBounds() {
        for city in GameCity.allCases {
            for theme in GameTheme.allCases {
                let m = RunModifiers.combine(city: city, theme: theme)
                XCTAssertEqual(m.city, city)
                XCTAssertEqual(m.theme, theme)
                XCTAssertTrue(RunModifiers.speedScaleRange.contains(m.speedScale))
                XCTAssertTrue(RunModifiers.gravityScaleRange.contains(m.gravityScale))
                XCTAssertTrue(RunModifiers.fallSpeedScaleRange.contains(m.fallSpeedScale))
                XCTAssertTrue(RunModifiers.energyGainScaleRange.contains(m.energyGainScale))
                XCTAssertTrue(RunModifiers.comboDecayScaleRange.contains(m.comboDecayScale))
                XCTAssertTrue(RunModifiers.salaryMultiplierRange.contains(m.salaryMultiplier))
                XCTAssertTrue(RunModifiers.perfectEdgeWindowScaleRange.contains(m.perfectEdgeWindowScale))
                XCTAssertTrue(RunModifiers.overheadRateScaleRange.contains(m.overheadRateScale))
                XCTAssertEqual(m.overheadRateScale, m.weights.overheadRateScale, accuracy: 0.0001)
                XCTAssertTrue(RunModifiers.flightPickupDensityScaleRange.contains(m.flightPickupDensityScale))
                XCTAssertTrue(RunModifiers.flightPickupValueScaleRange.contains(m.flightPickupValueScale))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.hallway))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.collapse))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.bomb))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.crane))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.billboard))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.leg))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.shortRoofBias))
                XCTAssertTrue(RunModifiers.sequenceWeightRange.contains(m.weights.gapHeightBias))
            }
        }
    }

    func testRepresentativeCityThemeCompositions() {
        let laSunny = RunModifiers.combine(city: .losAngeles, theme: .sunny)
        XCTAssertEqual(laSunny.speedScale, 1.05, accuracy: 0.0001)
        XCTAssertEqual(laSunny.energyGainScale, 1.25, accuracy: 0.0001)
        XCTAssertEqual(laSunny.weights.bomb, 1.25, accuracy: 0.0001)
        XCTAssertEqual(laSunny.weights.crane, 1.30, accuracy: 0.0001)

        let bkkNight = RunModifiers.combine(city: .bangkok, theme: .night)
        XCTAssertEqual(bkkNight.speedScale, 1.08, accuracy: 0.0001)
        XCTAssertEqual(bkkNight.energyGainScale, 1.10, accuracy: 0.0001)
        XCTAssertEqual(bkkNight.overheadRateScale, 1.45, accuracy: 0.0001)
        XCTAssertEqual(bkkNight.weights.crane, 1.25, accuracy: 0.0001)
        XCTAssertTrue(bkkNight.isSpotlightNight)
        XCTAssertTrue(bkkNight.hasBeatBonus)
        XCTAssertEqual(bkkNight.flightPickupValueScale, 1.20, accuracy: 0.0001)

        let nycSnow = RunModifiers.combine(city: .newYork, theme: .snow)
        XCTAssertEqual(nycSnow.fallSpeedScale, 0.90, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.gravityScale, 0.95, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.flightPickupValueScale, 1.20, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.salaryMultiplier, 1.20, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.perfectEdgeWindowScale, 1.15, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.weights.billboard, 1.35, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.weights.collapse, 1.30, accuracy: 0.0001)
        XCTAssertEqual(nycSnow.weights.gapHeightBias, 1.25, accuracy: 0.0001)

        let londonRain = RunModifiers.combine(city: .london, theme: .rain)
        XCTAssertEqual(londonRain.fallSpeedScale, 0.88, accuracy: 0.0001)
        XCTAssertEqual(londonRain.gravityScale, 0.94, accuracy: 0.0001)
        XCTAssertTrue(londonRain.hasWindCycles)
        XCTAssertEqual(londonRain.windSpeedAmplitude, 0.12, accuracy: 0.0001)

        // London (0.88) + Snow (0.90) = 0.792, clamped to safety bound 0.82.
        let londonSnow = RunModifiers.combine(city: .london, theme: .snow)
        XCTAssertEqual(londonSnow.fallSpeedScale, 0.82, accuracy: 0.0001)

        let shNight = RunModifiers.combine(city: .shanghai, theme: .night)
        XCTAssertTrue(shNight.hasBeatBonus)
        XCTAssertEqual(shNight.beatBonusEnergy, 0.10, accuracy: 0.0001)
        XCTAssertEqual(shNight.weights.hallway, 1.60, accuracy: 0.0001)

        let bcnSunny = RunModifiers.combine(city: .barcelona, theme: .sunny)
        XCTAssertEqual(bcnSunny.energyGainScale, 1.25, accuracy: 0.0001)
        XCTAssertEqual(bcnSunny.weights.shortRoofBias, 1.50, accuracy: 0.0001)
    }
}
