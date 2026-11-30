//
//  WorkspaceRow.swift
//  Hangar
//

import SwiftUI

/// One workspace in the sidebar. A middle click on the row closes it. Renaming it happens
/// in a popover next to the row. Its icon says whether Claude Code runs in it, with the
/// most urgent signal among its tabs as a dot on the corner. The number of its tabs that
/// need the person is at the trailing edge, where Mail has its count of unread messages.
struct WorkspaceRow: View {
    let workspace: Workspace

    /// What the workspace is called: the person's name for it, or else its automatic name.
    let name: String

    /// What it is called while the person has not named it, shown in the empty rename field.
    let automaticName: String

    /// Whether a name that does not fit loses its start, as a directory should, and not its end.
    var truncatesAtStart = false

    @Binding var isRenaming: Bool

    let rename: (String) -> Void

    /// Called when the rename popover has gone away, however it ended.
    let renameEnded: () -> Void

    let close: () -> Void

    /// How much taller the row is than a plain sidebar row, to make it an easier target.
    private static let extraHeight: CGFloat = 6

    var body: some View {
        Label {
            Text(name)
                .lineLimit(1)
                .truncationMode(truncatesAtStart ? .head : .tail)
        } icon: {
            WorkspaceIcon(isRunningClaudeCode: workspace.isRunningClaudeCode, signal: workspace.signal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Self.extraHeight / 2)
        // The system's own count for a row, gray, in the bold Mail has its unread count in.
        .badge(workspace.needsInputCount.map { Text($0, format: .number).bold() })
        // Anywhere on the row's highlight, not only over what the row shows.
        .onRowMiddleClick(perform: close)
        .popover(isPresented: $isRenaming, arrowEdge: .trailing) {
            RenamePopover(text: workspace.name ?? "", placeholder: automaticName, commit: rename)
                .onDisappear(perform: renameEnded)
        }
    }
}

#Preview("Named") {
    WorkspaceRow(
        workspace: Workspace(id: 1, number: 1, name: "Build server"),
        name: "Build server",
        automaticName: "Workspace 1",
        isRenaming: .constant(false),
        rename: { _ in },
        renameEnded: {},
        close: {}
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
                name: workspace.displayName(following: .tab),
                automaticName: workspace.automaticName(following: .tab),
                isRenaming: .constant(false),
                rename: { _ in },
                renameEnded: {},
                close: {}
            )
        }
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 280)
}

#Preview("Renaming") {
    WorkspaceRow(
        workspace: .sample(),
        name: "Workspace 1",
        automaticName: "Workspace 1",
        isRenaming: .constant(true),
        rename: { _ in },
        renameEnded: {},
        close: {}
    )
    .padding()
    .frame(width: 220, height: 120, alignment: .top)
}
