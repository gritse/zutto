//
//  CatalogSettings.swift
//  Hangar
//

/// What the Hangar on a Mac tells its agent of its settings, for what the agent does
/// with nobody asking: it brings lost sessions back at its start (0.6). The Hangar
/// on the Mac sends them (`settings`), at every connection and whenever they change;
/// the agent keeps them beside the catalog, so that they hold at the next login.
///
/// ```
/// {"resume_claude":false}
/// ```
///
/// A setting that is left out is as it was, and one that was never told is on. A
/// setting that is not known is skipped.
public nonisolated struct CatalogSettings: Codable, Equatable, Sendable {
    /// Whether a session's new shell is typed the line that brings its Claude Code
    /// session back (`tab-restore-claude-code-session`).
    public var resumeClaude: Bool?

    public init(resumeClaude: Bool? = nil) {
        self.resumeClaude = resumeClaude
    }

    /// Whether a new shell brings Claude Code back: on, unless it was told off.
    public var resumesClaude: Bool {
        resumeClaude ?? true
    }

    /// These settings, with what another told changed and the rest as it was.
    public func taking(_ told: CatalogSettings) -> CatalogSettings {
        CatalogSettings(resumeClaude: told.resumeClaude ?? resumeClaude)
    }

    /// The name of `resumeClaude` in the file and in a request.
    public static let resumeClaudeKey = "resume_claude"

    private enum CodingKeys: String, CodingKey {
        case resumeClaude = "resume_claude"
    }
}
