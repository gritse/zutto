//
//  CatalogEvent.swift
//  Zutto
//

/// What Zutto Agent tells everyone who subscribed, as it is written: one line of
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
/// {"event":"split_changed","revision":15,"split":{"id":"5C0D…","layout":{…}}}
/// {"event":"folder_added","folder":{"id":"7E0F…","name":"Infra"},"index":0,"revision":16}
/// {"event":"folder_moved","folder":{"folder":"7E0F…","id":"8A1B…","name":"DNS"},"index":1,"revision":17}
/// {"event":"status","mark":"3w5e11264sgsf-118","statuses":{"8F3A…":[{"app":"claude","id":"","state":"done"}]},"titles":{"8F3A…":"vim"}}
/// {"event":"status","statuses":{},"windows":{"8F3A…":""}}
/// ```
///
/// What programs report and what runs in a session are told without a revision,
/// and mean this: in a `snapshot`, a session that `statuses` does not name reported
/// nothing, and one `titles` does not name has no title; in a `status` event, a
/// session they do not name is as it was, one with an empty list reported nothing
/// any more, and one with an empty title has none any more; `windows` says which
/// Zutto's window shows a session now (the window's `hello` names it, `WireHello.zutto`),
/// empty for none, as its holder tells, none told until it has held a few seconds,
/// and a session it does not name is not known in a `snapshot` or after a replay (a
/// holder before this tells nothing of it) and as it was in a `status` event; in a
/// `facts` event,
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

    /// The split it is about (version 2): as it is now, or, when it is gone, as it
    /// was.
    public var split: CatalogSplit?

    /// The folder it is about (0.1.6): as it is now, with the folder it is in, or, when
    /// it is gone, as it was.
    public var folder: CatalogFolder?

    /// Where the workspace or the folder is now among the workspaces and folders of the
    /// folder it is in (or of none), or the session among those of its workspace.
    public var index: Int?

    /// In a `snapshot`: which catalog it is (`Catalog.id`).
    public var catalogID: String?

    /// In a `snapshot`: the whole catalog.
    public var workspaces: [CatalogWorkspace]?
    public var sessions: [CatalogSession]?

    /// In a `snapshot` (version 2): the catalog's splits, left out when it has
    /// none.
    public var splits: [CatalogSplit]?

    /// In a `snapshot` (0.1.6): the catalog's folders, left out when it has none.
    public var folders: [CatalogFolder]?

    /// In a `snapshot` (version 4): the ids of the workspaces and the folders in one
    /// order (`Catalog.order`), left out when there are no folders.
    public var order: [String]?

    /// In a `snapshot` and a `status` event: what programs in sessions reported, by
    /// the session's id.
    public var statuses: [String: [CatalogProgramStatus]]?

    /// In a `snapshot` and a `status` event: the title the shell or its program
    /// gave each session's terminal, by the session's id; empty for none.
    public var titles: [String: String]?

    /// In a `snapshot` and a `status` event: which Zutto's window shows each session
    /// now, empty for none, by the session's id, as its holder tells.
    public var windows: [String: String]?

    /// In a `snapshot` and a `status` event (0.1.12): how far a subscriber heard what programs
    /// report once it has this event. An app gives it back as it is (`CatalogClient.Heard`), and
    /// reads nothing out of it: the text is the agent's own. It stays true over another
    /// connection, and says nothing to another agent.
    public var mark: String?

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
        case split
        case folder
        case index
        case catalogID = "catalog_id"
        case workspaces
        case sessions
        case splits
        case folders
        case order
        case statuses
        case titles
        case windows
        case mark
        case facts
    }
}
