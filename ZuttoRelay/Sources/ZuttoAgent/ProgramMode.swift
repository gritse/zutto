//
//  ProgramMode.swift
//  Zutto Agent
//

import ZuttoRelay

/// What Zutto Agent's program was started to be, told apart by its first argument.
///
/// | Command line | What it is |
/// |---|---|
/// | `Zutto Agent daemon` | The daemon of this copy, which starts the sessions (`SessionDaemon`) |
/// | `Zutto Agent daemon --socket <absolute path>` | A daemon on a socket of its own, for tests and by hand, which keeps no catalog |
/// | `Zutto Agent daemon --socket <absolute path> --catalog <absolute path>` | The same, which keeps the catalog in a folder of its own, served on `agent` beside its socket |
/// | `… --catalog <absolute path> --agent <number>` | The same, saying another build number than its bundle's, so that a test can hand the catalog over between two copies |
/// | `Zutto Agent session start\|serve\|connect\|end <session>` | A session's program, as `zutto-session` is on Linux |
/// | `zutto-session connect` | The agent's socket on the standard input and output (`AgentBridge`), asked through the stable link (`StableLink`); on Linux the agent's own places, its daemon started first when nobody keeps its catalog (`AgentStart`) |
/// | `zutto-session daemon [--ready-fd <descriptor>]` | On Linux: the agent in its own places (`LinuxAgentPlaces`), as `connect` starts it, saying on the descriptor whether it serves the catalog (`AgentReadiness`) |
/// | `zutto-session push` | Sends the one message to a phone that it is handed on its standard input, and says what came of it (`PushProgram`): the agent of a Linux machine starts it. By hand, with no pipe on its input, it says how it is started |
/// | `zutto-session --version` | Its version and Zutto Agent's build number it was built with |
/// | `zutto-session connect --socket <absolute path> --catalog <absolute path>` | The same, for the agent of a daemon on a socket of its own: for tests and by hand |
/// | `zutto-session attach <absolute path>` | A session's socket on the standard input and output, as `session connect` |
/// | anything else | Nothing: it says how it is started |
///
/// It is never an app with a window (`LSUIElement`): opened from the Finder, it only
/// says how it is started, and exits.
///
/// `zutto-session`, the tool, reads the agent's words too (`Reading.tool`), but not
/// `session`: its own words, `start`, `serve`, `connect <session>` and `end`, are a
/// session's as they are, and so is anything it cannot read, which the session's
/// code says how it is started for. `connect` is the agent's when nothing or
/// `--socket` follows it. `daemon` and `connect` alone are the agent's own places:
/// on Linux the tool is the agent; on a Mac they are a copy's of Zutto Agent, which
/// the tool is not, and it says how it is started (`AgentSystem.tool`).
///
/// Whatever comes after `session` is read by the session's own code, which also says
/// how it is started when that cannot be read.
///
/// `connect` and `attach` are asked through the link, where the program's bundle is
/// not `Bundle.main` (the system does not follow the link for it): they are decided
/// here, from the arguments alone, and never read it.
nonisolated enum ProgramMode: Equatable, Sendable {
    /// Which program's words a command line is read as.
    enum Reading: Equatable, Sendable {
        /// Zutto Agent's: a session's words come after `session`.
        case agent

        /// `zutto-session`'s: a session's words come first.
        case tool
    }

    /// A session's program. What it is asked to do is in the arguments from the
    /// word `session` on, which stands where a program's own name is otherwise, or
    /// the whole command line of the tool.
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
    ///   - ready: The descriptor it says on whether it serves the catalog, for the
    ///     `connect` that started it on Linux, or `nil`. Only the daemon of the
    ///     program's own place takes it.
    case daemon(socket: String?, catalog: String? = nil, agent: Int? = nil, holderShell: String? = nil, ready: Int32? = nil)

    /// The agent's socket on the standard input and output.
    ///
    /// - Parameters:
    ///   - socket: The agent's socket, or `nil` for the one of this copy's build.
    ///   - catalog: The folder of that agent's catalog, whose lock says whether an
    ///     agent is there; `nil` exactly when `socket` is.
    case connect(socket: String?, catalog: String?)

    /// A session's socket, by its absolute path, on the standard input and output.
    case attach(socket: String)

    /// One message to a phone, from the standard input. The tool's alone.
    case push

    /// The program's version and the build number it was built with, printed.
    case version

    /// Anything that cannot be read: the program says how it is started, and does
    /// nothing.
    case usage

    /// What the program prints when it cannot read what it was asked. A session's
    /// program has a usage of its own (`SessionCommand`).
    static let usageText = """
        usage: Zutto Agent daemon [--socket <absolute path> [--catalog <absolute path> [--agent <number>]]]
               Zutto Agent session start|serve|connect|end <session>
               zutto-session connect [--socket <absolute path> --catalog <absolute path>]
               zutto-session attach <absolute path>

        """

    /// What the tool prints when it cannot read the agent's words it was asked.
    static let toolUsageText = """
        usage: zutto-session connect|daemon      on Linux: the agent of the machine
               zutto-session --version
               zutto-session daemon --socket <absolute path> [--catalog <absolute path> [--agent <number>]]
               zutto-session connect --socket <absolute path> --catalog <absolute path>
               zutto-session attach <absolute path>
               zutto-session start|serve|connect|end <session>

        """

    /// What a program that reads a command line this way prints when it cannot read
    /// the agent's words it was asked.
    static func usageText(of reading: Reading) -> String {
        reading == .agent ? usageText : toolUsageText
    }

    /// Reads a command line.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - reading: Whose words they are.
    init(arguments: [String], reading: Reading = .agent) {
        guard reading == .agent || Self.isTheAgents(arguments) else {
            self = .session(arguments: arguments)

            return
        }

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

        case DaemonProgram.connectWord:
            self = Self.connect(options: options)

        case DaemonProgram.attachWord:
            guard options.count == 1, options[0].hasPrefix("/") else {
                self = .usage

                return
            }

            self = .attach(socket: options[0])

        case DaemonProgram.pushWord where options.isEmpty && reading == .tool:
            self = .push

        case DaemonProgram.versionWord where options.isEmpty:
            self = .version

        default:
            self = .usage
        }
    }

    /// Whether the tool's command line is one of the agent's: `daemon`, `attach`,
    /// `push`, `--version`, and `connect` with nothing or `--socket` after it.
    private static func isTheAgents(_ arguments: [String]) -> Bool {
        guard arguments.count >= 2 else {
            return false
        }

        switch arguments[1] {
        case DaemonProgram.daemonWord, DaemonProgram.attachWord:
            return true

        case DaemonProgram.versionWord, DaemonProgram.pushWord:
            return arguments.count == 2

        case DaemonProgram.connectWord:
            return arguments.count == 2 || arguments[2] == DaemonProgram.socketOption

        default:
            return false
        }
    }
}
