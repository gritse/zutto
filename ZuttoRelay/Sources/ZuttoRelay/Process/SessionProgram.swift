//
//  SessionProgram.swift
//  Zutto
//

/// Which program becomes a session, and how it is asked to.
///
/// Two programs can be a session:
///
/// ```
/// zutto-session serve <socket> --ready-fd N                    the tool: on a Linux machine, and in tests
/// …/Zutto Agent.app/Contents/MacOS/Zutto Agent session serve …  Zutto Agent's program, on a Mac
/// ```
///
/// On a Mac a session is Zutto Agent's program, whose daemon starts it: what macOS
/// grants Zutto Agent, as reaching the local network, it grants by the program that
/// answers for a process, and that is the daemon's. So Zutto Agent's program is
/// asked with a word before the command, which tells it that it is not started to be
/// the daemon.
///
/// Whoever runs `SessionProcess` says which program it is, and `start` then starts
/// that program a second time, as the session.
public nonisolated struct SessionProgram: Equatable, Sendable {
    /// The program's absolute path: the file a session is started from.
    public let executable: String

    /// What a session's command line names the program as, its first word: the
    /// program's path, where the file it is started from is not (on Linux the tool
    /// starts its sessions from `/proc/self/exe`, the file it runs, whose name the
    /// system would show for them). It is also started from it when the system
    /// refuses the file (`executables`).
    public let firstWord: String

    /// What stands between the program and the command on its command line: nothing
    /// for the tool, and `session` for Zutto Agent's program.
    public let words: [String]

    /// What the program calls itself in what it prints: `zutto-session`, or
    /// `Zutto Agent session`.
    public let name: String

    public init(executable: String, words: [String], name: String, firstWord: String? = nil) {
        self.executable = executable
        self.words = words
        self.name = name
        self.firstWord = firstWord ?? executable
    }

    /// What the tool calls itself.
    public static let toolName = "zutto-session"

    /// The tool, `zutto-session`, at a path: asked with the command alone, and
    /// started as it always was.
    ///
    /// - Parameter firstWord: What its sessions' command lines name it as, where the
    ///   path is not its name: its path with the links followed, else its name.
    public static func tool(at path: String, firstWord: String? = nil) -> SessionProgram {
        SessionProgram(executable: path, words: [], name: toolName, firstWord: firstWord)
    }

    /// The files a session is started from, in order: the program's, and its first
    /// word when that is another absolute path, for a system that refuses the first
    /// (one where `/proc/self/exe` cannot be run).
    var executables: [String] {
        firstWord != executable && firstWord.hasPrefix("/") ? [executable, firstWord] : [executable]
    }

    /// What a session of this program calls its process, which the system shows
    /// (`ps`, `top`, `pgrep`): its first word's last part, as it would be had it been
    /// started from that path.
    var processName: String {
        firstWord.split(separator: "/").last.map(String.init) ?? Self.toolName
    }

    /// The command line that starts this program as the session on a socket, with
    /// its first word first.
    ///
    /// - Parameters:
    ///   - ready: The descriptor the session says on that it listens.
    ///   - shell: The shell a holder of the catalog's starts by itself, if any.
    func serveCommandLine(socket: String, ready: Int32, shell: HolderShell? = nil) -> [String] {
        [firstWord] + sessionWords + [socket, SessionCommand.readyOption, String(ready), SessionCommand.watchableWord]
            + (shell?.words ?? [])
    }

    /// What stands between the program and the socket on a session's command line:
    /// what tells a session of this program from whatever else the program runs as.
    public var sessionWords: [String] {
        words + ["serve"]
    }
}
