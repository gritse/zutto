//
//  AppCommand.swift
//  Hangar
//

import Foundation

/// Something the person can do from the menu bar or with a key. Every command has a
/// menu item, a default key, and a name by which a `keybind` line in the config moves it
/// to another key.
nonisolated enum AppCommand: Hashable, Sendable {
    case newTab
    case newWorkspace
    case closeTab

    /// Closes every tab of the workspace but the selected one.
    case closeOtherTabs

    /// Closes the tabs after the selected one in the strip.
    case closeTabsToTheRight

    case closeWorkspace
    case closeWindow
    case toggleSidebar
    case clearScreen
    case nextTab
    case previousTab

    /// Selects the tab at a position in the strip, counted from 1.
    case goToTab(Int)

    case lastTab
    case nextWorkspace
    case previousWorkspace
    case reloadConfig

    /// Opens the sheet that imports Claude Code sessions running elsewhere.
    case importClaudeSessions

    /// Opens the find bar of the selected tab.
    case startSearch

    /// Closes it.
    case endSearch

    /// Searches for the text that is selected in the terminal.
    case searchSelection

    /// Goes to the next or the previous match.
    case navigateSearch(SearchDirection)

    /// The positions that have a command of their own. The ninth key selects the last
    /// tab, as in other tabbed Mac apps.
    static let tabPositions = 1...8

    /// Reads the part of a `keybind` line after the `=`. The names are Ghostty's where
    /// Ghostty has the command, and Hangar's own for workspaces and the sidebar.
    init?(configName name: String) {
        if let command = Self.named[name] {
            self = command

            return
        }

        let parts = name.split(separator: ":", maxSplits: 1)

        guard parts.count == 2, parts[0] == "goto_tab",
              let position = Int(parts[1]), Self.tabPositions.contains(position)
        else {
            return nil
        }

        self = .goToTab(position)
    }

    private static let named: [String: AppCommand] = [
        "new_tab": .newTab,
        "new_workspace": .newWorkspace,
        "close_tab": .closeTab,

        // Ghostty's `close_tab` says which tabs after a colon: this one, the others, or
        // the ones to the right.
        "close_tab:this": .closeTab,
        "close_tab:other": .closeOtherTabs,
        "close_tab:right": .closeTabsToTheRight,
        "close_workspace": .closeWorkspace,
        "close_window": .closeWindow,
        "toggle_sidebar": .toggleSidebar,
        "clear_screen": .clearScreen,
        "next_tab": .nextTab,
        "previous_tab": .previousTab,
        "last_tab": .lastTab,
        "next_workspace": .nextWorkspace,
        "previous_workspace": .previousWorkspace,
        "reload_config": .reloadConfig,
        "import_claude_sessions": .importClaudeSessions,
        "start_search": .startSearch,
        "end_search": .endSearch,
        "search_selection": .searchSelection,
        "navigate_search:next": .navigateSearch(.next),
        "navigate_search:previous": .navigateSearch(.previous),
    ]

    /// What the menu item is called.
    var title: LocalizedStringResource {
        switch self {
        case .newTab: "New Tab"
        case .newWorkspace: "New Workspace"
        case .closeTab: "Close Tab"
        case .closeOtherTabs: "Close Other Tabs"
        case .closeTabsToTheRight: "Close Tabs to the Right"
        case .closeWorkspace: "Close Workspace"
        case .closeWindow: "Close Window"
        case .toggleSidebar: "Toggle Sidebar"
        case .clearScreen: "Clear Screen"
        case .nextTab: "Select Next Tab"
        case .previousTab: "Select Previous Tab"
        case .goToTab(let position): "Select Tab \(position)"
        case .lastTab: "Select Last Tab"
        case .nextWorkspace: "Select Next Workspace"
        case .previousWorkspace: "Select Previous Workspace"
        case .reloadConfig: "Reload Configuration"
        case .importClaudeSessions: "Import Claude Code Sessions…"
        case .startSearch: "Find…"
        case .endSearch: "Hide Find Bar"
        case .searchSelection: "Use Selection for Find"
        case .navigateSearch(.previous): "Find Previous"
        case .navigateSearch: "Find Next"
        }
    }

    /// What choosing the command sends to the window's store.
    var action: WorkspacesAction {
        switch self {
        case .newTab: .newTab
        case .newWorkspace: .addWorkspace
        case .closeTab: .closeTabOrWindow
        case .closeOtherTabs: .requestCloseTabsOtherThanSelected
        case .closeTabsToTheRight: .requestCloseTabsAfterSelected
        case .closeWorkspace: .requestCloseSelectedWorkspace
        case .closeWindow: .requestCloseWindow
        case .toggleSidebar: .toggleSidebar
        case .clearScreen: .tabsOfSelectedWorkspace(.clearScreen)
        case .nextTab: .tabsOfSelectedWorkspace(.selectNextTab)
        case .previousTab: .tabsOfSelectedWorkspace(.selectPreviousTab)
        case .goToTab(let position): .tabsOfSelectedWorkspace(.goToTab(position))
        case .lastTab: .tabsOfSelectedWorkspace(.selectLastTab)
        case .nextWorkspace: .selectNextWorkspace
        case .previousWorkspace: .selectPreviousWorkspace
        case .reloadConfig: .reloadConfig
        case .importClaudeSessions: .claudeImport(.requested)
        case .startSearch: .tabsOfSelectedWorkspace(.searchInSelectedTab(.start))
        case .endSearch: .tabsOfSelectedWorkspace(.searchInSelectedTab(.end))
        case .searchSelection: .tabsOfSelectedWorkspace(.searchInSelectedTab(.useSelection))
        case .navigateSearch(let direction): .tabsOfSelectedWorkspace(.searchInSelectedTab(.navigate(direction)))
        }
    }

    /// Whether choosing the command would do something in this state. A command that
    /// would do nothing is greyed out in the menu, and its key is left to the terminal.
    func isEnabled(in state: WorkspacesState) -> Bool {
        let tabs = state.selectedWorkspace?.tabs ?? []
        let selected = state.selectedWorkspace?.selectedTab

        return switch self {
        case .newTab, .newWorkspace, .closeTab, .closeWindow, .toggleSidebar, .reloadConfig: true
        case .importClaudeSessions: state.claudeImport?.hasSheet != true
        case .closeOtherTabs: selected.map { !tabs.ids(otherThan: $0).isEmpty } ?? false
        case .closeTabsToTheRight: selected.map { !tabs.ids(after: $0).isEmpty } ?? false
        case .closeWorkspace: state.selectedWorkspace != nil
        case .clearScreen: state.selectedWorkspace?.selectedTab != nil
        case .nextTab, .previousTab: tabs.count > 1
        case .goToTab(let position): tabs.count >= position
        case .lastTab: !tabs.isEmpty
        case .nextWorkspace, .previousWorkspace: state.workspaces.count > 1
        case .startSearch, .searchSelection: selected != nil
        case .endSearch: state.selectedWorkspace?.selectedSearch != nil
        case .navigateSearch: state.selectedWorkspace?.selectedSearch?.canNavigate == true
        }
    }
}
