//
//  DaemonCleanupLinkTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The stable link at launch, on fake copies: it is pointed at the copy that keeps
/// the catalog; with no agent to say which, at this app's copy only when it leads
/// nowhere; and the copy it leads to is kept. And the login job at launch: with
/// sessions switched on, the keeper's is put back when it is missing.
@MainActor
struct DaemonCleanupLinkTests {
    private static let current = ProgramBuild(text: String(repeating: "c", count: 40))
    private static let old = ProgramBuild(text: String(repeating: "a", count: 40))
    private static let newer = ProgramBuild(text: String(repeating: "b", count: 40))

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    private func cleanUp(_ jobs: FakeDaemonJobs, keeper: ProgramBuild?, daemon: FakeSessionDaemon? = nil, keepsLoginJob: Bool = true) async {
        let daemon = daemon ?? FakeSessionDaemon()
        let agent = FakeAgent(keeper.map { [.success(DaemonHello(build: $0.text, agent: 2, installed: 5))] } ?? [])

        await DaemonCleanup(jobs: jobs, agent: agent, current: Self.current, grace: .zero) { _ in daemon }.run(keepsLoginJob: keepsLoginJob)
    }

    /// Of an older Zutto launched after a newer one, whose copy keeps the catalog:
    /// the link goes to the keeper, never to the older Zutto's own copy.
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

    // MARK: The login job

    /// Sessions were off for a while, and the app took the login jobs away without
    /// ending the agent. Switched on again, that agent keeps the catalog and puts
    /// nothing there again: the app puts its login job back, and no other's.
    @Test func loginJobOfTheKeeperIsPutBackWhenItIsMissing() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]

        await cleanUp(jobs, keeper: Self.current)

        #expect(jobs.loginJobsPut == [Self.place(Self.current).label])
        #expect(jobs.loginJobs == [Self.place(Self.current).label])
        #expect(!jobs.calls.contains(.removeLoginJobs))
    }

    /// The keeper is whoever the agent's socket says, also a copy of an older
    /// release that this app found running and left the catalog to.
    @Test func loginJobIsTheKeepersAndNotThisAppsCopys() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current), Self.place(Self.newer)]

        await cleanUp(jobs, keeper: Self.newer)

        #expect(jobs.loginJobsPut == [Self.place(Self.newer).label])
    }

    /// With sessions switched off the login jobs are taken away, and none is put
    /// back, whoever keeps the catalog.
    @Test func loginJobIsNotPutBackWithSessionsSwitchedOff() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]
        jobs.loginJobs = [Self.place(Self.current).label]

        await cleanUp(jobs, keeper: Self.current, keepsLoginJob: false)

        #expect(jobs.loginJobsPut.isEmpty)
        #expect(jobs.loginJobs.isEmpty)
        #expect(jobs.calls.contains(.removeLoginJobs))
    }

    /// One that is there is left as it is: nothing is written, also for one the
    /// person switched off in the system's Login Items, whose file stays.
    @Test func loginJobThatIsThereIsLeftAsItIs() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]
        jobs.loginJobs = [Self.place(Self.current).label]

        await cleanUp(jobs, keeper: Self.current)

        #expect(jobs.loginJobsPut.isEmpty)
        #expect(jobs.loginJobs == [Self.place(Self.current).label])
    }

    /// A keeper that is no copy of this build, as another build kind's agent, is not
    /// this app's to start at login.
    @Test func loginJobOfAKeeperThatIsNoCopyIsNotPut() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]

        await cleanUp(jobs, keeper: Self.newer)

        #expect(jobs.loginJobsPut.isEmpty)
        #expect(jobs.loginJobs.isEmpty)
    }

    /// Nobody answers on the agent's socket: no copy is known to keep the catalog,
    /// and the agent that starts next puts its own there.
    @Test func loginJobIsNotPutWhenNoAgentAnswers() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]

        await cleanUp(jobs, keeper: nil)

        #expect(jobs.loginJobsPut.isEmpty)
    }

    /// This app's own copy comes after the keeper that answered, and is about to
    /// take the catalog over, as after an update: it puts its own there then, and
    /// the older keeper's is not put beside it.
    @Test func loginJobOfAKeeperAboutToBeTakenOverIsNotPut() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]
        jobs.orders = [Self.place(Self.current).label: AgentOrder(number: 3, installed: 9)]

        await cleanUp(jobs, keeper: Self.old)

        #expect(jobs.loginJobsPut.isEmpty)

        // An older Zutto's copy, launched beside a newer keeper, changes nothing in that.
        jobs.orders = [Self.place(Self.current).label: AgentOrder(number: 1, installed: 1)]

        await cleanUp(jobs, keeper: Self.old)

        #expect(jobs.loginJobsPut == [Self.place(Self.old).label])
    }

    /// A login job that cannot be put there is said in the log, and the clean-up
    /// goes on.
    @Test func loginJobThatCannotBePutLeavesTheCleanUpToGoOn() async {
        let jobs = FakeDaemonJobs()

        jobs.places = [Self.place(Self.current)]
        jobs.loginJobError = .loginJob(reason: "the folder cannot be written")

        await cleanUp(jobs, keeper: Self.current)

        #expect(jobs.loginJobsPut.isEmpty)
        #expect(jobs.calls == [.bootOutRetiredDaemon, .removeUnfinishedCopies])
    }
}
