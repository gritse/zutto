//
//  SplitSettingsTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// The settings of splits, Ghostty's, and their import from Ghostty's config.
struct SplitSettingsTests {
    @Test func theDimmingIsGhosttysWithinItsBounds() {
        #expect(Config().unfocusedSplitOpacity == 0.7)
        #expect(Config(values: ["unfocused-split-opacity": ["0.01"]]).unfocusedSplitOpacity == 0.15)
        #expect(Config(values: ["unfocused-split-opacity": ["3"]]).unfocusedSplitOpacity == 1)
        #expect(Config().splitsInheritDirectory)
        #expect(!Config(values: ["split-inherit-working-directory": ["false"]]).splitsInheritDirectory)
        #expect(Config(values: ["unfocused-split-fill": ["#ff0000"]]).unfocusedSplitFill.redComponent == 1)
    }

    @Test func ghosttysSplitSettingsAndKeysAreImported() {
        let lines = GhosttyConfigFilter.filter([
            "unfocused-split-opacity = 0.5",
            "unfocused-split-fill = #202020",
            "split-divider-color = #303030",
            "split-inherit-working-directory = false",
            "focus-follows-mouse = true",
            "keybind = cmd+shift+left=new_split:left",
            "keybind = cmd+alt+right=goto_split:next",
            "keybind = cmd+alt+up=goto_split:up",
            "keybind = cmd+shift+enter=toggle_split_zoom",
        ]).lines

        #expect(lines == [
            "unfocused-split-opacity = 0.5",
            "unfocused-split-fill = #202020",
            "split-divider-color = #303030",
            "split-inherit-working-directory = false",
            "focus-follows-mouse = true",
            "keybind = cmd+shift+left=new_split:left",
            "keybind = cmd+alt+right=goto_split:next",
            "keybind = cmd+alt+up=goto_split:up",
        ])
    }
}
