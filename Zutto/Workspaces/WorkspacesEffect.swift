//
//  WorkspacesEffect.swift
//  Zutto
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

    /// A side effect of configuring Zutto through Claude Code.
    case claudeSkill(ClaudeSkillEffect)

    /// A side effect of reading the settings.
    case config(ConfigEffect)

    /// A side effect of changing the settings in the settings window.
    case settings(SettingsEffect)

    /// A side effect of knowing the remote machines.
    case remotes(RemotesEffect)

    /// A side effect of listing the directories the person worked in lately.
    case recentDirectories(RecentDirectoriesEffect)

    /// A side effect of knowing whether somebody is at this Mac.
    case presence(PresenceEffect)

    /// A side effect of knowing where Zutto's daemon stands.
    case daemon(DaemonEffect)

    /// A side effect of mirroring a machine's catalog.
    case catalog(CatalogEffect)

    /// A side effect of sending the images pasted into a tab to its machine.
    case imagePaste(ImagePasteEffect)

    /// A side effect of a program's read or write of the clipboard.
    case clipboard(ClipboardEffect)

    /// What the updater is asked: the settings to go by, or a look for a new version.
    case updates(UpdatesEffect)

    /// Look up the directory the shell of a tab on this Mac is in, for a new workspace
    /// to start there, and answer with `newWorkspaceDirectoryChecked`.
    case checkDirectoryForNewWorkspace(WorkspaceTab.ID)

    /// Play the sound of a tab that started asking for attention. A tab that was heard
    /// a moment ago is not heard again so soon.
    case playSound(AttentionSound, for: WorkspaceTab.ID)
}
