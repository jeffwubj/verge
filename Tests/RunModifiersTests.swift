import XCTest
@testable import Verge

final class RunModifiersTests: XCTestCase {
    func testAllSevenThemeModifiersMatchDesign() {
        let classic = GameTheme.classic.modifier
        XCTAssertEqual(classic, ThemeModifier())

        let dusk = GameTheme.dusk.modifier
        XCTAssertEqual(dusk.energyGainScale, 1.30, accuracy: 0.0001)
        XCTAssertEqual(dusk.comboDecayScale, 1.15, accuracy: 0.0001)
        XCTAssertFalse(dusk.hasWindCycles)
        XCTAssertFalse(dusk.hasBeatBonus)
        XCTAssertFalse(dusk.hasOneTimeShield)
        XCTAssertFalse(dusk.isSpotlightNight)

        let cyber = GameTheme.cyber.modifier
        XCTAssertEqual(cyber.speedScale, 1.06, accuracy: 0.0001)
        XCTAssertTrue(cyber.hasBeatBonus)
        XCTAssertEqual(cyber.beatBonusEnergy, 0.10, accuracy: 0.0001)

        let rain = GameTheme.rain.modifier
        XCTAssertEqual(rain.gravityScale, 0.94, accuracy: 0.0001)
        XCTAssertEqual(rain.salaryMultiplier, 1.15, accuracy: 0.0001)
        XCTAssertTrue(rain.hasWindCycles)
        XCTAssertEqual(rain.windSpeedAmplitude, 0.12, accuracy: 0.0001)

        let aurora = GameTheme.aurora.modifier
        XCTAssertEqual(aurora.speedScale, 0.92, accuracy: 0.0001)
        XCTAssertEqual(aurora.salaryMultiplier, 0.85, accuracy: 0.0001)
        XCTAssertTrue(aurora.hasOneTimeShield)

        let crimson = GameTheme.crimson.modifier
        XCTAssertEqual(crimson.speedScale, 1.14, accuracy: 0.0001)
        XCTAssertEqual(crimson.collapseBombWeightScale, 1.35, accuracy: 0.0001)
        XCTAssertEqual(crimson.smashEnergyRefund, 0.20, accuracy: 0.0001)
        XCTAssertEqual(crimson.salaryMultiplier, 1.35, accuracy: 0.0001)

        let abyss = GameTheme.abyss.modifier
        XCTAssertTrue(abyss.isSpotlightNight)
        XCTAssertEqual(abyss.flightPickupValueScale, 2.0, accuracy: 0.0001)
        XCTAssertEqual(abyss.salaryMultiplier, 1.20, accuracy: 0.0001)

        for theme in GameTheme.allCases {
            XCTAssertTrue(theme.isUnlockedForPlay, "\(theme) should be unlocked for preview")
            XCTAssertNil(theme.iapProductID, "\(theme) should have nil iapProductID")
        }
    }

    func testSafetyClampsForOutOfRangeValues() {
        let tooLow = RunModifiers(
            city: .beijing,
            theme: .classic,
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
            theme: .classic,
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
        let laCrimson = RunModifiers.combine(city: .losAngeles, theme: .crimson)
        XCTAssertEqual(laCrimson.speedScale, 1.05 * 1.14, accuracy: 0.0001)
        XCTAssertEqual(laCrimson.weights.bomb, 1.25 * 1.35, accuracy: 0.0001)
        XCTAssertEqual(laCrimson.weights.crane, 1.30, accuracy: 0.0001)
        XCTAssertEqual(laCrimson.smashEnergyRefund, 0.20, accuracy: 0.0001)
        XCTAssertEqual(laCrimson.salaryMultiplier, 1.35, accuracy: 0.0001)

        let bkkDusk = RunModifiers.combine(city: .bangkok, theme: .dusk)
        XCTAssertEqual(bkkDusk.energyGainScale, 1.10 * 1.30, accuracy: 0.0001)
        XCTAssertEqual(bkkDusk.comboDecayScale, 1.15, accuracy: 0.0001)
        XCTAssertEqual(bkkDusk.overheadRateScale, 1.45, accuracy: 0.0001)
        XCTAssertEqual(bkkDusk.weights.crane, 1.25, accuracy: 0.0001)

        let nycAbyss = RunModifiers.combine(city: .newYork, theme: .abyss)
        XCTAssertTrue(nycAbyss.isSpotlightNight)
        XCTAssertEqual(nycAbyss.flightPickupValueScale, 2.0, accuracy: 0.0001)
        XCTAssertEqual(nycAbyss.perfectEdgeWindowScale, 1.15, accuracy: 0.0001)
        XCTAssertEqual(nycAbyss.weights.billboard, 1.35, accuracy: 0.0001)
        XCTAssertEqual(nycAbyss.weights.collapse, 1.30, accuracy: 0.0001)
        XCTAssertEqual(nycAbyss.weights.gapHeightBias, 1.25, accuracy: 0.0001)

        let londonRain = RunModifiers.combine(city: .london, theme: .rain)
        XCTAssertEqual(londonRain.fallSpeedScale, 0.88, accuracy: 0.0001)
        XCTAssertEqual(londonRain.gravityScale, 0.94, accuracy: 0.0001)
        XCTAssertTrue(londonRain.hasWindCycles)
        XCTAssertEqual(londonRain.windSpeedAmplitude, 0.12, accuracy: 0.0001)

        let shCyber = RunModifiers.combine(city: .shanghai, theme: .cyber)
        XCTAssertTrue(shCyber.hasBeatBonus)
        XCTAssertEqual(shCyber.beatBonusEnergy, 0.10, accuracy: 0.0001)
        XCTAssertEqual(shCyber.weights.hallway, 1.60, accuracy: 0.0001)

        let bcnAurora = RunModifiers.combine(city: .barcelona, theme: .aurora)
        XCTAssertTrue(bcnAurora.hasOneTimeShield)
        XCTAssertEqual(bcnAurora.speedScale, 0.92, accuracy: 0.0001)
        XCTAssertEqual(bcnAurora.weights.shortRoofBias, 1.50, accuracy: 0.0001)
    }
}
