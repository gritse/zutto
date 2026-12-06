//
//  DaemonRoute+Situation.swift
//  Hangar
//

// What the route decides from: where the agent stands, what the daemon answered, and
// what was done about it already.

nonisolated extension DaemonRoute {
    /// Where the launch agent stands, with a registration the system refused.
    enum Registration: Equatable, Sendable {
        case notRegistered
        case enabled
        case needsApproval
        case failed(reason: String)

        /// Where the agent stands, from what the system says of it now and what
        /// it said when it last refused to register it. What the system says now
        /// wins whenever it says that it has the agent: the person may have
        /// mended what it refused for. A refusal counts only for an agent the
        /// system still does not have, of which its status says no more.
        init(status: LaunchAgentStatus, refusal: Registration?) {
            switch status {
            case .enabled: self = .enabled
            case .requiresApproval: self = .needsApproval
            case .notRegistered: self = refusal ?? .notRegistered
            }
        }
    }

    /// What the daemon answered to `hello`.
    enum Answer: Equatable, Sendable {
        /// It runs this build, from this app's own program.
        case thisBuild

        /// Its program is at this app's path, and is another build: an update of
        /// this copy left it running.
        case otherBuild

        /// Its program is at another path, whatever its build: another copy of the
        /// app has the agent, or this copy was moved since the agent was registered.
        /// What it starts is not this app's program, or nothing at all.
        case otherCopy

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
        var registration: Registration

        /// Read only while the agent is enabled.
        var answer = Answer.none

        /// Whether the daemon was given its time to answer since this was last
        /// looked into, and not merely asked once.
        var hasWaited = false

        /// The remedies that were tried already, in the life of the app.
        var tried: Set<Remedy> = []

        /// Whether a session is asked for. Otherwise the app only looks, and may
        /// neither register the agent nor have the system start the daemon.
        var isForASession = true

        /// Whether the agent was registered since this was last looked into.
        var hasRegistered = false

        /// Whether the daemon was asked to restart a moment ago: the system holds
        /// back for ten seconds a daemon that ran for less, and one that is started
        /// by hand meanwhile takes twice as long to come.
        var wasRestartedLately = false

        /// Whether the daemon answered, and was found gone since: the system starts
        /// it again, no sooner than ten seconds after it last started it, and it is
        /// on its way back until then.
        var wasFoundGone = false
    }
}
