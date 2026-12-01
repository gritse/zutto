//
//  DraggedTab.swift
//  Hangar
//

import CoreTransferable

/// What a tab that is dragged out of the tab strip carries: which tab it is. Only Hangar
/// itself can take it, so another app sees nothing to drop.
nonisolated struct DraggedTab: Codable, Identifiable, Sendable, Transferable {
    let id: WorkspaceTab.ID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .hangarTab)
            .visibility(.ownProcess)
    }
}
