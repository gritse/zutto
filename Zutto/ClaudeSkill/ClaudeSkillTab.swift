//
//  ClaudeSkillTab.swift
//  Zutto
//

/// The tab that runs Claude Code to configure Zutto: on this Mac, in the config
/// folder, with the line that starts Claude Code entered once its shell shows a prompt.
nonisolated struct ClaudeSkillTab: Equatable, Sendable {
    /// The config folder, where the shell starts.
    let folder: String

    /// The line entered in it (`ClaudeSkillLine`).
    let line: String
}
