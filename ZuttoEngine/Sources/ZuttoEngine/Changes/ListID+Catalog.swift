//
//  ListID+Catalog.swift
//  ZuttoEngine
//

// What a change names its things by to a machine's agent: the id each has in the
// machine's catalog. A tab's is its session (`WorkspaceTabID+Session.swift`).

nonisolated extension Workspace.ID {
    /// The workspace's id in its machine's catalog.
    var inCatalog: String {
        id.inCatalog
    }
}

nonisolated extension WorkspaceFolder.ID {
    /// The folder's id in its machine's catalog.
    var inCatalog: String {
        id.inCatalog
    }
}

nonisolated extension ListItem.ID {
    var machine: Machine.ID {
        switch self {
        case .workspace(let id): id.machine
        case .folder(let id): id.machine
        }
    }

    /// The item's id in its machine's catalog.
    var inCatalog: String {
        switch self {
        case .workspace(let id): id.inCatalog
        case .folder(let id): id.inCatalog
        }
    }
}
