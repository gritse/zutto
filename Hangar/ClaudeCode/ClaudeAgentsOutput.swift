//
//  ClaudeAgentsOutput.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Reads what `claude agents --json` prints: a list of the sessions Claude Code runs.
/// The reading is the package's (`ClaudeCodeProgram`), which Hangar Agent reads it
/// with too; here a list that cannot be read is an error.
nonisolated enum ClaudeAgentsOutput {
    /// The id of the session the process runs, or `nil` when the list has no session
    /// for it: Claude Code lists a session about a second after it starts.
    static func sessionID(ofProcess pid: Int32, in output: Data) throws(ClaudeSessionError) -> String? {
        guard let entries = ClaudeCodeProgram.listedSessions(in: output) else {
            throw .unreadable
        }

        return entries.first { $0.pid == pid }?.sessionId
    }

    /// Every session that runs in a terminal, in the order Claude Code lists them. A
    /// session in the background, or one that has no id, process or folder yet, is left out.
    static func runningSessions(in output: Data) throws(ClaudeSessionError) -> [RunningClaudeSession] {
        guard let running = ClaudeCodeProgram.running(in: output) else {
            throw .unreadable
        }

        return running.map(RunningClaudeSession.init(listed:))
    }
}
