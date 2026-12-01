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
/// Tabs dragged from the tab strip can be dropped on it, to move them to the workspace.
/// While one is over the row, the whole row is highlighted.
struct WorkspaceRow: View {
    let workspace: Workspace

    /// What the workspace is called after while the person has not named it: what its
    /// first tab shows, or the directory that tab's shell is in.
    var workspaceTitle = WorkspaceTitle.tab

    /// Whether tabs dragged from the tab strip can be dropped on the row.
    var takesTabs = false

    @Binding var isRenaming: Bool

    /// Whether the popover that changes the icon is open.
    @Binding var isChoosingIcon: Bool

    /// Takes what the person does to the workspace: a new name, an icon, a colour, a
    /// request to close it, tabs dropped on it.
    let send: (WorkspaceAction) -> Void

    /// Whether a dragged tab is over the row, as its drop destination tells.
    @State private var isTabOver = false

    /// How much taller the row is than a plain sidebar row, to make it an easier target.
    private static let extraHeight: CGFloat = 6

    /// Whether the row shows that a tab dropped now would move here.
    private var isHighlighted: Bool {
        takesTabs && isTabOver
    }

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
                        chooseIcon: { send(.iconPicked($0)) },
                        chooseColor: { send(.colorPicked($0)) },
                        reset: { send(.iconReset) }
                    )
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Self.extraHeight / 2)
        // On the highlight, the label turns white as on the sidebar's own. A selected row
        // keeps what the sidebar gives it.
        .transformEnvironment(\.backgroundProminence) { prominence in
            if isHighlighted {
                prominence = .increased
            }
        }
        .background {
            if isHighlighted {
                TabDropHighlight()
            }
        }
        // The whole row, not only its label, takes the tabs.
        .tabDropDestinationWhereAvailable(isEnabled: takesTabs, isTargeted: $isTabOver) {
            send(.tabsDropped($0))
        }
        // The system's own count for a row, gray, in the bold Mail has its unread count in.
        .badge(workspace.needsInputCount.map { Text($0, format: .number).bold() })
        // Anywhere on the row's highlight, not only over what the row shows.
        .onRowMiddleClick {
            send(.closeRequested)
        }
        .popover(isPresented: $isRenaming, arrowEdge: .trailing) {
            RenamePopover(
                text: workspace.name ?? "",
                placeholder: workspace.automaticName(following: workspaceTitle)
            ) {
                send(.rename($0))
            }
            .onDisappear {
                send(.renameEnded)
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

#Preview("Taking tabs") {
    List {
        WorkspaceRow(
            workspace: .sample(tabs: [1, 2], selected: 1),
            takesTabs: true,
            isRenaming: .constant(false),
            isChoosingIcon: .constant(false),
            send: { _ in }
        )
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 80)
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
