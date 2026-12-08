//
//  DaemonRoute.swift
//  Hangar
//

/// What the app does next to get its sessions started by the daemon of this app's
/// Hangar Agent. Everything that decides it is in a `Situation`
/// (`DaemonRoute+Situation.swift`), and nothing is decided anywhere else: the `Step`
/// that is named here (`DaemonRoute+Step.swift`) is carried out by `DaemonReadiness`,
/// which then asks again.
///
/// | The copy's launch agent | The daemon's `hello` | Next |
/// |---|---|---|
/// | | the agent's build cannot be read | the app starts sessions itself |
/// | | this agent's build | use the daemon |
/// | | another build | the app starts sessions itself: something else has the socket |
/// | | none, and another copy's daemon keeps the catalog, of a build number as high as this agent's or higher | use that daemon: this agent's never takes the catalog from it |
/// | not loaded | none | install it: copy, write its file, bootstrap; then wait for the daemon. Looking does it once in the life of the app; once that failed, or left it unloaded, the app starts sessions itself |
/// | loaded | none, found gone after it answered | give it its time to answer, which lasts until the system's hold is over; then as below |
/// | loaded | none | give it its time to answer; then have the system start it again, once; then boot it out and install it again, once; then the app starts sessions itself |
///
/// Each remedy is tried once in the life of the app. Installing an agent that is not
/// loaded is done whenever a session finds it so, and by the first look: the window
/// looks when it appears, if it uses sessions on this Mac, so that a launch of a new
/// version has its agent running before the first tab asks. Whoever looks later,
/// when the window comes to the front, installs nothing, and never has the system
/// start the daemon again: that waits for a session to be asked for.
nonisolated enum DaemonRoute {
    static func next(_ situation: Situation) -> Step {
        guard situation.knowsTheAgent else {
            return .startOurselves(.failed(reason: "the build of Hangar Agent in the app cannot be read"))
        }

        switch situation.answer {
        case .thisBuild, .anotherAgent:
            return .useDaemon

        case .otherBuild:
            return .startOurselves(.otherBuild)

        case .none:
            break
        }

        if let failure = situation.installFailure {
            return .startOurselves(.failed(reason: failure))
        }

        guard situation.isLoaded else {
            return notLoaded(situation)
        }

        return unanswered(situation)
    }

    /// The system does not have the copy's launch agent.
    private static func notLoaded(_ situation: Situation) -> Step {
        // Installed a moment ago, and the system still does not have it.
        guard !situation.hasInstalled else {
            return .startOurselves(.failed(reason: DaemonReadiness.staysUnloaded))
        }

        guard situation.isForASession || !situation.tried.contains(.install) else {
            return .leaveItForNow
        }

        return .install
    }

    /// The launch agent is loaded, and no daemon answers.
    private static func unanswered(_ situation: Situation) -> Step {
        // A daemon that answered is on its way back: the system starts it again
        // when its hold is over, and having it started by hand meanwhile only
        // makes it later. It is waited for first, whatever was tried before.
        guard !situation.wasFoundGone || situation.hasWaited else {
            return .wait
        }

        let remedies: [Remedy] = [.kickstart, .installAgain]

        guard let remedy = remedies.first(where: { !situation.tried.contains($0) }) else {
            return .startOurselves(.noAnswer)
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
