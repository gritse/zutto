//
//  Catalog.swift
//  Zutto
//

import Foundation

/// What Zutto Agent keeps of a Mac's sessions and how they are arranged: the
/// workspaces in their order, the sessions in theirs, and the folders of
/// workspaces in theirs. The agent is its only writer: it applies one request at a
/// time (`Catalog+Applying.swift`), and every change it makes is an event with a
/// revision of its own, which each Zutto that subscribed follows
/// (`Catalog+Following.swift`).
///
/// ```
/// {"folders":[{"id":"7E0F…","name":"Infra"}],"id":"6B1F…","revision":12,"sessions":[{"id":"8F3A1C02-…","socket":"/var/folders/…/T/zutto/8F3A1C02-…","state":"running","workspace":"0C1D…"}],"splits":[],"workspaces":[{"folder":"7E0F…","id":"0C1D…","number":1}]}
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

    /// The workspaces. A workspace's place is its place among those of its folder,
    /// or among those of none (0.1.6), wherever the others are: the order the
    /// sidebar shows each folder's in, and the loose ones'.
    public var workspaces: [CatalogWorkspace]

    /// The sessions, in the order of their workspace's tabs. The sessions of one
    /// workspace are in the order they have among all of them, wherever the others
    /// are.
    public var sessions: [CatalogSession]

    /// The tabs of several panes (0.1.4), each with its sessions by their ids
    /// (`CatalogSplit`), in the order they were made. A session in none is a tab of
    /// its own.
    public var splits: [CatalogSplit]

    /// The folders of workspaces (0.1.6), each with its id and name
    /// (`CatalogFolder`), in the order the sidebar shows them. Which workspaces are
    /// in one each workspace says (`CatalogWorkspace.folder`).
    public var folders: [CatalogFolder]

    public init(
        id: String,
        revision: Int = 0,
        workspaces: [CatalogWorkspace] = [],
        sessions: [CatalogSession] = [],
        splits: [CatalogSplit] = [],
        folders: [CatalogFolder] = []
    ) {
        self.id = id
        self.revision = revision
        self.workspaces = workspaces
        self.sessions = sessions
        self.splits = splits
        self.folders = folders
    }

    /// Reads a catalog, also one written before it had splits or folders, as a file
    /// of format 1 or 2 is: it has none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        revision = try container.decode(Int.self, forKey: .revision)
        workspaces = try container.decode([CatalogWorkspace].self, forKey: .workspaces)
        sessions = try container.decode([CatalogSession].self, forKey: .sessions)
        splits = try container.decodeIfPresent([CatalogSplit].self, forKey: .splits) ?? []
        folders = try container.decodeIfPresent([CatalogFolder].self, forKey: .folders) ?? []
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

    /// Puts a workspace at a place among the workspaces of its folder, or of none,
    /// the end for `nil`, and says which place it got.
    mutating func insert(_ workspace: CatalogWorkspace, at index: Int?) -> Int {
        let siblings = workspaces.indices.filter { workspaces[$0].folder == workspace.folder }
        let (place, position) = Self.place(index, among: siblings, of: workspaces.count)

        workspaces.insert(workspace, at: position)

        return place
    }

    /// Puts a session at a place among the sessions of its workspace, the end for
    /// `nil`, and says which place it got.
    mutating func insert(_ session: CatalogSession, at index: Int?) -> Int {
        let siblings = sessions.indices.filter { sessions[$0].workspace == session.workspace }
        let (place, position) = Self.place(index, among: siblings, of: sessions.count)

        sessions.insert(session, at: position)

        return place
    }

    /// A place among siblings, kept within them, and where it is in the whole
    /// array: before the sibling at that place, or right after the last one, or at
    /// the end when there is none.
    private static func place(_ index: Int?, among siblings: [Int], of count: Int) -> (place: Int, position: Int) {
        let place = clamped(index, count: siblings.count)

        guard place < siblings.count else {
            return (place, siblings.last.map { $0 + 1 } ?? count)
        }

        return (place, siblings[place])
    }

    static func clamped(_ index: Int?, count: Int) -> Int {
        min(max(index ?? count, 0), count)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case revision
        case workspaces
        case sessions
        case splits
        case folders
    }
}
