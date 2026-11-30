//
//  WorkspacesState.swift
//  Hangar
//

/// The state of one window: its workspaces, which of them is selected, and the terminal settings.
nonisolated struct WorkspacesState: Equatable, Sendable {
    var workspaces: [Workspace] = []

    var selection: Workspace.ID?

    /// Whether the sidebar is out of sight, leaving the whole window to the workspace.
    var isSidebarHidden = false

    /// How many workspaces the window has created so far. New ids are numbered from it.
    var createdCount = 0

    /// The settings for the current appearance. Defaults until they are loaded.
    var config = Config()

    /// Whether the system shows the dark appearance, which decides the theme the
    /// settings are read for.
    var isDark = false

    /// Whether the person is working in the window: it is in front, and so is the app.
    /// A tab that is on screen in a window they are not working in is not being looked at.
    var isWindowActive = true

    /// Set while the window asks whether to close something that is still running a process.
    var closeConfirmation: CloseConfirmation?

    /// Whether the app is on its way out: nothing was running when it was asked to quit,
    /// the person said yes, or the Mac is shutting down.
    var isQuitting = false

    /// Where the window is with the offer to copy the person's Ghostty settings.
    var ghosttyImport = GhosttyImportPhase.idle

    /// The import of Claude Code sessions running elsewhere, while it is under way: its
    /// sheet is open, or the first launch asks whether there is anything to offer.
    var claudeImport: ClaudeImport?

    /// Whether the layout saved by the last launch has been brought back yet.
    var layoutPhase = LayoutPhase.idle

    /// What the app answers to a request to quit, read right after the request was sent:
    /// it quits, it is asking the person first, or it carries on because another
    /// question is open.
    var quitReply: QuitReply {
        if isQuitting {
            return .now
        }

        return closeConfirmation?.target == .app ? .later : .cancel
    }

    /// Whether the window may close, read right after a request to close it was sent:
    /// it may once the app is quitting. Until then the request is a request to quit,
    /// which asks first when something is still running, and the window stays.
    var windowMayClose: Bool {
        isQuitting
    }

    /// The import whose sheet is on screen. On a first launch that also offers Ghostty's
    /// settings, the settings are asked about first, and the sheet waits for the answer.
    /// An import that still asks whether there is anything to offer has no sheet.
    var claudeImportSheet: ClaudeImport? {
        guard let claudeImport, claudeImport.hasSheet, ghosttyImport != .offered else {
            return nil
        }

        return claudeImport
    }

    /// Every tab in the window, workspace by workspace.
    var allTabs: [WorkspaceTab] {
        workspaces.flatMap(\.tabs)
    }

    /// The tab the person is looking at: the selected tab of the selected workspace, while
    /// they are working in the window. In a window that is behind another, or of an app
    /// that is not in front, no tab is being looked at.
    var tabInFront: WorkspaceTab.ID? {
        guard isWindowActive else {
            return nil
        }

        return selectedWorkspace?.selectedTab
    }

    /// Why each tab that asks for attention does so. A tab that asks for nothing is not in it.
    var attentionByTab: [WorkspaceTab.ID: Attention] {
        var attentions: [WorkspaceTab.ID: Attention] = [:]

        for tab in allTabs {
            attentions[tab.id] = tab.attention
        }

        return attentions
    }

    /// The directory the tab's shell was last known to be in.
    func directory(of tab: WorkspaceTab.ID) -> String? {
        allTabs.first { $0.id == tab }?.directory
    }

    /// The text in the find bar of a tab. Empty while the tab has no find bar.
    func searchText(of tab: WorkspaceTab.ID) -> String {
        workspaces[id: tab.workspace]?.tabs[id: tab]?.search?.text ?? ""
    }

    /// Where the selected workspace sits in `workspaces`.
    var selectedIndex: Int? {
        workspaces.firstIndex { $0.id == selection }
    }

    var selectedWorkspace: Workspace? {
        selectedIndex.map { workspaces[$0] }
    }

    /// What a workspace is called in the sidebar and, with `window-title = workspace`, in
    /// the title bar: the person's name for it, or else the name that follows its first
    /// tab the way the settings say.
    func displayName(of workspace: Workspace) -> String {
        workspace.displayName(following: config.workspaceTitle)
    }

    /// Whether that name is a directory with its path, which loses its start, not its
    /// end, where it does not fit.
    func isCalledAfterPath(_ workspace: Workspace) -> Bool {
        workspace.isCalledAfterPath(following: config.workspaceTitle)
    }

    /// What a workspace is called while the person has not named it.
    func automaticName(of workspace: Workspace) -> String {
        workspace.automaticName(following: config.workspaceTitle)
    }

    /// The lowest number no open workspace has, which the next workspace takes: the N it
    /// is called by, "Workspace N", while it has no tabs and no name. A renamed workspace
    /// keeps its number, so two workspaces never share one.
    var freeWorkspaceNumber: Int {
        let taken = Set(workspaces.map(\.number))

        return (1...).first { !taken.contains($0) } ?? 1
    }

    /// Whether the selected workspace shows its tab strip, which the settings can take
    /// away from a workspace with a single tab, or from every workspace.
    var showsTabStrip: Bool {
        guard let selectedWorkspace else {
            return false
        }

        return config.tabBarVisibility.shows(tabCount: selectedWorkspace.tabs.count)
    }
}
