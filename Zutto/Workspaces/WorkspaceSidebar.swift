//
//  WorkspaceSidebar.swift
//  Zutto
//

import SwiftUI

/// The list of a window's workspaces, with a button to add one.
///
/// Once the person lists a machine, the workspaces are grouped by the machine they
/// are on, this Mac first, each group under a header that names it. A group can be
/// collapsed to its header, with the control the header shows under the pointer,
/// beside a "+" that adds a workspace on the group's machine.
/// Without a machine, the list is plain. Either way a workspace can be dragged to
/// another place among those of its own machine, and nowhere else.
///
/// The list takes no keyboard focus: a click in it, on a row or beside one, leaves the
/// keyboard with the terminal, as a click in Mail's sidebar leaves it with the messages.
struct WorkspaceSidebar: View {
    @Bindable var store: WorkspacesStore

    /// The workspace whose rename popover is open.
    @State private var renaming: Workspace.ID?

    /// The workspace whose icon popover is open.
    @State private var choosingIcon: Workspace.ID?

    /// How many times a row has come on screen. The body reads it, so that the list is
    /// updated once more after each row appears, which a row's drop target needs: see
    /// `body` and `TabDropTargetModifier`.
    @State private var rowsShown = 0

    var body: some View {
        // For the rows' drop targets (`TabDropTargetModifier`), which rest on behaviour that
        // is not documented, observed with lldb on macOS 27.2: the list's table takes over
        // the drag for a row whose content has a drop destination, and registers the type
        // only on a list update after the row has rendered. Without such an update, a tab
        // dropped on a workspace right after launch, or right after the workspace was
        // added, does nothing until something else changes the list. Each row that appears
        // updates the list once. Doing it when the sidebar appears, or at once in a task,
        // is too early. Should a later SwiftUI change this, the drop itself stops working,
        // not only the highlight: re-run the manual cases T-39, T-58 and T-59 after every
        // macOS update.
        let _ = rowsShown

        List(selection: $store.selection) {
            if store.isSidebarGrouped {
                ForEach(store.sidebarSections) { section in
                    Section(isExpanded: $store[isExpanded: section.id]) {
                        rows(of: section)
                    } header: {
                        MachineHeader(section: section) { action in
                            store.send(.machine(section.id, action))
                        }
                        // The headers too: every group can be collapsed, which
                        // leaves the list without a row.
                        .listRefusesKeyboard()
                    }
                    // Shown on the header while the pointer is over the group: a
                    // workspace on the group's machine, as the header's menu offers it,
                    // and like it not for a machine the list does not have.
                    .sectionActions {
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
                Button("Rename…") {
                    renaming = id
                }

                Button("Change Icon…") {
                    choosingIcon = id
                }

                Button("Close Workspace") {
                    store.send(.workspace(id, .closeRequested))
                }
            }
        } primaryAction: { ids in
            // A double-click on a row.
            renaming = ids.first
        }
        // An item can be dropped into another section than its own: whether that moves
        // anything is for the reducer to say, told which section the drop was in.
        .reorderContainer(for: Workspace.self, in: SidebarSection.ID.self) { difference in
            let section = difference.destination.collectionID

            switch difference.destination.position {
            case .before(let target):
                store.send(.moveWorkspaces(difference.sources, before: target, in: section))

            case .end:
                store.send(.moveWorkspaces(difference.sources, before: nil, in: section))
            }
        }
        .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 320)
        // The button that adds a workspace is in the toolbar when the window has one, and
        // at the bottom of the sidebar when it has none, which keeps the title bar slim.
        .toolbar {
            if store.config.showsToolbar {
                ToolbarItem {
                    ToolbarNewWorkspaceButton(
                        machines: store.machinesOffered,
                        canAdd: store.canAddWorkspace,
                        add: { store.send(.addWorkspace) },
                        addOn: { store.send(.machine($0, .newWorkspace)) }
                    )
                }
            }
        }
        .safeAreaBar(edge: .bottom, alignment: .leading) {
            VStack(alignment: .leading, spacing: 0) {
                if store.showsSetAsideNote {
                    SetAsideNote { store.send(.setAsideNoteDismissed) }
                }

                SidebarBottomBar(
                    showsNewWorkspaceButton: !store.config.showsToolbar,
                    notice: store.remotesNotice,
                    canAdd: store.canAddWorkspace,
                    add: { store.send(.addWorkspace) }
                )
            }
        }
    }

    /// The rows of one group's workspaces.
    private func rows(of section: SidebarSection) -> some View {
        SidebarWorkspaceRows(
            workspaces: section.workspaces,
            section: section.id,
            workspaceTitle: store.config.workspaceTitle,
            tabDropTargets: store.tabDropTargets,
            renaming: $renaming,
            choosingIcon: $choosingIcon,
            rowAppeared: { rowsShown += 1 },
            send: { store.send(.workspace($0, $1)) }
        )
    }
}

#Preview("No machines") {
    WorkspaceSidebar(store: .preview())
        .frame(width: 220, height: 300)
}

#Preview("Grouped by machine") {
    WorkspaceSidebar(store: .preview(machines: [.sample(name: "Playground"), .sample(name: "Attic", destination: "attic")]))
        .listStyle(.sidebar)
        .frame(width: 220, height: 300)
}
