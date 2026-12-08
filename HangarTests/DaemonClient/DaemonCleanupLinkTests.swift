//
//  DaemonCleanupLinkTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// The stable link at launch, on fake copies: it is pointed at the copy that keeps
/// the catalog; with no agent to say which, at this app's copy only when it leads
/// nowhere; and the copy it leads to is kept.
@MainActor
struct DaemonCleanupLinkTests {
    private static let current = ProgramBuild(text: String(repeating: "c", count: 40))
    private static let old = ProgramBuild(text: String(repeating: "a", count: 40))
    private static let newer = ProgramBuild(text: String(repeating: "b", count: 40))

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    private func cleanUp(_ jobs: FakeDaemonJobs, keeper: ProgramBuild?, daemon: FakeSessionDaemon? = nil) async {
        let daemon = daemon ?? FakeSessionDaemon()
        let agent = FakeAgent(keeper.map { [.success(DaemonHello(build: $0.text, agent: 2, installed: 5))] } ?? [])

        await DaemonCleanup(jobs: jobs, agent: agent, current: Self.current, grace: .zero) { _ in daemon }.run()
    }

    /// Of an older Hangar launched after a newer one, whose copy keeps the catalog:
    /// the link goes to the keeper, never to the older Hangar's own copy.
    @Test func linkGoesToTheKeeper() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current), Self.place(Self.newer)]
        jobs.linked = Self.current

        await cleanUp(jobs, keeper: Self.newer)

        #expect(jobs.links == [Self.place(Self.newer).label])
        #expect(jobs.linked == Self.newer)
    }

    @Test func linkThatLeadsToTheKeeperIsLeftAsItIs() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]
        jobs.linked = Self.current

        await cleanUp(jobs, keeper: Self.current)

        #expect(jobs.links.isEmpty)
    }

    @Test func withNoAgentALinkThatLeadsNowhereGoesToThisAppsCopy() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]

        await cleanUp(jobs, keeper: nil)

        #expect(jobs.links == [Self.place(Self.current).label])
    }

    /// With no agent to say which keeps the catalog, the copy the link leads to is
    /// left, and kept, though its daemon holds nothing.
    @Test func withNoAgentTheLinkedCopyStaysAndIsKept() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]
        jobs.linked = Self.old
        daemon.sessionsResult = .success(0)

        await cleanUp(jobs, keeper: nil, daemon: daemon)

        #expect(jobs.links.isEmpty)
        #expect(jobs.calls == [.bootOutRetiredDaemon, .removeUnfinishedCopies])
        #expect(jobs.places.contains(Self.place(Self.old)))
    }

    /// A copy later in the order than the keeper that answered is about to take the
    /// catalog over: the link that leads to it is not pointed back.
    @Test func linkToACopyLaterThanTheKeeperIsLeft() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current), Self.place(Self.newer)]
        jobs.linked = Self.newer
        jobs.orders = [Self.place(Self.newer).label: AgentOrder(number: 3, installed: 9)]

        await cleanUp(jobs, keeper: Self.current)

        #expect(jobs.links.isEmpty)
        #expect(jobs.linked == Self.newer)
    }

    /// The keeper's copy is not among this build's copies: the link is left.
    @Test func keeperThatIsNoCopyLeavesTheLink() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]

        await cleanUp(jobs, keeper: Self.newer)

        #expect(jobs.links.isEmpty)
    }
}
