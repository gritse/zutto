//
//  DaemonRoute.swift
//  Hangar
//

/// What the app does next to get its sessions started by the daemon, decided from
/// where the agent stands and what the daemon answered. It only decides: what it
/// names is carried out by `DaemonSessionStarter`, which then asks again.
///
/// | The agent | The daemon's answer to `hello` | Next |
/// |---|---|---|
/// | not registered | | register it, and wait for the daemon |
/// | needs approval, or could not be registered | | the app starts sessions itself |
/// | enabled | this build | use the daemon |
/// | enabled | another build, not yet asked to restart | ask it to restart, and wait |
/// | enabled | another build after that, from another copy of the app | register this copy's agent in its place, once, and wait |
/// | enabled | another build after all of that | the app starts sessions itself |
/// | enabled | none, not yet started again | have the system start it again, and wait |
/// | enabled | none after that | the app starts sessions itself |
///
/// Each remedy is tried once in the life of the app, so that nothing is asked of the
/// system over and over. One thing is decided outside this table, because it needs a
/// clock: for a while after the daemon was asked to restart, the system is not asked
/// to start it again, and the app starts that session itself
/// (`DaemonSessionStarter.Times.restartHold`).
nonisolated enum DaemonRoute {
    /// Where the agent stands, with a registration that failed.
    enum Agent: Equatable, Sendable {
        case notRegistered
        case enabled
        case needsApproval
        case failed(reason: String)
    }

    /// What the daemon answered to `hello`.
    enum Answer: Equatable, Sendable {
        /// It runs the build this app is.
        case sameBuild

        /// It runs another build.
        ///
        /// - Parameter sameProgram: Whether its program is at this app's path: an
        ///   update of this copy left it running. Otherwise another copy of the
        ///   app has the agent.
        case otherBuild(sameProgram: Bool)

        /// Nothing: no daemon was reached, or it did not answer.
        case none
    }

    /// What is tried once to get a daemon of this build to answer.
    enum Remedy: Hashable, Sendable {
        case restart
        case registerAgain
        case kickstart
    }

    struct Situation: Equatable, Sendable {
        var agent: Agent

        /// Read only while the agent is enabled.
        var answer = Answer.none

        /// The remedies that were tried already.
        var tried: Set<Remedy> = []
    }

    enum Step: Equatable, Sendable {
        /// Register the agent, then wait for the daemon to answer.
        case register

        /// Ask the daemon to exit, so that the system starts this build's, then wait.
        case askRestart

        /// Unregister the agent and register this copy's, then wait.
        case registerAgain

        /// Have the system end the daemon and start it again, then wait.
        case kickstart

        case useDaemon

        /// Give up on the daemon for now: the app starts the session itself.
        case startOurselves(DaemonTrouble)
    }

    static func next(_ situation: Situation) -> Step {
        switch situation.agent {
        case .notRegistered:
            return .register

        case .needsApproval:
            return .startOurselves(.needsApproval)

        case .failed(let reason):
            return .startOurselves(.failed(reason: reason))

        case .enabled:
            break
        }

        switch situation.answer {
        case .sameBuild:
            return .useDaemon

        case .otherBuild(let sameProgram):
            if !situation.tried.contains(.restart) {
                return .askRestart
            }

            if !sameProgram, !situation.tried.contains(.registerAgain) {
                return .registerAgain
            }

            return .startOurselves(.otherCopy)

        case .none:
            return situation.tried.contains(.kickstart) ? .startOurselves(.noAnswer) : .kickstart
        }
    }
}
