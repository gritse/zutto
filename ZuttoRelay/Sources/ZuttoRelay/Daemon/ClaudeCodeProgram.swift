//
//  ClaudeCodeProgram.swift
//  Zutto
//

import Foundation

/// Claude Code as Zutto tells it apart and asks it: by its executable, with
/// `claude agents --json`, which lists every session that runs with its process and
/// its id, and by the transcript a session with a conversation has. Zutto Agent
/// finds the Claude Code session of each of its sessions so (`CatalogClaude`), and
/// the app those of tabs that are not the agent's.
public nonisolated enum ClaudeCodeProgram {
    /// The variable that tells Claude Code where to keep its files.
    public static let configFolderVariable = "CLAUDE_CONFIG_DIR"

    /// What `claude` is asked with to list its sessions.
    public static let listingArguments = ["agents", "--json"]

    /// Where Claude Code's own installer and the usual package managers put it, under
    /// the home folder or at a fixed place.
    public static let usualFolders = ["~/.local/bin", "~/.claude/local", "/opt/homebrew/bin", "/usr/local/bin"]

    /// Whether an executable is Claude Code's own: a file named `claude`, or a file
    /// right inside a `claude/versions` folder, where its installer keeps each version
    /// under its number, as in `~/.local/share/claude/versions/2.1.330`.
    ///
    /// Zutto runs this executable to ask for its sessions, so it has to be sure what
    /// it is. That a terminal reports Claude Code's status is not enough: over `ssh`
    /// the status comes from another machine, and the program in the foreground here
    /// is `ssh`. Claude Code run by `node`, as an npm install does, is not recognized
    /// either.
    public static func isClaudeCode(executable: String) -> Bool {
        let file = URL(fileURLWithPath: executable)

        if file.lastPathComponent == "claude" {
            return true
        }

        // A folder named `claude` further up says nothing: it may be a home folder.
        return file.deletingLastPathComponent().pathComponents.suffix(2) == ["claude", "versions"]
    }

    /// The search path `claude` is run with: its own folder and the usual folders in
    /// front of the caller's. A Claude Code that was installed with a package manager
    /// is a script, and finds the program that runs it, `node`, on the search path.
    /// An app started from the Finder, and an agent, have only the system's folders
    /// there.
    public static func searchPath(for executable: String, callerPath: String?) -> String {
        let own = (executable as NSString).deletingLastPathComponent
        let usual = usualFolders.map { ($0 as NSString).expandingTildeInPath }
        let caller = (callerPath ?? "").split(separator: ":").map(String.init)

        var folders: [String] = []

        for folder in [own] + usual + caller where !folders.contains(folder) {
            folders.append(folder)
        }

        return folders.joined(separator: ":")
    }

    /// A session as `claude agents --json` lists it: only the fields that are used
    /// are read, each on its own, so that a field Claude Code adds, drops or prints
    /// in another form elsewhere changes nothing here.
    public struct Listed: Decodable, Equatable, Sendable {
        public let pid: Int32?
        public let sessionId: String?
        public let name: String?

        public init(pid: Int32?, sessionId: String?, name: String?) {
            self.pid = pid
            self.sessionId = sessionId
            self.name = name
        }

        private enum CodingKeys: String, CodingKey {
            case pid, sessionId, name
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)

            pid = try? values.decode(Int32.self, forKey: .pid)
            sessionId = try? values.decode(String.self, forKey: .sessionId)
            name = try? values.decode(String.self, forKey: .name)
        }
    }

    /// The session a process runs, as the listing has it, or `nil` when it lists
    /// none for it, which it does for about a second after the session starts, or
    /// cannot be read.
    public static func listed(ofProcess pid: Int32, in output: Data) -> Listed? {
        listedSessions(in: output)?.first { $0.pid == pid && $0.sessionId != nil }
    }

    /// Every entry of the listing, or `nil` when it cannot be read.
    public static func listedSessions(in output: Data) -> [Listed]? {
        try? JSONDecoder().decode([Listed].self, from: output)
    }

    /// What brings a session back when it is entered in a shell.
    ///
    /// The command is `claude` by its name, so that an alias or a function the person
    /// has for it applies. The config folder is set in front of it, which keeps the
    /// alias, as running it through `env` would not.
    ///
    /// The id and the folder come from a file and end up in a shell. The id is used
    /// only when it is a UUID, as every id of Claude Code is, and is written out anew
    /// from that UUID. The folder is used only when it is an absolute path without
    /// control characters, and is quoted. Otherwise there is no command.
    ///
    /// - Parameter resuming: Whether the session is resumed. A session that holds no
    ///   conversation cannot be, and Claude Code is started anew in its place.
    public static func command(id: String, configFolder: String?, resuming: Bool) -> String? {
        guard let uuid = UUID(uuidString: id) else {
            return nil
        }

        var words: [String] = []

        if let configFolder {
            guard let folder = quoted(configFolder) else {
                return nil
            }

            words.append("\(configFolderVariable)=\(folder)")
        }

        words.append("claude")

        if resuming {
            words += ["--resume", uuid.uuidString.lowercased()]
        }

        return words.joined(separator: " ")
    }

    /// Whether Claude Code keeps a conversation for the session in the config folder,
    /// or `nil` when that cannot be told: without the folder of conversations, Claude
    /// Code may keep them elsewhere by now. It may block on a volume that does not
    /// answer.
    public static func hasTranscript(of id: String, in configFolder: URL) -> Bool? {
        let projects = configFolder.appending(path: "projects")

        guard let folders = try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) else {
            return nil
        }

        return folders.contains { folder in
            FileManager.default.fileExists(atPath: folder.appending(path: "\(id).jsonl").path)
        }
    }

    /// The folder in single quotes, inside which a shell reads every character as it
    /// is, or `nil` for what is not a path Claude Code would take.
    private static func quoted(_ folder: String) -> String? {
        guard folder.hasPrefix("/") else {
            return nil
        }

        guard !folder.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return nil
        }

        // A single quote ends the quoting, is written escaped, and starts it again:
        // each one, by Unicode scalars, as a shell reads them. One with a combining
        // mark after it is another character to Swift, and the same quote to a shell.
        var quoted = String.UnicodeScalarView()

        for scalar in folder.unicodeScalars {
            if scalar == "'" {
                quoted.append(contentsOf: "'\\''".unicodeScalars)
            } else {
                quoted.append(scalar)
            }
        }

        return "'" + String(quoted) + "'"
    }
}
