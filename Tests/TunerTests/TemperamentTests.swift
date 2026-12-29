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
                if idx == 6 || idx == 7 {
                    // Bach (Klais) and Just (Barbour) are specified directly in Hz (C4..B4)
                    XCTAssertGreaterThan(ratio, 200.0)
                    XCTAssertLessThan(ratio, 550.0)
                } else {
                    XCTAssertLessThan(ratio, 3.0)
                }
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
        let equal = TemperamentLibrary.builtins[8]

        // Kirnberger II: ratios are anchored at A4 (index 9), where Kirnberger II A = 1.677050983
        let kirnbergerII = TemperamentLibrary.builtins[0]
        XCTAssertEqual(kirnbergerII.name, "Kirnberger II")
        let ratioE = TemperamentLibrary.adjustmentRatio(
            noteNumber: 52, // E4
            key: 0,
            temperRatios: kirnbergerII.ratios
        )
        let expectedE = (kirnbergerII.ratios[4] / kirnbergerII.ratios[9]) / (equal.ratios[4] / equal.ratios[9])
        XCTAssertEqual(ratioE, expectedE, accuracy: 1e-6)
        let cents = 1200.0 * log2(ratioE)
        XCTAssertEqual(cents, -8.798, accuracy: 0.05)

        // Just (Barbour): frequencies directly in Hz with A=440
        let just = TemperamentLibrary.builtins[7]
        XCTAssertEqual(just.name, "Just (Barbour)")
        let ratioCJust = TemperamentLibrary.adjustmentRatio(
            noteNumber: 48, // C4
            key: 0,
            temperRatios: just.ratios
        )
        let expectedJust = (264.0 / 440.0) / (1.0 / 1.681792831)
        XCTAssertEqual(ratioCJust, expectedJust, accuracy: 1e-5)

        // Pythagorean: B (index 11) = 1.898437500, A (index 9) = 1.687500000, anchored at A4
        let pythagorean = TemperamentLibrary.builtins[9]
        XCTAssertEqual(pythagorean.name, "Pythagorean")
        let ratioB = TemperamentLibrary.adjustmentRatio(
            noteNumber: 59, // B4
            key: 0,
            temperRatios: pythagorean.ratios
        )
        let expectedB = (pythagorean.ratios[11] / pythagorean.ratios[9]) / (equal.ratios[11] / equal.ratios[9])
        XCTAssertEqual(ratioB, expectedB, accuracy: 1e-6)
    }

    func testKeyRotationConsistency() {
        // In Equal temperament, key rotation leaves adjustment identically 1.0 for every note/key
        let equal = TemperamentLibrary.builtins[8].ratios
        for key in 0..<12 {
            XCTAssertEqual(
                TemperamentLibrary.adjustmentRatio(noteNumber: 52, key: key, temperRatios: equal),
                1.0,
                accuracy: 1e-6
            )
        }
        // In Quarter-comma Meantone, 11 fifths are identical (5^(1/4)) while the wolf fifth sits
        // between G# (index 8) and Eb (index 3). Rotating key from C (0) to C#/Db (1) aligns A->E
        // directly onto the wolf fifth (a=8, n=3), shifting E4's adjustment by ~41 cents (~0.024).
        let meantone = TemperamentLibrary.builtins[11].ratios
        let cFifth = meantone[7] / meantone[0]
        let wolfFifth = (meantone[3] * 2.0) / meantone[8]
        XCTAssertNotEqual(cFifth, wolfFifth, accuracy: 1e-2)
        let e4KeyC = TemperamentLibrary.adjustmentRatio(noteNumber: 52, key: 0, temperRatios: meantone)
        let e4KeyDb = TemperamentLibrary.adjustmentRatio(noteNumber: 52, key: 1, temperRatios: meantone)
        XCTAssertNotEqual(e4KeyC, e4KeyDb, accuracy: 1e-2)
        XCTAssertEqual(e4KeyDb, (meantone[3] / meantone[8]) / (equal[3] / equal[8]), accuracy: 1e-7)
        // Chromatic pitch class + key alignment: noteNumber 52 key 0 has ratio relative to A4 matching table
        let expected = (meantone[4] / meantone[9]) / (equal[4] / equal[9])
        XCTAssertEqual(e4KeyC, expected, accuracy: 1e-7)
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
