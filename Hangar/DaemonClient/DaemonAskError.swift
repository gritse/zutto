//
//  DaemonAskError.swift
//  Hangar
//

import HangarRelay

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

    /// Whether the app starts the session itself after this: the daemon was not
    /// there to answer, could not start its program at all, as when the app was
    /// moved since the daemon started and nothing is at its path any more, or did
    /// not know what it was asked, as a daemon of another version may not. A
    /// session whose program ran and could not listen is none of these: the same
    /// program would fail the same way for the app.
    var leavesTheSessionToTheApp: Bool {
        switch self {
        case .notReached, .noAnswer, .unreadable:
            true

        case .refused(let status, _):
            status == SessionExitStatus.systemFailure || status == SessionExitStatus.usage
        }
    }

    /// Whether the daemon may have started the session all the same: it took the
    /// connection, and its answer did not come or could not be read. When it was
    /// not reached, or said that it started nothing, it did not.
    var mayHaveStartedTheSession: Bool {
        switch self {
        case .noAnswer, .unreadable: true
        case .notReached, .refused: false
        }
    }

    /// Whether no daemon is there: nothing took the connection. The system starts
    /// one again when its hold is over.
    /// Whether the daemon hands the catalog over to a newer agent: the next one is
    /// to be asked.
    var isHandingOver: Bool {
        if case .refused(CatalogReply.handingOverStatus, _) = self {
            return true
        }

        return false
    }

    var isGone: Bool {
        if case .notReached = self {
            return true
        }

        return false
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
