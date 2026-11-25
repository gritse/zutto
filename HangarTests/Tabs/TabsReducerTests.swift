//
//  TabsReducerTests.swift
//  HangarTests
//

import Foundation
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

    @Test func addingTabStartsItsSession() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .addTab)

        #expect(effects == [.startSession(tabID(3))])
    }

    @Test func addedTabHasNoDirectorySoItStartsAtHome() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, action: .addTab)

        #expect(workspace.tabs[1].directory == nil)
    }

    // MARK: newTab

    @Test func newTabAsksWhereTheSelectedTabsShellIsAndAddsNothingYet() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, action: .newTab)

        #expect(workspace == before)
        #expect(effects == [.checkDirectoryForNewTab(tabID(2))])
    }

    @Test func newTabWithoutASelectedTabIsAddedAtOnceAtHome() {
        var workspace = makeWorkspace(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, action: .newTab)

        #expect(numbers(of: workspace) == [1])
        #expect(workspace.tabs[0].directory == nil)
        #expect(effects == [.startSession(tabID(1))])
    }

    @Test func newTabStartsInTheDirectoryThatWasFound() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .newTabDirectoryChecked("/Users/me/src"))

        #expect(numbers(of: workspace) == [1, 2, 3])
        #expect(workspace.tabs[2].directory == "/Users/me/src")
        #expect(workspace.selectedTab == tabID(3))
        #expect(effects == [.startSession(tabID(3))])
    }

    @Test func newTabStartsAtHomeWhenTheDirectoryIsNotKnown() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .newTabDirectoryChecked(nil))

        #expect(numbers(of: workspace) == [1, 2])
        #expect(workspace.tabs[1].directory == nil)
        #expect(effects == [.startSession(tabID(2))])
    }

    // MARK: addTab, numbering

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

    // MARK: requestCloseTab

    @Test func requestingToCloseTabChecksForARunningProcessFirst() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, action: .requestCloseTab(tabID(2)))

        #expect(workspace == before)
        #expect(effects == [.checkRunningProcess(tabID(2))])
    }

    @Test func requestingToCloseUnknownTabDoesNothing() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .requestCloseTab(tabID(99)))

        #expect(effects.isEmpty)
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
    }

    @Test func closingTabEndsItsSession() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .closeTab(tabID(2)))

        #expect(effects == [.endSession(tabID(2))])
    }

    @Test func closingUnknownTabChangesNothing() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, action: .closeTab(tabID(99)))

        #expect(workspace == before)
        #expect(effects.isEmpty)
    }

    // MARK: selectTab

    @Test func selectingTabUpdatesTheSelection() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .selectTab(tabID(3)))

        #expect(workspace.selectedTab == tabID(3))
        #expect(effects.isEmpty)
    }

    // MARK: Selecting with the keyboard

    @Test func goingToATabSelectsTheOneAtThatPosition() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 4)

        let effects = tabsReduce(workspace: &workspace, action: .goToTab(2))

        // The position counts along the strip from 1; it is not the tab's number.
        #expect(workspace.selectedTab == tabID(7))
        #expect(effects.isEmpty)
    }

    @Test(arguments: [0, 4, 8])
    func goingToAPositionWithoutATabChangesNothing(position: Int) {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 4)
        let before = workspace

        tabsReduce(workspace: &workspace, action: .goToTab(position))

        #expect(workspace == before)
    }

    @Test func selectingTheLastTabSelectsTheOneAtTheEnd() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, action: .selectLastTab)

        #expect(workspace.selectedTab == tabID(9))
    }

    @Test func selectingTheNextTabMovesOneToTheRight() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(7))
    }

    @Test func selectingTheNextTabAtTheEndWrapsToTheFirst() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 9)

        tabsReduce(workspace: &workspace, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(4))
    }

    @Test func selectingThePreviousTabMovesOneToTheLeft() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 9)

        tabsReduce(workspace: &workspace, action: .selectPreviousTab)

        #expect(workspace.selectedTab == tabID(7))
    }

    @Test func selectingThePreviousTabAtTheStartWrapsToTheLast() {
        var workspace = makeWorkspace(tabs: [4, 7, 9], selected: 4)

        tabsReduce(workspace: &workspace, action: .selectPreviousTab)

        #expect(workspace.selectedTab == tabID(9))
    }

    @Test func steppingWithOneTabKeepsItSelected() {
        var workspace = makeWorkspace(tabs: [4], selected: 4)

        tabsReduce(workspace: &workspace, action: .selectNextTab)

        #expect(workspace.selectedTab == tabID(4))
    }

    @Test(arguments: [TabsAction.selectNextTab, .selectPreviousTab, .selectLastTab, .goToTab(1)])
    func selectingInAWorkspaceWithoutTabsChangesNothing(action: TabsAction) {
        var workspace = makeWorkspace(tabs: [], selected: nil)
        let before = workspace

        tabsReduce(workspace: &workspace, action: action)

        #expect(workspace == before)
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

    @Test func movingSelectedTabKeepsItSelected() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .moveTabs([tabID(1)], before: nil))

        #expect(workspace.selectedTab == tabID(1))
        #expect(effects.isEmpty)
    }

    // MARK: titleChanged

    @Test func titleChangeSetsTheTitleOfThatTab() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .titleChanged(tabID(2), "vim"))

        #expect(workspace.tabs.map(\.title) == [nil, "vim"])
        #expect(effects.isEmpty)
    }

    @Test func titleChangeForUnknownTabChangesNothing() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, action: .titleChanged(tabID(99), "vim"))

        #expect(workspace == before)
    }

    // MARK: renameTab

    @Test func renamingTabSetsItsName() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .renameTab(tabID(2), "Deploy"))

        #expect(workspace.tabs.map(\.name) == [nil, "Deploy"])
        #expect(effects.isEmpty)
    }

    @Test func renamingTabTrimsSpaceAroundTheName() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(1), "  Deploy \n"))

        #expect(workspace.tabs[0].name == "Deploy")
    }

    @Test func renamingTabToNothingMakesItUnnamedAgain() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(1), "Deploy"))
        tabsReduce(workspace: &workspace, action: .renameTab(tabID(1), "   "))

        #expect(workspace.tabs[0].name == nil)
    }

    @Test func renamingUnknownTabChangesNothing() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(99), "Deploy"))

        #expect(workspace == before)
    }

    @Test func namedTabKeepsItsNameWhenTabsCloseAndMove() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 1)

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(3), "Deploy"))
        tabsReduce(workspace: &workspace, action: .closeTab(tabID(1)))
        tabsReduce(workspace: &workspace, action: .moveTabs([tabID(3)], before: tabID(2)))

        #expect(workspace.tabs.map(\.name) == ["Deploy", nil])
    }

    // MARK: label

    @Test func labelPrefersThePersonsNameOverTheTerminalsTitle() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)

        tabsReduce(workspace: &workspace, action: .titleChanged(tabID(1), "vim"))
        #expect(workspace.tabs[0].label == "vim")

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(1), "Deploy"))
        #expect(workspace.tabs[0].label == "Deploy")

        tabsReduce(workspace: &workspace, action: .titleChanged(tabID(1), "top"))
        #expect(workspace.tabs[0].label == "Deploy")

        tabsReduce(workspace: &workspace, action: .renameTab(tabID(1), ""))
        #expect(workspace.tabs[0].label == "top")
    }

    @Test func tabWithNeitherNameNorTitleHasNoLabel() {
        let workspace = makeWorkspace(tabs: [1], selected: 1)

        #expect(workspace.tabs[0].label == nil)
    }

    // MARK: focusTerminal

    @Test func focusingTheTerminalTargetsTheSelectedTab() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, action: .focusTerminal)

        #expect(workspace == before)
        #expect(effects == [.focusTerminal(tabID(2))])
    }

    // MARK: Directory and fallback label

    @Test func directoryFoundForATabIsRecorded() {
        var workspace = makeWorkspace(tabs: [1, 2], selected: 1)

        let effects = tabsReduce(workspace: &workspace, action: .directoryChanged(tabID(2), "/tmp"))

        #expect(workspace.tabs.map(\.directory) == [nil, "/tmp"])
        #expect(effects.isEmpty)
    }

    @Test func directoryFoundForAnUnknownTabChangesNothing() {
        var workspace = makeWorkspace(tabs: [1], selected: 1)
        let before = workspace

        tabsReduce(workspace: &workspace, action: .directoryChanged(tabID(9), "/tmp"))

        #expect(workspace == before)
    }

    @Test func numberedTabFallsBackToItsPosition() {
        let tab = WorkspaceTab(id: tabID(7), directory: "/tmp")

        #expect(tab.fallbackLabel(position: 2, isNumbered: true) == "2")
    }

    @Test func unnumberedTabFallsBackToItsDirectory() {
        let tab = WorkspaceTab(id: tabID(7), directory: "/private/tmp")

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "/private/tmp")
    }

    @Test func directoryUnderHomeIsShownWithATilde() {
        let tab = WorkspaceTab(id: tabID(7), directory: NSHomeDirectory() + "/src/hangar")

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "~/src/hangar")
    }

    @Test func unnumberedTabWithoutAKnownDirectoryShowsHome() {
        let tab = WorkspaceTab(id: tabID(7))

        #expect(tab.fallbackLabel(position: 2, isNumbered: false) == "~")
    }

    @Test func clearingTheScreenTargetsTheSelectedTabAndChangesNoState() {
        var workspace = makeWorkspace(tabs: [1, 2, 3], selected: 2)
        let before = workspace

        let effects = tabsReduce(workspace: &workspace, action: .clearScreen)

        #expect(workspace == before)
        #expect(effects == [.clearScreen(tabID(2))])
    }

    @Test func clearingTheScreenWithoutTabsDoesNothing() {
        var workspace = makeWorkspace(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, action: .clearScreen)

        #expect(effects.isEmpty)
    }

    @Test func focusingTheTerminalWithoutTabsDoesNothing() {
        var workspace = makeWorkspace(tabs: [], selected: nil)

        let effects = tabsReduce(workspace: &workspace, action: .focusTerminal)

        #expect(effects.isEmpty)
    }
}
