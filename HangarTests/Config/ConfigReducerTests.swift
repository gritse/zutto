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
        var editFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .appearanceChanged(isDark: true))

        #expect(isDark)
        #expect(config == Config())
        #expect(result.effects == [.load(isDark: true)])
        #expect(!result.wasAskedToReload)
    }

    @Test func readingAgainReadsForTheAppearanceInUseAndSaysItWasAskedFor() {
        var config = Config()
        var isDark = true
        var editFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .reloadRequested)

        #expect(isDark)
        #expect(result.effects == [.load(isDark: true)])
        #expect(result.wasAskedToReload)
    }

    @Test func editingOpensTheConfigAndReadsNothingYet() {
        var config = Config()
        var isDark = true
        var editFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .editRequested)

        #expect(config == Config())
        #expect(result.effects == [.edit])
        #expect(!result.wasAskedToReload)
    }

    @Test func failureToOpenTheConfigIsKeptUntilItIsDismissed() {
        var config = Config()
        var isDark = true
        var editFailure: String?

        let failed = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .editFailed(message: "no editor"))

        #expect(editFailure == "no editor")
        #expect(failed.effects.isEmpty)

        _ = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .editFailureDismissed)

        #expect(editFailure == nil)
    }

    @Test func settingsThatWereReadAreKeptAndGivenToTheTerminals() {
        var config = Config()
        var isDark = false
        var editFailure: String?
        let loaded = Config(values: ["font-size": ["18"]])

        let result = configReduce(config: &config, isDark: &isDark, editFailure: &editFailure, action: .loaded(loaded))

        #expect(config == loaded)
        #expect(!isDark)
        #expect(result.effects == [.apply(loaded)])
        #expect(!result.wasAskedToReload)
    }
}
