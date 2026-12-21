//
//  HeaderDropTargetModifier.swift
//  Zutto
//

import SwiftUI

/// Makes a group's header in the sidebar take workspaces dragged out of its folders,
/// anywhere on the header, and tint the header while one is over it: they become the
/// group's loose workspaces. It is enabled only while the group has none and one in a
/// folder, when the list has no place between rows to drop that one out of its folder.
///
/// Unlike a folder's row (`FolderDropTargetModifier`), the destination covers the whole
/// header, and the header draws its own highlight. Observed on macOS 27.2: the list
/// takes the place over a section's header for the end of the section above, draws its
/// drop line there and gives a destination of no size nothing, while one of the
/// header's size takes the drop, with no highlight of the list's. So while it is
/// enabled, a drop over the header is the header's, not the end of the section above.
struct HeaderDropTargetModifier: ViewModifier {
    /// Whether workspaces can be dropped on the header.
    let isEnabled: Bool

    /// Called with the ids of the workspaces dropped on the header.
    let drop: ([Workspace.ID]) -> Void

    /// Whether a dragged workspace is over the header now.
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .background(.tint.opacity(isTargeted && isEnabled ? 0.25 : 0), in: .rect(cornerRadius: 6))
            .workspaceDropDestination(isEnabled: isEnabled, drop: drop)
            .onDropSessionUpdated { session in
                isTargeted = session.phase == .entering || session.phase == .active
            }
            // A drop that gives the group a loose workspace disables the header during
            // the drop, and the session may then never say that it ended: the tint
            // would come back when the header is enabled again, with nothing over it.
            .onChange(of: isEnabled) {
                if !isEnabled {
                    isTargeted = false
                }
            }
    }
}

extension View {
    /// Makes a group's header take workspaces dragged in the sidebar.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether workspaces can be dropped on the header.
    ///   - drop: Called with the ids of the dropped workspaces.
    func headerDropTarget(isEnabled: Bool, drop: @escaping ([Workspace.ID]) -> Void) -> some View {
        modifier(HeaderDropTargetModifier(isEnabled: isEnabled, drop: drop))
    }
}
