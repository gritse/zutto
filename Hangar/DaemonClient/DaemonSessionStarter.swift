//
//  DaemonSessionStarter.swift
//  Hangar
//

import Darwin
import os
import HangarRelay

/// Has the sessions on this Mac started by Hangar Agent's daemon, and by the app itself
/// while the daemon cannot be used.
///
/// ```
/// start ── is the daemon ready? ──► yes ──► ask the daemon ──► session, the daemon's child
///            ▲   │                              │ it is gone, or cannot start its program:
///            └───┼──────── once more ───────────┘ looked into again
///                └──► no ─────────────────────────► Hangar Agent session start, the app's child
/// ```
///
/// Whether the daemon is ready, and what is done to get it there, is `DaemonReadiness`,
/// which also tells the window when it is not. A session the app starts itself is the
/// same program, the agent inside the app (`ProgramSessionStarter`). It works, but it
/// is the app's to macOS: a Force Quit ends it.
///
/// No more than a few sessions are asked of the daemon at once: a launch brings back
/// every tab in the same moment, and the daemon's socket holds only so many
/// connections that wait.
final class DaemonSessionStarter: SessionStarting {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    private let readiness: DaemonReadiness

    /// Starts a session when the daemon cannot: the agent inside the app.
    private let fallback: any SessionStarting

    /// How many sessions are asked of the daemon at once: fewer than its socket
    /// holds connections that wait.
    static let startsAtOnce = 4

    /// How many times a session is asked of the next daemon after one that hands
    /// the catalog over.
    static let handoverLooks = 3

    private let gate = TaskGate(limit: DaemonSessionStarter.startsAtOnce)

    /// - Parameters:
    ///   - readiness: Whether the daemon can be used.
    ///   - fallback: What starts a session when the daemon cannot.
    init(readiness: DaemonReadiness, fallback: any SessionStarting) {
        self.readiness = readiness
        self.fallback = fallback
    }

    func start(socket: String) async throws(SessionLaunchError) {
        // A daemon that turns out to be gone, or unable to start anything, is
        // looked into once more for this session: launchd starts one that died
        // again within moments, and a session the daemon starts lives through a
        // Force Quit, which one the app starts does not.
        var mayLookAgain = true

        // A daemon that hands the catalog over is not the app's trouble: the next
        // one is asked, a few times, and the app never starts such a session itself.
        var handovers = 0

        while await readiness.settle() {
            switch await ask(for: socket) {
            case .success(let pid):
                logger.notice("A session was started by the daemon on \(socket, privacy: .public), process \(pid)")

                return

            case .failure(let error) where error.isHandingOver:
                guard handovers < Self.handoverLooks else {
                    throw Self.launchError(for: error)
                }

                handovers += 1
                logger.notice("The daemon hands the catalog over: the one that keeps it next is asked")
                readiness.daemonWentMissing(isGone: true)

                continue

            case .failure(let error) where error.leavesTheSessionToTheApp:
                logger.error("The daemon could not be asked for a session: \(error.message, privacy: .public)")
                readiness.daemonWentMissing(isGone: error.isGone)

                guard mayLookAgain, !error.mayHaveStartedTheSession else {
                    try await startOurselves(on: socket, afterTheDaemonWasAsked: error.mayHaveStartedTheSession)

                    return
                }

            case .failure(let error):
                // The session's program ran and could not listen: it would fail the
                // same way for the app.
                throw Self.launchError(for: error)

            case nil:
                // The daemon went under a start before this one's turn came.
                guard mayLookAgain else {
                    try await startOurselves(on: socket)

                    return
                }
            }

            mayLookAgain = false
        }

        guard handovers == 0 else {
            throw .startFailed(status: CatalogReply.handingOverStatus, message: "the daemon handed the catalog over, and no daemon answers since")
        }

        try await startOurselves(on: socket)
    }

    /// Asks the daemon for the session, when its turn has come.
    ///
    /// - Returns: `nil` when the daemon was found gone meanwhile, by a start that
    ///   had its turn before: it is not asked again by each that waited.
    private func ask(for socket: String) async -> Result<pid_t, DaemonAskError>? {
        await gate.run {
            guard readiness.isReady else {
                return nil
            }

            do throws(DaemonAskError) {
                return .success(try await readiness.servingDaemon.start(socket: socket))
            } catch {
                return .failure(error)
            }
        }
    }

    /// Has the agent inside the app start the session.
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
