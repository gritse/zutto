//
//  CatalogClaudeSession.swift
//  Hangar
//

/// A Claude Code session that runs on the agent's Mac outside its catalog, as the
/// answer to `claude_sessions` lists it, for a Hangar to import: what
/// `claude agents --json` says of it.
///
/// ```
/// {"directory":"/Users/me/work","has_conversation":true,"id":"5d6e7f80-…","name":"fix the build","pid":4242,"started_at":1765000000000,"state":"idle"}
/// ```
public nonisolated struct CatalogClaudeSession: Codable, Equatable, Sendable {
    /// The id Claude Code lists the session under, a UUID.
    public var id: String

    /// The name Claude Code gives the session, or `nil`.
    public var name: String?

    /// The directory it was started in, where an import resumes it.
    public var directory: String?

    /// What Claude Code says it does (`busy`, `idle`), or `nil`.
    public var state: String?

    /// When it was started, in milliseconds since 1970, as Claude Code counts.
    public var startedAt: Int?

    /// Its process, on the agent's Mac.
    public var pid: Int32?

    /// Whether it holds a conversation to resume, as its transcript says; one that
    /// does not is started anew by an import. `nil` when that cannot be told.
    public var hasConversation: Bool?

    public init(id: String, name: String? = nil, directory: String? = nil, state: String? = nil, startedAt: Int? = nil, pid: Int32? = nil, hasConversation: Bool? = nil) {
        self.id = id
        self.name = name
        self.directory = directory
        self.state = state
        self.startedAt = startedAt
        self.pid = pid
        self.hasConversation = hasConversation
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case directory
        case state
        case startedAt = "started_at"
        case pid
        case hasConversation = "has_conversation"
    }
}
