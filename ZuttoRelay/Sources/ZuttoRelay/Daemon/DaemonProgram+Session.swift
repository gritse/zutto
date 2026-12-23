//
//  DaemonProgram+Session.swift
//  Zutto
//

// What of Zutto Agent's words names the session side: the option a session's command
// has too, and the agent's program as a session's program.

public nonisolated extension DaemonProgram {
    /// The option of `daemon` that names the descriptor it says on whether it serves
    /// the catalog, for the `connect` that started it on Linux (`AgentReadiness`).
    static let readyOption = SessionCommand.readyOption

    /// Zutto Agent's program at a path as a session's program, asked with
    /// `session` before the command.
    static func session(executable: String) -> SessionProgram {
        SessionProgram(executable: executable, words: [sessionWord], name: sessionName)
    }
}
