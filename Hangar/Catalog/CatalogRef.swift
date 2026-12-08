//
//  CatalogRef.swift
//  Hangar
//

/// What ties a workspace of the window to a workspace of its machine's catalog,
/// which Hangar Agent keeps: the catalog's id of it. A workspace with one is a
/// mirror of what the agent tells, and every change to it is asked of the agent.
/// Its tabs are the catalog's sessions, each named by its tab's session
/// (`SessionID.uuid` is the session's id in the catalog).
nonisolated struct CatalogRef: Hashable, Sendable {
    /// The workspace's id in the catalog: a UUID as uppercase text.
    let workspace: String
}
