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
}
