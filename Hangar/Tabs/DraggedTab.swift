//
//  DraggedTab.swift
//  Hangar
//

import CoreTransferable

/// What a tab that is dragged out of the tab strip carries: which tab it is. It is meant
/// for Hangar alone: the representation is kept to the app's own process, and the strip's
/// drag allows nothing outside the app (see `tabDragContainerWhereAvailable`).
nonisolated struct DraggedTab: Codable, Identifiable, Sendable, Transferable {
    let id: WorkspaceTab.ID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .hangarTab)
            .visibility(.ownProcess)
    }
}
