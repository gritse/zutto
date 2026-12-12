//
//  ClaudeSkillLine.swift
//  Zutto
//

import Foundation

/// The line a tab enters to start Claude Code for configuring Zutto: `claude` with a
/// prompt in plain words, which works also when Claude Code does not see the skill, as
/// `zutto --help` explains itself. `ZUTTO_HOME` goes in front when the app runs with
/// one, as a shell Zutto Agent holds does not have the app's environment, and
/// `CLAUDE_CONFIG_DIR` when the skill went there. A folder with a control character in
/// it, which would type more than the line, is left out: the line is typed into a shell.
nonisolated enum ClaudeSkillLine {
    static let prompt = "Use the zutto skill to help me configure Zutto, the terminal this runs in. Ask me what I would like to change. If you have no such skill, run \"zutto --help\" first."

    static func make(zuttoHome: String?, claudeConfigFolder: String?) -> String {
        var words: [String] = []

        if let zuttoHome, isTypeable(zuttoHome) {
            words.append("\(StorageLocations.homeVariable)=\(quoted(zuttoHome))")
        }

        if let claudeConfigFolder, isTypeable(claudeConfigFolder) {
            words.append("\(ClaudeSession.configFolderVariable)=\(quoted(claudeConfigFolder))")
        }

        return (words + ["claude", quoted(prompt)]).joined(separator: " ")
    }

    /// Whether the text can be typed as it is: not empty, and without control
    /// characters, as a holder's line (`HolderShell.input`).
    static func isTypeable(_ text: String) -> Bool {
        !text.isEmpty && !text.unicodeScalars.contains { $0.value < 0x20 || (0x7F...0x9F).contains($0.value) }
    }

    /// The text in single quotes, inside which a shell reads every character as it is:
    /// a single quote ends the quoting, is written escaped, and starts it again.
    static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
