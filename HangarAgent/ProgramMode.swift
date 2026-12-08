//
//  ProgramMode.swift
//  Hangar Agent
//

import HangarRelay

/// What Hangar Agent's program was started to be, told apart by its first argument.
///
/// | Command line | What it is |
/// |---|---|
/// | `Hangar Agent daemon` | The daemon of this copy, which starts the sessions (`SessionDaemon`) |
/// | `Hangar Agent daemon --socket <absolute path>` | A daemon on a socket of its own, for tests and by hand, which keeps no catalog |
/// | `Hangar Agent daemon --socket <absolute path> --catalog <absolute path>` | The same, which keeps the catalog in a folder of its own, served on `agent` beside its socket |
/// | `… --catalog <absolute path> --agent <number>` | The same, saying another build number than its bundle's, so that a test can hand the catalog over between two copies |
/// | `Hangar Agent session start\|serve\|connect\|end <session>` | A session's program, as `hangar-session` is on Linux |
/// | anything else | Nothing: it says how it is started |
///
/// It is never an app with a window (`LSUIElement`): opened from the Finder, it only
/// says how it is started, and exits.
///
/// Whatever comes after `session` is read by the session's own code, which also says
/// how it is started when that cannot be read.
nonisolated enum ProgramMode: Equatable, Sendable {
    /// A session's program. What it is asked to do is in the arguments from the
    /// word `session` on, which stands where a program's own name is otherwise.
    case session(arguments: [String])

    /// The daemon.
    ///
    /// - Parameters:
    ///   - socket: The socket it listens on, or `nil` for the one of this copy
    ///     (`DaemonSocket`).
    ///   - catalog: The folder of the catalog it keeps when it is on a socket of its
    ///     own, or `nil` for none then. The daemon of a copy keeps its build's.
    ///   - agent: The build number it says it is, in place of its bundle's, or
    ///     `nil` for its bundle's.
    case daemon(socket: String?, catalog: String? = nil, agent: Int? = nil)

    /// Anything that cannot be read: the program says how it is started, and does
    /// nothing.
    case usage

    /// What the program prints when it cannot read what it was asked. A session's
    /// program has a usage of its own (`SessionCommand`).
    static let usageText = """
        usage: Hangar Agent daemon [--socket <absolute path> [--catalog <absolute path> [--agent <number>]]]
               Hangar Agent session start|serve|connect|end <session>

        """

    /// Reads a command line.
    ///
    /// - Parameter arguments: The command line, with the program's own name first.
    init(arguments: [String]) {
        guard arguments.count >= 2 else {
            self = .usage

            return
        }

        let options = Array(arguments.dropFirst(2))

        switch arguments[1] {
        case DaemonProgram.sessionWord:
            self = .session(arguments: Array(arguments.dropFirst()))

        case DaemonProgram.daemonWord:
            self = Self.daemon(options: options)

        default:
            self = .usage
        }
    }

    /// What `daemon` with these words after it means.
    private static func daemon(options: [String]) -> ProgramMode {
        if options.isEmpty {
            return .daemon(socket: nil)
        }

        guard [2, 4, 6].contains(options.count), options.allSatisfy({ !$0.isEmpty }) else {
            return .usage
        }

        guard options[0] == DaemonProgram.socketOption, options[1].hasPrefix("/") else {
            return .usage
        }

        guard options.count > 2 else {
            return .daemon(socket: options[1])
        }

        guard options[2] == DaemonProgram.catalogOption, options[3].hasPrefix("/") else {
            return .usage
        }

        guard options.count == 6 else {
            return .daemon(socket: options[1], catalog: options[3])
        }

        guard options[4] == DaemonProgram.agentOption, let agent = Int(options[5]), agent >= 0 else {
            return .usage
        }

        return .daemon(socket: options[1], catalog: options[3], agent: agent)
    }
}
