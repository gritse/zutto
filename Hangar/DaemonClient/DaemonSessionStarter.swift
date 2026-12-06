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
///                │                              │ it is gone
///                └──► no: why is said ──────────┴──► Hangar session start, the app's child
/// ```
///
/// Whether the daemon is ready is found out the first time a session is asked for,
/// and then kept: the agent is registered if it never was, the daemon is asked which
/// build it is, and one that is another build is replaced
/// (`DaemonSessionStarter+Readiness.swift`, `DaemonRoute`). That the daemon is not
/// ready is never kept: the next start looks again, which costs one question to the
/// system and one connection.
///
/// A session the app starts itself is the same program, started to answer for itself
/// (`ProgramSessionStarter`). It works, but it is the app's to macOS: a Force Quit
/// ends it. So what stands in the daemon's way is said (`DaemonWatching`), and the
/// window shows it.
///
/// No more than a few sessions are asked of the daemon at once: a launch brings back
/// every tab in the same moment, and the daemon's socket holds only so many
/// connections that wait.
final class DaemonSessionStarter: SessionStarting, DaemonWatching {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    let agent: any LaunchAgentManaging
    let daemon: any SessionDaemonAsking

    /// Starts a session when the daemon cannot: the app's own program.
    private let fallback: any SessionStarting

    /// Which build this app is, as the daemon says its own, or `nil` when it could
    /// not be read: no daemon is then taken for this build.
    let build: ProgramBuild?

    /// Where this app's program is, as the daemon says where its own is.
    let executable: String?

    /// How long is waited for the daemon.
    nonisolated struct Times: Equatable, Sendable {
        /// How long the daemon has to answer after it was registered, asked to
        /// start again, or started again.
        var settle = Duration.seconds(5)

        /// How long is waited between two questions meanwhile.
        var pause = Duration.milliseconds(100)

        /// How long after the daemon was asked to start again the system is not
        /// asked to start it: the system holds back for ten seconds a daemon that
        /// ran for less, and one that is started again by hand meanwhile takes
        /// twice as long to come (`docs/server-research.md`, section 12.10).
        var restartHold = Duration.seconds(15)
    }

    let times: Times

    /// How many sessions are asked of the daemon at once: fewer than its socket
    /// holds connections that wait.
    static let startsAtOnce = 4

    private let gate = TaskGate(limit: DaemonSessionStarter.startsAtOnce)

    var onStanding: (DaemonStanding) -> Void = { _ in }

    /// Who starts the sessions, as it was last found out and said.
    private(set) var standing = DaemonStanding.unknown

    /// Whether a daemon of this build answered, and nothing since said otherwise.
    var isReady = false

    /// The remedies that were tried in the life of this app (`DaemonRoute`).
    var tried: Set<DaemonRoute.Remedy> = []

    /// When the daemon was last asked to start again.
    var restartAskedAt: ContinuousClock.Instant?

    /// The finding out that is under way, which whoever else asks waits for.
    var passUnderWay: Task<Verdict, Never>?

    /// - Parameters:
    ///   - fallback: What starts a session when the daemon cannot.
    ///   - build: Which build this app is, read when it started.
    ///   - executable: Where this app's program is.
    ///   - times: How long is waited for the daemon. A test shortens them.
    init(
        agent: any LaunchAgentManaging,
        daemon: any SessionDaemonAsking,
        fallback: any SessionStarting,
        build: ProgramBuild?,
        executable: String?,
        times: Times = Times()
    ) {
        self.agent = agent
        self.daemon = daemon
        self.fallback = fallback
        self.build = build
        self.executable = executable
        self.times = times
    }

    func start(socket: String) async throws(SessionLaunchError) {
        guard await verdict(mayRegister: true) == .daemon else {
            try await startOurselves(on: socket)

            return
        }

        do throws(DaemonAskError) {
            let pid = try await gate.run { () async throws(DaemonAskError) -> pid_t in
                try await daemon.start(socket: socket)
            }

            logger.notice("A session was started by the daemon on \(socket, privacy: .public), process \(pid)")
        } catch .refused(let status, let message) {
            // The daemon tried and could not: the same program would fail the
            // same way for the app.
            throw .startFailed(status: status, message: message)
        } catch {
            // The daemon went meanwhile. This session is started by the app, and
            // the next one looks for the daemon again.
            logger.error("The daemon could not be asked for a session: \(error.message, privacy: .public)")

            isReady = false
            say(.app(.noAnswer))

            try await startOurselves(on: socket, afterTheDaemonWasAsked: true)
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

    // MARK: DaemonWatching

    func check() {
        // Asked of the system each time, which costs next to nothing: the person
        // can turn Hangar's background activity off at any moment.
        if agent.status != .enabled {
            isReady = false
        }

        guard !isReady else {
            say(.daemon)

            return
        }

        Task {
            _ = await verdict(mayRegister: false)
        }
    }

    func openSettings() {
        agent.openLoginItemsSettings()
    }

    /// Says who starts the sessions, when that changed.
    func say(_ standing: DaemonStanding) {
        guard standing != self.standing else {
            return
        }

        self.standing = standing
        onStanding(standing)
    }
}
