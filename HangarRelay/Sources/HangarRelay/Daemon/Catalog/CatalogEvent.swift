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
/// {"event":"snapshot","revision":12,"sessions":[…],"statuses":{"8F3A…":[{"app":"claude","id":"","state":"working"}]},"workspaces":[…]}
/// {"event":"workspace_added","index":0,"revision":13,"workspace":{"id":"0C1D…","number":3}}
/// {"event":"session_closed","revision":14,"session":{"id":"8F3A…",…}}
/// {"event":"status","statuses":{"8F3A…":[{"app":"claude","id":"","state":"done"}]}}
/// ```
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

    /// In a `snapshot`: the whole catalog.
    public var workspaces: [CatalogWorkspace]?
    public var sessions: [CatalogSession]?

    /// In a `snapshot` and a `status` event: what programs in sessions reported, by
    /// the session's id. A session that is not in it reported nothing, or nothing
    /// new.
    public var statuses: [String: [CatalogProgramStatus]]?

    /// In a `facts` event: what runs in sessions now, by the session's id.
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
        case workspaces
        case sessions
        case statuses
        case facts
    }
}
