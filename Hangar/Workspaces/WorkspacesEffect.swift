//
//  WorkspacesEffect.swift
//  Hangar
//

/// Side effects the workspaces reducer asks the store to carry out.
nonisolated enum WorkspacesEffect: Equatable, Sendable {
    /// An effect on the terminal session of a tab.
    case tabs(TabsEffect)

    /// Quit the app. The app asks first if something is still running.
    case quit

    /// Find out which of these tabs' shells are running something, before closing the target.
    case checkRunningProcesses(CloseTarget, tabs: [WorkspaceTab.ID])

    /// Read the layout saved by the last launch.
    case loadLayout

    /// Save the layout, replacing what was saved before.
    case saveLayout(SavedLayout)

    /// Read the settings for the light or the dark appearance.
    case loadConfig(isDark: Bool)

    /// Restyle every running terminal.
    case applyConfig(Config)
}
