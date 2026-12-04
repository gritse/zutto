//
//  SessionLaunchError.swift
//  Hangar
//

import Darwin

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
        }
    }
}
