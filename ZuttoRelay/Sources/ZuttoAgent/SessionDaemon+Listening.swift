//
//  SessionDaemon+Listening.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// What the daemon exits with, and how it listens on its per-build socket.

extension SessionDaemon {
    /// What the daemon exits with. None is 0 but `catalogKept` and `handedOver`.
    /// Where these say "the system", a Mac's `launchd` is meant: on Linux nothing
    /// starts a daemon again but the next `connect` (`AgentStart`), whatever it
    /// exited with.
    nonisolated enum Status {
        /// Another agent keeps the catalog: the system does not start this one
        /// again.
        static let catalogKept = EX_OK

        /// It handed the catalog over to a newer agent: the system does not start
        /// this one again.
        static let handedOver = EX_OK

        /// It is newer than the agent that keeps the catalog, or could not tell,
        /// and the catalog was not handed over: the system starts it again, to try
        /// again.
        static let notTakenOver = EX_TEMPFAIL

        /// A daemon listens on the socket already.
        static let socketTaken = EX_CANTCREAT

        /// The socket could not be listened on for another reason.
        static let cannotListen = EX_UNAVAILABLE

        /// The catalog cannot be served, and the daemon ends without it: the agent
        /// of a Linux machine, which the next `connect` starts again.
        static let catalogUnavailable = EX_UNAVAILABLE

        /// It does not know its own build, and so not its socket.
        static let noBuild = EX_SOFTWARE

        /// It was told to end, with SIGTERM: by the system when the app boots its
        /// launch agent out, and at logout.
        static let terminated = 128 + SIGTERM
    }

    /// Why the daemon cannot listen, as the status it exits with.
    nonisolated struct CannotListen: Error, Equatable {
        let status: Int32
    }

    /// Listens on the daemon's socket, or says with which status the daemon ends.
    static func listen(on path: String, log: SessionLog) -> Result<SessionListener, CannotListen> {
        do throws(SessionSocketError) {
            return .success(try SessionListener(path: path, log: log))
        } catch .inUse {
            log.notice("A daemon listens on \(path) already, and is left as it is")

            return .failure(CannotListen(status: Status.socketTaken))
        } catch {
            log.error("The daemon cannot listen on \(path): \(error.message)")

            return .failure(CannotListen(status: Status.cannotListen))
        }
    }
}
