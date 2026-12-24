//
//  CatalogClaudeAnswer.swift
//  Zutto
//

import ZuttoProtocol

/// What came of asking this Mac's agent which Claude Code sessions run outside its
/// catalog (`claude_sessions`), for the import.
public nonisolated enum CatalogClaudeAnswer: Equatable, Sendable {
    /// The sessions it listed.
    case listed([CatalogClaudeSession])

    /// It answered with this status: 64 from an agent too old to know the ask, 69
    /// when it found no `claude`, 75 when `claude` did not answer.
    case refused(status: Int32?)

    /// The agent was given up before it answered.
    case notReached
}
