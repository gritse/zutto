//
//  ConfigTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// The settings that turn a behaviour on or off, and the padding around the terminal.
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

    @Test(arguments: [("True", true), ("TRUE", true), ("False", false), ("FALSE", false)])
    func onAndOffAreReadInAnyLetterCase(value: String, expected: Bool) {
        #expect(Config(values: ["tab-numbering": [value]]).numbersTabs == expected)
    }

    @Test func neverIsReadInAnyLetterCase() {
        #expect(!Config(values: ["window-save-state": ["Never"]]).savesWindowState)
    }

    // MARK: Values that cannot be read

    @Test(arguments: ["flase", "no", "off", "0", "yes"])
    func mistypedSwitchKeepsItsDefaultAndIsReported(value: String) {
        let config = Config(values: ["tab-numbering": [value]])

        #expect(config.numbersTabs)
        #expect(config.unreadableSettings == ["tab-numbering = \(value)"])
    }

    @Test(arguments: [
        "font-thicken",
        "tab-restore-working-directory",
        "tab-inherit-working-directory",
        "tab-numbering",
    ])
    func everySwitchReportsAValueItCannotRead(key: String) {
        #expect(Config(values: [key: ["maybe"]]).unreadableSettings == ["\(key) = maybe"])
    }

    @Test func unknownWindowSaveStateKeepsSavingAndIsReported() {
        let config = Config(values: ["window-save-state": ["nver"]])

        #expect(config.savesWindowState)
        #expect(config.unreadableSettings == ["window-save-state = nver"])
    }

    @Test func readableValuesAreNotReported() {
        let config = Config(values: [
            "font-thicken": ["false"],
            "tab-numbering": ["True"],
            "tab-inherit-working-directory": ["false"],
            "window-save-state": ["default"],
            "font-size": ["14"],
        ])

        #expect(config.unreadableSettings.isEmpty)
    }

    @Test func configWithoutSettingsReportsNothing() {
        #expect(Config().unreadableSettings.isEmpty)
    }

    @Test func lastValueOfARepeatedSettingWins() {
        #expect(!Config(values: ["tab-numbering": ["true", "false"]]).numbersTabs)
    }

    // MARK: Padding

    @Test func paddingIsTwoPointsWithoutAConfig() {
        #expect(Config().paddingX == 2)
        #expect(Config().paddingY == 2)
    }

    @Test func paddingFromTheConfigReplacesTheDefaultOnItsAxisOnly() {
        let config = Config(values: ["window-padding-x": ["10"]])

        #expect(config.paddingX == 10)
        #expect(config.paddingY == 2)
    }

    @Test func paddingCanBeTurnedOff() {
        let config = Config(values: ["window-padding-x": ["0"], "window-padding-y": ["0"]])

        #expect(config.paddingX == 0)
        #expect(config.paddingY == 0)
    }
}
