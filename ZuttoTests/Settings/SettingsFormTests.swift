//
//  SettingsFormTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the settings window shows of a setting: the file's value, a theme's, the default,
/// and one that is being changed.
struct SettingsFormTests {
    private func form(_ values: [String: [String]], own: [String: [String]]? = nil, drafts: [ConfigEdit] = []) -> SettingsForm {
        SettingsForm(config: Config(values: values, own: own), drafts: drafts)
    }

    @Test func settingThatIsNotGivenShowsItsDefault() {
        let form = form([:])

        #expect(form.number("font-size") == 13)
        #expect(form.choice("window-show-tab-bar") == "auto")
        #expect(!form.isSet(["font-size"]))
        #expect(form.unreadable(["font-size"]) == nil)
    }

    @Test func lastValueOfTheFileIsShown() {
        let form = form(["font-size": ["11", "14"], "window-show-tab-bar": ["Never"]])

        #expect(form.number("font-size") == 14)
        #expect(form.choice("window-show-tab-bar") == "never")
        #expect(form.isSet(["font-size"]))
    }

    @Test func themesValueIsShownAndIsNotTheFiles() {
        let form = form(["font-size": ["16"]], own: [:])

        #expect(form.number("font-size") == 16)
        #expect(!form.isSet(["font-size"]))
    }

    @Test func valueThatCannotBeReadIsSaidAndTheDefaultShown() {
        let form = form(["font-size": ["14", "big"]])

        #expect(form.number("font-size") == 13)
        #expect(form.unreadable(["font-size"]) == "big")
        #expect(form.isSet(["font-size"]))
    }

    /// What does not count is no trouble: a line before the last, and a theme's.
    @Test func onlyTheFilesValueThatCountsIsSaidToBeUnreadable() {
        #expect(form(["font-size": ["big", "14"]]).unreadable(["font-size"]) == nil)
        #expect(form(["font-size": ["big"]], own: [:]).unreadable(["font-size"]) == nil)
        #expect(form(["font-size": [""]]).unreadable(["font-size"]) == nil)
    }

    @Test func eachLineOfASettingThatRepeatsCounts() {
        #expect(form(["palette": ["3=red", "4=#fff"]]).unreadable(["palette"]) == "3=red")
    }

    @Test func whatIsBeingChangedIsShownOverTheFile() {
        let form = form(["font-size": ["big"]], drafts: [.set(key: "font-size", value: "15")])

        #expect(form.number("font-size") == 15)
        #expect(form.unreadable(["font-size"]) == nil)
        #expect(form.isSet(["font-size"]))
        #expect(form.number("window-padding-x") == 10)
    }

    @Test func rowOfTwoSettingsIsSetByEither() {
        #expect(form(["window-height": ["40"]]).isSet(["window-width", "window-height"]))
    }

    @Test func typedNumberIsKeptToWhatTheSettingTakes() {
        #expect(SettingsForm.number(12.5, for: "font-size", in: 1...300) == 12.5)
        #expect(SettingsForm.number(-3, for: "font-size", in: 1...300) == 1)
        #expect(SettingsForm.number(80.4, for: "window-width", in: 10...1000) == 80)
    }
}
