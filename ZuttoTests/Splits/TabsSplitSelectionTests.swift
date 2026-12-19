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

    private static func reduce(_ action: TabsAction, on workspace: inout Workspace) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?) {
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

        #expect(Self.reduce(.tab(tabID(1, 2), .closeAllPanesRequested), on: &workspace).closeRequest == .tabs([tabID(1, 2), tabID(1, 3)], keeping: nil))
        #expect(Self.reduce(.tab(tabID(1, 4), .closeAllPanesRequested), on: &workspace).closeRequest == .tab(tabID(1, 4)))
        #expect(Self.reduce(.tab(tabID(1, 3), .closeOthersRequested), on: &workspace).closeRequest == .tabs([tabID(1, 1), tabID(1, 4)], keeping: tabID(1, 3)))
        #expect(Self.reduce(.tab(tabID(1, 1), .closeToTheRightRequested), on: &workspace).closeRequest == .tabs([tabID(1, 2), tabID(1, 3), tabID(1, 4)], keeping: tabID(1, 1)))
    }

    /// Moving a split in the strip moves all of its tabs, asked of the agent.
    @Test func aSplitMovesWhole() {
        var workspace = Self.workspace()

        #expect(Self.reduce(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), on: &workspace).catalogChange == .move([tabID(1, 2), tabID(1, 3)], before: tabID(1, 1)))
    }

    /// The panes follow a dragged divider, and the split is asked for once it ends.
    @Test func aDividerDraggedIsAskedForOnceTheDragEnds() {
        var workspace = Self.workspace()
        let split = workspace.splits[0]

        _ = Self.reduce(.resizeSplit(SplitResize(split: split.id, path: [], ratio: 0.31234)), on: &workspace)

        #expect(workspace.splitResize == SplitResize(split: split.id, path: [], ratio: 0.312))

        let ended = Self.reduce(.resizeSplitEnded, on: &workspace)

        #expect(workspace.splitResize == nil)
        #expect(ended.catalogChange == .arrange(split: split.id, layout: split.layout.settingRatio(0.312, at: [])))
    }

    @Test func aNewPaneIsAskedOfTheCatalogInTheFocusedPanesDirectory() {
        var workspace = Self.workspace()

        workspace.tabs[0].directory = "/Users/me/work"

        #expect(Self.reduce(.tab(tabID(1, 1), .split(.down)), on: &workspace).catalogChange == .newPane(beside: tabID(1, 1), direction: .down, directory: "/Users/me/work"))

        var noCatalog = Workspace.sample(tabs: [1], selected: 1)

        #expect(Self.reduce(.tab(tabID(1, 1), .split(.right)), on: &noCatalog).catalogChange == nil)
    }
}
