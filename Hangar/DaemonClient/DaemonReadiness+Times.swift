//
//  DaemonReadiness+Times.swift
//  Hangar
//

extension DaemonReadiness {
    /// How long is waited for the daemon.
    nonisolated struct Times: Equatable, Sendable {
        /// How long the daemon has to answer: after it was registered, asked to
        /// start again or started again, and when it does not answer at first.
        var settle = Duration.seconds(5)

        /// How long is waited between two questions meanwhile.
        var pause = Duration.milliseconds(100)

        /// How long after the daemon was asked to start again the system is left
        /// to it: the system holds back for ten seconds a daemon that ran for less,
        /// and one that is started by hand meanwhile takes twice as long to come
        /// (`docs/server-research.md`, section 12.10).
        var restartHold = Duration.seconds(15)
    }
}
