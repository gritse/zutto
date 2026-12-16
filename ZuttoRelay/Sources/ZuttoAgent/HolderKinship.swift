//
//  HolderKinship.swift
//  Zutto Agent
//

import ZuttoRelay

/// Which of the holders the system lists in the sessions' folder are this agent's to
/// adopt and end: those of its own program, and those of the program of another copy
/// of the agent beside its own, whose daemon handed the catalog over or is gone.
///
/// Zutto Agent's program on a Mac runs from a copy of the agent the app made, one for
/// each build (`CopyKinship`). `zutto-session` is one program wherever it runs from
/// (`OneProgramKinship`): every holder it lists is its own.
nonisolated protocol HolderKinship: Sendable {
    /// Whether a holder runs this agent's program.
    func isOwn(_ holder: HolderProcess) -> Bool

    /// The build of the copy whose program a holder runs, when it is a copy beside
    /// this agent's, its own among them, or `nil` for a holder of no such copy.
    func copy(of holder: HolderProcess) -> String?
}

extension Holders {
    /// The kinship of the holders of a program, whose path, every link followed, is
    /// the executable: copies of Zutto Agent, which takes the word `session` before a
    /// session's, or one program, the tool.
    nonisolated static func kinship(of program: SessionProgram, executable: String) -> any HolderKinship {
        program.words == [DaemonProgram.sessionWord] ? CopyKinship(executable: executable) : OneProgramKinship()
    }
}
