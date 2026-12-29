// SPDX-License-Identifier: GPL-3.0-only
// Comprehensive tests for all 32 historical temperaments, adjustment ratios, and custom properties parsing

import XCTest
@testable import TunerCore

final class TemperamentTests: XCTestCase {
    func testAll32BuiltinTemperamentsCountAndLengths() {
        XCTAssertEqual(TemperamentLibrary.builtins.count, 32)
        XCTAssertEqual(TemperamentLibrary.builtinNames.count, 32)
        XCTAssertEqual(TemperamentLibrary.builtinRatios.count, 32)
        for (idx, temp) in TemperamentLibrary.builtins.enumerated() {
            XCTAssertEqual(temp.id, idx)
            XCTAssertEqual(temp.ratios.count, 12, "Temperament \(temp.name) must have 12 ratios")
            for ratio in temp.ratios {
                XCTAssertGreaterThan(ratio, 0.5)
                XCTAssertLessThan(ratio, 3.0)
            }
        }
    }

    func testEqualTemperamentExactValuesAndIdentityAdjustment() {
        let equal = TemperamentLibrary.builtins[8]
        XCTAssertEqual(equal.name, "Equal Temperament")
        XCTAssertEqual(equal.ratios[0], 1.000000000, accuracy: 1e-9)
        XCTAssertEqual(equal.ratios[1], 1.059463094, accuracy: 1e-9)
        XCTAssertEqual(equal.ratios[9], 1.681792831, accuracy: 1e-9)
        XCTAssertEqual(equal.ratios[11], 1.887748625, accuracy: 1e-9)

        for note in 0..<108 {
            for key in 0..<12 {
                let adjust = TemperamentLibrary.adjustmentRatio(
                    noteNumber: note,
                    key: key,
                    temperRatios: equal.ratios
                )
                XCTAssertEqual(adjust, 1.0, accuracy: 1e-6)
            }
        }
    }

    func testHistoricalTemperamentAdjustmentsRelativeToEqual() {
        // Kirnberger II: C major third (E) should be pure 5/4 ratio vs equal 1.259921 => ~-13.7 cents
        let kirnbergerII = TemperamentLibrary.builtins[0]
        XCTAssertEqual(kirnbergerII.name, "Kirnberger II")
        let ratioE = TemperamentLibrary.adjustmentRatio(
            noteNumber: 64, // E4 (C5 offset 57 + 7)
            key: 0,
            temperRatios: kirnbergerII.ratios
        )
        // Pure major third ratio 1.25 / 2^(4/12) = 0.992125
        XCTAssertEqual(ratioE, 1.25 / 1.259921050, accuracy: 1e-4)
        let cents = 1200.0 * log2(ratioE)
        XCTAssertEqual(cents, -13.686, accuracy: 0.05)

        // Just (Barbour): frequencies directly in Hz with A=440
        let just = TemperamentLibrary.builtins[7]
        XCTAssertEqual(just.name, "Just (Barbour)")
        let ratioCJust = TemperamentLibrary.adjustmentRatio(
            noteNumber: 60,
            key: 0,
            temperRatios: just.ratios
        )
        // C=264, A=440 => temperRatio = 0.6; equal ratio = 1 / 1.681792831 = 0.5946035575
        let expectedJust = (264.0 / 440.0) / (1.0 / 1.681792831)
        XCTAssertEqual(ratioCJust, expectedJust, accuracy: 1e-5)

        // Pythagorean: B (index 11) = 1.898437500 -> sharp fifth/narrow third
        let pythagorean = TemperamentLibrary.builtins[9]
        XCTAssertEqual(pythagorean.name, "Pythagorean")
        let ratioB = TemperamentLibrary.adjustmentRatio(
            noteNumber: 71,
            key: 0,
            temperRatios: pythagorean.ratios
        )
        XCTAssertEqual(ratioB, 1.8984375 / 1.887748625, accuracy: 1e-5)
    }

    func testKeyRotationConsistency() {
        let meantone = TemperamentLibrary.builtins[11]
        let cRatio = TemperamentLibrary.adjustmentRatio(noteNumber: 64, key: 0, temperRatios: meantone.ratios)
        let dRatio = TemperamentLibrary.adjustmentRatio(noteNumber: 66, key: 2, temperRatios: meantone.ratios)
        // In meantone, the same scale degree relative to its key must have identical adjustment ratio
        XCTAssertEqual(cRatio, dRatio, accuracy: 1e-6)
    }

    func testCustomPropertiesParsingMatchesHelpExample() {
        let properties = """
        # Custom Temperaments
        Custom: 1.000000000, 1.067871094, 1.125000000, 1.185185185, \\
                1.265625000, 1.333333333, 1.423828125, 1.500000000, \\
                1.601806641, 1.687500000, 1.777777778, 1.898437500

        #  41edo 12 note subset
        41edo: 0.995933333333333, 1.07023430212233, 1.122462048, 1.17711684266417, \\
               1.26504472893667, 1.3266973308906, 1.42571583230427, 1.49526051927677, \\
               1.5680347591656, 1.68521247642303, 1.76730548352053, 1.8992638916125
        """
        let parsed = TemperamentLibrary.parseCustomProperties(properties)
        XCTAssertEqual(parsed.count, 2)
        // Sorted alphabetically: 41edo before Custom
        XCTAssertEqual(parsed[0].name, "41edo")
        XCTAssertEqual(parsed[1].name, "Custom")
        XCTAssertEqual(parsed[0].id, 32)
        XCTAssertEqual(parsed[1].id, 33)
        XCTAssertEqual(parsed[1].ratios.count, 12)
        XCTAssertEqual(parsed[1].ratios[1], 1.067871094, accuracy: 1e-9)
        XCTAssertEqual(parsed[1].ratios[11], 1.898437500, accuracy: 1e-9)
    }

    func testCustomPropertiesMalformedValuesFallbackToOne() {
        let raw = """
        ! Exclamation comment
        Broken = 1.0, badval, 1.25
        EqualsStyle = 1, 1.1, 1.2
        """
        let parsed = TemperamentLibrary.parseCustomProperties(raw)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0].name, "Broken")
        XCTAssertEqual(parsed[0].ratios, [1.0, 1.0, 1.25])
        XCTAssertEqual(parsed[1].name, "EqualsStyle")
        XCTAssertEqual(parsed[1].ratios.count, 3)
    }

    func testLoadTemperamentsAppendsCustomAfterBuiltins() {
        let loaded = TemperamentLibrary.loadTemperaments(customProps: "MyTemp: 1,1.05,1.12,1.19,1.26,1.33,1.41,1.5,1.59,1.68,1.78,1.89")
        XCTAssertEqual(loaded.count, 33)
        XCTAssertEqual(loaded.last?.name, "MyTemp")
        XCTAssertEqual(loaded.last?.id, 32)
    }
}
