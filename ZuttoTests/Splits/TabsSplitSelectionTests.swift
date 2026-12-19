//
//  TabsSplitSelectionTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// What the tabs' reducer does with a split: the strip's entries are counted and
/// stepped through as one, a click on one focuses its pane focused last, the panes of
/// the focused one take the focus in turn, and closing goes by whole entries.
struct TabsSplitSelectionTests {
    /// Tabs 1, a split of 2 and 3, and 4, the focus in 1.
    private static func workspace() -> Workspace {
        Workspace.sample(tabs: [1, 2, 3, 4], selected: 1, splits: [[2, 3]])
    }

    private static func reduce(_ action: TabsAction, on workspace: inout Workspace) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?, keyboardIsThere: Bool) {
        tabsReduce(workspace: &workspace, config: Config(), host: .thisMac, action: action)
    }

    @Test func positionsCountEntries() {
        var workspace = Self.workspace()

        _ = Self.reduce(.goToTab(3), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 4))

        _ = Self.reduce(.goToTab(2), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 2))

        _ = Self.reduce(.goToTab(4), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 2))
    }

    /// Coming back to a split focuses the pane that was focused there last.
    @Test func nextAndPreviousStepThroughEntries() {
        var workspace = Self.workspace()

        workspace.selectedTab = tabID(1, 3)
        workspace.recentTabs.note(tabID(1, 3)) { _ in true }

        _ = Self.reduce(.selectNextTab, on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 4))

        _ = Self.reduce(.selectPreviousTab, on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))

        _ = Self.reduce(.selectLastTab, on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 4))
    }

    @Test func choosingASplitInTheStripFocusesItsActivePane() {
        var workspace = Self.workspace()

        workspace.recentTabs.note(tabID(1, 3)) { _ in true }
        workspace.recentTabs.note(tabID(1, 1)) { _ in true }

        _ = Self.reduce(.tab(tabID(1, 2), .select), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))
    }

    @Test func thePanesTakeTheFocusInTurnGoingRound() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3, splits: [[1, 2, 3]])

        _ = Self.reduce(.selectPane(.next), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 1))

        _ = Self.reduce(.selectPane(.previous), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))
    }

    @Test func aTerminalThatTookTheKeyboardFocusesItsPaneOnScreenOnly() {
        var workspace = Self.workspace()

        workspace.selectedTab = tabID(1, 2)

        _ = Self.reduce(.terminal(tabID(1, 3), .focused), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))

        _ = Self.reduce(.terminal(tabID(1, 4), .focused), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))
    }

    /// The strip's close button closes every pane, with one question; Close Other Tabs
    /// keeps the whole entry.
    @Test func closingGoesByEntries() {
        var workspace = Self.workspace()

        #expect(Self.reduce(.tab(tabID(1, 2), .closeEntryRequested), on: &workspace).closeRequest == .tabs([tabID(1, 2), tabID(1, 3)], keeping: nil))
        #expect(Self.reduce(.tab(tabID(1, 4), .closeEntryRequested), on: &workspace).closeRequest == .tab(tabID(1, 4)))
        #expect(Self.reduce(.tab(tabID(1, 3), .closeOthersRequested), on: &workspace).closeRequest == .tabs([tabID(1, 1), tabID(1, 4)], keeping: tabID(1, 2)))
        #expect(Self.reduce(.tab(tabID(1, 1), .closeToTheRightRequested), on: &workspace).closeRequest == .tabs([tabID(1, 2), tabID(1, 3), tabID(1, 4)], keeping: tabID(1, 1)))
    }

    /// Moving a split in the strip moves all of its tabs, asked of the agent.
    @Test func aSplitMovesWhole() {
        var workspace = Self.workspace()

        #expect(Self.reduce(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), on: &workspace).catalogChange == .move([tabID(1, 2), tabID(1, 3)], before: tabID(1, 1)))
    }

    @Test func aNewPaneIsAskedOfTheCatalogInTheFocusedPanesDirectory() {
        var workspace = Self.workspace()

        workspace.tabs[0].directory = "/Users/me/work"

        #expect(Self.reduce(.tab(tabID(1, 1), .split(.down)), on: &workspace).catalogChange == .newPane(beside: tabID(1, 1), direction: .down, directory: "/Users/me/work"))

        let config = Config(values: ["split-inherit-working-directory": ["false"]])
        let atHome = tabsReduce(workspace: &workspace, config: config, host: .thisMac, action: .tab(tabID(1, 1), .split(.right)))

        #expect(atHome.catalogChange == .newPane(beside: tabID(1, 1), direction: .right, directory: nil))
    }

    /// The strip's Rename… names the pane of the entry focused last.
    @Test func renamingAnEntryNamesItsActivePane() {
        var workspace = Self.workspace()

        workspace.recentTabs.note(tabID(1, 3)) { _ in true }
        workspace.recentTabs.note(tabID(1, 1)) { _ in true }

        #expect(Self.reduce(.tab(tabID(1, 2), .rename("tests")), on: &workspace).catalogChange == .rename(tabID(1, 3), to: "tests"))
    }

    /// Close Other Tabs on a split that is not focused keeps it, and focuses its
    /// active pane when the focused tab closes.
    @Test func closingAroundASplitKeepsItsActivePane() {
        var workspace = Self.workspace()

        workspace.recentTabs.note(tabID(1, 3)) { _ in true }
        workspace.recentTabs.note(tabID(1, 1)) { _ in true }

        #expect(Self.reduce(.tab(tabID(1, 2), .closeOthersRequested), on: &workspace).closeRequest == .tabs([tabID(1, 1), tabID(1, 4)], keeping: tabID(1, 3)))
    }

    @Test func aPaneOnScreenIsFocusedWhenAsked() {
        var workspace = Self.workspace()

        workspace.selectedTab = tabID(1, 2)

        _ = Self.reduce(.tab(tabID(1, 3), .focusRequested), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))

        _ = Self.reduce(.tab(tabID(1, 1), .focusRequested), on: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))
    }
}
