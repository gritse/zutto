//
//  SettingsFormLooksTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// What the settings window shows of the theme, the fonts, the colours and the sounds,
/// and what a new one changes.
struct SettingsFormLooksTests {
    private func form(_ values: [String: [String]], own: [String: [String]]? = nil, drafts: [ConfigEdit] = []) -> SettingsForm {
        SettingsForm(config: Config(values: values, own: own), drafts: drafts)
    }

    // MARK: Colours

    @Test func colourOfTheThemeIsShownAndSaidToBeSo() {
        let form = form(["background": ["#102030"]], own: [:])

        #expect(form.colorHex("background", isDark: false) == "#102030")
        #expect(form.origin(of: "background") == "From the theme")
        #expect(form.edits(coloring: "background", with: ConfigColor.color("#102030"), isDark: false).isEmpty)
    }

    @Test func colourOfTheConfigNeedsNoWord() {
        #expect(form(["background": ["#102030"]]).origin(of: "background") == nil)
    }

    /// A system colour is another one in each appearance.
    @Test func colourNothingGivesIsWhatATerminalIsDrawnWith() {
        let form = form([:])

        #expect(form.origin(of: "background") == "Default")
        #expect(form.colorHex("background", isDark: false) == "#ffffff")
        #expect(form.colorHex("background", isDark: true) != "#ffffff")
        #expect(form.colorHex("cursor-color", isDark: true) == form.colorHex("foreground", isDark: true))
        #expect(form.colorHex("cursor-text", isDark: true) == form.colorHex("background", isDark: true))
    }

    @Test(arguments: ["#000000", "#0a0b0c", "#ffffff", "#7f8081"])
    func colourIsWrittenAsItIsRead(hex: String) {
        #expect(ConfigColor.hex(ConfigColor.color(hex)) == hex)
        #expect(ConfigColor.hexDigits(hex) != nil)
    }

    @Test func colourOutsideOfSRGBIsBroughtIntoIt() {
        #expect(ConfigColor.hex(NSColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1).cgColor) == "#ff0000")
    }

    @Test func paletteShowsTheEntryThatCountsAndWhetherTheConfigGivesIt() {
        let form = form(["palette": ["3=#111111", "3=#222222"]], own: ["palette": ["3=#222222"]], drafts: [.setPaletteColor(index: 4, color: "#444444")])

        #expect(form.paletteHex(3, isDark: true) == "#222222")
        #expect(form.isPaletteColorSet(3))
        #expect(form.paletteHex(4, isDark: true) == "#444444")
        #expect(form.isPaletteColorSet(4))
        #expect(!form.isPaletteColorSet(5))
        #expect(form.edits(coloringPaletteEntry: 5, with: ConfigColor.color("#555555"), isDark: true) == [.setPaletteColor(index: 5, color: "#555555")])
    }

    // MARK: Themes

    @Test func themeThatIsNotThereIsSaid() {
        let row = SettingsRow(["theme"], .theme)
        let form = form(["theme": ["light:day,dark:Gone"]])

        #expect(form.warning(row, choices: SettingsChoices(themes: ["Day"])) != nil)
        #expect(form.warning(row, choices: SettingsChoices(themes: ["Day", "gone"])) == nil)
        #expect(form.warning(row, choices: SettingsChoices()) == nil)
        #expect(self.form(["theme": ["mine/Night"]]).warning(row, choices: SettingsChoices(themes: ["Day"])) == nil)
    }

    /// A comma would end the name in the setting.
    @Test func themeWithACommaIsNotChosenForOneAppearance() {
        var choice = ThemeChoice("My, Theme")

        #expect(!choice.canFollowAppearance)

        choice.followsAppearance = true

        #expect(form(["theme": ["My, Theme"]]).edits(choosing: choice, isDark: false).isEmpty)
        #expect(ThemeChoice("Nord").canFollowAppearance)
        #expect(!ThemeChoice(nil).canFollowAppearance)
    }

    @Test func themeThatIsShownChangesNothing() {
        #expect(form(["theme": ["light:Day, dark:Night"]]).edits(choosing: ThemeChoice("light:Day,dark:Night"), isDark: false).isEmpty)
    }

    @Test(arguments: [("sol", ["Solarized", "iTerm Solar"]), ("", ["Nord", "Solarized", "iTerm Solar"]), (" nord ", ["Nord"]), ("x", [])] as [(String, [String])])
    func namesAreFiltered(text: String, names: [String]) {
        #expect(SettingsChoices.names(["Nord", "Solarized", "iTerm Solar"], with: text) == names)
    }

    // MARK: Fonts

    @Test func fontsAreShownOnceEachFromWhereTheListStarts() {
        let form = form(["font-family": ["Old", "", "Menlo", "Monaco", "Menlo"]])

        #expect(form.fonts == ["Menlo", "Monaco"])
        #expect(form.edits(listing: ["Menlo", "Monaco"]).isEmpty)
        #expect(form.edits(listing: []) == [.setFonts([])])
    }

    @Test func fontsOfTheThemeAreKeptAwayByAnEmptyLine() {
        #expect(form(["font-family": ["Menlo"]], own: [:]).edits(listing: []) == [.setFonts([""])])
    }

    @Test func fontIsAddedOnceAndMovedWithinTheList() {
        let list = FontList(fonts: ["Menlo", "Monaco", "Courier"], installed: ["menlo", "Monaco"])

        #expect(list.adding("Monaco") == list.fonts)
        #expect(list.adding("Andale") == ["Menlo", "Monaco", "Courier", "Andale"])
        #expect(list.removing("Monaco") == ["Menlo", "Courier"])
        #expect(list.moving("Monaco", by: -1) == ["Monaco", "Menlo", "Courier"])
        #expect(list.moving("Monaco", by: 1) == ["Menlo", "Courier", "Monaco"])
        #expect(list.moving("Menlo", by: -1) == nil)
        #expect(list.moving("Courier", by: 1) == nil)
        #expect(list.moving(nil, by: 1) == nil)
        #expect(!list.isMissing("Menlo") && list.isMissing("Courier"))
        #expect(!FontList(fonts: ["Menlo"], installed: []).isMissing("Menlo"))
    }

    // MARK: Shares

    @Test func shareIsShownAsItIsUsedAndWrittenInPercents() {
        let form = form(["unfocused-split-opacity": ["2"]])

        #expect(form.share("unfocused-split-opacity", in: 0.15...1) == 1)
        #expect(form.edits(sharing: 1, for: "unfocused-split-opacity", in: 0.15...1).isEmpty)
        #expect(form.edits(sharing: 0.3333, for: "unfocused-split-opacity", in: 0.15...1) == [.set(key: "unfocused-split-opacity", value: "0.33")])
    }

    // MARK: Sounds

    @Test func wordsForSoundsAreReadInAnyLetterCase() {
        let form = form(["attention-sound": ["Default"], "attention-sound-failed": ["NONE"], "attention-sound-finished": ["Default"]])

        #expect(form.sound(for: nil) == nil)
        #expect(form.sound(for: .failed) == "none")
        #expect(form.sound(for: .finished) == "default")
        #expect(form.sound(for: .needsInput) == nil)
    }

    @Test func soundIsWrittenForItsReasonAndTakenOut() {
        let form = form(["attention-sound-failed": ["Glass"]])

        #expect(form.edits(sounding: "Glass", for: .failed).isEmpty)
        #expect(form.edits(sounding: nil, for: .failed) == [.reset(key: "attention-sound-failed")])
        #expect(form.edits(sounding: "none", for: nil) == [.set(key: "attention-sound", value: "none")])
    }

    /// What is heard goes by the word that was chosen, not by what the config says yet.
    @Test func chosenWordSaysWhatIsHeard() {
        let form = form(["attention-sound": ["Funk"], "attention-sound-needs-input": ["Hero"]])

        #expect(form.sound(chosen: "Glass", for: nil) == .named("Glass"))
        #expect(form.sound(chosen: "Glass", for: .failed) == .named("Glass"))
        #expect(form.sound(chosen: nil, for: .needsInput) == .named("Funk"))
        #expect(form.sound(chosen: nil, for: nil) == Attention.needsInput.defaultSound)
        #expect(form.sound(chosen: "default", for: .failed) == Attention.failed.defaultSound)
        #expect(form.sound(chosen: "none", for: .failed) == nil)
    }

    @Test func soundTheMacDoesNotHaveIsSaid() {
        let row = SettingsRow(["attention-sound-failed"], .sound(.failed))
        let choices = SettingsChoices(sounds: ["Glass"])

        #expect(form(["attention-sound-failed": ["Gone"]]).warning(row, choices: choices) != nil)

        for word in ["glass", "none", "default", "~/bell.wav"] {
            #expect(form(["attention-sound-failed": [word]]).warning(row, choices: choices) == nil, "\(word)")
        }
    }
}
