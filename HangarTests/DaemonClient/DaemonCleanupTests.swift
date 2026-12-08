//
//  DaemonCleanupTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// What becomes of older copies of Hangar Agent at a launch: as a table, and carried
/// out on fake copies and launch agents with fake daemons.
@MainActor
struct DaemonCleanupTests {
    private static let current = ProgramBuild(text: String(repeating: "c", count: 40))
    private static let old = ProgramBuild(text: String(repeating: "a", count: 40))
    private static let older = ProgramBuild(text: String(repeating: "b", count: 40))

    /// What every clean-up does before it looks at the copies.
    private static let before: [FakeDaemonJobs.Call] = [.bootOutRetiredDaemon, .removeUnfinishedCopies]

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    // MARK: The table

    @Test(arguments: [
        (DaemonCleanup.Holding.sessions(2), true, false, DaemonCleanup.Verdict.keep),
        (.sessions(1), false, false, .keep),
        (.sessions(1), true, true, .keep),
        (.sessions(0), true, false, .bootOutAndRemove),
        (.sessions(0), false, false, .bootOutAndRemove),
        // A daemon that cannot say counts as busy.
        (.unknown, true, false, .keep),
        (.unknown, false, true, .keep),
        // No daemon: one whose launch agent is loaded goes if nothing runs from it
        // after a while.
        (.noDaemon, true, false, .bootOutAndRemoveUnlessItRuns),
        (.noDaemon, false, false, .remove),
        // Retired: another copy keeps the catalog. Its launch agent goes at once,
        // its files once nothing runs from them.
        (.noDaemon, true, true, .bootOutAndRemove),
        (.noDaemon, false, true, .remove),
    ])
    func oldCopyIsKeptWhileItHoldsSessionsOrCannotSay(holding: DaemonCleanup.Holding, isLoaded: Bool, isRetired: Bool, verdict: DaemonCleanup.Verdict) {
        #expect(DaemonCleanup.verdict(holding, isLoaded: isLoaded, isRetired: isRetired) == verdict)
    }

    @Test func whatTheDaemonAnswersIsWhatItHolds() {
        #expect(DaemonCleanup.holding(.success(3)) == .sessions(3))
        #expect(DaemonCleanup.holding(.failure(.notReached(reason: "no socket"))) == .noDaemon)
        // A daemon of an older version does not know the question.
        #expect(DaemonCleanup.holding(.failure(.refused(status: SessionExitStatus.usage, message: ""))) == .unknown)
        #expect(DaemonCleanup.holding(.failure(.noAnswer)) == .unknown)
        #expect(DaemonCleanup.holding(.failure(.unreadable)) == .unknown)
    }

    // MARK: A launch

    /// Every copy but this app's agent's is looked at: one without sessions is
    /// booted out and removed, one with sessions stays, and this app's is never
    /// asked.
    @Test func launchTakesAwayOnlyOldCopiesThatHoldNoSession() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label, Self.place(Self.older).label, Self.place(Self.current).label])
        let idle = FakeSessionDaemon()
        let busy = FakeSessionDaemon()
        var asked: [String] = []

        jobs.places = [Self.place(Self.old), Self.place(Self.older), Self.place(Self.current)]
        idle.sessionsResult = .success(0)
        busy.sessionsResult = .success(2)

        let cleanup = DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { socket in
            asked.append(socket)

            return socket == Self.place(Self.old).socket ? idle : busy
        }

        await cleanup.run()

        // The first is asked twice: on the agent's socket beside it, who keeps the
        // catalog, and then its sessions.
        #expect(asked == [Self.place(Self.old).socket, Self.place(Self.old).socket, Self.place(Self.older).socket])
        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label), .remove(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.older), Self.place(Self.current)])
    }

    /// A copy a process still runs from is never removed: its launch agent goes,
    /// and the copy waits for a later launch.
    @Test func copyAProcessRunsFromIsNotRemoved() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.running = [Self.place(Self.old).folder]
        daemon.sessionsResult = .success(0)

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A copy no daemon is there for, whose launch agent the system does not have,
    /// as after a logout, is removed without a bootout.
    @Test func copyWithoutADaemonOrALaunchAgentIsRemoved() async {
        let jobs = FakeDaemonJobs()
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before + [.remove(Self.place(Self.old).label)])
        #expect(jobs.places.isEmpty)
    }

    /// An app that cannot read its own agent's build keeps nothing for itself, and
    /// still takes away what holds no session: every copy is asked, the idle one
    /// goes and the busy one stays.
    @Test func appWithoutItsAgentsBuildStillTakesAwayIdleCopies() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label, Self.place(Self.current).label])
        let idle = FakeSessionDaemon()
        let busy = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]
        idle.sessionsResult = .success(0)
        busy.sessionsResult = .success(1)

        await DaemonCleanup(jobs: jobs, current: nil, grace: .zero) { socket in
            socket == Self.place(Self.old).socket ? idle : busy
        }.run()

        #expect(idle.calls == [.sessions])
        #expect(busy.calls == [.sessions])
        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label), .remove(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.current)])
    }

    /// A copy another app may be installing now is not looked at: two versions of
    /// Hangar that start at once do not take each other's new copy away.
    @Test func copyThatChangedAMomentAgoIsNotLookedAt() async {
        let jobs = FakeDaemonJobs()
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.fresh = [Self.place(Self.old).folder]
        daemon.sessionsResult = .success(0)

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(daemon.calls.isEmpty)
        #expect(jobs.calls == Self.before)
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A copy whose launch agent could not be booted out stays, as it is.
    @Test func copyWhoseLaunchAgentCannotBeBootedOutIsKept() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.bootoutError = .launchctl(reason: "launchctl bootout ended with status 5")
        daemon.sessionsResult = .success(0)

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A launch agent with no daemon and nothing running from its copy, as one
    /// whose daemon ends again and again, is booted out and its copy removed.
    @Test func loadedCopyWithNoDaemonAndNothingRunningGoes() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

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

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .zero) { _ in daemon }.run()

        #expect(jobs.calls == Self.before)
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A copy that was retired, whose daemon left the catalog to another copy's and
    /// exited, has its launch agent booted out at once, and keeps its files while
    /// one of its sessions runs from them; once none does, it is removed.
    @Test func retiredCopyIsBootedOutAtOnceAndRemovedOnceNothingRunsFromIt() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        jobs.running = [Self.place(Self.old).folder]
        daemon.agentHellos = [.success(DaemonHello(build: Self.current.text, agent: 2))]

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .seconds(3600)) { _ in daemon }.run()

        #expect(jobs.calls == Self.before + [.bootout(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.old)])

        jobs.running = []

        await DaemonCleanup(jobs: jobs, current: Self.current, grace: .seconds(3600)) { _ in daemon }.run()

        #expect(jobs.places.isEmpty)
    }
}
