//
//  ConfigUpdatesTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// `auto-update` and `auto-update-channel`, as the config gives them.
struct ConfigUpdatesTests {
    @Test func withoutSettingsZuttoChecksDailyForStableVersions() {
        #expect(Config().updateSettings == UpdateSettings(checksAutomatically: true, channel: .stable))
    }

    @Test(arguments: ["off", "OFF", "Off"])
    func offStopsTheChecksByThemselves(value: String) {
        let config = Config(values: ["auto-update": [value]])

        #expect(config.updateSettings == UpdateSettings(checksAutomatically: false, channel: .stable))
        #expect(config.unreadableSettings.isEmpty)
    }

    @Test func checkKeepsThem() {
        #expect(Config(values: ["auto-update": ["check"]]).updateSettings.checksAutomatically)
    }

    @Test(arguments: ["beta", "BETA"])
    func betaIsTheBetaChannel(value: String) {
        #expect(Config(values: ["auto-update-channel": [value]]).updateSettings.channel == .beta)
    }

    @Test func lastValueGivenCounts() {
        let config = Config(values: ["auto-update": ["off", "check"], "auto-update-channel": ["beta", "stable"]])

        #expect(config.updateSettings == UpdateSettings())
    }

    /// Ghostty's `download` installs by itself, which Zutto does not do, and `tip` is
    /// Ghostty's own channel.
    @Test(arguments: [("auto-update", "download"), ("auto-update", "yes"), ("auto-update-channel", "tip"), ("auto-update-channel", "nightly")])
    func valueTheTableDoesNotTakeKeepsTheDefaultAndIsNamed(key: String, value: String) {
        let config = Config(values: [key: [value]])

        #expect(config.updateSettings == UpdateSettings())
        #expect(config.unreadableSettings == ["\(key) = \(value)"])
    }
}
