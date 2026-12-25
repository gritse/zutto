//
//  ListItem.swift
//  ZuttoEngine
//

/// A row of a machine's or a folder's list: a workspace, or a folder, any of the two beside any other. It gets no
/// third case: a screen lists the two, without a `default`.
public nonisolated enum ListItem: Identifiable, Equatable, Sendable {
    case workspace(Workspace), folder(WorkspaceFolder)

    public nonisolated enum ID: Hashable, Codable, Sendable {
        case workspace(Workspace.ID), folder(WorkspaceFolder.ID)
    }

    public var id: ID {
        switch self {
        case .workspace(let workspace): .workspace(workspace.id)
        case .folder(let folder): .folder(folder.id)
        }
    }
}
