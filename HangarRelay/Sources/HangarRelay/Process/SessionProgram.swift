//
//  SessionProgram.swift
//  Hangar
//

/// Which program becomes a session, and how it is asked to.
///
/// Two programs can be a session:
///
/// ```
/// hangar-session serve <socket> --ready-fd N          the tool: on a Linux machine, and in tests
/// …/Hangar.app/Contents/MacOS/Hangar session serve …  the app's own program, on this Mac
/// ```
///
/// On a Mac a session has to be the app's own program: what macOS grants the app, as
/// reaching the local network, it grants by the program that answers for a process,
/// and a helper beside the app is another program to it
/// (`docs/server-research.md`, section 12.10). So the app's program is asked with a
/// word before the command, which tells it that it is not started to be the app.
///
/// Whoever runs `SessionProcess` says which program it is, and `start` then starts
/// that program a second time, as the session.
public nonisolated struct SessionProgram: Equatable, Sendable {
    /// The program's absolute path.
    public let executable: String

    /// What stands between the program and the command on its command line: nothing
    /// for the tool, and `session` for the app's program.
    public let words: [String]

    /// What the program calls itself in what it prints: `hangar-session`, or
    /// `Hangar session`.
    public let name: String

    /// Whether a session of this program is started as the process that answers for
    /// itself to the system's privacy, and not whoever started it. Only macOS has
    /// that (`Platform.spawnSession`).
    public let answersForItself: Bool

    public init(executable: String, words: [String], name: String, answersForItself: Bool) {
        self.executable = executable
        self.words = words
        self.name = name
        self.answersForItself = answersForItself
    }

    /// What the tool calls itself.
    public static let toolName = "hangar-session"

    /// The tool, `hangar-session`, at a path: asked with the command alone, and
    /// started as it always was.
    public static func tool(at path: String) -> SessionProgram {
        SessionProgram(executable: path, words: [], name: toolName, answersForItself: false)
    }

    /// The command line that starts this program as the session on a socket, with
    /// the program's path first.
    ///
    /// - Parameter ready: The descriptor the session says on that it listens.
    func serveCommandLine(socket: String, ready: Int32) -> [String] {
        [executable] + words + ["serve", socket, SessionCommand.readyOption, String(ready)]
    }
}
