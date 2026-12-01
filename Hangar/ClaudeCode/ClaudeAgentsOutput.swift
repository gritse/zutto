//
//  ClaudeAgentsOutput.swift
//  Hangar
//

import Foundation

/// Reads what `claude agents --json` prints: a list of the sessions Claude Code runs.
/// Only the fields that are used are read, so that a field Claude Code adds or drops
/// elsewhere changes nothing here.
nonisolated enum ClaudeAgentsOutput {
    /// What tells which session a process runs. A session in the background has no process.
    private struct SessionEntry: Decodable {
        let pid: Int32?
        let sessionId: String?
    }

    /// What the import list shows of a session. Every field is read on its own, so that
    /// one Claude Code prints in another form is missing and does not make the list unreadable.
    private struct RunningEntry: Decodable {
        let pid: Int32?
        let sessionId: String?
        let cwd: String?
        let kind: String?
        let name: String?
        let status: String?
        let startedAt: Double?

        private enum CodingKeys: String, CodingKey {
            case pid, sessionId, cwd, kind, name, status, startedAt
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)

            pid = try? values.decode(Int32.self, forKey: .pid)
            sessionId = try? values.decode(String.self, forKey: .sessionId)
            cwd = try? values.decode(String.self, forKey: .cwd)
            kind = try? values.decode(String.self, forKey: .kind)
            name = try? values.decode(String.self, forKey: .name)
            status = try? values.decode(String.self, forKey: .status)
            startedAt = try? values.decode(Double.self, forKey: .startedAt)
        }
    }

    /// The id of the session the process runs, or `nil` when the list has no session
    /// for it: Claude Code lists a session about a second after it starts.
    static func sessionID(ofProcess pid: Int32, in output: Data) throws(ClaudeSessionError) -> String? {
        try entries(of: SessionEntry.self, in: output).first { $0.pid == pid }?.sessionId
    }

    /// Every session that runs in a terminal, in the order Claude Code lists them. A
    /// session in the background, or one that has no id, process or folder yet, is left out.
    static func runningSessions(in output: Data) throws(ClaudeSessionError) -> [RunningClaudeSession] {
        try entries(of: RunningEntry.self, in: output).compactMap { entry in
            guard entry.kind == "interactive", let id = entry.sessionId, let pid = entry.pid, let folder = entry.cwd else {
                return nil
            }

            return RunningClaudeSession(
                id: id,
                pid: pid,
                folder: folder,
                name: entry.name,
                isBusy: entry.status == "busy",
                // Claude Code counts the time in milliseconds.
                startedAt: Date(timeIntervalSince1970: (entry.startedAt ?? 0) / 1000)
            )
        }
    }

    private static func entries<Entry: Decodable>(of type: Entry.Type, in output: Data) throws(ClaudeSessionError) -> [Entry] {
        do {
            return try JSONDecoder().decode([Entry].self, from: output)
        } catch {
            throw .unreadable
        }
    }
}
