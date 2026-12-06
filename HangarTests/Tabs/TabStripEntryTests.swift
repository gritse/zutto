//
//  TabStripEntryTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// A workspace's tabs as its tab strip shows them.
struct TabStripEntryTests {
    @Test func entriesAreTheTabsInTheirOrder() {
        let workspace = Workspace.sample(tabs: [3, 1, 2], selected: 1)

        #expect(workspace.tabStripEntries().map(\.id) == [tabID(3), tabID(1), tabID(2)])
        #expect(Workspace.sample().tabStripEntries().isEmpty)
    }

    @Test func tabIsCalledByItsNameElseItsTitleElseItsPosition() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[0].title = "vim"
        workspace.tabs[1].title = "vim"

        let entries = workspace.tabStripEntries()

        #expect(entries.map(\.label) == ["Deploy", "vim", "3"])
        #expect(entries.map(\.isFallbackLabel) == [false, false, true])
    }

    @Test func tabThatIsNotNumberedIsCalledByItsDirectory() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].directory = "/tmp/notes"

        let entry = workspace.tabStripEntries(isNumbered: false)[0]

        #expect(entry.label == "/tmp/notes")
        #expect(entry.isFallbackLabel)
    }

    @Test func renameFieldStartsWithTheNameAndShowsWhatTheTabIsCalledWithoutOne() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        workspace.tabs[0].name = "Deploy"
        workspace.tabs[0].title = "vim"
        workspace.tabs[1].title = "htop"

        let entries = workspace.tabStripEntries()

        #expect(entries.map(\.name) == ["Deploy", "", ""])
        #expect(entries.map(\.renamePlaceholder) == ["vim", "htop", "3"])
    }

    @Test func onlyTheSelectedTabIsSelected() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 2)

        #expect(workspace.tabStripEntries().map(\.isSelected) == [false, true, false])
    }

    @Test func dividerSeparatesTwoNeighboursNeitherOfWhichIsSelected() {
        let workspace = Workspace.sample(tabs: [1, 2, 3, 4, 5], selected: 2)

        // Not beside the selected tab, and not after the last one.
        #expect(workspace.tabStripEntries().map(\.showsDivider) == [false, false, true, true, false])
    }

    @Test func tabsShowTheKeysThatSelectThem() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        #expect(workspace.tabStripEntries().map(\.shortcutHint) == ["⌘1", "⌘2", "⌘3"])
    }

    @Test func lastTabPastTheNumberedKeysShowsTheKeysOfLastTab() {
        let workspace = Workspace.sample(tabs: Array(1...10), selected: 1)
        let hints = workspace.tabStripEntries().map(\.shortcutHint)

        #expect(hints[7] == "⌘8")
        #expect(hints[8] == nil)
        #expect(hints[9] == "⌘9")
    }

    @Test func otherTabsCanBeClosedWhenThereAreAny() {
        #expect(Workspace.sample(tabs: [1, 2], selected: 1).tabStripEntries().map(\.canCloseOthers) == [true, true])
        #expect(Workspace.sample(tabs: [1], selected: 1).tabStripEntries().map(\.canCloseOthers) == [false])
    }

    @Test func tabsToTheRightCanBeClosedFromEveryTabButTheLast() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        #expect(workspace.tabStripEntries().map(\.canCloseToTheRight) == [true, true, false])
    }

    @Test func whatTheStripSaysMatchesWhatTheWorkspaceAnswersForEachTab() {
        let workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3)

        for entry in workspace.tabStripEntries() {
            #expect(entry.canCloseOthers == workspace.canCloseTabs(otherThan: entry.id))
            #expect(entry.canCloseToTheRight == workspace.canCloseTabs(after: entry.id))
        }
    }

    // MARK: The window's tab strip

    @Test func windowHasNoTabStripWhileTheSettingsHideIt() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1], selected: 1)], selection: 1)

        // With one tab, and the setting left at "auto".
        #expect(state.tabStrip == nil)

        state.config = Config(values: ["window-show-tab-bar": ["always"]])

        #expect(state.tabStrip?.map(\.id) == [tabID(1)])
    }

    @Test func windowsTabStripFollowsTheSettingsForNumbersAndKeys() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1, 2], selected: 1)], selection: 1)

        state.config = Config(values: ["keybind": ["cmd+1=unbind"]])

        // Not numbered unless the settings say so: the tabs are called by their directory.
        #expect(state.tabStrip?.map(\.shortcutHint) == [nil, "⌘2"])
        #expect(state.tabStrip == state.workspaces[0].tabStripEntries(isNumbered: false, keybindings: state.config.keybindings))
    }
}
