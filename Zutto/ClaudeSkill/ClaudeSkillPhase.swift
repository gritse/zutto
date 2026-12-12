//
//  ClaudeSkillPhase.swift
//  Zutto
//

/// Where the window is with configuring Zutto through Claude Code: the offer to add the
/// skill, the word that Claude Code was not found, or a failure.
nonisolated enum ClaudeSkillPhase: Equatable, Sendable {
    /// Nothing is asked.
    case idle

    /// The person is asked: "Configure Zutto with Claude Code?"
    case offered

    /// `claude` was found in none of the places Zutto looks: the person may open the
    /// tab anyway, as their shell may know one.
    case claudeMissing

    /// The skill or the config could not be written. The message says why.
    case failed(message: String)

    /// The tab could not be opened: this Mac's agent, which keeps its tabs, has not
    /// answered yet, or is not reached.
    case tabNotOpened
}
