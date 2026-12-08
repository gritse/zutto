//
//  Catalog.swift
//  Hangar
//

import Foundation

/// What Hangar Agent keeps of a Mac's sessions and how they are arranged: the
/// workspaces in their order, and the sessions in theirs. The agent is its only
/// writer: it applies one request at a time (`Catalog+Applying.swift`), and every
/// change it makes is an event with a revision of its own, which each Hangar that
/// subscribed follows (`Catalog+Following.swift`).
///
/// ```
/// {"id":"6B1F…","revision":12,"sessions":[{"id":"8F3A1C02-…","socket":"/var/folders/…/T/hangar/8F3A1C02-…","state":"running","workspace":"0C1D…"}],"workspaces":[{"id":"0C1D…","number":1}]}
/// ```
///
/// What a program in a session says of itself, and what runs in it now, are not in
/// it: the agent keeps them in memory and tells them without a revision.
public nonisolated struct Catalog: Codable, Equatable, Sendable {
    /// Which catalog it is: a UUID as text, made with the catalog and kept with it.
    /// A subscriber that names another catalog than the agent's gets a snapshot,
    /// whatever its revision, because a revision counts changes of one catalog.
    public var id: String

    /// How many changes were made to it: each event that changes it has the next
    /// number.
    public var revision: Int

    /// The workspaces, in the order the sidebar shows them.
    public var workspaces: [CatalogWorkspace]

    /// The sessions, in the order of their workspace's tabs. The sessions of one
    /// workspace are in the order they have among all of them, wherever the others
    /// are.
    public var sessions: [CatalogSession]

    public init(id: String, revision: Int = 0, workspaces: [CatalogWorkspace] = [], sessions: [CatalogSession] = []) {
        self.id = id
        self.revision = revision
        self.workspaces = workspaces
        self.sessions = sessions
    }

    /// A new catalog, with nothing in it and an id of its own.
    public static func empty() -> Catalog {
        Catalog(id: UUID().uuidString)
    }

    /// The workspace with this id.
    public func workspace(_ id: String) -> CatalogWorkspace? {
        workspaces.first { $0.id == id }
    }

    /// The session with this id.
    public func session(_ id: String) -> CatalogSession? {
        sessions.first { $0.id == id }
    }

    /// The sessions of a workspace, in their order, or those of none.
    public func sessions(in workspace: String?) -> [CatalogSession] {
        sessions.filter { $0.workspace == workspace }
    }

    /// Puts a workspace at a place among the workspaces, the end for `nil`, and
    /// says which place it got.
    mutating func insert(_ workspace: CatalogWorkspace, at index: Int?) -> Int {
        let place = Self.clamped(index, count: workspaces.count)

        workspaces.insert(workspace, at: place)

        return place
    }

    /// Puts a session at a place among the sessions of its workspace, the end for
    /// `nil`, and says which place it got.
    mutating func insert(_ session: CatalogSession, at index: Int?) -> Int {
        let siblings = sessions.indices.filter { sessions[$0].workspace == session.workspace }
        let place = Self.clamped(index, count: siblings.count)
        let position = place < siblings.count ? siblings[place] : (siblings.last.map { $0 + 1 } ?? sessions.count)

        sessions.insert(session, at: position)

        return place
    }

    private static func clamped(_ index: Int?, count: Int) -> Int {
        min(max(index ?? count, 0), count)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case revision
        case workspaces
        case sessions
    }
}
