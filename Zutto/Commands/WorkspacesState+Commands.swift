//
//  WorkspacesState+Commands.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// The commands that would do something in this state. The others are greyed out
    /// in the menu, and their keys are left to the terminal.
    var enabledCommands: Set<AppCommand> {
        AppCommand.all.filter { $0.isEnabled(in: self) }
    }

    /// Whether the menu shows "Reattach Tab" and "Detach Tab": this Mac's tabs are its
    /// catalog's, or a tab is on the relay.
    var showsRelayCommands: Bool {
        usesCatalogOnThisMac || allTabs.contains { $0.relay != nil }
    }

    /// Whether the menu shows "End All Sessions and Quit…": this Mac's tabs are its
    /// catalog's.
    var showsEndEverythingCommand: Bool {
        usesCatalogOnThisMac
    }

    /// Whether the menu shows "Restart Sessions From Before the Update…": a session of
    /// this Mac runs on the Zutto Agent from before an update.
    var showsRenewSessionsCommand: Bool {
        hasSessionsFromBeforeAnUpdate
    }

    /// Whether the menu shows "Reconnect Tab": a workspace is on another machine.
    /// Whoever lists no machine never sees it.
    var showsRemoteCommands: Bool {
        workspaces.contains { $0.machine != nil }
    }
}
