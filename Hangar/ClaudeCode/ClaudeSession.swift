//
//  ClaudeSession.swift
//  Hangar
//

import Foundation
import HangarRelay

/// A Claude Code session that runs in a tab: its id, and where the Claude Code that runs
/// it keeps its files.
nonisolated struct ClaudeSession: Equatable, Sendable {
    /// The variable that tells Claude Code where to keep its files.
    static let configFolderVariable = ClaudeCodeProgram.configFolderVariable

    /// The id Claude Code lists the session under.
    var id: String

    /// The folder Claude Code was told to keep its files in. Nil when it was told
    /// nothing and keeps them in `~/.claude`.
    ///
    /// A Claude Code with another folder has its own sessions and conversations, so the
    /// session is found, and brought back, only with the same folder.
    var configFolder: String?

    /// What brings the session back when it is entered in a shell, or `nil` for an id
    /// or a folder that cannot be (`ClaudeCodeProgram.command`).
    ///
    /// - Parameter resuming: Whether the session is resumed. A session that holds no
    ///   conversation cannot be, and Claude Code is started anew in its place.
    func command(resuming: Bool) -> String? {
        ClaudeCodeProgram.command(id: id, configFolder: configFolder, resuming: resuming)
    }
}
