//
//  WorkspaceTabID+Session.swift
//  ZuttoEngine
//

nonisolated extension WorkspaceTab.ID {
    /// The tab's session, by its id in its machine's catalog.
    var session: String {
        id.inCatalog
    }
}
