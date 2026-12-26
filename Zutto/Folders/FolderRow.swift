//
//  FolderRow.swift
//  Zutto
//

import SwiftUI

/// A folder's row in the sidebar: a grey folder and its name in a workspace's row's text, at
/// a workspace's row's height. While it is collapsed, the most urgent dot of the workspaces
/// in it is on the folder and the sum of their counts is where a workspace's row has its
/// own. Its menu, its popover, the button that shows in place of the count while the pointer
/// is on it (`SidebarRowActions`), the click that collapses or expands it and what is
/// dropped on it are the outline's (`WorkspaceSidebarList`).
struct FolderRow: View {
    let folder: SidebarFolder

    /// Opens the rename popover.
    let rename: () -> Void

    /// Takes what the person does to the folder with VoiceOver.
    let send: (FolderAction) -> Void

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
        .contentShape(.rect)
        .accessibilityActions {
            FolderAccessibilityActions(folder: folder, rename: rename, send: send) {
                // VoiceOver's cursor stays with the row's old place as the outline moves
                // the row: back to this folder on the main actor's next turn, seen to
                // be late enough on macOS 27.2 (J-50).
                Task { hasVoiceOver = true }
            }
        }
        .accessibilityFocused($hasVoiceOver)
    }
}

#Preview {
    VStack {
        FolderRow(folder: .sample(), rename: {}, send: { _ in })
        FolderRow(folder: .sample(showing: [.needsInput, .needsInput], isExpanded: false), rename: {}, send: { _ in })
    }
    .padding()
    .frame(width: 220)
}
