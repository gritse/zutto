//
//  SavedClaudeSession.swift
//  Hangar
//

/// A Claude Code session as it is kept between launches, with the tab it ran in.
nonisolated struct SavedClaudeSession: Codable, Equatable, Sendable {
    /// The id of the session, which the tab's next shell is asked to resume.
    var id: String

    /// The folder that Claude Code was told to keep its files in. Left out when it was
    /// told nothing, which is the usual case.
    var configFolder: String?
}
