//
//  ConfigNumberTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// How a number is written in the config.
struct ConfigNumberTests {
    @Test(arguments: [
        (13, "13"), (13.5, "13.5"), (0.7, "0.7"), (0.1 + 0.2, "0.3"), (0.125, "0.125"), (1200, "1200"), (0.01, "0.01"), (10000, "10000"), (0, "0"),
    ] as [(Double, String)])
    func numberIsShortWithAPointAndNoGrouping(number: Double, text: String) {
        #expect(ConfigNumber.text(number) == text)
    }

    /// Whatever the language, both signs are the decimal one.
    @Test(arguments: [
        ("0.5", 0.5), ("0,5", 0.5), (" 12 ", 12), ("12.", 12), (",5", 0.5), ("٠٫٥", 0.5), ("१२", 12),
    ] as [(String, Double)])
    func typedNumberIsRead(text: String, number: Double) {
        #expect(ConfigNumber.read(text) == number)
    }

    @Test(arguments: ["", " ", "8o", "1.000,5", "1,2,3", "-3", "1e3", "0x10", "nan", "inf", "12 pt", ".", "½"])
    func textWithAnythingElseIsNoNumber(text: String) {
        #expect(ConfigNumber.read(text) == nil)
    }

    @Test(arguments: ["en_US", "de_DE", "pl_PL", "fr_FR", "sv_SE", "ar_EG", "hi_IN", "fa_IR"])
    func numberReadsBackAsItIsShown(locale: String) {
        for number in [0.5, 13, 1234.25] {
            #expect(ConfigNumber.read(ConfigNumber.shown(number, in: Locale(identifier: locale))) == number, "\(locale) \(number)")
        }
    }

    @Test func scrollMultiplierReadsBackAsItIsWritten() {
        let multiplier = ScrollMultiplier(precision: 0.5, discrete: 4)

        #expect(multiplier.configValue == "precision:0.5,discrete:4")
        #expect(ScrollMultiplier(multiplier.configValue) == multiplier)
    }
}
