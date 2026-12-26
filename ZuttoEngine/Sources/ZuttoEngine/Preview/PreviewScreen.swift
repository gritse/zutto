//
//  PreviewScreen.swift
//  ZuttoEngine
//

/// What a made-up terminal shows, drawn anew for whatever grid its surface has. What is typed is echoed.
public nonisolated enum PreviewScreen: Sendable {
    /// A shell at its prompt under a few commands and their coloured output.
    case shell

    /// Claude Code in the middle of a conversation, with its box for a message at the bottom.
    case claudeCode
}
