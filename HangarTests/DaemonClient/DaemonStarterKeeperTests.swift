//
//  DaemonStarterKeeperTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Another copy's daemon keeps the catalog, and this agent's leaves it to it: the app
/// has its sessions started by that one, on that one's own socket, when it is as new
/// as this agent or newer, and never by an older one, which this agent's daemon
/// takes the catalog from.
@MainActor
struct DaemonStarterKeeperTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs(loaded: [Self.label])
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    private static let keeper = ProgramBuild(text: String(repeating: "e", count: 40))

    @Test func newerCopyThatKeepsTheCatalogStartsTheSessionsOnItsOwnSocket() async throws {
        let keeping = FakeSessionDaemon()
        var asked: [String] = []
        let made = make(agentNumber: 3) { socket in
            asked.append(socket)

            return keeping
        }

        daemon.agentHellos = [.success(DaemonHello(build: Self.keeper.text, agent: 3))]

        try await made.starter.start(socket: "/t/a")

        #expect(asked == [DaemonSocket.path(of: .tests, agent: Self.keeper, in: "/t/")])
        #expect(keeping.calls == [.start(socket: "/t/a")])
        #expect(starts.isEmpty)
        #expect(jobs.calls.isEmpty)
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// An older copy's daemon is not used: this agent's takes the catalog from it,
    /// and is waited for.
    @Test func olderCopyThatKeepsTheCatalogIsNotUsed() async throws {
        let keeping = FakeSessionDaemon()
        let made = make(settle: Self.short, agentNumber: 3) { _ in keeping }

        daemon.agentHellos = [.success(DaemonHello(build: Self.keeper.text, agent: 2))]

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(keeping.calls.isEmpty)
        #expect(daemon.agentHellosAsked > 0)
    }
}
