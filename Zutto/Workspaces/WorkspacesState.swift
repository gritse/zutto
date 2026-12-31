//
//  WorkspacesState.swift
//  Zutto
//

import ZuttoRelay

/// The state of one window: its workspaces, which of them is selected, and the terminal settings.
nonisolated struct WorkspacesState: Equatable, Sendable {
    var workspaces: [Workspace] = []

    var selection: Workspace.ID?

    /// The workspaces it had selected, for the selection to return to when the selected
    /// one goes. Kept in step by `noteSelections(movedBy:)`.
    var recentWorkspaces = RecentSelections<Workspace.ID>()

    /// Whether the sidebar is out of sight, leaving the whole window to the workspace.
    var isSidebarHidden = false

    /// The groups of the sidebar the person collapsed: each shows its header alone,
    /// without its workspaces. A group stays in it while the sidebar shows no groups,
    /// and while its machine is not in the list.
    var collapsedSections: Set<SidebarSection.ID> = []

    /// The folders of the catalogs the window shows, each machine's in its order: a
    /// machine's are what its catalog shows (`mirrorCatalog`), and go with it.
    var folders: [WorkspaceFolder] = []

    /// The folders the person collapsed, each showing its row alone. The window's own,
    /// kept in the layout by the catalog's ids (`SavedCatalogView.collapsedFolders`),
    /// and forgotten once the catalog does not have the folder.
    var collapsedFolders: Set<WorkspaceFolder.ID> = []

    /// The question that asks for a new folder's name, while it is up.
    var newFolderPrompt: NewFolderPrompt?

    /// How many workspaces the window has created so far, its own and those it shows
    /// of a catalog. New ids are numbered from it, so that none is handed out twice
    /// in a window; the layout keeps a catalog's by the catalog's ids, never these.
    var createdCount = 0

    /// This Mac's workspaces of the old view that the layout kept, while the window
    /// shows its catalog in their place: not shown, and kept in the layout as they
    /// are, for a window that uses the old view again.
    var setAside: [SavedWorkspace] = []

    /// Whether the sidebar says that this Mac's workspaces of the old view are kept
    /// aside while background sessions are on: from the layout that set them aside,
    /// until the person dismisses it. Once in a run: it is not kept.
    var showsSetAsideNote = false

    /// How the layout said the window showed each machine's catalog, until its
    /// catalog is first shown, which takes it (`WorkspacesState+CatalogView`).
    var savedCatalogViews: [SavedCatalogView] = []

    /// The settings for the current appearance. Defaults until they are loaded.
    var config = Config()

    /// Whether the system shows the dark appearance, which decides the theme the
    /// settings are read for.
    var isDark = false

    /// The colors a terminal is styled with in the appearance the app shows, once the
    /// settings were applied: the agents are told them, for the tabs no view shows
    /// (`CatalogSettings.colors`). `nil` until then.
    var windowColors: WindowColors?

    /// What the agents were told of this Mac and of the person at it
    /// (`WorkspacesState+Presence.swift`). No view shows it.
    var macFacts = MacFacts()

    /// The size the config gives the window when it opens, until the window has it.
    var windowGridToApply: WindowGrid?

    /// A divider of the selected workspace's split being dragged, laid over the
    /// split's layout until the drag ends and the agent is asked.
    var splitResize: SplitResize?

    /// Whether the person is working in the window: it is in front, and so is the app.
    /// A tab that is on screen in a window they are not working in is not being looked at.
    var isWindowActive = true

    /// The machines in the list whose agents were refused as older than this Zutto,
    /// for the alert that names them (`agentUpdateNoticeToShow`), until it is put away.
    var agentUpdateNotice: AgentUpdateNotice?

    /// Whether that alert is shown: once every machine in the list had its first answer,
    /// and from then on until it is put away (`followAgentUpdateNotice`).
    var agentUpdateNoticeIsDue = false

    /// Whether that alert was put away in this run, after which it is not shown again.
    var agentUpdateNoticeWasShown = false

    /// The rename popovers that are up, of tabs and workspaces, counted by what each
    /// renames, which have the keyboard though the window stays key (`isRenaming`).
    var renamePopovers: [RenamePopoverOwner: Int] = [:]

    /// Whether the window is the key window: no sheet or alert of it, and no other
    /// window, has the keyboard. A popover of SwiftUI's leaves it key
    /// (`renamePopovers`).
    var isWindowKey = true

    /// Whether the window is in the Dock.
    var isWindowMinimized = false

    /// Whether nothing of the window can be seen, as other windows, another space or the lock
    /// screen cover it.
    var isWindowCovered = false

    /// The window the person works in, which the menu's commands are about, or `nil` with
    /// none, as while this one is in the Dock and no other is open.
    var frontWindow: FrontWindow? = .own

    /// The sheet or alert the window has up. Kept in step by `followSheets()`; what is
    /// shown is `sheetToShow`.
    var sheetUp = SheetUp()

    /// Where the window is with closing: the question that is open, and whether the app
    /// is on its way out.
    var closing = ClosingState()

    /// Where "End All Sessions and Quit" is, while it is under way.
    var endingEverything: EndingEverything?

    /// Where the window is with the offer to copy the person's Ghostty settings.
    var ghosttyImport = GhosttyImportPhase.idle

    /// Where the window is with configuring Zutto through Claude Code.
    var claudeSkill = ClaudeSkillPhase.idle

    /// The settings window: whether it is in front, and what is changed in it.
    var settings = SettingsState()

    /// Why Zutto's config could not be opened for editing, while the window says so.
    var configOpenFailure: String?

    /// The import of Claude Code sessions running elsewhere, while it is under way: its
    /// sheet is open, or the first launch asks whether there is anything to offer.
    var claudeImport: ClaudeImport?

    /// Whether the first launch offers the import once this Mac's agent answers:
    /// with this Mac's tabs its catalog's, its agent lists the sessions to offer.
    var claudeImportOfferDue = false

    /// Whether the layout saved by the last launch has been brought back yet.
    var layoutPhase = LayoutPhase.idle

    /// The remote machines the person listed, and whether the list could be read.
    var remotes = RemotesState()

    /// The directories the person worked in lately, where a new workspace can start.
    var recentDirectories = RecentDirectoriesState()

    /// Whether Zutto's daemon, which keeps this Mac's catalog, can be used, as far
    /// as it was found out, and why not.
    var daemon = DaemonStanding.unknown

    /// The catalogs of Zutto Agent the window mirrors: with `background-sessions`,
    /// this Mac's workspaces and tabs are its agent's.
    var catalog = CatalogState()

    /// The machines logged in to from the sessions the window asked for "Log In…", by
    /// the machine whose catalog has the session and by session: the line is entered
    /// once its holder listens and its tab is attached. A machine or a session
    /// nothing waits for has no entry, and a machine's go with its catalog.
    var logIns: [CatalogMachine: [String: RemoteMachine]] = [:]

    /// The images pasted into tabs on other machines, on their way there or not sent.
    var imagePaste = ImagePasteState()

    /// What the window knows of the updater: whether a check can be asked for, and
    /// the settings it was told.
    var updates = UpdatesState()

    /// The import whose sheet is on screen (`sheetToShow`). On a first launch that also
    /// offers Ghostty's settings, the settings are asked about first.
    /// An import that still asks whether there is anything to offer has no sheet.
    var claudeImportSheet: ClaudeImport? {
        guard var claudeImport, sheetToShow == .claudeImport else {
            return nil
        }

        claudeImport.importUnavailable = claudeImportUnavailable

        return claudeImport
    }

    /// Every tab in the window, workspace by workspace.
    var allTabs: [WorkspaceTab] {
        workspaces.flatMap(\.tabs)
    }

    /// The tabs whose shells end when the app quits: those whose terminal views run
    /// them. A tab on the relay runs in a session, which outlives the app. A request
    /// to quit asks about these alone.
    var tabsThatEndWithTheApp: [WorkspaceTab.ID] {
        allTabs.filter { $0.relay == nil }.map(\.id)
    }

    /// The tabs that came back from the last launch and are finding their sessions
    /// again.
    var tabsFindingTheirSessions: Set<WorkspaceTab.ID> {
        Set(allTabs.filter { $0.relay?.phase == .rejoining }.map(\.id))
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

    /// Where the selected workspace sits in `workspaces`.
    var selectedIndex: Int? {
        workspaces.firstIndex { $0.id == selection }
    }

    var selectedWorkspace: Workspace? {
        selectedIndex.map { workspaces[$0] }
    }

    /// The lowest number no open workspace has, which the next workspace takes: the N it
    /// is called by, "Workspace N", while it has no tabs and no name. A renamed workspace
    /// keeps its number, so two workspaces never share one.
    var freeWorkspaceNumber: Int {
        let taken = Set(workspaces.map(\.number))

        return (1...).first { !taken.contains($0) } ?? 1
    }

    /// Whether the selected workspace shows its tab strip, which the settings can take
    /// away from a workspace with a single entry, a tab or a split, or from every
    /// workspace.
    var showsTabStrip: Bool {
        guard let selectedWorkspace else {
            return false
        }

        return config.tabBarVisibility.shows(tabCount: selectedWorkspace.entries.count)
    }

    /// The tabs of the selected workspace as its tab strip shows them, or `nil` while
    /// the strip does not show.
    var tabStrip: [TabStripEntry]? {
        guard showsTabStrip, let selectedWorkspace else {
            return nil
        }

        let entries = selectedWorkspace.tabStripEntries(isNumbered: config.numbersTabs, keybindings: config.keybindings)

        return arranging(entries, in: selectedWorkspace)
    }
}
