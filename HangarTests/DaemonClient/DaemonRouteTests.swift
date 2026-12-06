//
//  DaemonRouteTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// What the app does next to have its sessions started by the daemon, as a table:
/// where the agent stands, what the daemon answered, what was tried already, and
/// whether a session is asked for or the app only looks. Every row of the route's
/// own table is here.
struct DaemonRouteTests {
    typealias Situation = DaemonRoute.Situation
    typealias Step = DaemonRoute.Step

    private static let everything: Set<DaemonRoute.Remedy> = [.restart, .registerAgain, .kickstart]

    // MARK: An agent the system does not have, or does not run

    @Test(arguments: [
        // It is registered for a session, whatever was tried about a daemon.
        (Situation(registration: .notRegistered), Step.register),
        (Situation(registration: .notRegistered, tried: everything), .register),
        (Situation(registration: .notRegistered, wasRestartedLately: true), .register),

        // Never by looking.
        (Situation(registration: .notRegistered, isForASession: false), .leaveItForNow),
        (Situation(registration: .notRegistered, isForASession: false, hasRegistered: true), .leaveItForNow),

        // Registered a moment ago, and the system still does not have it.
        (Situation(registration: .notRegistered, hasRegistered: true), .startOurselves(.failed(reason: "the agent stays unregistered"))),

        // One the person turned off, or the system refused, is left alone, also
        // when a daemon still answers.
        (Situation(registration: .needsApproval), .startOurselves(.needsApproval)),
        (Situation(registration: .needsApproval, answer: .thisBuild), .startOurselves(.needsApproval)),
        (Situation(registration: .needsApproval, isForASession: false), .startOurselves(.needsApproval)),
        (Situation(registration: .failed(reason: "no"), answer: .thisBuild), .startOurselves(.failed(reason: "no"))),
        (Situation(registration: .failed(reason: "no"), isForASession: false), .startOurselves(.failed(reason: "no"))),
    ])
    func agentThatIsNotEnabledIsRegisteredForASessionOrLeftAlone(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: What the system says, and what it said when it refused

    /// What the system says of the agent now wins over a refusal that was kept,
    /// whenever it says that it has the agent: the person may have mended what it
    /// refused for. A refusal counts for an agent the system still does not have.
    @Test(arguments: [
        (LaunchAgentStatus.enabled, DaemonRoute.Registration?.none, DaemonRoute.Registration.enabled),
        (.requiresApproval, nil, .needsApproval),
        (.notRegistered, nil, .notRegistered),
        (.enabled, .failed(reason: "no"), .enabled),
        (.enabled, .needsApproval, .enabled),
        (.requiresApproval, .failed(reason: "no"), .needsApproval),
        (.notRegistered, .failed(reason: "no"), .failed(reason: "no")),
        (.notRegistered, .needsApproval, .needsApproval),
    ])
    func registrationIsWhatTheSystemSaysNowUnlessItOnlySaysThatItHasNoAgent(
        status: LaunchAgentStatus,
        refusal: DaemonRoute.Registration?,
        expected: DaemonRoute.Registration
    ) {
        #expect(DaemonRoute.Registration(status: status, refusal: refusal) == expected)
    }

    // MARK: A daemon that answers

    @Test(arguments: [
        // This build, from this app's program: used, whatever it took, and also
        // by looking.
        (Situation(registration: .enabled, answer: .thisBuild), Step.useDaemon),
        (Situation(registration: .enabled, answer: .thisBuild, tried: everything), .useDaemon),
        (Situation(registration: .enabled, answer: .thisBuild, isForASession: false), .useDaemon),
        (Situation(registration: .enabled, answer: .thisBuild, wasRestartedLately: true), .useDaemon),

        // Another build at this app's path: an update left it. It is asked to
        // start again, once, also by looking, and nothing else helps.
        (Situation(registration: .enabled, answer: .otherBuild), .askRestart),
        (Situation(registration: .enabled, answer: .otherBuild, isForASession: false), .askRestart),
        (Situation(registration: .enabled, answer: .otherBuild, tried: [.kickstart, .registerAgain]), .askRestart),
        (Situation(registration: .enabled, answer: .otherBuild, tried: [.restart]), .startOurselves(.otherBuild)),
        (Situation(registration: .enabled, answer: .otherBuild, tried: [.restart], isForASession: false), .startOurselves(.otherBuild)),

        // A program at another path: another copy has the agent, or this one was
        // moved. After the restart, this copy's agent is registered in its place,
        // once, and only for a session.
        (Situation(registration: .enabled, answer: .otherCopy), .askRestart),
        (Situation(registration: .enabled, answer: .otherCopy, isForASession: false), .askRestart),
        (Situation(registration: .enabled, answer: .otherCopy, tried: [.restart]), .registerAgain),
        (Situation(registration: .enabled, answer: .otherCopy, tried: [.restart, .kickstart]), .registerAgain),
        (Situation(registration: .enabled, answer: .otherCopy, tried: [.restart], isForASession: false), .leaveItForNow),
        (Situation(registration: .enabled, answer: .otherCopy, tried: [.restart, .registerAgain]), .startOurselves(.otherCopy)),
        (Situation(registration: .enabled, answer: .otherCopy, tried: [.restart, .registerAgain], isForASession: false), .startOurselves(.otherCopy)),
    ])
    func daemonThatAnswersIsUsedOrReplacedByWhatFitsWhatItIs(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: No answer

    @Test(arguments: [
        // A daemon that is only just starting is waited for before anything is
        // done to it, also by looking.
        (Situation(registration: .enabled), Step.wait),
        (Situation(registration: .enabled, isForASession: false), .wait),
        (Situation(registration: .enabled, tried: [.restart]), .wait),

        // Waited for, the system is asked to start it again, once, for a session.
        (Situation(registration: .enabled, hasWaited: true), .kickstart),
        (Situation(registration: .enabled, hasWaited: true, tried: [.restart]), .kickstart),
        (Situation(registration: .enabled, hasWaited: true, isForASession: false), .leaveItForNow),

        // Then the agent is registered anew, once: the system may not find the
        // program it was registered with any more.
        (Situation(registration: .enabled, tried: [.kickstart]), .wait),
        (Situation(registration: .enabled, hasWaited: true, tried: [.kickstart]), .registerAgain),
        (Situation(registration: .enabled, hasWaited: true, tried: [.kickstart], isForASession: false), .leaveItForNow),

        // With nothing left to try, nothing is waited for either.
        (Situation(registration: .enabled, tried: [.kickstart, .registerAgain]), .startOurselves(.noAnswer)),
        (Situation(registration: .enabled, hasWaited: true, tried: everything), .startOurselves(.noAnswer)),
        (Situation(registration: .enabled, tried: [.kickstart, .registerAgain], isForASession: false), .startOurselves(.noAnswer)),

        // A moment after a restart was asked for, the system is about to start
        // it: nothing is done and nothing is said, waited or not.
        (Situation(registration: .enabled, tried: [.restart], wasRestartedLately: true), .leaveItForNow),
        (Situation(registration: .enabled, hasWaited: true, tried: [.restart], wasRestartedLately: true), .leaveItForNow),
        (Situation(registration: .enabled, hasWaited: true, tried: everything, wasRestartedLately: true), .leaveItForNow),

        // One that answered and was found gone since is on its way back: it is
        // waited for first, also when every remedy was tried, and by looking.
        // After that, as any daemon that does not answer.
        (Situation(registration: .enabled, wasFoundGone: true), .wait),
        (Situation(registration: .enabled, tried: [.kickstart, .registerAgain], wasFoundGone: true), .wait),
        (Situation(registration: .enabled, tried: everything, wasFoundGone: true), .wait),
        (Situation(registration: .enabled, isForASession: false, wasFoundGone: true), .wait),
        (Situation(registration: .enabled, hasWaited: true, wasFoundGone: true), .kickstart),
        (Situation(registration: .enabled, hasWaited: true, tried: [.kickstart, .registerAgain], wasFoundGone: true), .startOurselves(.noAnswer)),
        (Situation(registration: .enabled, tried: [.restart], wasRestartedLately: true, wasFoundGone: true), .leaveItForNow),
    ])
    func daemonThatDoesNotAnswerIsWaitedForThenStartedAgainThenRegisteredAnew(situation: Situation, step: Step) {
        #expect(DaemonRoute.next(situation) == step)
    }

    // MARK: The whole way

    /// Whatever the daemon answers, following the route comes to an end, and names
    /// every remedy once at most: for a session, and by looking.
    @Test(arguments: [DaemonRoute.Answer.otherBuild, .otherCopy, .none], [true, false])
    func routeEndsWhenNothingChangesTheDaemonsAnswer(answer: DaemonRoute.Answer, isForASession: Bool) {
        var situation = Situation(registration: .enabled, answer: answer, isForASession: isForASession)
        var steps: [Step] = []

        while steps.count < 10 {
            let step = DaemonRoute.next(situation)

            steps.append(step)

            switch step {
            case .askRestart: situation.tried.insert(.restart)
            case .registerAgain: situation.tried.insert(.registerAgain)
            case .kickstart: situation.tried.insert(.kickstart)
            case .wait: situation.hasWaited = true
            case .register, .useDaemon, .startOurselves, .leaveItForNow: break
            }

            if step == .leaveItForNow || steps.last.map(Self.isGivingUp) == true {
                break
            }
        }

        #expect(steps.count <= 4)
        #expect(Set(steps.map { String(describing: $0) }).count == steps.count)
        #expect(steps.last == .leaveItForNow || steps.last.map(Self.isGivingUp) == true)

        // Looking registers nothing and has the system start nothing.
        if !isForASession {
            #expect(!steps.contains(.registerAgain))
            #expect(!steps.contains(.kickstart))
            #expect(!steps.contains(.register))
        }
    }

    private static func isGivingUp(_ step: Step) -> Bool {
        if case .startOurselves = step {
            return true
        }

        return false
    }
}
