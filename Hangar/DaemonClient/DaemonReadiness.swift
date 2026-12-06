//
//  DaemonReadiness.swift
//  Hangar
//

import Darwin
import os

/// Whether Hangar's daemon can be used, found out and kept: the one fact is who starts
/// the sessions on this Mac (`DaemonStanding`), which the window is told and what has
/// sessions started goes by.
///
/// It is found out when a session is asked for (`settle`), and looked at when the
/// window appears or comes to the front (`check`, in `DaemonReadiness+Watching.swift`).
/// What is done to get there is decided by `DaemonRoute` alone and carried out in
/// `DaemonReadiness+Deciding.swift`, one finding out at a time
/// (`DaemonReadiness+Passing.swift`).
/// That the daemon is in use is kept. That it is not is never kept for a session:
/// the next one looks again, which costs one question to the system and one
/// connection.
///
/// Looking changes nothing but a daemon of another build, which is asked to start
/// again, so that an update of the app replaces it before the first new tab. The
/// agent is registered, registered anew and the daemon started again only for a
/// session.
final class DaemonReadiness {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    let agent: any LaunchAgentManaging
    let daemon: any SessionDaemonAsking

    /// Which build this app is, as the daemon says its own, or `nil` when it could
    /// not be read: no daemon is then taken for this build.
    let build: ProgramBuild?

    /// Where this app's program is, as the daemon says where its own is.
    let executable: String?

    /// Whether two paths lead to the same program (`isSameFile`). A test, whose
    /// programs are no files, compares the paths.
    let isSameProgram: (String, String) -> Bool

    /// How long is waited for the daemon (`DaemonReadiness+Times.swift`).
    let times: Times

    var onStanding: (DaemonStanding) -> Void = { _ in }

    /// Who starts the sessions, as it was last found out and said.
    private(set) var standing = DaemonStanding.unknown

    /// Whether a daemon of this build answered, and nothing since said otherwise.
    var isReady: Bool {
        standing == .daemon
    }

    /// The remedies that were tried in the life of this app (`DaemonRoute`).
    var tried: Set<DaemonRoute.Remedy> = []

    /// When the daemon was last asked to start again.
    var restartAskedAt: ContinuousClock.Instant?

    /// The daemon's process that answered last, and when it first answered: that
    /// is when the system started it, or later.
    var daemonSeen: (pid: pid_t, at: ContinuousClock.Instant)?

    /// Until when the system holds back the daemon that was found gone, while that
    /// is still to be looked into.
    var heldBackUntil: ContinuousClock.Instant?

    /// Where the agent stands after the system refused to register it. It is kept,
    /// so that a system that refuses is not asked again for every tab, until the
    /// person has been back to the window (`isRefusalStale`), and it is over once
    /// the system has the agent.
    var refusal: DaemonRoute.Registration?

    /// Whether the person came to the window since the system refused the agent:
    /// they may have mended what it refused for, and the next session asks again.
    var isRefusalStale = false

    /// The finding out that is under way, which whoever else asks waits for, and
    /// whether it is one for a session. It comes to whether the daemon was given
    /// its time to answer.
    var passUnderWay: (task: Task<Bool, Never>, isForASession: Bool)?

    /// - Parameters:
    ///   - build: Which build this app is, read when it started.
    ///   - executable: Where this app's program is.
    ///   - times: How long is waited for the daemon. A test shortens them.
    ///   - isSameProgram: Whether two paths lead to the same program. Without one,
    ///     whether they lead to the same file.
    init(
        agent: any LaunchAgentManaging,
        daemon: any SessionDaemonAsking,
        build: ProgramBuild?,
        executable: String?,
        times: Times = Times(),
        isSameProgram: ((String, String) -> Bool)? = nil
    ) {
        self.agent = agent
        self.daemon = daemon
        self.build = build
        self.executable = executable
        self.times = times
        self.isSameProgram = isSameProgram ?? Self.isSameFile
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
    /// more. Nothing is said about why: the next session finds that out, and waits
    /// for it until the system's hold is over, which comes ten seconds after the
    /// system last started it, as early as the daemon first answered.
    func daemonWentMissing() {
        heldBackUntil = (daemonSeen?.at ?? .now) + times.systemHold
        say(.unknown)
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
