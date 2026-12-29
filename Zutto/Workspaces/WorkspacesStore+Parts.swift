//
//  WorkspacesStore+Parts.swift
//  Zutto
//

import SidebarOutline

// The parts of the state the views show, each as a property that is observed on its
// own: a view that reads `selectedWorkspace` draws again when that workspace changes,
// and not when a tab in another workspace reports a new title.

extension WorkspacesStore {
    /// The window's workspaces, as the sidebar lists them.
    var workspaces: [Workspace] {
        observed(\.workspaces, as: \.workspaces)
    }

    /// The workspace the window shows beside the sidebar.
    var selectedWorkspace: Workspace? {
        observed(\.selectedWorkspace, as: \.selectedWorkspace)
    }

    /// The rows of the sidebar: its groups under their headers, or, for a sidebar that does
    /// not group, This Mac's rows.
    var sidebarNodes: [OutlineNode<SidebarRow>] {
        observed(\.sidebarNodes, as: \.sidebarNodes)
    }

    /// Where a drag in the sidebar may land.
    var sidebarDropRule: SidebarDropRule {
        observed(\.sidebarDropRule, as: \.sidebarDropRule)
    }

    /// Whether the plain sidebar offers New Folder… on its empty space.
    var offersNewFolderInEmptySpace: Bool {
        observed(\.offersNewFolderInEmptySpace, as: \.offersNewFolderInEmptySpace)
    }

    /// What each catalog's workspace in sight offers of folders in its menu.
    var folderMenus: [Workspace.ID: WorkspaceFolderMenu] {
        observed(\.folderMenus, as: \.folderMenus)
    }

    /// The machines a workspace can be made on.
    var machinesOffered: [RemoteMachine] {
        observed(\.machinesOffered, as: \.machinesOffered)
    }

    /// The recent directories, as the "+" and the File menu show them.
    var recentDirectoryItems: [RecentDirectoryItem] {
        observed(\.recentDirectoryItems, as: \.recentDirectoryItems)
    }

    /// Whether there are recent directories, shown or not, for Clear Menu to forget.
    var hasRecentDirectories: Bool {
        !observed(\.recentDirectories.entries.isEmpty, as: \.hasRecentDirectories)
    }

    /// Whether the person can be asked for a directory on this Mac now.
    var canChooseDirectory: Bool {
        observed(\.canChooseDirectory, as: \.canChooseDirectory)
    }

    /// Whether a workspace that names no machine can be made where the selected one is.
    var canAddWorkspace: Bool {
        observed(\.canAddWorkspace, as: \.canAddWorkspace)
    }

    /// Whether the sidebar says that this Mac's workspaces of the old view are kept aside.
    var showsSetAsideNote: Bool {
        observed(\.showsSetAsideNote, as: \.showsSetAsideNote)
    }

    /// What is wrong with `remotes.json`, or `nil` when nothing is.
    var remotesNotice: RemotesNotice? {
        observed(\.remotesNotice, as: \.remotesNotice)
    }

    /// Whether the focused tab is a pane of a split, which "Close Pane" closes alone.
    var closesAPane: Bool {
        observed(\.closesAPane, as: \.closesAPane)
    }

    /// What the strip's Merge with ▸ calls each entry.
    var tabStripMergeTargets: [TabStripMergeTarget] {
        observed(\.tabStripMergeTargets, as: \.tabStripMergeTargets)
    }

    /// What is said over the whole pane area, in place of every pane, if anything.
    var areaNote: WorkspaceNote? {
        observed(\.areaNote, as: \.areaNote)
    }

    /// The panes on screen, with what each shows and where.
    var shownPanes: ShownPanes? {
        observed(\.shownPanes, as: \.shownPanes)
    }

    /// What the window says about this Mac's agent in place of a terminal, if anything.
    var catalogNote: CatalogNote? {
        observed(\.catalogNote, as: \.catalogNote)
    }

    /// Whether that note takes the place of the terminal, or is a bar above it.
    var catalogNoteFillsTheWindow: Bool {
        observed(\.catalogNoteFillsTheWindow, as: \.catalogNoteFillsTheWindow)
    }

    /// The workspaces a dragged tab can be dropped on.
    var tabDropTargets: Set<Workspace.ID> {
        observed(\.tabDropTargets, as: \.tabDropTargets)
    }

    /// The settings for the current appearance.
    var config: Config {
        observed(\.config, as: \.config)
    }

    /// The size the config gives the window when it opens, until the window has it.
    var windowGridToApply: WindowGrid? {
        observed(\.windowGridToApply, as: \.windowGridToApply)
    }

    /// The tabs of the selected workspace as its tab strip shows them, or `nil` while
    /// the strip does not show.
    var tabStrip: [TabStripEntry]? {
        observed(\.tabStrip, as: \.tabStrip)
    }
}
