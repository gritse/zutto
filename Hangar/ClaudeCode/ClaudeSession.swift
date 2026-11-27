//
//  ClaudeSession.swift
//  Hangar
//

import Foundation

/// A Claude Code session that runs in a tab: its id, and where the Claude Code that runs
/// it keeps its files.
nonisolated struct ClaudeSession: Equatable, Sendable {
    /// The variable that tells Claude Code where to keep its files.
    static let configFolderVariable = "CLAUDE_CONFIG_DIR"

    /// The id Claude Code lists the session under.
    var id: String

    /// The folder Claude Code was told to keep its files in. Nil when it was told
    /// nothing and keeps them in `~/.claude`.
    ///
    /// A Claude Code with another folder has its own sessions and conversations, so the
    /// session is found, and brought back, only with the same folder.
    var configFolder: String?

    /// What brings the session back when it is entered in a shell.
    ///
    /// The command is `claude` by its name, so that an alias or a function the person
    /// has for it applies. The config folder is set in front of it, which keeps the
    /// alias, as running it through `env` would not.
    ///
    /// The id and the folder come from a file and end up in a shell. The id is used only
    /// when it is a UUID, as every id of Claude Code is, and is written out anew from
    /// that UUID. The folder is used only when it is an absolute path without control
    /// characters, and is quoted. Otherwise there is no command.
    ///
    /// - Parameter resuming: Whether the session is resumed. A session that holds no
    ///   conversation cannot be, and Claude Code is started anew in its place.
    func command(resuming: Bool) -> String? {
        guard let uuid = UUID(uuidString: id) else {
            return nil
        }

        var words: [String] = []

        if let configFolder {
            guard let folder = Self.quoted(configFolder) else {
                return nil
            }

            words.append("\(Self.configFolderVariable)=\(folder)")
        }

        words.append("claude")

        if resuming {
            words += ["--resume", uuid.uuidString.lowercased()]
        }

        return words.joined(separator: " ")
    }

    /// The folder in single quotes, inside which a shell reads every character as it is,
    /// or `nil` for what is not a path Claude Code would take.
    private static func quoted(_ folder: String) -> String? {
        guard folder.hasPrefix("/") else {
            return nil
        }

        guard !folder.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return nil
        }

        // A single quote ends the quoting, is written escaped, and starts it again.
        return "'" + folder.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
