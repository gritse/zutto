//
//  WorkspacesEffect.swift
//  Hangar
//

/// Side effects the workspaces reducer asks the store to carry out.
nonisolated enum WorkspacesEffect: Equatable, Sendable {
    /// An effect the tabs of a workspace ask for.
    case tabs(TabsEffect)

    /// A side effect of closing something that may still be running, or of quitting.
    case closing(ClosingEffect)

    /// A side effect of keeping the layout between launches.
    case layout(LayoutEffect)

    /// A side effect of the offer to copy the person's Ghostty settings.
    case ghosttyImport(GhosttyImportEffect)

    /// A side effect of the import of Claude Code sessions that run elsewhere.
    case claudeImport(ClaudeImportEffect)

    /// Read the settings for the light or the dark appearance.
    case loadConfig(isDark: Bool)

    /// Restyle every running terminal.
    case applyConfig(Config)

    /// Play the sound of a tab that started asking for attention. A tab that was heard
    /// a moment ago is not heard again so soon.
    case playSound(AttentionSound, for: WorkspaceTab.ID)
}
