//
//  ListPlace.swift
//  ZuttoEngine
//

/// A place of a machine's list that workspaces and folders are moved to: its top level, or a folder of it. It names
/// its machine either way, so it serves as the id of a list that is reordered (`reorderable(collectionID:)`).
public nonisolated enum ListPlace: Hashable, Sendable {
    case topLevel(of: Machine.ID)
    case folder(WorkspaceFolder.ID)

    public var machine: Machine.ID {
        switch self {
        case .topLevel(let machine): machine
        case .folder(let folder): folder.machine
        }
    }
}
