//
//  DaemonRoute+Step.swift
//  Hangar
//

// What the route names to do next.

nonisolated extension DaemonRoute {
    enum Step: Equatable, Sendable {
        /// Copy the agent unless it is there, write its launch agent's file, and
        /// bootstrap it, then wait for the daemon to answer.
        case install

        /// Boot the launch agent out and install it again, then wait.
        case installAgain

        /// Have the system end the daemon and start it again, then wait.
        case kickstart

        /// Give the daemon its time to answer, and ask again.
        case wait

        case useDaemon

        /// Do without the daemon, and say why: this Mac's catalog cannot be reached
        /// until it is tried again.
        case doWithout(DaemonTrouble)

        /// Nothing can be done now and nothing is wrong enough to say: the next
        /// look tries again.
        case leaveItForNow
    }
}
