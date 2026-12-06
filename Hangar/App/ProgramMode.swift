//
//  ProgramMode.swift
//  Hangar
//

/// What Hangar's program was started to be, when that is not the app with its window.
///
/// The one program in `Contents/MacOS` is three things, told apart by its first
/// argument:
///
/// | Command line | What it is |
/// |---|---|
/// | `Hangar` | The app. Also with any arguments the system or Xcode adds, which start with a dash. |
/// | `Hangar session start\|serve\|connect\|end <session>` | A session's program, as `hangar-session` is on Linux |
/// | `Hangar daemon` | The daemon of this build, which starts the sessions (`SessionDaemon`) |
/// | `Hangar daemon --socket <absolute path>` | A daemon on a socket of its own, for tests and by hand |
/// | `daemon` with anything else | Nothing: it says how it is started |
///
/// A session has to be this program and no helper beside it: what macOS grants
/// Hangar, it grants by the program that answers for a process, and a helper is
/// another program to it (`docs/server-research.md`, section 12.10).
///
/// Only the first argument decides whether this is the app. Whatever comes after
/// `session` is read by the session's own code, which also says how it is started
/// when that cannot be read.
nonisolated enum ProgramMode: Equatable, Sendable {
    /// A session's program. What it is asked to do is in the arguments from the
    /// word `session` on, which stands where a program's own name is otherwise.
    case session(arguments: [String])

    /// The daemon.
    ///
    /// - Parameter socket: The socket it listens on, or `nil` for the one of this
    ///   build (`DaemonSocket`).
    case daemon(socket: String?)

    /// A mode's word with something after it that cannot be read: the program
    /// says how it is started, and does nothing.
    case usage

    /// The word that asks for a session's program.
    static let sessionWord = "session"

    /// The word that asks for the daemon.
    static let daemonWord = "daemon"

    /// The option that names the socket a daemon listens on.
    static let socketOption = "--socket"

    /// What the program prints when a mode's word is followed by what cannot be
    /// read. A session's program has a usage of its own (`SessionCommand`).
    static let usageText = """
        usage: Hangar daemon [--socket <absolute path>]
               Hangar session start|serve|connect|end <session>

        """

    /// Reads a command line.
    ///
    /// - Parameter arguments: The command line, with the program's own name first.
    /// - Returns: `nil` when the program was started to be the app.
    init?(arguments: [String]) {
        guard arguments.count >= 2 else {
            return nil
        }

        let options = Array(arguments.dropFirst(2))

        switch arguments[1] {
        case Self.sessionWord:
            self = .session(arguments: Array(arguments.dropFirst()))

        case Self.daemonWord:
            self = Self.daemon(options: options)

        default:
            return nil
        }
    }

    /// What `daemon` with these words after it means.
    private static func daemon(options: [String]) -> ProgramMode {
        if options.isEmpty {
            return .daemon(socket: nil)
        }

        guard options.count == 2, options[0] == socketOption, options[1].hasPrefix("/") else {
            return .usage
        }

        return .daemon(socket: options[1])
    }
}
