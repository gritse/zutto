//
//  DaemonReadiness.swift
//  Hangar
//

import os
import HangarRelay

/// Whether Hangar Agent's daemon can be used, found out and kept: the one fact is
/// whether this Mac's catalog can be reached through it (`DaemonStanding`), which the
/// window is told.
///
/// It is found out when the person asks to try again (`prepare`), and looked at when
/// the window appears or comes to the front (`check`), in
/// `DaemonReadiness+Watching.swift`. What is done to get there is decided by
/// `DaemonRoute` alone and carried out in `DaemonReadiness+Deciding.swift`, one
/// finding out at a time (`DaemonReadiness+Passing.swift`). That the daemon is in
/// use is kept. That it is not is never kept: the next look tries again, which costs
/// one connection and one question to `launchctl`.
///
/// The first look copies the agent out and bootstraps its launch agent, if they are
/// not there; no look has the daemon started again.
final class DaemonReadiness {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    let jobs: any DaemonJobManaging
    let daemon: any SessionDaemonAsking

    /// The agent that keeps the catalog, on the agent's socket of this build kind.
    let agent: any AgentAsking

    /// The build number of the agent in this app (`CFBundleVersion`), or `nil`
    /// when it cannot be read: its place in `AgentOrder` against the copy that
    /// keeps the catalog (`DaemonReadiness+Keeper.swift`).
    let agentNumber: Int?

    /// Where the copy of the agent in this app goes, or `nil` when its build could
    /// not be read: no daemon is then used.
    let place: DaemonPlace?

    /// How long is waited for the daemon (`DaemonReadiness+Times.swift`).
    let times: Times

    /// Why the daemon is not used when the system does not keep its launch agent.
    nonisolated static let staysUnloaded = "the launch agent stays unloaded"

    var onStanding: (DaemonStanding) -> Void = { _ in }

    /// Whether the daemon can be used, as it was last found out and said.
    private(set) var standing = DaemonStanding.unknown

    /// Whether the daemon of this agent answered, and nothing since said otherwise.
    var isReady: Bool {
        standing == .daemon
    }

    /// The remedies that were tried in the life of this app (`DaemonRoute`).
    var tried: Set<DaemonRoute.Remedy> = []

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
    ///   - agent: The agent that keeps the catalog, as it is asked.
    ///   - agentNumber: The build number of the agent in this app, or `nil` when it
    ///     cannot be read.
    init(
        jobs: any DaemonJobManaging,
        daemon: any SessionDaemonAsking,
        agent: any AgentAsking,
        place: DaemonPlace?,
        times: Times = Times(),
        agentNumber: Int?
    ) {
        self.jobs = jobs
        self.daemon = daemon
        self.agent = agent
        self.place = place
        self.times = times
        self.agentNumber = agentNumber
    }

    /// Says whether the daemon can be used, when that changed.
    func say(_ standing: DaemonStanding) {
        guard standing != self.standing else {
            return
        }

        self.standing = standing
        onStanding(standing)
    }
}
