//
//  View+TabDragging.swift
//  Hangar
//

import SwiftUI

// Dragging a tab out of the tab strip, onto a workspace, needs macOS 27, like
// drag-to-reorder. These wrappers apply it there and leave the views unchanged on
// earlier systems.

extension View {
    /// Lets the tabs of a `reorderContainerWhereAvailable` strip be dragged out of it, as
    /// `DraggedTab`s, besides into a new order inside it.
    ///
    /// The drag cannot leave Hangar. A drag on macOS goes through the system's drag
    /// pasteboard, whatever visibility the representation asks for, and the Finder makes a
    /// file of any data it finds there. So the drag allows no operation outside the app,
    /// and another app refuses the drop.
    @ViewBuilder
    func tabDragContainerWhereAvailable() -> some View {
        if #available(macOS 27, *) {
            dragContainer(for: DraggedTab.self) { ids in
                ids.map { DraggedTab(id: $0) }
            }
            .dragConfiguration(DragConfiguration(operationsOutsideApp: .init(allowCopy: false)))
        } else {
            self
        }
    }

    /// Takes tabs dropped on the view, while `isEnabled`.
    ///
    /// - Parameters:
    ///   - isTargeted: Set while dragged tabs are over the view and can be dropped there.
    ///     The view draws no highlight of its own for that.
    ///   - drop: Called with the ids of the dropped tabs.
    @ViewBuilder
    func tabDropDestinationWhereAvailable(
        isEnabled: Bool,
        isTargeted: Binding<Bool>,
        drop: @escaping (_ tabs: [WorkspaceTab.ID]) -> Void
    ) -> some View {
        if #available(macOS 27, *) {
            dropDestination(for: DraggedTab.self, isEnabled: isEnabled) { tabs, _ in
                drop(tabs.map(\.id))
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active:
                    isTargeted.wrappedValue = true

                case .exiting, .ended, .dataTransferCompleted:
                    isTargeted.wrappedValue = false

                @unknown default:
                    isTargeted.wrappedValue = false
                }
            }
        } else {
            self
        }
    }
}
