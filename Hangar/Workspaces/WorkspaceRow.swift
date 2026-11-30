//
//  WorkspaceRow.swift
//  Hangar
//

import SwiftUI

/// One workspace in the sidebar. A middle click on the row closes it. Renaming it and
/// changing its icon happen in popovers next to the row. Its icon is the one the person
/// chose, or else says whether Claude Code runs in it, with the
/// most urgent signal among its tabs as a dot on the corner. The number of its tabs that
/// need the person is at the trailing edge, where Mail has its count of unread messages.
struct WorkspaceRow: View {
    let workspace: Workspace

    /// What the workspace is called after while the person has not named it: what its
    /// first tab shows, or the directory that tab's shell is in.
    var workspaceTitle = WorkspaceTitle.tab

    @Binding var isRenaming: Bool

    /// Whether the popover that changes the icon is open.
    @Binding var isChoosingIcon: Bool

    /// Takes what the person does to the workspace: a new name, an icon, a colour, a
    /// request to close it.
    let send: (WorkspacesAction) -> Void

    /// How much taller the row is than a plain sidebar row, to make it an easier target.
    private static let extraHeight: CGFloat = 6

    var body: some View {
        Label {
            // A directory with its path loses its start where it does not fit, not its end.
            Text(workspace.displayName(following: workspaceTitle))
                .lineLimit(1)
                .truncationMode(workspace.isCalledAfterPath(following: workspaceTitle) ? .head : .tail)
        } icon: {
            WorkspaceIcon(kind: workspace.iconKind, color: workspace.color, signal: workspace.signal)
                .popover(isPresented: $isChoosingIcon, arrowEdge: .trailing) {
                    WorkspaceIconPopover(
                        icon: workspace.icon,
                        color: workspace.color,
                        chooseIcon: { send(.setWorkspaceIcon(workspace.id, $0)) },
                        chooseColor: { send(.setWorkspaceColor(workspace.id, $0)) },
                        reset: { send(.resetWorkspaceIcon(workspace.id)) }
                    )
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Self.extraHeight / 2)
        // The system's own count for a row, gray, in the bold Mail has its unread count in.
        .badge(workspace.needsInputCount.map { Text($0, format: .number).bold() })
        // Anywhere on the row's highlight, not only over what the row shows.
        .onRowMiddleClick {
            send(.requestCloseWorkspace(workspace.id))
        }
        .popover(isPresented: $isRenaming, arrowEdge: .trailing) {
            RenamePopover(
                text: workspace.name ?? "",
                placeholder: workspace.automaticName(following: workspaceTitle)
            ) {
                send(.renameWorkspace(workspace.id, $0))
            }
            // The keyboard goes back to the terminal, however the renaming ended.
            .onDisappear {
                send(.focusTerminal)
            }
        }
    }
}

#Preview("Named") {
    WorkspaceRow(
        workspace: Workspace(id: 1, number: 1, name: "Build server"),
        isRenaming: .constant(false),
        isChoosingIcon: .constant(false),
        send: { _ in }
    )
    .padding()
    .frame(width: 220)
}

#Preview("Signals") {
    let workspaces = [
        Workspace.sample(id: 1, showing: [.working, .finished]),
        Workspace.sample(id: 2, showing: [.needsInput, .needsInput, .working]),
        Workspace.sample(id: 3, showing: [.finished, .idle]),
        Workspace.sample(id: 4, showing: [.failed]),
        Workspace.sample(id: 5, showing: [.idle]),
        Workspace.sample(id: 6, tabs: [1], selected: 1),
    ]

    List(selection: .constant(Workspace.ID?.some(1))) {
        ForEach(workspaces) { workspace in
            WorkspaceRow(
                workspace: workspace,
                isRenaming: .constant(false),
                isChoosingIcon: .constant(false),
                send: { _ in }
            )
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 280)
}

#Preview("Choosing an icon") {
    var workspace = Workspace.sample(tabs: [1], selected: 1)

    workspace.name = "Build server"
    workspace.icon = WorkspaceIconChoice(symbol: "hammer")
    workspace.color = .orange

    return WorkspaceRow(
        workspace: workspace,
        isRenaming: .constant(false),
        isChoosingIcon: .constant(true),
        send: { _ in }
    )
    .padding()
    .frame(width: 220, height: 320, alignment: .top)
}

#Preview("Renaming") {
    WorkspaceRow(workspace: .sample(), isRenaming: .constant(true), isChoosingIcon: .constant(false), send: { _ in })
        .padding()
        .frame(width: 220, height: 120, alignment: .top)
}
