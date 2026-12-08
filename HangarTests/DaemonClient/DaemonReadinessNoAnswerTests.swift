//
//  DaemonReadinessNoAnswerTests.swift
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
struct DaemonReadinessNoAnswerTests: DaemonReadinessTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let said = DaemonStandingsSaid()

    /// A daemon that is only just starting, at login or after a crash, is waited
    /// for: having the system start it again would end it, and hold it back.
    @Test func daemonThatIsOnlyJustStartingIsWaitedForAndNotStartedAgain() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.noAnswer), .success(Self.same)]

        await made.askForTheCatalog()

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls == [.hello, .hello, .hello])
        #expect(made.readiness.isReady)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatDoesNotAnswerInItsTimeIsStartedAgainByTheSystemAndThenUsed() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        await made.askForTheCatalog()

        #expect(jobs.calls == [.kickstart(Self.label)])
        #expect(count(.hello) >= 3)
        #expect(made.readiness.isReady)
        #expect(said.standings == [.daemon])
    }

    /// Started again and still silent: its copy may be broken. Its launch agent is
    /// booted out and installed anew, once, and then the daemon is done without,
    /// with no more waiting for it.
    @Test func daemonThatNeverAnswersIsStartedAgainOnceInstalledAnewOnceAndThenDoneWithout() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        await made.askForTheCatalog()

        let asked = count(.hello)

        await made.askForTheCatalog()

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(count(.hello) == asked + 1)
        #expect(!made.readiness.isReady)
        #expect(said.standings == [.unusable(.noAnswer)])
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

        await made.askForTheCatalog()

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(made.readiness.isReady)
        #expect(said.standings == [.daemon])
    }

    /// That the daemon is not there is never kept: one that comes back is found by
    /// the next session.
    @Test func daemonThatComesBackIsFoundByTheNextSession() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        await made.askForTheCatalog()

        daemon.hellos = [.success(Self.same)]

        await made.askForTheCatalog()

        #expect(daemon.calls.last == .hello)
        #expect(made.readiness.isReady)
        #expect(said.standings == [.unusable(.noAnswer), .daemon])
    }
}
