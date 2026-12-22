//
//  WorkspaceSidebarList.swift
//  Zutto
//

import SwiftUI

/// The sidebar's list: the groups by machine or the plain rows, with the workspaces'
/// and the empty space's menus and the drag that reorders the workspaces; the folders'
/// own drag is their rows' (`SidebarFolderRows`). It holds what
/// is up in it, a rename or icon popover, as state of its own, which goes with it when
/// the list is made anew (`SidebarListID`, set by `WorkspaceSidebar`), as the rows
/// that anchor them go: none is left open with no row, or kept as open when it is not.
struct WorkspaceSidebarList: View {
    @Bindable var store: WorkspacesStore

    /// The workspace whose rename popover is open.
    @State private var renaming: Workspace.ID?

    /// The workspace whose icon popover is open.
    @State private var choosingIcon: Workspace.ID?

    /// The folder whose rename popover is open.
    @State private var renamingFolder: WorkspaceFolder.ID?

    /// How many times a row, a workspace's or a folder's, has come on screen. The body
    /// reads it, so that the list is updated once more after each row appears, which a
    /// row's drop target needs: see `body`, `TabDropTargetModifier` and
    /// `FolderDropTargetModifier`.
    @State private var rowsShown = 0

    var body: some View {
        // For the rows' drop targets (`TabDropTargetModifier` on a workspace's row,
        // `FolderDropTargetModifier` on a folder's), which rest on behaviour that is not
        // documented, observed with lldb on macOS 27.2: the list's table takes over the
        // drag for a row whose content has a drop destination, and registers the type only
        // on a list update after the row has rendered. Without such an update, a tab
        // dropped on a workspace, or a workspace on a folder, right after launch, or right
        // after the row was added, does nothing until something else changes the list.
        // Each row that appears updates the list once. Doing it when the sidebar appears,
        // or at once in a task, is too early. Should a later SwiftUI change this, the drop
        // itself stops working, not only the highlight: re-run the manual cases T-39,
        // T-58, T-59 and J-37 after every macOS update.
        let _ = rowsShown

        List(selection: $store.selection) {
            if store.isSidebarGrouped {
                ForEach(store.sidebarSections) { section in
                    Section(isExpanded: $store[isExpanded: section.id]) {
                        rows(of: section)
                    } header: {
                        MachineHeader(
                            section: section,
                            send: { store.send(.machine(section.id, $0)) },
                            drop: { ids in
                                let place = SidebarPlace(section: section.id, before: section.items.first?.id)

                                store.send(.sidebarItemsMoved(ids.map(SidebarRowID.workspace), to: place))
                            }
                        )
                        // The headers too: every group can be collapsed, which
                        // leaves the list without a row.
                        .listRefusesKeyboard()
                    }
                    // Shown on the header while the pointer is over the group: a
                    // workspace on the group's machine, as the header's menu offers it,
                    // and like it not for a machine the list does not have.
                    .sectionActions {
                        if section.takesNewFolders {
                            Button("New Folder…", systemImage: "folder.badge.plus") {
                                store.send(.machine(section.id, .newFolderRequested))
                            }
                            .imageScale(.large)
                        }

                        if section.takesNewWorkspaces {
                            Button("New Workspace", systemImage: "plus.circle") {
                                store.send(.machine(section.id, .newWorkspace))
                            }
                            .imageScale(.large)
                        }
                    }
                }
            } else if let everything = store.sidebarSections.first {
                rows(of: everything)
            }
        }
        .contextMenu(forSelectionType: Workspace.ID.self) { ids in
            if let id = ids.first {
                WorkspaceContextMenu(
                    folders: store.folderMenus[id],
                    rename: { renaming = id },
                    changeIcon: { choosingIcon = id },
                    send: { store.send(.workspace(id, $0)) }
                )
            } else if store.offersNewFolderInEmptySpace {
                // The plain sidebar has no group header to offer it on.
                Button("New Folder…") {
                    store.send(.machine(.thisMac, .newFolderRequested))
                }
            }
        } primaryAction: { ids in
            // A double-click on a row.
            renaming = ids.first
        }
        // A dragged workspace carries its id, which a folder's row and a group's header
        // take (`FolderDropTargetModifier`, `HeaderDropTargetModifier`). Inside the
        // reorder container, not after it as the tab strip has it: observed on macOS
        // 27.2, a `List` whose drag container is outside its reorder container still
        // draws the drop line, but never reports the move.
        .workspaceDragContainer()
        // An item can be dropped among other rows than its own, the loose ones, another
        // folder's or another group's: the reducer says what moves, told which rows the
        // drop was among. A workspace of the group's machine lands there, into a folder,
        // out of one or from one to another; one of another machine moves nothing.
        .reorderContainer(for: Workspace.self, in: SidebarRowsID.self) { difference in
            let rows = difference.destination.collectionID
            var place = SidebarPlace(section: rows.section, folder: rows.folder)

            if case .before(let target) = difference.destination.position {
                place.before = .workspace(target)
            }

            store.send(.sidebarItemsMoved(difference.sources.map(SidebarRowID.workspace), to: place))
        }
    }

    /// The rows of one group: its loose workspaces, then its folders with theirs.
    /// Always these two parts, also with no folder, so that a group's structure is the
    /// same whatever it holds; a folder that comes or goes makes the whole list anew
    /// (`SidebarListID`).
    @ViewBuilder private func rows(of section: SidebarSection) -> some View {
        workspaceRows(section.workspaces, rows: SidebarRowsID(section: section.id))

        SidebarFolderRows(
            folders: section.folders,
            isExpanded: { $store[isFolderExpanded: $0] },
            isRenaming: { $renamingFolder[is: $0] },
            send: { store.send(.folder($0, $1)) },
            move: { store.send(.sidebarItemsMoved($0, to: $1)) },
            rowAppeared: { rowsShown += 1 }
        ) { folder in
            workspaceRows(folder.workspaces, rows: SidebarRowsID(section: section.id, folder: folder.id.folder))
        }
    }

    /// The rows of some workspaces, which can be dragged among themselves and to the
    /// other rows of their group: into a folder, out of one or from one to another.
    private func workspaceRows(_ workspaces: [Workspace], rows: SidebarRowsID) -> some View {
        SidebarWorkspaceRows(
            workspaces: workspaces,
            rows: rows,
            workspaceTitle: store.config.workspaceTitle,
            tabDropTargets: store.tabDropTargets,
            renaming: $renaming,
            choosingIcon: $choosingIcon,
            rowAppeared: { rowsShown += 1 },
            send: { store.send(.workspace($0, $1)) }
        )
    }
}

#Preview {
    WorkspaceSidebarList(store: .preview())
        .frame(width: 220, height: 300)
}
