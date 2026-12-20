//
//  WorkspacesStore+Parts.swift
//  Zutto
//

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

    /// Whether the sidebar groups the workspaces by machine.
    var isSidebarGrouped: Bool {
        observed(\.isSidebarGrouped, as: \.isSidebarGrouped)
    }

    /// The sidebar's groups of workspaces, one for this Mac and one for each machine.
    /// A sidebar that does not group shows the first, which holds every workspace
    /// in sight.
    var sidebarSections: [SidebarSection] {
        observed(\.sidebarSections, as: \.sidebarSections)
    }

    /// The groups of the sidebar that are collapsed.
    var collapsedSections: Set<SidebarSection.ID> {
        observed(\.collapsedSections, as: \.collapsedSections)
    }

    /// The folders of the sidebar that are collapsed.
    var collapsedFolders: Set<WorkspaceFolder.ID> {
        observed(\.collapsedFolders, as: \.collapsedFolders)
    }

    /// What the sidebar's list is made anew for.
    var sidebarListID: SidebarListID {
        observed(\.sidebarListID, as: \.sidebarListID)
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
