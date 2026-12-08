//
//  DaemonReadiness.swift
//  Hangar
//

import os
import HangarRelay

/// Whether Hangar Agent's daemon can be used, found out and kept: the one fact is who
/// starts the sessions on this Mac (`DaemonStanding`), which the window is told and what
/// has sessions started goes by.
///
/// It is found out when a session is asked for (`settle`), and looked at when the
/// window appears or comes to the front (`check`, in `DaemonReadiness+Watching.swift`).
/// What is done to get there is decided by `DaemonRoute` alone and carried out in
/// `DaemonReadiness+Deciding.swift`, one finding out at a time
/// (`DaemonReadiness+Passing.swift`).
/// That the daemon is in use is kept. That it is not is never kept for a session:
/// the next one looks again, which costs one connection and one question to
/// `launchctl`.
///
/// The first look copies the agent out and bootstraps its launch agent, if they are
/// not there, as a session does; no look has the daemon started again.
final class DaemonReadiness {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    let jobs: any DaemonJobManaging
    let daemon: any SessionDaemonAsking

    /// The build number of the agent in this app (`CFBundleVersion`): another
    /// copy's daemon that keeps the catalog, of this number or a higher one, is
    /// used in place of this agent's, which leaves the catalog to it.
    let agentNumber: Int

    /// The daemon of another copy, on its own socket, as it is asked.
    let otherDaemon: (String) -> any SessionDaemonAsking

    /// The daemon that starts the sessions while one is used: this agent's, or
    /// another copy's that keeps the catalog.
    private(set) var servingDaemon: any SessionDaemonAsking

    /// Where the copy of the agent in this app goes, or `nil` when its build could
    /// not be read: no daemon is then used.
    let place: DaemonPlace?

    /// How long is waited for the daemon (`DaemonReadiness+Times.swift`).
    let times: Times

    /// Why the daemon is not used when the system does not keep its launch agent.
    nonisolated static let staysUnloaded = "the launch agent stays unloaded"

    var onStanding: (DaemonStanding) -> Void = { _ in }

    /// Who starts the sessions, as it was last found out and said.
    private(set) var standing = DaemonStanding.unknown

    /// Whether the daemon of this agent answered, and nothing since said otherwise.
    var isReady: Bool {
        standing == .daemon
    }

    /// The remedies that were tried in the life of this app (`DaemonRoute`).
    var tried: Set<DaemonRoute.Remedy> = []

    /// Until when the system holds back the daemon that was found gone, while that
    /// is still to be looked into.
    var heldBackUntil: ContinuousClock.Instant?

    /// The finding out that is under way, which whoever else asks waits for, and
    /// whether it is one for a session. It comes to whether the daemon was given
    /// its time to answer.
    var passUnderWay: (task: Task<Bool, Never>, isForASession: Bool)?

    /// - Parameters:
    ///   - jobs: The copies of the agent and their launch agents.
    ///   - daemon: The daemon of the copy at `place`, as it is asked.
    ///   - place: Where the agent in this app is copied to, or `nil` when its build
    ///     could not be read.
    ///   - times: How long is waited for the daemon. A test shortens them.
    ///   - agentNumber: The build number of the agent in this app.
    ///   - otherDaemon: Another copy's daemon on its socket, as it is asked.
    init(
        jobs: any DaemonJobManaging,
        daemon: any SessionDaemonAsking,
        place: DaemonPlace?,
        times: Times = Times(),
        agentNumber: Int = 0,
        otherDaemon: @escaping (String) -> any SessionDaemonAsking = { SessionDaemonConnection(path: $0) }
    ) {
        self.jobs = jobs
        self.daemon = daemon
        self.place = place
        self.times = times
        self.agentNumber = agentNumber
        self.otherDaemon = otherDaemon
        servingDaemon = daemon
    }

    /// Finds out, for a session that is asked for, whether the daemon is to start
    /// it: at once when that is known, and otherwise by doing what it takes.
    ///
    /// - Returns: Whether the daemon is ready. When it is not, the app starts the
    ///   session itself.
    func settle() async -> Bool {
        guard !isReady else {
            return true
        }

        await pass(isForASession: true)

        return isReady
    }

    /// The daemon did not take a session it was asked for: it is not ready any
    /// more. Nothing is said about why: the next session finds that out.
    ///
    /// - Parameter isGone: Whether nothing took the connection: the daemon ended,
    ///   and the system starts it again once its hold is over, ten seconds after it
    ///   last started it. The next session waits for it until then, which is at the
    ///   latest ten seconds from now: the system may have started another daemon
    ///   meanwhile that the app never heard from.
    func daemonWentMissing(isGone: Bool) {
        if isGone {
            heldBackUntil = .now + times.systemHold
        }

        say(.unknown)
    }

    /// Has sessions asked of the daemon that answered: this agent's, or another
    /// copy's that keeps the catalog.
    func use(_ answer: DaemonRoute.Answer) {
        guard case .anotherAgent(let build) = answer, let place else {
            servingDaemon = daemon

            return
        }

        servingDaemon = otherDaemon(DaemonSocket.path(of: place.build, agent: ProgramBuild(text: build), in: place.socketBase))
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
