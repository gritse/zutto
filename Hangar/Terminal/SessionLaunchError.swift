//
//  SessionLaunchError.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Why no session could be started for a tab, or reached once it was.
nonisolated enum SessionLaunchError: Error, Equatable {
    /// `hangar-session` is not where the app keeps it.
    case missingExecutable

    /// The path of the session's socket has this many bytes, more than an address
    /// holds: the user's temporary folder is unusually deep.
    case pathTooLong(bytes: Int)

    /// The program could not be started, for this reason.
    case spawn(reason: String)

    /// `hangar-session start` ended with this status, and said this.
    case startFailed(status: Int32, message: String)

    /// `hangar-session start` did not end in time, and was ended.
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

    /// The machine was reached, and its shell did not find `hangar-session`.
    case toolMissing

    /// The machine was reached, and what its shell found as `hangar-session`
    /// cannot be run there.
    case toolNotRunnable

    /// The `hangar-session` on the machine is older than this app needs: it does
    /// not know a command, or cannot choose a shell itself.
    case toolTooOld

    /// `hangar-session` on the machine ended this command with a status that says
    /// it failed.
    case remoteFailed(command: String, status: Int32)

    /// Whether the failure is one of reaching a session on another machine, or of
    /// the program there. Trying again can help with those: the machine comes back,
    /// the person logs in, or copies the program there.
    var isAboutAnotherMachine: Bool {
        switch self {
        case .hostNotReached, .toolMissing, .toolNotRunnable, .toolTooOld, .remoteFailed: true
        case .missingExecutable, .pathTooLong, .spawn, .startFailed, .timedOut, .unreachable, .pipes: false
        }
    }

    /// The failure in words, for the log. What the tab says to the person is worded
    /// from the value, in `SessionLoss+Text.swift`.
    var message: String {
        switch self {
        case .missingExecutable:
            "hangar-session is missing from the app"

        case .pathTooLong(let bytes):
            "the socket's path is \(bytes) bytes long, and at most \(SessionSocket.maxPathLength) fit"

        case .spawn(let reason):
            reason

        case .startFailed(let status, let message):
            "hangar-session start ended with status \(status): \(message)"

        case .timedOut:
            "hangar-session start did not end in time"

        case .unreachable(let code):
            "the session could not be connected to: \(String(cString: strerror(code)))"

        case .pipes(let code):
            "no pipe could be made: \(String(cString: strerror(code)))"

        case .hostNotReached(let reason):
            reason.isEmpty ? "the machine was not reached" : "the machine was not reached: \(reason)"

        case .toolMissing:
            "hangar-session was not found on the machine"

        case .toolNotRunnable:
            "hangar-session on the machine cannot be run"

        case .toolTooOld:
            "hangar-session on the machine is older than this app needs"

        case .remoteFailed(let command, let status):
            "hangar-session \(command) ended with status \(status) on the machine"
        }
    }
}
