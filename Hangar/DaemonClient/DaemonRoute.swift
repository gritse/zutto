//
//  DaemonRoute.swift
//  Hangar
//

/// What the app does next to get its sessions started by the daemon. Everything that
/// decides it is in a `Situation` (`DaemonRoute+Situation.swift`), and nothing is
/// decided anywhere else: the `Step` that is named here (`DaemonRoute+Step.swift`) is
/// carried out by `DaemonReadiness`, which then asks again.
///
/// | The agent | The daemon's `hello` | Next |
/// |---|---|---|
/// | not registered | | register it, and wait for the daemon. Not while only looking; and once it was registered and still is not, the app starts the session itself |
/// | turned off by the person, or refused by the system | | the app starts sessions itself |
/// | enabled | this build, from this app's program | use the daemon |
/// | enabled | another build at this app's path | ask it to restart, once, and wait. After that the app starts sessions itself |
/// | enabled | a program at another path, whatever its build | ask it to restart, once; then register this copy's agent in its place, once; then the app starts sessions itself |
/// | enabled | none, a moment after a restart was asked for | nothing: the system is about to start it |
/// | enabled | none, found gone after it answered | give it its time to answer, which lasts until the system's hold is over, also when every remedy was tried; then as below |
/// | enabled | none | give it its time to answer; then have the system start it again, once; then register the agent anew, once; then the app starts sessions itself |
///
/// Each remedy is tried once in the life of the app. Whoever only looks, at launch and
/// when the window comes to the front, may ask the daemon to restart, and changes
/// nothing else: registering, registering anew and starting the daemon again wait for
/// a session to be asked for.
nonisolated enum DaemonRoute {
    static func next(_ situation: Situation) -> Step {
        switch situation.registration {
        case .notRegistered:
            return unregistered(situation)

        case .needsApproval:
            return .startOurselves(.needsApproval)

        case .failed(let reason):
            return .startOurselves(.failed(reason: reason))

        case .enabled:
            break
        }

        let tried = situation.tried

        switch situation.answer {
        case .thisBuild:
            return .useDaemon

        case .otherBuild:
            return tried.contains(.restart) ? .startOurselves(.otherBuild) : .askRestart

        case .otherCopy:
            guard tried.contains(.restart) else {
                return .askRestart
            }

            guard !tried.contains(.registerAgain) else {
                return .startOurselves(.otherCopy)
            }

            return situation.isForASession ? .registerAgain : .leaveItForNow

        case .none:
            return unanswered(situation)
        }
    }

    /// The system does not have the agent.
    private static func unregistered(_ situation: Situation) -> Step {
        guard situation.isForASession else {
            return .leaveItForNow
        }

        // Registered a moment ago, and the system still does not have it.
        guard !situation.hasRegistered else {
            return .startOurselves(.failed(reason: "the agent stays unregistered"))
        }

        return .register
    }

    /// The agent is enabled, and no daemon answers.
    private static func unanswered(_ situation: Situation) -> Step {
        guard !situation.wasRestartedLately else {
            return .leaveItForNow
        }

        // A daemon that answered is on its way back: the system starts it again
        // when its hold is over, and having it started by hand meanwhile only
        // makes it later. It is waited for first, whatever was tried before.
        guard !situation.wasFoundGone || situation.hasWaited else {
            return .wait
        }

        let remedies: [Remedy] = [.kickstart, .registerAgain]

        guard let remedy = remedies.first(where: { !situation.tried.contains($0) }) else {
            return .startOurselves(.noAnswer)
        }

        // A daemon that is only just starting, at login or after a crash, is not
        // ended for it: it is waited for first.
        guard situation.hasWaited else {
            return .wait
        }

        guard situation.isForASession else {
            return .leaveItForNow
        }

        return remedy == .kickstart ? .kickstart : .registerAgain
    }
}
