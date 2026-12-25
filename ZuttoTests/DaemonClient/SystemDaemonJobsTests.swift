//
//  SystemDaemonJobsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The live copies and launch agents, in a folder of the test's own and with a
/// `launchctl` that runs nothing and answers as the test says: a bootstrap of what is
/// loaded already, a bootout the system takes a moment to carry out, and what the
/// clean-up finds besides the copies.
@MainActor
struct SystemDaemonJobsTests {
    /// Stands in for `launchctl`: records what it was asked, and fails a command
    /// the test names.
    final class FakeLaunchctl {
        private(set) var asked: [[String]] = []

        /// The commands that fail, by their first word.
        var failing: Set<String> = []

        /// How many more times `print` says the launch agent is there after a
        /// bootout, or `nil` for always.
        var printsAfterBootout: Int? = 0

        private var isBootedOut = false

        func run(_ arguments: [String]) throws(DaemonJobError) {
            asked.append(arguments)

            if arguments.first == "bootout", !failing.contains("bootout") {
                isBootedOut = true
            }

            if arguments.first == "print", isBootedOut, let left = printsAfterBootout {
                guard left > 0 else {
                    throw .launchctl(reason: "launchctl print ended with status 113")
                }

                printsAfterBootout = left - 1
            }

            guard !failing.contains(arguments.first ?? "") else {
                throw .launchctl(reason: "launchctl \(arguments.first ?? "") ended with status 5")
            }
        }
    }

    private static var agentInTheApp: String {
        Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
    }

    private func jobs(in folder: TemporaryFolder, launchctl: FakeLaunchctl, bootoutWait: Duration = .seconds(60)) -> SystemDaemonJobs {
        SystemDaemonJobs(
            source: Self.agentInTheApp,
            build: .tests,
            agents: folder.url.path + "/Agents",
            launchctl: { arguments throws(DaemonJobError) in
                try launchctl.run(arguments)
            },
            bootoutWait: bootoutWait,
            loginJobs: folder.url.path + "/LaunchAgents"
        )
    }

    private func place(in folder: TemporaryFolder) throws -> DaemonPlace {
        let build = try #require(ProgramBuild(bundle: Self.agentInTheApp))

        return DaemonPlace(build: .tests, agent: build, agents: folder.url.path + "/Agents")
    }

    /// Another Zutto with the same agent loaded it, or it was loaded since it was
    /// looked at: the bootstrap fails, and the launch agent is there.
    @Test func bootstrapOfWhatIsLoadedAlreadyIsNoFailure() async throws {
        let folder = try TemporaryFolder()
        let launchctl = FakeLaunchctl()
        let place = try place(in: folder)

        launchctl.failing = ["bootstrap"]

        try await jobs(in: folder, launchctl: launchctl).install(place)

        #expect(launchctl.asked.map(\.first) == ["bootstrap", "print"])
        #expect(ProgramBuild(bundle: place.bundle) == place.agent)
    }

    @Test func bootstrapThatFailsWithNothingLoadedIsAFailure() async throws {
        let folder = try TemporaryFolder()
        let launchctl = FakeLaunchctl()
        let place = try place(in: folder)

        launchctl.failing = ["bootstrap", "print"]

        await #expect(throws: DaemonJobError.self) {
            try await jobs(in: folder, launchctl: launchctl).install(place)
        }
    }

    /// `launchctl bootout` may end before the system has let the launch agent go:
    /// it is waited for.
    @Test func bootoutReturnsOnceTheLaunchAgentIsGone() async throws {
        let folder = try TemporaryFolder()
        let launchctl = FakeLaunchctl()

        launchctl.printsAfterBootout = 2

        try await jobs(in: folder, launchctl: launchctl).bootout(place(in: folder))

        #expect(launchctl.asked.map(\.first) == ["bootout", "print", "print", "print"])
    }

    @Test func bootoutOfALaunchAgentThatStaysIsAFailure() async throws {
        let folder = try TemporaryFolder()
        let launchctl = FakeLaunchctl()

        launchctl.printsAfterBootout = nil

        await #expect(throws: DaemonJobError.self) {
            try await jobs(in: folder, launchctl: launchctl, bootoutWait: .milliseconds(300)).bootout(place(in: folder))
        }
    }

    /// The launch agent of the daemon Zutto had before is booted out when the
    /// system has it, and not asked about again otherwise.
    @Test func retiredDaemonIsBootedOutOnlyWhenLoaded() async throws {
        let folder = try TemporaryFolder()
        let loaded = FakeLaunchctl()
        let gone = FakeLaunchctl()
        let label = "gui/\(getuid())/com.secfolder.Zutto.tests.daemon"

        gone.failing = ["print"]

        await jobs(in: folder, launchctl: loaded).bootOutRetiredDaemon()
        await jobs(in: folder, launchctl: gone).bootOutRetiredDaemon()

        #expect(loaded.asked == [["print", label], ["bootout", label], ["print", label]])
        #expect(gone.asked == [["print", label]])
        #expect(SystemDaemonJobs.retiredDaemonLabel(of: .release) == "com.secfolder.Zutto.daemon")
        #expect(SystemDaemonJobs.retiredDaemonLabel(of: .debug) == "com.secfolder.Zutto.debug.daemon")
    }

    /// A copy that is removed takes its login job with it; with sessions switched
    /// off every login job of the build is taken away, files alone, and another
    /// build's and anything else in the folder stay.
    @Test func loginJobsGoWithTheirCopyAndWhenSessionsAreOff() throws {
        let folder = try TemporaryFolder()
        let jobs = jobs(in: folder, launchctl: FakeLaunchctl())
        let first = DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "a", count: 40)), agents: jobs.agents)
        let second = DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "b", count: 40)), agents: jobs.agents)
        let other = jobs.loginJobs + "/" + SessionBuild.release.agentLabelPrefix + "cccc.plist"

        try FileManager.default.createDirectory(atPath: first.folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: jobs.loginJobs, withIntermediateDirectories: true)

        for path in [jobs.loginJobs + "/" + first.label + ".plist", jobs.loginJobs + "/" + second.label + ".plist", other] {
            try Data().write(to: URL(fileURLWithPath: path))
        }

        try jobs.remove(first)

        #expect(LoginJob.files(prefix: SessionBuild.tests.agentLabelPrefix, in: jobs.loginJobs) == [jobs.loginJobs + "/" + second.label + ".plist"])

        jobs.removeLoginJobs()

        #expect(LoginJob.files(prefix: SessionBuild.tests.agentLabelPrefix, in: jobs.loginJobs).isEmpty)
        #expect(FileManager.default.fileExists(atPath: other))
    }

    /// A copy's login job is put back from its launch agent's file beside the copy,
    /// and no other copy's is taken away: another copy may be taking the catalog
    /// over, whose own must stay. One that is there is left untouched, and a copy
    /// without its file puts none.
    @Test func loginJobIsPutBackFromTheCopysFileAndNoOtherIsTakenAway() throws {
        let folder = try TemporaryFolder()
        let jobs = jobs(in: folder, launchctl: FakeLaunchctl())
        let keeper = DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "a", count: 40)), agents: jobs.agents)
        let other = DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "b", count: 40)), agents: jobs.agents)
        let file = jobs.loginJobs + "/" + keeper.label + ".plist"
        let others = jobs.loginJobs + "/" + other.label + ".plist"

        try FileManager.default.createDirectory(atPath: keeper.folder, withIntermediateDirectories: true)
        try Data("the keeper's launch agent".utf8).write(to: URL(fileURLWithPath: keeper.plist))

        #expect(!jobs.hasLoginJob(keeper))

        // The folder of login jobs is made when there is none.
        try jobs.putLoginJob(of: keeper)

        #expect(jobs.hasLoginJob(keeper))
        #expect(FileManager.default.contents(atPath: file) == Data("the keeper's launch agent".utf8))

        try Data("another copy's".utf8).write(to: URL(fileURLWithPath: others))
        try FileManager.default.removeItem(atPath: file)
        try jobs.putLoginJob(of: keeper)

        #expect(LoginJob.files(prefix: SessionBuild.tests.agentLabelPrefix, in: jobs.loginJobs) == [file, others])
        #expect(!jobs.hasLoginJob(DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "c", count: 40)), agents: jobs.agents)))

        #expect(throws: DaemonJobError.self) {
            try jobs.putLoginJob(of: other)
        }

        #expect(FileManager.default.contents(atPath: others) == Data("another copy's".utf8))
    }

    /// A launch that hosts the tests puts nothing into the person's own folder of
    /// login jobs.
    @Test func loginJobIsNeverPutIntoThePersonsFolderByTheTests() throws {
        let folder = try TemporaryFolder()
        let jobs = SystemDaemonJobs(source: Self.agentInTheApp, build: .tests, agents: folder.url.path + "/Agents")
        let keeper = DaemonPlace(build: .tests, agent: ProgramBuild(text: String(repeating: "a", count: 40)), agents: jobs.agents)

        try FileManager.default.createDirectory(atPath: keeper.folder, withIntermediateDirectories: true)
        try Data("the keeper's launch agent".utf8).write(to: URL(fileURLWithPath: keeper.plist))

        let file = LoginJob.usualFolder + "/" + keeper.label + ".plist"

        // Should it be written after all, it does not stay: it is a test's, by its label.
        defer {
            try? FileManager.default.removeItem(atPath: file)
        }

        #expect(jobs.loginJobs == LoginJob.usualFolder)

        #expect(throws: DaemonJobError.self) {
            try jobs.putLoginJob(of: keeper)
        }

        #expect(!FileManager.default.fileExists(atPath: file))
    }

    /// A folder a copy was being made in, which an app that was ended left, is
    /// removed once it is old; one that may still be copied into stays, and so does
    /// anything else.
    @Test func onlyOldUnfinishedCopiesAreRemoved() throws {
        let folder = try TemporaryFolder()
        let agents = folder.url.path + "/Agents"
        let build = String(repeating: "a", count: 40)
        let old = agents + "/." + build + "-" + UUID().uuidString
        let new = agents + "/." + build + "-" + UUID().uuidString
        let other = agents + "/.notes"

        for path in [old, new, other] {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        }

        for path in [old, other] {
            try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-3600)], ofItemAtPath: path)
        }

        jobs(in: folder, launchctl: FakeLaunchctl()).removeUnfinishedCopies()

        #expect(!FileManager.default.fileExists(atPath: old))
        #expect(FileManager.default.fileExists(atPath: new))
        #expect(FileManager.default.fileExists(atPath: other))
        #expect(!SystemDaemonJobs.isUnfinishedCopy("." + build))
        #expect(!SystemDaemonJobs.isUnfinishedCopy(build))
    }

    /// A copy whose folder or launch agent's file changed in the last minute may be
    /// another app's install under way.
    @Test func copyThatChangedInTheLastMinuteIsFresh() throws {
        let folder = try TemporaryFolder()
        let jobs = jobs(in: folder, launchctl: FakeLaunchctl())
        let place = try place(in: folder)
        let longAgo: [FileAttributeKey: Any] = [.modificationDate: Date.now.addingTimeInterval(-3600)]

        try FileManager.default.createDirectory(atPath: place.folder, withIntermediateDirectories: true)
        try DaemonCopy.writeJob(of: place)

        #expect(jobs.isFresh(place))

        try FileManager.default.setAttributes(longAgo, ofItemAtPath: place.folder)

        #expect(jobs.isFresh(place))

        try FileManager.default.setAttributes(longAgo, ofItemAtPath: place.plist)

        #expect(!jobs.isFresh(place))
    }
}
