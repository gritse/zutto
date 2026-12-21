//
//  FolderAccessibilityActions.swift
//  Zutto
//

import SwiftUI

/// What a folder's menu offers, as the actions VoiceOver lists for the folder's name
/// (VO-Command-Space), which a VoiceOver user reaches by interacting with the folder's
/// row (VO-Shift-Down) and moving to the name; VoiceOver's shortcut menu (VO-Shift-M)
/// there is the folder's menu too. On the row itself VoiceOver offers the list's menu
/// and actions, not the folder's: the row is the outline's, which no modifier reaches
/// (seen on macOS 27.2). An action is listed only while its menu item is enabled, as an
/// action cannot be greyed out. VoiceOver shows them in the menu's order.
struct FolderAccessibilityActions: View {
    let folder: SidebarFolder

    let rename: () -> Void

    /// Takes what the person chose for the folder.
    let send: (FolderAction) -> Void

    // Declared in the reverse of the menu's order: VoiceOver on macOS 27.2 lists the
    // actions in the reverse of the order declared, so that it shows them as the menu
    // does, New Workspace in Folder first and Delete Folder last.
    var body: some View {
        if folder.canChange {
            Button("Delete Folder") {
                send(.delete)
            }
        }

        if folder.canMoveDown {
            Button("Move Down") {
                send(.moveDown)
            }
        }

        if folder.canMoveUp {
            Button("Move Up") {
                send(.moveUp)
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
            FolderAccessibilityActions(folder: .sample(), rename: {}, send: { _ in })
        }
        .padding()
}
