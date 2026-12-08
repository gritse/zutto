//
//  DaemonRoute.swift
//  Hangar
//

import HangarRelay

/// What the app does next to have the daemon of this app's Hangar Agent running,
/// which keeps this Mac's catalog. Everything that decides it is in a `Situation`
/// (`DaemonRoute+Situation.swift`), and nothing is decided anywhere else: the `Step`
/// that is named here (`DaemonRoute+Step.swift`) is carried out by `DaemonReadiness`,
/// which then asks again.
///
/// | The copy's launch agent | The daemon's `hello` | Next |
/// |---|---|---|
/// | | the agent's build cannot be read | do without it |
/// | | this agent's build | use the daemon |
/// | | another build | do without it: something else has the socket |
/// | | none, and another copy's daemon keeps the catalog, after this agent in `AgentOrder` (or this agent has no number) | use the daemon: the catalog is that copy's, which this agent's never takes from it |
/// | | none, and another copy's daemon keeps the catalog, before this agent | as for none: this agent's daemon takes the catalog from it |
/// | not loaded | none | install it: copy, write its file, bootstrap; then wait for the daemon. Looking does it once in the life of the app; once that failed, or left it unloaded, do without it |
/// | loaded | none | give it its time to answer; then have the system start it again, once; then boot it out and install it again, once; then do without it |
///
/// Each remedy is tried once in the life of the app, or until the person asks to try
/// again (Retry on this Mac's catalog). Installing an agent that is not loaded is
/// done then, and by the first look: the window looks when it appears, if it uses
/// this Mac's catalog, so that a launch of a new version has its agent running
/// before the catalog is asked. Whoever looks later, when the window comes to the
/// front, installs nothing, and never has the system start the daemon again: that
/// waits for Retry.
nonisolated enum DaemonRoute {
    static func next(_ situation: Situation) -> Step {
        guard situation.knowsTheAgent else {
            return .doWithout(.failed(reason: "the build of Hangar Agent in the app cannot be read"))
        }

        switch situation.answer {
        case .thisBuild:
            return .useDaemon

        case .anotherKeeper(_, let order) where keeperComesFirst(order, before: situation.ownOrder):
            return .useDaemon

        case .anotherKeeper:
            break

        case .otherBuild:
            return .doWithout(.otherBuild)

        case .none:
            break
        }

        if let failure = situation.installFailure {
            return .doWithout(.failed(reason: failure))
        }

        guard situation.isLoaded else {
            return notLoaded(situation)
        }

        return unanswered(situation)
    }

    /// Whether the copy that keeps the catalog comes after this agent in
    /// `AgentOrder`: one that said no number comes before any, and an agent without
    /// a number of its own never takes the catalog.
    static func keeperComesFirst(_ keeper: AgentOrder?, before own: AgentOrder?) -> Bool {
        guard let own else {
            return true
        }

        guard let keeper else {
            return false
        }

        return keeper > own
    }

    /// The system does not have the copy's launch agent.
    private static func notLoaded(_ situation: Situation) -> Step {
        // Installed a moment ago, and the system still does not have it.
        guard !situation.hasInstalled else {
            return .doWithout(.failed(reason: DaemonReadiness.staysUnloaded))
        }

        guard situation.isForASession || !situation.tried.contains(.install) else {
            return .leaveItForNow
        }

        return .install
    }

    /// The launch agent is loaded, and no daemon answers.
    private static func unanswered(_ situation: Situation) -> Step {
        let remedies: [Remedy] = [.kickstart, .installAgain]

        guard let remedy = remedies.first(where: { !situation.tried.contains($0) }) else {
            return .doWithout(.noAnswer)
        }

        // A daemon that is only just starting, after the agent was loaded or after
        // a crash, is not ended for it: it is waited for first.
        guard situation.hasWaited else {
            return .wait
        }

        guard situation.isForASession else {
            return .leaveItForNow
        }

        return remedy == .kickstart ? .kickstart : .installAgain
    }
}
