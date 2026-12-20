//
//  FolderRow.swift
//  Zutto
//

import SwiftUI

/// A folder's row in the sidebar, the label of its disclosure group: a grey folder and
/// its name in a workspace's row's text, at a workspace's row's height. While it is
/// collapsed, its workspaces' most urgent dot is on the folder and the sum of their
/// counts is where a workspace's row has its own. A click anywhere on it collapses or
/// expands it; it is never selected, and leaves the keyboard with the terminal.
///
/// Collapsed and expanded, with a dot or without, differ only in values: the row has
/// one structure, which a list may change in place.
struct FolderRow: View {
    let folder: SidebarFolder

    /// Takes what the person does to the folder.
    let send: (FolderAction) -> Void

    /// As much as a workspace's row adds to a plain sidebar row (`WorkspaceRow`).
    private static let extraHeight: CGFloat = 6

    var body: some View {
        Label {
            Text(folder.name)
                .lineLimit(1)
        } icon: {
            FolderIcon(signal: folder.signal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Self.extraHeight / 2)
        .badge(folder.needsInputCount.map { Text($0, format: .number).bold() })
        // Anywhere on the row, not only over its name.
        .contentShape(.rect)
        .gesture(TapGesture().onEnded { send(.setExpanded(!folder.isExpanded)) })
        .selectionDisabled()
        .listRefusesKeyboard()
    }
}

#Preview {
    List {
        FolderRow(folder: SidebarFolder(id: WorkspaceFolder.sample().id, name: "Infra", workspaces: [], isExpanded: true), send: { _ in })
        FolderRow(
            folder: SidebarFolder(
                id: WorkspaceFolder.sample(id: "8E0F1A2B-3C4D-4E5F-8A6B-7C8D9E0F1A2B").id,
                name: "Experiments",
                workspaces: [.sample(id: 1, showing: [.needsInput, .needsInput])],
                isExpanded: false
            ),
            send: { _ in }
        )
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 120)
}
