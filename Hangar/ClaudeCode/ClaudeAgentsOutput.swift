//
//  ClaudeAgentsOutput.swift
//  Hangar
//

import Foundation

/// Reads what `claude agents --json` prints: a list of the sessions Claude Code runs.
/// Of each session only the process and the session id are read, so that a field Claude
/// Code adds or drops elsewhere changes nothing here.
nonisolated enum ClaudeAgentsOutput {
    /// One session in the list. A session that runs in the background has no process.
    private struct Entry: Decodable {
        let pid: Int32?
        let sessionId: String?
    }

    /// The id of the session the process runs, or `nil` when the list has no session
    /// for it: Claude Code lists a session about a second after it starts.
    static func sessionID(ofProcess pid: Int32, in output: Data) throws(ClaudeSessionError) -> String? {
        let entries: [Entry]

        do {
            entries = try JSONDecoder().decode([Entry].self, from: output)
        } catch {
            throw .unreadable
        }

        return entries.first { $0.pid == pid }?.sessionId
    }
}
