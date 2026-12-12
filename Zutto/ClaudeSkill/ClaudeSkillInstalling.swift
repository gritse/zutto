//
//  ClaudeSkillInstalling.swift
//  Zutto
//

/// Writes Zutto's skill for Claude Code (`ClaudeSkillText`) where Claude Code finds
/// it, and keeps it up to date without ever writing over the person's own edits: it
/// remembers what it wrote last, and rewrites only a file that is still that.
protocol ClaudeSkillInstalling {
    /// Whether the skill's file is there, written by Zutto or by the person.
    var isInstalled: Bool { get }

    /// The skill's folder, as the offer names it: with `~` for the home folder.
    var skillFolder: String { get }

    /// Whether `claude` is found where Zutto looks for it (`ClaudeExecutable`).
    var claudeIsFound: Bool { get }

    /// The folder Claude Code was told to keep its files in (`CLAUDE_CONFIG_DIR`) when
    /// the skill went there, else `nil` for `~/.claude`.
    var configFolder: String? { get }

    /// Whether the offer to add the skill was shown before.
    var wasOffered: Bool { get }

    /// Remembers that the offer was shown.
    func rememberOffer()

    /// At launch: rewrites the file when it is what Zutto wrote last and the text
    /// changed since. An edited file, or one that is gone, is left as it is.
    func updateIfUnedited()

    /// Writes the skill when it is not there, or is what Zutto wrote last; an edited
    /// file is kept.
    func install() throws(ClaudeSkillError)
}
