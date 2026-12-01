//
//  AppCommandTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The commands by their names in the config, what each one sends to the store, and when it does something.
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

    // MARK: What a command sends

    /// Two workspaces. The second is selected and has three tabs, the second of them
    /// selected, with a find bar that holds a search text: every command does something.
    private func makeWindow() -> WorkspacesState {
        var workspace = Workspace.sample(id: 2, tabs: [1, 2, 3], selected: 2)

        workspace.tabs[1].search = TabSearch(text: "error")

        return WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1), workspace], selection: 2)
    }

    @Test(arguments: [
        (AppCommand.newTab, WorkspacesAction.tabs(.newTab, in: 2)),
        (.newWorkspace, .addWorkspace),
        (.closeTab, .tabs(.tab(tabID(2, 2), .closeRequested), in: 2)),
        (.closeOtherTabs, .tabs(.tab(tabID(2, 2), .closeOthersRequested), in: 2)),
        (.closeTabsToTheRight, .tabs(.tab(tabID(2, 2), .closeToTheRightRequested), in: 2)),
        (.closeWorkspace, .workspace(2, .closeRequested)),
        (.closeWindow, .closing(.windowCloseRequested)),
        (.toggleSidebar, .toggleSidebar),
        (.clearScreen, .tabs(.clearScreen, in: 2)),
        (.nextTab, .tabs(.selectNextTab, in: 2)),
        (.previousTab, .tabs(.selectPreviousTab, in: 2)),
        (.goToTab(3), .tabs(.goToTab(3), in: 2)),
        (.lastTab, .tabs(.selectLastTab, in: 2)),
        (.nextWorkspace, .selectNextWorkspace),
        (.previousWorkspace, .selectPreviousWorkspace),
        (.reloadConfig, .config(.reloadRequested)),
        (.importClaudeSessions, .claudeImport(.requested)),
        (.startSearch, .tabs(.search(.start, in: tabID(2, 2)), in: 2)),
        (.endSearch, .tabs(.search(.end, in: tabID(2, 2)), in: 2)),
        (.searchSelection, .tabs(.search(.useSelection, in: tabID(2, 2)), in: 2)),
        (.navigateSearch(.next), .tabs(.search(.navigate(.next), in: tabID(2, 2)), in: 2)),
        (.navigateSearch(.previous), .tabs(.search(.navigate(.previous), in: tabID(2, 2)), in: 2)),
    ])
    func commandSendsItsActionForTheSelectedWorkspaceAndTab(command: AppCommand, action: WorkspacesAction) {
        #expect(command.action(in: makeWindow()) == action)
    }

    @Test func newTabWithoutASelectedWorkspaceAddsAWorkspace() {
        var window = makeWindow()

        window.selection = nil

        #expect(AppCommand.newTab.action(in: window) == .addWorkspace)
    }

    @Test func closeTabInAWorkspaceWithoutTabsAsksToCloseThatWorkspace() {
        var window = makeWindow()

        window.workspaces[1] = .sample(id: 2)

        #expect(AppCommand.closeTab.action(in: window) == .workspace(2, .closeRequested))
    }

    @Test func closeTabInTheOnlyWorkspaceWithoutTabsAsksToCloseTheWindow() {
        let window = WorkspacesState(workspaces: [.sample(id: 1)], selection: 1)

        #expect(AppCommand.closeTab.action(in: window) == .closing(.windowCloseRequested))
    }

    @Test func closeTabWithoutASelectedWorkspaceAsksToCloseTheWindow() {
        var window = makeWindow()

        window.selection = nil

        #expect(AppCommand.closeTab.action(in: window) == .closing(.windowCloseRequested))
    }

    @Test(arguments: [
        AppCommand.closeOtherTabs, .closeTabsToTheRight, .closeWorkspace, .clearScreen, .nextTab, .previousTab,
        .goToTab(1), .lastTab, .startSearch, .endSearch, .searchSelection, .navigateSearch(.next),
    ])
    func commandThatWouldDoNothingSendsNothing(command: AppCommand) {
        var window = makeWindow()

        window.selection = nil

        #expect(command.action(in: window) == nil)
    }

    @Test func findCommandLeavesTheSearchOfATabThatIsNotSelectedAlone() {
        var window = makeWindow()

        // The find bar is in the second tab, and the first is selected.
        window.workspaces[1].selectedTab = tabID(2, 1)

        #expect(AppCommand.endSearch.action(in: window) == nil)
        #expect(AppCommand.navigateSearch(.next).action(in: window) == nil)
        #expect(AppCommand.startSearch.action(in: window) == .tabs(.search(.start, in: tabID(2, 1)), in: 2))
    }

    // MARK: Enabled or greyed out

    @Test func everyCommandThereIsIsCounted() {
        let named: Set<AppCommand> = [
            .newTab, .newWorkspace, .closeTab, .closeOtherTabs, .closeTabsToTheRight, .closeWorkspace, .closeWindow,
            .toggleSidebar, .clearScreen, .nextTab, .previousTab, .lastTab, .nextWorkspace, .previousWorkspace,
            .reloadConfig, .importClaudeSessions, .startSearch, .endSearch, .searchSelection,
            .navigateSearch(.next), .navigateSearch(.previous),
        ]

        #expect(AppCommand.all == named.union(AppCommand.tabPositions.map(AppCommand.goToTab)))
    }

    @Test func enabledCommandsAreTheOnesThatWouldDoSomething() {
        let state = makeState(tabs: 2)

        #expect(state.enabledCommands == AppCommand.all.filter { $0.isEnabled(in: state) })
        #expect(state.enabledCommands.contains(.nextTab))
        #expect(state.enabledCommands.contains(.goToTab(2)))
        #expect(!state.enabledCommands.contains(.goToTab(3)))
        #expect(!state.enabledCommands.contains(.endSearch))
    }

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
