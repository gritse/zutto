//
//  DaemonStarterNoAnswerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A daemon that does not answer: waited for, then started again by the system, then
/// its launch agent installed anew, each once.
@MainActor
struct DaemonStarterNoAnswerTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// A daemon that is only just starting, at login or after a crash, is waited
    /// for: having the system start it again would end it, and hold it back.
    @Test func daemonThatIsOnlyJustStartingIsWaitedForAndNotStartedAgain() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.noAnswer), .success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls == [.hello, .hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatDoesNotAnswerInItsTimeIsStartedAgainByTheSystemAndThenUsed() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label)])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(count(.hello) >= 3)
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// Started again and still silent: its copy may be broken. Its launch agent is
    /// booted out and installed anew, once, and then the daemon is done without,
    /// with no more waiting for it.
    @Test func daemonThatNeverAnswersIsStartedAgainOnceInstalledAnewOnceAndThenDoneWithout() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        try await made.starter.start(socket: "/t/a")

        let asked = count(.hello)

        try await made.starter.start(socket: "/t/b")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(count(.hello) == asked + 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.noAnswer)])
    }

    @Test func agentThatIsRegisteredAnewBringsBackADaemonTheSystemCouldNotStart() async throws {
        let made = make(settle: Self.short)
        var started = 0

        jobs.loaded = [Self.label]

        jobs.whenStarted = { [daemon] _ in
            started += 1

            // The kickstart starts nothing; installing it anew does.
            if started == 2 {
                daemon.hellos = [.success(Self.same)]
            }
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// That the daemon is not there is never kept: one that comes back is found by
    /// the next session.
    @Test func daemonThatComesBackIsFoundByTheNextSession() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        try await made.starter.start(socket: "/t/a")

        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        #expect(daemon.calls.suffix(2) == [.hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer), .daemon])
    }
}
