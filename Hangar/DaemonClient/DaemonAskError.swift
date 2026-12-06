//
//  DaemonAskError.swift
//  Hangar
//

/// Why asking the daemon came to nothing.
nonisolated enum DaemonAskError: Error, Equatable {
    /// No daemon could be connected to: none listens, or its socket cannot be
    /// reached, for this reason.
    case notReached(reason: String)

    /// A daemon took the connection and did not answer in time, or went without
    /// an answer.
    case noAnswer

    /// What it answered cannot be read.
    case unreadable

    /// The daemon answered that what was asked failed, with a status of
    /// `SessionExitStatus` and what it said. A session it could not start is this.
    case refused(status: Int32, message: String)

    /// Whether the daemon itself was not there to answer. A session that was asked
    /// of it can then be started another way. One that the daemon tried to start
    /// and could not, cannot: the same program would fail the same way.
    var isAboutReachingTheDaemon: Bool {
        switch self {
        case .notReached, .noAnswer, .unreadable: true
        case .refused: false
        }
    }

    /// The failure in words, for the log.
    var message: String {
        switch self {
        case .notReached(let reason):
            "the daemon was not reached: \(reason)"

        case .noAnswer:
            "the daemon did not answer"

        case .unreadable:
            "what the daemon answered cannot be read"

        case .refused(let status, let message):
            "the daemon answered with status \(status): \(message)"
        }
    }
}
