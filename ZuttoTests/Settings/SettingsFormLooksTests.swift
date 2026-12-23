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
        #expect(form(["background": ["blue"]]).origin(of: "background") == nil)
    }

    @Test func colourTheConfigGivesAsTheThemeDoesIsTheThemes() {
        let form = form(["background": ["#102030", "102030"]], own: ["background": ["102030"]])

        #expect(form.origin(of: "background") == "From the theme")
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

    /// A terminal takes the system's colours in the appearance that goes with its background,
    /// whatever the Mac's is.
    @Test func systemColourOnABackgroundTheConfigGivesIsTheOneThatIsReadThere() {
        let light = form(["background": ["#eff1f5"]])
        let dark = form(["background": ["#2e3440"]])

        #expect(light.colorHex("foreground", isDark: true) == form([:]).colorHex("foreground", isDark: false))
        #expect(dark.colorHex("foreground", isDark: false) == form([:]).colorHex("foreground", isDark: true))
        #expect(light.colorHex("foreground", isDark: true) != dark.colorHex("foreground", isDark: false))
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
        #expect(form.isPaletteColorChanged(3))
        #expect(form.paletteHex(4, isDark: true) == "#444444")
        #expect(form.isPaletteColorChanged(4))
        #expect(!form.isPaletteColorChanged(5))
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
        #expect(self.form([:]).warning(row, choices: SettingsChoices(themes: ["Day"])) == nil)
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

    @Test func noThemeTakesTheLineOut() {
        var neither = ThemeChoice("light:Day,dark:Night")

        #expect(form(["theme": ["Nord"]]).edits(choosing: ThemeChoice(nil), isDark: false) == [.reset(key: "theme")])

        neither.light = nil
        #expect(form(["theme": ["light:Day,dark:Night"]]).edits(choosing: neither, isDark: false) == [.set(key: "theme", value: "dark:Night")])

        neither.dark = nil
        #expect(form(["theme": ["dark:Night"]]).edits(choosing: neither, isDark: false) == [.reset(key: "theme")])
    }

    // MARK: Names

    @Test(arguments: [("sol", ["Solarized", "iTerm Solar"]), ("", ["Nord", "Solarized", "iTerm Solar"]), (" nord ", ["Nord"]), ("x", [])] as [(String, [String])])
    func namesAreFiltered(text: String, names: [String]) {
        #expect(SettingsChoices.names(["Nord", "Solarized", "iTerm Solar"], with: text) == names)
    }

    // MARK: Fonts

    @Test func firstFontOfTheListIsShownFromWhereItStarts() {
        #expect(form(["font-family": ["Old", "", "Menlo", "Monaco"]]).font == "Menlo")
        #expect(form([:]).font == nil)
        #expect(form(["font-family": ["Menlo", ""]]).font == nil)
        #expect(form(["font-family": ["jetbrainsmono nerd font", "Menlo"]]).font == nil)
    }

    @Test func chosenFontTakesTheFirstOnesPlaceAndLeavesTheOthers() {
        let form = form(["font-family": ["Menlo", "Monaco", "Courier"]])

        #expect(form.edits(choosing: "Menlo").isEmpty)
        #expect(form.edits(choosing: "Andale") == [.setFonts(["Andale", "Monaco", "Courier"])])
        #expect(form.edits(choosing: "Monaco") == [.setFonts(["Monaco", "Courier"])])
        #expect(form.edits(choosing: nil) == [.reset(key: "font-family")])
        #expect(self.form([:]).edits(choosing: "Menlo") == [.setFonts(["Menlo"])])
    }

    /// The config's list replaces a theme's as a whole.
    @Test func fontOfTheThemeIsShownAndKeptAwayByAnEmptyLine() {
        let form = form(["font-family": ["Menlo", "Monaco"]], own: [:])

        #expect(form.font == "Menlo")
        #expect(form.edits(choosing: "Courier") == [.setFonts(["Courier"])])
        #expect(form.edits(choosing: nil) == [.setFonts([""])])
    }

    @Test func fontTheMacDoesNotHaveIsSaid() {
        let row = SettingsRow(["font-family"], .font)
        let form = form(["font-family": ["Gone", "Menlo"]])

        #expect(form.font == "Gone")
        #expect(form.warning(row, choices: SettingsChoices(fonts: ["Menlo"])) != nil)
        #expect(form.warning(row, choices: SettingsChoices(fonts: ["gone"])) == nil)
        #expect(form.warning(row, choices: SettingsChoices()) == nil)
        #expect(self.form([:]).warning(row, choices: SettingsChoices(fonts: ["Menlo"])) == nil)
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
