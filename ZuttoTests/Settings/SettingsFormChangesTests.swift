//
//  SettingsFormChangesTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// Back at the value a setting has without the config, every control takes the lines out,
/// and none has something to take back.
struct SettingsFormChangesTests {
    private static let rows = SettingsPane.all.flatMap(\.groups).flatMap(\.rows)

    private func form(_ values: [String: [String]], own: [String: [String]]? = nil, drafts: [ConfigEdit] = []) -> SettingsForm {
        SettingsForm(config: Config(values: values, own: own), drafts: drafts)
    }

    private func isChanged(_ key: String, _ form: SettingsForm) throws -> Bool {
        form.isChanged(try #require(Self.rows.first { $0.keys.contains(key) }))
    }

    // MARK: The programs that come back

    @Test func listingProgramsWritesOneLine() {
        #expect(form([:]).edits(listing: ["lazygit", "btop"]) == [.set(key: "tab-restore-programs", value: "lazygit, btop")])
        #expect(form(["tab-restore-programs": ["lazygit"]]).edits(listing: ["lazygit", "btop"]) == [.set(key: "tab-restore-programs", value: "lazygit, btop")])
        #expect(form(["tab-restore-programs": ["lazygit, btop"]]).programs == ["lazygit", "btop"])

        // What is written is a change Zutto reads back as the list.
        let edit = ConfigEdit.set(key: "tab-restore-programs", value: "lazygit, btop")

        #expect(edit.isValid)
        #expect(form([:], drafts: [edit]).programs == ["lazygit", "btop"])
    }

    /// No programs is no line: the last name removed takes the line out.
    @Test func anEmptyListTakesTheLineOut() {
        #expect(form(["tab-restore-programs": ["lazygit"]]).edits(listing: []) == [.reset(key: "tab-restore-programs")])
    }

    @Test func theSameListWritesNothing() {
        #expect(form(["tab-restore-programs": ["lazygit,btop"]]).edits(listing: ["lazygit", "btop"]).isEmpty)
        #expect(form([:]).edits(listing: []).isEmpty)
    }

    /// The arrow that takes the line out is there with a line that lists something, or
    /// one Zutto cannot read, which the row warns of, and not without one.
    @Test func programsRowIsChangedOnlyWithALine() throws {
        #expect(try !isChanged("tab-restore-programs", form([:])))
        #expect(try !isChanged("tab-restore-programs", form(["tab-restore-programs": [""]])))
        #expect(try isChanged("tab-restore-programs", form(["tab-restore-programs": ["lazygit"]])))

        let unreadable = form(["tab-restore-programs": ["lazygit; /x"]])

        #expect(try isChanged("tab-restore-programs", unreadable))
        #expect(unreadable.programs.isEmpty)
        #expect(unreadable.unreadable(["tab-restore-programs"]) == "lazygit; /x")
    }

    // MARK: The arrow

    @Test func settingThatIsNotGivenIsNotChanged() {
        #expect(Self.rows.allSatisfy { !form([:]).isChanged($0) })
    }

    @Test(arguments: [
        ("window-save-state", ["default"]), ("window-save-state", ["Always"]), ("window-show-tab-bar", ["auto"]), ("font-size", ["20", "13.0"]),
        ("unfocused-split-opacity", ["0.70"]), ("mouse-scroll-multiplier", ["discrete:3"]), ("attention-sound", ["default"]),
        ("font-family", ["JetBrainsMono Nerd Font", "Menlo"]), ("font-family", [""]), ("theme", [""]), ("window-width", ["0"]), ("window-width", ["80"]),
    ])
    func lineThatSaysTheDefaultChangesNothing(key: String, values: [String]) throws {
        #expect(try !isChanged(key, form([key: values])))
    }

    @Test(arguments: [
        ("theme", "Nord"), ("window-save-state", "never"), ("window-show-tab-bar", "never"), ("font-size", "14"), ("unfocused-split-opacity", "0.5"),
        ("mouse-scroll-multiplier", "2"), ("attention-sound", "none"), ("attention-sound-failed", "Glass"), ("font-family", "Menlo"),
        ("background", "#102030"), ("palette", "3=#102030"),
        // What cannot be read counts for nothing, and can be taken out.
        ("font-size", "big"), ("window-show-tab-bar", "sometimes"), ("background", "blue"), ("palette", "3=blue"), ("window-height", "tall"),
    ])
    func otherValueAndOneThatCannotBeReadAreChanges(key: String, value: String) throws {
        #expect(try isChanged(key, form([key: [value]])))
    }

    @Test func sizeOfTheWindowIsAChangeOnceBothSidesAreGiven() throws {
        #expect(try isChanged("window-width", form(["window-width": ["80"], "window-height": ["24"]])))
    }

    @Test func themesValueIsWhatALineIsComparedWith() throws {
        let theme = ["font-size": ["16"], "background": ["#102030"], "palette": ["3=#111111"]]

        func form(_ own: [String: [String]]) -> SettingsForm {
            self.form(theme.merging(own) { $0 + $1 }, own: own)
        }

        #expect(try !isChanged("font-size", form(["font-size": ["16"]])))
        #expect(try isChanged("font-size", form(["font-size": ["13"]])))
        #expect(try !isChanged("background", form(["background": ["102030"]])))
        #expect(try !isChanged("palette", form(["palette": ["3=111111"]])))
        #expect(try isChanged("palette", form(["palette": ["3=111111", "4=#444444"]])))
        #expect(!form(["palette": ["3=111111", "4=#444444"]]).isPaletteColorChanged(3))
        #expect(form(["palette": ["3=111111", "4=#444444"]]).isPaletteColorChanged(4))
    }

    /// The system's background is white in the light appearance alone.
    @Test func colourThatLooksLikeTheSystemsInOneAppearanceIsAChange() throws {
        #expect(form([:]).colorHex("background", isDark: false) == "#ffffff")
        #expect(try isChanged("background", form(["background": ["#ffffff"]])))
        #expect(form([:]).edits(coloring: "background", with: ConfigColor.color("#ffffff"), isDark: true) == [.set(key: "background", value: "#ffffff")])
    }

    // MARK: Back at the default

    @Test func boxMenuAndNumberTakeTheLineOut() {
        #expect(form(["tab-numbering": ["true"]]).edits(turning: "tab-numbering", isOn: false, on: "true", off: "false") == [.reset(key: "tab-numbering")])
        #expect(form(["window-show-tab-bar": ["never"]]).edits(choosing: "auto", for: "window-show-tab-bar") == [.reset(key: "window-show-tab-bar")])
        #expect(form(["font-size": ["14"]]).edits(entering: 13, for: "font-size", in: 1...300) == [.reset(key: "font-size")])
    }

    @Test func themesValueTakesTheLineOutAndTheDefaultIsWritten() {
        let form = form(["font-size": ["16", "14"]], own: ["font-size": ["14"]])

        #expect(form.edits(entering: 16, for: "font-size", in: 1...300) == [.reset(key: "font-size")])
        #expect(form.edits(entering: 13, for: "font-size", in: 1...300) == [.set(key: "font-size", value: "13")])
    }

    @Test func sliderAndSpeedsTakeTheLineOut() {
        #expect(form(["unfocused-split-opacity": ["0.5"]]).edits(sharing: 0.7004, for: "unfocused-split-opacity", in: 0.15...1)
            == [.reset(key: "unfocused-split-opacity")])
        #expect(form(["mouse-scroll-multiplier": ["2"]]).edits(scrollingBy: ScrollMultiplier()) == [.reset(key: "mouse-scroll-multiplier")])
    }

    @Test func wellTakesTheLineOutAtTheThemesColour() {
        let form = form(
            ["background": ["#102030", "#000000"], "palette": ["3=#111111", "3=#222222"]],
            own: ["background": ["#000000"], "palette": ["3=#222222"]]
        )

        #expect(form.edits(coloring: "background", with: ConfigColor.color("#102030"), isDark: false) == [.reset(key: "background")])
        #expect(form.edits(coloringPaletteEntry: 3, with: ConfigColor.color("#111111"), isDark: false) == [.setPaletteColor(index: 3, color: nil)])
    }

    // MARK: A theme for each appearance

    private static let colors = ["background": ["#102030"], "palette": ["3=#111111"]]

    /// The colour the theme shown has may be another in the other theme.
    @Test func colourAsTheThemeShownHasItIsWrittenBesideTwoThemes() throws {
        let own = ["theme": ["light:Day,dark:Night"], "background": ["#000000"], "palette": ["3=#222222"]]
        let form = form(Self.colors.merging(own) { $0 + $1 }, own: own)

        #expect(form.edits(coloring: "background", with: ConfigColor.color("#102030"), isDark: false) == [.set(key: "background", value: "#102030")])
        #expect(form.edits(coloringPaletteEntry: 3, with: ConfigColor.color("#111111"), isDark: false) == [.setPaletteColor(index: 3, color: "#111111")])
    }

    @Test func lineOfAColourSaysSomethingBesideTwoThemesAlone() throws {
        for (theme, says) in [("light:Day,dark:Night", true), ("light:Day,dark:Day", false), ("Day", false)] {
            let own = ["theme": [theme], "background": ["#102030"], "palette": ["3=#111111"]]
            let form = form(Self.colors.merging(own) { $0 + $1 }, own: own)

            #expect(try isChanged("background", form) == says, "\(theme)")
            #expect(try isChanged("palette", form) == says, "\(theme)")
            #expect(form.isPaletteColorChanged(3) == says && !form.isPaletteColorChanged(4), "\(theme)")
            #expect((form.origin(of: "background") == nil) == says, "\(theme)")
        }
    }

    /// A well that was opened and closed again.
    @Test func colourThatIsShownChangesNothingBesideTwoThemesEither() throws {
        let own = ["theme": ["light:Day,dark:Night"]]
        let form = form(Self.colors.merging(own) { $0 + $1 }, own: own)

        #expect(form.edits(coloring: "background", with: ConfigColor.color("#102030"), isDark: false).isEmpty)
        #expect(try !isChanged("background", form) && form.origin(of: "background") == "From the theme")
    }

    // MARK: Step by step

    /// A stepper goes over the default and on.
    @Test func resetThatIsNotWrittenYetIsShown() {
        let reset = form(["font-size": ["16", "14"], "palette": ["3=#111111", "3=#222222", "4=#444444"]],
                         own: ["font-size": ["14"], "palette": ["3=#222222", "4=#444444"]],
                         drafts: [.reset(key: "font-size"), .setPaletteColor(index: 3, color: nil)])

        #expect(reset.number("font-size") == 16)
        #expect(!reset.isSet(["font-size"]))
        #expect(reset.paletteHex(3, isDark: false) == "#111111")
        #expect(reset.paletteHex(4, isDark: false) == "#444444")
    }

    @Test func laterStepOfTheSameSettingTakesTheEarlierOnesPlace() {
        #expect(ConfigEdit.reset(key: "font-size").isAboutTheSame(as: .set(key: "font-size", value: "14")))
        #expect(ConfigEdit.set(key: "font-size", value: "14").isAboutTheSame(as: .reset(key: "font-size")))
        #expect(!ConfigEdit.reset(key: "font-size").isAboutTheSame(as: .reset(key: "theme")))
    }
}
