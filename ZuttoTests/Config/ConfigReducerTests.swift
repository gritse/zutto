//
//  ConfigReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// When the settings are read, and what is done with them once they are.
struct ConfigReducerTests {
    @Test func changeOfAppearanceIsRememberedAndTheSettingsAreReadForIt() {
        var config = Config()
        var isDark = false
        var openFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .appearanceChanged(isDark: true))

        #expect(isDark)
        #expect(config == Config())
        #expect(result.effects == [.load(isDark: true)])
        #expect(!result.wasAskedToReload)
    }

    @Test func readingAgainReadsForTheAppearanceInUseAndSaysItWasAskedFor() {
        var config = Config()
        var isDark = true
        var openFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .reloadRequested)

        #expect(isDark)
        #expect(result.effects == [.load(isDark: true)])
        #expect(result.wasAskedToReload)
    }

    @Test func editingOpensTheConfigAndReadsNothingYet() {
        var config = Config()
        var isDark = true
        var openFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .openRequested)

        #expect(config == Config())
        #expect(result.effects == [.open])
        #expect(!result.wasAskedToReload)
    }

    @Test func failureToOpenTheConfigIsKeptUntilItIsDismissed() {
        var config = Config()
        var isDark = true
        var openFailure: String?

        let failed = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .openFailed(message: "no editor"))

        #expect(openFailure == "no editor")
        #expect(failed.effects.isEmpty)

        _ = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .openFailureDismissed)

        #expect(openFailure == nil)
    }

    @Test func settingsThatWereReadAreKeptAndGivenToTheTerminals() {
        var config = Config()
        var isDark = false
        var openFailure: String?
        let loaded = Config(values: ["font-size": ["18"]])

        let result = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .loaded(loaded))

        #expect(config == loaded)
        #expect(!isDark)
        #expect(result.effects == [.apply(loaded)])
        #expect(!result.wasAskedToReload)
    }

    /// A config that is there and could not be read changes no setting: what was read
    /// before stays, marked, and is applied again, as the appearance may be another
    /// now; the next one that is read takes its place.
    @Test func aConfigThatCouldNotBeReadLeavesTheSettingsAsTheyWere() {
        let read = Config(values: ["font-size": ["18"]])
        var config = read
        var isDark = false
        var openFailure: String?

        let result = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .loaded(.unread))

        #expect(config.values == read.values)
        #expect(config.couldNotBeRead)
        #expect(result.effects == [.apply(config)])

        let again = configReduce(config: &config, isDark: &isDark, openFailure: &openFailure, action: .loaded(read))

        #expect(config == read)
        #expect(again.effects == [.apply(read)])
    }
}
