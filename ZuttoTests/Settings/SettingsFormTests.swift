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

    // MARK: What a new value changes

    @Test func valueThatIsShownChangesNothing() {
        let form = form(["font-size": ["13.0"], "tab-numbering": ["TRUE"], "window-title": ["Tab"], "window-width": ["80"]])

        #expect(form.edits(entering: 13, for: "font-size", in: 1...300).isEmpty)
        #expect(form.edits(turning: "tab-numbering", isOn: true, on: "true", off: "false").isEmpty)
        #expect(form.edits(choosing: "tab", for: "window-title").isEmpty)
        #expect(form.edits(givingWindowSize: false).isEmpty)
        #expect(form.edits(scrollingBy: ScrollMultiplier()).isEmpty)
    }

    @Test func boxWritesTheWordForWhatItIs() {
        #expect(form([:]).edits(turning: "window-save-state", isOn: false, on: "default", off: "never")
            == [.set(key: "window-save-state", value: "never")])
        #expect(form(["window-save-state": ["never"]]).edits(turning: "window-save-state", isOn: true, on: "default", off: "never")
            == [.set(key: "window-save-state", value: "default")])
    }

    /// A box that is on by a word Zutto writes no more stays as it is.
    @Test func boxThatIsOnByAnotherWordIsNotWrittenAnew() {
        #expect(form(["window-save-state": ["always"]]).edits(turning: "window-save-state", isOn: true, on: "default", off: "never").isEmpty)
    }

    @Test(arguments: [
        ("font-size", 12.5, 1...300, "12.5"), ("font-size", -3, 1...300, "1"), ("window-width", 80.4, 10...1000, "80"),
    ] as [(String, Double, ClosedRange<Double>, String)])
    func typedNumberIsKeptToWhatTheSettingTakes(key: String, typed: Double, range: ClosedRange<Double>, value: String) {
        #expect(form([:]).edits(entering: typed, for: key, in: range) == [.set(key: key, value: value)])
    }

    @Test func windowSizeIsGivenAndTakenOutAsOne() {
        #expect(form([:]).edits(givingWindowSize: true)
            == [.set(key: "window-width", value: "80"), .set(key: "window-height", value: "24")])
        #expect(form(["window-width": ["120"], "window-height": ["30"]]).edits(givingWindowSize: false)
            == [.reset(key: "window-width"), .reset(key: "window-height")])
    }

    @Test func sideOfTheWindowsSizeThatIsGivenStays() {
        #expect(form(["window-width": ["132"]]).edits(givingWindowSize: true) == [.set(key: "window-height", value: "24")])
        #expect(form(["window-width": ["132"], "window-height": ["tall"]]).edits(givingWindowSize: true) == [.set(key: "window-height", value: "24")])
    }

    /// The file may give more or less than the window would write.
    @Test(arguments: ["5", "1200"])
    func numberOutsideTheRangeStaysUntilAnotherIsTyped(value: String) throws {
        let form = form(["window-width": [value]])

        #expect(form.edits(entering: try #require(Double(value)), for: "window-width", in: 10...1000).isEmpty)
        #expect(form.edits(entering: 90, for: "window-width", in: 10...1000) == [.set(key: "window-width", value: "90")])
    }

    /// A field may still give what was typed when the box was cleared.
    @Test func sideIsNotWrittenWhileTheConfigGivesNoSize() {
        #expect(form([:]).edits(entering: 100, for: .columns).isEmpty)
        #expect(form(["window-width": ["80"]]).edits(entering: 100, for: .rows).isEmpty)
        #expect(form(["window-width": ["80"], "window-height": ["24"]]).edits(entering: 100, for: .columns)
            == [.set(key: "window-width", value: "100")])
    }

    @Test func speedThatWasNotTypedStaysAsItIs() {
        let form = form(["mouse-scroll-multiplier": ["precision:0.125,discrete:3"]])
        var speeds = form.scrollMultiplier

        speeds.discrete = 5

        #expect(form.edits(scrollingBy: speeds) == [.set(key: "mouse-scroll-multiplier", value: "precision:0.125,discrete:5")])
    }

    @Test func scrollSpeedIsKeptWithinItsRange() {
        #expect(form([:]).edits(scrollingBy: { var speeds = ScrollMultiplier(); speeds.discrete = -1; return speeds }())
            == [.set(key: "mouse-scroll-multiplier", value: "precision:1,discrete:0.01")])
    }
}
