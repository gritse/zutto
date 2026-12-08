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
    }
}
