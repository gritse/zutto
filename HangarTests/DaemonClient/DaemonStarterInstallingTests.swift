//
//  DaemonStarterInstallingTests.swift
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
struct DaemonStarterInstallingTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    @Test func firstSessionInstallsTheAgentOnceAndEveryOneIsAskedOfTheDaemon() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(jobs.calls == [.install(Self.label)])
        #expect(daemon.calls == [.hello, .hello, .start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// The daemon needs a moment after its launch agent was loaded: it is asked
    /// until it answers.
    @Test func daemonIsWaitedForAfterTheAgentWasInstalled() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.failure(.notReached(reason: "not yet")), .failure(.notReached(reason: "not yet")), .success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.install(Self.label)])
        #expect(daemon.calls == [.hello, .hello, .hello, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
    }

    @Test func startsThatComeWhileTheDaemonIsFoundOutWaitForThatAndInstallOnce() async throws {
        let made = make()

        jobs.whenStarted = { [daemon] _ in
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

        #expect(jobs.calls == [.install(Self.label)])
        #expect(Set(self.starts) == [.start(socket: "/t/a"), .start(socket: "/t/b"), .start(socket: "/t/c")])
        #expect(ourselves.started.isEmpty)
    }

    /// A daemon whose launch agent the system has already is used as it is.
    @Test func daemonOfALoadedAgentIsUsedWithoutInstallingAnything() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
    }

    /// Copying or bootstrapping failed: the app starts the session, says why, and
    /// the next session tries again.
    @Test func agentThatCannotBeInstalledLeavesTheSessionToTheAppAndIsTriedAgainNextTime() async throws {
        let made = make()
        let failure = DaemonJobError.launchctl(reason: "launchctl bootstrap ended with status 5: Input/output error")

        jobs.installError = failure

        try await made.starter.start(socket: "/t/a")

        jobs.installError = nil

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/b")

        #expect(jobs.calls == [.install(Self.label), .install(Self.label)])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: failure.message)), .daemon])
    }

    /// The system takes the launch agent and does not keep it: it is installed
    /// once for a session, not over and over.
    @Test func agentThatStaysUnloadedIsInstalledOnceForASession() async throws {
        let made = make()

        jobs.installLoads = false

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.install(Self.label)])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "the launch agent stays unloaded"))])
    }

    /// An app whose agent's build cannot be read has no copy to make: it starts
    /// every session itself, and touches nothing.
    @Test func appThatCannotReadItsAgentsBuildStartsTheSessionsItself() async throws {
        let made = make(knowsTheAgent: false)

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls.isEmpty)
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.failed(reason: "the build of Hangar Agent in the app cannot be read"))])
    }
}
