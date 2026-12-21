//
//  FolderDropTargetModifier.swift
//  Zutto
//

import SwiftUI

/// Makes a folder's row take workspaces dragged in the sidebar, anywhere on the row: a
/// workspace dropped there becomes the folder's last. A group's header takes them
/// another way (`HeaderDropTargetModifier`).
///
/// The same trick as `TabDropTargetModifier`, which tells the behaviour it rests on, not
/// documented: the list's table takes over the drag for a row whose content has a drop
/// destination, draws its own highlight of the whole row, and registers the type only on
/// a list update after the row has rendered (`WorkspaceSidebarList`'s `rowsShown`, which a
/// folder's row counts too). The row draws nothing of its own. The dragged workspaces are
/// named by the drop session, as their items come empty (`workspaceDropDestination`).
/// Should a later SwiftUI change either, a drop on a folder's row stops working: re-run
/// J-37 after every macOS update.
struct FolderDropTargetModifier: ViewModifier {
    /// Whether workspaces can be dropped on the row.
    let isEnabled: Bool

    /// Called with the ids of the workspaces dropped on the row.
    let drop: ([Workspace.ID]) -> Void

    func body(content: Content) -> some View {
        content
            .background {
                // No size, on purpose: see `TabDropTargetModifier`.
                Color.clear
                    .frame(width: 0, height: 0)
                    .workspaceDropDestination(isEnabled: isEnabled, drop: drop)
            }
    }
}

extension View {
    /// Makes a folder's row take workspaces dragged in the sidebar.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether workspaces can be dropped on the row.
    ///   - drop: Called with the ids of the dropped workspaces.
    func workspaceDropTarget(isEnabled: Bool, drop: @escaping ([Workspace.ID]) -> Void) -> some View {
        modifier(FolderDropTargetModifier(isEnabled: isEnabled, drop: drop))
    }
}
