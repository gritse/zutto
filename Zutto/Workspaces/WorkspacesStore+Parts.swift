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

    /// The panes on screen, with what each shows and where.
    var shownPanes: ShownPanes? {
        observed(\.shownPanes, as: \.shownPanes)
    }

    /// What the window says in place of the selected tab's terminal, if anything.
    var selectedWorkspaceNote: WorkspaceNote? {
        observed(\.selectedWorkspaceNote, as: \.selectedWorkspaceNote)
    }

    /// What the window says over the selected tab's terminal about the images pasted
    /// into it, if anything.
    var selectedImagePasteNote: ImagePasteNote? {
        observed(\.selectedImagePasteNote, as: \.selectedImagePasteNote)
    }

    /// The selected tab, when it is a catalog's whose session ended.
    var selectedEndedTab: EndedTab? {
        observed(\.selectedEndedTab, as: \.selectedEndedTab)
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
