//
//  DaemonStarterKeeperTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Until step 8 of 0.6: another copy's daemon keeps the catalog, and this agent's
/// leaves it to it. The app has its sessions started by that one, on that one's own
/// socket, when it comes after this agent in `AgentOrder`, and never by one that
/// comes before, which this agent's daemon takes the catalog from; and by its own
/// daemon again once that one answers. A daemon that hands the catalog over is
/// followed by the next one, and never by the app starting the session itself. This
/// agent's number is 2.
@MainActor
struct DaemonStarterKeeperTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs(loaded: [Self.label])
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    private static let keeper = ProgramBuild(text: String(repeating: "e", count: 40))

    private static func keeperSays(_ number: Int) -> FakeAgent {
        FakeAgent([.success(DaemonHello(build: keeper.text, agent: number, installed: 1))])
    }

    @Test func keeperOfAHigherNumberStartsTheSessionsOnItsOwnSocket() async throws {
        let keeping = FakeSessionDaemon()
        var asked: [String] = []
        let made = make(agent: Self.keeperSays(3), agentNumber: 2) { socket in
            asked.append(socket)

            return keeping
        }

        try await made.starter.start(socket: "/t/a")

        #expect(asked == [DaemonSocket.path(of: .tests, agent: Self.keeper, in: "/t/")])
        #expect(keeping.calls == [.start(socket: "/t/a")])
        #expect(starts.isEmpty)
        #expect(jobs.calls.isEmpty)
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A keeper of a lower number is not used: this agent's daemon is waited for
    /// and started again, and takes the session.
    @Test func keeperOfALowerNumberIsNotUsed() async throws {
        let keeping = FakeSessionDaemon()
        let agent = Self.keeperSays(1)
        let made = make(settle: Self.short, agent: agent, agentNumber: 2) { _ in keeping }

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(keeping.calls.isEmpty)
        #expect(starts == [.start(socket: "/t/a")])
        #expect(jobs.calls == [.kickstart(Self.label)])
        #expect(agent.asked >= 2)
        #expect(ourselves.started.isEmpty)
    }

    /// The keeper went, and this agent's daemon answers again: it starts the next
    /// session.
    @Test func ownDaemonIsUsedAgainOnceItAnswers() async throws {
        let keeping = FakeSessionDaemon()
        let made = make(agent: Self.keeperSays(3), agentNumber: 2) { _ in keeping }

        try await made.starter.start(socket: "/t/a")

        keeping.startResults = [.failure(.notReached(reason: "gone"))]
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        #expect(keeping.calls == [.start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(starts == [.start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
    }

    /// A daemon that hands the catalog over is asked again once the next one
    /// answers, and the app does not start the session itself.
    @Test func daemonThatHandsOverIsFollowedByTheNextOne() async throws {
        let made = make()

        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: CatalogReply.handingOverStatus, message: "")), .success(77)]

        try await made.starter.start(socket: "/t/a")

        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
    }

    @Test func daemonThatKeepsHandingOverFailsTheSessionWithoutStartingItInTheApp() async throws {
        let made = make()
        let handingOver = DaemonAskError.refused(status: CatalogReply.handingOverStatus, message: "")

        daemon.hellos = [.success(Self.same)]
        daemon.startResults = Array(repeating: .failure(handingOver), count: DaemonSessionStarter.handoverLooks + 1)

        await #expect(throws: SessionLaunchError.self) {
            try await made.starter.start(socket: "/t/a")
        }

        #expect(starts.count == DaemonSessionStarter.handoverLooks + 1)
        #expect(ourselves.started.isEmpty)
    }
}
