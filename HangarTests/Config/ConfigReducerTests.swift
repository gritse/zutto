//
//  ConfigReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// When the settings are read, and what is done with them once they are.
struct ConfigReducerTests {
    @Test func changeOfAppearanceIsRememberedAndTheSettingsAreReadForIt() {
        var config = Config()
        var isDark = false

        let effects = configReduce(config: &config, isDark: &isDark, action: .appearanceChanged(isDark: true))

        #expect(isDark)
        #expect(config == Config())
        #expect(effects == [.load(isDark: true)])
    }

    @Test func readingAgainReadsForTheAppearanceInUse() {
        var config = Config()
        var isDark = true

        let effects = configReduce(config: &config, isDark: &isDark, action: .reloadRequested)

        #expect(isDark)
        #expect(effects == [.load(isDark: true)])
    }

    @Test func settingsThatWereReadAreKeptAndGivenToTheTerminals() {
        var config = Config()
        var isDark = false
        let loaded = Config(values: ["font-size": ["18"]])

        let effects = configReduce(config: &config, isDark: &isDark, action: .loaded(loaded))

        #expect(config == loaded)
        #expect(!isDark)
        #expect(effects == [.apply(loaded)])
    }
}
