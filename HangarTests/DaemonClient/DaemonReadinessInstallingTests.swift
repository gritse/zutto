//
//  DaemonReadinessInstallingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// When the copy of the agent is installed for a session, and what the app does when
/// that fails or there is nothing to install.
@MainActor
struct DaemonReadinessInstallingTests: DaemonReadinessTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let said = DaemonStandingsSaid()

    @Test func firstAskInstallsTheAgentOnceAndALaterOneFindsItReady() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        await made.askForTheCatalog()
        await made.askForTheCatalog()

        #expect(jobs.calls == [.install(Self.label)])
        #expect(daemon.calls == [.hello, .hello])
        #expect(made.readiness.isReady)
        #expect(said.standings == [.daemon])
    }

    /// The daemon needs a moment after its launch agent was loaded: it is asked
    /// until it answers.
    @Test func daemonIsWaitedForAfterTheAgentWasInstalled() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.notReached(reason: "not yet")), .success(Self.same)]
        }

        await made.askForTheCatalog()

        #expect(jobs.calls == [.install(Self.label)])
        #expect(daemon.calls == [.hello, .hello, .hello, .hello])
        #expect(made.readiness.isReady)
    }

    @Test func asksThatComeWhileTheDaemonIsFoundOutWaitForThatAndInstallOnce() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.failure(.noAnswer), .success(Self.same)]
        }

        let asks = (0..<3).map { _ in
            Task {
                await made.askForTheCatalog()
            }
        }

        for ask in asks {
            #expect(await ask.value)
        }

        #expect(jobs.calls == [.install(Self.label)])
    }

    /// A daemon whose launch agent the system has already is used as it is.
    @Test func daemonOfALoadedAgentIsUsedWithoutInstallingAnything() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]

        await made.askForTheCatalog()

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls == [.hello])
    }

    /// Copying or bootstrapping failed: the daemon is done without, why is said, and
    /// the next ask tries again.
    @Test func agentThatCannotBeInstalledIsDoneWithoutAndTriedAgainNextTime() async throws {
        let made = make()
        let failure = DaemonJobError.launchctl(reason: "launchctl bootstrap ended with status 5: Input/output error")

        jobs.installError = failure

        #expect(await !made.askForTheCatalog())

        jobs.installError = nil

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        await made.askForTheCatalog()

        #expect(jobs.calls == [.install(Self.label), .install(Self.label)])
        #expect(made.readiness.isReady)
        #expect(said.standings == [.unusable(.failed(reason: failure.message)), .daemon])
    }

    /// The system takes the launch agent and does not keep it: it is installed
    /// once for an ask, not over and over.
    @Test func agentThatStaysUnloadedIsInstalledOnceForAnAsk() async throws {
        let made = make()

        jobs.installLoads = false

        await made.askForTheCatalog()

        #expect(jobs.calls == [.install(Self.label)])
        #expect(!made.readiness.isReady)
        #expect(said.standings == [.unusable(.failed(reason: "the launch agent stays unloaded"))])
    }

    /// An app whose agent's build cannot be read has no copy to make: it does
    /// without the daemon, and touches nothing.
    @Test func appThatCannotReadItsAgentsBuildDoesWithoutTheDaemon() async throws {
        let made = make(knowsTheAgent: false)

        await made.askForTheCatalog()

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(!made.readiness.isReady)
        #expect(said.standings == [.unusable(.failed(reason: "the build of Hangar Agent in the app cannot be read"))])
    }
}
