//
//  DaemonReadinessKeeperTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// When this agent's daemon does not answer and another copy's keeps the catalog, as
/// the agent's socket says: one after this agent in `AgentOrder` is used, and the
/// catalog is reached through it; one before it is not, and this agent's daemon is
/// installed to take the catalog; this agent's own daemon is used again once it
/// answers.
@MainActor
struct DaemonReadinessKeeperTests: DaemonReadinessTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let said = DaemonStandingsSaid()

    private static let otherBuild = "1111111111111111111111111111111111111111"

    /// Another copy's keeper, of this build number, installed then.
    private static func keeper(_ number: Int, installed: Int) -> FakeAgent {
        FakeAgent([.success(DaemonHello(build: otherBuild, pid: 300, agent: number, installed: installed))])
    }

    @Test func keeperOfAHigherNumberIsUsedAndNothingIsInstalled() async {
        let made = make(settle: Self.short, agent: Self.keeper(2, installed: 1))

        #expect(await made.askForTheCatalog())
        #expect(jobs.calls.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func keeperOfALowerNumberIsNotUsedAndThisAgentsDaemonIsInstalled() async {
        let made = make(settle: Self.short, agent: Self.keeper(0, installed: 1))

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        #expect(await made.askForTheCatalog())
        #expect(jobs.calls == [.install(Self.label)])
        #expect(said.standings == [.daemon])
    }

    /// Once this agent's daemon answers, it is the one in use, also with a higher
    /// keeper beside it.
    @Test func ownDaemonIsUsedAgainOnceItAnswers() async {
        let made = make(settle: Self.short, agent: Self.keeper(2, installed: 1))

        #expect(await made.askForTheCatalog())

        daemon.hellos = [.success(Self.same)]
        made.readiness.say(.unknown)

        #expect(await made.askForTheCatalog())
        #expect(daemon.calls.last == .hello)
        #expect(jobs.calls.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }
}
