//
//  CatalogLimits.swift
//  Zutto
//

import Foundation

/// How much a Zutto may put into the catalog, so that the whole of it, as a
/// snapshot or the answer to `list`, always fits a line on the agent's socket
/// (`DaemonLineReader.longLength`, 8 MiB): with every field at its longest, the
/// workspaces come to about 120 KiB, the sessions to about 600 KiB and the folders,
/// each in another, with every workspace in one and the order, to about 60 KiB. Each
/// text being quotes, which are written twice, with every session's title, and every
/// session a pane of a split, that is about 1 MiB. The statuses are the rest: as many
/// records a session as a terminal has to keep, each with a time of the most digits for
/// every state, about 5.6 MiB of the fullest snapshot's 6.6 MiB
/// (`CatalogLimitsTests`), which is why the line is 8 MiB from 0.1.9. A request over a
/// limit does not fit the catalog, and is answered with 65.
///
/// What the agent writes itself, a session's Claude Code session, keeps to the
/// limits of text too, and so do the statuses and titles it tells in a snapshot.
public nonisolated enum CatalogLimits {
    /// The most bytes a name, a symbol or a colour has.
    public static let textBytes = 256

    /// The most bytes a directory has, the system's own limit of a path.
    public static let directoryBytes = 1024

    /// The most workspaces a catalog has.
    public static let workspaces = 128

    /// The most sessions a catalog has.
    public static let sessions = 256

    /// The most folders a catalog has (0.1.6).
    public static let folders = 128

    /// The most panes a split has: a window keeps every pane it shows attached, and
    /// at most eight tabs of a machine attached over one `ssh` connection.
    public static let splitPanes = 8

    /// The most records of a program's status the agent keeps of a session: as many as
    /// the status protocol (OSC 7501) says that a terminal has to support at least. The
    /// session's own terminal keeps up to 256, but what a program reports is the
    /// agent's to bound, as the snapshot that carries it has to fit its line.
    public static let statusRecords = 64

    /// The most bytes of a record's `id` and `app`, which are the protocol's own
    /// limits: the session's terminal refuses a report with a longer one, or with
    /// another character than ASCII letters, digits and `_ . + -`, and `/` in an `id`,
    /// so neither is ever cut here.
    public static let statusIDBytes = 128
    public static let statusAppBytes = 32

    /// The most bytes of a word that says a state.
    public static let statusTextBytes = 16

    /// The most bytes of a session's title the agent keeps.
    public static let titleBytes = 96

    /// The most programs that come back with their tabs the agent keeps of what a
    /// Zutto tells (`CatalogSettings.restorePrograms`), and the most bytes of a
    /// program's name.
    public static let restoredPrograms = 32
    public static let programNameBytes = 64

    /// The most Claude Code sessions the answer to `claude_sessions` lists: with
    /// every field at its longest, about 90 KiB.
    public static let claudeSessions = 64

    /// A Claude Code session as the answer to `claude_sessions` lists it: its id in
    /// lowercase, its name kept as a name, its state as a status, or `nil` for one
    /// whose id is no UUID
    /// or whose directory is longer than a directory the catalog takes, as an
    /// import could not resume it.
    public static func kept(_ session: CatalogClaudeSession) -> CatalogClaudeSession? {
        guard let id = CatalogClaude.canonical(session.id), (session.directory?.utf8.count ?? 0) <= directoryBytes else {
            return nil
        }

        var kept = session

        kept.id = id
        kept.name = session.name.map { self.kept($0, bytes: textBytes) }
        kept.state = session.state.map { self.kept($0, bytes: statusTextBytes) }

        return kept
    }

    /// A text a program or a shell chose, kept as the agent tells it: without control
    /// characters, which would be written six times as long, and cut, at a character,
    /// to so many bytes.
    public static func kept(_ text: String, bytes limit: Int) -> String {
        let shown = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F }))

        guard shown.utf8.count > limit else {
            return shown
        }

        var cut = ""

        for character in shown {
            guard cut.utf8.count + String(character).utf8.count <= limit else {
                break
            }

            cut.append(character)
        }

        return cut
    }

    /// What a program reported, bounded as the agent keeps it: of more records than are
    /// kept, those that were updated last, as a terminal lists the one updated longest
    /// ago first and the protocol has it drop that one first. Which record counts for
    /// more is for whoever shows them to say, not for the agent. Of the times a
    /// record's states began, it keeps those of the states this build knows, each after
    /// 1970, so at most one for each state, and none where nothing is left. Quotes and
    /// backslashes, which no terminal takes in these words and which are written twice,
    /// are left out, so that the records fit their line whatever a holder says.
    public static func kept(_ records: [CatalogProgramStatus]) -> [CatalogProgramStatus] {
        records.suffix(statusRecords).map { record in
            CatalogProgramStatus(
                id: kept(word: record.id, bytes: statusIDBytes),
                state: kept(word: record.state, bytes: statusTextBytes),
                app: record.app.map { kept(word: $0, bytes: statusAppBytes) },
                entered: kept(entered: record.entered)
            )
        }
    }

    /// A word of a record as the agent keeps it: a text without quotes and backslashes.
    private static func kept(word: String, bytes limit: Int) -> String {
        kept(String(String.UnicodeScalarView(word.unicodeScalars.filter { $0 != "\"" && $0 != "\\" })), bytes: limit)
    }

    /// The times a record's states began, by the states' names, as the agent keeps
    /// them: those of the states this build knows, each after 1970, or `nil` when
    /// none is left.
    static func kept(entered times: [String: Int]?) -> [String: Int]? {
        let kept = (times ?? [:]).filter { RelayProgramStatus.State(rawValue: $0.key) != nil && $0.value > 0 }

        return kept.isEmpty ? nil : kept
    }

    /// Whether a text names a program that can come back with its tab: the name of
    /// a file alone, without its folder, of ASCII letters, digits and `. _ + - @`, so
    /// that it is typed into every shell as it is, not beginning with `-`, which a
    /// shell reads as an option, and neither `.` nor `..`.
    public static func isProgramName(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= programNameBytes, !name.hasPrefix("-"), name != ".", name != ".." else {
            return false
        }

        return name.unicodeScalars.allSatisfy { programNameCharacters.contains($0) }
    }

    private static let programNameCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._+-@".unicodeScalars)

    /// The programs that come back with their tabs as the agent keeps them of what
    /// it was told: those that are names, each once, in their order, as many as are
    /// kept, and never Claude Code, which has a setting and a way back of its own.
    public static func kept(programs: [String]) -> [String] {
        var kept: [String] = []

        for name in programs where isProgramName(name) && name != claudeCode && !kept.contains(name) {
            kept.append(name)

            if kept.count == restoredPrograms {
                break
            }
        }

        return kept
    }

    /// The name Claude Code is started by.
    private static let claudeCode = "claude"

    /// What runs in a session, its paths bounded as a directory is.
    public static func kept(_ facts: CatalogFacts) -> CatalogFacts {
        var kept = facts

        kept.directory = facts.directory.flatMap { $0.utf8.count <= directoryBytes ? $0 : nil }
        kept.executable = facts.executable.flatMap { $0.utf8.count <= directoryBytes ? $0 : nil }

        return kept
    }

    /// What is too long in a request, in words, or `nil` when nothing is.
    static func overLong(_ request: CatalogRequest) -> String? {
        let texts = [("name", request.name), ("icon", request.icon), ("color", request.color)]

        for (field, text) in texts where (text?.utf8.count ?? 0) > textBytes {
            return "a \(field) has at most \(textBytes) bytes"
        }

        guard (request.directory?.utf8.count ?? 0) <= directoryBytes else {
            return "a directory has at most \(directoryBytes) bytes"
        }

        return nil
    }
}
