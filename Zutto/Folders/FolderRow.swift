//
//  FolderRow.swift
//  Zutto
//

import SwiftUI

/// A folder's row in the sidebar, the label of its disclosure group: a grey folder and
/// its name in a workspace's row's text, at a workspace's row's height. While it is
/// collapsed, its workspaces' most urgent dot is on the folder and the sum of their
/// counts is where a workspace's row has its own. A click anywhere on it collapses or
/// expands it; it is never selected, and leaves the keyboard with the terminal. A
/// right-click offers its own menu (`FolderContextMenu`), and Rename… a popover beside
/// the row, as a workspace's does. The row drags the folder among its group's folders
/// (`SidebarFolderRows`). A workspace dragged onto it becomes its last. A drag
/// that reaches a collapsed folder's row may open it: the list's outline expands the
/// item a drop lands on, and one a drag rests on, and writes `isExpanded` (observed on
/// macOS 27.2: `NSOutlineView`'s own expansion), which is kept.
///
/// Collapsed and expanded, with a dot or without, differ only in values: the row has
/// one structure, which a list may change in place.
struct FolderRow: View {
    let folder: SidebarFolder

    /// Whether the rename popover is up.
    @Binding var isRenaming: Bool

    /// Takes what the person does to the folder.
    let send: (FolderAction) -> Void

    /// Takes the workspaces dropped on the row.
    let drop: ([Workspace.ID]) -> Void

    /// Whether VoiceOver's cursor is on the folder's name.
    @AccessibilityFocusState private var hasVoiceOver: Bool

    var body: some View {
        Label {
            Text(folder.name)
                .lineLimit(1)
        } icon: {
            FolderIcon(signal: folder.signal)
        }
        .sidebarRowStyle(count: folder.needsInputCount)
        // A workspace dragged in the sidebar becomes its last, while its agent answers.
        .workspaceDropTarget(isEnabled: folder.canChange, drop: drop)
        // Anywhere on the row, not only over its name.
        .contentShape(.rect)
        .gesture(TapGesture().onEnded { send(.setExpanded(!folder.isExpanded)) })
        .selectionDisabled()
        .listRefusesKeyboard()
        .contextMenu {
            FolderContextMenu(folder: folder, rename: { isRenaming = true }, send: send)
        }
        // On the folder's name inside its row, where VoiceOver's shortcut menu is this
        // menu too; on the row itself VoiceOver opens the list's menu.
        .accessibilityActions {
            FolderAccessibilityActions(folder: folder, rename: { isRenaming = true }, send: send) {
                // VoiceOver's cursor stays with the row's old place as the list moves
                // the row: back to this folder on the main actor's next turn, seen to
                // be late enough on macOS 27.2 (J-50).
                Task { hasVoiceOver = true }
            }
        }
        .accessibilityFocused($hasVoiceOver)
        .popover(isPresented: $isRenaming, arrowEdge: .trailing) {
            RenamePopover(text: folder.name, placeholder: folder.name) {
                send(.rename($0))
            }
            .onAppear {
                send(.renameBegan)
            }
            .onDisappear {
                send(.renameEnded)
            }
        }
    }
}

#Preview {
    List {
        FolderRow(folder: .sample(), isRenaming: .constant(false), send: { _ in }, drop: { _ in })
        FolderRow(folder: .sample(showing: [.needsInput, .needsInput], isExpanded: false), isRenaming: .constant(false), send: { _ in }, drop: { _ in })
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 120)
}
