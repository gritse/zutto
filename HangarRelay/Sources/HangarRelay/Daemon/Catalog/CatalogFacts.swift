//
//  CatalogFacts.swift
//  Hangar
//

/// What runs in a session now, as the agent sees it from outside the holder: told
/// in a `facts` event, kept in no catalog. Every field can be missing: a newer agent
/// may say more, and one that could not look says less.
///
/// ```
/// {"at_prompt":false,"directory":"/Users/me/work","executable":"/bin/sleep","pid":4321}
/// ```
public nonisolated struct CatalogFacts: Codable, Equatable, Sendable {
    /// The directory the shell is in.
    public var directory: String?

    /// The program that has the terminal's foreground, its path.
    public var executable: String?

    /// That program's process.
    public var pid: Int32?

    /// Whether the shell itself has the foreground, waiting at its prompt.
    public var atPrompt: Bool?

    public init(directory: String? = nil, executable: String? = nil, pid: Int32? = nil, atPrompt: Bool? = nil) {
        self.directory = directory
        self.executable = executable
        self.pid = pid
        self.atPrompt = atPrompt
    }

    private enum CodingKeys: String, CodingKey {
        case directory
        case executable
        case pid
        case atPrompt = "at_prompt"
    }
}
