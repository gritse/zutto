//
//  WorkspaceSidebar.swift
//  Zutto
//

import SwiftUI

/// The list of a window's workspaces, with a button to add one.
///
/// Once the person lists a machine, the workspaces are grouped by the machine they
/// are on, this Mac first, each group under a header that names it. A group can be
/// collapsed to its header, with the arrow the header shows under the pointer, beside
/// buttons that add a folder and a workspace on the group's machine.
/// Without a machine, the list is plain. Either way a group has its workspaces and
/// folders (0.1.6) in one order, which the person makes by dragging: a workspace or a
/// folder to any place among the others, and a workspace into a folder or out of one. A
/// folder's row collapses or expands it with a click, and its menu moves it one place up
/// or down. A drop in another machine's group moves nothing (`SidebarDropRule`).
///
/// The list takes no keyboard focus: a click in it, on a row or beside one, leaves the
/// keyboard with the terminal, as a click in Mail's sidebar leaves it with the messages.
struct WorkspaceSidebar: View {
    /// The least width of the sidebar at which the toolbar has room for the "+" with its
    /// arrow, beside the window's buttons and the sidebar's. In a narrower one it would
    /// take the whole button away.
    private static let widthForArrow: CGFloat = 230

    @Bindable var store: WorkspacesStore

    @State private var hasRoomForArrow = true

    var body: some View {
        WorkspaceSidebarList(store: store)
            .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 320)
            // The button that adds a workspace is in the toolbar when the window has one,
            // and at the bottom of the sidebar when it has none, which keeps the title bar
            // slim.
            .toolbar {
                if store.config.showsToolbar {
                    // Two items, as the toolbar does not measure one anew whose arrow comes
                    // back.
                    if hasRoomForArrow {
                        ToolbarItem { newWorkspaceButton(showsArrow: true) }
                    } else {
                        ToolbarItem { newWorkspaceButton(showsArrow: false) }
                    }
                }
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= Self.widthForArrow } action: { hasRoom in
                hasRoomForArrow = hasRoom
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

    private func newWorkspaceButton(showsArrow: Bool) -> some View {
        ToolbarNewWorkspaceButton(
            machines: store.machinesOffered,
            recents: store.recentDirectoryItems,
            canAdd: store.canAddWorkspace,
            canChooseDirectory: store.canChooseDirectory,
            showsArrow: showsArrow,
            send: { store.send($0.action) }
        )
    }
}

private extension NewWorkspaceChoice {
    /// What it is for the window.
    var action: WorkspacesAction {
        switch self {
        case .whereSelected: .addWorkspace
        case .on(let section): .machine(section, .newWorkspace)
        case .inRecent(let directory): .recentDirectories(.chosen(directory))
        case .inOther: .recentDirectories(.chooseRequested)
        }
    }
}

#Preview("No machines") {
    WorkspaceSidebar(store: .preview())
        .frame(width: 220, height: 300)
}

#Preview("Grouped by machine") {
    WorkspaceSidebar(store: .preview(machines: [.sample(name: "Playground"), .sample(name: "Attic", destination: "attic")]))
        .frame(width: 220, height: 300)
}
