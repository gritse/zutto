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
/// Without a machine, the list is plain. Either way a group lists its loose workspaces
/// first, then its folders, each a row that a click collapses or expands, with its
/// workspaces under it (0.1.6). A workspace can be dragged to another place in its
/// group: among the loose ones, between a folder's rows, or onto a folder's row, which
/// takes it as its last, so into a folder, out of one or from one to another; and,
/// while the group has no loose workspace, onto the group's header, which makes it a
/// loose one. A folder can be dragged among its group's folders, or moved one place up
/// or down by its menu. A drop in another machine's group moves nothing.
///
/// The list takes no keyboard focus: a click in it, on a row or beside one, leaves the
/// keyboard with the terminal, as a click in Mail's sidebar leaves it with the messages.
struct WorkspaceSidebar: View {
    @Bindable var store: WorkspacesStore

    var body: some View {
        // A new list when it turns from plain to grouped or back, or a folder comes or
        // goes: the outline leaves stray rows and headers behind otherwise. Its popovers
        // go with it.
        WorkspaceSidebarList(store: store)
            .id(store.sidebarListID)
            .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 320)
            // The button that adds a workspace is in the toolbar when the window has one,
            // and at the bottom of the sidebar when it has none, which keeps the title bar
            // slim.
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
