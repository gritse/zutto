//
//  DaemonRoute+Situation.swift
//  Hangar
//

import HangarRelay

// What the route decides from: where the copy's launch agent stands, what the daemon
// answered, and what was done about it already.

nonisolated extension DaemonRoute {
    /// What the daemon answered to `hello`.
    enum Answer: Equatable, Sendable {
        /// It runs the build of the agent in this app.
        case thisBuild

        /// It runs another build, or says none: whatever listens on the socket is
        /// not this agent's daemon.
        case otherBuild

        /// Until step 8 of 0.6: none on this agent's socket, and the daemon of
        /// another copy keeps the catalog, as the agent's socket says, in this
        /// place in `AgentOrder` (`nil` when it said no number).
        case anotherKeeper(build: String, order: AgentOrder?)

        /// Nothing: no daemon was reached, or it did not answer.
        case none

        /// Whether this agent's daemon answered on its socket.
        var isTheDaemons: Bool {
            self == .thisBuild || self == .otherBuild
        }
    }

    /// What is tried once to get the daemon to answer, and installing by a look,
    /// which is done once too.
    enum Remedy: Hashable, Sendable {
        case install
        case kickstart
        case installAgain
    }

    struct Situation: Equatable, Sendable {
        /// Whether the build of the agent in this app was read: without it there is
        /// no copy, no launch agent and no socket.
        var knowsTheAgent = true

        /// Whether the system has the copy's launch agent. Read only while no
        /// daemon answers.
        var isLoaded = false

        var answer = Answer.none

        /// Whether the daemon was given its time to answer since this was last
        /// looked into, and not merely asked once.
        var hasWaited = false

        /// The remedies that were tried already, in the life of the app.
        var tried: Set<Remedy> = []

        /// Whether a session is asked for. Otherwise the app only looks, and may
        /// install the agent once, and never have the system start the daemon.
        var isForASession = true

        /// Whether the agent was installed since this was last looked into.
        var hasInstalled = false

        /// Why installing the agent failed, since this was last looked into.
        var installFailure: String?

        /// This agent's place in `AgentOrder`, or `nil` when its number cannot be
        /// read: against the copy that keeps the catalog.
        var ownOrder: AgentOrder?

        /// Whether the daemon answered, and was found gone since: the system starts
        /// it again, no sooner than ten seconds after it last started it, and it is
        /// on its way back until then.
        var wasFoundGone = false
    }
}
