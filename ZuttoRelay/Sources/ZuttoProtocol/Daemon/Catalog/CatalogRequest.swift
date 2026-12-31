//
//  CatalogRequest.swift
//  Zutto
//

/// What Zutto Agent is asked on its socket (`AgentSocket`), as it is written: one
/// line of JSON for each request, many on one connection. A request has an `id`,
/// which its reply has too; `hello` has none, as it is the first line and has one
/// reply. A change names a workspace, a session or a folder by its id: when it
/// names a session, `workspace` is the one the session is in or goes to, and when it
/// names a workspace, `folder` is the one the workspace is in or goes to. The words
/// and their lines are in `CatalogRequest+Asking.swift`.
///
/// ```
/// {"ask":"hello","min_version":4,"version":4}
/// {"ask":"subscribe","id":1,"since":12}
/// {"ask":"create","id":2,"index":0,"number":3,"workspace":"0C1D…"}
/// {"ask":"move","id":3,"index":1,"session":"8F3A…","workspace":"0C1D…"}
/// {"ask":"split","id":4,"layout":{"axis":"horizontal","first":{"session":"8F3A…"},"ratio":0.5,"second":{"session":"9A1B…"}},"split":"5C0D…"}
/// {"ask":"create","folder":"7E0F…","id":5,"name":"Infra"}
/// {"ask":"move","folder":"7E0F…","id":6,"index":2,"workspace":"0C1D…"}
/// {"ask":"move","folder":"8A1B…","id":7,"index":0,"parent":"7E0F…"}
/// ```
///
/// A field that is not known is skipped, and an `ask` that is not known is answered
/// with status 64, because the agent outlives the Zutto that installed it. So a
/// new field may come in any version, but a new noun for a request to name, beside
/// `workspace` and `session`, comes with a new `version`: an older agent would
/// skip it and apply the request to what else it names. `split` is such a noun,
/// which version 2 brought, and `folder` another, which came before version 4.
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

    /// With `subscribe`: the catalog the asker's revision is of (`Catalog.id`). One
    /// that is not the agent's is answered with a snapshot.
    public var catalogID: String?

    /// The workspace that is named: the one asked about, or the one a session is in
    /// or goes to.
    public var workspace: String?

    /// The session that is asked about.
    public var session: String?

    /// With `split` (version 2): the split that is asked about, a UUID as uppercase
    /// text that the asker made.
    public var split: String?

    /// With `split`: what the split is to be, made or changed; `nil` to have it
    /// gone, its sessions staying as tabs of their own.
    public var layout: CatalogSplitNode?

    /// The folder that is named (0.1.6), a UUID as uppercase text that
    /// the asker made: the one asked about, or, beside a `workspace`, the one the
    /// workspace is made in or moved to, where an empty one is none, taking it out
    /// of its folder. A `move` of a workspace without it keeps the workspace in its
    /// folder.
    public var folder: String?

    /// With `create` and `move` of a folder (version 4): the folder it goes into, by
    /// that one's id, where an empty one is none, putting it at the top level. Left
    /// out, a `create` puts it there too, and a `move` keeps the folder in the one it
    /// is in. Not `folder`, which names the folder that is asked about. With a request
    /// about a workspace it is ignored: that one's folder is `folder`.
    public var parent: String?

    /// With `create` of a workspace: its number.
    public var number: Int?

    /// With `create` and `rename`: the name; `nil` for none.
    public var name: String?

    /// With `create` and `set` of a workspace: its symbol and its colour. An empty
    /// one is none, as an empty name is.
    public var icon: String?
    public var color: String?

    /// With `create` of a session: the directory its shell starts in.
    public var directory: String?

    /// With `create` of a session: the Claude Code session it brings over from
    /// outside Zutto (`claude_sessions`), its `id` and its `name`; the agent writes
    /// it into the catalog and types the line that resumes it into the new shell,
    /// whatever the settings say, as the person asked for it. A `config_folder` is
    /// not taken.
    public var claude: CatalogClaude?

    /// With `set` of a workspace: the fields put back to none (`icon`, `color`). A
    /// field that `set` carries is changed; one it neither carries nor clears is
    /// kept. A session has nothing a Zutto sets: the agent alone writes its
    /// directory and its Claude Code session.
    public var clear: [String]?

    /// With `close` of a workspace: close it only when it has no session, as after
    /// its last tab was moved away, so that a session another Zutto just put into
    /// it is never ended by it. Otherwise it is done with no event.
    public var onlyIfEmpty: Bool?

    /// With `create` and `move`: the place of a workspace or a folder among the
    /// workspaces and folders, both counted, of the folder it is in or goes to (or of
    /// none), or of a session among those of its workspace; `nil` with `create` for the
    /// end. What moves is taken out first, and the place counted among the others.
    public var index: Int?

    /// With `end`: every session, not one.
    public var all: Bool?

    /// With `retire`: the build number of the agent that asks.
    public var agent: Int?

    /// With `retire`: when the asking agent's copy was installed (`AgentOrder`).
    public var installed: Int?

    /// On `restart`: `false` when the new shell is to resume nothing; left out, it
    /// does what the settings of the Zutto on the agent's Mac say
    /// (`CatalogSettings`). A Zutto from 0.6's step 11b on leaves it out.
    public var resume: Bool?

    /// With a `restart` that names no session, workspace or folder (0.1.4): `true`
    /// to have every running session whose holder runs another copy's program, one
    /// from before an update, started again under the agent's own (`CatalogFacts.outdated`).
    /// An agent before 0.1.4 refuses it with 64, as a `restart` that names nothing.
    /// Beside a `session` it is not read, and beside a `folder` the `restart` is
    /// refused with 64, as it is no change to a folder.
    public var outdated: Bool?

    /// With `settings`: what the Zutto on the agent's Mac tells of its settings.
    public var settings: CatalogSettings?

    /// With `push_subscribe`, `push_unsubscribe` and `push_test` (0.1.12): the phone that is
    /// asked about, and how it is told. An agent from before them answers 64.
    public var push: CatalogPush?

    /// With `presence` (0.1.12): whether somebody is at the Mac of the Zutto that asks.
    public var presence: CatalogPresence?

    /// With `client` (0.1.12): what the app that asks says of itself.
    public var client: CatalogClient?

    /// With `push_log` (0.1.12): how many lines are asked for at most.
    public var lines: Int?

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
        case catalogID = "catalog_id"
        case workspace
        case session
        case split
        case layout
        case folder
        case parent
        case number
        case name
        case icon
        case color
        case directory
        case claude
        case clear
        case onlyIfEmpty = "only_if_empty"
        case index
        case all
        case agent
        case installed
        case resume
        case outdated
        case settings
        case push
        case presence
        case client
        case lines
    }
}
