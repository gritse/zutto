//
//  WorkspaceCommands.swift
//  Zutto
//

import SwiftUI

/// The app's menu commands for tabs, workspaces, the sidebar, finding text and the config. Each one
/// is an `AppCommand`, with a key that the config can change. The settings window lists the
/// same commands under the same menus (`ShortcutsTable`): one that comes here, comes there.
///
/// "Check for Updates…" comes after "About Zutto". "Settings…" takes the place of the
/// system's own, for its key to be the config's.
/// The close commands replace the system "Close" item, so that ⌘W closes a tab, ⌥⌘W a
/// workspace and ⇧⌘W the window.
struct WorkspaceCommands: Commands {
    /// The app's store, for the commands that need no window in front.
    let app: WorkspacesStore

    /// The store of the window in front, or `nil` with none, as while it is in the Dock:
    /// what is about a window is greyed out then.
    @FocusedValue(\.workspacesStore) private var store

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            CommandButton(.checkForUpdates, store: store(for: .checkForUpdates))
        }

        CommandGroup(replacing: .appSettings) {
            CommandButton(.openSettings, store: store(for: .openSettings))
            CommandButton(.openConfig, store: store(for: .openConfig))
            CommandButton(.reloadConfig, store: store(for: .reloadConfig))
            CommandButton(.configureWithClaude, store: store)
        }

        CommandGroup(before: .appTermination) {
            RenewSessionsCommandButton(store: store)
            EndEverythingCommandButton(store: store)
        }

        CommandGroup(after: .newItem) {
            CommandButton(.newTab, store: store)
            CommandButton(.newSplit(.right), store: store)
            CommandButton(.newSplit(.down), store: store)
            CommandButton(.newSplit(.left), store: store)
            CommandButton(.newSplit(.up), store: store)
            CommandButton(.newWorkspace, store: store)
            NewWorkspaceOnMenu(store: store)
            CommandButton(.newFolder, store: store)
            ClaudeImportCommandButton(store: store)
        }

        CommandGroup(replacing: .saveItem) {
            CommandButton(.closeTab, store: store)
            CommandButton(.closeOtherTabs, store: store)
            CommandButton(.closeTabsToTheRight, store: store)
            CommandButton(.closeWorkspace, store: store)
            CommandButton(.closeWindow, store: store)
        }

        CommandGroup(replacing: .textEditing) {
            Menu("Find") {
                CommandButton(.startSearch, store: store)
                CommandButton(.navigateSearch(.next), store: store)
                CommandButton(.navigateSearch(.previous), store: store)
                CommandButton(.searchSelection, store: store)
                CommandButton(.endSearch, store: store)
            }
        }

        CommandGroup(before: .sidebar) {
            CommandButton(.clearScreen, store: store)
            CommandButton(.showContextMenu, store: store)
            CommandButton(.toggleSidebar, store: store)
        }

        CommandGroup(before: .windowList) {
            CommandButton(.nextTab, store: store)
            CommandButton(.previousTab, store: store)

            ForEach(AppCommand.tabPositions, id: \.self) { position in
                CommandButton(.goToTab(position), store: store)
            }

            CommandButton(.lastTab, store: store)
            CommandButton(.goToSplit(.previous), store: store)
            CommandButton(.goToSplit(.next), store: store)
            PaneCommandMenus(store: store)
            RelayCommandButtons(store: store)
            RemoteCommandButtons(store: store)

            Divider()

            CommandButton(.nextWorkspace, store: store)
            CommandButton(.previousWorkspace, store: store)

            Divider()
        }
    }

    private func store(for command: AppCommand) -> WorkspacesStore? {
        AppCommand.worksWithoutWindow.contains(command) ? app : store
    }
}
