//
//  FolderAccessibilityActions.swift
//  Zutto
//

import SwiftUI

/// What a folder's menu offers, as the actions VoiceOver lists for the folder's name
/// (VO-Command-Space), which a VoiceOver user reaches by interacting with the folder's
/// row (VO-Shift-Down) and moving to the name. Move Up and Move Down chosen here leave
/// the keyboard where it is, and put VoiceOver back on the folder's name, so that a
/// move can be chosen again at once; Delete Folder gives the keyboard, and VoiceOver's
/// cursor, to the terminal, as the folder is gone. VoiceOver's shortcut menu
/// (VO-Shift-M) on the name is the folder's own menu (`FolderContextMenu`), which gives
/// the keyboard back to the terminal, VoiceOver's cursor going with it: repeated moves
/// are this list's. On the row itself VoiceOver offers the list's menu and actions, not
/// the folder's: the row is the outline's, which no modifier reaches (seen on macOS
/// 27.2). An action is listed only while its menu item is enabled, as an action cannot
/// be greyed out. Re-run the manual case J-50 after every macOS update.
struct FolderAccessibilityActions: View {
    let folder: SidebarFolder

    let rename: () -> Void

    /// Takes what the person chose for the folder.
    let send: (FolderAction) -> Void

    /// Called after a move, to bring VoiceOver back to the folder: the outline moves
    /// the row, and VoiceOver's cursor stays behind with the row's old place (seen on
    /// macOS 27.2).
    let moved: () -> Void

    // Declared in the reverse of the menu's order: VoiceOver lists the actions in the
    // reverse of the order declared (seen on macOS 27.2), so that it shows them as the
    // menu does, New Workspace in Folder first and Delete Folder last. J-50 checks it.
    var body: some View {
        if folder.canChange {
            Button("Delete Folder") {
                send(.delete)
            }
        }

        if folder.canMoveDown {
            Button("Move Down") {
                send(.moveDown(.accessibility))
                moved()
            }
        }

        if folder.canMoveUp {
            Button("Move Up") {
                send(.moveUp(.accessibility))
                moved()
            }
        }

        if folder.canChange {
            Button("Rename…", action: rename)
        }

        if folder.takesNewWorkspaces {
            Button("New Workspace in Folder") {
                send(.newWorkspace)
            }
        }
    }
}

#Preview {
    Text("Infra")
        .accessibilityActions {
            FolderAccessibilityActions(folder: .sample(), rename: {}, send: { _ in }, moved: {})
        }
        .padding()
}
