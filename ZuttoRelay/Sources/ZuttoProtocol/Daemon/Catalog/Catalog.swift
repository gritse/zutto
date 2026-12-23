//
//  Catalog.swift
//  Zutto
//

import Foundation

/// What Zutto Agent keeps of a Mac's sessions and how they are arranged: the
/// workspaces and the folders they are in, in one order, and the sessions in
/// theirs. The agent is its only writer: it applies one request at a
/// time (`Catalog+Applying.swift`), and every change it makes is an event with a
/// revision of its own, which each Zutto that subscribed follows
/// (`Catalog+Following.swift`).
///
/// ```
/// {"folders":[{"id":"7E0F…","name":"Infra"}],"id":"6B1F…","order":["7E0F…","0C1D…"],"revision":12,"sessions":[{"id":"8F3A1C02-…","socket":"/var/folders/…/T/zutto/8F3A1C02-…","state":"running","workspace":"0C1D…"}],"splits":[],"workspaces":[{"folder":"7E0F…","id":"0C1D…","number":1}]}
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

    /// The workspaces and the folders in one list (0.1.6, `CatalogItem`), which alone
    /// is kept: an item's place is its place among those with the same parent, of both
    /// kinds, wherever the others are. Every item's parent is a folder the catalog has,
    /// and no folder is inside itself (`Catalog+Items.swift`).
    public internal(set) var items: [CatalogItem]

    /// The sessions, in the order of their workspace's tabs. The sessions of one
    /// workspace are in the order they have among all of them, wherever the others
    /// are.
    public var sessions: [CatalogSession]

    /// The tabs of several panes (0.1.4), each with its sessions by their ids
    /// (`CatalogSplit`), in the order they were made. A session in none is a tab of
    /// its own.
    public var splits: [CatalogSplit]

    /// The workspaces, in the order of the items.
    public var workspaces: [CatalogWorkspace] {
        items.compactMap(\.workspace)
    }

    /// The folders (0.1.6), in the order of the items.
    public var folders: [CatalogFolder] {
        items.compactMap(\.folder)
    }

    /// The ids of all items in their order, as a file, a `snapshot` and the answer to
    /// `list` have it beside the workspaces and the folders. `nil` without folders, as
    /// the order of the workspaces says it all then.
    public var order: [String]? {
        folders.isEmpty ? nil : items.map(\.id)
    }

    /// - Parameters:
    ///   - order: The ids of the workspaces and the folders in one order, or `nil` for
    ///     the workspaces first. Nothing is left out, whatever it says
    ///     (`arranged(_:_:order:)`).
    public init(
        id: String,
        revision: Int = 0,
        workspaces: [CatalogWorkspace] = [],
        sessions: [CatalogSession] = [],
        splits: [CatalogSplit] = [],
        folders: [CatalogFolder] = [],
        order: [String]? = nil
    ) {
        self.id = id
        self.revision = revision
        items = Self.arranged(workspaces, folders, order: order)
        self.sessions = sessions
        self.splits = splits
    }

    /// Reads a catalog, also one written before it had splits, folders or an order, as a
    /// file of format 1 or 2 is.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        revision = try container.decode(Int.self, forKey: .revision)
        sessions = try container.decode([CatalogSession].self, forKey: .sessions)
        splits = try container.decodeIfPresent([CatalogSplit].self, forKey: .splits) ?? []

        items = Self.arranged(
            try container.decode([CatalogWorkspace].self, forKey: .workspaces),
            try container.decodeIfPresent([CatalogFolder].self, forKey: .folders) ?? [],
            // A wrong order is as good as none: it costs nothing but the order.
            order: try? container.decodeIfPresent([String].self, forKey: .order)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(id, forKey: .id)
        try container.encode(revision, forKey: .revision)
        try container.encode(workspaces, forKey: .workspaces)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(splits, forKey: .splits)
        try container.encode(folders, forKey: .folders)
        try container.encodeIfPresent(order, forKey: .order)
    }

    /// A new catalog, with nothing in it and an id of its own.
    public static func empty() -> Catalog {
        Catalog(id: UUID().uuidString)
    }

    /// The workspace with this id.
    public func workspace(_ id: String) -> CatalogWorkspace? {
        items.lazy.compactMap(\.workspace).first { $0.id == id }
    }

    /// The session with this id.
    public func session(_ id: String) -> CatalogSession? {
        sessions.first { $0.id == id }
    }

    /// The sessions of a workspace, in their order, or those of none.
    public func sessions(in workspace: String?) -> [CatalogSession] {
        sessions.filter { $0.workspace == workspace }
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
    static func place(_ index: Int?, among siblings: [Int], of count: Int) -> (place: Int, position: Int) {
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
        case order
    }
}
