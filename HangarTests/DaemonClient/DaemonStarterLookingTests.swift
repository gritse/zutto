//
//  DaemonStarterLookingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Looking at the daemon without a session, at launch and when the window comes to the
/// front: what it may do, and what a session behind it does.
@MainActor
struct DaemonStarterLookingTests: DaemonStarterTesting {
    let agent = FakeLaunchAgent()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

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
