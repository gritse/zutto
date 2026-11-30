//
//  ClaudeSessionListing.swift
//  Hangar
//

/// Tells which Claude Code session a process runs, which sessions run at all, and
/// whether a session holds a conversation to go back to.
protocol ClaudeSessionListing: AnyObject {
    /// The session that runs in the program, or `nil` when Claude Code lists none for
    /// it, which is so for about a second after it starts.
    ///
    /// Cancelling the task that asks ends the question, which then fails.
    ///
    /// - Parameter program: A running Claude Code. Its executable is run to ask, with
    ///   the config folder the program itself has.
    func session(of program: RunningProgram) async throws(ClaudeSessionError) -> ClaudeSession?

    /// Every Claude Code session that runs in a terminal on this Mac, in Hangar or
    /// elsewhere, with the config folder Claude Code has when it is told nothing. Each
    /// says whether it holds a conversation to resume, as `canResume` tells.
    ///
    /// Cancelling the task that asks ends the question, which then fails.
    func runningSessions() async throws(ClaudeSessionError) -> [RunningClaudeSession]

    /// Whether the session can be resumed. A session that never got a prompt cannot:
    /// Claude Code keeps no conversation for it.
    ///
    /// The answer is `false` only when that is certain. When it cannot be told, or not
    /// soon enough, the answer is `true`, and Claude Code says for itself whether it
    /// finds the session.
    func canResume(_ session: ClaudeSession) async -> Bool
}
