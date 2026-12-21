//
//  HeaderDropTargetModifier.swift
//  Zutto
//

import SwiftUI

/// Makes a group's header in the sidebar take workspaces dragged in it, anywhere on the
/// header, and tint the header while one is over it: they become the last of the
/// group's loose workspaces, which is the way out of a folder when the group has none.
///
/// Unlike a row's (`WorkspaceDropTargetModifier`), the destination covers the whole
/// header, and the header draws its own highlight. Observed on macOS 27.2: the list
/// takes the place over a section's header for the end of the section above, draws its
/// drop line there and gives a destination of no size nothing, while one of the
/// header's size takes the drop, with no highlight of the list's.
struct HeaderDropTargetModifier: ViewModifier {
    /// Whether workspaces can be dropped on the header.
    let isEnabled: Bool

    /// Called with the ids of the workspaces dropped on the header.
    let drop: ([Workspace.ID]) -> Void

    /// Whether a dragged workspace is over the header now.
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .background(.tint.opacity(isTargeted ? 0.25 : 0), in: .rect(cornerRadius: 6))
            .workspaceDropDestination(isEnabled: isEnabled, drop: drop)
            .onDropSessionUpdated { session in
                isTargeted = session.phase == .entering || session.phase == .active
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
