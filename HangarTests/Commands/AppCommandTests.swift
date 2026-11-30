//
//  AppCommandTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The commands by their names in the config, and what each one sends to the store.
struct AppCommandTests {
    @Test(arguments: [
        ("new_tab", AppCommand.newTab),
        ("new_workspace", .newWorkspace),
        ("close_tab", .closeTab),
        ("close_tab:this", .closeTab),
        ("close_tab:other", .closeOtherTabs),
        ("close_tab:right", .closeTabsToTheRight),
        ("close_workspace", .closeWorkspace),
        ("close_window", .closeWindow),
        ("toggle_sidebar", .toggleSidebar),
        ("clear_screen", .clearScreen),
        ("next_tab", .nextTab),
        ("previous_tab", .previousTab),
        ("goto_tab:1", .goToTab(1)),
        ("goto_tab:8", .goToTab(8)),
        ("last_tab", .lastTab),
        ("next_workspace", .nextWorkspace),
        ("previous_workspace", .previousWorkspace),
        ("reload_config", .reloadConfig),
        ("import_claude_sessions", .importClaudeSessions),
        ("start_search", .startSearch),
        ("end_search", .endSearch),
        ("search_selection", .searchSelection),
        ("navigate_search:next", .navigateSearch(.next)),
        ("navigate_search:previous", .navigateSearch(.previous)),
    ])
    func commandIsReadByItsConfigName(name: String, command: AppCommand) {
        #expect(AppCommand(configName: name) == command)
    }

    @Test(arguments: ["", "newtab", "goto_tab", "goto_tab:", "goto_tab:0", "goto_tab:9", "goto_tab:two", "quit", "close_tab:", "close_tab:left", "close_tab:all", "navigate_search", "navigate_search:latest", "search"])
    func unknownNameIsNoCommand(name: String) {
        #expect(AppCommand(configName: name) == nil)
    }

    @Test(arguments: [
        (AppCommand.newTab, WorkspacesAction.newTab),
        (.newWorkspace, .addWorkspace),
        (.closeTab, .requestCloseFrontmost),
        (.closeOtherTabs, .requestCloseTabsOtherThanSelected),
        (.closeTabsToTheRight, .requestCloseTabsAfterSelected),
        (.closeWorkspace, .requestCloseSelectedWorkspace),
        (.closeWindow, .requestCloseWindow),
        (.toggleSidebar, .toggleSidebar),
        (.clearScreen, .tabsOfSelectedWorkspace(.clearScreen)),
        (.nextTab, .tabsOfSelectedWorkspace(.selectNextTab)),
        (.previousTab, .tabsOfSelectedWorkspace(.selectPreviousTab)),
        (.goToTab(3), .tabsOfSelectedWorkspace(.goToTab(3))),
        (.lastTab, .tabsOfSelectedWorkspace(.selectLastTab)),
        (.nextWorkspace, .selectNextWorkspace),
        (.previousWorkspace, .selectPreviousWorkspace),
        (.reloadConfig, .reloadConfig),
        (.importClaudeSessions, .claudeImport(.requested)),
        (.startSearch, .tabsOfSelectedWorkspace(.searchInSelectedTab(.start))),
        (.endSearch, .tabsOfSelectedWorkspace(.searchInSelectedTab(.end))),
        (.searchSelection, .tabsOfSelectedWorkspace(.searchInSelectedTab(.useSelection))),
        (.navigateSearch(.next), .tabsOfSelectedWorkspace(.searchInSelectedTab(.navigate(.next)))),
        (.navigateSearch(.previous), .tabsOfSelectedWorkspace(.searchInSelectedTab(.navigate(.previous)))),
    ])
    func commandSendsItsAction(command: AppCommand, action: WorkspacesAction) {
        #expect(command.action == action)
    }

    // MARK: Enabled or greyed out

    /// A state with one selected workspace holding this many tabs, the first one selected.
    private func makeState(tabs count: Int) -> WorkspacesState {
        let workspace = Workspace.sample(tabs: Array(1..<count + 1), selected: count > 0 ? 1 : nil)

        return WorkspacesState(workspaces: [workspace], selection: 1)
    }

    @Test(arguments: [AppCommand.newTab, .newWorkspace, .closeTab, .closeWindow, .toggleSidebar, .reloadConfig])
    func commandThatAlwaysDoesSomethingIsAlwaysEnabled(command: AppCommand) {
        #expect(command.isEnabled(in: WorkspacesState()))
        #expect(command.isEnabled(in: makeState(tabs: 3)))
    }

    @Test func closeWorkspaceNeedsASelectedWorkspace() {
        var unselected = makeState(tabs: 1)

        unselected.selection = nil

        #expect(AppCommand.closeWorkspace.isEnabled(in: makeState(tabs: 0)))
        #expect(!AppCommand.closeWorkspace.isEnabled(in: unselected))
        #expect(!AppCommand.closeWorkspace.isEnabled(in: WorkspacesState()))
    }

    @Test func clearScreenNeedsASelectedTab() {
        #expect(AppCommand.clearScreen.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.clearScreen.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.nextTab, .previousTab])
    func steppingThroughTabsNeedsTwoTabs(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(tabs: 2)))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func goingToATabNeedsATabAtThatPosition() {
        #expect(AppCommand.goToTab(3).isEnabled(in: makeState(tabs: 3)))
        #expect(!AppCommand.goToTab(3).isEnabled(in: makeState(tabs: 2)))
        #expect(AppCommand.goToTab(1).isEnabled(in: makeState(tabs: 1)))
    }

    @Test func closingOtherTabsNeedsAnotherTab() {
        #expect(AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 2)))
        #expect(!AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func closingTabsToTheRightNeedsATabAfterTheSelectedOne() {
        var lastSelected = makeState(tabs: 3)

        lastSelected.workspaces[0].selectedTab = tabID(3)

        #expect(AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 3)))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: lastSelected))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.startSearch, .searchSelection])
    func startingASearchNeedsASelectedTab(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func hidingTheFindBarNeedsOneThatIsOpen() {
        var searching = makeState(tabs: 1)

        searching.workspaces[0].tabs[0].search = TabSearch()

        #expect(AppCommand.endSearch.isEnabled(in: searching))
        #expect(!AppCommand.endSearch.isEnabled(in: makeState(tabs: 1)))
    }

    @Test(arguments: [AppCommand.navigateSearch(.next), .navigateSearch(.previous)])
    func goingThroughMatchesNeedsASearchText(command: AppCommand) {
        var searching = makeState(tabs: 1)

        searching.workspaces[0].tabs[0].search = TabSearch(text: "error")

        var empty = makeState(tabs: 1)

        empty.workspaces[0].tabs[0].search = TabSearch()

        #expect(command.isEnabled(in: searching))
        #expect(!command.isEnabled(in: empty))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
    }

    @Test func importingClaudeSessionsIsOfferedUnlessTheSheetIsOpen() {
        var importing = makeState(tabs: 1)

        importing.claudeImport = ClaudeImport()

        #expect(AppCommand.importClaudeSessions.isEnabled(in: WorkspacesState()))
        #expect(!AppCommand.importClaudeSessions.isEnabled(in: importing))

        // While the first launch still asks whether there is anything to offer, there is no sheet.
        importing.claudeImport = ClaudeImport(phase: .probing)

        #expect(AppCommand.importClaudeSessions.isEnabled(in: importing))
        #expect(Keybindings()[.importClaudeSessions] == nil)
    }

    @Test func lastTabNeedsATab() {
        #expect(AppCommand.lastTab.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.lastTab.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.nextWorkspace, .previousWorkspace])
    func steppingThroughWorkspacesNeedsTwoWorkspaces(command: AppCommand) {
        var two = makeState(tabs: 1)

        two.workspaces.append(.sample(id: 2))

        #expect(command.isEnabled(in: two))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: WorkspacesState()))
    }

    @Test func tabCommandsFollowTheSelectedWorkspaceOnly() {
        var state = makeState(tabs: 3)

        // A second, selected workspace without tabs.
        state.workspaces.append(.sample(id: 2))
        state.selection = 2

        #expect(!AppCommand.nextTab.isEnabled(in: state))
        #expect(!AppCommand.goToTab(1).isEnabled(in: state))
        #expect(!AppCommand.clearScreen.isEnabled(in: state))
    }
}
