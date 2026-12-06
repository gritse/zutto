//
//  DaemonRouteTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the app does next to have its sessions started by the daemon, as a table:
/// where the agent stands, what the daemon answered, and what was tried already.
struct DaemonRouteTests {
    typealias Situation = DaemonRoute.Situation
    typealias Step = DaemonRoute.Step

    @Test(arguments: [
        // An agent the system does not have is registered, whatever was tried.
        (Situation(agent: .notRegistered), Step.register),
        (Situation(agent: .notRegistered, tried: [.restart, .registerAgain, .kickstart]), .register),

        // One the person turned off, or the system refused, is left alone.
        (Situation(agent: .needsApproval), .startOurselves(.needsApproval)),
        (Situation(agent: .needsApproval, answer: .sameBuild), .startOurselves(.needsApproval)),
        (Situation(agent: .failed(reason: "no"), answer: .sameBuild), .startOurselves(.failed(reason: "no"))),

        // A daemon of this build is used, whatever was tried to get there.
        (Situation(agent: .enabled, answer: .sameBuild), .useDaemon),
        (Situation(agent: .enabled, answer: .sameBuild, tried: [.restart, .registerAgain, .kickstart]), .useDaemon),

        // Another build at this app's path: an update left it. It is asked to
        // start again, once, and nothing else helps.
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: true)), .askRestart),
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: true), tried: [.kickstart]), .askRestart),
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: true), tried: [.restart]), .startOurselves(.otherCopy)),

        // Another copy of the app has the agent: after the restart, this copy's
        // is registered in its place, once.
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: false)), .askRestart),
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: false), tried: [.restart]), .registerAgain),
        (Situation(agent: .enabled, answer: .otherBuild(sameProgram: false), tried: [.restart, .registerAgain]), .startOurselves(.otherCopy)),

        // No answer: the system is asked to start the daemon again, once.
        (Situation(agent: .enabled, answer: .none), .kickstart),
        (Situation(agent: .enabled, answer: .none, tried: [.restart, .registerAgain]), .kickstart),
        (Situation(agent: .enabled, answer: .none, tried: [.kickstart]), .startOurselves(.noAnswer)),
    ])
    func nextStepFollowsFromWhereTheAgentStandsAndWhatTheDaemonAnswered(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    /// Whatever the daemon answers, following the route comes to an end: every
    /// remedy is named once at most.
    @Test(arguments: [
        DaemonRoute.Answer.otherBuild(sameProgram: true), .otherBuild(sameProgram: false), .none,
    ])
    func routeEndsWhenNothingChangesTheDaemonsAnswer(answer: DaemonRoute.Answer) {
        var situation = Situation(agent: .enabled, answer: answer)
        var steps: [Step] = []

        for _ in 0..<10 {
            let step = DaemonRoute.next(situation)

            steps.append(step)

            switch step {
            case .askRestart: situation.tried.insert(.restart)
            case .registerAgain: situation.tried.insert(.registerAgain)
            case .kickstart: situation.tried.insert(.kickstart)
            case .register, .useDaemon, .startOurselves: break
            }

            if case .startOurselves = step {
                break
            }
        }

        #expect(steps.count <= 3)
        #expect(Set(steps.map { String(describing: $0) }).count == steps.count)

        guard case .startOurselves = steps.last else {
            Issue.record("the route did not end with the app starting sessions itself")

            return
        }
    }
}
