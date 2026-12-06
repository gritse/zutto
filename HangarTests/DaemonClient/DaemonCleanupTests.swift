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

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    // MARK: The table

    @Test(arguments: [
        (DaemonCleanup.Holding.sessions(2), true, DaemonCleanup.Verdict.keep),
        (.sessions(1), false, .keep),
        (.sessions(0), true, .bootOutAndRemove),
        (.sessions(0), false, .bootOutAndRemove),
        // A daemon that cannot say counts as busy.
        (.unknown, true, .keep),
        (.unknown, false, .keep),
        // No daemon: one whose launch agent is loaded may be on its way.
        (.noDaemon, true, .keep),
        (.noDaemon, false, .remove),
    ])
    func oldCopyIsKeptWhileItHoldsSessionsOrCannotSay(holding: DaemonCleanup.Holding, isLoaded: Bool, verdict: DaemonCleanup.Verdict) {
        #expect(DaemonCleanup.verdict(holding, isLoaded: isLoaded) == verdict)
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

        let cleanup = DaemonCleanup(jobs: jobs, current: Self.current) { socket in
            asked.append(socket)

            return socket == Self.place(Self.old).socket ? idle : busy
        }

        await cleanup.run()

        #expect(asked == [Self.place(Self.old).socket, Self.place(Self.older).socket])
        #expect(jobs.calls == [.bootout(Self.place(Self.old).label), .remove(Self.place(Self.old).label)])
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

        await DaemonCleanup(jobs: jobs, current: Self.current) { _ in daemon }.run()

        #expect(jobs.calls == [.bootout(Self.place(Self.old).label)])
        #expect(jobs.places == [Self.place(Self.old)])
    }

    /// A copy no daemon is there for, whose launch agent the system does not have,
    /// as after a logout, is removed without a bootout.
    @Test func copyWithoutADaemonOrALaunchAgentIsRemoved() async {
        let jobs = FakeDaemonJobs()
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]

        await DaemonCleanup(jobs: jobs, current: Self.current) { _ in daemon }.run()

        #expect(jobs.calls == [.remove(Self.place(Self.old).label)])
        #expect(jobs.places.isEmpty)
    }

    /// An app that cannot read its own agent's build keeps nothing for itself, and
    /// still takes away what holds no session.
    @Test func appWithoutItsAgentsBuildStillTakesAwayIdleCopies() async {
        let jobs = FakeDaemonJobs()
        let daemon = FakeSessionDaemon()

        jobs.places = [Self.place(Self.old)]
        daemon.sessionsResult = .failure(.refused(status: SessionExitStatus.usage, message: ""))

        await DaemonCleanup(jobs: jobs, current: nil) { _ in daemon }.run()

        #expect(jobs.calls.isEmpty)
        #expect(daemon.calls == [.sessions])
    }
}
