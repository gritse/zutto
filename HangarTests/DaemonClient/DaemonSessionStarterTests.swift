//
//  DaemonSessionStarterTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What has the sessions on this Mac started, and what finds out whether the daemon
/// can be used, against a fake agent, a fake daemon and a fake of the app starting a
/// session itself: when the agent is registered, what is done about a daemon that is
/// another build, another copy's or does not answer, each once, what only looking may
/// do, when the app starts a session itself, and what is said about who starts them.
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

    /// The daemon of this very build, whose program is where the app was before it
    /// was moved: what it says of its build is the same.
    private static let leftBehind = DaemonHello(build: "this-build", executable: "/Users/me/Downloads/Hangar.app/Contents/MacOS/Hangar", pid: 200)

    /// The daemon of this build that the system started again after one ended.
    private static let reborn = DaemonHello(build: "this-build", executable: program, pid: 501, disclaims: true)

    /// What the starter said about who starts the sessions, in order.
    @MainActor
    private final class Said {
        var standings: [DaemonStanding] = []
    }

    private let agent = FakeLaunchAgent()
    private let daemon = FakeSessionDaemon()
    private let ourselves = FakeSessionStarter()
    private let said = Said()

    /// How long a daemon that never comes is waited for.
    private static let short = Duration.milliseconds(50)

    /// What finds out whether the daemon can be used, and what has sessions started.
    private struct Made {
        let readiness: DaemonReadiness
        let starter: DaemonSessionStarter
    }

    /// - Parameters:
    ///   - settle: How long the daemon has to answer after something was done
    ///     about it: long, unless the test is about one that does not.
    ///   - restartHold: How long after a restart was asked for the system is
    ///     left to start the daemon.
    ///   - systemHold: How long after it last started a daemon the system holds
    ///     back one that ended: none, unless the test is about a daemon that ended
    ///     young.
    private func make(settle: Duration = .seconds(60), restartHold: Duration = .seconds(60), systemHold: Duration = .zero) -> Made {
        let readiness = DaemonReadiness(
            agent: agent,
            daemon: daemon,
            build: Self.build,
            executable: Self.program,
            files: FakeProgramFiles(),
            times: DaemonReadiness.Times(settle: settle, pause: .milliseconds(5), restartHold: restartHold, systemHold: systemHold)
        )

        readiness.onStanding = { [said] in
            said.standings.append($0)
        }

        return Made(readiness: readiness, starter: DaemonSessionStarter(readiness: readiness, daemon: daemon, fallback: ourselves))
    }

    private func count(_ call: FakeSessionDaemon.Call) -> Int {
        daemon.calls.filter { $0 == call }.count
    }

    /// The sessions the daemon was asked for, in order.
    private var starts: [FakeSessionDaemon.Call] {
        daemon.calls.filter { $0 != .hello && $0 != .restart }
    }

    // MARK: Registering

    @Test func firstSessionRegistersTheAgentOnceAndEveryOneIsAskedOfTheDaemon() async throws {
        let made = make()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// The daemon needs a moment after it was registered: it is asked until it
    /// answers.
    @Test func daemonIsWaitedForAfterItWasRegistered() async throws {
        let made = make()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.notReached(reason: "not yet")), .success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
    }

    @Test func startsThatComeWhileTheDaemonIsFoundOutWaitForThatAndRegisterOnce() async throws {
        let made = make()

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.failure(.noAnswer), .success(Self.same)]
        }

        let starts = ["/t/a", "/t/b", "/t/c"].map { socket in
            Task {
                try await made.starter.start(socket: socket)
            }
        }

        for start in starts {
            try await start.value
        }

        #expect(agent.calls == [.register])
        #expect(count(.hello) == 2)
        #expect(Set(self.starts) == [.start(socket: "/t/a"), .start(socket: "/t/b"), .start(socket: "/t/c")])
        #expect(ourselves.started.isEmpty)
    }

    /// The person turned Hangar's background activity off: nothing is registered
    /// behind their back, the app starts the session, and why is said.
    @Test func agentThatNeedsApprovalIsLeftAloneAndTheAppStartsTheSession() async throws {
        let made = make()

        agent.status = .requiresApproval

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.needsApproval)])
    }

    /// Once they turn it on again, the next session finds the daemon.
    @Test func agentThatIsApprovedAgainIsUsedFromTheNextSessionOn() async throws {
        let made = make()

        agent.status = .requiresApproval

        try await made.starter.start(socket: "/t/a")

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.needsApproval), .daemon])
    }

    /// The system refuses an agent the person turned off, registered or not: the
    /// window then offers the switch.
    @Test(arguments: [
        LaunchAgentError.deniedByThePerson(reason: "No. (SMAppServiceErrorDomain 6)"),
        .notPermitted(reason: "Operation not permitted (SMAppServiceErrorDomain 1)"),
    ])
    func registrationThePersonDeniedIsToldAsNeedingApproval(refusal: LaunchAgentError) async throws {
        let made = make()

        agent.registerError = refusal

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.needsApproval)])
    }

    /// A system that refuses the agent is not asked again for every tab: what it
    /// said is kept, until the person has been back to the window, where they may
    /// have mended what it refused for.
    @Test func registrationThatFailsIsKeptUntilThePersonComesBackToTheWindow() async throws {
        let made = make()

        agent.registerError = .failed(reason: "The signature is not valid.")

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.failed(reason: "The signature is not valid."))])

        // Looking registers nothing, and no longer tells what the person may have
        // mended: the next session asks the system again.
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count == 2 }

        #expect(agent.calls == [.register])
        #expect(said.standings == [.app(.failed(reason: "The signature is not valid.")), .unknown])

        try await made.starter.start(socket: "/t/c")

        #expect(agent.calls == [.register, .register])
        #expect(ourselves.started == ["/t/a", "/t/b", "/t/c"])
        #expect(said.standings == [.app(.failed(reason: "The signature is not valid.")), .unknown, .app(.failed(reason: "The signature is not valid."))])
    }

    /// The person turned Hangar's background activity on again while the system's
    /// refusal was kept: when they come back to the window, the warning goes, and
    /// the next session registers the agent.
    @Test func refusalThePersonMendedIsNotToldWhenTheyComeBackAndTheNextSessionRegisters() async throws {
        let made = make()

        agent.registerError = .notPermitted(reason: "Operation not permitted (SMAppServiceErrorDomain 1)")

        try await made.starter.start(socket: "/t/a")

        agent.registerError = nil

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count == 2 }

        #expect(said.standings == [.app(.needsApproval), .unknown])
        #expect(agent.calls == [.register])

        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.register, .register])
        #expect(starts == [.start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.needsApproval), .unknown, .daemon])
    }

    /// A refusal is over once the system has the agent: when the agent is
    /// unregistered later, the next session registers it, and the old refusal does
    /// not come back.
    @Test func refusalDoesNotComeBackAfterTheSystemHadTheAgent() async throws {
        let made = make()

        agent.registerError = .failed(reason: "The signature is not valid.")

        try await made.starter.start(socket: "/t/a")

        // Mended without a look: the next session finds the agent enabled.
        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        // `Hangar agent unregister`, and the daemon with it.
        agent.status = .notRegistered
        agent.registerError = nil
        daemon.hellos = []
        made.readiness.daemonWentMissing(isGone: true)

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/c")

        #expect(agent.calls == [.register, .register])
        #expect(starts == [.start(socket: "/t/b"), .start(socket: "/t/c")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "The signature is not valid.")), .daemon, .unknown, .daemon])
    }

    /// A refusal that was kept does not outlive the person's fix: once the system
    /// says that it has the agent, that is what holds, also for a mere look.
    @Test func refusalIsOverruledOnceTheSystemSaysThatItHasTheAgent() async throws {
        let made = make()

        agent.registerError = .failed(reason: "The signature is not valid.")

        try await made.starter.start(socket: "/t/a")

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count == 2 }

        #expect(said.standings == [.app(.failed(reason: "The signature is not valid.")), .daemon])
        #expect(agent.calls == [.register])
    }

    @Test func refusalGivesWayToBackgroundActivityThatIsTurnedOff() async throws {
        let made = make()

        agent.registerError = .failed(reason: "The signature is not valid.")

        try await made.starter.start(socket: "/t/a")

        agent.status = .requiresApproval
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count == 2 }

        #expect(said.standings == [.app(.failed(reason: "The signature is not valid.")), .app(.needsApproval)])
        #expect(agent.calls == [.register])
    }

    /// The system says the agent is registered already: its status then says where
    /// it stands, and the daemon is asked.
    @Test func agentTheSystemHasAlreadyIsUsedAsItStands() async throws {
        let made = make()

        agent.registerError = .alreadyRegistered
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// Registering went through and the system still does not have the agent: it
    /// is not registered over and over.
    @Test func agentThatStaysUnregisteredIsRegisteredOnceForASession() async throws {
        let made = make(settle: Self.short)

        agent.statusAfterRegistering = .notRegistered

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.register])
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "the agent stays unregistered"))])
    }

    // MARK: Another build

    /// An update of the app left the old daemon running: it is asked to start
    /// again, and the new one is used.
    @Test func daemonOfAnotherBuildIsAskedToStartAgainAndTheNewOneIsUsed() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.older), .success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .restart, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatStaysAnotherBuildIsAskedToStartAgainOnlyOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(count(.restart) == 1)
        // Its program is at this app's path: registering again would change nothing.
        #expect(agent.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherBuild)])
    }

    /// A daemon that ran for less than ten seconds is held back by the system
    /// after it exits. Having the system start it by hand then makes it later
    /// still: the app starts that session itself, keeps the remedy, and says
    /// nothing is wrong, because nothing is.
    @Test func daemonThatIsSlowToComeBackAfterARestartIsNotStartedByHandAndNotCalledTrouble() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings.isEmpty)

        // The system has started it meanwhile: the next session finds it.
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/c")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.last == .start(socket: "/t/c"))
        #expect(said.standings == [.daemon])
    }

    /// Once the system had its time and the daemon still does not answer, it is
    /// started by hand as any daemon that does not answer.
    @Test func daemonThatNeverCameBackAfterARestartIsStartedByHandLater() async throws {
        let made = make(settle: Self.short, restartHold: .zero)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    // MARK: Another copy, and an app that was moved

    /// Another copy of the app has the agent: after the restart, this copy's is
    /// registered in its place, once.
    @Test func daemonOfAnotherCopyIsReplacedByRegisteringThisCopysAgentOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonOfAnotherCopyThatStaysIsGivenUpAfterEveryRemedyWasTriedOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherCopy)])
    }

    /// The app was moved, as from Downloads to Applications: its file is the same,
    /// so the daemon says it is this build, but it starts sessions from where the
    /// app was, where nothing is any more. It is another copy's all the same, and
    /// this copy's agent is registered in its place.
    @Test func daemonOfThisBuildWhoseProgramIsElsewhereIsReplacedLikeAnotherCopys() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.leftBehind)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A daemon that cannot start its program at all, as one whose app was moved
    /// from under it, or that does not know what it is asked, is looked into again
    /// for that very session: it turns out to be another copy's, is replaced, and
    /// the new one starts the session.
    @Test(arguments: [SessionExitStatus.systemFailure, SessionExitStatus.usage])
    func daemonThatCouldNotEvenTryIsLookedIntoAgainAndReplacedForThatSession(status: Int32) async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: status, message: "the session could not be started: No such file or directory"))]

        // What it says of itself once it is asked again: its program is elsewhere.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/a") }).count == 1 {
                daemon.hellos = [.success(Self.leftBehind)]
            }
        }

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// And when it cannot be replaced either, the app starts that session.
    @Test func daemonThatCouldNotEvenTryTwiceLeavesTheSessionToTheApp() async throws {
        let made = make()
        let refusal = DaemonAskError.refused(status: SessionExitStatus.systemFailure, message: "the session could not be started: No such file or directory")

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(refusal), .failure(refusal)]

        try await made.starter.start(socket: "/t/a")

        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .daemon, .unknown])
    }

    // MARK: No answer

    /// A daemon that is only just starting, at login or after a crash, is waited
    /// for: having the system start it again would end it, and hold it back.
    @Test func daemonThatIsOnlyJustStartingIsWaitedForAndNotStartedAgain() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.noAnswer), .success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatDoesNotAnswerInItsTimeIsStartedAgainByTheSystemAndThenUsed() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(count(.hello) >= 3)
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// Started again and still silent: the system may not find the program the
    /// agent was registered with, as after the app was moved and the Mac
    /// restarted. The agent is registered anew, once, and then the daemon is done
    /// without, with no more waiting for it.
    @Test func daemonThatNeverAnswersIsStartedAgainOnceRegisteredAnewOnceAndThenDoneWithout() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled

        try await made.starter.start(socket: "/t/a")

        let asked = count(.hello)

        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(count(.restart) == 0)
        #expect(count(.hello) == asked + 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.noAnswer)])
    }

    @Test func agentThatIsRegisteredAnewBringsBackADaemonTheSystemCouldNotStart() async throws {
        let made = make(settle: Self.short)
        var started = 0

        agent.status = .enabled

        agent.whenStarted = { [daemon] in
            started += 1

            // The kickstart starts nothing; the registration does.
            if started == 2 {
                daemon.hellos = [.success(Self.same)]
            }
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// That the daemon is not there is never kept: one that comes back is found by
    /// the next session.
    @Test func daemonThatComesBackIsFoundByTheNextSession() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled

        try await made.starter.start(socket: "/t/a")

        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        #expect(daemon.calls.suffix(2) == [.hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer), .daemon])
    }

    // MARK: A start that fails

    /// The daemon took the connection and did not answer: it may have started the
    /// session all the same, so nothing more is asked of it for this one, and the
    /// app starts it. Nothing is called trouble before the next session has looked.
    @Test func daemonThatDoesNotAnswerAStartHasThatSessionStartedByTheApp() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]

        try await made.starter.start(socket: "/t/a")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown])

        // The next one looks for the daemon again, and finds it.
        try await made.starter.start(socket: "/t/b")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a"), .hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// The daemon died a moment ago, and the app still took it for ready: the
    /// first session after that finds nobody listening. The system starts a daemon
    /// again within moments, so it is waited for, and it starts that session: one
    /// the app started would end with a Force Quit for as long as it lives.
    @Test func daemonThatDiedIsWaitedForAndStartsTheSessionThatFoundItGone() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        try await made.starter.start(socket: "/t/a")

        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        // launchd is at it: the daemon answers again after a moment.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/b") }).count == 1 {
                daemon.hellos = [.failure(.notReached(reason: "Connection refused")), .failure(.notReached(reason: "Connection refused")), .success(Self.same)]
            }
        }

        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a"), .start(socket: "/t/b"), .start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon, .unknown, .daemon])
    }

    /// The daemon that answered ended, maybe a moment after the system started it,
    /// and the system starts it again no sooner than its hold is over: until then
    /// it is waited for, also far beyond the time a daemon has to answer, and
    /// nothing is done to it. Having it started by hand would only make it later.
    @Test func daemonThatDiedYoungIsWaitedForThroughTheSystemsHoldAndNothingIsDoneToIt() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        // Thirty questions take six times as long as a daemon has to answer: it
        // comes back within the hold, but not within that time.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/a") }).count == 1 {
                daemon.hellos = Array(repeating: .failure(.notReached(reason: "Connection refused")), count: 30) + [.success(Self.reborn)]
            }
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(count(.hello) == 32)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// A daemon that took the connection and did not answer is not gone: the
    /// system starts nothing in its place, and the next session waits no hold for
    /// it before it has the system start it again.
    @Test func daemonThatDidNotAnswerAStartIsNotWaitedForThroughAHold() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]

        try await made.starter.start(socket: "/t/a")

        // It would answer in time for a session that waited through a hold.
        daemon.hellos = Array(repeating: .failure(.noAnswer), count: 30) + [.success(Self.same)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.kickstart])
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
    }

    /// A daemon that was found gone long ago, and that nobody looked into then, is
    /// not on its way back any more: with every remedy tried, the next session is
    /// started by the app after one question, and nobody waits for the daemon.
    @Test func daemonFoundGoneLongAgoIsNotWaitedForAgain() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart, .unregister, .register])

        made.readiness.daemonWentMissing(isGone: true)

        // Long against the time the daemon has to answer.
        try await Task.sleep(for: .milliseconds(500))

        let hellosBefore = count(.hello)

        try await made.starter.start(socket: "/t/b")

        #expect(count(.hello) == hellosBefore + 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
    }

    /// Every remedy was tried earlier in the life of the app, and the daemon came
    /// back since: when it is found gone again, it is waited for all the same, and
    /// starts the session.
    @Test func daemonThatDiedAfterEveryRemedyWasTriedIsWaitedForAllTheSame() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        agent.status = .enabled

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(ourselves.started == ["/t/a"])

        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        daemon.whileStarting = { [daemon] socket in
            if socket == "/t/c", daemon.calls.filter({ $0 == .start(socket: "/t/c") }).count == 1 {
                daemon.hellos = Array(repeating: .failure(.notReached(reason: "Connection refused")), count: 30) + [.success(Self.reborn)]
            }
        }

        try await made.starter.start(socket: "/t/c")

        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(starts == [.start(socket: "/t/b"), .start(socket: "/t/c"), .start(socket: "/t/c")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer), .daemon, .unknown, .daemon])
    }

    /// A daemon that stays gone through its wait and every remedy leaves the
    /// session to the app after all.
    @Test func daemonThatDiedAndStaysGoneLeavesTheSessionToTheApp() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        daemon.whileStarting = { [daemon] _ in
            daemon.hellos = []
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .app(.noAnswer)])
    }

    /// The session's program ran and could not listen: it would fail the same way
    /// for the app, so the tab is told.
    @Test func sessionTheDaemonCouldNotStartIsNotStartedAnotherWay() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: SessionExitStatus.noAnswer, message: "the session did not listen in time"))]

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.noAnswer, message: "the session did not listen in time")) {
            try await made.starter.start(socket: "/t/a")
        }

        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A daemon that did not answer in time may have started the session all the
    /// same: the app's own start then finds one listening, which is the one.
    @Test func sessionThatListensAfterAllIsTheOneThatWasAskedFor() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        try await made.starter.start(socket: "/t/a")

        #expect(ourselves.started == ["/t/a"])
    }

    @Test func sessionTheAppCannotStartItselfIsToldAsItFailed() async throws {
        let made = make()

        agent.status = .requiresApproval
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")) {
            try await made.starter.start(socket: "/t/a")
        }
    }

    // MARK: Many at once

    /// Starts that are held back, each until the test lets its socket go.
    @MainActor
    private final class Held {
        private(set) var inFlight = 0
        private(set) var most = 0
        private(set) var entered: [String] = []
        private var waiting: [String: CheckedContinuation<Void, Never>] = [:]

        func hold(_ socket: String) async {
            inFlight += 1
            most = max(most, inFlight)
            entered.append(socket)

            await withCheckedContinuation { waiting[socket] = $0 }

            inFlight -= 1
        }

        func letGo(_ socket: String) {
            waiting.removeValue(forKey: socket)?.resume()
        }

        func letAllGo() {
            for socket in Array(waiting.keys) {
                letGo(socket)
            }
        }
    }

    @Test func neverMoreThanFourSessionsAreAskedOfTheDaemonAtOnce() async throws {
        let made = make()
        let held = Held()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.whileStarting = held.hold

        let starts = (1...10).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        // Nothing more is asked while four are on their way.
        try await Task.sleep(for: .milliseconds(100))

        #expect(held.inFlight == 4)
        #expect(count(.hello) == 1)

        // Each that is let go makes room for the next.
        while held.entered.count < 10 || held.inFlight > 0 {
            held.letAllGo()

            try await Task.sleep(for: .milliseconds(5))
        }

        for start in starts {
            try await start.value
        }

        #expect(held.most == 4)
        #expect(held.entered.count == 10)
        #expect(ourselves.started.isEmpty)
    }

    /// The daemon goes under a start while others wait for their turn: those do
    /// not ask a daemon that is known to be gone, each to find that out for
    /// itself. All of them wait for the one look into it, and when the daemon is
    /// back, it starts every one of them.
    @Test func startsThatWaitedForTheirTurnDoNotAskADaemonThatWentMeanwhile() async throws {
        let made = make()
        let held = Held()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "the daemon is gone"))]
        daemon.whileStarting = held.hold

        let starts = (1...6).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        let lost = try #require(held.entered.first)

        #expect(self.starts.count == 4)

        // The first one's daemon is gone. It is looked into once, for all three
        // that have no session yet, and then asked again as places come free:
        // three are still held, so one more is asked for now.
        held.letGo(lost)

        await waitUntil(timeout: .seconds(60)) { held.entered.count == 5 }

        #expect(count(.hello) == 2)
        #expect(held.inFlight == 4)
        #expect(ourselves.started.isEmpty)

        while held.entered.count < 7 || held.inFlight > 0 {
            held.letAllGo()

            try await Task.sleep(for: .milliseconds(5))
        }

        for start in starts {
            try await start.value
        }

        #expect(self.starts.count == 7)
        #expect(self.starts.filter { $0 == .start(socket: lost) }.count == 2)
        #expect(count(.hello) == 2)
        #expect(ourselves.started.isEmpty)
        #expect(held.most == 4)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// And when the daemon stays gone, they are started by the app, after the one
    /// look into it.
    @Test func startsThatWaitedForADaemonThatStaysGoneAreStartedByTheApp() async throws {
        let made = make(settle: Self.short)
        let held = Held()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "the daemon is gone"))]
        daemon.whileStarting = held.hold

        let starts = (1...6).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        let lost = try #require(held.entered.first)

        daemon.hellos = []
        held.letGo(lost)

        await waitUntil(timeout: .seconds(60)) { ourselves.started.count == 3 }

        #expect(self.starts.count == 4)
        #expect(agent.calls == [.kickstart, .unregister, .register])
        #expect(Set(ourselves.started).count == 3)
        #expect(ourselves.started.contains(lost))

        held.letAllGo()

        for start in starts {
            try await start.value
        }

        #expect(self.starts.count == 4)
        #expect(ourselves.started.count == 3)
    }

    // MARK: Looking, without a session

    /// At launch the app only looks: an agent that was never registered is not
    /// registered by looking, and nobody is asked anything.
    @Test func lookingNeverRegistersTheAgent() async throws {
        let made = make()

        made.readiness.check()

        // Nothing is to happen, so there is nothing to wait for.
        try await Task.sleep(for: .milliseconds(100))

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(said.standings.isEmpty)
        #expect(made.readiness.standing == .unknown)
    }

    /// Looking has the system start nothing: a daemon that does not answer is
    /// waited for and then left to the first session that is asked for.
    @Test func lookingAtADaemonThatDoesNotAnswerStartsNothingAndLeavesItToASession() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { count(.hello) >= 2 }

        // Nothing more is to happen: long against the wait for the daemon.
        try await Task.sleep(for: .milliseconds(300))

        #expect(agent.calls.isEmpty)
        #expect(count(.restart) == 0)
        #expect(said.standings.isEmpty)

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(said.standings == [.daemon])
    }

    /// Who asked each `hello` of a look and a session behind it.
    @MainActor
    private final class Greetings {
        /// For each question, whether a session's finding out asked it, or a look's.
        var bySession: [Bool] = []

        var isLookReleased = false
        var hasSessionBegun = false
    }

    /// A look at a daemon that does not answer, held at its first question until a
    /// session was asked for and waits behind it, and the session: the agent is
    /// enabled, and a daemon of this build answers once the system started it.
    private func sessionDuringALook(_ made: Made) async throws -> Greetings {
        let greetings = Greetings()

        agent.status = .enabled

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        daemon.whileGreeting = { [daemon] in
            greetings.bySession.append(made.readiness.passUnderWay?.isForASession == true)

            if daemon.calls.count == 1 {
                await waitUntil(timeout: .seconds(60)) { greetings.isLookReleased }
            }
        }

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { count(.hello) == 1 }

        // Until its first wait, a start runs without a pause: once it began, it
        // waits behind the look.
        let session = Task {
            greetings.hasSessionBegun = true

            try await made.starter.start(socket: "/t/a")
        }

        await waitUntil(timeout: .seconds(60)) { greetings.hasSessionBegun }

        greetings.isLookReleased = true

        try await session.value

        return greetings
    }

    /// A session that is asked for while a look is under way waits for the look,
    /// and then does what the look could not: it has the system start the daemon,
    /// which then starts the session.
    @Test func sessionThatIsAskedForDuringALookWaitsForItAndThenActs() async throws {
        let made = make(settle: Self.short)
        let greetings = try await sessionDuringALook(made)

        // Every question of the look came before the session's first.
        let firstOfTheSession = try #require(greetings.bySession.firstIndex(of: true))

        #expect(firstOfTheSession > 0)
        #expect(!greetings.bySession[firstOfTheSession...].contains(false))
        #expect(agent.calls == [.kickstart])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// When the look before it gave the daemon its time to answer, the session
    /// does not give it that time again: one question, the remedy, and one
    /// question that finds the daemon.
    @Test func sessionBehindALookThatWaitedDoesNotWaitASecondTime() async throws {
        let made = make(settle: Self.short)
        let greetings = try await sessionDuringALook(made)

        #expect(greetings.bySession.filter { !$0 }.count > 1)
        #expect(greetings.bySession.filter { $0 }.count == 2)
        #expect(agent.calls == [.kickstart])
    }

    /// Looking may ask a daemon to start again, and registers nothing: another
    /// copy's daemon is replaced by this copy's when a session is asked for.
    @Test func lookingAtAnotherCopysDaemonRegistersNothingAndLeavesItToASession() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { count(.restart) == 1 }

        try await Task.sleep(for: .milliseconds(300))

        #expect(agent.calls.isEmpty)
        #expect(count(.restart) == 1)
        #expect(said.standings.isEmpty)

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(said.standings == [.daemon])
    }

    /// An agent that is registered is asked at launch, so that an update of the
    /// app replaces the old daemon before the first new tab.
    @Test func lookingAtAnEnabledAgentReplacesADaemonOfAnotherBuild() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.older), .success(Self.same)]

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings == [.daemon] }

        #expect(said.standings == [.daemon])
        #expect(daemon.calls == [.hello, .restart, .hello])
        #expect(agent.calls.isEmpty)

        // What was found out is kept: looking again asks nobody.
        made.readiness.check()

        try await Task.sleep(for: .milliseconds(50))

        #expect(daemon.calls == [.hello, .restart, .hello])
    }

    /// The person turns Hangar's background activity off while the app runs: the
    /// next look says so, and the next session is started by the app.
    @Test func lookingAfterBackgroundActivityWasTurnedOffSaysSo() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        agent.status = .requiresApproval
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count == 2 }

        #expect(said.standings == [.daemon, .app(.needsApproval)])

        try await made.starter.start(socket: "/t/b")

        #expect(ourselves.started == ["/t/b"])
        #expect(agent.calls.isEmpty)
    }

    @Test func settingsAreOpenedWhereTheAgentIsTurnedOnAndOff() {
        let made = make()

        made.readiness.openSettings()

        #expect(agent.calls == [.openLoginItemsSettings])
    }
}
