//
//  WorkspacesEffect.swift
//  Hangar
//

/// Side effects the workspaces reducer asks the store to carry out.
nonisolated enum WorkspacesEffect: Equatable, Sendable {
    /// An effect the tabs of a workspace ask for.
    case tabs(TabsEffect)

    /// Ask the app to quit. The request comes back as `quitRequested`, which asks first
    /// if something is still running.
    case quit

    /// Put the question in front of the person: close this although something is running?
    case askToClose(CloseConfirmation)

    /// Take the open question away: what it was about is gone, or no longer matters.
    case withdrawCloseQuestion

    /// Tell the app, which is waiting for the person's answer, whether it quits.
    case answerQuit(Bool)

    /// Find out which of these tabs' shells are running something, before closing the
    /// target: a workspace, or the app. For a tab or several, the tabs ask.
    case checkRunningProcesses(CloseTarget, tabs: [WorkspaceTab.ID])

    /// Read the layout saved by the last launch.
    case loadLayout

    /// The layout changed: save it a moment from now, together with whatever changes
    /// until then. The save comes back as `layoutSaveDue`.
    case scheduleLayoutSave

    /// Drop the save that is waiting, because the layout is being saved right now.
    case cancelLayoutSave

    /// Find out which directory the shell of each of these tabs is in, before the layout is saved.
    case checkDirectories([WorkspaceTab.ID])

    /// Save the layout, replacing what was saved before.
    case saveLayout(SavedLayout)

    /// A side effect of the offer to copy the person's Ghostty settings.
    case ghosttyImport(GhosttyImportEffect)

    /// Ask Claude Code which sessions run on the Mac, for the import, and find out
    /// which processes run in these tabs, the window's own, so that what is in Hangar
    /// already can be told apart. A question that is still on its way is ended first.
    case listClaudeSessions(ownTabs: [WorkspaceTab.ID])

    /// End that question: nobody waits for its answer any more.
    case cancelClaudeSessionListing

    /// Read the settings for the light or the dark appearance.
    case loadConfig(isDark: Bool)

    /// Restyle every running terminal.
    case applyConfig(Config)

    /// Play the sound of a tab that started asking for attention. A tab that was heard
    /// a moment ago is not heard again so soon.
    case playSound(AttentionSound, for: WorkspaceTab.ID)
}
