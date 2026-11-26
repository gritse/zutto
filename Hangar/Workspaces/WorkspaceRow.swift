//
//  WorkspaceRow.swift
//  Hangar
//

import SwiftUI

/// One workspace in the sidebar, with a close button at its trailing edge while the pointer
/// is over the row. A middle click on the row closes it too. Renaming it happens in a
/// popover next to the row. In front of the close button, a workspace has the mark of a
/// tab that asks for attention and the mark of Claude Code running in one of its tabs.
struct WorkspaceRow: View {
    let workspace: Workspace

    @Binding var isRenaming: Bool

    let rename: (String) -> Void

    /// Called when the rename popover has gone away, however it ended.
    let renameEnded: () -> Void

    let close: () -> Void

    @State private var isHovered = false

    /// How much taller the row is than a plain sidebar row, to make it an easier target.
    private static let extraHeight: CGFloat = 6

    var body: some View {
        HStack(spacing: 4) {
            Label(workspace.displayName, systemImage: "terminal")
                .frame(maxWidth: .infinity, alignment: .leading)

            if let attention = workspace.attention {
                AttentionMark(attention: attention)
            }

            if workspace.isRunningClaudeCode {
                ClaudeCodeMark(isWorking: workspace.isClaudeCodeWorking)
            }

            WorkspaceCloseButton(action: close)
                .opacity(isHovered ? 1 : 0)
        }
        .padding(.vertical, Self.extraHeight / 2)
        // Anywhere on the row's highlight, not only over what the row shows.
        .onRowPointer(hover: { isHovered = $0 }, middleClick: close)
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

#Preview("Running Claude Code") {
    WorkspaceRow(
        workspace: .sample(tabs: [1, 2], selected: 1, claudeCode: [2]),
        isRenaming: .constant(false),
        rename: { _ in },
        renameEnded: {},
        close: {}
    )
    .padding()
    .frame(width: 220)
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
