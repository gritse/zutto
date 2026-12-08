//
//  CatalogEvent.swift
//  Hangar
//

/// What Hangar Agent tells everyone who subscribed, as it is written: one line of
/// JSON for each event, on the subscriber's connection, between the replies. An
/// event that changes the catalog has the revision the change made, one more than
/// the last: a subscriber that finds a gap subscribes again. A workspace or a
/// session in an event is the whole of it, as it is after the change. The words
/// and their lines are in `CatalogEvent+Telling.swift`.
///
/// ```
/// {"catalog_id":"6B1F…","event":"snapshot","revision":12,"sessions":[…],"statuses":{"8F3A…":[{"app":"claude","id":"","state":"working"}]},"workspaces":[…]}
/// {"event":"workspace_added","index":0,"revision":13,"workspace":{"id":"0C1D…","number":3}}
/// {"event":"session_closed","revision":14,"session":{"id":"8F3A…",…}}
/// {"event":"status","statuses":{"8F3A…":[{"app":"claude","id":"","state":"done"}]},"titles":{"8F3A…":"vim"}}
/// {"event":"status","statuses":{},"windows":{"8F3A…":false}}
/// ```
///
/// What programs report and what runs in a session are told without a revision,
/// and mean this: in a `snapshot`, a session that `statuses` does not name reported
/// nothing, and one `titles` does not name has no title; in a `status` event, a
/// session they do not name is as it was, one with an empty list reported nothing
/// any more, and one with an empty title has none any more; `windows` says whether
/// a window shows a session now, as its holder tells, and a session it does not
/// name is not known in a `snapshot` (a holder before this tells nothing of it) and
/// as it was in a `status` event; in a `facts` event,
/// what a session has replaces what it had, whole. After a `subscribe` that replays changes and
/// sends no snapshot, the agent sends a `status` and a `facts` event that name
/// every session.
///
/// A field that is not known is skipped, and so is an event that is not known.
public nonisolated struct CatalogEvent: Codable, Equatable, Sendable {
    /// What happened.
    public var event: String

    /// The catalog's revision after it; `nil` for what does not change the catalog.
    public var revision: Int?

    /// The workspace it is about, as it is now.
    public var workspace: CatalogWorkspace?

    /// The session it is about, as it is now.
    public var session: CatalogSession?

    /// Where the workspace is now among the workspaces, or the session among those
    /// of its workspace.
    public var index: Int?

    /// In a `snapshot`: which catalog it is (`Catalog.id`).
    public var catalogID: String?

    /// In a `snapshot`: the whole catalog.
    public var workspaces: [CatalogWorkspace]?
    public var sessions: [CatalogSession]?

    /// In a `snapshot` and a `status` event: what programs in sessions reported, by
    /// the session's id.
    public var statuses: [String: [CatalogProgramStatus]]?

    /// In a `snapshot` and a `status` event: the title the shell or its program
    /// gave each session's terminal, by the session's id; empty for none.
    public var titles: [String: String]?

    /// In a `snapshot` and a `status` event: whether a window, of any Hangar, shows
    /// each session now, by the session's id, as its holder tells.
    public var windows: [String: Bool]?

    /// In a `facts` event: what runs in sessions now, by the session's id, each
    /// whole.
    public var facts: [String: CatalogFacts]?

    public init(event: String, revision: Int? = nil) {
        self.event = event
        self.revision = revision
    }

    private enum CodingKeys: String, CodingKey {
        case event
        case revision
        case workspace
        case session
        case index
        case catalogID = "catalog_id"
        case workspaces
        case sessions
        case statuses
        case titles
        case windows
        case facts
    }
}
