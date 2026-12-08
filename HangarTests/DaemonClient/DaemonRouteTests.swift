//
//  DaemonRouteTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay

/// What the app does next to have the daemon that keeps its catalog running, as a table:
/// whether the copy's launch agent is loaded, what the daemon answered, what was tried
/// already, and whether the person asked to try again (Retry) or the app only looks. Every row of the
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
        (Situation(answer: .thisBuild, isRetried: false), .useDaemon),
        (Situation(isLoaded: true, answer: .thisBuild, tried: everything), .useDaemon),
        (Situation(answer: .thisBuild, installFailure: "no"), .useDaemon),

        // Another copy's daemon keeps the catalog and comes after this agent (a
        // higher number, or the same one installed later), or this agent has no
        // number: this agent's leaves the catalog to it, and that one is used.
        (Situation(isLoaded: true, answer: Self.keeper(2, 1), ownOrder: Self.own), .useDaemon),
        (Situation(isLoaded: true, answer: Self.keeper(1, 9), tried: everything, ownOrder: Self.own), .useDaemon),
        (Situation(answer: Self.keeper(2, 1), isRetried: false, ownOrder: Self.own), .useDaemon),
        (Situation(isLoaded: true, answer: Self.keeper(1, 1)), .useDaemon),

        // One that comes before this agent, or says no number, is not used: this
        // agent's daemon takes the catalog from it, and is waited for or installed.
        (Situation(isLoaded: true, answer: Self.keeper(1, 1), ownOrder: Self.own), .wait),
        (Situation(isLoaded: true, answer: Self.keeper(1, 5), ownOrder: Self.own), .wait),
        (Situation(isLoaded: true, answer: .anotherKeeper(build: "b", order: nil), ownOrder: Self.own), .wait),
        (Situation(answer: Self.keeper(1, 1), ownOrder: Self.own), .install),

        // Something else on its socket is not used, and nothing is done about it.
        (Situation(answer: .otherBuild), .doWithout(.otherBuild)),
        (Situation(isLoaded: true, answer: .otherBuild, isRetried: false), .doWithout(.otherBuild)),

        // Without the agent's build there is nothing to install and no socket.
        (Situation(knowsTheAgent: false), .doWithout(.failed(reason: "the build of Hangar Agent in the app cannot be read"))),
        (Situation(knowsTheAgent: false, isRetried: false), .doWithout(.failed(reason: "the build of Hangar Agent in the app cannot be read"))),
    ])
    func whatAnswersDecidesFirst(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: A launch agent the system does not have

    @Test(arguments: [
        // It is installed for a Retry, whatever was tried about a daemon.
        (Situation(), Step.install),
        (Situation(tried: everything), .install),
        (Situation(hasWaited: true), .install),

        // The first look installs it too, and no later one.
        (Situation(isRetried: false), .install),
        (Situation(tried: [.install], isRetried: false), .leaveItForNow),
        (Situation(tried: [.install]), .install),

        // Installed a moment ago and still not loaded, or the install failed: the
        // daemon is done without.
        (Situation(hasInstalled: true), .doWithout(.failed(reason: "the launch agent stays unloaded"))),
        (Situation(hasInstalled: true, installFailure: "launchctl bootstrap ended with status 5"), .doWithout(.failed(reason: "launchctl bootstrap ended with status 5"))),
    ])
    func agentThatIsNotLoaded(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: A loaded agent whose daemon does not answer

    @Test(arguments: [
        // It is given its time to answer first.
        (Situation(isLoaded: true), Step.wait),
        (Situation(isLoaded: true, isRetried: false), .wait),

        // Then the system starts it again, once, for a Retry.
        (Situation(isLoaded: true, hasWaited: true), .kickstart),
        (Situation(isLoaded: true, hasWaited: true, isRetried: false), .leaveItForNow),

        // Then it is booted out and installed anew, once.
        (Situation(isLoaded: true, tried: [.kickstart]), .wait),
        (Situation(isLoaded: true, hasWaited: true, tried: [.kickstart]), .installAgain),
        (Situation(isLoaded: true, hasWaited: true, tried: [.kickstart], isRetried: false), .leaveItForNow),

        // Then the daemon is done without, with no more waiting.
        (Situation(isLoaded: true, tried: everything), .doWithout(.noAnswer)),
        (Situation(isLoaded: true, tried: everything, isRetried: false), .doWithout(.noAnswer)),

        // Installing it anew failed.
        (Situation(isLoaded: true, hasWaited: true, tried: everything, installFailure: "no"), .doWithout(.failed(reason: "no"))),
    ])
    func loadedAgentWhoseDaemonDoesNotAnswer(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: The whole way

    /// When the daemon never answers, following the route comes to an end, and
    /// names every remedy once at most: for a Retry, and by looking.
    @Test(arguments: [true, false], [true, false])
    func routeEndsWhenTheDaemonNeverAnswers(isLoaded: Bool, isRetried: Bool) {
        var situation = Situation(isLoaded: isLoaded, isRetried: isRetried)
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
            case .useDaemon, .doWithout, .leaveItForNow: break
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
        if !isRetried {
            #expect(steps.filter { $0 == .install }.count <= 1)
            #expect(!steps.contains(.installAgain))
            #expect(!steps.contains(.kickstart))
        }
    }

    private static func isGivingUp(_ step: Step) -> Bool {
        if case .doWithout = step {
            return true
        }

        return false
    }
}
