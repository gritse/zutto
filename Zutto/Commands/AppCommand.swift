//
//  AppCommand.swift
//  Zutto
//

import Foundation

/// Something the person can do from the menu bar or with a key. Every command has a
/// menu item, a default key, and a name by which a `keybind` line in the config moves it
/// to another key.
nonisolated enum AppCommand: Hashable, Sendable {
    case newTab
    case newWorkspace

    /// Asks for a folder's name and makes it, in the selected workspace's group, or
    /// This Mac's with none selected, as New Workspace aims. Greyed out where that
    /// group takes no folder: its agent does not answer, or it is no catalog's.
    case newFolder

    case closeTab

    /// Closes every tab of the workspace but the selected one.
    case closeOtherTabs

    /// Closes the tabs after the selected one in the strip.
    case closeTabsToTheRight

    case closeWorkspace
    case closeWindow
    case toggleSidebar
    case clearScreen

    /// Opens the context menu of the focused pane, as a right-click does. No key by default.
    case showContextMenu

    case nextTab
    case previousTab

    /// Selects the tab at a position in the strip, counted from 1.
    case goToTab(Int)

    case lastTab
    case nextWorkspace
    case previousWorkspace
    case reloadConfig

    /// Opens the settings window: the app's "Settings…".
    case openSettings

    /// Opens Zutto's config file in the person's text editor, written first with the
    /// defaults when there is none. It has no key of its own.
    case openConfig

    /// Opens the sheet that imports Claude Code sessions running elsewhere.
    case importClaudeSessions
    /// Opens a tab where Claude Code helps the person change Zutto's settings, with
    /// Zutto's skill, offering to add the skill first when it is not there.
    case configureWithClaude

    /// Opens the find bar of the selected tab.
    case startSearch

    /// Closes it.
    case endSearch

    /// Searches for the text that is selected in the terminal.
    case searchSelection

    /// Goes to the next or the previous match.
    case navigateSearch(SearchDirection)

    /// Gives the selected tab a fresh terminal view, painted from its headless terminal.
    /// For a tab on the relay: the menu shows the command only with background
    /// sessions (`background-sessions`), or while a tab is on the relay.
    case reattachTab

    /// Leaves the selected tab without a terminal view until it is reattached, while
    /// its shell runs on. For a tab on the relay, as `reattachTab`.
    case detachTab

    /// Tries the selected tab again, after it said that its session on another machine
    /// could not be started or reached, or that its connection was lost. The menu shows
    /// the command only while a workspace is on another machine.
    case reconnectTab

    /// Ends every session of this Mac, its agent and what starts it, and quits, once
    /// the person said yes. The menu shows it only while this Mac's tabs are its
    /// agent's catalog.
    case endEverything

    /// Starts this Mac's sessions from before an update again under the Zutto Agent
    /// that runs now, once the person said yes. The menu shows it only while this
    /// Mac has such a session.
    case renewSessions

    /// Looks for a new version of Zutto now, and offers it in the updater's window.
    /// It has no key of its own.
    case checkForUpdates

    /// A new pane beside the focused one, which shares its room. Only in a catalog's
    /// workspace: greyed out without one, as this Mac's in the old view.
    case newSplit(PaneDirection)

    /// Focuses another pane of the focused tab's split.
    case goToSplit(PaneFocus)

    /// Moves the focused pane toward a side (`TabAction.movePane`). No key by default.
    case movePane(PaneDirection)

    /// Takes the focused pane out of its split, a tab of its own. No key by default.
    case movePaneToNewTab

    /// Makes every pane of the focused tab's split a tab of its own. No key by default.
    case unsplitAll

    /// The positions that have a command of their own. The ninth key selects the last
    /// tab, as in other tabbed Mac apps.
    static let tabPositions = 1...8

    /// Reads the part of a `keybind` line after the `=`. The names are Ghostty's where
    /// Ghostty has the command, and Zutto's own for workspaces and the sidebar.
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
        "new_folder": .newFolder,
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
        "show_context_menu": .showContextMenu,
        "next_tab": .nextTab,
        "previous_tab": .previousTab,
        "last_tab": .lastTab,
        "next_workspace": .nextWorkspace,
        "previous_workspace": .previousWorkspace,
        "reload_config": .reloadConfig,
        "open_settings": .openSettings,
        "open_config": .openConfig,
        "import_claude_sessions": .importClaudeSessions,
        "configure_with_claude": .configureWithClaude,
        "start_search": .startSearch,
        "end_search": .endSearch,
        "search_selection": .searchSelection,
        "navigate_search:next": .navigateSearch(.next),
        "navigate_search:previous": .navigateSearch(.previous),
        "reattach_tab": .reattachTab,
        "detach_tab": .detachTab,
        "reconnect_tab": .reconnectTab,
        "end_all_sessions": .endEverything,
        "restart_outdated_sessions": .renewSessions,
        "check_for_updates": .checkForUpdates,

        // Ghostty's names for its splits.
        "new_split:right": .newSplit(.right),
        "new_split:down": .newSplit(.down),
        "new_split:left": .newSplit(.left),
        "new_split:up": .newSplit(.up),
        "goto_split:previous": .goToSplit(.previous),
        "goto_split:next": .goToSplit(.next),
        "goto_split:left": .goToSplit(.left),
        "goto_split:right": .goToSplit(.right),
        "goto_split:up": .goToSplit(.up),
        "goto_split:down": .goToSplit(.down),

        // Zutto's own, for arranging them.
        "move_pane:left": .movePane(.left),
        "move_pane:right": .movePane(.right),
        "move_pane:up": .movePane(.up),
        "move_pane:down": .movePane(.down),
        "move_pane_to_new_tab": .movePaneToNewTab,
        "unsplit_all": .unsplitAll,
    ]

    /// The name of every command in a `keybind` line, as the settings reference lists them.
    static var configNames: [String] {
        named.keys.sorted() + tabPositions.map { "goto_tab:\($0)" }
    }

    /// Its name in a `keybind` line, the shortest one of a command that has two.
    var configName: String {
        if case .goToTab(let position) = self {
            return "goto_tab:\(position)"
        }

        return Self.names[self] ?? ""
    }

    private static let names = Dictionary(named.map { ($0.value, $0.key) }) { $0.count <= $1.count ? $0 : $1 }

    /// Every command there is: the ones with a name of their own, and one for each tab
    /// position.
    static let all = Set(named.values).union(tabPositions.map(AppCommand.goToTab))

    /// What the menu item is called, while the focused tab is a pane of a split or
    /// not: "Close Tab" is "Close Pane" then, as it closes the pane alone.
    func title(closesAPane: Bool) -> LocalizedStringResource {
        self == .closeTab && closesAPane ? "Close Pane" : title
    }

    /// What the menu item is called.
    var title: LocalizedStringResource {
        switch self {
        case .newTab: "New Tab"
        case .newWorkspace: "New Workspace"
        case .newFolder: "New Folder…"
        case .closeTab: "Close Tab"
        case .closeOtherTabs: "Close Other Tabs"
        case .closeTabsToTheRight: "Close Tabs to the Right"
        case .closeWorkspace: "Close Workspace"
        case .closeWindow: "Close Window"
        case .toggleSidebar: "Toggle Sidebar"
        case .clearScreen: "Clear Screen"
        case .showContextMenu: "Show Context Menu"
        case .nextTab: "Select Next Tab"
        case .previousTab: "Select Previous Tab"
        case .goToTab(let position): "Select Tab \(position)"
        case .lastTab: "Select Last Tab"
        case .nextWorkspace: "Select Next Workspace"
        case .previousWorkspace: "Select Previous Workspace"
        case .reloadConfig: "Reload Configuration"
        case .openSettings: "Settings…"
        case .openConfig: "Edit Config File…"
        case .importClaudeSessions: "Import Claude Code Sessions…"
        case .configureWithClaude: "Configure with Claude Code…"
        case .startSearch: "Find…"
        case .endSearch: "Hide Find Bar"
        case .searchSelection: "Use Selection for Find"
        case .navigateSearch(.previous): "Find Previous"
        case .navigateSearch: "Find Next"
        case .reattachTab: "Reattach Tab"
        case .detachTab: "Detach Tab"
        case .reconnectTab: "Reconnect Tab"
        case .endEverything: "End All Sessions and Quit…"
        case .renewSessions: "Restart Sessions From Before the Update…"
        case .checkForUpdates: "Check for Updates…"
        case .newSplit(.right): "Split Right"
        case .newSplit(.down): "Split Down"
        case .newSplit(.left): "Split Left"
        case .newSplit(.up): "Split Up"
        case .goToSplit(.previous): "Select Previous Pane"
        case .goToSplit(.next): "Select Next Pane"
        case .goToSplit(.left): "Select Pane on the Left"
        case .goToSplit(.right): "Select Pane on the Right"
        case .goToSplit(.up): "Select Pane Above"
        case .goToSplit(.down): "Select Pane Below"
        case .movePane(.left): "Move Pane Left"
        case .movePane(.right): "Move Pane Right"
        case .movePane(.up): "Move Pane Up"
        case .movePane(.down): "Move Pane Down"
        case .movePaneToNewTab: "Move Pane to New Tab"
        case .unsplitAll: "Unsplit All"
        }
    }
}
