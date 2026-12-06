//
//  DaemonSessionStarterTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What has the sessions on this Mac started, against a fake agent, a fake daemon and
/// a fake of the app starting a session itself: when the agent is registered, what is
/// done about a daemon that is another build or does not answer, each once, when the
/// app starts a session itself, and what is said about who starts them.
///
/// How long a daemon is waited for is long here where one comes, so that a busy test
/// run never makes it late, and short where none comes. The real agent and the real
/// daemon are never touched.
@MainActor
struct DaemonSessionStarterTests {
    private static let program = "/Applications/Hangar.app/Contents/MacOS/Hangar"
    private static let build = ProgramBuild(text: "this-build")

    /// A daemon of this build, one that an update of this app left behind, and one
    /// of another copy of the app.
    private static let same = DaemonHello(build: "this-build", executable: program, pid: 500, disclaims: true)
    private static let older = DaemonHello(build: "older-build", executable: program, pid: 400, disclaims: true)
    private static let otherCopy = DaemonHello(build: "older-build", executable: "/Users/me/Build/Hangar.app/Contents/MacOS/Hangar", pid: 300)

    /// What the starter said about who starts the sessions, in order.
    @MainActor
    private final class Said {
        var standings: [AgentStanding] = []
    }

    private let agent = FakeSessionAgent()
    private let daemon = FakeSessionDaemon()
    private let ourselves = FakeSessionStarter()
    private let said = Said()

    /// How long a daemon that never comes is waited for.
    private static let short = Duration.milliseconds(50)

    /// - Parameters:
    ///   - settle: How long the daemon has to answer after something was done
    ///     about it: long, unless the test is about one that does not.
    ///   - restartHold: How long after a restart was asked for the system is
    ///     not asked to start the daemon.
    private func makeStarter(settle: Duration = .seconds(60), restartHold: Duration = .seconds(60)) -> DaemonSessionStarter {
        let starter = DaemonSessionStarter(
            agent: agent,
            daemon: daemon,
            fallback: ourselves,
            build: Self.build,
            executable: Self.program,
            times: DaemonSessionStarter.Times(settle: settle, pause: .milliseconds(5), restartHold: restartHold)
        )

        starter.onStanding = { [said] in
            said.standings.append($0)
        }

        return starter
    }

    private func count(_ call: FakeSessionDaemon.Call) -> Int {
        daemon.calls.filter { $0 == call }.count
    }

    // MARK: Registering

    @Test func firstSessionRegistersTheAgentOnceAndEveryOneIsAskedOfTheDaemon() async throws {
        let starter = makeStarter()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await starter.start(socket: "/t/a")
        try await starter.start(socket: "/t/b")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// The daemon needs a moment after it was registered: it is asked until it
    /// answers.
    @Test func daemonIsWaitedForAfterItWasRegistered() async throws {
        let starter = makeStarter()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.notReached(reason: "not yet")), .success(Self.same)]
        }

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
    }

    @Test func startsThatComeWhileTheDaemonIsFoundOutWaitForThatAndRegisterOnce() async throws {
        let starter = makeStarter()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.failure(.noAnswer), .success(Self.same)]
        }

        let starts = ["/t/a", "/t/b", "/t/c"].map { socket in
            Task {
                try await starter.start(socket: socket)
            }
        }

        for start in starts {
            try await start.value
        }

        #expect(agent.calls == [.register])
        #expect(count(.hello) == 2)
        #expect(Set(daemon.calls.suffix(3)) == [.start(socket: "/t/a"), .start(socket: "/t/b"), .start(socket: "/t/c")])
        #expect(ourselves.started.isEmpty)
    }

    /// The person turned Hangar's background activity off: nothing is registered
    /// behind their back, the app starts the session, and why is said.
    @Test func agentThatNeedsApprovalIsLeftAloneAndTheAppStartsTheSession() async throws {
        let starter = makeStarter()

        agent.status = .requiresApproval

        try await starter.start(socket: "/t/a")
        try await starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.needsApproval)])
    }

    /// Once they turn it on again, the next session finds the daemon.
    @Test func agentThatIsApprovedAgainIsUsedFromTheNextSessionOn() async throws {
        let starter = makeStarter()

        agent.status = .requiresApproval

        try await starter.start(socket: "/t/a")

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        try await starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.needsApproval), .daemon])
    }

    @Test func registrationThePersonDeniedIsToldAsNeedingApproval() async throws {
        let starter = makeStarter()

        agent.registerError = .deniedByThePerson

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.needsApproval)])
    }

    @Test func registrationThatFailsIsSaidWithItsReasonAndTheAppStartsTheSession() async throws {
        let starter = makeStarter()

        agent.registerError = .failed(reason: "The signature is not valid.")

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "The signature is not valid."))])
    }

    /// The system says the agent is registered already: its status then says where
    /// it stands, and the daemon is asked.
    @Test func agentTheSystemHasAlreadyIsUsedAsItStands() async throws {
        let starter = makeStarter()

        agent.registerError = .alreadyRegistered
        daemon.hellos = [.success(Self.same)]

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// Registering went through and the system still does not have the agent: it
    /// is not registered over and over.
    @Test func agentThatStaysUnregisteredIsRegisteredOnceForASession() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.statusAfterRegistering = .notRegistered

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "the agent stays unregistered"))])
    }

    // MARK: Another build

    /// An update of the app left the old daemon running: it is asked to start
    /// again, and the new one is used.
    @Test func daemonOfAnotherBuildIsAskedToStartAgainAndTheNewOneIsUsed() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.older), .success(Self.same)]

        try await starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .restart, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatStaysAnotherBuildIsAskedToStartAgainOnlyOnce() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        try await starter.start(socket: "/t/a")
        try await starter.start(socket: "/t/b")

        #expect(count(.restart) == 1)
        // Its program is at this app's path: registering again would change nothing.
        #expect(agent.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherCopy)])
    }

    /// Another copy of the app has the agent: after the restart, this copy's is
    /// registered in its place, once.
    @Test func daemonOfAnotherCopyIsReplacedByRegisteringThisCopysAgentOnce() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonOfAnotherCopyThatStaysIsGivenUpAfterEveryRemedyWasTriedOnce() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        try await starter.start(socket: "/t/a")
        try await starter.start(socket: "/t/b")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherCopy)])
    }

    /// A daemon that ran for less than ten seconds is held back by the system
    /// after it exits. Having the system start it by hand then makes it later
    /// still: the app starts that session itself, and the remedy is kept.
    @Test func daemonThatIsSlowToComeBackAfterARestartIsNotStartedByHand() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        try await starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer)])

        // The system has started it meanwhile: the next session finds it.
        daemon.hellos = [.success(Self.same)]

        try await starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.last == .start(socket: "/t/b"))
        #expect(said.standings == [.app(.noAnswer), .daemon])
    }

    /// Once the system had its time and the daemon still does not answer, it is
    /// started by hand as any daemon that does not answer.
    @Test func daemonThatNeverCameBackAfterARestartIsStartedByHandLater() async throws {
        let starter = makeStarter(settle: Self.short, restartHold: .zero)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    // MARK: No answer

    @Test func daemonThatDoesNotAnswerIsStartedAgainByTheSystemAndThenUsed() async throws {
        let starter = makeStarter()

        agent.status = .enabled

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(daemon.calls == [.hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatNeverAnswersIsStartedAgainOnlyOnceAndTheAppStartsTheSessions() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled

        try await starter.start(socket: "/t/a")
        try await starter.start(socket: "/t/b")

        #expect(agent.calls == [.kickstart])
        #expect(count(.restart) == 0)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.noAnswer)])
    }

    /// That the daemon is not there is never kept: one that comes back is found by
    /// the next session.
    @Test func daemonThatComesBackIsFoundByTheNextSession() async throws {
        let starter = makeStarter(settle: Self.short)

        agent.status = .enabled

        try await starter.start(socket: "/t/a")

        daemon.hellos = [.success(Self.same)]

        try await starter.start(socket: "/t/b")

        #expect(agent.calls == [.kickstart])
        #expect(daemon.calls.suffix(2) == [.hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer), .daemon])
    }

    // MARK: A start that fails

    @Test func daemonThatGoesWhileItIsAskedHasThatSessionStartedByTheApp() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]

        try await starter.start(socket: "/t/a")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .app(.noAnswer)])

        // The next one looks for the daemon again, and finds it.
        try await starter.start(socket: "/t/b")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a"), .hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .app(.noAnswer), .daemon])
    }

    /// The daemon tried and could not: the same program would fail the same way
    /// for the app, so the tab is told.
    @Test func sessionTheDaemonCouldNotStartIsNotStartedAnotherWay() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: SessionExitStatus.noAnswer, message: "the session did not listen in time"))]

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.noAnswer, message: "the session did not listen in time")) {
            try await starter.start(socket: "/t/a")
        }

        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A daemon that did not answer in time may have started the session all the
    /// same: the app's own start then finds one listening, which is the one.
    @Test func sessionThatListensAfterAllIsTheOneThatWasAskedFor() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        try await starter.start(socket: "/t/a")

        #expect(ourselves.started == ["/t/a"])
    }

    @Test func sessionTheAppCannotStartItselfIsToldAsItFailed() async throws {
        let starter = makeStarter()

        agent.status = .requiresApproval
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")) {
            try await starter.start(socket: "/t/a")
        }
    }

    // MARK: Many at once

    @Test func neverMoreThanFourSessionsAreAskedOfTheDaemonAtOnce() async throws {
        let starter = makeStarter()
        let (held, release) = AsyncStream.makeStream(of: Void.self)
        let counted = Said()
        var inFlight = 0
        var most = 0

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        daemon.whileStarting = {
            inFlight += 1
            most = max(most, inFlight)
            counted.standings.append(.daemon)

            for await _ in held {}

            inFlight -= 1
        }

        let starts = (1...10).map { number in
            Task {
                try await starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil { inFlight == DaemonSessionStarter.startsAtOnce }

        // Nothing more is asked while four are on their way.
        try await Task.sleep(for: .milliseconds(100))

        #expect(inFlight == 4)
        #expect(count(.hello) == 1)

        release.finish()

        for start in starts {
            try await start.value
        }

        #expect(most == 4)
        #expect(counted.standings.count == 10)
        #expect(ourselves.started.isEmpty)
    }

    // MARK: Looking, without a session

    /// At launch the app only looks: an agent that was never registered is not
    /// registered by looking, and nobody is asked anything.
    @Test func lookingNeverRegistersTheAgent() async throws {
        let starter = makeStarter()

        starter.check()

        // Nothing is to happen, so there is nothing to wait for.
        try await Task.sleep(for: .milliseconds(100))

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(said.standings.isEmpty)
        #expect(starter.standing == .unknown)
    }

    /// An agent that is registered is asked at launch, so that an update of the
    /// app replaces the old daemon before the first new tab.
    @Test func lookingAtAnEnabledAgentReplacesADaemonOfAnotherBuild() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.older), .success(Self.same)]

        starter.check()

        await waitUntil { said.standings == [.daemon] }

        #expect(said.standings == [.daemon])
        #expect(daemon.calls == [.hello, .restart, .hello])
        #expect(agent.calls.isEmpty)

        // What was found out is kept: looking again asks nobody.
        starter.check()

        try await Task.sleep(for: .milliseconds(50))

        #expect(daemon.calls == [.hello, .restart, .hello])
    }

    /// The person turns Hangar's background activity off while the app runs: the
    /// next look says so, and the next session is started by the app.
    @Test func lookingAfterBackgroundActivityWasTurnedOffSaysSo() async throws {
        let starter = makeStarter()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        try await starter.start(socket: "/t/a")

        agent.status = .requiresApproval
        starter.check()

        await waitUntil { said.standings.count == 2 }

        #expect(said.standings == [.daemon, .app(.needsApproval)])

        try await starter.start(socket: "/t/b")

        #expect(ourselves.started == ["/t/b"])
        #expect(agent.calls.isEmpty)
    }

    @Test func settingsAreOpenedWhereTheAgentIsTurnedOnAndOff() {
        let starter = makeStarter()

        starter.openSettings()

        #expect(agent.calls == [.openLoginItemsSettings])
    }
}
