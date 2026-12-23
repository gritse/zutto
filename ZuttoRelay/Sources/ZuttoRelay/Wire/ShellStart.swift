//
//  ShellStart.swift
//  Zutto
//

/// What a shell is started with, as the window tells it to the session.
///
/// A window on the same machine as its session says all of it: it knows the person's
/// shell, their environment and the folder. A window on another machine knows none of
/// that, and leaves it out: the session then chooses for itself, on the machine it
/// runs on (`HostShell`). Each of the four is chosen there when it is left out, so
/// a window can also say only where the shell starts.
///
/// A session from before this could be left out reads a start without all four as
/// one it cannot read, and starts nothing for it. A window does not wait to find out:
/// it sends its start behind its `hello`, as always, and when the session's `hello`
/// then does not name the feature (`WireFeature.hostShell`), the window gives the
/// session up as one of an older program (`SessionClient(requiring:)`).
public nonisolated struct ShellStart: Codable, Equatable, Sendable {
    /// The shell's path, or `nil` for the shell of the account the session runs as.
    package var executable: String?

    /// Its environment, as `NAME=value` entries, or `nil` for the session's own,
    /// without what is about the session and not the shell.
    package var environment: [String]?

    /// What the shell finds as its own name, in `argv[0]`, or `nil` for the name
    /// that makes it a login shell.
    package var name: String?

    /// Where it starts, or `nil` for the home folder there.
    package var directory: String?

    /// What the window's terminal is to a program, as `NAME=value` entries: `TERM`
    /// and the like. They are set over whatever environment the shell gets, because
    /// only the window knows them. `nil` from a window that says the whole
    /// environment, which has them in it.
    package var terminalEnvironment: [String]?

    private enum CodingKeys: String, CodingKey {
        case executable, environment, name, directory
        case terminalEnvironment = "terminal_environment"
    }

    public init(
        executable: String? = nil,
        environment: [String]? = nil,
        name: String? = nil,
        directory: String? = nil,
        terminalEnvironment: [String]? = nil
    ) {
        self.executable = executable
        self.environment = environment
        self.name = name
        self.directory = directory
        self.terminalEnvironment = terminalEnvironment
    }
}
