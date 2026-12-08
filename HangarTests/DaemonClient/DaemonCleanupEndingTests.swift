//
//  DaemonCleanupEndingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

    /// The login jobs go first; every loaded label of the build's agents is booted
    /// out, also one whose copy is gone, and the one of the daemon before Hangar
    /// Agent; the holders are ended last; nothing is left.
    @Test func endingEverythingBootsOutEveryLoadedAgentAndTakesTheLoginJobsAway() async {
        let gone = "com.secfolder.Hangar.tests.agent." + String(repeating: "d", count: 40)
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label, Self.place(Self.current).label, gone, "com.example.other"])
        let left = HolderProcess(pid: 2, socket: "/t/b", started: 1, executable: "/x")
        var ended: [[HolderProcess]] = []
        var callsWhenEnded: [FakeDaemonJobs.Call] = []

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]

        let cleanup = DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, endHolders: { holders in
            ended.append(holders)
            callsWhenEnded = jobs.calls
        }) { _ in FakeSessionDaemon() }

        let stillLoaded = await cleanup.endEverything(leftovers: [left])
        let labels = [Self.place(Self.old).label, Self.place(Self.current).label, gone].sorted()
        let expected: [FakeDaemonJobs.Call] = [.removeLoginJobs] + labels.map { .bootout($0) } + [.bootOutRetiredDaemon]

        #expect(jobs.calls == expected)
        #expect(callsWhenEnded == expected)
        #expect(ended == [[left]])
        #expect(stillLoaded == [])
        #expect(jobs.loaded == ["com.example.other"])
    }

    /// A bootout that fails is said: the label is still loaded.
    @Test func aFailedBootoutIsSaid() async {
        let label = Self.place(Self.old).label
        let jobs = FakeDaemonJobs(loaded: [label])

        jobs.failingBootouts = [label]

        let cleanup = DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, endHolders: { _ in }) { _ in FakeSessionDaemon() }

        #expect(await cleanup.endEverything(leftovers: []) == [label])
        #expect(jobs.calls.first == .removeLoginJobs)
    }

    /// A system that does not list its launch agents: the copies' are booted out,
    /// and that nothing is known afterwards is said.
    @Test func withoutTheListTheCopiesAreBootedOutAndNothingIsKnown() async {
        let jobs = FakeDaemonJobs(loaded: [Self.place(Self.old).label])

        jobs.places = [Self.place(Self.old), Self.place(Self.current)]
        jobs.listsLabels = false

        let cleanup = DaemonCleanup(jobs: jobs, agent: FakeAgent(), current: Self.current, endHolders: { _ in }) { _ in FakeSessionDaemon() }

        #expect(await cleanup.endEverything(leftovers: []) == nil)
        #expect(jobs.calls == [.removeLoginJobs, .bootout(Self.place(Self.old).label), .bootOutRetiredDaemon])
    }

    /// `launchctl list` read for the build's agents' labels.
    @Test func labelsAreReadFromLaunchctlsList() {
        let list = "PID\tStatus\tLabel\n123\t0\tcom.secfolder.Hangar.debug.agent.bbb\n-\t0\tcom.secfolder.Hangar.debug.agent.aaa\n-\t0\tcom.secfolder.Hangar.agent.ccc\n9\t0\tcom.secfolder.Hangar.debug.daemon\n"

        #expect(SystemDaemonJobs.labels(inList: list, prefix: "com.secfolder.Hangar.debug.agent.") == ["com.secfolder.Hangar.debug.agent.aaa", "com.secfolder.Hangar.debug.agent.bbb"])
    }

    /// The system's way of ending holders: SIGTERM, then SIGKILL for one still
    /// there after the limit.
    @Test func holdersAreToldToEndAndKilledWhenTheyDoNot() async throws {
        let stubborn = Process()
        let said = Pipe()
        let sleeping = Process()

        stubborn.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        stubborn.arguments = ["-e", "$SIG{TERM} = 'IGNORE'; $| = 1; print \"ready\\n\"; sleep 60"]
        stubborn.standardOutput = said
        sleeping.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeping.arguments = ["60"]
        try stubborn.run()
        try sleeping.run()

        _ = try said.fileHandleForReading.read(upToCount: 6)

        let holders = try [stubborn, sleeping].map { process in
            HolderProcess(pid: process.processIdentifier, socket: "/t/x", started: try #require(ProgramProcesses.started(process.processIdentifier)), executable: "/x")
        }

        await DaemonCleanup.end(holders, within: .milliseconds(300))

        await waitUntil(timeout: .seconds(20)) { !stubborn.isRunning && !sleeping.isRunning }

        #expect(sleeping.terminationStatus == SIGTERM)
        #expect(stubborn.terminationStatus == SIGKILL)
    }
}
