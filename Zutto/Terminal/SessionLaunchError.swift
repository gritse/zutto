//
//  SessionLaunchError.swift
//  Zutto
//

import Darwin
import ZuttoRelay

/// Why no session could be started for a tab, or reached once it was.
nonisolated enum SessionLaunchError: Error, Equatable {
    /// Zutto does not know where its own program is, which is what a session on
    /// this Mac is started from. For a program that carries the protocol
    /// (`SessionBridgeLauncher`): no program was named.
    case missingExecutable

    /// The path of the session's socket has this many bytes, more than an address
    /// holds: the user's temporary folder is unusually deep.
    case pathTooLong(bytes: Int)

    /// The program could not be started, for this reason.
    case spawn(reason: String)

    /// Starting the session ended with this status, and this was said: by the
    /// daemon, or by the session's program when the app ran it itself
    /// (`SessionExitStatus`).
    case startFailed(status: Int32, message: String)

    /// The session's program did not end its start in time, and was ended.
    case timedOut

    /// The session was started and could not be connected to, with the system's
    /// `errno`.
    case unreachable(errno: Int32)

    /// The pipes to a program that carries the protocol could not be made, with the
    /// system's `errno` (`SessionBridgeLauncher`).
    case pipes(errno: Int32)

    /// The machine a session is on was not reached: `ssh` itself failed, was ended,
    /// or did not come back in time.
    ///
    /// - Parameter reason: What `ssh` said last, on one line, or nothing when it
    ///   said nothing.
    case hostNotReached(reason: String)

    /// The machine was reached, and its shell did not find `zutto-session`.
    case toolMissing

    /// The machine was reached, and what its shell found as `zutto-session`
    /// cannot be run there.
    case toolNotRunnable

    /// The `zutto-session` on the machine is older than this app needs: it does
    /// not know a command, or cannot choose a shell itself.
    case toolTooOld

    /// `zutto-session` on the machine ended this command with a status that says
    /// it failed.
    case remoteFailed(command: String, status: Int32)

    /// The machine's `sshd` refused one more session on the shared connection: it
    /// takes only so many (`MaxSessions`). The connection is as good as it was.
    case sessionsRefused

    /// The machine of this kind was reached, and has no agent's program: on a Mac no
    /// link to an agent of this build kind (Zutto is not installed there, was never
    /// opened there, or background sessions are switched off), on Linux no
    /// `zutto-session` where it is looked for.
    case agentMissing(RemoteMachineKind)

    /// The agent's program on the machine of this kind is older than this app needs.
    case agentTooOld(RemoteMachineKind)

    /// Whether the failure is one of reaching a session on another machine, or of
    /// the program there. Trying again can help with those: the machine comes back,
    /// the person logs in, or copies the program there.
    var isAboutAnotherMachine: Bool {
        switch self {
        case .hostNotReached, .toolMissing, .toolNotRunnable, .toolTooOld, .remoteFailed, .sessionsRefused, .agentMissing, .agentTooOld: true
        case .missingExecutable, .pathTooLong, .spawn, .startFailed, .timedOut, .unreachable, .pipes: false
        }
    }

    /// The failure in words, for the log. What the tab says to the person is worded
    /// from the value, in `SessionLoss+Text.swift`.
    var message: String {
        switch self {
        case .missingExecutable:
            "Zutto does not know where its own program is"

        case .pathTooLong(let bytes):
            "the socket's path is \(bytes) bytes long, and at most \(SessionSocket.maxPathLength) fit"

        case .spawn(let reason):
            reason

        case .startFailed(let status, let message):
            "starting the session ended with status \(status): \(message)"

        case .timedOut:
            "starting the session did not end in time"

        case .unreachable(let code):
            "the session could not be connected to: \(String(cString: strerror(code)))"

        case .pipes(let code):
            "no pipe could be made: \(String(cString: strerror(code)))"

        case .hostNotReached(let reason):
            reason.isEmpty ? "the machine was not reached" : "the machine was not reached: \(reason)"

        case .toolMissing:
            "zutto-session was not found on the machine"

        case .toolNotRunnable:
            "zutto-session on the machine cannot be run"

        case .toolTooOld:
            "zutto-session on the machine is older than this app needs"

        case .remoteFailed(let command, let status):
            "zutto-session \(command) ended with status \(status) on the machine"

        case .sessionsRefused:
            "the machine's ssh server refused one more session on the shared connection (MaxSessions)"

        case .agentMissing(.mac):
            "the Mac has no link to Zutto Agent of this build kind"

        case .agentMissing(.linux):
            "zutto-session was not found on the machine"

        case .agentTooOld(.mac):
            "Zutto Agent on the Mac is older than this app needs"

        case .agentTooOld(.linux):
            "zutto-session on the machine is older than this app needs"
        }
    }
}
