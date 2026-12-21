//
//  DraggedWorkspace.swift
//  Zutto
//

import CoreTransferable

/// What a workspace that is dragged in the sidebar carries: which workspace it is. A
/// folder's row and a group's header take it (`FolderDropTargetModifier`,
/// `HeaderDropTargetModifier`). It is meant for Zutto alone: the representation is kept
/// to the app's own process, and the sidebar's drag allows nothing outside the app (see
/// `workspaceDragContainer`).
nonisolated struct DraggedWorkspace: Codable, Identifiable, Sendable, Transferable {
    let id: Workspace.ID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .zuttoWorkspace)
            .visibility(.ownProcess)
    }
}
