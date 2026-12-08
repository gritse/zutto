//
//  DaemonCleanupNoDaemonTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// Older copies whose daemon does not answer, at a launch, on fake copies and launch
/// agents: one that ends again and again, one that something runs from, one retired
/// by a newer copy that keeps the catalog, and the copy that keeps it.
@MainActor
struct DaemonCleanupNoDaemonTests {
    private static let current = ProgramBuild(text: String(repeating: "c", count: 40))
    private static let old = ProgramBuild(text: String(repeating: "a", count: 40))

    /// What every clean-up does before it looks at the copies.
    private static let before: [FakeDaemonJobs.Call] = [.bootOutRetiredDaemon, .removeUnfinishedCopies]

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    /// A launch agent with no daemon and nothing running from its copy, as one
    /// whose daemon ends again and again, is booted out and its copy removed.
    @Test func loadedCopyWithNoDaemonAndNothingRunningGoes() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]

        await DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(daemon.calls == [.sessions, .sessions])
        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label), .remove(Self.place(Self.old).label)])
        #expect(jobs.places.isEmpty)
    }

    /// A launch agent with no daemon whose copy something runs from stays: its
    /// launch agent too.
    @Test func loadedCopyWithNoDaemonThatSomethingRunsFromIsKept() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.running = [Self.place(Self.old).folder]

        await DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before)
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A copy that was retired, whose daemon left the catalog to a newer copy's and
    /// exited, has its launch agent booted out at once, and keeps its files while
    /// one of its sessions runs from them; once none does, it is removed.
    @Test func retiredCopyIsBootedOutAtOnceAndRemovedOnceNothingRunsFromIt() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let agent = FakeAgent([.success(DaemonHello(build: Self.current.text, agent: 2, installed: 5))])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.running = [Self.place(Self.old).folder]
        jobs.orders = [Self.place(Self.old).label: AgentOrder(number: 1, installed: 9)]

        await DaemonCleanup(jobs: jobs, agent: agent, current: Self.current, grace: .seconds(3600)) { _ in daemon }.run()

        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.old)])

        jobs.running = []

        await DaemonCleanup(jobs: jobs, agent: agent, current: Self.current, grace: .seconds(3600)) { _ in daemon }.run()

        #expect(jobs.places.isEmpty)
    }

    /// The copy that keeps the catalog is never cleaned, also when its daemon says
    /// it holds none of its own program's sessions: it adopted another copy's.
    @Test func copyThatKeepsTheCatalogIsKeptWhateverItHolds() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let agent = FakeAgent([.success(DaemonHello(build: Self.old.text, agent: 2))])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        daemon.sessionsResult = .success(0)

        await DaemonCleanup(jobs: jobs, agent: agent, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before)
        #expect(jobs.places == [Self.place(Self.old)])
    }
}
