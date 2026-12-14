//
//  View+TabDragging.swift
//  Zutto
//

import SwiftUI

extension View {
    /// Lets the tabs of a `reorderContainer` strip be dragged out of it, as `DraggedTab`s,
    /// besides into a new order inside it.
    ///
    /// Inside Zutto the tab moves, and the pointer shows no copy badge. The drag cannot
    /// leave Zutto: a drag on macOS goes through the system's drag pasteboard, whatever
    /// visibility the representation asks for, and the Finder makes a file of any data it
    /// finds there. So the drag allows no operation outside the app, and another app
    /// refuses the drop.
    func tabDragContainer() -> some View {
        dragContainer(for: DraggedTab.self) { ids in
            ids.map { DraggedTab(id: $0) }
        }
        .dragConfiguration(
            DragConfiguration(
                operationsWithinApp: .init(allowCopy: false, allowMove: true),
                operationsOutsideApp: .init(allowCopy: false)
            )
        )
    }

    /// Takes tabs dropped on the view, while `isEnabled`. It takes them as a move, which is
    /// what the tab strip's drag allows: a drop destination takes a copy unless it says
    /// otherwise.
    ///
    /// - Parameter drop: Called with the ids of the dropped tabs.
    func tabDropDestination(
        isEnabled: Bool,
        drop: @escaping (_ tabs: [WorkspaceTab.ID]) -> Void
    ) -> some View {
        dropDestination(for: DraggedTab.self, isEnabled: isEnabled) { tabs, _ in
            drop(tabs.map(\.id))
        }
        .dropConfiguration { session in
            let canMove = session.suggestedOperations.contains(.move)

            return DropConfiguration(operation: canMove ? .move : .copy)
        }
    }
}
