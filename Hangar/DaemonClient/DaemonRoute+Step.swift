//
//  DaemonRoute+Step.swift
//  Hangar
//

// What the route names to do next.

nonisolated extension DaemonRoute {
    enum Step: Equatable, Sendable {
        /// Register the agent, then wait for the daemon to answer.
        case register

        /// Ask the daemon to exit, so that the system starts this build's, then wait.
        case askRestart

        /// Unregister the agent and register this copy's, then wait.
        case registerAgain

        /// Have the system end the daemon and start it again, then wait.
        case kickstart

        /// Give the daemon its time to answer, and ask again.
        case wait

        case useDaemon

        /// Do without the daemon, and say why: the app starts sessions itself.
        case startOurselves(DaemonTrouble)

        /// Nothing can be done now and nothing is wrong enough to say: the app
        /// starts the session at hand itself, and the next one looks again.
        case leaveItForNow
    }
}
