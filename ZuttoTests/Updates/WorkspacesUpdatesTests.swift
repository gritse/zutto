//
//  WorkspacesUpdatesTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the window tells the updater after a read of the config, and the menu's
/// "Check for Updates…".
struct WorkspacesUpdatesTests {
    @Test func firstReadOfTheConfigStartsTheUpdaterWithItsSettings() {
        var state = WorkspacesState()
        let config = Config(values: ["auto-update": ["off"]])
        let settings = UpdateSettings(checksAutomatically: false)

        expect(.config(.loaded(config)), on: &state, effects: [.config(.apply(config)), .updates(.apply(settings))]) {
            $0.config = config
            $0.updates.told = settings
        }
    }

    @Test func readThatChangedASettingTellsTheUpdaterAgain() {
        var state = WorkspacesState()
        let config = Config(values: ["auto-update-channel": ["beta"]])
        let settings = UpdateSettings(channel: .beta)

        workspacesReduce(state: &state, action: .config(.loaded(Config())))

        expect(.config(.loaded(config)), on: &state, effects: [.config(.apply(config)), .updates(.apply(settings))]) {
            $0.config = config
            $0.updates.told = settings
        }
    }

    @Test func readThatChangedNeitherTellsTheUpdaterNothing() {
        var state = WorkspacesState()
        let config = Config(values: ["font-size": ["18"], "auto-update": ["check"]])

        workspacesReduce(state: &state, action: .config(.loaded(Config())))

        expect(.config(.loaded(config)), on: &state, effects: [.config(.apply(config))]) {
            $0.config = config
        }
    }

    /// The appearance is told before the file is read: the updater waits for the file.
    @Test func appearanceThatChangedTellsTheUpdaterNothing() {
        var state = WorkspacesState()

        expect(.config(.appearanceChanged(isDark: true)), on: &state, effects: [.config(.load(isDark: true))]) {
            $0.isDark = true
        }
    }

    @Test func checkForUpdatesIsGreyedOutUntilTheUpdaterCanCheck() {
        var state = WorkspacesState()

        #expect(!AppCommand.checkForUpdates.isEnabled(in: state))
        #expect(AppCommand.checkForUpdates.action(in: state) == nil)

        state.updates.canCheck = true

        #expect(AppCommand.checkForUpdates.isEnabled(in: state))
    }

    @Test func checkForUpdatesAsksTheUpdaterForACheck() {
        var state = WorkspacesState()

        state.updates.canCheck = true

        expect(command: .checkForUpdates, on: &state, effects: [.updates(.check)])
    }
}
