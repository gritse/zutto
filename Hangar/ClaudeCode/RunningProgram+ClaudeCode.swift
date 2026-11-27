//
//  RunningProgram+ClaudeCode.swift
//  Hangar
//

import Foundation

nonisolated extension RunningProgram {
    /// Whether the executable is Claude Code's own: a file named `claude`, or a file
    /// right inside a `claude/versions` folder, where its installer keeps each version
    /// under its number, as in `~/.local/share/claude/versions/2.1.330`.
    ///
    /// Hangar runs this executable to ask for its sessions, so it has to be sure what it
    /// is. That a terminal reports Claude Code's status is not enough: over `ssh` the
    /// status comes from another machine, and the program in the foreground here is `ssh`.
    /// Claude Code run by `node`, as an npm install does, is not recognized either.
    var isClaudeCodeExecutable: Bool {
        let file = URL(fileURLWithPath: executable)

        if file.lastPathComponent == "claude" {
            return true
        }

        // A folder named `claude` further up says nothing: it may be a home folder.
        return file.deletingLastPathComponent().pathComponents.suffix(2) == ["claude", "versions"]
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
