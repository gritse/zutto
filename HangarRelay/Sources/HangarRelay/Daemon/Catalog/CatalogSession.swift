//
//  CatalogSession.swift
//  Hangar
//

/// A session as the catalog has it: a tab of a workspace, and the holder process
/// that keeps its shell, which listens on `socket`. A window speaks the session
/// protocol to that socket itself; the agent only starts and ends the holder.
///
/// ```
/// {"claude":{"id":"5D6E…"},"directory":"/Users/me/work","id":"8F3A1C02-…","name":"build","socket":"/var/folders/…/T/hangar/8F3A1C02-…","state":"running","workspace":"0C1D…"}
/// ```
public nonisolated struct CatalogSession: Codable, Equatable, Sendable {
    /// A UUID as text, which the Hangar that made it chose: the name of its socket.
    public var id: String

    /// The absolute path of the socket its holder listens on, which the agent chose.
    public var socket: String

    /// The workspace it is a tab of. `nil` only in a file an agent before 0.6's
    /// last step wrote, for a session its per-build socket's `start` made, which the
    /// agent takes away when it opens the file (`removeUnfiled`).
    public var workspace: String?

    /// The name the person gave the tab, or `nil`.
    public var name: String?

    /// The directory its shell was last seen in, where a new shell of it starts.
    public var directory: String?

    /// The Claude Code session that runs in it, which a new shell of it resumes.
    public var claude: CatalogClaude?

    /// Whether its holder runs.
    public var state: CatalogSessionState

    /// Why its holder ended, for a session that is `ended`; `nil` for one an agent
    /// before 0.6's step 10 ended, and for one that runs.
    public var endReason: CatalogEndReason?

    public init(
        id: String,
        socket: String,
        workspace: String?,
        name: String? = nil,
        directory: String? = nil,
        claude: CatalogClaude? = nil,
        state: CatalogSessionState = .running,
        endReason: CatalogEndReason? = nil
    ) {
        self.id = id
        self.socket = socket
        self.workspace = workspace
        self.name = name
        self.directory = directory
        self.claude = claude
        self.state = state
        self.endReason = endReason
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case socket
        case workspace
        case name
        case directory
        case claude
        case state
        case endReason = "end_reason"
    }
}
