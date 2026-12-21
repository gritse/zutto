//
//  View+WorkspaceDragging.swift
//  Zutto
//

import SwiftUI

extension View {
    /// Lets the workspaces of the sidebar's `reorderContainer` be dragged as
    /// `DraggedWorkspace`s, which a folder's row and a group's header take, besides
    /// among the rows.
    ///
    /// Inside Zutto the workspace moves, and the pointer shows no copy badge. The drag
    /// cannot leave Zutto, for the reason `tabDragContainer` gives: the drag allows no
    /// operation outside the app, and another app refuses the drop.
    func workspaceDragContainer() -> some View {
        dragContainer(for: DraggedWorkspace.self) { ids in
            ids.map { DraggedWorkspace(id: $0) }
        }
        .dragConfiguration(
            DragConfiguration(
                operationsWithinApp: .init(allowCopy: false, allowMove: true),
                operationsOutsideApp: .init(allowCopy: false)
            )
        )
    }

    /// Takes workspaces dropped on the view, while `isEnabled`. It takes them as a move,
    /// which is what the sidebar's drag allows: a drop destination takes a copy unless it
    /// says otherwise.
    ///
    /// The ids are those of the dragged items the drop session knows, when the items
    /// themselves come empty. Observed on macOS 27.2: a workspace dragged out of the
    /// sidebar's list, whose own reorder takes the drag, is dropped on a row of that list
    /// with its type registered but none of its items, while the session, which began in
    /// the app, still names them (`DropSession.LocalSession.draggedItemIDs(for:)`).
    ///
    /// - Parameter drop: Called with the ids of the dropped workspaces.
    func workspaceDropDestination(
        isEnabled: Bool,
        drop: @escaping (_ workspaces: [Workspace.ID]) -> Void
    ) -> some View {
        dropDestination(for: DraggedWorkspace.self, isEnabled: isEnabled) { workspaces, session in
            let dropped = workspaces.map(\.id)
            let dragged = session.localSession?.draggedItemIDs(for: Workspace.ID.self) ?? []

            drop(dropped.isEmpty ? dragged : dropped)
        }
        .dropConfiguration { session in
            let canMove = session.suggestedOperations.contains(.move)

            return DropConfiguration(operation: canMove ? .move : .copy)
        }
    }
}
