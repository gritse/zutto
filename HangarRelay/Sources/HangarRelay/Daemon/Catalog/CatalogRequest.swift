//
//  CatalogRequest.swift
//  Hangar
//

/// What Hangar Agent is asked on its socket (`AgentSocket`), as it is written: one
/// line of JSON for each request, many on one connection. A request has an `id`,
/// which its reply has too; `hello` has none, as it is the first line and has one
/// reply. What a request names is a workspace or a session by its id: when it
/// names a session, `workspace` is the one the session is in or goes to. The words
/// and their lines are in `CatalogRequest+Asking.swift`.
///
/// ```
/// {"ask":"hello","min_version":1,"version":1}
/// {"ask":"subscribe","id":1,"since":12}
/// {"ask":"create","id":2,"index":0,"number":3,"workspace":"0C1D…"}
/// {"ask":"move","id":3,"index":1,"session":"8F3A…","workspace":"0C1D…"}
/// ```
///
/// A field that is not known is skipped, and an `ask` that is not known is answered
/// with status 64, because the agent outlives the Hangar that installed it.
public nonisolated struct CatalogRequest: Codable, Equatable, Sendable {
    /// What is asked for.
    public var ask: String

    /// The number the asker gave the request, which the reply repeats.
    public var id: Int?

    /// With `hello`: which versions of the protocol the asker speaks.
    public var version: Int?
    public var minVersion: Int?

    /// With `subscribe`: the revision the asker has; `nil` or 0 for none.
    public var since: Int?

    /// The workspace that is named: the one asked about, or the one a session is in
    /// or goes to.
    public var workspace: String?

    /// The session that is asked about.
    public var session: String?

    /// With `create` of a workspace: its number.
    public var number: Int?

    /// With `create` and `rename`: the name; `nil` for none.
    public var name: String?

    /// With `create` and `set` of a workspace: its symbol and its colour.
    public var icon: String?
    public var color: String?

    /// With `create` of a session: the directory its shell starts in.
    public var directory: String?

    /// With `set` of a session: the Claude Code session that runs in it.
    public var claude: CatalogClaude?

    /// With `set`: the fields put back to none (`icon`, `color`, `claude`). A field
    /// that `set` carries is changed; one it neither carries nor clears is kept.
    public var clear: [String]?

    /// With `create` and `move`: the place among the workspaces, or among the
    /// sessions of the workspace; `nil` with `create` for the end.
    public var index: Int?

    /// With `restart`: a line typed into the new shell once it is ready.
    public var input: String?

    /// With `end`: every session, not one.
    public var all: Bool?

    /// With `retire`: the build number of the agent that asks.
    public var agent: Int?

    public init(ask: String, id: Int? = nil) {
        self.ask = ask
        self.id = id
    }

    private enum CodingKeys: String, CodingKey {
        case ask
        case id
        case version
        case minVersion = "min_version"
        case since
        case workspace
        case session
        case number
        case name
        case icon
        case color
        case directory
        case claude
        case clear
        case index
        case input
        case all
        case agent
    }
}
