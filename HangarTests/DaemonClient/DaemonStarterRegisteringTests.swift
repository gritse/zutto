//
//  DaemonStarterRegisteringTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// When the launch agent is registered for a session, what the system refuses, and how
/// long a refusal is kept.
@MainActor
struct DaemonStarterRegisteringTests: DaemonStarterTesting {
    let agent = FakeLaunchAgent()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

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
}
