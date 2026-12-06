//
//  DaemonReadiness+Times.swift
//  Hangar
//

extension DaemonReadiness {
    /// How long is waited for the daemon.
    nonisolated struct Times: Equatable, Sendable {
        /// How long the daemon has to answer: after its launch agent was installed or
        /// the daemon started again, and when it does not answer at first.
        var settle = Duration.seconds(5)

        /// How long is waited between two questions meanwhile.
        var pause = Duration.milliseconds(100)

        /// How long after the system last started the daemon it holds back one
        /// that ended: it starts it again no sooner. A daemon that is found gone is
        /// waited for until then, and then for as long as one has to answer.
        var systemHold = Duration.seconds(10)
    }
}
