//
//  ConfigNumberTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// How a number is written in the config.
struct ConfigNumberTests {
    @Test(arguments: [
        (13, "13"), (13.5, "13.5"), (0.7, "0.7"), (0.1 + 0.2, "0.3"), (1200, "1200"), (0.01, "0.01"), (10000, "10000"), (0, "0"),
    ] as [(Double, String)])
    func numberIsShortWithAPointAndNoGrouping(number: Double, text: String) {
        #expect(ConfigNumber.text(number) == text)
    }

    @Test func scrollMultiplierReadsBackAsItIsWritten() {
        let multiplier = ScrollMultiplier(precision: 0.5, discrete: 4)

        #expect(multiplier.configValue == "precision:0.5,discrete:4")
        #expect(ScrollMultiplier(multiplier.configValue) == multiplier)
    }
}
