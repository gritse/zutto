//
//  DaemonRouteTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay

/// What the app does next to have its sessions started by the daemon, as a table:
/// whether the copy's launch agent is loaded, what the daemon answered, what was tried
/// already, and whether a session is asked for or the app only looks. Every row of the
/// route's own table is here.
struct DaemonRouteTests {
    typealias Situation = DaemonRoute.Situation
    typealias Step = DaemonRoute.Step

    private static let everything: Set<DaemonRoute.Remedy> = [.kickstart, .installAgain]

    /// This agent's place in `AgentOrder`.
    private static let own = AgentOrder(number: 1, installed: 5)

    /// Another copy that keeps the catalog, in this place.
    private static func keeper(_ number: Int, _ installed: Int) -> DaemonRoute.Answer {
        .anotherKeeper(build: "b", order: AgentOrder(number: number, installed: installed))
    }

    // MARK: What answers

    @Test(arguments: [
        // The agent's own daemon is used, whatever else is the case.
        (Situation(answer: .thisBuild), Step.useDaemon),
        (Situation(answer: .thisBuild, isForASession: false), .useDaemon),
        (Situation(isLoaded: true, answer: .thisBuild, tried: everything), .useDaemon),
        (Situation(answer: .thisBuild, installFailure: "no"), .useDaemon),

        // Until step 8: another copy's daemon keeps the catalog and comes after this
        // agent (a higher number, or the same one installed later), or this agent
        // has no number: this agent's leaves the catalog to it, and that one is used.
        (Situation(isLoaded: true, answer: Self.keeper(2, 1), ownOrder: Self.own), .useDaemon),
        (Situation(isLoaded: true, answer: Self.keeper(1, 9), tried: everything, ownOrder: Self.own), .useDaemon),
        (Situation(answer: Self.keeper(2, 1), isForASession: false, ownOrder: Self.own), .useDaemon),
        (Situation(isLoaded: true, answer: Self.keeper(1, 1)), .useDaemon),

        // One that comes before this agent, or says no number, is not used: this
        // agent's daemon takes the catalog from it, and is waited for or installed.
        (Situation(isLoaded: true, answer: Self.keeper(1, 1), ownOrder: Self.own), .wait),
        (Situation(isLoaded: true, answer: Self.keeper(1, 5), ownOrder: Self.own), .wait),
        (Situation(isLoaded: true, answer: .anotherKeeper(build: "b", order: nil), ownOrder: Self.own), .wait),
        (Situation(answer: Self.keeper(1, 1), ownOrder: Self.own), .install),

        // Something else on its socket is not used, and nothing is done about it.
        (Situation(answer: .otherBuild), .startOurselves(.otherBuild)),
        (Situation(isLoaded: true, answer: .otherBuild, isForASession: false), .startOurselves(.otherBuild)),

        // Without the agent's build there is nothing to install and no socket.
        (Situation(knowsTheAgent: false), .startOurselves(.failed(reason: "the build of Hangar Agent in the app cannot be read"))),
        (Situation(knowsTheAgent: false, isForASession: false), .startOurselves(.failed(reason: "the build of Hangar Agent in the app cannot be read"))),
    ])
    func whatAnswersDecidesFirst(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: A launch agent the system does not have

    @Test(arguments: [
        // It is installed for a session, whatever was tried about a daemon.
        (Situation(), Step.install),
        (Situation(tried: everything), .install),
        (Situation(hasWaited: true), .install),

        // The first look installs it too, and no later one.
        (Situation(isForASession: false), .install),
        (Situation(tried: [.install], isForASession: false), .leaveItForNow),
        (Situation(tried: [.install]), .install),

        // Installed a moment ago and still not loaded, or the install failed: the
        // app starts the session itself.
        (Situation(hasInstalled: true), .startOurselves(.failed(reason: "the launch agent stays unloaded"))),
        (Situation(hasInstalled: true, installFailure: "launchctl bootstrap ended with status 5"), .startOurselves(.failed(reason: "launchctl bootstrap ended with status 5"))),
    ])
    func agentThatIsNotLoaded(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: A loaded agent whose daemon does not answer

    @Test(arguments: [
        // It is given its time to answer first.
        (Situation(isLoaded: true), Step.wait),
        (Situation(isLoaded: true, isForASession: false), .wait),

        // Then the system starts it again, once, for a session.
        (Situation(isLoaded: true, hasWaited: true), .kickstart),
        (Situation(isLoaded: true, hasWaited: true, isForASession: false), .leaveItForNow),

        // Then it is booted out and installed anew, once.
        (Situation(isLoaded: true, tried: [.kickstart]), .wait),
        (Situation(isLoaded: true, hasWaited: true, tried: [.kickstart]), .installAgain),
        (Situation(isLoaded: true, hasWaited: true, tried: [.kickstart], isForASession: false), .leaveItForNow),

        // Then the daemon is done without, with no more waiting.
        (Situation(isLoaded: true, tried: everything), .startOurselves(.noAnswer)),
        (Situation(isLoaded: true, tried: everything, isForASession: false), .startOurselves(.noAnswer)),

        // Installing it anew failed.
        (Situation(isLoaded: true, hasWaited: true, tried: everything, installFailure: "no"), .startOurselves(.failed(reason: "no"))),

        // A daemon that was found gone is waited for until the system's hold is
        // over, also when every remedy was tried.
        (Situation(isLoaded: true, wasFoundGone: true), .wait),
        (Situation(isLoaded: true, tried: everything, wasFoundGone: true), .wait),
        (Situation(isLoaded: true, hasWaited: true, wasFoundGone: true), .kickstart),
        (Situation(isLoaded: true, hasWaited: true, tried: everything, wasFoundGone: true), .startOurselves(.noAnswer)),
    ])
    func loadedAgentWhoseDaemonDoesNotAnswer(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: The whole way

    /// When the daemon never answers, following the route comes to an end, and
    /// names every remedy once at most: for a session, and by looking.
    @Test(arguments: [true, false], [true, false])
    func routeEndsWhenTheDaemonNeverAnswers(isLoaded: Bool, isForASession: Bool) {
        var situation = Situation(isLoaded: isLoaded, isForASession: isForASession)
        var steps: [Step] = []

        while steps.count < 10 {
            let step = DaemonRoute.next(situation)

            steps.append(step)

            switch step {
            case .install:
                situation.hasInstalled = true
                situation.tried.insert(.install)

            case .installAgain: situation.tried.insert(.installAgain)
            case .kickstart: situation.tried.insert(.kickstart)
            case .wait: situation.hasWaited = true
            case .useDaemon, .startOurselves, .leaveItForNow: break
            }

            // A fake system that loads what is installed, and a daemon that never
            // comes.
            if step == .install {
                situation.isLoaded = true
            }

            if step == .leaveItForNow || steps.last.map(Self.isGivingUp) == true {
                break
            }
        }

        #expect(steps.count <= 5)
        #expect(Set(steps.map { String(describing: $0) }).count == steps.count)
        #expect(steps.last == .leaveItForNow || steps.last.map(Self.isGivingUp) == true)

        // Looking has the system start nothing, and installs once at most.
        if !isForASession {
            #expect(steps.filter { $0 == .install }.count <= 1)
            #expect(!steps.contains(.installAgain))
            #expect(!steps.contains(.kickstart))
        }
    }

    private static func isGivingUp(_ step: Step) -> Bool {
        if case .startOurselves = step {
            return true
        }

        return false
    }
}
