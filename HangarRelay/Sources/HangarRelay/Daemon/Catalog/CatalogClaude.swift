//
//  CatalogClaude.swift
//  Hangar
//

import Foundation

/// The Claude Code session that runs in a session, which a new shell of it resumes.
///
/// ```
/// {"config_folder":"/Users/me/.claude-work","id":"5D6E7F80-…","name":"fix the build"}
/// ```
public nonisolated struct CatalogClaude: Codable, Equatable, Sendable {
    /// The id Claude Code lists the session under.
    public var id: String

    /// The name Claude Code gives the session, or `nil`.
    public var name: String?

    /// The folder Claude Code was told to keep its files in (`CLAUDE_CONFIG_DIR`),
    /// or `nil` for its own.
    public var configFolder: String?

    public init(id: String, name: String? = nil, configFolder: String? = nil) {
        self.id = id
        self.name = name
        self.configFolder = configFolder
    }

    /// A Claude Code session's id as the agent keeps and compares it, the UUID in
    /// lowercase as Claude Code writes it, or `nil` for one that is no UUID.
    public static func canonical(_ id: String) -> String? {
        UUID(uuidString: id)?.uuidString.lowercased()
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case configFolder = "config_folder"
    }
}
