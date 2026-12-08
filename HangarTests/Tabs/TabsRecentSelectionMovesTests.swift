//
//  TabsRecentSelectionMovesTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Tabs that leave a workspace other than by closing one at a time: dragged to another
/// workspace, and closed together around a kept tab. The selection returns to the tab
/// selected before, as when one closes.
struct TabsRecentSelectionMovesTests {
    /// Workspace 1, shown, with tabs 1 to 4, where 4, 1 and 2 were selected in that
    /// order, and workspace 2 with one tab.
    private func makeState() -> WorkspacesState {
        var state = WorkspacesState(
            workspaces: [.sample(id: 1, tabs: [1, 2, 3, 4], selected: 3), .sample(id: 2, tabs: [1], selected: 1)],
            selection: 1,
            createdCount: 2
        )

        for number in [4, 1, 2] {
            select(tabID(number), in: &state)
        }

        return state
    }

    private func select(_ tab: WorkspaceTab.ID, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .tabs(.tab(tab, .select), in: tab.workspace))
    }

    private func close(_ target: CloseTarget, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: target, processNames: [])))
    }

    // MARK: Dragged to another workspace

    @Test func draggingTheSelectedTabAwaySelectsTheOneSelectedBefore() {
        var state = makeState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(2)])))

        #expect(state.workspaces[0].selectedTab == tabID(1))
    }

    @Test func draggingSeveralTabsAwaySelectsTheOneSelectedBeforeThatStays() {
        var state = makeState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1), tabID(2)])))

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(3), tabID(4)])
        #expect(state.workspaces[0].selectedTab == tabID(4))
    }

    /// Tab 1 goes to workspace 2 and comes back at the end, as tab 5: closing tab 2
    /// returns to it, not to tab 3, which takes tab 2's place.
    @Test func aTabDraggedAwayAndBackKeepsItsPlaceInTheHistory() {
        var state = makeState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1)])))
        workspacesReduce(state: &state, action: .workspace(1, .tabsDropped([tabID(2, 2)])))

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(2), tabID(3), tabID(4), tabID(5)])

        close(.tab(tabID(2)), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(5))
    }

    // MARK: Closing around a kept tab

    @Test func closingOtherTabsSelectsTheKeptTab() {
        var state = makeState()

        close(.tabs([tabID(1), tabID(2), tabID(4)], keeping: tabID(3)), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(3))
    }

    @Test func closingTabsToTheRightOfASelectedTabThatStaysKeepsTheSelection() {
        var state = makeState()

        close(.tabs([tabID(2), tabID(3), tabID(4)], keeping: tabID(1)), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(1))

        state = makeState()

        close(.tabs([tabID(4)], keeping: tabID(3)), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(2))
    }

    /// The history goes on after a close around a kept tab: tab 4 went with it.
    @Test func theHistoryGoesOnAfterAClosingAroundAKeptTab() {
        var state = makeState()

        close(.tabs([tabID(4)], keeping: tabID(3)), in: &state)
        close(.tab(tabID(2)), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(1))
    }
}
