//
//  DaemonStarterLookingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Looking at the daemon without a session, at launch and when the window comes to the
/// front: what it may do, and what a session behind it does.
@MainActor
struct DaemonStarterLookingTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// The window looks when it appears: an agent whose launch agent is not loaded
    /// is installed then, so that a new version's agent runs before a tab asks.
    @Test func firstLookInstallsTheAgent() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings == [.daemon] }

        #expect(jobs.calls == [.install(Self.label)])
        #expect(said.standings == [.daemon])
    }

    /// A later look installs nothing: a launch agent that went is installed again
    /// by the next session.
    @Test func laterLookInstallsNothing() async throws {
        let made = make(settle: Self.short)

        jobs.installLoads = false

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { !said.standings.isEmpty }

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings.count >= 2 }

        // Nothing more is to happen: long against a question to the fake.
        try await Task.sleep(for: .milliseconds(100))

        #expect(jobs.calls == [.install(Self.label)])
        #expect(said.standings == [.app(.failed(reason: "the launch agent stays unloaded")), .unknown])
    }

    /// Looking has the system start nothing: a daemon that does not answer is
    /// waited for and then left to the first session that is asked for.
    @Test func lookingAtADaemonThatDoesNotAnswerStartsNothingAndLeavesItToASession() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]
        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { count(.hello) >= 2 }

        // Nothing more is to happen: long against the wait for the daemon.
        try await Task.sleep(for: .milliseconds(300))

        #expect(jobs.calls.isEmpty)
        #expect(said.standings.isEmpty)

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label)])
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

        jobs.loaded = [Self.label]

        jobs.whenStarted = { [daemon] _ in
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
        #expect(jobs.calls == [.kickstart(Self.label)])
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
        #expect(jobs.calls == [.kickstart(Self.label)])
    }

    /// A daemon that answers is found by a look, and what was found out is kept:
    /// looking again asks nobody.
    @Test func lookingFindsTheDaemonAndKeepsIt() async throws {
        let made = make()

        daemon.hellos = [.success(Self.same)]

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { said.standings == [.daemon] }

        #expect(said.standings == [.daemon])
        #expect(daemon.calls == [.hello])
        #expect(jobs.calls.isEmpty)

        made.readiness.check()

        // Nothing is to happen: long against a question to the fake.
        try await Task.sleep(for: .milliseconds(50))

        #expect(daemon.calls == [.hello])
    }

    /// Something else on the daemon's socket is said as such, by a look too, and
    /// the app starts the sessions itself.
    @Test func lookingAtAnotherBuildOnTheSocketSaysSo() async throws {
        let made = make()

        daemon.hellos = [.success(Self.other)]

        made.readiness.check()

        await waitUntil(timeout: .seconds(60)) { !said.standings.isEmpty }

        #expect(said.standings == [.app(.otherBuild)])

        try await made.starter.start(socket: "/t/a")

        #expect(ourselves.started == ["/t/a"])
        #expect(jobs.calls.isEmpty)
    }
}
