//
//  ConfigTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The settings that turn a behaviour on or off.
struct ConfigTests {
    @Test func everyBehaviourIsOnWithoutAConfig() {
        let config = Config()

        #expect(config.savesWindowState)
        #expect(config.restoresTabDirectories)
        #expect(config.newTabsInheritDirectory)
        #expect(config.numbersTabs)
    }

    @Test(arguments: [("always", true), ("default", true), ("never", false), ("nonsense", true)])
    func windowSaveStateIsOffOnlyWithNever(value: String, expected: Bool) {
        #expect(Config(values: ["window-save-state": [value]]).savesWindowState == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabRestoreWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-restore-working-directory": [value]]).restoresTabDirectories == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabInheritWorkingDirectoryIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-inherit-working-directory": [value]]).newTabsInheritDirectory == expected)
    }

    @Test(arguments: [("true", true), ("false", false)])
    func tabNumberingIsRead(value: String, expected: Bool) {
        #expect(Config(values: ["tab-numbering": [value]]).numbersTabs == expected)
    }

    @Test func lastValueOfARepeatedSettingWins() {
        #expect(!Config(values: ["tab-numbering": ["true", "false"]]).numbersTabs)
    }
}
