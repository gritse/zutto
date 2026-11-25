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
    ])
    func commandIsReadByItsConfigName(name: String, command: AppCommand) {
        #expect(AppCommand(configName: name) == command)
    }

    @Test(arguments: ["", "newtab", "goto_tab", "goto_tab:", "goto_tab:0", "goto_tab:9", "goto_tab:two", "quit"])
    func unknownNameIsNoCommand(name: String) {
        #expect(AppCommand(configName: name) == nil)
    }

    @Test(arguments: [
        (AppCommand.newTab, WorkspacesAction.newTab),
        (.newWorkspace, .addWorkspace),
        (.closeTab, .closeTabOrWindow),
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
    ])
    func commandSendsItsAction(command: AppCommand, action: WorkspacesAction) {
        #expect(command.action == action)
    }

    // MARK: Enabled or greyed out

    /// A state with one selected workspace holding this many tabs, the first one selected.
    private func makeState(tabs count: Int) -> WorkspacesState {
        var workspace = Workspace(id: 1, title: "Workspace 1")

        workspace.tabs = (0..<count).map { WorkspaceTab(id: WorkspaceTab.ID(workspace: 1, number: $0 + 1)) }
        workspace.selectedTab = workspace.tabs.first?.id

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

    @Test func lastTabNeedsATab() {
        #expect(AppCommand.lastTab.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.lastTab.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.nextWorkspace, .previousWorkspace])
    func steppingThroughWorkspacesNeedsTwoWorkspaces(command: AppCommand) {
        var two = makeState(tabs: 1)

        two.workspaces.append(Workspace(id: 2, title: "Workspace 2"))

        #expect(command.isEnabled(in: two))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: WorkspacesState()))
    }

    @Test func tabCommandsFollowTheSelectedWorkspaceOnly() {
        var state = makeState(tabs: 3)

        // A second, selected workspace without tabs.
        state.workspaces.append(Workspace(id: 2, title: "Workspace 2"))
        state.selection = 2

        #expect(!AppCommand.nextTab.isEnabled(in: state))
        #expect(!AppCommand.goToTab(1).isEnabled(in: state))
        #expect(!AppCommand.clearScreen.isEnabled(in: state))
    }
}
