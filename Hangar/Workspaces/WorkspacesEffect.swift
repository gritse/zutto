//
//  WorkspacesEffect.swift
//  Hangar
//

/// Side effects the workspaces reducer asks the store to carry out.
nonisolated enum WorkspacesEffect: Equatable, Sendable {
    /// An effect on the terminal session of a tab.
    case tabs(TabsEffect)

    case closeWindow

    /// Read the settings for the light or the dark appearance.
    case loadConfig(isDark: Bool)

    /// Restyle every running terminal.
    case applyConfig(Config)
}
