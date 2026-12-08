//
//  SessionProgram.swift
//  Hangar
//

/// Which program becomes a session, and how it is asked to.
///
/// Two programs can be a session:
///
/// ```
/// hangar-session serve <socket> --ready-fd N                    the tool: on a Linux machine, and in tests
/// …/Hangar Agent.app/Contents/MacOS/Hangar Agent session serve …  Hangar Agent's program, on a Mac
/// ```
///
/// On a Mac a session is Hangar Agent's program, whose daemon starts it: what macOS
/// grants Hangar Agent, as reaching the local network, it grants by the program that
/// answers for a process, and that is the daemon's. So Hangar Agent's program is
/// asked with a word before the command, which tells it that it is not started to be
/// the daemon.
///
/// Whoever runs `SessionProcess` says which program it is, and `start` then starts
/// that program a second time, as the session.
public nonisolated struct SessionProgram: Equatable, Sendable {
    /// The program's absolute path.
    public let executable: String

    /// What stands between the program and the command on its command line: nothing
    /// for the tool, and `session` for Hangar Agent's program.
    public let words: [String]

    /// What the program calls itself in what it prints: `hangar-session`, or
    /// `Hangar Agent session`.
    public let name: String

    public init(executable: String, words: [String], name: String) {
        self.executable = executable
        self.words = words
        self.name = name
    }

    /// What the tool calls itself.
    static let toolName = "hangar-session"

    /// The tool, `hangar-session`, at a path: asked with the command alone, and
    /// started as it always was.
    public static func tool(at path: String) -> SessionProgram {
        SessionProgram(executable: path, words: [], name: toolName)
    }

    /// The command line that starts this program as the session on a socket, with
    /// the program's path first.
    ///
    /// - Parameters:
    ///   - ready: The descriptor the session says on that it listens.
    ///   - shell: The shell a holder of the catalog's starts by itself, if any.
    func serveCommandLine(socket: String, ready: Int32, shell: HolderShell? = nil) -> [String] {
        [executable] + sessionWords + [socket, SessionCommand.readyOption, String(ready), SessionCommand.watchableWord]
            + (shell?.words ?? [])
    }

    /// What stands between the program and the socket on a session's command line:
    /// what tells a session of this program from whatever else the program runs as.
    public var sessionWords: [String] {
        words + ["serve"]
    }
}
