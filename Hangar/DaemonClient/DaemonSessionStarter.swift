//
//  DaemonSessionStarter.swift
//  Hangar
//

import Darwin
import os
import HangarRelay

/// Has the sessions on this Mac started by Hangar's daemon, and by the app itself
/// while the daemon cannot be used.
///
/// ```
/// start ── is the daemon ready? ──► yes ──► ask the daemon ──► session, the daemon's child
///                │                              │ it is gone, or cannot start its program
///                └──► no ───────────────────────┴──► Hangar session start, the app's child
/// ```
///
/// Whether the daemon is ready, and what is done to get it there, is `DaemonReadiness`,
/// which also tells the window when it is not. A session the app starts itself is the
/// same program, started to answer for itself (`ProgramSessionStarter`). It works, but
/// it is the app's to macOS: a Force Quit ends it.
///
/// No more than a few sessions are asked of the daemon at once: a launch brings back
/// every tab in the same moment, and the daemon's socket holds only so many
/// connections that wait.
final class DaemonSessionStarter: SessionStarting {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    private let readiness: DaemonReadiness
    private let daemon: any SessionDaemonAsking

    /// Starts a session when the daemon cannot: the app's own program.
    private let fallback: any SessionStarting

    /// How many sessions are asked of the daemon at once: fewer than its socket
    /// holds connections that wait.
    static let startsAtOnce = 4

    private let gate = TaskGate(limit: DaemonSessionStarter.startsAtOnce)

    /// - Parameters:
    ///   - readiness: Whether the daemon can be used.
    ///   - daemon: The daemon, as it is asked for a session.
    ///   - fallback: What starts a session when the daemon cannot.
    init(readiness: DaemonReadiness, daemon: any SessionDaemonAsking, fallback: any SessionStarting) {
        self.readiness = readiness
        self.daemon = daemon
        self.fallback = fallback
    }

    func start(socket: String) async throws(SessionLaunchError) {
        guard await readiness.settle() else {
            try await startOurselves(on: socket)

            return
        }

        let asked: Result<pid_t, DaemonAskError>? = await gate.run {
            // Whoever waited for its turn may find that the daemon went under
            // the one before it, and asks no more of it.
            guard readiness.isReady else {
                return nil
            }

            do throws(DaemonAskError) {
                return .success(try await daemon.start(socket: socket))
            } catch {
                return .failure(error)
            }
        }

        switch asked {
        case .success(let pid):
            logger.notice("A session was started by the daemon on \(socket, privacy: .public), process \(pid)")

        case nil:
            try await startOurselves(on: socket)

        case .failure(let error) where error.leavesTheSessionToTheApp:
            // The daemon went, or cannot start its program. This session is
            // started by the app, and the next one looks for the daemon again.
            logger.error("The daemon could not be asked for a session: \(error.message, privacy: .public)")
            readiness.daemonWentMissing()

            try await startOurselves(on: socket, afterTheDaemonWasAsked: true)

        case .failure(let error):
            // The session's program ran and could not listen: it would fail the
            // same way for the app.
            throw Self.launchError(for: error)
        }
    }

    /// Has the app's own program start the session.
    ///
    /// - Parameter afterTheDaemonWasAsked: Whether the daemon was asked for this
    ///   session and did not answer. It may have started it all the same: a
    ///   session that listens there already is then the one that was asked for.
    private func startOurselves(on socket: String, afterTheDaemonWasAsked: Bool = false) async throws(SessionLaunchError) {
        do throws(SessionLaunchError) {
            try await fallback.start(socket: socket)
        } catch .startFailed(SessionExitStatus.listensAlready, _) where afterTheDaemonWasAsked {
            logger.notice("A session listens on \(socket, privacy: .public) already: the daemon started it after all")

            return
        }

        logger.notice("A session was started by the app itself on \(socket, privacy: .public)")
    }

    /// What a session the daemon tried to start and could not is told to the tab as.
    private static func launchError(for error: DaemonAskError) -> SessionLaunchError {
        guard case .refused(let status, let message) = error else {
            return .startFailed(status: SessionExitStatus.noAnswer, message: error.message)
        }

        return .startFailed(status: status, message: message)
    }
}
