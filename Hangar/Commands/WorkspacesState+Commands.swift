//
//  WorkspacesState+Commands.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The commands that would do something in this state. The others are greyed out
    /// in the menu, and their keys are left to the terminal.
    var enabledCommands: Set<AppCommand> {
        AppCommand.all.filter { $0.isEnabled(in: self) }
    }

    /// Whether the menu shows "Reattach Tab" and "Detach Tab": the settings put new
    /// tabs on the relay, or a tab is on it. So a tab that was detached can be brought
    /// back also after the setting was turned off.
    var showsRelayCommands: Bool {
        config.usesRelay || allTabs.contains { $0.relay != nil }
    }

    /// Whether the menu shows "Reconnect Tab": a workspace is on another machine.
    /// Whoever lists no machine never sees it.
    var showsRemoteCommands: Bool {
        workspaces.contains { $0.machine != nil }
    }
}
