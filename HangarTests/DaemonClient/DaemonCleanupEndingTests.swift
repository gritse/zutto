//
//  DaemonCleanupEndingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// What "End All Sessions and Quit" leaves to the clean-up once the agent ended its
/// sessions (`DaemonCleanup+Leftovers`): which holders are left behind, as a table,
/// and every launch agent booted out, the login jobs taken away and the holders the
/// person agreed to ended, on fake copies and launch agents.
@MainActor
struct DaemonCleanupEndingTests {
    private static let current = ProgramBuild(text: String(repeating: "c", count: 40))
    private static let old = ProgramBuild(text: String(repeating: "a", count: 40))

    private static func place(_ build: ProgramBuild) -> DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/a/Agents", socketBase: "/t/")
    }

    private static let now: UInt64 = 1_000_000_000_000

    private static func holder(_ socket: String, startedAgo age: Duration) -> HolderProcess {
        let ago = UInt64(age.components.seconds) * 1_000_000

        return HolderProcess(pid: 4321, socket: socket, started: now - ago, executable: "/x/Hangar Agent")
    }

    @Test(arguments: [
        ("/t/a", Duration.seconds(60), false),
        ("/t/a", Duration.seconds(1), false),
        ("/t/b", Duration.seconds(1), false),
        ("/t/b", DaemonCleanup.leftoverAge, true),
        ("/t/b", Duration.seconds(3600), true),
    ])
    func holderIsLeftBehindWhenNoCatalogHasItAndItIsNotYoung(socket: String, age: Duration, isLeftover: Bool) {
        #expect(DaemonCleanup.isLeftover(Self.holder(socket, startedAgo: age), besides: ["/t/a"], at: Self.now) == isLeftover)
    }

    /// Only the holders the table leaves behind are found.
    @Test func leftoversAreTheHoldersNoCatalogHas() {
        let kept = HolderProcess(pid: 1, socket: "/t/a", started: 1, executable: "/x")
        let left = HolderProcess(pid: 2, socket: "/t/b", started: 1, executable: "/x")
        let cleanup = DaemonCleanup(jobs: FakeDaemonJobs(), agent: FakeAgent(), current: Self.current, holders: { [kept, left] }) { _ in FakeSessionDaemon() }

        #expect(cleanup.leftovers(besides: ["/t/a"]) == [left])
    }

    /// Every copy whose launch agent is loaded is booted out, and the one of the
    /// daemon before Hangar Agent; the login jobs go; the holders are ended last.
    @Test func endingEverythingBootsOutEveryCopyAndTakesTheLoginJobsAway() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label, Self.place(Self.current).label])
        let left = HolderProcess(pid: 2, socket: "/t/b", started: 1, executable: "/x")
        var ended: [[HolderProcess]] = []
        var callsWhenEnded: [FakeDaemonJobs.Call] = []

        jobs.places = [Self.place(Self.old), Self.place(Self.current), Self.place(ProgramBuild(text: String(repeating: "d", count: 40)))]

        let cleanup = DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, endHolders: { holders in
            ended.append(holders)
            callsWhenEnded = jobs.calls
        }) { _ in FakeSessionDaemon() }

        await cleanup.endEverything(leftovers: [left])

        let expected: [FakeDaemonJobs.Call] = [
            .bootout(Self.place(Self.old).label), .bootout(Self.place(Self.current).label), .bootOutRetiredDaemon, .removeLoginJobs,
        ]

        #expect(jobs.calls == expected)
        #expect(callsWhenEnded == expected)
        #expect(ended == [[left]])
    }
}
