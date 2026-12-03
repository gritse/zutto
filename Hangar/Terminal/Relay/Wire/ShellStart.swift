//
//  ShellStart.swift
//  Hangar
//

/// What a shell is started with, as the window tells it to the session.
nonisolated struct ShellStart: Codable, Equatable, Sendable {
    /// The shell's path.
    var executable: String

    /// Its environment, as `NAME=value` entries.
    var environment: [String]

    /// What the shell finds as its own name, in `argv[0]`.
    var name: String

    /// Where it starts.
    var directory: String

    private enum CodingKeys: String, CodingKey {
        case executable, environment, name, directory
    }
}
