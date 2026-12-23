//
//  GhosttyConfigFilterTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// How the lines of a Ghostty config become the lines of Zutto's.
struct GhosttyConfigFilterTests {
    private static let ghostty = """
        # This is the configuration file for Ghostty.
        font-family = "JetBrains Mono"
        font-family = Symbols Nerd Font

        font-size = 14
        font-size = big
        shell-integration-features = no-cursor
        cursor-style = block
        shell-integration = fish
        keybind = cmd+shift+n=new_workspace
        keybind = cmd+d=toggle_split_zoom
        palette = 0=#1d1f21
        palette = 200=#ffffff
        background = "#101010"
        foreground = black
        window-padding-x = 4,8
        macos-option-as-alt = left
        theme = "light:My Light,dark:My Dark"
           # An indented comment
        fontsize
        window-save-state = always
        font-size =
        """

    @Test func onlySettingsZuttoHasWithValuesItCanUseAreKeptInOrder() {
        let lines = GhosttyConfigFilter.filter(Self.ghostty.components(separatedBy: "\n")).lines

        #expect(lines == [
            "font-family = JetBrains Mono",
            "font-family = Symbols Nerd Font",
            "font-size = 14",
            "keybind = cmd+shift+n=new_workspace",
            "palette = 0=#1d1f21",
            "background = #101010",
            "macos-option-as-alt = left",
            "theme = light:My Light,dark:My Dark",
            "window-save-state = always",
            "font-size =",
        ])
    }

    @Test func summarySaysWhatWasLeftOutAndWhy() {
        let summary = GhosttyConfigFilter.filter(Self.ghostty.components(separatedBy: "\n")).summary

        #expect(summary == GhosttyImportSummary(
            copied: 10,
            unknownKeys: ["shell-integration-features", "cursor-style"],
            unusableValues: [
                "font-size = big",
                "shell-integration = fish",
                "keybind = cmd+d=toggle_split_zoom",
                "palette = 200=#ffffff",
                "foreground = black",
                "window-padding-x = 4,8",
            ],
            unreadableLines: ["fontsize"]
        ))
    }

    @Test func windowSizeInCellsIsKeptAndAnUnusableOneLeftOut() {
        let (lines, summary) = GhosttyConfigFilter.filter([
            "window-width = 100",
            "window-height = 30",
            "window-width = wide",
            "window-height = -4",
            "window-height = 12.5",
            "window-width = 0",
        ])

        #expect(lines == ["window-width = 100", "window-height = 30", "window-width = 0"])
        #expect(summary.unusableValues == ["window-width = wide", "window-height = -4", "window-height = 12.5"])
    }

    @Test func clipboardAccessIsKeptAndAnUnusableOneLeftOut() {
        let (lines, summary) = GhosttyConfigFilter.filter([
            "clipboard-read = allow",
            "clipboard-write = deny",
            "clipboard-read = maybe",
        ])

        #expect(lines == ["clipboard-read = allow", "clipboard-write = deny"])
        #expect(summary.unusableValues == ["clipboard-read = maybe"])
    }

    /// Whether tabs are named after the command that runs is kept as Ghostty has it,
    /// on or off. Ghostty's other values name the one shell whose way of loading it
    /// is to use, which Zutto has no use for: they are left out and said, and the
    /// setting is then on, as when nothing is said.
    @Test func shellIntegrationIsKeptOnOrOffAndANamedShellLeftOut() {
        let (lines, summary) = GhosttyConfigFilter.filter([
            "shell-integration = none",
            "shell-integration = detect",
            "shell-integration = zsh",
            "shell-integration = bash",
            "shell-integration = fish",
            "shell-integration-features = no-cursor,sudo",
        ])

        #expect(lines == ["shell-integration = none", "shell-integration = detect"])
        #expect(summary.unusableValues == ["shell-integration = zsh", "shell-integration = bash", "shell-integration = fish"])
        #expect(summary.unknownKeys == ["shell-integration-features"])
        #expect(Config(values: ["shell-integration": ["zsh"]]).integratesShells)
    }

    /// Ghostty's own wish about update checks is kept; its `download`, which installs
    /// by itself, and its `tip` channel are Ghostty's alone.
    @Test func updateSettingsAreKeptAndGhosttysOwnValuesLeftOut() {
        let (lines, summary) = GhosttyConfigFilter.filter([
            "auto-update = off",
            "auto-update-channel = stable",
            "auto-update = download",
            "auto-update-channel = tip",
        ])

        #expect(lines == ["auto-update = off", "auto-update-channel = stable"])
        #expect(summary.unusableValues == ["auto-update = download", "auto-update-channel = tip"])
    }

    @Test func valueThatNeedsItsQuotesKeepsThem() {
        let lines = GhosttyConfigFilter.filter([#"font-family = " Spaced ""#, #"theme = ""Quoted"""#]).lines

        #expect(lines == [#"font-family = " Spaced ""#, #"theme = ""Quoted"""#])
        #expect(lines.compactMap(ConfigLine.init).map(\.value) == [" Spaced ", "\"Quoted\""])
    }

    @Test func linesZuttoWritesReadBackAsTheSameSettings() {
        let lines = GhosttyConfigFilter.filter(Self.ghostty.components(separatedBy: "\n")).lines
        let again = GhosttyConfigFilter.filter(lines)

        #expect(again.lines == lines)
        #expect(again.summary == GhosttyImportSummary(copied: lines.count))
    }

    @Test func whatIsLeftOutIsNamedOnce() {
        let summary = GhosttyConfigFilter.filter(["a = 1", "a = 2", "font-size = big", "font-size = big", "x", "x"]).summary

        #expect(summary == GhosttyImportSummary(unknownKeys: ["a"], unusableValues: ["font-size = big"], unreadableLines: ["x"]))
    }

    @Test func summaryInWordsNamesTheFirstFewAndCountsTheRest() {
        let keys = (1...8).map { "key-\($0)" }
        let message = GhosttyImportSummary(copied: 1, unknownKeys: keys).message

        #expect(message.contains("key-5"))
        #expect(!message.contains("key-6"))
        #expect(message.contains("3 more"))
    }

    @Test func summaryInWordsNamesWhatWasLeftOut() {
        let message = GhosttyImportSummary.sample.message

        #expect(message.contains("7"))
        #expect(message.contains("shell-integration-features"))
        #expect(message.contains("font-size = big"))
        #expect(message.contains("fontsize"))
    }
}
