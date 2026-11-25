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
}
