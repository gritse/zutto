//
//  RunningProgram.swift
//  Hangar
//

/// The program in the foreground of a tab's terminal: which process it is, where its
/// executable is, and the environment it was started with.
nonisolated struct RunningProgram: Equatable, Sendable {
    let pid: Int32

    /// The full path of its executable.
    let executable: String

    /// The variables it was started with. It is kept in memory only, and never logged:
    /// an environment can hold secrets.
    var environment: [String: String] = [:]
}
