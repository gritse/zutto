//
//  RunningProgram+ClaudeCode.swift
//  Hangar
//

import Foundation
import HangarRelay

nonisolated extension RunningProgram {
    /// Whether the executable is Claude Code's own (`ClaudeCodeProgram.isClaudeCode`):
    /// Hangar runs it to ask for its sessions.
    var isClaudeCodeExecutable: Bool {
        ClaudeCodeProgram.isClaudeCode(executable: executable)
    }

    /// The folder this Claude Code was told to keep its files in, or `nil` when it was
    /// told nothing and keeps them in `~/.claude`. Claude Code takes an absolute path
    /// only, and works the folder out by itself for anything else.
    var claudeConfigFolder: String? {
        guard let folder = environment[ClaudeSession.configFolderVariable], folder.hasPrefix("/") else {
            return nil
        }

        return folder
    }
}
