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

    @Binding var isRenaming: Bool

    let rename: (String) -> Void

    /// Called when the rename popover has gone away, however it ended.
    let renameEnded: () -> Void

    let close: () -> Void

    /// How much taller the row is than a plain sidebar row, to make it an easier target.
    private static let extraHeight: CGFloat = 6

    var body: some View {
        Label {
            Text(workspace.displayName)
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
            RenamePopover(text: workspace.displayName, placeholder: workspace.title, commit: rename)
                .onDisappear(perform: renameEnded)
        }
    }
}

#Preview("Named") {
    WorkspaceRow(
        workspace: Workspace(id: 1, number: 1, name: "Build server"),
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
        isRenaming: .constant(true),
        rename: { _ in },
        renameEnded: {},
        close: {}
    )
    .padding()
    .frame(width: 220, height: 120, alignment: .top)
}
