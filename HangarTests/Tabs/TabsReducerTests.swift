//
//  TabsReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct TabsReducerTests {
    private func tabID(_ number: Int) -> WorkspaceTab.ID {
        WorkspaceTab.ID(workspace: 1, number: number)
    }

    /// Workspace 1 holding tabs with the given numbers, as if they had been created in that order.
    private func makeWorkspace(tabs numbers: [Int], selected: Int?) -> Workspace {
        Workspace(
            id: 1,
            title: "Workspace 1",
            tabs: numbers.map { WorkspaceTab(id: tabID($0)) },
            selectedTab: selected.map(tabID),
            createdTabCount: numbers.max() ?? 0
        )
    }

    private func numbers(of workspace: Workspace) -> [Int] {
        workspace.tabs.map(\.id.number)
    }

    // MARK: addTab

    @Test func addingTabAppendsItWithTheNextNumber() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, action: .addTab)

        #expect(numbers(of: workspace) == [1, 2, 3])
    }

    @Test func addingTabSelectsIt() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, action: .addTab)

        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func addingTabNeverReusesTheNumberOfAClosedOne() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        tabsReduce(workspace: &workspace, action: .closeTab(tabID(2)))
        tabsReduce(workspace: &workspace, action: .addTab)

        #expect(numbers(of: workspace) == [1, 3])
    }

    @Test func addingTabGivesItAnIdInsideItsWorkspace() {
        var workspace = Workspace(id: 7, title: "Workspace 7")

        tabsReduce(workspace: &workspace, action: .addTab)

        #expect(workspace.tabs.first?.id == WorkspaceTab.ID(workspace: 7, number: 1))
    }

    // MARK: closeTab

    @Test func closingSelectedTabSelectsTheOneThatTakesItsPlace() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 2)

        tabsReduce(workspace: &workspace, action: .closeTab(tabID(2)))

        #expect(numbers(of: workspace) == [1, 3])
        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func closingSelectedLastTabSelectsTheNewLast() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 3)

        tabsReduce(workspace: &workspace, action: .closeTab(tabID(3)))

        #expect(workspace.selectedTab == tabID(2))
    }

    @Test func closingUnselectedTabKeepsTheSelection() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 3)

        tabsReduce(workspace: &workspace, action: .closeTab(tabID(1)))

        #expect(workspace.selectedTab == tabID(3))
    }

    @Test func closingTheOnlyTabLeavesTheWorkspaceEmpty() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, action: .closeTab(tabID(1)))

        #expect(workspace.tabs.isEmpty)
        #expect(workspace.selectedTab == nil)
        #expect(workspace.selectedTabNumber == nil)
    }

    // MARK: selectTab

    @Test func selectingTabUpdatesTheSelection() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, action: .selectTab(tabID(3)))

        #expect(workspace.selectedTab == tabID(3))
        #expect(workspace.selectedTabNumber == 3)
    }

    // MARK: moveTabs

    @Test func movingTabBeforeAnotherPutsItInFront() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, action: .moveTabs([tabID(3)], before: tabID(1)))

        #expect(numbers(of: workspace) == [3, 1, 2])
    }

    @Test func movingTabWithoutTargetPutsItAtTheEnd() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, action: .moveTabs([tabID(1)], before: nil))

        #expect(numbers(of: workspace) == [2, 3, 1])
    }

    @Test func movingSelectedTabKeepsItSelectedAtItsNewPosition() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, action: .moveTabs([tabID(1)], before: nil))

        #expect(workspace.selectedTab == tabID(1))
        #expect(workspace.selectedTabNumber == 3)
    }
}
